import Foundation

/// Mappa dello spazio occupato (Space Lens): calcola una volta la dimensione di ogni cartella
/// sotto una radice, poi la navigazione tra le cartelle è istantanea.
final class SpaceLensTree {
    struct Node {
        var path: String
        var name: String
        var size: Int64
        var isDirectory: Bool
        var isPackage: Bool
        var fileCount: Int
    }

    let root: String
    let scannedAt: Date
    private(set) var dirSizes: [String: Int64] = [:]
    private(set) var dirCounts: [String: Int] = [:]
    private(set) var children: [String: [String]] = [:]      // solo sottocartelle
    private(set) var bigFiles: [String: [(String, Int64)]] = [:] // file >= soglia per cartella
    private(set) var smallFiles: [String: (Int64, Int)] = [:]    // somma e numero dei file piccoli
    private(set) var packages = Set<String>()
    private(set) var unreadable: [String] = []
    private(set) var totalFiles = 0
    static let bigFileThreshold: Int64 = 2_000_000

    private struct FileRecord: Codable {
        let path: String
        let size: Int64
    }

    private struct SmallFileRecord: Codable {
        let size: Int64
        let count: Int
    }

    private struct Snapshot: Codable {
        let version: Int
        let root: String
        let scannedAt: Date
        let dirSizes: [String: Int64]
        let dirCounts: [String: Int]
        let children: [String: [String]]
        let bigFiles: [String: [FileRecord]]
        let smallFiles: [String: SmallFileRecord]
        let packages: Set<String>
        let unreadable: [String]
        let totalFiles: Int
    }

    private static func normalizedComparisonPath(_ path: String) -> String {
        let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
        guard standardized != "/" else { return standardized }
        return "/" + standardized.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    static var lastScanURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("CleanMyDevice", isDirectory: true)
            .appendingPathComponent("SpaceLens", isDirectory: true)
            .appendingPathComponent("last-scan.plist")
    }

    init(root: String) {
        // /var → /private/var ecc.: i percorsi restituiti dall'enumeratore sono quelli reali.
        if let real = realpath(root, nil) {
            self.root = String(cString: real)
            free(real)
        } else {
            self.root = root
        }
        self.scannedAt = Date()
    }

    private init(snapshot: Snapshot) {
        root = snapshot.root
        scannedAt = snapshot.scannedAt
        dirSizes = snapshot.dirSizes
        dirCounts = snapshot.dirCounts
        children = snapshot.children
        bigFiles = snapshot.bigFiles.mapValues { $0.map { ($0.path, $0.size) } }
        smallFiles = snapshot.smallFiles.mapValues { ($0.size, $0.count) }
        packages = snapshot.packages
        unreadable = snapshot.unreadable
        totalFiles = snapshot.totalFiles
    }

    func saveLastScan() throws {
        guard let url = Self.lastScanURL else { throw CocoaError(.fileNoSuchFile) }
        try saveSnapshot(to: url)
    }

    func saveSnapshot(to url: URL) throws {
        let snapshot = Snapshot(
            version: 2,
            root: root,
            scannedAt: scannedAt,
            dirSizes: dirSizes,
            dirCounts: dirCounts,
            children: children,
            bigFiles: bigFiles.mapValues { files in files.map { FileRecord(path: $0.0, size: $0.1) } },
            smallFiles: smallFiles.mapValues { SmallFileRecord(size: $0.0, count: $0.1) },
            packages: packages,
            unreadable: unreadable,
            totalFiles: totalFiles
        )
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(snapshot)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    static func loadLastScan() -> SpaceLensTree? {
        guard let url = lastScanURL else { return nil }
        return loadSnapshot(from: url)
    }

    static func loadSnapshot(from url: URL) -> SpaceLensTree? {
        guard let data = try? Data(contentsOf: url),
              let snapshot = try? PropertyListDecoder().decode(Snapshot.self, from: data),
              snapshot.version == 2 else { return nil }
        return SpaceLensTree(snapshot: snapshot)
    }

    /// Accumulatore locale: ogni worker ne usa uno, poi vengono uniti (niente lock nel ciclo caldo).
    private final class Acc {
        var dirSizes: [String: Int64] = [:]
        var dirCounts: [String: Int] = [:]
        var children: [String: [String]] = [:]
        var bigFiles: [String: [(String, Int64)]] = [:]
        var smallFiles: [String: (Int64, Int)] = [:]
        var packages = Set<String>()
        var unreadable: [String] = []
        var files = 0
        var bytes: Int64 = 0
    }

    private static let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isSymbolicLinkKey]
    private static let keySet = Set(keys)

    func build(progress: ((Double, String) -> Void)?, isCancelled: @escaping () -> Bool) {
        let rootURL = URL(fileURLWithPath: root, isDirectory: true)
        let usedEstimate: Int64 = {
            guard let v = try? rootURL.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]),
                  let total = v.volumeTotalCapacity, let free = v.volumeAvailableCapacity else { return 0 }
            return Int64(total - free)
        }()
        // /.nofollow is an empty runtime shim on this host, but its resource values
        // can expose a virtual file tree unrelated to the Macintosh HD volume.
        let skip: Set<String> = Set((root == "/" ? ["/System", "/Volumes", "/dev", "/private/var/vm", "/cores", "/.nofollow"] : [])
            .map(Self.normalizedComparisonPath))

        // Primo livello: i file vanno nella radice, le cartelle diventano lavori paralleli.
        let rootAcc = Acc()
        var topDirs: [(URL, Bool)] = []
        let entries = (try? FileManager.default.contentsOfDirectory(at: rootURL, includingPropertiesForKeys: Self.keys, options: [])) ?? []
        for url in entries {
            guard let v = try? url.resourceValues(forKeys: Self.keySet), v.isSymbolicLink != true else { continue }
            if v.isDirectory == true {
                if skip.contains(Self.normalizedComparisonPath(url.path)) { continue }
                topDirs.append((url, v.isPackage == true))
            } else {
                let size = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
                Self.addFile(path: url.path, size: size, parent: root, acc: rootAcc, record: true)
            }
        }

        let lock = NSLock()
        var accs: [Acc] = []
        var done = 0
        var progressBytes: Int64 = rootAcc.bytes
        let report: (Acc) -> Void = { acc in
            lock.lock()
            accs.append(acc)
            done += 1
            progressBytes += acc.bytes
            let fraction = usedEstimate > 0 ? min(0.97, Double(progressBytes) / Double(usedEstimate)) : Double(done) / Double(max(1, topDirs.count))
            let text = "\(done)/\(topDirs.count) cartelle · \(ByteFormatter.compact(progressBytes)) misurati"
            lock.unlock()
            progress?(fraction, text)
        }
        DispatchQueue.concurrentPerform(iterations: topDirs.count) { index in
            if isCancelled() { return }
            let (url, isPackage) = topDirs[index]
            let acc = Acc()
            acc.children[root, default: []].append(url.path)
            if isPackage { acc.packages.insert(url.path) }
            let (size, count) = Self.walk(url, record: !isPackage, acc: acc, isCancelled: isCancelled)
            acc.dirSizes[url.path] = size
            acc.dirCounts[url.path] = count
            report(acc)
        }
        if isCancelled() { return }

        // Unione dei risultati.
        var all = accs
        all.append(rootAcc)
        for acc in all {
            dirSizes.merge(acc.dirSizes, uniquingKeysWith: +)
            dirCounts.merge(acc.dirCounts, uniquingKeysWith: +)
            children.merge(acc.children, uniquingKeysWith: +)
            bigFiles.merge(acc.bigFiles, uniquingKeysWith: +)
            smallFiles.merge(acc.smallFiles) { ($0.0 + $1.0, $0.1 + $1.1) }
            packages.formUnion(acc.packages)
            unreadable.append(contentsOf: acc.unreadable)
            totalFiles += acc.files
        }
        var rootSize: Int64 = rootAcc.bytes
        var rootCount = rootAcc.files
        for (url, _) in topDirs {
            rootSize += dirSizes[url.path] ?? 0
            rootCount += dirCounts[url.path] ?? 0
        }
        dirSizes[root] = rootSize
        dirCounts[root] = rootCount
        unreadable = Array(unreadable.prefix(50))
    }

    private static func addFile(path: String, size: Int64, parent: String, acc: Acc, record: Bool) {
        acc.files += 1
        acc.bytes += size
        guard record else { return }
        if size >= bigFileThreshold {
            acc.bigFiles[parent, default: []].append((path, size))
        } else {
            let current = acc.smallFiles[parent] ?? (0, 0)
            acc.smallFiles[parent] = (current.0 + size, current.1 + 1)
        }
    }

    /// Visita ricorsiva: restituisce (byte, file) della cartella. `record` = falso dentro i pacchetti (.app ecc.).
    @discardableResult
    private static func walk(_ dir: URL, record: Bool, acc: Acc, isCancelled: () -> Bool) -> (Int64, Int) {
        if isCancelled() { return (0, 0) }
        let path = dir.path
        let entries: [URL]
        do {
            entries = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys, options: [])
        } catch {
            acc.unreadable.append(path)
            return (0, 0)
        }
        var size: Int64 = 0
        var count = 0
        for url in entries {
            guard let v = try? url.resourceValues(forKeys: keySet), v.isSymbolicLink != true else { continue }
            if v.isDirectory == true {
                let isPackage = v.isPackage == true
                let childRecord = record && !isPackage
                if record {
                    acc.children[path, default: []].append(url.path)
                    if isPackage { acc.packages.insert(url.path) }
                }
                let (s, c) = walk(url, record: childRecord, acc: acc, isCancelled: isCancelled)
                size += s
                count += c
                if record {
                    acc.dirSizes[url.path] = s
                    acc.dirCounts[url.path] = c
                }
            } else {
                let fileSize = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
                size += fileSize
                count += 1
                addFile(path: url.path, size: fileSize, parent: path, acc: acc, record: record)
            }
        }
        return (size, count)
    }

    func size(of path: String) -> Int64 { dirSizes[path] ?? 0 }

    /// Contenuto di una cartella ordinato per dimensione (cartelle, file grandi, "altri file").
    func items(in path: String, limit: Int = 60) -> [Node] {
        var nodes: [Node] = []
        for child in children[path] ?? [] {
            let size = dirSizes[child] ?? 0
            guard size > 0 else { continue }
            nodes.append(Node(path: child, name: (child as NSString).lastPathComponent, size: size,
                              isDirectory: true, isPackage: packages.contains(child), fileCount: dirCounts[child] ?? 0))
        }
        for (file, size) in bigFiles[path] ?? [] {
            nodes.append(Node(path: file, name: (file as NSString).lastPathComponent, size: size,
                              isDirectory: false, isPackage: false, fileCount: 1))
        }
        nodes.sort { $0.size > $1.size }
        var result = Array(nodes.prefix(limit))
        let rest = nodes.dropFirst(limit).reduce(Int64(0)) { $0 + $1.size }
        let small = smallFiles[path] ?? (0, 0)
        if rest + small.0 > 0 {
            result.append(Node(path: path + "/…", name: "Altri file", size: rest + small.0,
                               isDirectory: false, isPackage: false, fileCount: small.1 + max(0, nodes.count - limit)))
        }
        return result
    }

    /// Dopo una rimozione aggiorna le dimensioni senza rifare la scansione.
    func remove(path: String, size: Int64) {
        var dir = (path as NSString).deletingLastPathComponent
        while true {
            dirSizes[dir, default: 0] = max(0, (dirSizes[dir] ?? 0) - size)
            if dir == root || dir.count <= root.count || dir == "/" { break }
            dir = (dir as NSString).deletingLastPathComponent
        }
        let parent = (path as NSString).deletingLastPathComponent
        children[parent]?.removeAll { $0 == path }
        bigFiles[parent]?.removeAll { $0.0 == path }
        dirSizes.removeValue(forKey: path)
    }
}
