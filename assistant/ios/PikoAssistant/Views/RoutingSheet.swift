import SwiftUI

/// "Why did Piko send it there?" — opened from the route chip (DESIGN.md §3.5).
struct RoutingSheet: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var messageID: Message.ID

    private var route: RouteInfo? {
        store.current?.messages.first { $0.id == messageID }?.route
    }

    var body: some View {
        NavigationStack {
            if let r = route {
                List {
                    Section {
                        HStack(spacing: 14) {
                            PikoView(mood: r.tier == .private ? .happy : .idle, showsShadow: false)
                                .frame(width: 64, height: 60)
                            VStack(alignment: .leading, spacing: 4) {
                                Label(r.tier.rawValue, systemImage: r.tier.symbol)
                                    .font(.headline)
                                    .foregroundStyle(Theme.tierColor(r.tier))
                                Text(r.tier.blurb).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .listRowBackground(Color.clear)
                    }

                    Section("Model") {
                        LabeledContent("Model", value: r.model)
                        LabeledContent("Runs on", value: r.isOnDevice ? "This iPhone" : "\(r.provider) cloud")
                        LabeledContent("Time", value: "\(r.latencyMs) ms")
                        LabeledContent("Cost", value: r.costCents == 0 ? "Free" : String(format: "%.2f¢", r.costCents))
                    }

                    Section("Why Piko chose this") {
                        ForEach(r.reasons, id: \.self) { reason in
                            Label(reason, systemImage: "checkmark.circle")
                                .symbolRenderingMode(.hierarchical)
                        }
                    }

                    if !r.redactions.isEmpty {
                        Section {
                            ForEach(r.redactions) { red in
                                HStack {
                                    Text(red.kind)
                                    Spacer()
                                    Text(red.placeholder).font(.callout.monospaced()).foregroundStyle(.secondary)
                                }
                            }
                        } header: {
                            Text("Swapped before sending")
                        } footer: {
                            Text("The real values never left your iPhone. Piko put them back into the reply.")
                        }
                    }

                    Section {
                        Menu {
                            ForEach(PrivacyTier.allCases) { t in
                                Button(t.rawValue, systemImage: t.symbol) { store.reroute(messageID, to: t) }
                            }
                        } label: {
                            Label("Change privacy level", systemImage: "slider.horizontal.3")
                        }
                        Button("Try another model", systemImage: "arrow.triangle.branch") {}
                    } footer: {
                        Text("Changes here teach Piko which model to pick next time.")
                    }
                }
                .navigationTitle("How this was routed")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", systemImage: "checkmark") { dismiss() }
                    }
                }
            }
        }
    }
}
