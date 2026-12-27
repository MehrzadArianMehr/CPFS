// Adapted from Cpfs.Core/Connect/{ConnectAddresses,ConnectValues,GuideTabs}.cs.
import Foundation
import SystemConfiguration

struct Address: Hashable, Identifiable {
    enum Kind { case bonjour, lan, tunnel }
    let host: String
    let kind: Kind
    let adapter: String
    var id: String { host }

    static func addresses(localName: String?, interfaces: [(String, String)]) -> [Address] {
        var result: [Address] = []
        if let localName, !localName.isEmpty {
            result.append(Address(host: localName + ".local", kind: .bonjour, adapter: "Bonjour"))
        }
        for (adapter, ip) in interfaces {
            var raw = in_addr()
            guard inet_pton(AF_INET, ip, &raw) == 1, !result.contains(where: { $0.host == ip }) else { continue }
            let network = UInt32(bigEndian: raw.s_addr)
            guard network >> 24 != 127, network >> 24 != 0, network >> 24 < 224,
                  network >> 16 != 0xa9fe else { continue }
            let tunnel = ["utun", "ppp", "ipsec", "tun", "tap"].contains(where: adapter.hasPrefix)
                || network & 0xffc00000 == 0x64400000 // Tailscale/Headscale's CGNAT range
            result.append(Address(host: ip, kind: tunnel ? .tunnel : .lan, adapter: adapter))
        }
        return result
    }

    static func current() -> [Address] {
        let name = SCDynamicStoreCopyLocalHostName(nil) as String?
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let first else { return addresses(localName: name, interfaces: []) }
        defer { freeifaddrs(first) }
        var interfaces: [(String, String)] = []
        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let info = entry.pointee
            guard info.ifa_flags & UInt32(IFF_UP | IFF_RUNNING) == UInt32(IFF_UP | IFF_RUNNING),
                  info.ifa_flags & UInt32(IFF_LOOPBACK) == 0,
                  let socket = info.ifa_addr, socket.pointee.sa_family == AF_INET else { continue }
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(socket, socklen_t(socket.pointee.sa_len), &buffer, socklen_t(buffer.count),
                              nil, 0, NI_NUMERICHOST) == 0 else { continue }
            interfaces.append((String(cString: info.ifa_name), String(cString: buffer)))
        }
        return addresses(localName: name, interfaces: interfaces)
    }
}

enum Device: String, CaseIterable, Identifiable {
    case ios = "iPhone / iPad", android = "Android", windows = "Windows", mac = "macOS", linux = "Linux"
    var id: String { rawValue }
}

struct Endpoint: Equatable {
    let host: String
    let share: String

    var unc: String { "\\\\\(host)\\\(share)" }
    var smb: String {
        let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return "smb://\(host)/" + (share.addingPercentEncoding(withAllowedCharacters: unreserved) ?? "")
    }

    func text(for device: Device) -> String { device == .windows ? unc : smb }

    /// Parse only an SMB server or one share. Credentials and mounting are handled by Finder.
    static func finderURL(_ input: String) -> URL? {
        var value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("\\\\") {
            let parts = value.dropFirst(2).split(separator: "\\", omittingEmptySubsequences: false)
            guard parts.count == 1 || parts.count == 2 else { return nil }
            value = Endpoint(host: String(parts[0]), share: parts.count == 2 ? String(parts[1]) : "").smb
        }
        guard value.lowercased().hasPrefix("smb://"),
              let components = URLComponents(string: value),
              components.scheme?.lowercased() == "smb", let host = components.host,
              host.range(of: #"\A[A-Za-z0-9][A-Za-z0-9._-]*\z"#, options: .regularExpression) != nil,
              components.user == nil, components.password == nil, components.port == nil,
              components.query == nil, components.fragment == nil else { return nil }
        let path = components.path
        guard !path.contains("\\"), !path.dropFirst().contains("/"), path != "/.", path != "/..",
              !path.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return nil }
        return components.url
    }
}

struct MountedShare: Identifiable, Equatable {
    let path: String
    let server: String
    var id: String { path }
    var name: String { URL(fileURLWithPath: path, isDirectory: true).lastPathComponent }

    // Mount source strings can include a user name. Only retain the server component.
    static func serverName(_ source: String) -> String {
        let authority = source.drop(while: { $0 == "/" }).prefix(while: { $0 != "/" })
        return String(authority.split(separator: "@").last ?? "")
    }

    static func current() -> [MountedShare] {
        // getfsstat with MNT_NOWAIT avoids contacting a sleeping or disconnected file server.
        let size = getfsstat(nil, 0, MNT_NOWAIT)
        guard size > 0 else { return [] }
        var entries = Array<statfs>(repeating: .init(), count: Int(size) + 8)
        let bytes = Int32(entries.count * MemoryLayout<statfs>.stride)
        let count = getfsstat(&entries, bytes, MNT_NOWAIT)
        guard count > 0 else { return [] }
        func field<T>(_ tuple: T) -> String {
            withUnsafeBytes(of: tuple) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
        }
        return entries.prefix(Int(count)).compactMap { mount in
            guard field(mount.f_fstypename) == "smbfs" else { return nil }
            return MountedShare(path: field(mount.f_mntonname), server: serverName(field(mount.f_mntfromname)))
        }.sorted { $0.path < $1.path }
    }
}
