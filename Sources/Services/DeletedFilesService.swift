import Foundation

/// Trova file *eliminati* che sono realmente recuperabili:
/// - ancora presenti nel Cestino di qualsiasi disco (nome, tipo e contenuto intatti);
/// - assenti dal disco ma presenti nell'ultimo backup Time Machine o in uno snapshot APFS locale.
enum DeletedFilesService {
    struct Found {
        var items: [RecoveryCandidate]
        var errors: [String]
        var root: URL?
    }

    static let maxItems = 20_000

    // MARK: - Cestino

    /// Tutti i cestini dell'utente: ~/.Trash e /Volumes/<disco>/.Trashes/<uid>.
    static func trashLocations() -> [(url: URL, volumeRoot: URL)] {
        var result: [(URL, URL)] = [(SafetyPolicy.trash, URL(fileURLWithPath: "/"))]
        let uid = getuid()
        for volume in ScanRoots.externalVolumes() {
            let trash = volume.appendingPathComponent(".Trashes/\(uid)", isDirectory: true)
            if FileManager.default.fileExists(atPath: trash.path) {
                result.append((trash, volume))
            }
        }
        return result
    }

    static func trashItems(
        progress: ((Double, String) -> Void)? = nil,
        isCancelled: () -> Bool = { false }
    ) -> Found {
        var items: [RecoveryCandidate] = []
        var errors: [String] = []
        let locations = trashLocations()
        let fm = FileManager.default
        let keys: [URLResourceKey] = [
            .isDirectoryKey, .isPackageKey, .fileSizeKey, .totalFileAllocatedSizeKey,
            .addedToDirectoryDateKey, .contentModificationDateKey, .isSymbolicLinkKey
        ]
        for (index, location) in locations.enumerated() {
            if isCancelled() { break }
            progress?(Double(index) / Double(max(1, locations.count)), "Leggo il Cestino di \(volumeName(location.volumeRoot))")
            let topLevel: [URL]
            do {
                topLevel = try fm.contentsOfDirectory(at: location.url, includingPropertiesForKeys: keys, options: [])
            } catch {
                errors.append("Cestino di \(volumeName(location.volumeRoot)) non leggibile: \(error.localizedDescription)")
                continue
            }
            let putBack = putBackLocations(trash: location.url)
            for top in topLevel where top.lastPathComponent != ".DS_Store" {
                if isCancelled() || items.count >= maxItems { break }
                let values = try? top.resourceValues(forKeys: Set(keys))
                let deletedOn = values?.addedToDirectoryDate ?? values?.contentModificationDate
                let originalParent = putBack[top.lastPathComponent].map { location.volumeRoot.appendingPathComponent($0.parent, isDirectory: true) }
                let originalName = putBack[top.lastPathComponent]?.name ?? top.lastPathComponent

                let isFolder = values?.isDirectory == true && values?.isPackage != true
                if !isFolder {
                    items.append(candidate(
                        url: top,
                        deletedOn: deletedOn,
                        originalPath: originalParent?.appendingPathComponent(originalName).path,
                        note: "Nel Cestino di \(volumeName(location.volumeRoot))"
                    ))
                    continue
                }
                // Cartella eliminata: elenco i file contenuti, ognuno recuperabile singolarmente.
                guard let enumerator = fm.enumerator(
                    at: top,
                    includingPropertiesForKeys: keys,
                    options: [.skipsPackageDescendants]
                ) else { continue }
                for case let url as URL in enumerator {
                    if isCancelled() || items.count >= maxItems { break }
                    guard url.lastPathComponent != ".DS_Store",
                          let v = try? url.resourceValues(forKeys: Set(keys)),
                          v.isSymbolicLink != true else { continue }
                    if v.isDirectory == true && v.isPackage != true { continue }
                    let relative = String(url.path.dropFirst(top.path.count))
                    let original = originalParent.map {
                        $0.appendingPathComponent(originalName).path + relative
                    }
                    items.append(candidate(
                        url: url,
                        deletedOn: deletedOn,
                        originalPath: original,
                        note: "Nella cartella eliminata \"\(top.lastPathComponent)\""
                    ))
                }
            }
        }
        items.sort { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        progress?(0.99, "\(items.count) file nel Cestino")
        return Found(items: items, errors: errors, root: SafetyPolicy.trash)
    }

    /// Se la lettura normale del Cestino è negata, riprova in sola lettura dopo il prompt macOS.
    /// L'autorizzazione amministratore non sostituisce Accesso completo al disco (TCC).
    static func privilegedTrashItems(
        progress: ((Double, String) -> Void)? = nil,
        isCancelled: () -> Bool = { false }
    ) -> Found {
        let locations = trashLocations()
        guard let script = Bundle.main.resourceURL?.appendingPathComponent("privileged_file_search.py"),
              FileManager.default.isReadableFile(atPath: script.path) else {
            return Found(items: [], errors: ["Componente di ricerca amministratore non disponibile."], root: SafetyPolicy.trash)
        }
        let cancelMarker = FileManager.default.temporaryDirectory
            .appendingPathComponent("cleanmydevice-trash-cancel-\(UUID().uuidString)")
        let payload: [String: Any] = [
            "mode": "trash",
            "roots": locations.map { $0.url.path },
            "maxItems": maxItems,
            "maxEntries": 300_000,
            "cancelPath": cancelMarker.path
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else {
            return Found(items: [], errors: ["Impossibile preparare la ricerca amministratore del Cestino."], root: SafetyPolicy.trash)
        }

        progress?(0.94, "macOS chiederà l’autorizzazione per rileggere i Cestini")
        let result = PrivilegedCommandService.runCancellable(
            arguments: ["/usr/bin/python3", script.path, data.base64EncodedString()],
            timeout: 600,
            cancelMarker: cancelMarker,
            isCancelled: isCancelled
        )
        try? FileManager.default.removeItem(at: cancelMarker)
        guard result.succeeded,
              let output = result.stdout.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: output) as? [String: Any] else {
            let detail = result.combined.isEmpty
                ? "La rilettura del Cestino come amministratore non è riuscita o la password è stata annullata."
                : result.combined
            return Found(items: [], errors: ["Richiesta amministratore non completata: \(detail)"], root: SafetyPolicy.trash)
        }
        if let error = object["error"] as? String {
            return Found(items: [], errors: [error], root: SafetyPolicy.trash)
        }

        let unreadablePaths = Set((object["unreadableRoots"] as? [String] ?? []).map {
            URL(fileURLWithPath: $0).standardizedFileURL.path
        })
        var errors = locations.compactMap { location -> String? in
            guard unreadablePaths.contains(location.url.standardizedFileURL.path) else { return nil }
            return "Il Cestino di \(volumeName(location.volumeRoot)) è ancora bloccato da macOS. Attiva Accesso completo al disco nelle impostazioni e riavvia CleanMyDevice."
        }
        let rows = object["items"] as? [[String: Any]] ?? []
        let items = rows.compactMap { row -> RecoveryCandidate? in
            guard let path = row["path"] as? String else { return nil }
            let url = URL(fileURLWithPath: path)
            let volumeRootPath = row["root"] as? String ?? SafetyPolicy.trash.path
            let volumeRoot = locations.first(where: { $0.url.standardizedFileURL.path == URL(fileURLWithPath: volumeRootPath).standardizedFileURL.path })?.volumeRoot
                ?? URL(fileURLWithPath: "/")
            return candidate(
                url: url,
                deletedOn: nil,
                originalPath: nil,
                note: "Nel Cestino di \(volumeName(volumeRoot)) · rilevato con autorizzazione amministratore"
            )
        }
        if ((object["unreadableFolders"] as? NSNumber)?.intValue ?? 0) > 0, errors.isEmpty {
            errors.append("Alcune cartelle del Cestino sono ancora inaccessibili. Controlla Accesso completo al disco nelle impostazioni di macOS.")
        }
        progress?(0.99, "\(items.count) file nel Cestino · ricerca amministratore")
        return Found(items: items, errors: errors, root: SafetyPolicy.trash)
    }

    private static func candidate(url: URL, deletedOn: Date?, originalPath: String?, note: String) -> RecoveryCandidate {
        RecoveryCandidate(
            kind: .other,
            offset: 0,
            size: FileTools.size(of: url),
            confidence: 1,
            source: url,
            note: note,
            displayName: url.lastPathComponent,
            date: deletedOn,
            origin: .trash,
            fileExtension: url.pathExtension,
            originalPath: originalPath
        )
    }

    private static func volumeName(_ root: URL) -> String {
        root.path == "/" ? "Macintosh HD" : root.lastPathComponent
    }

    /// Legge da .DS_Store del Cestino la posizione originale ("Rimetti al suo posto" del Finder):
    /// record `ptbL` (cartella originale, relativa alla radice del volume) e `ptbN` (nome originale).
    static func putBackLocations(trash: URL) -> [String: (parent: String, name: String)] {
        guard let data = try? Data(contentsOf: trash.appendingPathComponent(".DS_Store")) else { return [:] }
        let bytes = [UInt8](data)
        var parents: [String: String] = [:]
        var names: [String: String] = [:]
        for (code, isParent) in [(Array("ptbLustr".utf8), true), (Array("ptbNustr".utf8), false)] {
            var i = 0
            while i + code.count + 4 <= bytes.count {
                guard bytes[i] == code[0], Array(bytes[i..<(i + code.count)]) == code else { i += 1; continue }
                if let owner = ownerName(bytes, recordStart: i),
                   let value = utf16String(bytes, lengthAt: i + code.count) {
                    if isParent { parents[owner] = value } else { names[owner] = value }
                }
                i += code.count
            }
        }
        var result: [String: (String, String)] = [:]
        for (owner, parent) in parents {
            result[owner] = (parent, names[owner] ?? owner)
        }
        return result
    }

    /// Il nome del file proprietario precede il codice del record: [len UInt32 BE][UTF-16BE].
    private static func ownerName(_ bytes: [UInt8], recordStart: Int) -> String? {
        for length in 1...1024 {
            let lenOffset = recordStart - length * 2 - 4
            guard lenOffset >= 0 else { return nil }
            let value = Int(bytes[lenOffset]) << 24 | Int(bytes[lenOffset + 1]) << 16
                | Int(bytes[lenOffset + 2]) << 8 | Int(bytes[lenOffset + 3])
            if value == length {
                let start = lenOffset + 4
                return decodeUTF16BE(Array(bytes[start..<(start + length * 2)]))
            }
        }
        return nil
    }

    private static func utf16String(_ bytes: [UInt8], lengthAt offset: Int) -> String? {
        guard offset + 4 <= bytes.count else { return nil }
        let length = Int(bytes[offset]) << 24 | Int(bytes[offset + 1]) << 16 | Int(bytes[offset + 2]) << 8 | Int(bytes[offset + 3])
        let start = offset + 4
        guard length > 0, length < 4096, start + length * 2 <= bytes.count else { return nil }
        return decodeUTF16BE(Array(bytes[start..<(start + length * 2)]))
    }

    private static func decodeUTF16BE(_ raw: [UInt8]) -> String? {
        String(data: Data(raw), encoding: .utf16BigEndian)
    }

    // MARK: - Backup / snapshot

    static func backupDeletedItems(
        progress: ((Double, String) -> Void)? = nil,
        isCancelled: () -> Bool = { false }
    ) -> Found {
        progress?(0.05, "Cerco backup Time Machine e snapshot APFS")
        guard let root = backupDataRoot() else {
            return Found(
                items: [],
                errors: [
                    "Nessun backup Time Machine collegato e nessuno snapshot APFS locale disponibile.",
                    "Su SSD/APFS macOS può inviare TRIM dopo lo svuotamento. Se il dispositivo ha già liberato quei blocchi, il recupero software non è possibile; controlla eventuali snapshot o backup."
                ],
                root: nil
            )
        }
        let user = NSUserName()
        let folders = ["Desktop", "Documents", "Downloads", "Pictures", "Movies", "Music"]
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .contentModificationDateKey, .isSymbolicLinkKey]
        var items: [RecoveryCandidate] = []
        for (index, folder) in folders.enumerated() {
            if isCancelled() || items.count >= maxItems { break }
            progress?(0.1 + 0.85 * Double(index) / Double(folders.count), "Confronto \(folder) con il backup")
            let backupFolder = root.appendingPathComponent("Users/\(user)/\(folder)", isDirectory: true)
            guard let enumerator = fm.enumerator(
                at: backupFolder,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }
            for case let url as URL in enumerator {
                if isCancelled() || items.count >= maxItems { break }
                guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isSymbolicLink != true else { continue }
                let relative = String(url.path.dropFirst(root.path.count))
                let livePath = "/" + relative.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                if v.isDirectory == true && v.isPackage != true {
                    // Intera cartella eliminata: continuo a scendere per elencarne i file.
                    continue
                }
                if fm.fileExists(atPath: livePath) { continue }
                items.append(RecoveryCandidate(
                    kind: .other,
                    offset: 0,
                    size: FileTools.size(of: url),
                    confidence: 1,
                    source: url,
                    note: "Eliminato dal disco, presente nel backup",
                    displayName: url.lastPathComponent,
                    date: v.contentModificationDate,
                    origin: .backup,
                    fileExtension: url.pathExtension,
                    originalPath: livePath
                ))
            }
        }
        items.sort { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        progress?(0.99, "\(items.count) file eliminati trovati nel backup")
        return Found(items: items, errors: [], root: root)
    }

    /// Radice del volume dati nell'ultimo backup (Time Machine) o in uno snapshot APFS montato.
    static func backupDataRoot() -> URL? {
        let user = NSUserName()
        let fm = FileManager.default
        func dataRoot(in base: URL) -> URL? {
            if fm.fileExists(atPath: base.appendingPathComponent("Users/\(user)").path) { return base }
            let children = (try? fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? []
            for child in children where fm.fileExists(atPath: child.appendingPathComponent("Users/\(user)").path) {
                return child
            }
            return nil
        }
        // 1) Time Machine (disco di backup collegato).
        if let tmutil = Shell.which("tmutil") {
            let out = Shell.run(tmutil, ["listbackups"], timeout: 20).stdout
            let paths = out.split(separator: "\n").map(String.init).filter { $0.hasPrefix("/") && fm.fileExists(atPath: $0) }
            if let latest = paths.last, let root = dataRoot(in: URL(fileURLWithPath: latest)) {
                return root
            }
        }
        // 2) Snapshot APFS locale già montato da CleanMyDevice.
        let mount = URL(fileURLWithPath: "/private/tmp/cleanmydevice-snapshot")
        if let root = dataRoot(in: mount) { return root }
        // 3) Snapshot APFS locale da montare (richiede la password di amministratore).
        if let snapshot = latestLocalSnapshot(), mountSnapshot(snapshot, at: mount), let root = dataRoot(in: mount) {
            return root
        }
        return nil
    }

    static func latestLocalSnapshot() -> String? {
        guard let tmutil = Shell.which("tmutil") else { return nil }
        let out = Shell.run(tmutil, ["listlocalsnapshots", "/System/Volumes/Data"], timeout: 15).stdout
        return out.split(separator: "\n").map(String.init).filter { $0.hasPrefix("com.apple.") }.sorted().last
    }

    private static func mountSnapshot(_ name: String, at mount: URL) -> Bool {
        let safe = name.replacingOccurrences(of: "'", with: "")
        let command = "mkdir -p '\(mount.path)' && /sbin/mount_apfs -o rdonly,nobrowse -s '\(safe)' /System/Volumes/Data '\(mount.path)'"
        let script = "do shell script \"\(command)\" with administrator privileges"
        guard let osascript = Shell.which("osascript") else { return false }
        let result = Shell.run(osascript, ["-e", script], timeout: 120)
        AppLog.write("Mount snapshot \(safe): exit=\(result.status)")
        return result.succeeded
    }
}
