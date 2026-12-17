import SwiftUI
import UIKit
import Combine

/// App root — the WorkSlop v16 redesign.
///
/// Five tabs, one art direction (white-blue sky, reflective blue glass cards,
/// one blue accent):
/// - Tweaks: the on-device iOS customization toolkit (Liquid Glass, SpringBoard,
///   Daemons, Apple Internal, PosterBoard, Custom Icons, AirFlit).
/// - Console: live PC control center — wall power dial, eco profiles, quick
///   commands, live figures, measurement, scenes, thermal protection, energy.
/// - Power: profiles, hardware limits, graphs, 24-thread matrix and watchdog.
/// - Network: hotspot, LAN, Wake-on-LAN, Wi-Fi security, QoS and speed test.
/// - More: Apps, Energy, remote screen, files, night mode, Lean 4, PC tweaks,
///   system and connection settings.
///
/// The Control Center state lives here (one `KixouAPI` for the whole app) so
/// switching tabs never drops the live WebSocket, the banners or the toasts.
struct ContentView: View {
    let demoScreen: String?
    @StateObject private var selection = SelectionStore()
    @StateObject private var status = StatusStore()
    @StateObject private var updater = UpdateChecker()
    // Single app-wide owner of the staged custom icons: ApplyView needs
    // to count them toward the apply gate (icons alone must be enough
    // to enable Apply), so the stage lives at the root, not inside the
    // tweak list.
    @StateObject private var iconStage = IconStage()
    // Single Control Center client for the whole app.
    @StateObject private var api = KixouAPI()
    @State private var selectedTab: AppTab = .tweaks
    @State private var showAuthSheet = false
    @State private var deepLink: KixouNotificationRoute?
    /// Automatic LAN search: runs when the saved server does not answer, so
    /// moving from the PC hotspot to the Box network reconnects by itself.
    @StateObject private var autoDiscovery = KixouDiscovery()
    @Environment(\.scenePhase) private var scenePhase

    enum AppTab: Hashable {
        case tweaks, console, power, network, more
    }

    init(demoScreen: String? = nil) {
        self.demoScreen = demoScreen
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            MainMenuView(demoScreen: demoScreen)
                .environmentObject(selection)
                .environmentObject(status)
                .environmentObject(iconStage)
                .tabItem { Label("Tweaks", systemImage: "sparkles") }
                .tag(AppTab.tweaks)

            HomeView()
                .tabItem { Label("Console", systemImage: "rectangle.grid.2x2.fill") }
                .tag(AppTab.console)

            PowerView()
                .tabItem { Label("Power", systemImage: "bolt.fill") }
                .tag(AppTab.power)

            NetworkView()
                .tabItem { Label("Network", systemImage: "wifi") }
                .tag(AppTab.network)

            MoreView()
                .tabItem { Label("More", systemImage: "ellipsis.circle.fill") }
                .tag(AppTab.more)
        }
        .tint(KixouTheme.accent)
        .toolbarBackground(.visible, for: .tabBar)
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                if api.authRequired {
                    AuthBanner { showAuthSheet = true }
                        .transition(.move(edge: .top).combined(with: .opacity))
                } else if let error = api.lastError, !api.isConnected {
                    OfflineBanner(message: error)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: api.authRequired)
            .animation(.easeInOut(duration: 0.2), value: api.isConnected)
        }
        .overlay(alignment: .top) { ToastOverlay() }
        .task {
            api.start()
            await updater.check()
            // Give the saved address a moment, then sweep the current network.
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            autoDiscover()
        }
        .onChange(of: selectedTab) { tab in
            // Ask for notification permission only once the user opens a
            // Control Center tab, not on every launch of the tweaks side.
            if tab != .tweaks {
                KixouNotifications.shared.requestAuthorization()
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                api.start()
                autoDiscover()
            } else if phase == .background {
                api.stop()
                autoDiscovery.stop()
            }
        }
        .sheet(isPresented: $showAuthSheet) {
            ConnectionSettingsView()
                .environmentObject(api)
        }
        .sheet(item: $deepLink) { route in
            deepLinkView(route)
                .environmentObject(api)
        }
        .onReceive(NotificationCenter.default.publisher(for: .kixouNotificationRoute)) { note in
            guard let raw = note.object as? String,
                  let route = KixouNotificationRoute(rawValue: raw) else { return }
            open(route)
        }
        .onReceive(autoDiscovery.$services) { services in
            guard !api.isConnected, !showAuthSheet, let best = services.first else { return }
            guard best.host != api.serverHost || String(best.port) != api.serverPort else { return }
            api.serverHost = best.host
            api.serverPort = String(best.port)
            api.applyServerSettings()
            api.showToast("PC found on the network: \(best.host)", tone: .success)
            autoDiscovery.stop()
            Task { _ = await api.testConnection() }
        }
        .alert(item: $updater.available) { update in
            Alert(
                title: Text("New update available"),
                message: Text("WorkSlop \(update.version) is out. You're on \(UpdateChecker.currentVersion).\n\n\(update.notes)"),
                primaryButton: .default(Text("View release")) {
                    UIApplication.shared.open(update.url)
                },
                secondaryButton: .cancel(Text("Later"))
            )
        }
        .kixouShareSheet()
        .environmentObject(api)
        .preferredColorScheme(.light)
    }

    /// Starts a background discovery only when the saved server is unreachable.
    private func autoDiscover() {
        guard !api.isConnected, !showAuthSheet, !autoDiscovery.isSearching else { return }
        autoDiscovery.start()
    }

    private func open(_ route: KixouNotificationRoute) {
        selectedTab = .more
        deepLink = route
    }

    @ViewBuilder
    private func deepLinkView(_ route: KixouNotificationRoute) -> some View {
        switch route {
        case .screen:
            NavigationStack { ScreenView() }
        case .files:
            NavigationStack { FilesView() }
        case .system:
            NavigationStack { SystemView() }
        case .night:
            NavigationStack { NightView() }
        case .energy:
            NavigationStack { EnergyView() }
        }
    }
}
