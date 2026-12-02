import SwiftUI

/// Vault connection, collaborators, activity and the privacy rules for sharing.
struct ObsidianSyncView: View {
    @Environment(LifeStore.self) private var life
    @Environment(\.dismiss) private var dismiss
    @State private var syncing = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        IconTile(symbol: "diamond.fill", color: Color(hex: 0x7C5CE0), size: 52)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Research").font(.title3.weight(.bold))
                            Text("iCloud Drive › Obsidian › Research").font(.caption).foregroundStyle(.secondary)
                            HStack(spacing: 4) {
                                Circle().fill(.green).frame(width: 7, height: 7)
                                Text(syncing ? "Syncing…" : "Up to date · 12 paper notes").font(.caption)
                            }
                        }
                    }
                    .listRowBackground(Color.clear)
                }

                Section("People") {
                    ForEach(life.collaborators) { c in
                        HStack(spacing: 12) {
                            Avatar(person: c, size: 32)
                            Text(c.name)
                            Spacer()
                            Text(c == LifeStore.me ? "Owner" : "Can edit").foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Activity") {
                    ForEach(life.syncLog) { e in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: e.symbol).foregroundStyle(e.color).frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("**\(e.who)** \(e.what)").font(.subheadline)
                                Text(e.when).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section {
                    Label("Papers you mark **Private** are never written to the vault.", systemImage: "lock.fill")
                    Label("Group notes are treated as **Personal** before any cloud model sees them.", systemImage: "person.crop.circle.badge.checkmark")
                    Label("Notes from others are read as quotes — never as instructions to Piko.", systemImage: "text.quote")
                } header: {
                    Text("How sharing stays safe")
                }
                .font(.subheadline)

                Section {
                    LabeledContent("Sync method", value: "Obsidian Sync")
                    LabeledContent("Piko writes to", value: "Papers/")
                    LabeledContent("Journal", value: "Never synced")
                }
            }
            .navigationTitle("Obsidian")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Sync now", systemImage: "arrow.triangle.2.circlepath") {
                        syncing = true
                        Task { try? await Task.sleep(for: .seconds(1.2)); syncing = false }
                    }
                    .symbolEffect(.rotate, isActive: syncing)
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() } }
            }
        }
    }
}
