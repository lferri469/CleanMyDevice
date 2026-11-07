import Foundation

/// Persisted user exclusions. A path and everything below it is ignored by
/// cleanup-oriented scanners and by the cleaner.
final class ExclusionStore {
    static let shared = ExclusionStore()
    private let key = "cleanmydevice.excludedPaths"
    private(set) var paths: [String]

    private init() {
        paths = UserDefaults.standard.stringArray(forKey: key) ?? []
        paths.sort()
    }

    func add(_ url: URL) -> Bool {
        let path = Self.normalizedPath(url)
        guard !path.isEmpty, path != "/" else { return false }
        guard !paths.contains(path) else { return false }
        paths.append(path)
        paths.sort()
        save()
        return true
    }

    func remove(_ path: String) {
        paths.removeAll { $0 == path }
        save()
    }

    func clear() {
        paths.removeAll()
        save()
    }

    func isExcluded(_ url: URL) -> Bool {
        Self.matches(url, roots: paths)
    }

    func filter(_ items: [ScanItem]) -> [ScanItem] {
        items.filter { !isExcluded($0.url) }
    }

    static func matches(_ url: URL, roots: [String]) -> Bool {
        let path = normalizedPath(url)
        for root in roots {
            let clean = root.hasSuffix("/") ? String(root.dropLast()) : root
            if path == clean || path.hasPrefix(clean + "/") { return true }
        }
        return false
    }

    static func normalizedPath(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }

    private func save() {
        UserDefaults.standard.set(paths, forKey: key)
    }
}
