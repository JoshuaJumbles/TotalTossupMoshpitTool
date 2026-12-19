import SwiftData
import SwiftUI

/// Every entity in the library, humans then demons, weakest first.
struct EntityLibraryView: View {
    @Query(sort: [SortDescriptor(\Entity.strength), SortDescriptor(\Entity.createdAt)])
    private var entities: [Entity]
    @Environment(\.modelContext) private var context
    @State private var path: [Entity] = []
    @State private var deleting: Entity?
    @State private var exported: ExportedFiles?
    @State private var exportError: String?

    private let columns = [GridItem(.adaptive(minimum: 104, maximum: 160), spacing: 12)]

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if entities.isEmpty {
                    ContentUnavailableView {
                        Label("No Entities Yet", systemImage: "figure.arms.open")
                    } description: {
                        Text("Entities are the humans and demons placed on a sheet.")
                    } actions: {
                        Button("New Human") { add(.human) }
                        Button("New Demon") { add(.demon) }
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                            ForEach(Team.allCases, id: \.self) { team in
                                let members = entities.filter { $0.team == team }
                                if !members.isEmpty {
                                    Section {
                                        ForEach(members) { entity in
                                            NavigationLink(value: entity) {
                                                EntityCard(entity: entity)
                                            }
                                            .buttonStyle(.plain)
                                            .contextMenu {
                                                Button("Duplicate", systemImage: "plus.square.on.square") {
                                                    duplicate(entity)
                                                }
                                                Button("Delete", systemImage: "trash", role: .destructive) {
                                                    deleting = entity
                                                }
                                            }
                                        }
                                    } header: {
                                        Text("\(team.pluralTitle) (\(members.count))")
                                            .font(.headline)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(.top, 8)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal)
                        .padding(.bottom)
                    }
                }
            }
            .navigationTitle("Entities")
            .navigationDestination(for: Entity.self) { entity in
                EntityDetailView(entity: entity)
            }
            .exportSharing(files: $exported, error: $exportError)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    SyncStatusButton()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Export Library", systemImage: "square.and.arrow.up") {
                        do {
                            exported = ExportedFiles(urls: [try Exporter.libraryArchive(entities)])
                        } catch {
                            exportError = error.localizedDescription
                        }
                    }
                    .disabled(entities.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Add Entity", systemImage: "plus") {
                        Button("New Human") { add(.human) }
                        Button("New Demon") { add(.demon) }
                    }
                }
            }
            .confirmationDialog(
                "Delete \(deleting?.displayName ?? "entity")?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let deleting { context.delete(deleting) }
                    deleting = nil
                }
            } message: {
                Text("This cannot be undone.")
            }
        }
    }

    private func add(_ team: Team) {
        let entity = Entity(team: team)
        context.insert(entity)
        path = [entity]
    }

    private func duplicate(_ entity: Entity) {
        let copy = Entity(name: entity.name, team: entity.team, strength: entity.strength, footprint: entity.footprint)
        copy.leftArt = entity.leftArt
        copy.rightArt = entity.rightArt
        copy.damageSVG = entity.damageSVG
        context.insert(copy)
    }
}

private struct EntityCard: View {
    let entity: Entity

    var body: some View {
        VStack(spacing: 6) {
            EntityArtView(entity: entity, maxPixels: 400)
                .frame(maxWidth: .infinity)
                .frame(height: 104)
            Text(entity.displayName)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            HStack(spacing: 6) {
                Label("\(entity.strength)", systemImage: "bolt.fill")
                if entity.footprint != .single {
                    Text(entity.footprint.summary)
                }
                if entity.damageSVG != nil {
                    Image(systemName: "bandage")
                        .accessibilityLabel("Has damage markings")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .labelStyle(.titleAndIcon)
            .fixedSize()
        }
        .padding(10)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
        .contentShape(RoundedRectangle(cornerRadius: 14))
    }
}
