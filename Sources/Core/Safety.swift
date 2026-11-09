import Foundation

enum SafetyError: LocalizedError {
    case forbiddenPath(String)
    case outsideAllowedRoots(String)
    case permanentDeleteRequiresScanSelection(String)
    case rootItself(String)
    case notFound(String)

    var errorDescription: String? {
        switch self {
        case .forbiddenPath(let path):
            return "Percorso protetto: \(path)"
        case .outsideAllowedRoots(let path):
            return "Percorso fuori dalle aree di pulizia consentite: \(path)"
        case .permanentDeleteRequiresScanSelection(let path):
            return "L'eliminazione definitiva richiede un elemento selezionato nella scansione: \(path)"
        case .rootItself(let path):
            return "Non è possibile eliminare la cartella radice: \(path)"
        case .notFound(let path):
            return "Percorso non trovato: \(path)"
        }
    }
}

enum SafetyPolicy {
    static var home: URL { FileManager.default.homeDirectoryForCurrentUser }
    static var trash: URL { home.appendingPathComponent(".Trash", isDirectory: true) }

    static let forbiddenExactPaths: Set<String> = [
        "/",
        "/System",
        "/Library",
        "/usr",
        "/bin",
        "/sbin",
        "/private",
        "/Applications",
        "/Volumes",
        "/Users",
        "/etc",
        "/var",
        "/tmp",
        "/cores",
        "/dev"
    ]

    static let forbiddenPrefixes: [String] = [
        "/System/",
        "/usr/",
        "/bin/",
        "/sbin/",
        "/private/",
        "/Library/",
        "/etc/",
        "/var/",
        "/dev/"
    ]

    static let protectedUserPaths: [String] = [
        "Library/Keychains",
        "Library/Mail",
        "Library/Messages",
        "Library/Photos",
        "Library/Accounts",
        "Library/Application Support/AddressBook",
        "Library/Application Support/com.apple.TCC",
        "Library/Group Containers/group.com.apple.photostream",
        "Library/Mobile Documents"
    ]

    static var allowedJunkRoots: [URL] {
        [
            home.appendingPathComponent("Library/Caches", isDirectory: true),
            home.appendingPathComponent("Library/Logs", isDirectory: true),
            home.appendingPathComponent("Library/Developer/Xcode/DerivedData", isDirectory: true),
            home.appendingPathComponent("Library/Developer/Xcode/iOS DeviceSupport", isDirectory: true),
            home.appendingPathComponent("Library/Developer/Xcode/Archives", isDirectory: true),
            home.appendingPathComponent("Library/Developer/CoreSimulator/Caches", isDirectory: true),
            home.appendingPathComponent("Library/Saved Application State", isDirectory: true),
            home.appendingPathComponent("Library/Application Support/MobileSync/Backup", isDirectory: true),
            home.appendingPathComponent("Library/Containers/com.apple.mail/Data/Library/Mail Downloads", isDirectory: true),
            home.appendingPathComponent(".Trash", isDirectory: true),
            home.appendingPathComponent(".npm/_cacache", isDirectory: true),
            home.appendingPathComponent(".cache", isDirectory: true),
            home.appendingPathComponent("Library/pnpm/store", isDirectory: true)
        ]
    }

    static func normalized(_ url: URL) -> URL {
        url.standardizedFileURL.resolvingSymlinksInPath()
    }

    static func isWithin(_ url: URL, root: URL) -> Bool {
        let p = normalized(url).path
        let r = normalized(root).path
        guard p != r else { return true }
        return p.hasPrefix(r.hasSuffix("/") ? r : r + "/")
    }

    static func isForbidden(_ url: URL) -> Bool {
        let path = normalized(url).path
        if forbiddenExactPaths.contains(path) { return true }
        if forbiddenPrefixes.contains(where: { path.hasPrefix($0) }) { return true }
        if path == home.path { return true }
        if path == home.appendingPathComponent("Library").path { return true }
        if path == trash.path { return true }
        let relative = path.hasPrefix(home.path + "/") ? String(path.dropFirst(home.path.count + 1)) : path
        if protectedUserPaths.contains(where: { relative == $0 || relative.hasPrefix($0 + "/") }) { return true }
        // Radice di un volume esterno: /Volumes/Nome
        let components = URL(fileURLWithPath: path).pathComponents
        if components.count == 3, components[1] == "Volumes" { return true }
        return false
    }

    static func validateForTrash(_ url: URL) throws {
        let resolved = normalized(url)
        guard FileManager.default.fileExists(atPath: resolved.path) else {
            throw SafetyError.notFound(resolved.path)
        }
        if isForbidden(resolved) { throw SafetyError.forbiddenPath(resolved.path) }
        if resolved.path.split(separator: "/").count < 2 {
            throw SafetyError.forbiddenPath(resolved.path)
        }
    }

    static func validateJunk(_ url: URL) throws {
        try validateForTrash(url)
        let resolved = normalized(url)
        let allowed = allowedJunkRoots.contains { root in
            let r = normalized(root)
            return resolved.path == r.path || isWithin(resolved, root: root)
        }
        guard allowed else { throw SafetyError.outsideAllowedRoots(resolved.path) }
        if allowedJunkRoots.contains(where: { normalized($0).path == resolved.path }) {
            throw SafetyError.rootItself(resolved.path)
        }
    }

    static func validatePermanentDelete(_ url: URL, scannedCandidatePaths: Set<String>) throws {
        let resolved = normalized(url)
        guard FileManager.default.fileExists(atPath: resolved.path) else {
            throw SafetyError.notFound(resolved.path)
        }
        let scannedPaths = Set(scannedCandidatePaths.map { normalized(URL(fileURLWithPath: $0)).path })
        guard scannedPaths.contains(resolved.path) else {
            throw SafetyError.permanentDeleteRequiresScanSelection(resolved.path)
        }
        if isForbidden(resolved) { throw SafetyError.forbiddenPath(resolved.path) }
    }

    static func validateApplication(_ url: URL) throws {
        let resolved = normalized(url)
        guard resolved.pathExtension.lowercased() == "app" else {
            throw SafetyError.forbiddenPath("Non è un bundle applicazione: \(resolved.path)")
        }
        guard FileManager.default.fileExists(atPath: resolved.path) else {
            throw SafetyError.notFound(resolved.path)
        }
        if resolved.path == "/Applications" { throw SafetyError.rootItself(resolved.path) }
    }
}
