import SwiftUI

enum Page: CaseIterable {
    case folders, guide, activity, drives, settings
    var title: Phrase {
        switch self {
        case .folders: return .folders
        case .guide: return .guide
        case .activity: return .monitor
        case .drives: return .drives
        case .settings: return .settings
        }
    }
    var icon: String {
        switch self {
        case .folders: return "folder.fill"
        case .guide: return "qrcode"
        case .activity: return "waveform.path.ecg"
        case .drives: return "externaldrive.connected.to.line.below.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

enum Theme: String, CaseIterable {
    case system, light, dark
    var scheme: ColorScheme? { self == .system ? nil : (self == .light ? .light : .dark) }
    var label: Phrase { self == .system ? .system : (self == .light ? .light : .dark) }
}

enum Dialog: Identifiable {
    case new(LocalFolder), edit(Share), remove(Share), eject(MountedShare)
    var id: String {
        switch self {
        case .new(let folder): return "new:\(folder.path)"
        case .edit(let share): return "edit:\(share.id)"
        case .remove(let share): return "stop:\(share.id)"
        case .eject(let mount): return "eject:\(mount.id)"
        }
    }
}

private struct Snapshot {
    let shares: [Share]?
    let server: ServerSample?
    let addresses: [Address]
    let mounts: [MountedShare]

    static func read() -> Snapshot {
        Snapshot(shares: try? SystemTool.shares(), server: try? ServerSample.current(),
                 addresses: Address.current(), mounts: MountedShare.current())
    }
}

@MainActor
final class ShareModel: ObservableObject {
    private let defaults: UserDefaults
    private var timer: Timer?
    private var generation = 0
    private var watcher: FolderWatch?

    @Published var language: Language { didSet { defaults.set(language.rawValue, forKey: "language") } }
    @Published var theme: Theme { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    @Published var showsMenu: Bool { didSet { defaults.set(showsMenu, forKey: "menuBar") } }
    @Published var device: Device { didSet { defaults.set(device.rawValue, forKey: "device") } }
    @Published var page: Page = .folders { didSet { if page != .activity { stopWatching() } } }
    @Published var dialog: Dialog?
    @Published var errorMessage: String?
    @Published var refreshing = false
    @Published var busy = false
    @Published var loaded = false
    @Published var failed = false
    @Published var shares: [Share] = []
    @Published var addresses: [Address] = []
    @Published var mounts: [MountedShare] = []
    @Published var server: ServerSample?
    @Published var peers: [Peer] = []
    @Published var history: ActivityHistory?
    @Published var selectedID = "" { didSet { if oldValue != selectedID { stopWatching() } } }
    @Published var selectedHost = ""

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        language = Language(rawValue: defaults.string(forKey: "language") ?? "") ?? .preferred
        theme = Theme(rawValue: defaults.string(forKey: "theme") ?? "") ?? .system
        device = Device(rawValue: defaults.string(forKey: "device") ?? "") ?? .ios
        showsMenu = defaults.bool(forKey: "menuBar")
    }

    var t: Language { language }
    var enabledShares: [Share] { shares.filter(\.enabled) }
    var selected: Share? { enabledShares.first { $0.id == selectedID } ?? enabledShares.first }
    var currentHost: String? { addresses.first { $0.host == selectedHost }?.host ?? addresses.first?.host }
    var status: Phrase {
        guard let server else { return loaded ? .serviceError : .serviceUnknown }
        return server.listening ? .serviceOn : .serviceOff
    }
    var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0" }

    func start() {
        refresh()
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.showsMenu || NSApplication.shared.isActive else { return }
                self.refresh()
            }
        }
        timer?.tolerance = 0.6
    }

    func refresh() {
        guard !busy && !refreshing else { return }
        refreshing = true
        let current = generation
        Task {
            let snapshot = await Task.detached(priority: .utility) { Snapshot.read() }.value
            guard current == generation else { return }
            refreshing = false
            loaded = true
            failed = snapshot.shares == nil
            shares = snapshot.shares ?? []
            addresses = snapshot.addresses
            mounts = snapshot.mounts
            peers = snapshot.server?.peers(since: server) ?? []
            server = snapshot.server
            selectedID = selected?.id ?? ""
            selectedHost = currentHost ?? ""
            if let history, history.root != selected?.path { stopWatching() }
            history?.expire()
        }
    }

    func showSharingSettings() {
        let pane = URL(string: "x-apple.systempreferences:com.apple.Sharing-Settings.extension")!
        if !NSWorkspace.shared.open(pane) {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preferences.sharing")!)
        }
    }

    func chooseFolder() {
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.canCreateDirectories = true
        picker.allowsMultipleSelection = false
        picker.resolvesAliases = false
        picker.message = t[.choosePrompt]
        guard picker.runModal() == .OK, let url = picker.url else { return }
        do {
            let folder = try LocalFolder.inspect(url)
            dialog = .new(folder)
        } catch { present(error) }
    }

    func guide(for share: Share) {
        selectedID = share.id
        page = .guide
    }

    func apply(_ change: ShareChange) {
        guard !busy else { return }
        dialog = nil
        busy = true
        generation += 1
        refreshing = false
        Task {
            defer {
                busy = false
                refresh()
            }
            do {
                shares = try await Task.detached(priority: .userInitiated) { try SystemTool.apply(change) }.value
                if case .create = change { guide(for: change.target) }
            } catch { present(error) }
        }
    }

    func connect(_ input: String) {
        guard let url = Endpoint.finderURL(input) else {
            errorMessage = t[.invalidURL]
            return
        }
        if !NSWorkspace.shared.open(url) { errorMessage = t[.invalidURL] }
    }

    func disconnect(_ drive: MountedShare) {
        dialog = nil
        guard MountedShare.current().contains(drive) else {
            errorMessage = t[.stale]
            refresh()
            return
        }
        busy = true
        let url = URL(fileURLWithPath: drive.path, isDirectory: true)
        FileManager.default.unmountVolume(at: url, options: []) { [weak self] error in
            Task { @MainActor in
                self?.busy = false
                if let error { self?.present(error) }
                self?.refresh()
            }
        }
    }

    func watch(_ enabled: Bool) {
        stopWatching()
        guard enabled, let path = selected?.path else { return }
        guard FileManager.default.isReadableFile(atPath: path) else {
            errorMessage = t[.unavailableFolder]
            return
        }
        history = ActivityHistory(root: path)
        watcher = FolderWatch(path: path) { [weak self] events in
            guard let self, var current = self.history, current.root == path else { return }
            for (file, flags) in events { current.record(path: file, flags: flags) }
            self.history = current
        }
        if watcher == nil {
            history = nil
            errorMessage = t[.unavailableFolder]
        }
    }

    func stopWatching() {
        watcher = nil
        history = nil
    }

    func present(_ error: Error) {
        if let issue = error as? ShareProblem {
            if issue != .cancelled { errorMessage = t.message(issue) }
        } else { errorMessage = error.localizedDescription }
    }
}
