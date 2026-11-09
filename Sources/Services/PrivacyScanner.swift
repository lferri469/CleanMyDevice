import Foundation

enum PrivacyScanner {
    static let categoryOrder = [
        "Safari",
        "Google Chrome",
        "Brave",
        "Microsoft Edge",
        "Arc",
        "Firefox",
        "Recenti di macOS"
    ]

    static func scan(
        progress: ((Double, String) -> Void)? = nil,
        isCancelled: () -> Bool = { false }
    ) -> [ScanItem] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var items: [ScanItem] = []
        var sources: [(String, [URL], RiskLevel, ItemKind, String)] = []

        sources.append((
            "Safari",
            [
                home.appendingPathComponent("Library/Caches/com.apple.Safari"),
                home.appendingPathComponent("Library/Containers/com.apple.Safari/Data/Library/Caches")
            ],
            .safe, .cache, "Cache del browser"
        ))
        sources.append((
            "Safari",
            [
                home.appendingPathComponent("Library/Safari/History.db"),
                home.appendingPathComponent("Library/Safari/History.db-shm"),
                home.appendingPathComponent("Library/Safari/History.db-wal"),
                home.appendingPathComponent("Library/Safari/Downloads.plist"),
                home.appendingPathComponent("Library/Safari/RecentlyClosedTabs.plist")
            ],
            .review, .browserData, "Cronologia e attività Safari"
        ))
        sources.append((
            "Safari",
            [
                home.appendingPathComponent("Library/Cookies/Cookies.binarycookies"),
                home.appendingPathComponent("Library/Containers/com.apple.Safari/Data/Library/Cookies/Cookies.binarycookies")
            ],
            .review, .browserData, "Cookie Safari: potresti dover riaccedere ai siti"
        ))

        let chromium: [(String, String)] = [
            ("Google Chrome", "Library/Application Support/Google/Chrome"),
            ("Brave", "Library/Application Support/BraveSoftware/Brave-Browser"),
            ("Microsoft Edge", "Library/Application Support/Microsoft Edge"),
            ("Arc", "Library/Application Support/Arc/User Data")
        ]
        for (name, relative) in chromium {
            let root = home.appendingPathComponent(relative)
            guard FileTools.exists(root) else { continue }
            for profile in profiles(in: root) {
                let cachePaths = ["Cache", "Code Cache", "GPUCache", "DawnCache", "ShaderCache",
                                  "Service Worker/CacheStorage", "Service Worker/ScriptCache"]
                    .map { profile.appendingPathComponent($0) }
                    .filter { FileTools.exists($0) }
                if !cachePaths.isEmpty {
                    sources.append((name, cachePaths, .safe, .cache, "Cache del profilo \(profile.lastPathComponent)"))
                }
                let dataPaths = ["History", "History-journal", "Cookies", "Cookies-journal",
                                 "Network/Cookies", "Network/Cookies-journal",
                                 "Web Data", "Web Data-journal", "Favicons", "Top Sites"]
                    .map { profile.appendingPathComponent($0) }
                    .filter { FileTools.exists($0) }
                if !dataPaths.isEmpty {
                    sources.append((name, dataPaths, .review, .browserData, "Cronologia, cookie e dati del profilo \(profile.lastPathComponent)"))
                }
            }
        }

        let firefoxRoot = home.appendingPathComponent("Library/Application Support/Firefox/Profiles")
        if FileTools.exists(firefoxRoot) {
            for profile in FileTools.topLevelChildren(of: firefoxRoot, includeHidden: false) where FileTools.isDirectory(profile) {
                let cachePaths = ["cache2", "startupCache", "shader-cache"]
                    .map { profile.appendingPathComponent($0) }
                    .filter { FileTools.exists($0) }
                if !cachePaths.isEmpty {
                    sources.append(("Firefox", cachePaths, .safe, .cache, "Cache del profilo \(profile.lastPathComponent)"))
                }
                let dataPaths = ["places.sqlite", "places.sqlite-wal", "places.sqlite-shm",
                                 "cookies.sqlite", "cookies.sqlite-wal", "cookies.sqlite-shm",
                                 "favicons.sqlite", "formhistory.sqlite", "webappsstore.sqlite"]
                    .map { profile.appendingPathComponent($0) }
                    .filter { FileTools.exists($0) }
                if !dataPaths.isEmpty {
                    sources.append(("Firefox", dataPaths, .review, .browserData,
                                    "Cronologia, cookie e dati personali del profilo \(profile.lastPathComponent)"))
                }
            }
        }

        sources.append((
            "Recenti di macOS",
            [
                home.appendingPathComponent("Library/Application Support/com.apple.sharedfilelist"),
                home.appendingPathComponent("Library/Preferences/com.apple.recentitems.plist")
            ],
            .review, .browserData, "Elenchi dei file e delle app recenti"
        ))

        let total = max(1, sources.count)
        for (index, source) in sources.enumerated() {
            if isCancelled() { break }
            progress?(Double(index) / Double(total), "Analisi privacy: \(source.0)")
            for url in source.1 where FileTools.exists(url) {
                let size = FileTools.size(of: url)
                if size <= 0 { continue }
                let detail: String
                switch source.2 {
                case .safe:
                    detail = source.4
                case .review:
                    if source.4.lowercased().contains("cookie") {
                        detail = "\(source.4) · potresti dover riaccedere ai siti"
                    } else {
                        detail = "\(source.4) · operazione non reversibile"
                    }
                case .protected:
                    detail = source.4
                }
                items.append(
                    ScanItem(
                        url: url,
                        name: url.lastPathComponent,
                        size: size,
                        category: source.0,
                        detail: detail,
                        risk: source.2,
                        selected: source.2 == .safe,
                        kind: source.3
                    )
                )
            }
        }

        var seen = Set<String>()
        items = items.filter { seen.insert($0.url.standardizedFileURL.path).inserted }
        items.sort { $0.size > $1.size }
        progress?(0.99, "Privacy analizzata")
        AppLog.write("Privacy scan: \(items.count) elementi")
        return items
    }

    private static func profiles(in root: URL) -> [URL] {
        let children = FileTools.topLevelChildren(of: root, includeHidden: false)
        return children.filter {
            FileTools.isDirectory($0) && ($0.lastPathComponent == "Default" || $0.lastPathComponent.hasPrefix("Profile"))
        }
    }
}
