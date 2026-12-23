import SwiftData
import SwiftUI

/// Lay out a sheet. In Entities mode, pick an entity from the tray and tap
/// cells to place it, drag placed entities to move them, and tap one to flip
/// or remove it. In Board mode, choose how much buffer surrounds the grid,
/// and tap or drag across cells to move them between the two rooms.
struct SheetEditorView: View {
    @Bindable var sheet: Sheet
    @Query(sort: [SortDescriptor(\Entity.strength), SortDescriptor(\Entity.createdAt)])
    private var library: [Entity]

    @State private var layout = SheetLayout()
    @State private var history: [SheetLayout] = []
    @State private var mode: Mode = .entities
    /// The entity that tapping a cell will place.
    @State private var armed: UUID?
    /// The placement the action bar applies to.
    @State private var selection: UUID?
    @State private var drag: DragState?
    @State private var paint: PaintState?
    @State private var exported: ExportedFiles?
    @State private var exportError: String?

    enum Mode: String, CaseIterable {
        case entities = "Entities"
        case rooms = "Board"
    }

    private struct DragState {
        var id: UUID
        /// From the placement's anchor to the cell the finger started on.
        var grabRows: Int
        var grabColumns: Int
        var preview: SheetLayout
        var landing: [GridCell]
    }

    private struct PaintState {
        /// The room every cell the finger crosses is moved to.
        var room: Int
        var preview: SheetLayout
    }

    private var entities: [UUID: Entity] {
        Dictionary(library.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private var traits: [UUID: EntityTraits] {
        entities.mapValues(\.traits)
    }

    /// The layout as shown, including a move or room stroke in progress.
    private var shown: SheetLayout {
        drag?.preview ?? paint?.preview ?? layout
    }

    var body: some View {
        let analysis = SheetAnalysis(shown, entities: traits)
        GeometryReader { proxy in
            let isWide = proxy.size.width > proxy.size.height
            let arrangement = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: 16)) : AnyLayout(VStackLayout(spacing: 10))
            // Beside the panel, the grid is as tall as the screen allows and
            // the panel takes the rest of the width.
            let gridSide = max(min(proxy.size.height - 24, proxy.size.width - 24 - 16 - 280), 120)
            arrangement {
                VStack(spacing: 8) {
                    if !isWide { StrengthTotalsView(analysis: analysis, layout: shown) }
                    grid(analysis)
                        // A tall board would otherwise push the controls
                        // off a phone's screen; it shrinks to leave room.
                        .frame(maxHeight: isWide ? nil : max(proxy.size.width - 24, proxy.size.height * 0.5))
                    if !isWide { actionBar }
                }
                .frame(width: isWide ? gridSide : nil)
                // The grid takes the space it wants before the warnings list does.
                .layoutPriority(1)
                VStack(spacing: 10) {
                    if isWide {
                        StrengthTotalsView(analysis: analysis, layout: shown)
                        actionBar
                    }
                    Picker("Editing", selection: $mode) {
                        ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    switch mode {
                    case .entities: tray
                    case .rooms: roomPanel
                    }
                    BalanceView(setup: analysis.balanceSetup, issues: analysis.issues, stepsAside: isWide)
                }
                .frame(maxWidth: isWide ? 520 : nil)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .navigationTitle($sheet.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis.circle") {
                    Button("Share Image", systemImage: "photo") {
                        export { [try Exporter.imageFile(for: sheet, library: library)] }
                    }
                    Button("Share Data", systemImage: "curlybraces") {
                        export { [try Exporter.dataFile(for: sheet, library: library)] }
                    }
                    Button("Share Both", systemImage: "square.and.arrow.up") {
                        export {
                            [try Exporter.imageFile(for: sheet, library: library),
                             try Exporter.dataFile(for: sheet, library: library)]
                        }
                    }
                    Divider()
                    Button("Clear Sheet", systemImage: "trash", role: .destructive) {
                        edit { $0.placements.removeAll() }
                    }
                    .disabled(layout.placements.isEmpty)
                }
            }
        }
        .exportSharing(files: $exported, error: $exportError)
        .onAppear { layout = sheet.layout }
        .onChange(of: layout) {
            if sheet.layout != layout { sheet.layout = layout }
        }
        .onChange(of: mode) {
            armed = nil
            selection = nil
        }
    }

    // MARK: Grid

    private func grid(_ analysis: SheetAnalysis) -> some View {
        SheetCanvas(
            layout: shown,
            entities: entities,
            selection: drag?.id ?? selection,
            highlight: drag?.landing ?? [],
            flagged: analysis.flaggedCells,
            tintsRooms: mode == .rooms,
            showsBuffer: true
        )
        .overlay {
            GeometryReader { proxy in
                let metrics = BoardMetrics(board: shown.board, fitting: proxy.size)
                switch mode {
                case .entities:
                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 8)
                                .onChanged { dragChanged($0, metrics: metrics) }
                                .onEnded { _ in dragEnded() }
                        )
                        .simultaneousGesture(
                            SpatialTapGesture().onEnded { tapped(metrics.cell(at: $0.location)) }
                        )
                case .rooms:
                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { paintChanged(metrics.cell(at: $0.location)) }
                                .onEnded { _ in paintEnded() }
                        )
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sheet grid")
    }

    private func tapped(_ cell: GridCell) {
        if let armed, let entity = traits[armed] {
            edit { $0.place(entity, near: cell, entities: traits) }
            selection = nil
        } else if let placement = layout.placement(at: cell, entities: traits) {
            selection = selection == placement.id ? nil : placement.id
        } else {
            selection = nil
        }
    }

    private func dragChanged(_ value: DragGesture.Value, metrics: BoardMetrics) {
        if drag == nil {
            let start = metrics.cell(at: value.startLocation)
            guard let placement = layout.placement(at: start, entities: traits) else { return }
            armed = nil
            drag = DragState(
                id: placement.id,
                grabRows: start.row - placement.anchor.row,
                grabColumns: start.column - placement.anchor.column,
                preview: layout,
                landing: []
            )
        }
        guard var state = drag else { return }
        let under = metrics.cell(at: value.location)
        var preview = layout
        preview.move(
            state.id,
            near: GridCell(row: under.row - state.grabRows, column: under.column - state.grabColumns),
            entities: traits
        )
        state.preview = preview
        state.landing = preview.placements.first { $0.id == state.id }
            .map { preview.cells(of: $0, entities: traits) } ?? []
        drag = state
    }

    private func dragEnded() {
        guard let state = drag else { return }
        drag = nil
        if state.preview != layout {
            edit { $0 = state.preview }
        }
        selection = state.id
    }

    /// A stroke moves every cell it crosses into the room the first cell
    /// was not in, so one drag draws a whole region.
    private func paintChanged(_ cell: GridCell) {
        // The buffer belongs to no room.
        guard cell.isOnGrid else { return }
        var state = paint ?? PaintState(room: 1 - layout.rooms[cell], preview: layout)
        state.preview.rooms[cell] = state.room
        paint = state
    }

    private func paintEnded() {
        guard let state = paint else { return }
        paint = nil
        edit { $0 = state.preview }
    }

    // MARK: Action bar

    private var actionBar: some View {
        HStack(spacing: 12) {
            // The navigation bar has no room for this beside a long sheet name.
            Button("Undo", systemImage: "arrow.uturn.backward") { undo() }
                .labelStyle(.iconOnly)
                .disabled(history.isEmpty)
            if mode == .rooms {
                Text("Tap or drag across cells to move them to the other room.")
                    .foregroundStyle(.secondary)
                Spacer()
            } else if let armed, let entity = entities[armed] {
                Text("Tap a cell to place \(entity.displayName).")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Done") { self.armed = nil }
            } else if let selection, let placement = layout.placements.first(where: { $0.id == selection }) {
                Text(entities[placement.entityID]?.displayName ?? "Missing entity")
                    .fontWeight(.medium)
                Spacer()
                Button("Flip", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right") {
                    edit { $0.flip(selection, entities: traits) }
                }
                Button("Remove", systemImage: "trash", role: .destructive) {
                    edit { $0.remove(selection) }
                    self.selection = nil
                }
                .labelStyle(.iconOnly)
            } else {
                Text(library.isEmpty
                     ? "Add entities in the Entities tab to place them here."
                     : "Pick an entity to place, or drag one on the grid to move it.")
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .font(.subheadline)
        .lineLimit(2)
        .buttonStyle(.bordered)
        .frame(minHeight: 36)
    }

    // MARK: Tray

    private var tray: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Team.allCases, id: \.self) { team in
                    ForEach(library.filter { $0.team == team }) { entity in
                        trayItem(entity)
                    }
                }
            }
            .padding(6)
        }
        .scrollIndicators(.hidden)
        .frame(height: 104)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func trayItem(_ entity: Entity) -> some View {
        let isArmed = armed == entity.uuid
        return Button {
            armed = isArmed ? nil : entity.uuid
            selection = nil
        } label: {
            VStack(spacing: 2) {
                EntityArtView(entity: entity, maxPixels: 200)
                    .frame(width: 60, height: 60)
                Text(entity.footprint == .single ? "\(entity.strength)" : "\(entity.strength) · \(entity.footprint.summary)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(6)
            .frame(width: 80)
            .background(isArmed ? Color.accentColor.opacity(0.2) : Color(.systemBackground), in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isArmed ? Color.accentColor : .clear, lineWidth: 2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(entity.displayName), \(entity.team.title), strength \(entity.strength)")
        .accessibilityAddTraits(isArmed ? .isSelected : [])
    }

    // MARK: Rooms

    private var roomPanel: some View {
        VStack(spacing: 10) {
            Picker("Layout", selection: Binding(
                get: { layout.board },
                set: { board in edit { $0.board = board } }
            )) {
                ForEach(BoardShape.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            rooms
        }
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var rooms: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(layout.rooms.roomCount == 1 ? "One room" : "Two rooms")
                    .font(.headline)
                if layout.rooms.roomCount == 2 {
                    Text("A has \(layout.rooms.cells(in: 0).count) cells · B, tinted, has \(layout.rooms.cells(in: 1).count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Swap") { edit { $0.rooms.mask = ~$0.rooms.mask } }
                .disabled(layout.rooms.roomCount == 1)
            Button("One Room") { edit { $0.rooms = .single } }
                .disabled(layout.rooms.roomCount == 1)
        }
        .buttonStyle(.bordered)
        .font(.subheadline)
        .frame(minHeight: 40)
    }

    // MARK: Export

    private func export(_ make: () throws -> [URL]) {
        // The stored sheet lags the editor by a moment; write it first.
        if sheet.layout != layout { sheet.layout = layout }
        do {
            exported = ExportedFiles(urls: try make())
        } catch {
            exportError = error.localizedDescription
        }
    }

    // MARK: Editing

    private func edit(_ change: (inout SheetLayout) -> Void) {
        var changed = layout
        change(&changed)
        // A sheet painted entirely into room B is one room again.
        if changed.rooms.roomCount == 1 { changed.rooms = .single }
        guard changed != layout else { return }
        history.append(layout)
        layout = changed
    }

    private func undo() {
        guard let previous = history.popLast() else { return }
        layout = previous
        if let selection, !previous.placements.contains(where: { $0.id == selection }) {
            self.selection = nil
        }
    }
}

/// The running totals the rules compare: the two teams' strength, the two
/// rooms when the sheet has them, and the teams' health where entities can
/// hang over the edge.
struct StrengthTotalsView: View {
    let analysis: SheetAnalysis
    let layout: SheetLayout

    var body: some View {
        Group {
            if layout.board == .compact {
                HStack(spacing: 8) { strengths }
            } else {
                // Three totals rarely fit across a phone; health drops to
                // its own line when they do not.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        strengths.fixedSize()
                        health.fixedSize()
                    }
                    VStack(spacing: 6) {
                        HStack(spacing: 8) { strengths }
                        health
                    }
                }
            }
        }
        .font(.subheadline)
    }

    @ViewBuilder
    private var strengths: some View {
        comparison(
            ("Humans", analysis.strength(of: .human)),
            ("Demons", analysis.strength(of: .demon))
        )
        if layout.rooms.roomCount == 2 {
            comparison(
                ("Room A", analysis.strength(inRoom: 0)),
                ("Room B", analysis.strength(inRoom: 1))
            )
        }
    }

    private var health: some View {
        comparison(
            ("Humans", analysis.health(of: .human)),
            ("Demons", analysis.health(of: .demon)),
            unit: " HP"
        )
    }

    private func comparison(_ first: (String, Int), _ second: (String, Int), unit: String = "") -> some View {
        let isEven = first.1 == second.1
        return HStack(spacing: 6) {
            Text("\(first.0) \(first.1)\(unit)")
            Image(systemName: isEven ? "equal" : "notequal")
                .foregroundStyle(isEven ? Color.secondary : Color.orange)
                .fontWeight(.bold)
            Text("\(second.0) \(second.1)\(unit)")
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemBackground), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(first.0) \(first.1)\(unit), \(second.0) \(second.1)\(unit), \(isEven ? "even" : "uneven")")
    }
}

/// The rules a layout breaks, or a note that it breaks none.
struct WarningsView: View {
    let issues: [LayoutIssue]
    /// Said of a layout that breaks no rules, in place of the usual note.
    var praise: String?
    /// Warnings about how the sheet plays rather than how it is laid out.
    var cautions: [String] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                if issues.isEmpty {
                    if let praise {
                        Label {
                            Text(praise).foregroundStyle(.secondary)
                        } icon: {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        }
                        .accessibilityLabel("This sheet follows every rule. \(praise)")
                    } else {
                        Label("This sheet follows every rule.", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                }
                ForEach(cautions, id: \.self) { caution in
                    Label(caution, systemImage: "exclamationmark.triangle.fill")
                        .symbolRenderingMode(.multicolor)
                }
                if !issues.isEmpty {
                    ForEach(issues, id: \.self) { issue in
                        Label(issue.message, systemImage: "exclamationmark.triangle.fill")
                            .symbolRenderingMode(.multicolor)
                    }
                }
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}
