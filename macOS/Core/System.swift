import Foundation

enum SystemTool {
    /// Only fixed system executable paths are used. Drain the pipe before waiting for large listings.
    static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval = 15) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            throw ShareProblem.command(error.localizedDescription)
        }
        let stop = DispatchWorkItem {
            if process.isRunning { process.terminate() }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: stop)
        defer { stop.cancel() }
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(decoding: output.prefix(800), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if message.contains("(-128)") { throw ShareProblem.cancelled }
            throw ShareProblem.command(message.isEmpty ? "\(executable): \(process.terminationStatus)" : message)
        }
        return output
    }

    static func shares() throws -> [Share] {
        let data = try run("/usr/sbin/sharing", ["-l", "-f", "json"])
        do {
            return try Share.readList(data)
        } catch {
            // Some releases emit no JSON at all for zero records. Require explicit confirmation
            // in the text listing, so malformed output never passes a write preflight as empty.
            let listing = try run("/usr/sbin/sharing", ["-l"])
            let lines = String(decoding: listing, as: UTF8.self).split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            if lines.last == "No share point records.", !lines.contains(where: { $0.hasPrefix("path:") }) { return [] }
            throw error
        }
    }

    // Code is constant. Feed values through argv, never interpolate them into AppleScript.
    // Only the stat check and sharing(8) run with administrator privileges. Recheck the
    // device and inode after the password dialog, in case the directory was replaced.
    static let authorizationScript = #"""
        on run argv
            set guardCommand to ""
            if (item 1 of argv) is not "none" then
                set expected to quoted form of (item 1 of argv)
                set folderPath to quoted form of (item 2 of argv)
                set guardCommand to "test \"$(/usr/bin/stat -f '%d:%i' " & folderPath & ")\" = " & expected & " || exit 73; "
            end if
            set cmd to guardCommand & "exec /usr/sbin/sharing"
            repeat with i from 3 to (count of argv)
                set cmd to cmd & " " & quoted form of (item i of argv)
            end repeat
            do shell script cmd with administrator privileges
        end run
        """#

    static func authorizationArguments(_ plan: (arguments: [String], folder: LocalFolder?)) -> [String] {
        let identity = plan.folder.map { "\($0.device):\($0.inode)" } ?? "none"
        return [identity, plan.folder?.path ?? ""] + plan.arguments
    }

    static func apply(_ change: ShareChange) throws -> [Share] {
        let plan = try change.prepare(against: shares())
        _ = try run("/usr/bin/osascript", ["-e", authorizationScript, "--"] + authorizationArguments(plan), timeout: 180)
        // A zero exit code alone is not proof of success. Never retry a write automatically.
        for delay in [0.0, 0.25, 0.75] {
            if delay > 0 { Thread.sleep(forTimeInterval: delay) }
            if let fresh = try? shares(), change.verified(in: fresh) { return fresh }
        }
        throw ShareProblem.unverified
    }
}
