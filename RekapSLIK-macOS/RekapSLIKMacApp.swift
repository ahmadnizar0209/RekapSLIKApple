// macOS entry point: the main window (Start / Processing / Review + pop-ups), the Settings scene
// (Screen 5: SettingsWindowView), menu commands (Cmd-O open, Cmd-E export, Cmd-Down/Up next/previous flag),
// the open panel and drag-and-drop of user-selected files, and the discard question on quit.
import AppKit
import SwiftUI
import UniformTypeIdentifiers
import SLIKEngine

@main
struct RekapSLIKMacApp: App {
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var delegate
    @State private var env: AppEnvironment
    @State private var entitlement: EntitlementService

    init() {
        let store = EntitlementService(productID: AppConfig.macProductID)
        let e = AppEnvironment(platform: MacPlatform(), quota: WeeklyLimitService(purchase: store), purchase: store)
        _env = State(initialValue: e)
        _entitlement = State(initialValue: store)
        MacAppDelegate.environment = e
    }

    var body: some Scene {
        Window(AppConfig.appName, id: "main") {
            MacRootView()
                .environment(env)
                .environment(\.locale, AppLanguage.shared.locale)
                .frame(minWidth: 1100, minHeight: 700)
                .preferredColorScheme(env.settings.appearance == .light ? .light : (env.settings.appearance == .dark ? .dark : nil))
                .task {
                    await entitlement.start()
                    env.quota.refresh()
                }
        }
        .defaultSize(width: 1280, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(Messages.t("X-096")) {
                    if env.router.screen == .start { env.start.showImporter = true } else { env.leaveDocument(.openFile(nil)) }
                }
                    .keyboardShortcut("o", modifiers: .command)
                    .disabled(env.router.screen == .processing)
            }
            CommandGroup(after: .saveItem) {
                Button(Messages.t("X-097")) { env.export.request() }
                    .keyboardShortcut("e", modifiers: .command)
                    .disabled(env.router.screen != .review || env.router.dialog != nil)
            }
            CommandMenu(Messages.t("X-026")) {
                Button(Messages.t("X-098")) { env.review.moveToFlag(forward: true) }
                    .keyboardShortcut(.downArrow, modifiers: .command)
                    .disabled(env.router.screen != .review)
                Button(Messages.t("X-099")) { env.review.moveToFlag(forward: false) }
                    .keyboardShortcut(.upArrow, modifiers: .command)
                    .disabled(env.router.screen != .review)
            }
        }

        // The iDeb page preview: its own window, movable and resizable (opened from the review screen).
        Window("iDeb", id: PageWindow.id) {
            PageWindow()
                .environment(env)
                .environment(\.locale, AppLanguage.shared.locale)
                .preferredColorScheme(env.settings.appearance == .light ? .light : (env.settings.appearance == .dark ? .dark : nil))
        }
        .defaultSize(width: 760, height: 900)
        .defaultPosition(.trailing)
        .windowResizability(.contentMinSize)

        Settings {
            SettingsWindowView(close: { NSApp.keyWindow?.close() })
                .environment(env)
                .environment(\.locale, AppLanguage.shared.locale)
                .frame(width: 820, height: 540)
                .preferredColorScheme(env.settings.appearance == .light ? .light : (env.settings.appearance == .dark ? .dark : nil))
        }
    }
}

/// Window content: the current screen, the pop-up layer and the file importer.
struct MacRootView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        @Bindable var start = env.start
        ZStack {
            switch env.router.screen {
            case .start: StartScreenWide()
            case .processing: ProcessingScreenWide()
            case .review: ReviewScreenWide()
            }
            DialogHost()
        }
        .navigationTitle(windowTitle)
        .toolbar { ToolbarItem(placement: .primaryAction) { if env.router.screen != .review { SettingsGearButton() } } }
        .fileImporter(isPresented: $start.showImporter, allowedContentTypes: [.pdf], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let u = urls.first { env.start.open(u) }
        }
        .onExitCommand { if env.router.dialog == nil, env.export.result != nil { env.export.done() } }
    }

    var windowTitle: String {
        if env.router.screen == .review, let name = env.session.document?.source.fileName { return "\(AppConfig.appName) · \(name)" }
        return AppConfig.appName
    }
}

/// Asks "Hapus rekap ini?" before quitting with an unexported summary.
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static var environment: AppEnvironment?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            guard let env = Self.environment, env.session.needsDiscardPrompt else { return .terminateNow }
            env.leaveDocument(.quit)
            return .terminateCancel
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { Self.environment?.session.clear() }
    }
}
