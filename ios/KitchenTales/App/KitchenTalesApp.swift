import SwiftUI

@main
struct KitchenTalesApp: App {
    @State private var auth = AuthModel()

    init() {
        Theme.applyAppearance()
        NotificationRouter.shared.install()
        WidgetBridge.install()
    }

    var body: some Scene {
        WindowGroup {
            AppRoot()
                .environment(auth)
                .tint(Theme.accent)
                .environment(\.locale, Locale(identifier: "ro_RO"))
                .onOpenURL { url in
                    // kitchentales://cook/<step>: "Pasul 4" on the cooking timer's Live Activity.
                    if url.host == "cook", let step = Int(url.lastPathComponent) {
                        CookTimers.live?.requestedStep = step
                        return
                    }
                    if let command = AppCommands.command(for: url) { AppCommands.shared.pending = command }
                }
        }
    }
}

/// Login until there is a session, then the tabs.
struct AppRoot: View {
    @Environment(AuthModel.self) private var auth

    var body: some View {
        Group {
            switch auth.state {
            case .starting:
                PaperBackground()
            case .signedOut:
                LoginView()
                    .transition(.opacity)
            case .signedIn:
                if let screen = LaunchOptions.screen, screen.hasPrefix("share-") {
                    ShareCardDemo(screen: screen)
                } else {
                    RootView()
                        .transition(.opacity)
                }
            }
        }
        #if DEBUG
        .preferredColorScheme(LaunchOptions.demoAppearance)
        #endif
        .animation(.easeInOut(duration: 0.35), value: auth.state)
        .onChange(of: auth.state) { if auth.state == .signedOut { WidgetSync.clear() } }
        .task { await auth.start() }
    }
}

/// Launch arguments used by the simulator screenshots in CI, e.g. `-tab profile -screen catalog`.
/// Passing `-key value` on launch puts the value into UserDefaults under `key`.
enum LaunchOptions {
    /// `-tab <name>`: the tab to open (a recipes tab or a stories tab, by its raw value).
    static var tab: String? { UserDefaults.standard.string(forKey: "tab") }
    /// `-area recipes|stories`: the side to open.
    static var area: AppArea? { UserDefaults.standard.string(forKey: "area").flatMap(AppArea.init(rawValue:)) }
    static var screen: String? { UserDefaults.standard.string(forKey: "screen") }
    /// `-still YES`: the pictures on top of Azi and Povești do not change by themselves, so a UI
    /// test does not wait for them.
    static var still: Bool { UserDefaults.standard.bool(forKey: "still") }

    #if DEBUG
    /// Optional simulator override. Ordinary launches follow the system.
    static var demoAppearance: ColorScheme? {
        guard demoAccount != nil else { return nil }
        switch UserDefaults.standard.string(forKey: "kt-qa-appearance") {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }
    #endif

    /// `-demo 1`: a made-up signed-in account, so screenshots can show the app without a real
    /// sign-in. Only in debug builds; TestFlight builds ignore it.
    static var demoAccount: Account? {
        #if DEBUG
        guard UserDefaults.standard.bool(forKey: "demo") else { return nil }
        return Account(user: "demo", email: "sorin@exemplu.ro", name: "Sorin", groups: ["space-demo", "admins", "everyone"])
        #else
        return nil
        #endif
    }
}
