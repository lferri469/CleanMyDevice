import Foundation

enum ApplicationScanner {
    private struct ResidueRoot {
        var url: URL
        var risk: RiskLevel
        var kind: ItemKind
        var maxDepth: Int
    }

    private struct ResidueLocation {
        var url: URL
        var risk: RiskLevel
        var kind: ItemKind
    }

    private static let systemResiduePaths = [
        "/Library/Application Support",
        "/Library/Caches",
        "/Library/Logs",
        "/Library/Preferences",
        "/Library/LaunchAgents",
        "/Library/LaunchDaemons",
        "/Library/PrivilegedHelperTools",
        "/Library/StartupItems"
    ]

    static func scan(
        progress: ((Double, String) -> Void)? = nil,
        isCancelled: () -> Bool = { false }
    ) -> [AppInfo] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let roots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            home.appendingPathComponent("Applications", isDirectory: true)
        ]
        var appURLs: [URL] = []
        for root in roots where FileTools.exists(root) {
            for child in FileTools.topLevelChildren(of: root, includeHidden: false) {
                if child.pathExtension.lowercased() == "app" {
                    appURLs.append(child)
                    continue
                }
                if FileTools.isDirectory(child) {
                    for nested in FileTools.topLevelChildren(of: child, includeHidden: false)
                    where nested.pathExtension.lowercased() == "app" {
                        appURLs.append(nested)
                    }
                }
            }
        }

        var seen = Set<String>()
        appURLs = appURLs.filter { seen.insert($0.standardizedFileURL.path).inserted }
        let residueLocations = discoverResidueLocations(home: home)
        var apps: [AppInfo] = []
        let total = max(1, appURLs.count)
        for (index, url) in appURLs.enumerated() {
            if isCancelled() { break }
            progress?(Double(index) / Double(total), "Analisi \(url.deletingPathExtension().lastPathComponent)")
            let bundle = Bundle(url: url)
            let bundleID = bundle?.bundleIdentifier ?? "sconosciuto.\(url.deletingPathExtension().lastPathComponent.lowercased())"
            let name = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            let version = (bundle?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "—"
            let size = FileTools.directorySize(url)
            let lastUsed = (try? url.resourceValues(forKeys: [.contentAccessDateKey]))?.contentAccessDate
            let isSystem = bundleID.hasPrefix("com.apple.") || url.path.hasPrefix("/System/")
            apps.append(
                AppInfo(
                    url: url,
                    bundleID: bundleID,
                    name: name,
                    version: version,
                    size: size,
                    lastUsed: lastUsed,
                    isSystem: isSystem,
                    leftovers: []
                )
            )
        }
        for index in apps.indices {
            let app = apps[index]
            let matches = residueLocations.filter {
                isRelated($0.url.lastPathComponent, to: app)
            }
            let exclusiveMatches = matches.filter { location in
                apps.filter { isRelated(location.url.lastPathComponent, to: $0) }.count == 1
            }
            apps[index].leftovers = exclusiveMatches.map { location in
                let detail = isSystemResidue(location.url)
                    ? location.url.path
                    : location.url.path.replacingOccurrences(of: home.path, with: "~")
                return ScanItem(
                    url: location.url,
                    name: location.url.lastPathComponent,
                    size: FileTools.size(of: location.url),
                    category: "Residui app",
                    detail: detail,
                    risk: location.risk,
                    selected: false,
                    kind: location.kind
                )
            }.sorted { $0.size > $1.size }
        }
        progress?(0.99, "Applicazioni trovate")
        apps.sort { $0.size > $1.size }
        AppLog.write("Application scan: \(apps.count) app")
        return apps
    }

    static func isSystemResidue(_ url: URL) -> Bool {
        systemResiduePaths.contains { SafetyPolicy.isWithin(url, root: URL(fileURLWithPath: $0, isDirectory: true)) }
    }

    private static func discoverResidueLocations(home: URL) -> [ResidueLocation] {
        let userLibrary = home.appendingPathComponent("Library", isDirectory: true)
        let systemLibrary = URL(fileURLWithPath: "/Library", isDirectory: true)
        let roots: [ResidueRoot] = [
            ResidueRoot(url: userLibrary.appendingPathComponent("Application Support"), risk: .review, kind: .directory, maxDepth: 2),
            ResidueRoot(url: userLibrary.appendingPathComponent("Caches"), risk: .safe, kind: .cache, maxDepth: 1),
            ResidueRoot(url: userLibrary.appendingPathComponent("Logs"), risk: .safe, kind: .log, maxDepth: 2),
            ResidueRoot(url: userLibrary.appendingPathComponent("Preferences"), risk: .review, kind: .file, maxDepth: 1),
            ResidueRoot(url: userLibrary.appendingPathComponent("Saved Application State"), risk: .safe, kind: .cache, maxDepth: 1),
            ResidueRoot(url: userLibrary.appendingPathComponent("HTTPStorages"), risk: .safe, kind: .cache, maxDepth: 1),
            ResidueRoot(url: userLibrary.appendingPathComponent("WebKit"), risk: .safe, kind: .cache, maxDepth: 1),
            ResidueRoot(url: userLibrary.appendingPathComponent("Containers"), risk: .review, kind: .directory, maxDepth: 1),
            ResidueRoot(url: userLibrary.appendingPathComponent("Group Containers"), risk: .review, kind: .directory, maxDepth: 1),
            ResidueRoot(url: userLibrary.appendingPathComponent("Application Scripts"), risk: .review, kind: .directory, maxDepth: 1),
            ResidueRoot(url: userLibrary.appendingPathComponent("LaunchAgents"), risk: .review, kind: .file, maxDepth: 1),
            ResidueRoot(url: userLibrary.appendingPathComponent("LaunchDaemons"), risk: .review, kind: .file, maxDepth: 1),
            ResidueRoot(url: systemLibrary.appendingPathComponent("Application Support"), risk: .review, kind: .directory, maxDepth: 2),
            ResidueRoot(url: systemLibrary.appendingPathComponent("Caches"), risk: .safe, kind: .cache, maxDepth: 1),
            ResidueRoot(url: systemLibrary.appendingPathComponent("Logs"), risk: .safe, kind: .log, maxDepth: 2),
            ResidueRoot(url: systemLibrary.appendingPathComponent("Preferences"), risk: .review, kind: .file, maxDepth: 1),
            ResidueRoot(url: systemLibrary.appendingPathComponent("LaunchAgents"), risk: .review, kind: .file, maxDepth: 1),
            ResidueRoot(url: systemLibrary.appendingPathComponent("LaunchDaemons"), risk: .review, kind: .file, maxDepth: 1),
            ResidueRoot(url: systemLibrary.appendingPathComponent("PrivilegedHelperTools"), risk: .review, kind: .file, maxDepth: 1),
            ResidueRoot(url: systemLibrary.appendingPathComponent("StartupItems"), risk: .review, kind: .directory, maxDepth: 2)
        ]

        var found: [ResidueLocation] = []
        var seen = Set<String>()
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
        for root in roots where FileTools.isDirectory(root.url) {
            guard let enumerator = FileManager.default.enumerator(
                at: root.url,
                includingPropertiesForKeys: keys,
                options: [.skipsPackageDescendants]
            ) else { continue }
            for case let url as URL in enumerator {
                if enumerator.level > root.maxDepth {
                    enumerator.skipDescendants()
                    continue
                }
                guard let values = try? url.resourceValues(forKeys: Set(keys)),
                      values.isSymbolicLink != true else { continue }
                if values.isDirectory == true && enumerator.level >= root.maxDepth {
                    enumerator.skipDescendants()
                }
                let path = SafetyPolicy.normalized(url).path
                if seen.insert(path).inserted {
                    found.append(ResidueLocation(url: url, risk: root.risk, kind: root.kind))
                }
            }
        }
        return found
    }

    private static func isRelated(_ candidateName: String, to app: AppInfo) -> Bool {
        let candidate = URL(fileURLWithPath: candidateName).deletingPathExtension().lastPathComponent.lowercased()
        let bundleID = app.bundleID.lowercased()
        if bundleID != "sconosciuto" && !bundleID.isEmpty {
            if candidate == bundleID
                || candidate.hasPrefix(bundleID + ".")
                || candidate.hasPrefix(bundleID + "-")
                || candidate.hasSuffix("." + bundleID) {
                return true
            }
        }
        let names = [app.name, app.url.deletingPathExtension().lastPathComponent]
        return names.contains { name in
            let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !normalized.isEmpty else { return false }
            if candidate == normalized { return true }
            guard candidate.hasPrefix(normalized) else { return false }
            let suffix = candidate.dropFirst(normalized.count)
            return suffix.first.map { [" ", "-", "_", ".", "("].contains($0) } ?? false
        }
    }
}
