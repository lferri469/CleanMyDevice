import Foundation

struct ShellResult {
    var status: Int32
    var stdout: String
    var stderr: String
    var timedOut: Bool

    var succeeded: Bool { status == 0 && !timedOut }

    var combined: String {
        [stdout, stderr].filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

enum Shell {
    static let searchPaths = [
        "/opt/homebrew/bin",
        "/usr/local/bin",
        "/usr/bin",
        "/bin",
        "/usr/sbin",
        "/sbin",
        "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support"
    ]

    static func which(_ tool: String) -> String? {
        if tool.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: tool) {
            return tool
        }
        var paths = searchPaths
        if let envPath = ProcessInfo.processInfo.environment["PATH"] {
            paths.append(contentsOf: envPath.split(separator: ":").map(String.init))
        }
        for directory in paths {
            let candidate = (directory as NSString).appendingPathComponent(tool)
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    @discardableResult
    static func run(
        _ executable: String,
        _ arguments: [String] = [],
        timeout: TimeInterval = 25,
        environment: [String: String]? = nil,
        currentDirectory: URL? = nil
    ) -> ShellResult {
        guard FileManager.default.isExecutableFile(atPath: executable) else {
            return ShellResult(status: 127, stdout: "", stderr: "Eseguibile non trovato: \(executable)", timedOut: false)
        }

        let token = UUID().uuidString
        let outURL = FileManager.default.temporaryDirectory.appendingPathComponent("cleanmydevice-\(token).out")
        let errURL = FileManager.default.temporaryDirectory.appendingPathComponent("cleanmydevice-\(token).err")
        FileManager.default.createFile(atPath: outURL.path, contents: nil)
        FileManager.default.createFile(atPath: errURL.path, contents: nil)

        guard let outHandle = try? FileHandle(forWritingTo: outURL),
              let errHandle = try? FileHandle(forWritingTo: errURL) else {
            try? FileManager.default.removeItem(at: outURL)
            try? FileManager.default.removeItem(at: errURL)
            return ShellResult(status: 126, stdout: "", stderr: "Impossibile creare i file di output", timedOut: false)
        }

        defer {
            try? outHandle.close()
            try? errHandle.close()
            try? FileManager.default.removeItem(at: outURL)
            try? FileManager.default.removeItem(at: errURL)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let currentDirectory { process.currentDirectoryURL = currentDirectory }
        if let environment {
            var merged = ProcessInfo.processInfo.environment
            for (key, value) in environment { merged[key] = value }
            process.environment = merged
        }
        process.standardOutput = outHandle
        process.standardError = errHandle

        let semaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in semaphore.signal() }
        do {
            try process.run()
        } catch {
            return ShellResult(status: 126, stdout: "", stderr: error.localizedDescription, timedOut: false)
        }

        var timedOut = false
        if semaphore.wait(timeout: .now() + timeout) == .timedOut {
            timedOut = true
            process.terminate()
            if semaphore.wait(timeout: .now() + 2) == .timedOut, process.isRunning {
                process.interrupt()
                _ = semaphore.wait(timeout: .now() + 1)
            }
        }

        try? outHandle.synchronize()
        try? errHandle.synchronize()
        let stdout = (try? String(contentsOf: outURL, encoding: .utf8)) ?? ""
        let stderr = (try? String(contentsOf: errURL, encoding: .utf8)) ?? ""
        let status = timedOut ? -1 : process.terminationStatus
        return ShellResult(status: status, stdout: stdout, stderr: stderr, timedOut: timedOut)
    }

    static func runTool(_ name: String, _ arguments: [String], timeout: TimeInterval = 25) -> ShellResult? {
        guard let path = which(name) else { return nil }
        return run(path, arguments, timeout: timeout)
    }
}
