import Foundation

/// Consiglio su un file trovato da una scansione: di chi è e se conviene rimuoverlo.
struct FileAdvice {
    enum Verdict: Int {
        case recommended = 0  // consigliato rimuovere
        case review = 1       // da valutare
        case avoid = 2        // meglio evitare

        var key: String { ["recommended", "review", "avoid"][rawValue] }
        var title: String { ["Consigliato rimuovere", "Da valutare", "Meglio evitare"][rawValue] }
    }

    /// Proprietario/natura del file: "Sistema", "App", "Personale", "Modello AI", …
    var owner: String
    /// true se appartiene a macOS o al funzionamento di un'app.
    var isSystem: Bool
    var verdict: Verdict
    var reason: String

    var json: [String: Any] {
        [
            "owner": owner,
            "isSystem": isSystem,
            "verdict": verdict.key,
            "verdictTitle": verdict.title,
            "reason": reason
        ]
    }
}

/// Classificatore euristico basato su percorso ed estensione. Non legge il contenuto dei file.
enum FileAdvisor {
    private static let home = FileManager.default.homeDirectoryForCurrentUser.path

    /// - Parameter isDuplicateCopy: true se esiste un'altra copia identica che verrà conservata.
    static func assess(path: String, isDuplicateCopy: Bool = false) -> FileAdvice {
        let p = path
        let lower = p.lowercased()
        let ext = (p as NSString).pathExtension.lowercased()
        let name = (p as NSString).lastPathComponent.lowercased()

        // 1) macOS e componenti di sistema.
        let systemPrefixes = ["/System/", "/Library/", "/usr/", "/bin/", "/sbin/", "/private/", "/opt/", "/cores/"]
        if systemPrefixes.contains(where: { p.hasPrefix($0) }) {
            return FileAdvice(owner: "Sistema", isSystem: true, verdict: .avoid,
                              reason: "File di macOS o di un componente installato a livello di sistema.")
        }
        if p.hasPrefix("/Applications/") || lower.contains(".app/") {
            return FileAdvice(owner: "App", isSystem: true, verdict: .avoid,
                              reason: "Fa parte di un'applicazione: rimuoverlo può impedirne l'avvio.")
        }
        if p.hasPrefix(home + "/Library/") {
            if lower.contains("/caches/") || lower.contains("/logs/") {
                return FileAdvice(owner: "Cache", isSystem: true, verdict: .recommended,
                                  reason: "Cache o log: viene ricreato automaticamente se serve.")
            }
            if lower.contains("/mobile documents/") || lower.contains("/cloudstorage/") {
                return FileAdvice(owner: "Cloud", isSystem: false, verdict: .review,
                                  reason: "Sincronizzato con il cloud: eliminarlo lo rimuove anche da iCloud/Drive.")
            }
            return FileAdvice(owner: "Dati app", isSystem: true, verdict: .avoid,
                              reason: "Dati interni di un'app (impostazioni, database, contenitori).")
        }

        // 2) Backup e volumi in sola lettura.
        if lower.contains("backups.backupdb") || lower.contains("/.timemachine/") || lower.contains("/mobilesync/backup/") {
            return FileAdvice(owner: "Backup", isSystem: true, verdict: .avoid,
                              reason: "Fa parte di un backup: rimuoverlo può rendere il backup inutilizzabile.")
        }
        if p.hasPrefix("/Volumes/"), isReadOnlyVolume(p) {
            return FileAdvice(owner: "Sola lettura", isSystem: true, verdict: .avoid,
                              reason: "Volume in sola lettura (es. immagine disco montata): non modificabile.")
        }

        // 3) Sviluppo e strumenti.
        if lower.contains("/.git/") {
            return FileAdvice(owner: "Sviluppo", isSystem: true, verdict: .avoid,
                              reason: "Storico Git di un progetto: rimuoverlo corrompe il repository.")
        }
        if lower.contains("/node_modules/") || lower.contains("/site-packages/") || lower.contains("/.venv/")
            || lower.contains("/venv/") || lower.contains("/deriveddata/") || lower.contains("/.gradle/")
            || lower.contains("/target/debug/") || lower.contains("/target/release/") || lower.contains("/__pycache__/") {
            return FileAdvice(owner: "Sviluppo", isSystem: true, verdict: .review,
                              reason: "Dipendenza o build di un progetto: si rigenera (npm install, pip, build), ma il progetto non funziona finché non lo fai.")
        }

        // 4) Modelli AI e cache di download.
        let modelExts: Set<String> = ["safetensors", "gguf", "ckpt", "pt", "pth", "onnx", "mlmodel", "bin", "h5", "tflite"]
        if lower.contains("/huggingface/") || lower.contains("/hf_home/") || lower.contains("/models--")
            || lower.contains("/.ollama/") || lower.contains("/lm studio/") || lower.contains("/.lmstudio/")
            || (modelExts.contains(ext) && (lower.contains("model") || lower.contains("/checkpoints/") || lower.contains("/lora")))
            || (lower.contains("/blobs/") && name.count >= 40) {
            if isDuplicateCopy {
                return FileAdvice(owner: "Modello AI", isSystem: false, verdict: .review,
                                  reason: "Modello AI usato da un programma: se lo togli da questa cartella potrebbe essere riscaricato o smettere di funzionare in quel programma.")
            }
            return FileAdvice(owner: "Modello AI", isSystem: false, verdict: .review,
                              reason: "Modello AI: occupa molto spazio, ma eliminarlo obbliga a riscaricarlo.")
        }
        if lower.contains("/.cache/") || lower.contains("/cache/") || lower.contains("/caches/")
            || lower.contains("/tmp/") || lower.hasSuffix(".tmp") || lower.contains("/temp/") {
            return FileAdvice(owner: "Cache", isSystem: false, verdict: .recommended,
                              reason: "File temporaneo o di cache: viene ricreato se serve.")
        }

        // 5) Installer e archivi scaricati.
        let installerExts: Set<String> = ["dmg", "pkg", "mpkg", "iso", "xip", "msi", "exe", "apk", "ipa"]
        if installerExts.contains(ext) {
            return FileAdvice(owner: "Installer", isSystem: false, verdict: .recommended,
                              reason: "Pacchetto di installazione: se il programma è già installato non serve più.")
        }
        let archiveExts: Set<String> = ["zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz"]
        if archiveExts.contains(ext) {
            return FileAdvice(owner: "Archivio", isSystem: false,
                              verdict: isDuplicateCopy || lower.contains("/downloads/") ? .recommended : .review,
                              reason: isDuplicateCopy
                                ? "Archivio identico a un'altra copia che resta."
                                : "Archivio compresso: se è già stato estratto spesso non serve più.")
        }

        // 6) Codice sorgente e file di progetto.
        let codeExts: Set<String> = ["swift", "js", "ts", "tsx", "jsx", "py", "rb", "go", "rs", "java", "kt", "c", "cpp", "h", "m", "json", "yml", "yaml", "lock", "map", "node", "dylib", "so", "a", "o"]
        if codeExts.contains(ext) {
            return FileAdvice(owner: "Sviluppo", isSystem: false, verdict: .review,
                              reason: "File di un progetto software: anche se identico, il progetto potrebbe cercarlo proprio in questa cartella.")
        }

        // 7) Database e file di libreria.
        if ["sqlite", "sqlite3", "db", "realm", "plist"].contains(ext) {
            return FileAdvice(owner: "Dati app", isSystem: true, verdict: .avoid,
                              reason: "Database o impostazioni di un programma: rimuoverlo può far perdere dati.")
        }

        // 8) Cloud sincronizzato fuori da ~/Library.
        if lower.contains("/dropbox/") || lower.contains("/google drive/") || lower.contains("/onedrive") || lower.contains("/icloud drive/") {
            return FileAdvice(owner: "Cloud", isSystem: false,
                              verdict: .review,
                              reason: "Cartella sincronizzata: eliminarlo lo rimuove anche dal cloud e dagli altri dispositivi.")
        }

        // 9) Dati personali (foto, video, musica, documenti).
        let category = FileCategory.of(extension: ext)
        if category != .other {
            if isDuplicateCopy {
                return FileAdvice(owner: "Personale", isSystem: false, verdict: .recommended,
                                  reason: "Copia identica di un tuo file: l'originale resta, nessun dato si perde.")
            }
            let old = isOlderThanOneYear(p)
            return FileAdvice(owner: "Personale", isSystem: false, verdict: .review,
                              reason: old
                                ? "Tuo file, non modificato da oltre un anno: valuta se archiviarlo su un disco esterno."
                                : "Tuo file personale: aprilo e verifica se ti serve ancora.")
        }

        if isDuplicateCopy {
            return FileAdvice(owner: "Altro", isSystem: false, verdict: .review,
                              reason: "Copia identica di un file di tipo non riconosciuto: controlla a cosa serve prima di rimuoverla.")
        }
        return FileAdvice(owner: "Altro", isSystem: false, verdict: .review,
                          reason: "Tipo di file non riconosciuto: controlla a cosa serve prima di rimuoverlo.")
    }

    /// Consiglio per una cartella (Space Lens).
    static func assessFolder(path: String) -> FileAdvice {
        let name = (path as NSString).lastPathComponent.lowercased()
        let rebuildable: [String: String] = [
            ".npm": "Cache di npm: si riscarica da sola quando serve.",
            ".cache": "Cache di vari programmi: si ricrea automaticamente.",
            ".pnpm-store": "Archivio pacchetti di pnpm: si riscarica quando serve.",
            ".yarn": "Cache di Yarn: si riscarica quando serve.",
            ".gradle": "Cache di Gradle: si riscarica alla prossima build.",
            "node_modules": "Dipendenze di un progetto: si rigenerano con npm install.",
            "deriveddata": "Build di Xcode: si rigenerano compilando di nuovo.",
            "__pycache__": "Cache di Python: si rigenera automaticamente.",
            ".thumbnails": "Miniature: si rigenerano automaticamente."
        ]
        if let reason = rebuildable[name] {
            return FileAdvice(owner: "Cache", isSystem: false, verdict: .recommended, reason: reason)
        }
        if path == home + "/Library" {
            return FileAdvice(owner: "Dati app", isSystem: true, verdict: .avoid,
                              reason: "Impostazioni e dati di tutte le app: entra per vedere cosa occupa spazio, non eliminarla intera.")
        }
        let personal = ["desktop", "documents", "downloads", "pictures", "movies", "music", "public"]
        if path.hasPrefix(home + "/"), personal.contains(name), (path as NSString).deletingLastPathComponent == home {
            return FileAdvice(owner: "Personale", isSystem: false, verdict: .avoid,
                              reason: "Cartella di sistema per i tuoi file: entra per scegliere i singoli contenuti.")
        }
        if name.hasPrefix("."), (path as NSString).deletingLastPathComponent == home {
            return FileAdvice(owner: "Dati app", isSystem: true, verdict: .review,
                              reason: "Configurazione e dati di un programma (strumenti da riga di comando, editor, AI): entra per vedere cosa contiene.")
        }
        let base = assess(path: path + "/")
        if base.owner == "Altro" || base.owner == "Personale" {
            return FileAdvice(owner: "Cartella", isSystem: false, verdict: .review,
                              reason: "Entra nella cartella per vedere cosa la occupa.")
        }
        return base
    }

    /// Più alto = più importante tenerlo. Serve a scegliere quale copia conservare tra i duplicati.
    static func keepPriority(path: String) -> Int {
        let advice = assess(path: path)
        var score = 0
        switch advice.verdict {
        case .avoid: score += 300      // file di sistema/app: devono restare dove sono
        case .review: score += 100
        case .recommended: score += 0
        }
        let lower = path.lowercased()
        if lower.contains("/downloads/") || lower.contains("/cache") || lower.contains("/tmp/") { score -= 50 }
        if lower.contains("/documents/") || lower.contains("/pictures/") || lower.contains("/movies/")
            || lower.contains("/music/") || lower.contains("/desktop/") { score += 40 }
        if path.hasPrefix(home) { score += 10 }  // preferisci il disco interno/home
        return score
    }

    private static func isOlderThanOneYear(_ path: String) -> Bool {
        let url = URL(fileURLWithPath: path)
        guard let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else { return false }
        return Date().timeIntervalSince(date) > 365 * 86_400
    }

    private static var readOnlyCache: [String: Bool] = [:]
    private static let lock = NSLock()

    private static func isReadOnlyVolume(_ path: String) -> Bool {
        let parts = path.split(separator: "/", maxSplits: 3)
        guard parts.count >= 2 else { return false }
        let root = "/" + parts[0] + "/" + parts[1]
        lock.lock(); defer { lock.unlock() }
        if let cached = readOnlyCache[root] { return cached }
        let ro = (try? URL(fileURLWithPath: root).resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly ?? false
        readOnlyCache[root] = ro
        return ro
    }
}
