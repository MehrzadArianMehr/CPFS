import CoreServices
import Foundation

struct TestFailure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

@main
enum Tests {
    static var checks = 0

    static func check(_ condition: @autoclosure () throws -> Bool, _ message: String,
                      line: Int = #line) throws {
        guard try condition() else { throw TestFailure("Line \(line): \(message)") }
        checks += 1
    }

    static func rejects(_ problem: ShareProblem, _ action: () throws -> Void, line: Int = #line) throws {
        do {
            try action()
            throw TestFailure("Line \(line): expected \(problem)")
        } catch let error as ShareProblem {
            try check(error == problem, "unexpected error: \(error)", line: line)
        }
    }

    static func main() {
        do {
            try namesAndLocations()
            try inventory()
            try connections()
            try monitoring()
            try localIntegration()
            print("Passed \(checks) checks.")
        } catch {
            print("FAIL: \(error)")
            exit(1)
        }
    }

    static func namesAndLocations() throws {
        for value in ["Export", "Fotos-2026", "Share_01", "My.Art", String(repeating: "a", count: 80)] {
            try check(ShareChange.validName(value), "valid share name")
        }
        for value in ["", "-r", ".", "..", ".env", "bad/", "foo bar", "foo.", "A$", "λ", "A\n", "a;id",
                      String(repeating: "a", count: 81)] {
            try check(!ShareChange.validName(value), "invalid share name")
        }
        let home = "/Users/member"
        for path in ["/", "/Users", home, home + "/Documents", "/Users/other/Work", "/Volumes", "/Volumes/Disk",
                     "/Applications/Thing.app", "/private/etc", home + "/.ssh", home + "/library/Mail",
                     home + "/Photos.photoslibrary/Private", home + "/Work/../Other", home + "/Notes\nA",
                     "/Users/Shared", home + "/Work/.secret", home + "/Test\u{202E}txt"] {
            try check(!LocalFolder.permitted(path, home: home), "refuse protected folder")
        }
        for path in [home + "/Projects", home + "/Documents/Receipts", "/Users/Shared/Tools", "/Volumes/SSD/فایل"] {
            try check(LocalFolder.permitted(path, home: home), "allow dedicated folder")
        }
    }

    static func inventory() throws {
        let data = Data(#"{"Existing":{"path":"/Users/Shared/Work","smb_guest_access":1,"smb_name":"Team","smb_read_only":0,"smb_sealed":1,"smb_shared":1}}"#.utf8)
        let list = try Share.readList(data)
        try check(list.count == 1 && list[0].name == "Team" && list[0].id == "Existing", "record and SMB names")
        try check(list[0].guest && list[0].enabled && list[0].access.encrypted && !list[0].access.readOnly, "SMB flags")
        try check(try Share.readList(Data("{}".utf8)).isEmpty, "no shares")
        try check(try Share.readList(Data("\nNo share point records.\n".utf8)).isEmpty, "fresh Mac with no shares")
        for input in ["", "[]", "{\"test\":{\"path\":\"/tmp\"}}", "unknown"] {
            try rejects(.unreadableList) { _ = try Share.readList(Data(input.utf8)) }
        }
        let folder = LocalFolder(path: "/Users/Shared/Workshop", device: 1, inode: 20)
        let id = Share.newID()
        func create(_ name: String, _ path: String? = nil) -> ShareChange {
            .create(folder: path.map { LocalFolder(path: $0, device: 1, inode: 2) } ?? folder,
                    name: name, access: Access(), id: id)
        }
        try rejects(.duplicateName) { try create("team").check(against: list) }
        try rejects(.duplicateName) { try create("EXISTING").check(against: list) }
        for path in ["/Users/Shared/Work", "/users/shared/work/nested", "/Users/Shared"] {
            try rejects(.overlappingFolder) { try create("New", path).check(against: list) }
        }
        try rejects(.unmanaged) { try ShareChange.remove(list[0]).check(against: list) }
        try rejects(.unmanaged) { try ShareChange.update(list[0], Access()).check(against: list) }
        let change = create("New")
        try change.check(against: list)
        let wanted = change.target
        let different = create("Other").target
        try rejects(.changed) { try ShareChange.remove(wanted).check(against: [different]) }
        try rejects(.changed) { try ShareChange.update(wanted, Access()).check(against: []) }
        try check(change.verified(in: [wanted]), "verify creation")
        try check(!change.verified(in: [different]), "reject a mismatched write")
        try check(ShareChange.remove(wanted).verified(in: list), "verify removal")
        try check(!ShareChange.remove(wanted).verified(in: [different]), "reused record id")
        try check(try ShareChange.remove(wanted).prepare(against: [wanted]).arguments == ["-r", id], "remove only one record")
    }

    static func connections() throws {
        let addresses = Address.addresses(localName: "Desk", interfaces: [
            ("lo0", "127.0.0.1"), ("en0", "169.254.1.1"), ("en1", "0.0.0.0"), ("en1", "bad"),
            ("en0", "10.0.0.8"), ("en1", "10.0.0.8"), ("en2", "100.64.0.1"), ("utun5", "10.0.7.4"),
            ("en3", "100.128.1.2"), ("en4", "224.0.0.1")
        ])
        try check(addresses.map(\.host) == ["Desk.local", "10.0.0.8", "100.64.0.1", "10.0.7.4", "100.128.1.2"], "address order")
        try check(addresses.map(\.kind) == [.bonjour, .lan, .tunnel, .tunnel, .lan], "adapter type")
        let endpoint = Endpoint(host: "Desk.local", share: "My Files #1")
        try check(endpoint.smb == "smb://Desk.local/My%20Files%20%231", "SMB URL escaping")
        try check(endpoint.text(for: .windows) == #"\\Desk.local\My Files #1"#, "Windows path")
        try check(Endpoint.finderURL(endpoint.unc)?.absoluteString == endpoint.smb, "Finder UNC conversion")
        try check(Endpoint.finderURL("smb://10.0.0.8") != nil, "server only")
        try check(Endpoint.finderURL(Endpoint(host: "Desk", share: "عکس").smb)?.path == "/عکس", "UTF-8")
        for bad in ["https://example.test", "file:///etc", "smb://user:pass@server/share", "smb://user@server",
                    "smb://server/../bad", "smb://server/%2F", "smb://server/a?b", "smb://server/a#b",
                    "smb://server/%00", "smb://server:8080/a", "smb:///a", #"\\server\a\b"#] {
            try check(Endpoint.finderURL(bad) == nil, "reject unsupported Finder input")
        }
        try check(MountedShare.serverName("//user:secret@files.local/share") == "files.local", "redact mount credentials")
    }

    static func monitoring() throws {
        let initial = """
        tcp46 0 0 *.445 *.* LISTEN 0 0
        tcp4 0 0 10.1.1.2.445 10.1.1.3.400 ESTABLISHED 100 200
        tcp4 0 0 10.1.1.2.445 10.1.1.3.401 ESTABLISHED 20 50
        tcp4 0 0 10.1.1.2.58080 10.1.1.4.445 ESTABLISHED 100 200
        tcp4 0 0 10.1.1.2.1445 10.1.1.5.400 ESTABLISHED 100 200
        """
        let before = ServerSample.parse(initial, time: 4)
        let later = ServerSample.parse(initial.replacingOccurrences(of: "100 200", with: "200 500"), time: 6)
        let peers = later.peers(since: before)
        try check(before.listening && before.channels.count == 2 && peers.count == 1, "only inbound SMB sockets")
        try check(peers[0].receivedPerSecond == 50 && peers[0].sentPerSecond == 150, "transfer rates")
        try check(later.peers(since: nil)[0].sentPerSecond == nil, "no fabricated first sample")
        let reset = ServerSample.parse(initial, time: 10)
        try check(reset.peers(since: later)[0].sentPerSecond == nil, "reset counters")
        var history = ActivityHistory(root: "/work")
        let start = Date()
        history.record(path: "/workspace/other", flags: UInt32(kFSEventStreamEventFlagItemCreated), time: start)
        history.record(path: "/work/.private/a", flags: UInt32(kFSEventStreamEventFlagItemCreated), time: start)
        try check(history.rows.isEmpty, "watcher scope")
        history.record(path: "/work/files/one", flags: UInt32(kFSEventStreamEventFlagItemCreated), time: start)
        history.record(path: "/work/files/one", flags: UInt32(kFSEventStreamEventFlagItemModified), time: start)
        try check(history.rows.count == 1 && history.rows[0].kind == .added && history.rows[0].path == "files/one", "merge writes")
        for i in 1...150 {
            history.record(path: "/work/\(i)", flags: UInt32(kFSEventStreamEventFlagItemRemoved), time: start)
        }
        try check(history.rows.count == 100 && history.rows.first?.path == "150", "bound memory")
        history.expire(now: start.addingTimeInterval(1801))
        try check(history.rows.isEmpty, "expire old events")
    }

    static func localIntegration() throws {
        let initial = try SystemTool.shares()
        print("Read the system sharing inventory (\(initial.count) records).")
        _ = try ServerSample.current()
        _ = Address.current()
        _ = MountedShare.current()
        let fm = FileManager.default
        let url = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
            .appendingPathComponent("PeykShare's Test $(false) \(UUID())", isDirectory: true)
        try fm.createDirectory(at: url, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: url) }
        let folder = try LocalFolder.inspect(url)
        let change = ShareChange.create(folder: folder, name: "PeykTest", access: Access(), id: Share.newID())
        let plan = try change.prepare(against: [])
        try check(plan.arguments == ["-a", url.path, "-n", change.target.id, "-S", "PeykTest",
                                     "-s", "001", "-g", "000", "-R", "1", "-E", "1"], "secure defaults")
        // Test the actual argv escaping and inode guard without elevation or calling sharing(8).
        let echo = SystemTool.authorizationScript
            .replacingOccurrences(of: "exec /usr/sbin/sharing", with: "exec /usr/bin/printf '%s\\\\n'")
            .replacingOccurrences(of: " with administrator privileges", with: "")
        let response = try SystemTool.run("/usr/bin/osascript", ["-e", echo, "--"] + SystemTool.authorizationArguments(plan))
        try check(String(decoding: response, as: UTF8.self).split(whereSeparator: \.isNewline).map(String.init) == plan.arguments,
                  "AppleScript argument round-trip")
        let link = url.appendingPathComponent("alias", isDirectory: true)
        try fm.createSymbolicLink(at: link, withDestinationURL: url)
        try rejects(.unsafeFolder) { _ = try LocalFolder.inspect(link) }
        try fm.removeItem(at: link)
        try folderEvents(url)
        print("Verified argument quoting, folder identity and live FSEvents.")
        if ProcessInfo.processInfo.environment["PEYK_TEST_SHARING"] == "github-hosted" {
            try hostedShareLifecycle(folder)
        }
    }

    static func folderEvents(_ root: URL) throws {
        var detected = false
        let file = root.appendingPathComponent("event-check")
        guard let watch = FolderWatch(path: root.path, receive: { events in
            if events.contains(where: { $0.0 == file.path }) { detected = true }
        }) else { throw TestFailure("FSEvents stream unavailable") }
        try withExtendedLifetime(watch) {
            try Data("test".utf8).write(to: file)
            let deadline = Date().addingTimeInterval(6)
            while !detected && Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            }
            try check(detected, "live FSEvents delivery")
            try FileManager.default.removeItem(at: file)
        }
    }

    /// Only the dedicated job on an ephemeral GitHub-hosted Mac opts in to this test.
    /// The app has no sudo path. The empty test folder is removed by localIntegration.
    static func hostedShareLifecycle(_ folder: LocalFolder) throws {
        let env = ProcessInfo.processInfo.environment
        guard env["GITHUB_ACTIONS"] == "true", env["RUNNER_OS"] == "macOS",
              let root = env["GITHUB_WORKSPACE"], folder.path.hasPrefix(root + "/macOS/"),
              try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty
        else { throw TestFailure("Not an isolated macOS runner") }
        let create = ShareChange.create(folder: folder, name: "Check" + UUID().uuidString.prefix(8),
                                        access: Access(), id: Share.newID())
        func perform(_ change: ShareChange) throws {
            let plan = try change.prepare(against: SystemTool.shares())
            _ = try SystemTool.run("/usr/bin/sudo", ["-n", "/usr/sbin/sharing"] + plan.arguments)
            let after = try SystemTool.shares()
            if !change.verified(in: after) {
                print("Unexpected test record:", after.filter { $0.path == folder.path })
                throw TestFailure("Could not verify sharing(8) change")
            }
        }
        defer {
            if let leftover = try? SystemTool.shares().first(where: { $0.path == folder.path && $0.id == create.target.id }) {
                try? perform(.remove(leftover))
            }
        }
        try perform(create)
        let updated = ShareChange.update(create.target, Access(readOnly: false, encrypted: true))
        try perform(updated)
        try perform(.remove(updated.target))
        try check(FileManager.default.fileExists(atPath: folder.path), "removing a share keeps the folder")
        print("Verified creation, editing and removal with the system SMB share registry.")
    }
}
