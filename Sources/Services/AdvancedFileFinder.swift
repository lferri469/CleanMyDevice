import Foundation

enum FileNameMatch: String {
    case contains
    case startsWith
    case endsWith
}

enum FileTypeFilter: String {
    case any
    case images
    case videos
    case audio
    case documents
    case archives
    case code
    case installers
    case other

    func matches(_ ext: String) -> Bool {
        if self == .any { return true }
        let extensions: Set<String>
        switch self {
        case .any: return true
        case .images: extensions = ["jpg", "jpeg", "png", "gif", "heic", "heif", "tif", "tiff", "webp", "bmp", "svg", "raw", "dng"]
        case .videos: extensions = ["mp4", "mov", "m4v", "avi", "mkv", "wmv", "webm", "3gp"]
        case .audio: extensions = ["mp3", "m4a", "aac", "wav", "aiff", "flac", "ogg", "opus"]
        case .documents: extensions = ["pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "rtf", "txt", "md", "pages", "numbers", "key", "odt", "csv"]
        case .archives: extensions = ["zip", "rar", "7z", "tar", "gz", "bz2", "xz"]
        case .code: extensions = ["swift", "py", "js", "ts", "jsx", "tsx", "html", "css", "json", "xml", "sh", "sql", "c", "cc", "cpp", "h", "hpp", "rb", "go", "rs", "java", "php"]
        case .installers: extensions = ["pkg", "mpkg", "dmg", "iso", "ipa", "appx", "msi", "exe"]
        case .other: extensions = []
        }
        return self == .other ? !Self.knownExtensions.contains(ext) : extensions.contains(ext)
    }

    private static let knownExtensions: Set<String> = [
        "jpg", "jpeg", "png", "gif", "heic", "heif", "tif", "tiff", "webp", "bmp", "svg", "raw", "dng",
        "mp4", "mov", "m4v", "avi", "mkv", "wmv", "webm", "3gp", "mp3", "m4a", "aac", "wav", "aiff", "flac", "ogg", "opus",
        "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "rtf", "txt", "md", "pages", "numbers", "key", "odt", "csv",
        "zip", "rar", "7z", "tar", "gz", "bz2", "xz", "dmg", "iso", "swift", "py", "js", "ts", "jsx", "tsx", "html", "css", "json", "xml", "sh", "sql", "c", "cc", "cpp", "h", "hpp", "rb", "go", "rs", "java", "php", "pkg", "mpkg", "ipa", "appx", "msi", "exe"
    ]
}

enum FileSizeTarget: String {
    case any
    case under10MB
    case from10To100MB
    case from100MBTo1GB
    case from1To10GB
    case over10GB

    func matches(_ size: Int64) -> Bool {
        switch self {
        case .any: return true
        case .under10MB: return size < 10_000_000
        case .from10To100MB: return (10_000_000..<100_000_000).contains(size)
        case .from100MBTo1GB: return (100_000_000..<1_000_000_000).contains(size)
        case .from1To10GB: return (1_000_000_000..<10_000_000_000).contains(size)
        case .over10GB: return size >= 10_000_000_000
        }
    }
}

struct AdvancedFileSearchOptions {
    var root: URL
    var name: String = ""
    var nameMatch: FileNameMatch = .contains
    var fileType: FileTypeFilter = .any
    var sizeTarget: FileSizeTarget = .any
    var includeHidden = false
    var asAdmin = false
    var maxResults = 1_000
    var maxEntries = 300_000
}

struct AdvancedFileSearchResult {
    var items: [ScanItem]
    var scannedEntries: Int
    var unreadableFolders: Int
    var truncated: Bool
    var error: String?
}

enum AdvancedFileFinder {
    private static let resourceKeys: [URLResourceKey] = [
        .isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey, .isHiddenKey, .isSymbolicLinkKey
    ]

    static func scan(
        options: AdvancedFileSearchOptions,
        progress: ((Double, String) -> Void)? = nil,
        isCancelled: () -> Bool = { false }
    ) -> AdvancedFileSearchResult {
        if options.asAdmin {
            return PrivilegedFileSearch.scan(options: options, progress: progress, isCancelled: isCancelled)
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: options.root.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return AdvancedFileSearchResult(items: [], scannedEntries: 0, unreadableFolders: 0, truncated: false, error: "La cartella scelta non è disponibile.")
        }

        var unreadable = 0
        let enumerationOptions: FileManager.DirectoryEnumerationOptions = options.includeHidden ? [] : [.skipsHiddenFiles]
        guard let enumerator = FileManager.default.enumerator(
            at: options.root,
            includingPropertiesForKeys: resourceKeys,
            options: enumerationOptions,
            errorHandler: { _, _ in unreadable += 1; return true }
        ) else {
            return AdvancedFileSearchResult(items: [], scannedEntries: 0, unreadableFolders: 1, truncated: false, error: "Non riesco a leggere la cartella scelta.")
        }

        let needle = options.name.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        var items: [ScanItem] = []
        var scanned = 0
        var truncated = false

        while let url = enumerator.nextObject() as? URL {
            if isCancelled() { break }
            scanned += 1
            if scanned > options.maxEntries {
                truncated = true
                break
            }
            guard let values = try? url.resourceValues(forKeys: Set(resourceKeys)),
                  values.isRegularFile == true,
                  values.isSymbolicLink != true,
                  options.includeHidden || values.isHidden != true else { continue }

            let name = url.lastPathComponent
            let foldedName = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            let nameMatches: Bool
            if needle.isEmpty {
                nameMatches = true
            } else {
                switch options.nameMatch {
                case .contains: nameMatches = foldedName.contains(needle)
                case .startsWith: nameMatches = foldedName.hasPrefix(needle)
                case .endsWith: nameMatches = foldedName.hasSuffix(needle)
                }
            }
            guard nameMatches else { continue }

            let ext = url.pathExtension.lowercased()
            guard options.fileType.matches(ext) else { continue }
            let size = Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
            guard options.sizeTarget.matches(size) else { continue }

            items.append(ScanItem(
                url: url,
                name: name,
                size: size,
                category: "Ricerca file",
                detail: url.deletingLastPathComponent().path,
                risk: .safe,
                selected: false,
                kind: .file
            ))
            if items.count > options.maxResults {
                items.removeLast()
                truncated = true
            }

            if scanned.isMultiple(of: 250) {
                progress?(min(0.94, Double(scanned) / Double(options.maxEntries) * 0.94), "Analizzati \(scanned) elementi · \(items.count) risultati")
            }
        }

        items.sort {
            if $0.size != $1.size { return $0.size > $1.size }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        progress?(0.98, "Ricerca completata · \(items.count) risultati")
        return AdvancedFileSearchResult(items: items, scannedEntries: min(scanned, options.maxEntries), unreadableFolders: unreadable, truncated: truncated, error: nil)
    }
}
