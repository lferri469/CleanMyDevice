import Foundation

// MARK: - Navigazione

enum Route: Hashable, CaseIterable {
    case dashboard
    case smart
    case junk
    case largeFiles
    case duplicates
    case applications
    case privacy
    case malware
    case diskHealth
    case diskUtility
    case phone
    case recovery
    case spaceLens
    case performance
    case processMonitor
    case fileSearch
    case settings
}

enum ModuleKind: String, CaseIterable, Identifiable, Codable {
    case smart
    case junk
    case largeFiles
    case duplicates
    case applications
    case privacy
    case malware
    case diskHealth
    case phone
    case recovery
    case spaceLens
    case performance
    case fileSearch

    var id: String { rawValue }

    var route: Route {
        switch self {
        case .smart: return .smart
        case .junk: return .junk
        case .largeFiles: return .largeFiles
        case .duplicates: return .duplicates
        case .applications: return .applications
        case .privacy: return .privacy
        case .malware: return .malware
        case .diskHealth: return .diskHealth
        case .phone: return .phone
        case .recovery: return .recovery
        case .spaceLens: return .spaceLens
        case .performance: return .performance
        case .fileSearch: return .fileSearch
        }
    }
}

// MARK: - Risultati di scansione

enum RiskLevel: Int, Codable, Comparable, CaseIterable {
    case safe = 0
    case review = 1
    case protected = 2

    static func < (lhs: RiskLevel, rhs: RiskLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var label: String {
        switch self {
        case .safe: return "Sicuro"
        case .review: return "Da rivedere"
        case .protected: return "Protetto"
        }
    }
}

enum ItemKind: String, Codable {
    case file
    case directory
    case application
    case browserData
    case launchAgent
    case backup
    case cache
    case log
    case trash
    case other
}

struct ScanItem: Identifiable, Hashable {
    let id: UUID
    var url: URL
    var name: String
    var size: Int64
    var category: String
    var detail: String
    var risk: RiskLevel
    var selected: Bool
    var kind: ItemKind
    var permanent: Bool
    var lastOpened: Date?

    init(
        id: UUID = UUID(),
        url: URL,
        name: String,
        size: Int64,
        category: String,
        detail: String,
        risk: RiskLevel,
        selected: Bool = false,
        kind: ItemKind = .file,
        permanent: Bool = false,
        lastOpened: Date? = nil
    ) {
        self.id = id
        self.url = url
        self.name = name
        self.size = size
        self.category = category
        self.detail = detail
        self.risk = risk
        self.selected = selected
        self.kind = kind
        self.permanent = permanent
        self.lastOpened = lastOpened
    }

    var isSelectable: Bool { risk != .protected }

    static func == (lhs: ScanItem, rhs: ScanItem) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct JunkGroup: Identifiable, Hashable {
    var id: String { title }
    let title: String
    let symbol: String
    let accentKey: String
    let explanation: String
    var items: [ScanItem]

    var totalSize: Int64 { items.reduce(0) { $0 + $1.size } }
    var selectedSize: Int64 { items.filter(\.selected).reduce(0) { $0 + $1.size } }
    var selectedCount: Int { items.filter(\.selected).count }
}

struct JunkResult {
    var groups: [JunkGroup]
    var startedAt: Date
    var duration: TimeInterval
    var errors: [String]

    var totalSize: Int64 { groups.reduce(0) { $0 + $1.totalSize } }
    var selectedSize: Int64 { groups.reduce(0) { $0 + $1.selectedSize } }
    var selectedCount: Int { groups.reduce(0) { $0 + $1.selectedCount } }
    var itemCount: Int { groups.reduce(0) { $0 + $1.items.count } }
    var safeSize: Int64 {
        groups.reduce(0) { partial, group in
            partial + group.items.filter { $0.risk == .safe }.reduce(0) { $0 + $1.size }
        }
    }

    static var empty: JunkResult {
        JunkResult(groups: [], startedAt: Date(), duration: 0, errors: [])
    }
}

struct DuplicateGroup: Identifiable, Hashable {
    let id: UUID
    let hash: String
    let size: Int64
    var files: [URL]
    var keepURL: URL
    var selectedFiles: Set<URL>

    init(id: UUID = UUID(), hash: String, size: Int64, files: [URL], keepURL: URL, selectedFiles: Set<URL> = []) {
        self.id = id
        self.hash = hash
        self.size = size
        self.files = files
        self.keepURL = keepURL
        self.selectedFiles = selectedFiles
    }

    var wastedBytes: Int64 { size * Int64(max(0, files.count - 1)) }
    var selectedBytes: Int64 { size * Int64(selectedFiles.count) }
}

struct AppInfo: Identifiable, Hashable {
    let id: UUID
    var url: URL
    var bundleID: String
    var name: String
    var version: String
    var size: Int64
    var lastUsed: Date?
    var isSystem: Bool
    var leftovers: [ScanItem]

    init(
        id: UUID = UUID(),
        url: URL,
        bundleID: String,
        name: String,
        version: String,
        size: Int64,
        lastUsed: Date?,
        isSystem: Bool,
        leftovers: [ScanItem] = []
    ) {
        self.id = id
        self.url = url
        self.bundleID = bundleID
        self.name = name
        self.version = version
        self.size = size
        self.lastUsed = lastUsed
        self.isSystem = isSystem
        self.leftovers = leftovers
    }

    var leftoversSize: Int64 { leftovers.reduce(0) { $0 + $1.size } }
}

enum ThreatSeverity: Int, Codable, Comparable {
    case low = 0
    case medium = 1
    case high = 2

    static func < (lhs: ThreatSeverity, rhs: ThreatSeverity) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var label: String {
        switch self {
        case .low: return "Bassa"
        case .medium: return "Media"
        case .high: return "Alta"
        }
    }
}

struct ThreatFinding: Identifiable, Hashable {
    let id: UUID
    var name: String
    var path: URL
    var reason: String
    var severity: ThreatSeverity
    var canQuarantine: Bool
    var kind: ItemKind

    init(
        id: UUID = UUID(),
        name: String,
        path: URL,
        reason: String,
        severity: ThreatSeverity,
        canQuarantine: Bool,
        kind: ItemKind = .launchAgent
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.reason = reason
        self.severity = severity
        self.canQuarantine = canQuarantine
        self.kind = kind
    }
}

struct MalwareResult {
    var findings: [ThreatFinding]
    var scannedCount: Int
    var duration: TimeInterval
    var errors: [String]

    static var empty: MalwareResult { MalwareResult(findings: [], scannedCount: 0, duration: 0, errors: []) }
}

struct VolumeInfo: Identifiable, Hashable {
    var id: String { device + mountPoint }
    var name: String
    var mountPoint: String
    var device: String
    var fileSystem: String
    var busProtocol: String
    var total: Int64
    var free: Int64
    var purgeable: Int64
    var smartStatus: String
    var fileVault: Bool
    var solidState: Bool
    var isInternal: Bool
    var isBoot: Bool
    var isReadOnly: Bool

    var used: Int64 { max(0, total - free) }
    var usedRatio: Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, Double(used) / Double(total)))
    }

    var healthScore: Int {
        var score = 96
        let smart = smartStatus.lowercased()
        if smart.contains("fail") { score = 18 }
        else if smart.contains("not supported") || smart.contains("unknown") { score = 86 }
        else if smart.contains("verified") { score = 99 }
        if total > 0 && usedRatio > 0.92 { score -= 35 }
        else if total > 0 && usedRatio > 0.80 { score -= 10 }
        if isReadOnly { score -= 4 }
        return min(100, max(0, score))
    }

    var healthLabel: String {
        switch healthScore {
        case 85...: return "Ottima"
        case 65..<85: return "Buona"
        case 40..<65: return "Attenzione"
        default: return "Critica"
        }
    }
}

// MARK: - Telefono

enum PhonePlatform: String, Codable {
    case android
    case ios

    var label: String { self == .android ? "Android" : "iPhone / iPad" }
    var symbol: String { self == .android ? "candybarphone" : "iphone" }
}

enum PhoneConnection: String, Codable {
    case connected
    case unauthorized
    case offline
    case backupOnly

    var label: String {
        switch self {
        case .connected: return "Collegato"
        case .unauthorized: return "Da autorizzare"
        case .offline: return "Non disponibile"
        case .backupOnly: return "Solo backup"
        }
    }
}

struct PhoneFolder: Identifiable, Hashable {
    var id: String { path }
    var name: String
    var path: String
    var size: Int64
}

struct PhoneDevice: Identifiable, Hashable {
    var id: String
    var platform: PhonePlatform
    var name: String
    var model: String
    var osVersion: String
    var serial: String
    var connection: PhoneConnection
    var storageTotal: Int64
    var storageFree: Int64
    var folders: [PhoneFolder]
    var note: String

    var storageUsed: Int64 { max(0, storageTotal - storageFree) }
    var usedRatio: Double {
        guard storageTotal > 0 else { return 0 }
        return min(1, max(0, Double(storageUsed) / Double(storageTotal)))
    }
}

struct IOSBackup: Identifiable, Hashable {
    var id: String { path.path }
    var path: URL
    var deviceName: String
    var productType: String
    var osVersion: String
    var lastBackup: Date?
    var size: Int64
}

struct PhoneSnapshot {
    var devices: [PhoneDevice]
    var backups: [IOSBackup]
    var adbAvailable: Bool
    var libimobiledeviceAvailable: Bool
    var notes: [String]
    var scannedAt: Date

    static var empty: PhoneSnapshot {
        PhoneSnapshot(devices: [], backups: [], adbAvailable: false, libimobiledeviceAvailable: false, notes: [], scannedAt: Date())
    }
}

// MARK: - Recupero

enum RecoveryKind: String, CaseIterable, Codable {
    case jpeg
    case png
    case gif
    case pdf
    case zip
    case mp4
    case sqlite
    case other

    var title: String {
        switch self {
        case .jpeg: return "Immagine JPEG"
        case .png: return "Immagine PNG"
        case .gif: return "Immagine GIF"
        case .pdf: return "Documento PDF"
        case .zip: return "Archivio ZIP"
        case .mp4: return "Video MP4"
        case .sqlite: return "Database SQLite"
        case .other: return "File"
        }
    }

    var fileExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .png: return "png"
        case .gif: return "gif"
        case .pdf: return "pdf"
        case .zip: return "zip"
        case .mp4: return "mp4"
        case .sqlite: return "sqlite"
        case .other: return "bin"
        }
    }

    var symbol: String {
        switch self {
        case .jpeg, .png, .gif: return "photo"
        case .pdf: return "doc.richtext"
        case .zip: return "archivebox"
        case .mp4: return "film"
        case .sqlite: return "cylinder.split.1x2"
        case .other: return "doc"
        }
    }
}

/// Dove si trova un file recuperabile.
enum RecoveryOrigin: String {
    case trash      // ancora nel Cestino (di qualsiasi volume): nome e contenuto intatti
    case backup     // presente in un backup/snapshot ma eliminato dal disco
    case carving    // ricostruito da firme in un'immagine disco: nome originale perso
    case raw        // ricostruito da firme lette da un volume fisico: nome originale perso

    var title: String {
        switch self {
        case .trash: return "Cestino"
        case .backup: return "Backup / snapshot"
        case .carving: return "Immagine disco"
        case .raw: return "Scansione disco"
        }
    }
}

/// Categoria di file usata dai filtri del recupero.
enum FileCategory: String, CaseIterable {
    case images, videos, audio, documents, archives, other

    var title: String {
        switch self {
        case .images: return "Immagini"
        case .videos: return "Video"
        case .audio: return "Audio"
        case .documents: return "Documenti"
        case .archives: return "Archivi"
        case .other: return "Altro"
        }
    }

    static func of(extension raw: String) -> FileCategory {
        let ext = raw.lowercased()
        switch ext {
        case "jpg", "jpeg", "png", "gif", "heic", "heif", "tif", "tiff", "bmp", "webp", "raw", "cr2", "cr3", "nef", "arw", "dng", "orf", "rw2", "psd", "svg", "ico":
            return .images
        case "mp4", "mov", "m4v", "avi", "mkv", "wmv", "flv", "webm", "mpg", "mpeg", "3gp", "mts", "m2ts", "braw":
            return .videos
        case "mp3", "wav", "aif", "aiff", "m4a", "aac", "flac", "ogg", "opus", "wma", "caf", "alac":
            return .audio
        case "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key", "txt", "rtf", "md", "csv", "odt", "ods", "odp", "epub", "html", "htm", "json", "xml", "sqlite", "db":
            return .documents
        case "zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz", "dmg", "iso", "pkg":
            return .archives
        default:
            return .other
        }
    }
}

struct RecoveryCandidate: Identifiable, Hashable {
    let id: UUID
    var kind: RecoveryKind
    var offset: Int64
    var size: Int64
    var confidence: Double
    var source: URL
    var note: String
    var selected: Bool
    var displayName: String
    var date: Date?
    var origin: RecoveryOrigin
    var fileExtension: String
    var originalPath: String?

    var category: FileCategory { FileCategory.of(extension: fileExtension) }

    init(
        id: UUID = UUID(),
        kind: RecoveryKind,
        offset: Int64,
        size: Int64,
        confidence: Double,
        source: URL,
        note: String,
        selected: Bool = false,
        displayName: String? = nil,
        date: Date? = nil,
        origin: RecoveryOrigin = .carving,
        fileExtension: String? = nil,
        originalPath: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.offset = offset
        self.size = size
        self.confidence = confidence
        self.source = source
        self.note = note
        self.selected = selected
        self.displayName = displayName ?? "\(kind.title) senza nome"
        self.date = date
        self.origin = origin
        self.fileExtension = fileExtension ?? kind.fileExtension
        self.originalPath = originalPath
    }
}

struct RecoveryScanResult {
    var source: URL
    var candidates: [RecoveryCandidate]
    var scannedBytes: Int64
    var duration: TimeInterval
    var isImage: Bool
    var mode: String
    var errors: [String]

    static var empty: RecoveryScanResult {
        RecoveryScanResult(source: URL(fileURLWithPath: "/"), candidates: [], scannedBytes: 0, duration: 0, isImage: false, mode: "image", errors: [])
    }
}

// MARK: - Quarantena

struct QuarantineEntry: Codable, Identifiable, Hashable {
    var id: String { quarantinedPath }
    let name: String
    let originalPath: String
    let quarantinedPath: String
    let date: Date
}

// MARK: - Operazioni

struct CleanReport {
    var removedCount: Int
    var freedBytes: Int64
    var failed: [(String, String)]
    var permanent: Bool
    var removedPaths: [String] = []

    static var empty: CleanReport { CleanReport(removedCount: 0, freedBytes: 0, failed: [], permanent: false) }

    var summary: String {
        "\(removedCount) elementi · \(ByteFormatter.string(freedBytes)) liberati"
    }
}

struct ToastMessage: Identifiable, Equatable {
    enum Style { case success, info, warning, error }
    let id = UUID()
    var text: String
    var style: Style
}

struct ConfirmationRequest: Identifiable {
    let id = UUID()
    var title: String
    var message: String
    var confirmLabel: String
    var destructive: Bool
    var action: () -> Void
}

struct UninstallPlan: Identifiable {
    let id = UUID()
    var app: AppInfo
    var includeLeftovers: Bool
}

struct ScanStatus {
    var progress: Double
    var text: String
    var module: ModuleKind
}
