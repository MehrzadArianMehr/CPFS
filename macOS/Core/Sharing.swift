// Native counterpart of Cpfs.Core/Validation and Planning. See ../LICENSE in the repository.
import Foundation

enum ShareProblem: Error, Equatable {
    case invalidName, unsafeFolder, unavailableFolder, duplicateName, overlappingFolder
    case unmanaged, changed, unreadableList, unverified, cancelled, command(String)
}

struct Access: Equatable {
    var readOnly = true
    var encrypted = true

    // The guest flag must always be explicit: sharing(8) otherwise defaults to guest access.
    var flags: [String] {
        ["-s", "001", "-g", "000", "-R", readOnly ? "1" : "0", "-E", encrypted ? "1" : "0"]
    }
}

struct Share: Identifiable, Equatable {
    let id: String       // local record name, not necessarily the name seen over SMB
    let name: String
    let path: String
    let enabled: Bool
    let guest: Bool
    let access: Access

    private static let prefix = "PeykShare-"
    static func newID() -> String { prefix + UUID().uuidString }

    var managed: Bool {
        id.hasPrefix(Self.prefix) && UUID(uuidString: String(id.dropFirst(Self.prefix.count))) != nil
    }

    static func readList(_ data: Data) throws -> [Share] {
        // On a fresh macOS installation sharing(8) can emit a plain-text sentinel even with -f json.
        if String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) == "No share point records." {
            return []
        }
        guard let records = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]] else {
            throw ShareProblem.unreadableList
        }
        return try records.map { id, fields in
            func flag(_ key: String) throws -> Bool {
                switch fields[key].map({ String(describing: $0) }) {
                case "0", "false": return false
                case "1", "true": return true
                default: throw ShareProblem.unreadableList
                }
            }
            guard !id.isEmpty, let path = fields["path"] as? String, path.hasPrefix("/"),
                  let name = fields["smb_name"] as? String, !name.isEmpty else {
                throw ShareProblem.unreadableList
            }
            return try Share(
                id: id, name: name, path: path, enabled: flag("smb_shared"), guest: flag("smb_guest_access"),
                access: Access(readOnly: flag("smb_read_only"), encrypted: flag("smb_sealed"))
            )
        }.sorted { a, b in
            if a.managed != b.managed { return a.managed }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }
}

struct LocalFolder: Equatable {
    let path: String
    let device: Int32
    let inode: UInt64

    // Allow dedicated directories inside this user's home, Shared, or a mounted local disk.
    // A home, volume, well-known personal folder or protected system tree is too broad.
    static func permitted(_ path: String, home: String) -> Bool {
        let value = path.lowercased()
        let home = home.lowercased()
        let parts = value.split(separator: "/")
        guard path.hasPrefix("/"), !path.contains("//"), !path.hasSuffix("/"),
              !path.unicodeScalars.contains(where: {
                  CharacterSet.controlCharacters.contains($0) || (0x202a...0x202e).contains($0.value)
              }),
              !parts.contains(where: {
                  $0.hasPrefix(".") || $0 == "library" || $0.hasSuffix(".app")
                      || $0.hasSuffix(".photoslibrary") || $0.hasSuffix(".keychain-db")
              }) else { return false }
        if value.hasPrefix(home + "/") {
            let relative = value.dropFirst(home.count + 1)
            return !["desktop", "documents", "downloads", "music", "movies", "pictures",
                     "applications", "public", "sites"].contains(String(relative))
        }
        if value.hasPrefix("/users/shared/") { return true }
        return value.hasPrefix("/volumes/") && parts.count >= 3
    }

    static func inspect(_ url: URL) throws -> LocalFolder {
        let fm = FileManager.default
        let canonical = url.resolvingSymlinksInPath().standardizedFileURL
        let home = fm.homeDirectoryForCurrentUser.resolvingSymlinksInPath().standardizedFileURL
        guard url.isFileURL, canonical.path == url.standardizedFileURL.path,
              permitted(canonical.path, home: home.path) else { throw ShareProblem.unsafeFolder }
        var metadata = stat()
        guard lstat(canonical.path, &metadata) == 0, (metadata.st_mode & S_IFMT) == S_IFDIR,
              fm.isReadableFile(atPath: canonical.path),
              let info = try? canonical.resourceValues(forKeys: [.volumeIsLocalKey, .isVolumeKey, .isPackageKey]),
              info.volumeIsLocal == true, info.isVolume != true, info.isPackage != true
        else { throw ShareProblem.unavailableFolder }
        return LocalFolder(path: canonical.path, device: metadata.st_dev, inode: metadata.st_ino)
    }
}

enum ShareChange: Equatable {
    case create(folder: LocalFolder, name: String, access: Access, id: String)
    case update(Share, Access)
    case remove(Share)

    var target: Share {
        switch self {
        case let .create(folder, name, access, id):
            return Share(id: id, name: name, path: folder.path, enabled: true, guest: false, access: access)
        case let .update(old, access):
            return Share(id: old.id, name: old.name, path: old.path, enabled: true, guest: false, access: access)
        case let .remove(old): return old
        }
    }

    static func validName(_ value: String) -> Bool {
        // CPFS's portable share name, with option-like names and dot components excluded.
        value.range(of: #"\A[A-Za-z0-9][A-Za-z0-9._-]{0,79}\z"#, options: .regularExpression) != nil
            && !value.hasSuffix(".")
    }

    static func suggestName(_ url: URL) -> String {
        let candidate = url.lastPathComponent.replacingOccurrences(of: " ", with: "-")
        return validName(candidate) ? candidate : "Shared"
    }

    func check(against list: [Share]) throws {
        let wanted = target
        guard wanted.managed else { throw ShareProblem.unmanaged }
        switch self {
        case .update(let old, _), .remove(let old):
            guard list.contains(old) else { throw ShareProblem.changed }
            if case .remove = self { return }  // a missing folder may still have a share record
            guard old.enabled else { throw ShareProblem.changed }
        case .create:
            guard !list.contains(where: { $0.id == wanted.id }) else { throw ShareProblem.duplicateName }
        }
        guard Self.validName(wanted.name) else { throw ShareProblem.invalidName }
        for other in list where other.id != wanted.id {
            if [other.name, other.id].contains(where: { $0.caseInsensitiveCompare(wanted.name) == .orderedSame }) {
                throw ShareProblem.duplicateName
            }
            let a = URL(fileURLWithPath: wanted.path, isDirectory: true).standardizedFileURL.path.lowercased()
            let b = URL(fileURLWithPath: other.path, isDirectory: true).standardizedFileURL.path.lowercased()
            if a == b || (other.enabled && (b == "/" || a.hasPrefix(b + "/") || b.hasPrefix(a + "/"))) {
                throw ShareProblem.overlappingFolder
            }
        }
    }

    /// Re-read the folder and the complete system inventory right before asking for authorization.
    func prepare(against list: [Share]) throws -> (arguments: [String], folder: LocalFolder?) {
        try check(against: list)
        switch self {
        case .create(let folder, let name, let access, let id):
            guard try LocalFolder.inspect(URL(fileURLWithPath: folder.path)) == folder else {
                throw ShareProblem.changed
            }
            return (["-a", folder.path, "-n", id, "-S", name] + access.flags, folder)
        case .update(let old, let access):
            let folder = try LocalFolder.inspect(URL(fileURLWithPath: old.path))
            return (["-e", old.id] + access.flags, folder)
        case .remove(let old):
            return (["-r", old.id], nil)
        }
    }

    func verified(in list: [Share]) -> Bool {
        if case .remove(let old) = self { return !list.contains { $0.id == old.id } }
        return list.contains(target)
    }
}
