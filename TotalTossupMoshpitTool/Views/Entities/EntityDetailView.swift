import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Preview and edit one entity. Edits apply as they are made.
struct EntityDetailView: View {
    @Bindable var entity: Entity
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var facing: Facing = .right
    @State private var showsDamage = true
    @State private var importTarget: ImportTarget = .art(.right)
    @State private var isImporting = false
    @State private var importError: String?
    @State private var confirmsDelete = false

    private enum ImportTarget {
        case art(Facing)
        case damage

        var contentTypes: [UTType] {
            switch self {
            case .art: [.image]
            case .damage: [.svg]
            }
        }
    }

    var body: some View {
        Form {
            Section {
                preview
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            Section("Details") {
                TextField("Name", text: $entity.name, prompt: Text(entity.displayName))
                Picker("Team", selection: $entity.team) {
                    ForEach(Team.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Stepper("Strength: \(entity.strength)", value: $entity.strength, in: Entity.strengthRange)
            }

            Section {
                FootprintEditor(footprint: Binding(get: { entity.footprint }, set: { entity.footprint = $0 }))
            } header: {
                Text("Shape")
            } footer: {
                Text("The cells this entity covers on a sheet. Its strength counts once for each cell.")
            }

            Section {
                artRow(.left)
                artRow(.right)
            } header: {
                Text("Art")
            } footer: {
                Text("A facing without art of its own shows the other facing mirrored.")
            }

            Section {
                HStack {
                    Label(entity.damageSVG == nil ? "No markings" : "SVG imported", systemImage: "bandage")
                        .foregroundStyle(entity.damageSVG == nil ? .secondary : .primary)
                    Spacer()
                    if entity.damageSVG != nil {
                        Button("Remove", role: .destructive) { entity.setDamageSVG(nil) }
                            .buttonStyle(.borderless)
                    }
                    Button(entity.damageSVG == nil ? "Import…" : "Replace…") { startImport(.damage) }
                        .buttonStyle(.borderless)
                }
            } header: {
                Text("Damage Markings")
            } footer: {
                Text("An SVG drawn over the art. It is carried along when the library is exported.")
            }

            Section {
                Button("Delete Entity", role: .destructive) { confirmsDelete = true }
            }
        }
        .navigationTitle(entity.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.hidden, for: .tabBar)
        .fileImporter(isPresented: $isImporting, allowedContentTypes: importTarget.contentTypes) { result in
            finishImport(result)
        }
        .alert("Import Failed", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
        .confirmationDialog("Delete \(entity.displayName)?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                context.delete(entity)
                dismiss()
            }
        } message: {
            Text("This cannot be undone.")
        }
    }

    private var preview: some View {
        VStack(spacing: 12) {
            EntityArtView(entity: entity, facing: facing, showsDamage: showsDamage, maxPixels: 1200)
                .frame(maxWidth: .infinity)
                .frame(height: 240)
            Picker("Facing", selection: $facing) {
                Text("Facing Left").tag(Facing.left)
                Text("Facing Right").tag(Facing.right)
            }
            .pickerStyle(.segmented)
            if entity.damageSVG != nil {
                Toggle("Show damage markings", isOn: $showsDamage)
                    .padding(.horizontal, 4)
            }
        }
        .padding(.vertical, 8)
    }

    private func artRow(_ side: Facing) -> some View {
        let own = side == .left ? entity.leftArt : entity.rightArt
        return HStack(spacing: 12) {
            EntityArtView(entity: entity, facing: side, maxPixels: 200)
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(side == .left ? "Left" : "Right")
                Text(own != nil ? "Own art" : entity.art(facing: side) != nil ? "Mirrored" : "No art")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if own != nil {
                Button("Remove", role: .destructive) { entity.setArt(nil, facing: side) }
                    .buttonStyle(.borderless)
            }
            Button(own == nil ? "Import…" : "Replace…") { startImport(.art(side)) }
                .buttonStyle(.borderless)
        }
    }

    private func startImport(_ target: ImportTarget) {
        importTarget = target
        isImporting = true
    }

    private func finishImport(_ result: Result<URL, Error>) {
        do {
            let data = try EntityImport.contents(of: result.get())
            switch importTarget {
            case .art(let side):
                entity.setArt(try EntityImport.art(from: data), facing: side)
                facing = side
            case .damage:
                entity.setDamageSVG(try EntityImport.damageSVG(from: data))
                showsDamage = true
            }
        } catch let error as CocoaError where error.code == .userCancelled {
            return
        } catch {
            importError = error.localizedDescription
        }
    }
}

/// A 4×4 pad of cells to tap on and off, with shortcuts for the usual shapes.
struct FootprintEditor: View {
    @Binding var footprint: Footprint

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 3) {
                ForEach((0..<GridCell.gridSize).reversed(), id: \.self) { row in
                    HStack(spacing: 3) {
                        ForEach(0..<GridCell.gridSize, id: \.self) { column in
                            let offset = Footprint.Offset(rows: row, columns: column)
                            let isOn = footprint.offsets.contains(offset)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(isOn ? Color.accentColor : Color(.tertiarySystemFill))
                                .frame(width: 26, height: 26)
                                .onTapGesture { toggle(offset) }
                                .accessibilityLabel("Row \(row + 1), column \(column + 1)")
                                .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(footprint.summary)
                    .font(.headline)
                Button("1×1") { footprint = .single }
                Button("2×2") { footprint = .largeSquare }
            }
            .buttonStyle(.bordered)
            Spacer()
        }
        .padding(.vertical, 4)
    }

    /// Turning off the last cell is ignored: a shape covers at least one.
    private func toggle(_ offset: Footprint.Offset) {
        var offsets = footprint.offsets
        if let index = offsets.firstIndex(of: offset) {
            guard offsets.count > 1 else { return }
            offsets.remove(at: index)
        } else {
            offsets.append(offset)
        }
        footprint = Footprint(offsets)
    }
}
