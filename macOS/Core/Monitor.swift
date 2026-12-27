// Adapted from Cpfs.Core/Monitor/{FolderActivity,MonitorMath}.cs.
import CoreServices
import Foundation

struct Peer: Identifiable {
    let address: String
    let receivedPerSecond: Double?
    let sentPerSecond: Double?
    var id: String { address }
}

struct ServerSample {
    struct Channel {
        let host: String
        let received: UInt64?
        let sent: UInt64?
    }

    let time: TimeInterval
    let listening: Bool
    let channels: [String: Channel]

    // macOS netstat -anbW: protocol, queues, local, foreign, state, rxbytes, txbytes.
    // Inspect only the local server port. Outbound Finder connections are separate.
    static func parse(_ output: String, time: TimeInterval) -> ServerSample {
        var listening = false
        var channels: [String: Channel] = [:]
        for line in output.split(whereSeparator: \.isNewline) {
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard fields.count >= 6, fields[0].hasPrefix("tcp"), fields[3].hasSuffix(".445") else { continue }
            if fields[5] == "LISTEN" { listening = true }
            guard fields[5] == "ESTABLISHED", let end = fields[4].lastIndex(of: ".") else { continue }
            let host = String(fields[4][..<end])
            let key = "\(fields[3]) \(fields[4])"
            channels[key] = Channel(
                host: host.hasPrefix("::ffff:") ? String(host.dropFirst(7)) : host,
                received: fields.count > 6 ? UInt64(fields[6]) : nil,
                sent: fields.count > 7 ? UInt64(fields[7]) : nil
            )
        }
        return ServerSample(time: time, listening: listening, channels: channels)
    }

    static func current() throws -> ServerSample {
        let output = try SystemTool.run("/usr/sbin/netstat", ["-anbW", "-p", "tcp"])
        return parse(String(decoding: output, as: UTF8.self), time: ProcessInfo.processInfo.systemUptime)
    }

    func peers(since previous: ServerSample?) -> [Peer] {
        Dictionary(grouping: channels, by: { $0.value.host }).map { host, entries in
            func rate(_ key: KeyPath<Channel, UInt64?>) -> Double? {
                guard let previous, time > previous.time else { return nil }
                var total: Double = 0
                for (id, channel) in entries {
                    guard let prior = previous.channels[id]?[keyPath: key],
                          let value = channel[keyPath: key], value >= prior else { return nil }
                    total += Double(value - prior)
                }
                return total / (time - previous.time)
            }
            return Peer(address: host, receivedPerSecond: rate(\.received), sentPerSecond: rate(\.sent))
        }.sorted { $0.address < $1.address }
    }
}

struct FolderEvent: Identifiable, Equatable {
    enum Kind { case added, changed, renamed, removed, missed }
    let id = UUID()
    let kind: Kind
    let path: String
    var time: Date
}

struct ActivityHistory {
    let root: String
    private(set) var rows: [FolderEvent] = []

    mutating func record(path full: String, flags: FSEventStreamEventFlags, time: Date = Date()) {
        func contains(_ mask: Int) -> Bool { flags & UInt32(mask) != 0 }
        if contains(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagUserDropped
                    | kFSEventStreamEventFlagKernelDropped | kFSEventStreamEventFlagRootChanged) {
            if rows.first?.kind != .missed { insert(FolderEvent(kind: .missed, path: "", time: time)) }
            return
        }
        guard full.hasPrefix(root + "/") else { return }
        let path = String(full.dropFirst(root.count + 1))
        guard !path.isEmpty, !path.split(separator: "/").contains(where: { $0.hasPrefix(".") }) else { return }
        let kind: FolderEvent.Kind
        if contains(kFSEventStreamEventFlagItemRemoved) { kind = .removed }
        else if contains(kFSEventStreamEventFlagItemRenamed) { kind = .renamed }
        else if contains(kFSEventStreamEventFlagItemCreated) { kind = .added }
        else if contains(kFSEventStreamEventFlagItemModified) && !contains(kFSEventStreamEventFlagItemIsDir) {
            kind = .changed
        } else { return }
        if let i = rows.firstIndex(where: { $0.path == path }), time.timeIntervalSince(rows[i].time) < 1.5,
           (rows[i].kind == kind || (kind == .changed && rows[i].kind == .added)) {
            var recent = rows.remove(at: i)
            recent.time = time
            insert(recent)
            return
        }
        insert(FolderEvent(kind: kind, path: path, time: time))
    }

    private mutating func insert(_ event: FolderEvent) {
        rows.insert(event, at: 0)
        if rows.count > 100 { rows.removeLast(rows.count - 100) }
    }

    mutating func expire(now: Date = Date()) {
        rows.removeAll { now.timeIntervalSince($0.time) > 30 * 60 }
    }
}

/// File events stay in memory. An active stream is scoped to the user's selected folder.
final class FolderWatch {
    private final class Sink {
        let receive: ([(String, FSEventStreamEventFlags)]) -> Void
        init(receive: @escaping ([(String, FSEventStreamEventFlags)]) -> Void) { self.receive = receive }
    }

    private var stream: FSEventStreamRef?

    init?(path: String, receive: @escaping ([(String, FSEventStreamEventFlags)]) -> Void) {
        let sink = Sink(receive: receive)
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(sink).toOpaque(),
            retain: { info in
                guard let info else { return nil }
                _ = Unmanaged<Sink>.fromOpaque(info).retain()
                return info
            },
            release: { info in
                if let info { Unmanaged<Sink>.fromOpaque(info).release() }
            },
            copyDescription: nil
        )
        let flags = UInt32(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagWatchRoot
                           | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer)
        let created = withExtendedLifetime(sink) {
            FSEventStreamCreate(nil, { _, info, count, paths, flags, _ in
                guard let info,
                      let names = Unmanaged<NSArray>.fromOpaque(paths).takeUnretainedValue() as? [String],
                      names.count == count else { return }
                let sink = Unmanaged<Sink>.fromOpaque(info).takeUnretainedValue()
                sink.receive(names.enumerated().map { ($0.element, flags[$0.offset]) })
            }, &context, [path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.6, flags)
        }
        guard let created else { return nil }
        FSEventStreamSetDispatchQueue(created, .main)
        guard FSEventStreamStart(created) else {
            FSEventStreamInvalidate(created)
            FSEventStreamRelease(created)
            return nil
        }
        stream = created
    }

    deinit {
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
    }
}
