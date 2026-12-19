import SwiftData
import SwiftUI

/// Lay out a sheet: pick an entity from the tray and tap cells to place it,
/// drag placed entities to move them, tap one to flip or remove it.
struct SheetEditorView: View {
    @Bindable var sheet: Sheet
    @Query(sort: [SortDescriptor(\Entity.strength), SortDescriptor(\Entity.createdAt)])
    private var library: [Entity]

    @State private var layout = SheetLayout()
    @State private var history: [SheetLayout] = []
    /// The entity that tapping a cell will place.
    @State private var armed: UUID?
    /// The placement the action bar applies to.
    @State private var selection: UUID?
    @State private var drag: DragState?

    private struct DragState {
        var id: UUID
        /// From the placement's anchor to the cell the finger started on.
        var grabRows: Int
        var grabColumns: Int
        var preview: SheetLayout
        var landing: [GridCell]
    }

    private var entities: [UUID: Entity] {
        Dictionary(library.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private var traits: [UUID: EntityTraits] {
        entities.mapValues(\.traits)
    }

    var body: some View {
        GeometryReader { proxy in
            let isWide = proxy.size.width > proxy.size.height
            let layoutKind = isWide ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 12))
            layoutKind {
                VStack(spacing: 8) {
                    grid
                    actionBar
                }
                tray(isVertical: isWide)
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
                    Button("Clear Sheet", systemImage: "trash", role: .destructive) {
                        edit { $0.placements.removeAll() }
                    }
                    .disabled(layout.placements.isEmpty)
                }
            }
        }
        .onAppear { layout = sheet.layout }
        .onChange(of: layout) {
            if sheet.layout != layout { sheet.layout = layout }
        }
    }

    // MARK: Grid

    private var grid: some View {
        SheetCanvas(
            layout: drag?.preview ?? layout,
            entities: entities,
            selection: drag?.id ?? selection,
            highlight: drag?.landing ?? []
        )
        .overlay {
            GeometryReader { proxy in
                let side = min(proxy.size.width, proxy.size.height)
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 8)
                            .onChanged { dragChanged($0, side: side) }
                            .onEnded { _ in dragEnded() }
                    )
                    .simultaneousGesture(
                        SpatialTapGesture().onEnded { tapped(SheetCanvas.gridCell(at: $0.location, side: side)) }
                    )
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

    private func dragChanged(_ value: DragGesture.Value, side: CGFloat) {
        if drag == nil {
            let start = SheetCanvas.gridCell(at: value.startLocation, side: side)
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
        let under = SheetCanvas.gridCell(at: value.location, side: side)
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

    // MARK: Action bar

    private var actionBar: some View {
        HStack(spacing: 12) {
            // The navigation bar has no room for this beside a long sheet name.
            Button("Undo", systemImage: "arrow.uturn.backward") { undo() }
                .labelStyle(.iconOnly)
                .disabled(history.isEmpty)
            if let armed, let entity = entities[armed] {
                Text("Tap a cell to place \(entity.displayName).")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Done") { self.armed = nil }
            } else if let selection, let placement = layout.placements.first(where: { $0.id == selection }) {
                Text(entities[placement.entityID]?.displayName ?? "Missing entity")
                    .fontWeight(.medium)
                Spacer()
                Button("Flip", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right") {
                    edit { $0.flip(selection) }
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

    private func tray(isVertical: Bool) -> some View {
        ScrollView(isVertical ? .vertical : .horizontal) {
            let stack = isVertical ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            stack {
                ForEach(Team.allCases, id: \.self) { team in
                    ForEach(library.filter { $0.team == team }) { entity in
                        trayItem(entity)
                    }
                }
            }
            .padding(6)
        }
        .scrollIndicators(.hidden)
        .frame(width: isVertical ? 96 : nil, height: isVertical ? nil : 104)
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

    // MARK: Editing

    private func edit(_ change: (inout SheetLayout) -> Void) {
        var changed = layout
        change(&changed)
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
