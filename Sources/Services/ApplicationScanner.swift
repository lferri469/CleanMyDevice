import Foundation

enum ApplicationScanner {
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
                    leftovers: leftovers(for: bundleID)
                )
            )
        }
        progress?(0.99, "Applicazioni trovate")
        apps.sort { $0.size > $1.size }
        AppLog.write("Application scan: \(apps.count) app")
        return apps
    }

    static func leftovers(for bundleID: String) -> [ScanItem] {
        guard !bundleID.isEmpty, bundleID != "sconosciuto" else { return [] }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let candidates: [(String, RiskLevel, ItemKind)] = [
            ("Library/Application Support/\(bundleID)", .review, .directory),
            ("Library/Caches/\(bundleID)", .safe, .cache),
            ("Library/Preferences/\(bundleID).plist", .review, .file),
            ("Library/Logs/\(bundleID)", .safe, .log),
            ("Library/Saved Application State/\(bundleID).savedState", .safe, .cache),
            ("Library/HTTPStorages/\(bundleID)", .safe, .cache),
            ("Library/WebKit/\(bundleID)", .safe, .cache),
            ("Library/Containers/\(bundleID)", .review, .directory)
        ]
        var items: [ScanItem] = []
        for (relative, risk, kind) in candidates {
            let url = home.appendingPathComponent(relative)
            guard FileTools.exists(url) else { continue }
            let size = FileTools.size(of: url)
            if size <= 0 { continue }
            items.append(
                ScanItem(
                    url: url,
                    name: url.lastPathComponent,
                    size: size,
                    category: "Residui app",
                    detail: url.deletingLastPathComponent().path.replacingOccurrences(of: home.path, with: "~"),
                    risk: risk,
                    selected: false,
                    kind: kind
                )
            )
        }
        items.sort { $0.size > $1.size }
        return items
    }
}
