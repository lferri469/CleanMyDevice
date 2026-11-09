import Foundation

struct DuplicateOptions {
    var minSize: Int64 = 1_000_000
    var maxFiles: Int = 400_000
    var maxGroups: Int = 3000
    var roots: [URL]? = nil
    /// Volumi da includere (percorso di mount). nil = tutti i dischi.
    var volumes: Set<String>? = nil
}

enum DuplicateScanner {
    static func defaultRoots(volumes: Set<String>? = nil) -> [URL] {
        ScanRoots.allDisks(volumes: volumes)
    }

    /// File dentro app, librerie Foto/Musica e framework: eliminarli romperebbe l'app che li usa.
    static func isInsideBundle(_ path: String) -> Bool {
        let markers = [".app/", ".photoslibrary/", ".musiclibrary/", ".framework/", ".bundle/", ".plugin/",
                       ".appex/", ".kext/", ".xpc/", ".lrdata/", ".lrcat-data/", ".fcpbundle/", ".imovielibrary/",
                       ".tvlibrary/", ".photolibrary/", ".aplibrary/", ".git/"]
        return markers.contains { path.contains($0) }
    }

    static func scan(
        options: DuplicateOptions = DuplicateOptions(),
        progress: ((Double, String) -> Void)? = nil,
        isCancelled: () -> Bool = { false }
    ) -> [DuplicateGroup] {
        let roots = options.roots ?? defaultRoots(volumes: options.volumes)
        progress?(0.02, "Raccolgo i file da \(roots.count) posizioni")
        var files: [URL] = []
        let home = FileManager.default.homeDirectoryForCurrentUser
        let excluded = [
            home.appendingPathComponent("Library", isDirectory: true),
            home.appendingPathComponent(".Trash", isDirectory: true)
        ]
        for (index, root) in roots.enumerated() {
            if isCancelled() { return [] }
            if files.count >= options.maxFiles { break }
            progress?(0.02 + 0.08 * Double(index) / Double(max(1, roots.count)), "Indicizzo \(root.lastPathComponent)")
            // Walk every selected root. Spotlight can return a successful but partial
            // result when indexing is incomplete, which made the scan silently miss files.
            let found = enumerateCandidates(
                in: root,
                minSize: options.minSize,
                maxFiles: options.maxFiles - files.count,
                excluding: excluded,
                isCancelled: isCancelled
            )
            files.append(contentsOf: found)
        }
        files = files.filter { !isInsideBundle($0.path) }
        progress?(0.10, "Confronto \(files.count) file")
        var bySize: [Int64: [URL]] = [:]
        // Hard link: stesso file fisico con più nomi. Non è un duplicato e rimuoverlo non libera spazio.
        var seenInodes = Set<String>()
        for url in files {
            if isCancelled() { return [] }
            guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .fileResourceIdentifierKey, .volumeIdentifierKey]),
                  let size = values.fileSize,
                  Int64(size) >= options.minSize else { continue }
            if let fileID = values.fileResourceIdentifier, let volumeID = values.volumeIdentifier {
                let key = "\(volumeID)-\(fileID)"
                if !seenInodes.insert(key).inserted { continue }
            }
            bySize[Int64(size), default: []].append(url)
        }

        let candidates = bySize.filter { $0.value.count > 1 }
        let totalCandidates = max(1, candidates.count)
        var groups: [DuplicateGroup] = []
        var processed = 0

        for (size, urls) in candidates.sorted(by: { $0.key * Int64($0.value.count) > $1.key * Int64($1.value.count) }) {
            if isCancelled() { break }
            processed += 1
            progress?(0.08 + 0.86 * Double(processed) / Double(totalCandidates), "Confronto \(urls.count) file da \(ByteFormatter.compact(Int64(size)))")
            var byPrefix: [String: [URL]] = [:]
            for url in urls {
                if isCancelled() { break }
                if let prefix = FileTools.sha256Prefix(of: url) {
                    byPrefix[prefix, default: []].append(url)
                }
            }
            var byHash: [String: [URL]] = [:]
            for prefixGroup in byPrefix.values where prefixGroup.count > 1 {
                for url in prefixGroup {
                    if isCancelled() { break }
                    progress?(0.08 + 0.86 * Double(processed) / Double(totalCandidates), "Verifico \(prefixGroup.count) file da \(ByteFormatter.compact(Int64(size)))")
                    // Prefix hashing is only a cheap prefilter. Confirm every group
                    // with the complete file so large files with matching ends do
                    // not become false duplicates.
                    let hash = FileTools.sha256(of: url)
                    if let hash {
                        byHash[hash, default: []].append(url)
                    }
                }
            }
            for (hash, sameFiles) in byHash where sameFiles.count > 1 {
                // Conservo la copia più "importante" (sistema/app/cartelle personali), a parità la più vecchia.
                func date(_ url: URL) -> Date {
                    let v = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
                    return v?.creationDate ?? v?.contentModificationDate ?? .distantFuture
                }
                let sorted = sameFiles
                    .map { (url: $0, priority: FileAdvisor.keepPriority(path: $0.path), date: date($0)) }
                    .sorted { $0.priority != $1.priority ? $0.priority > $1.priority : $0.date < $1.date }
                    .map(\.url)
                guard let keep = sorted.first else { continue }
                groups.append(
                    DuplicateGroup(
                        hash: hash,
                        size: Int64(size),
                        files: sorted,
                        keepURL: keep,
                        selectedFiles: []
                    )
                )
            }
            if groups.count >= options.maxGroups { break }
        }

        groups.sort { $0.wastedBytes > $1.wastedBytes }
        progress?(0.99, "Duplicati trovati")
        AppLog.write("Duplicate scan: \(groups.count) gruppi")
        return groups
    }

    private static func enumerateCandidates(
        in root: URL,
        minSize: Int64,
        maxFiles: Int,
        excluding excludedRoots: [URL],
        isCancelled: () -> Bool
    ) -> [URL] {
        guard maxFiles > 0 else { return [] }
        let excludedPaths = excludedRoots.map { $0.standardizedFileURL.path }
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        var found: [URL] = []
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: keys,
            options: [.skipsPackageDescendants]
        ) else { return [] }

        for case let url as URL in enumerator {
            if isCancelled() || found.count >= maxFiles { break }
            let path = url.standardizedFileURL.path
            if isInsideBundle(path + "/") {
                enumerator.skipDescendants()
                continue
            }
            if excludedPaths.contains(where: { path == $0 || path.hasPrefix($0 + "/") }) {
                enumerator.skipDescendants()
                continue
            }
            guard let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true,
                  values.isSymbolicLink != true,
                  let size = values.fileSize,
                  Int64(size) >= minSize else { continue }
            found.append(url)
        }
        return found
    }
}
