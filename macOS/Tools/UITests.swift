// Linked only into the UI test binary. All screen data is synthetic, including paths and hosts.
import SwiftUI
import CoreImage
import CoreServices

@main
@MainActor
enum UITests {
    static let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    static let normal = NSSize(width: 962, height: 680)
    static let compact = NSSize(width: 860, height: 590)

    static func render<Content: View>(_ view: Content, name: String, size: NSSize, dark: Bool = false) throws {
        let frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: view)
        host.frame = frame
        window.contentView = host
        window.setContentSize(size)
        window.layoutIfNeeded()
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { fatalError("Missing bitmap") }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard bitmap.pixelsWide >= Int(size.width), bitmap.pixelsHigh >= Int(size.height),
              let png = bitmap.representation(using: .png, properties: [:]), png.count > 6000 else {
            fatalError("Rendering failed: \(name) at \(bitmap.pixelsWide) × \(bitmap.pixelsHigh)")
        }
        try png.write(to: output.appendingPathComponent(name + ".png"))
        window.close()
    }

    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.finishLaunching()
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        if CommandLine.arguments.count > 2, let icon = NSImage(contentsOfFile: CommandLine.arguments[2]) {
            app.applicationIconImage = icon
        }
        let suite = "PeykShare.UITests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = ShareModel(defaults: defaults)
        let shared = Share(id: Share.newID(), name: "Photos", path: "/Users/demo/Pictures/Photos",
                           enabled: true, guest: false, access: Access())
        let publicShare = Share(id: "Transfer", name: "Team Drop", path: "/Users/Shared/Team Drop",
                                enabled: true, guest: true, access: Access(readOnly: false, encrypted: false))
        model.loaded = true
        model.server = ServerSample(time: 1, listening: true, channels: [:])
        model.addresses = Address.addresses(localName: "Studio", interfaces: [("en0", "192.168.1.15")])
        model.selectedHost = "Studio.local"
        model.shares = [shared, publicShare]
        model.selectedID = shared.id
        model.peers = [Peer(address: "192.168.1.24", receivedPerSecond: 1900, sentPerSecond: 4500000)]
        model.mounts = [MountedShare(path: "/Volumes/Work", server: "Office.local")]
        for (language, small) in [(Language.en, false), (.fa, false), (.en, true), (.fa, true)] {
            model.language = language
            let dark = (language == .fa) != small
            model.theme = dark ? .dark : .light
            let size = small ? compact : normal
            for page in Page.allCases {
                model.page = page
                if page == .activity {
                    var history = ActivityHistory(root: shared.path)
                    history.record(path: shared.path + "/Travel/Album.jpg", flags: UInt32(kFSEventStreamEventFlagItemCreated))
                    model.history = history
                }
                let suffix = small ? "-compact" : ""
                try render(RootView().environmentObject(model), name: "\(language.rawValue)-\(page)\(suffix)", size: size, dark: dark)
            }
        }
        model.language = .fa
        model.theme = .light
        model.shares = []
        model.server = ServerSample(time: 1, listening: false, channels: [:])
        model.page = .folders
        try render(RootView().environmentObject(model), name: "fa-empty", size: normal)
        let folder = LocalFolder(path: "/Users/demo/Documents/گزارش", device: 1, inode: 1)
        let review = ReviewSheet(folder: folder).environmentObject(model).environment(\.layoutDirection, .rightToLeft)
            .frame(width: 530, height: 490).background(Color.pane)
        try render(review, name: "fa-review", size: NSSize(width: 530, height: 490))
        let address = Endpoint(host: "Studio.local", share: "عکس #1").smb
        let code = QRCode.image(address)!
        let bitmap = code.cgImage(forProposedRect: nil, context: nil, hints: nil)!
        let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: CIContext(options: [.useSoftwareRenderer: true]),
                                  options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])!
        let matches = detector.features(in: CIImage(cgImage: bitmap)) as? [CIQRCodeFeature]
        guard matches?.first?.messageString == address else { fatalError("QR did not round-trip") }
        print("PASS: rendered 22 offline views in English and Persian; QR decoded to its exact, credential-free SMB URL.")
    }
}
