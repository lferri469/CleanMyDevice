import Foundation

private final class PrivilegedResultBox {
    private let lock = NSLock()
    private var stored: ShellResult?

    func set(_ result: ShellResult) {
        lock.lock()
        stored = result
        lock.unlock()
    }

    func get() -> ShellResult? {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }
}

/// Runs a narrowly scoped command through macOS's standard administrator prompt.
/// The UI process itself always stays in the logged-in user's session.
enum PrivilegedCommandService {
    static func run(arguments: [String], timeout: TimeInterval = 600) -> ShellResult {
        runShell(arguments.map(shellQuote).joined(separator: " "), timeout: timeout)
    }

    static func runShell(_ command: String, timeout: TimeInterval = 600) -> ShellResult {
        let script = "do shell script \(appleScriptQuote(command)) with administrator privileges"
        return Shell.run("/usr/bin/osascript", ["-e", script], timeout: timeout)
    }

    static func runSequence(_ commands: [[String]], timeout: TimeInterval = 600) -> ShellResult {
        let shellCommand = commands
            .filter { !$0.isEmpty }
            .map { $0.map(shellQuote).joined(separator: " ") }
            .joined(separator: "; ")
        return runShell(shellCommand, timeout: timeout)
    }

    static func runCancellable(
        arguments: [String],
        timeout: TimeInterval = 600,
        cancelMarker: URL? = nil,
        progressFile: URL? = nil,
        progress: ((Double, String) -> Void)? = nil,
        isCancelled: () -> Bool
    ) -> ShellResult {
        let command = arguments.map(shellQuote).joined(separator: " ")
        let script = "do shell script \(appleScriptQuote(command)) with administrator privileges"
        let finished = DispatchSemaphore(value: 0)
        let resultBox = PrivilegedResultBox()
        DispatchQueue.global(qos: .utility).async {
            resultBox.set(Shell.run("/usr/bin/osascript", ["-e", script], timeout: timeout))
            finished.signal()
        }

        var sentCancellation = false
        var lastProgress = ""
        while finished.wait(timeout: .now() + 0.2) == .timedOut {
            if let progressFile,
               let text = try? String(contentsOf: progressFile, encoding: .utf8),
               text != lastProgress,
               let data = text.data(using: .utf8),
               let row = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                lastProgress = text
                let value = (row["progress"] as? NSNumber)?.doubleValue ?? 0
                let status = row["status"] as? String ?? "Scansione disco"
                progress?(value, status)
            }
            if !sentCancellation && isCancelled() {
                sentCancellation = true
                if let cancelMarker {
                    FileManager.default.createFile(atPath: cancelMarker.path, contents: Data())
                }
            }
        }
        return resultBox.get() ?? ShellResult(status: 1, stdout: "", stderr: "Operazione privilegiata non completata.", timedOut: false)
    }

    static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func appleScriptQuote(_ value: String) -> String {
        "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}
