import Foundation

struct LargeFilesOptions {
    var minSize: Int64 = 100_000_000
    var olderThanDays: Int = 0
    var maxResults: Int = 500
    var roots: [URL]? = nil
    var includeHomeFiles: Bool = true
    var includeExternalVolumes: Bool = true
    var includeMusicViaSpotlight: Bool = true
    var useSpotlight: Bool = true
}

enum LargeFilesScanner {
    static func passesAgeFilter(lastOpened: Date?, cutoff: Date?) -> Bool {
        guard let cutoff else { return true }
        guard let lastOpened else { return false }
        return lastOpened <= cutoff
    }

    static func defaultRoots(includeExternal: Bool = true) -> [URL] {
        ScanRoots.personal(includeExternal: includeExternal)
    }

    private static func spotlightMusic(minSize: Int64, cutoff: Date?, isCancelled: () -> Bool) -> [ScanItem] {
        let music = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music", isDirectory: true)
        guard FileTools.exists(music), let mdfind = Shell.which("mdfind") else { return [] }
        let query = "kMDItemFSSize >= \(minSize)"
        let result = Shell.run(mdfind, ["-onlyin", music.path, query], timeout: 20)
        guard !result.timedOut else { return [] }
        var items: [ScanItem] = []
        for line in result.stdout.split(separator: "\n") {
            if isCancelled() { break }
            let path = String(line)
            let url = URL(fileURLWithPath: path)
            guard FileTools.exists(url), !FileTools.isDirectory(url) else { continue }
            let size = FileTools.size(of: url)
            if size < minSize { continue }
            let values = try? url.resourceValues(forKeys: [.contentAccessDateKey])
            let lastOpened = values?.contentAccessDate
            if !passesAgeFilter(lastOpened: lastOpened, cutoff: cutoff) { continue }
            items.append(
                ScanItem(
                    url: url,
                    name: url.lastPathComponent,
                    size: size,
                    category: "File grandi",
                    detail: "Musica",
                    risk: .review,
                    selected: false,
                    kind: .file,
                    lastOpened: lastOpened
                )
            )
        }
        return items
    }

    static func scan(
        options: LargeFilesOptions = LargeFilesOptions(),
        progress: ((Double, String) -> Void)? = nil,
        isCancelled: () -> Bool = { false }
    ) -> [ScanItem] {
        let started = Date()
        let roots = options.roots ?? defaultRoots(includeExternal: options.includeExternalVolumes)
        var candidates: [ScanItem] = []
        var existing = Set<String>()
        var scanned = 0
        let totalRoots = max(1, roots.count)
        let cutoff: Date? = options.olderThanDays > 0
            ? Calendar.current.date(byAdding: .day, value: -options.olderThanDays, to: Date())
            : nil

        if options.useSpotlight, options.roots == nil {
            progress?(0.08, "Cerco file grandi con Spotlight")
            var spotlightRoots = roots
            let music = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music", isDirectory: true)
            if options.includeMusicViaSpotlight, FileTools.exists(music) {
                spotlightRoots.append(music)
            }
            let home = FileManager.default.homeDirectoryForCurrentUser
            let spot = SpotlightFiles.candidates(
                in: spotlightRoots,
                minSize: options.minSize,
                maxFiles: 60_000,
                timeout: 35,
                excluding: [
                    home.appendingPathComponent("Library", isDirectory: true),
                    home.appendingPathComponent(".Trash", isDirectory: true)
                ],
                isCancelled: isCancelled
            )
            if spot.succeeded, !spot.urls.isEmpty {
                progress?(0.70, "Ordino i risultati")
                for url in spot.urls {
                    if isCancelled() { break }
                    let size = FileTools.size(of: url)
                    if size < options.minSize { continue }
                    let values = try? url.resourceValues(forKeys: [.contentAccessDateKey])
                    let lastOpened = values?.contentAccessDate
                    if !passesAgeFilter(lastOpened: lastOpened, cutoff: cutoff) { continue }
                    let parent = url.deletingLastPathComponent().lastPathComponent
                    candidates.append(
                        ScanItem(
                            url: url,
                            name: url.lastPathComponent,
                            size: size,
                            category: "File grandi",
                            detail: parent,
                            risk: .review,
                            selected: false,
                            kind: .file,
                            lastOpened: lastOpened
                        )
                    )
                }
                candidates.sort { $0.size > $1.size }
                progress?(0.99, "File grandi trovati")
                AppLog.write("Large files (Spotlight): \(candidates.count) file")
                _ = started
                return Array(candidates.prefix(options.maxResults))
            }
        }

        for (index, root) in roots.enumerated() {
            if isCancelled() { break }
            progress?(Double(index) / Double(totalRoots), "Cerco file grandi in \(root.lastPathComponent)")
            guard FileTools.exists(root) else { continue }
            guard let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey,
                                             .contentAccessDateKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }

            for case let url as URL in enumerator {
                if isCancelled() { break }
                scanned += 1
                if scanned > 250_000 { break }
                guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey,
                                                                     .totalFileAllocatedSizeKey,
                                                                     .contentAccessDateKey,
                                                                     .isSymbolicLinkKey]),
                      values.isRegularFile == true,
                      values.isSymbolicLink != true else { continue }
                let size = Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
                if size < options.minSize { continue }
                let lastOpened = values.contentAccessDate
                if !passesAgeFilter(lastOpened: lastOpened, cutoff: cutoff) { continue }
                let parent = url.deletingLastPathComponent().lastPathComponent
                let item = ScanItem(
                    url: url,
                    name: url.lastPathComponent,
                    size: size,
                    category: "File grandi",
                    detail: parent,
                    risk: .review,
                    selected: false,
                    kind: .file,
                    lastOpened: lastOpened
                )
                if existing.insert(url.standardizedFileURL.path).inserted {
                    candidates.append(item)
                }
            }
        }

        if options.includeHomeFiles {
            let home = FileManager.default.homeDirectoryForCurrentUser
            let children = FileTools.topLevelChildren(of: home, includeHidden: false)
            for url in children where !FileTools.isDirectory(url) {
                if isCancelled() { break }
                let size = FileTools.size(of: url)
                if size < options.minSize { continue }
                let values = try? url.resourceValues(forKeys: [.contentAccessDateKey])
                let lastOpened = values?.contentAccessDate
                if !passesAgeFilter(lastOpened: lastOpened, cutoff: cutoff) { continue }
                if existing.insert(url.standardizedFileURL.path).inserted {
                    candidates.append(
                        ScanItem(
                            url: url,
                            name: url.lastPathComponent,
                            size: size,
                            category: "File grandi",
                            detail: "Home",
                            risk: .review,
                            selected: false,
                            kind: .file,
                            lastOpened: lastOpened
                        )
                    )
                }
            }
        }

        if options.includeMusicViaSpotlight {
            if isCancelled() { return [] }
            progress?(0.82, "Cerco file grandi in Musica (Spotlight)")
            for item in spotlightMusic(minSize: options.minSize, cutoff: cutoff, isCancelled: isCancelled) {
                if existing.insert(item.url.standardizedFileURL.path).inserted {
                    candidates.append(item)
                }
            }
        }

        progress?(0.98, "Ordino i risultati")
        candidates.sort { $0.size > $1.size }
        let result = Array(candidates.prefix(options.maxResults))
        AppLog.write("Large files scan: \(result.count) file, \(ByteFormatter.compact(result.reduce(0) { $0 + $1.size }))")
        _ = started
        return result
    }
}
