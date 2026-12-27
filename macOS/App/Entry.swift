import SwiftUI

enum Platform {
    #if arch(arm64)
    static let architecture = "arm64"
    #elseif arch(x86_64)
    static let architecture = "x86_64"
    #else
    #error("PeykShare supports Intel and Apple Silicon Macs")
    #endif
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !UserDefaults.standard.bool(forKey: "menuBar")
    }
}

struct Tray: View {
    @EnvironmentObject var model: ShareModel
    @Environment(\.openWindow) var openWindow

    var body: some View {
        Text(model.t[model.status])
        Divider()
        Button(model.t[.openApp]) {
            openWindow(id: "main")
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
        if let share = model.selected {
            Button(model.t[.openFinder]) {
                NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: share.path)
            }
            if let host = model.currentHost {
                Button(model.t[.copyURL]) { Clipboard.copy(Endpoint(host: host, share: share.name).smb) }
            }
        }
        Divider()
        Button(model.t[.quit]) { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
    }
}

struct PeykShareApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = ShareModel()

    var body: some Scene {
        Window("PeykShare", id: "main") {
            RootView()
                .environmentObject(model)
                .onAppear { model.start() }
                .onDisappear { model.stopWatching() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.refresh()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 962, height: 680)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button(model.t[.settings] + "…") { model.page = .settings }.keyboardShortcut(",")
            }
        }
        MenuBarExtra("PeykShare", systemImage: "folder.badge.person.crop", isInserted: $model.showsMenu) {
            Tray().environmentObject(model)
        }
    }
}

#if !UI_TESTS
@main
enum Entry {
    @MainActor static func main() {
        if CommandLine.arguments.dropFirst().first == "--self-test" {
            selfTest()
            return
        }
        PeykShareApp.main()
    }

    // Nothing here writes shares, requests authorization or prints personal paths or addresses.
    private static func selfTest() {
        guard Bundle.main.url(forResource: "AppIcon", withExtension: "icns") != nil,
              Bundle.main.url(forResource: "LICENSE", withExtension: "txt") != nil,
              Bundle.main.object(forInfoDictionaryKey: "CFBundleLocalizations") as? [String] == ["en", "fa"],
              Language.allCases.map(\.rawValue) == ["en", "fa"], QRCode.image("smb://test.local/Shared") != nil,
              Language.allCases.allSatisfy({ lang in Phrase.allCases.allSatisfy({ !lang[$0].isEmpty }) })
        else {
            print("FAIL: bundle resources, localization or QR encoding")
            exit(1)
        }
        do {
            _ = try SystemTool.shares()
            _ = try ServerSample.current()
            _ = Address.current()
            _ = MountedShare.current()
        } catch {
            print("FAIL: could not read macOS sharing or socket information")
            exit(1)
        }
        print("PASS: PeykShare \(Platform.architecture) · bundle, QR, languages and read-only system checks")
    }
}
#endif
