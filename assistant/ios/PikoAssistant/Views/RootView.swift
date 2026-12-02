import SwiftUI

/// Piko is the interface: on a fresh chat Piko fills the stage; once you talk,
/// Piko docks at the top and keeps reacting while the conversation scrolls below.
struct RootView: View {
    @Environment(ChatStore.self) private var store
    @Environment(DisplayStore.self) private var display
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var pikoNS

    @State private var drawerOpen = false
    @State private var voiceMode = false
    @State private var deskMode = false
    @State private var routeSheet: Message?
    @State private var draft = ""

    var body: some View {
        ZStack(alignment: .leading) {
            main
                .offset(x: drawerOpen ? 300 : 0)
                .scaleEffect(drawerOpen ? 0.94 : 1, anchor: .leading)
                .mask { RoundedRectangle(cornerRadius: drawerOpen ? 36 : 0).ignoresSafeArea() }
                .overlay {
                    if drawerOpen {
                        Color.black.opacity(0.001)
                            .offset(x: 300)
                            .onTapGesture { toggleDrawer() }
                    }
                }
                .shadow(color: .black.opacity(drawerOpen ? 0.25 : 0), radius: 30)

            if drawerOpen {
                HistoryDrawer(onClose: toggleDrawer, onDesk: { toggleDrawer(); deskMode = true })
                    .frame(width: 300)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .background(Color(.systemBackground))
        .gesture(DragGesture(minimumDistance: 30).onEnded { v in
            if v.translation.width > 80, !drawerOpen { toggleDrawer() }
            if v.translation.width < -80, drawerOpen { toggleDrawer() }
        })
        .fullScreenCover(isPresented: $voiceMode) { VoiceModeView() }
        .fullScreenCover(isPresented: $deskMode) { DeskView().environment(display) }
        .task(id: "\(display.look(at: display.now))\(display.summary(at: display.now).temp)") {
            // Piko greets you with the weather, like the desk display does.
            if store.currentID == nil, !store.isBusy { store.bubble = display.greeting(at: .now) }
        }
        #if DEBUG
        .onAppear { if UserDefaults.standard.bool(forKey: "openDesk") { deskMode = true } }
        #endif
        .sheet(item: $routeSheet) { m in
            RoutingSheet(messageID: m.id).presentationDetents([.medium, .large])
        }
    }

    private var main: some View {
        ZStack {
            // At night the idle stage goes dark with Piko asleep, like the display.
            StageBackground(mood: nightStage ? .sleeping : store.mood)

            VStack(spacing: 0) {
                TopBar(onMenu: toggleDrawer)

                if let convo = store.current {
                    DockedPiko(ns: pikoNS)
                    ChatView(conversation: convo, onRouteTap: { routeSheet = $0 })
                } else {
                    StageView(ns: pikoNS, onSuggestion: { draft = $0 }, onDesk: { deskMode = true })
                }

                Composer(text: $draft, onVoice: { voiceMode = true })
            }
        }
        .animation(.spring(duration: 0.6, bounce: 0.2), value: store.currentID)
        // The sleeping stage is always dark, so keep text readable in light mode too.
        .environment(\.colorScheme, nightStage ? .dark : colorScheme)
    }

    private var nightStage: Bool {
        store.current == nil && store.mood == .idle && display.look(at: display.now) == .sleeping
    }

    private func toggleDrawer() {
        withAnimation(.spring(duration: 0.45, bounce: 0.12)) { drawerOpen.toggle() }
    }
}

// MARK: - Top bar

struct TopBar: View {
    @Environment(ChatStore.self) private var store
    var onMenu: () -> Void

    var body: some View {
        @Bindable var store = store
        HStack {
            Button(action: onMenu) {
                Image(systemName: "line.3.horizontal").font(.title3.weight(.semibold)).frame(width: 44, height: 44)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Chats")

            Spacer()

            Menu {
                Picker("Privacy", selection: $store.draftTier) {
                    Label("Auto — Piko decides", systemImage: "sparkles").tag(PrivacyTier?.none)
                    ForEach(PrivacyTier.allCases) { t in
                        Label(t.rawValue, systemImage: t.symbol).tag(PrivacyTier?.some(t))
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text("Piko").font(.system(.headline, design: .rounded, weight: .bold))
                    Image(systemName: store.draftTier?.symbol ?? "sparkles")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(store.draftTier.map(Theme.tierColor) ?? Theme.amber)
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16).frame(height: 44)
            }
            .buttonStyle(.glass)
            .tint(.primary)

            Spacer()

            Button { store.newChat() } label: {
                Image(systemName: "square.and.pencil").font(.title3.weight(.semibold)).frame(width: 44, height: 44)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("New chat")
        }
        .tint(.primary)
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }
}

// MARK: - Docked Piko (in a conversation)

struct DockedPiko: View {
    @Environment(ChatStore.self) private var store
    @Environment(DisplayStore.self) private var display
    var ns: Namespace.ID

    var body: some View {
        HStack(spacing: 12) {
            PikoView(mood: store.mood, weather: display.dayLook, showsShadow: false)
                .matchedGeometryEffect(id: "piko", in: ns)
                .frame(width: 74, height: 70)
                .onTapGesture { store.poke(extraLines: display.dayLook.lines) }

            VStack(alignment: .leading, spacing: 2) {
                Text(store.mood.caption)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .contentTransition(.opacity)
                Text(statusDetail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
    }

    private var statusDetail: String {
        switch store.mood {
        case .thinking: "Checking what's private · choosing a model"
        case .speaking:
            if let r = store.current?.messages.last?.route { "\(r.model) · \(r.tier.rawValue)" } else { "" }
        default: store.current?.title ?? ""
        }
    }
}
