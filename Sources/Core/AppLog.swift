import Foundation
import AppKit

enum AppLog {
    private static let queue = DispatchQueue(label: "com.cleanmydevice.log")
    private static let formatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static var directory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs", isDirectory: true)
    }

    static var fileURL: URL {
        directory.appendingPathComponent("CleanMyDevice.log")
    }

    static func write(_ message: String) {
        queue.async {
            let line = "[\(formatter.string(from: Date()))] \(message)\n"
            guard let data = line.data(using: .utf8) else { return }
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: fileURL.path) {
                try? data.write(to: fileURL)
                return
            }
            if let handle = try? FileHandle(forWritingTo: fileURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            }
        }
    }
}

final class CancellationToken {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    func reset() {
        lock.lock()
        cancelled = false
        lock.unlock()
    }
}

enum PermissionService {
    static var hasFullDiskAccess: Bool {
        let fm = FileManager.default
        let candidates: [(URL, Bool)] = [
            (home("Library/Safari/History.db"), false),
            (home("Library/Mail"), true),
            (home("Library/Messages/chat.db"), false)
        ]
        for (url, isDirectory) in candidates where fm.fileExists(atPath: url.path) {
            do {
                if isDirectory {
                    _ = try fm.contentsOfDirectory(atPath: url.path)
                } else {
                    let handle = try FileHandle(forReadingFrom: url)
                    _ = try handle.read(upToCount: 1)
                    try? handle.close()
                }
                return true
            } catch {
                continue
            }
        }
        // Non dichiarare il permesso attivo se nessun percorso protetto è leggibile.
        return false
    }

    static var canReadTrash: Bool {
        let fm = FileManager.default
        let trash = home(".Trash")
        guard fm.fileExists(atPath: trash.path) else { return true }
        return (try? fm.contentsOfDirectory(atPath: trash.path)) != nil
    }

    static func openFullDiskAccessSettings() {
        let urls = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        ]
        for string in urls {
            if let url = URL(string: string), NSWorkspace.shared.open(url) {
                return
            }
        }
    }

    static func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    private static func home(_ relative: String) -> URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(relative)
    }
}
