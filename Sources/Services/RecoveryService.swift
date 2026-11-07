import Foundation
import AppKit
import Darwin

enum RecoveryMode: String {
    case trash   // file eliminati ancora nel Cestino di qualunque disco
    case backup  // file eliminati dal disco ma presenti in Time Machine / snapshot APFS
    case image   // carving di un'immagine disco (avanzato)
}

struct RecoveryOptions {
    var mode: RecoveryMode = .trash
    var deep: Bool = false
    var maxCandidates: Int = 400
    var maxCandidateSize: Int64 = 2_000_000_000
    /// Confidenza minima: sotto questa soglia il file non è verificato come integro.
    var minConfidence: Double = 0.8
}

enum RecoveryService {
    private static let chunkSize = 4 * 1024 * 1024
    private static let overlap = 64
    private static let signatures: [(RecoveryKind, [UInt8])] = [
        (.jpeg, [0xFF, 0xD8, 0xFF]),
        (.png, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
        (.gif, Array("GIF89a".utf8)),
        (.gif, Array("GIF87a".utf8)),
        (.pdf, Array("%PDF-".utf8)),
        (.zip, [0x50, 0x4B, 0x03, 0x04]),
        (.sqlite, Array("SQLite format 3\0".utf8))
    ]

    static func scan(
        source: URL?,
        options: RecoveryOptions = RecoveryOptions(),
        progress: ((Double, String) -> Void)? = nil,
        isCancelled: () -> Bool = { false }
    ) -> RecoveryScanResult {
        let started = Date()
        var result = RecoveryScanResult.empty
        result.mode = options.mode.rawValue
        switch options.mode {
        case .trash:
            result.source = SafetyPolicy.trash
            var found = DeletedFilesService.trashItems(progress: progress, isCancelled: isCancelled)
            if !found.errors.isEmpty && !isCancelled() {
                progress?(0.9, "Accesso limitato: riprovo dopo la richiesta di autorizzazione macOS")
                let elevated = DeletedFilesService.privilegedTrashItems(progress: progress, isCancelled: isCancelled)
                let existingPaths = Set(found.items.map { $0.source.standardizedFileURL.path })
                found.items.append(contentsOf: elevated.items.filter {
                    !existingPaths.contains($0.source.standardizedFileURL.path)
                })
                found.errors = elevated.errors
            }
            result.candidates = found.items
            result.errors = found.errors
            result.scannedBytes = found.items.reduce(0) { $0 + $1.size }
        case .backup:
            let found = DeletedFilesService.backupDeletedItems(progress: progress, isCancelled: isCancelled)
            result.source = found.root ?? URL(fileURLWithPath: "/")
            result.candidates = found.items
            result.errors = found.errors
            result.scannedBytes = found.items.reduce(0) { $0 + $1.size }
        case .image:
            guard let source else {
                result.errors.append("Scegli un'immagine disco (.dmg, .img, .iso, .bin).")
                return result
            }
            result.source = source
            if source.path.hasPrefix("/dev/") || FileTools.isDirectory(source) {
                result.errors.append("Il carving funziona su immagini disco. Per un disco fisico creane prima un'immagine con Utility Disco.")
                return result
            }
            let carved = scanImage(source, options: options, progress: progress, isCancelled: isCancelled)
            // Solo file con fine verificata: gli altri non sono realmente recuperabili.
            result.candidates = carved.filter { $0.confidence >= options.minConfidence }
            result.isImage = true
            result.scannedBytes = fileSize(source, deep: options.deep)
            if result.candidates.isEmpty, !carved.isEmpty {
                result.errors.append("\(carved.count) firme trovate ma nessun file integro: i dati sono stati sovrascritti o frammentati.")
            }
        }
        result.duration = Date().timeIntervalSince(started)
        AppLog.write("Recovery scan [\(options.mode.rawValue)]: \(result.candidates.count) file recuperabili")
        return result
    }

    private static func scanImage(
        _ source: URL,
        options: RecoveryOptions,
        progress: ((Double, String) -> Void)?,
        isCancelled: () -> Bool
    ) -> [RecoveryCandidate] {
        guard let handle = try? FileHandle(forReadingFrom: source) else { return [] }
        defer { try? handle.close() }
        let size = fileSize(source, deep: true)
        let limit = options.deep ? size : min(size, 512 * 1024 * 1024)
        guard limit > 0 else { return [] }

        var candidates: [RecoveryCandidate] = []
        var seenOffsets = Set<Int64>()
        var offset: Int64 = 0
        var carry = Data()
        var lastReported = -1

        while offset < limit {
            if isCancelled() || candidates.count >= options.maxCandidates { break }
            let toRead = Int(min(Int64(chunkSize), limit - offset))
            let data: Data
            do {
                data = try handle.read(upToCount: toRead) ?? Data()
            } catch {
                break
            }
            if data.isEmpty { break }
            let buffer = carry + data
            let base = offset - Int64(carry.count)
            let bytes = [UInt8](buffer)

            for (kind, pattern) in signatures {
                guard pattern.count <= bytes.count else { continue }
                var index = 0
                let last = bytes.count - pattern.count
                while index <= last {
                    if bytes[index] == pattern[0] && matches(bytes, at: index, pattern: pattern) {
                        let absolute = base + Int64(index)
                        if absolute >= 0, seenOffsets.insert(absolute).inserted {
                            let candidate = RecoveryCandidate(
                                kind: kind,
                                offset: absolute,
                                size: 0,
                                confidence: 0.5,
                                source: source,
                                note: "Firma \(kind.title) trovata nell'immagine"
                            )
                            candidates.append(candidate)
                            if candidates.count >= options.maxCandidates { break }
                        }
                        index += pattern.count
                    } else {
                        index += 1
                    }
                }
                if candidates.count >= options.maxCandidates { break }
            }

            if bytes.count >= 12 {
                for index in 0...(bytes.count - 12) where bytes[index + 4] == 0x66
                    && bytes[index + 5] == 0x74 && bytes[index + 6] == 0x79 && bytes[index + 7] == 0x70 {
                    let absolute = base + Int64(index)
                    if absolute >= 0, seenOffsets.insert(absolute).inserted {
                        candidates.append(
                            RecoveryCandidate(
                                kind: .mp4,
                                offset: absolute,
                                size: 0,
                                confidence: 0.45,
                                source: source,
                                note: "Container MP4 trovato nell'immagine"
                            )
                        )
                        if candidates.count >= options.maxCandidates { break }
                    }
                }
            }

            carry = Data(buffer.suffix(overlap))
            offset += Int64(data.count)
            let percent = min(1, Double(offset) / Double(limit))
            let bucket = Int(percent * 100)
            if bucket != lastReported {
                lastReported = bucket
                progress?(percent * 0.9, "Scansione firme: \(Fmt.percent(percent))")
            }
        }

        progress?(0.92, "Stima dimensioni")
        for index in candidates.indices {
            if isCancelled() { break }
            let extent = estimateExtent(candidates[index], maxSize: options.maxCandidateSize)
            candidates[index].size = extent.size
            candidates[index].confidence = extent.confidence
            if extent.size <= 0 {
                candidates[index].size = 1_048_576
                candidates[index].confidence = 0.25
            }
        }
        candidates = candidates.filter { $0.size > 0 }
        candidates.sort { $0.offset < $1.offset }
        var counters: [RecoveryKind: Int] = [:]
        for index in candidates.indices {
            let kind = candidates[index].kind
            counters[kind, default: 0] += 1
            let number = String(format: "%04d", counters[kind] ?? 1)
            candidates[index].displayName = "\(kind.fileExtension.uppercased())_recuperato_\(number).\(kind.fileExtension)"
            candidates[index].note = "Nome originale non disponibile (ricostruito dal contenuto)"
            candidates[index].origin = .carving
        }
        candidates.sort { $0.size > $1.size }
        progress?(0.99, "Candidati pronti")
        return candidates
    }

    static func recover(_ candidate: RecoveryCandidate, to destination: URL) throws -> URL {
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        switch candidate.origin {
        case .trash, .backup:
            let name = candidate.source.lastPathComponent
            let ext = candidate.source.pathExtension
            let base = ext.isEmpty ? name : String(name.dropLast(ext.count + 1))
            let output = FileTools.uniqueDestination(destination, name: base, ext: ext)
            if candidate.origin == .trash {
                // Dal Cestino: il file viene spostato fuori (ripristino reale).
                do {
                    try FileManager.default.moveItem(at: candidate.source, to: output)
                } catch {
                    guard isPermissionError(error) else { throw error }
                    let elevated = PrivilegedCommandService.run(arguments: ["/bin/mv", candidate.source.path, output.path])
                    guard elevated.succeeded else {
                        let detail = elevated.combined.isEmpty ? "Autorizzazione amministratore annullata." : elevated.combined
                        throw NSError(domain: "CleanMyDevice.Recovery", code: 1, userInfo: [NSLocalizedDescriptionKey: detail])
                    }
                }
            } else {
                // Dal backup: copia, il backup resta intatto.
                try FileManager.default.copyItem(at: candidate.source, to: output)
            }
            AppLog.write("Recovery \(candidate.origin.rawValue): \(candidate.source.path) -> \(output.path)")
            return output
        case .carving:
            let ext = candidate.kind.fileExtension
            let base = String(candidate.displayName.dropLast(ext.count + 1))
            let output = FileTools.uniqueDestination(destination, name: base, ext: ext)
            guard let input = try? FileHandle(forReadingFrom: candidate.source) else {
                throw RecoveryError.cannotRead(candidate.source.path)
            }
            defer { try? input.close() }
            try input.seek(toOffset: UInt64(max(0, candidate.offset)))
            FileManager.default.createFile(atPath: output.path, contents: nil)
            guard let outputHandle = try? FileHandle(forWritingTo: output) else {
                throw RecoveryError.cannotWrite(output.path)
            }
            defer { try? outputHandle.close() }
            var remaining = candidate.size
            while remaining > 0 {
                let toRead = Int(min(Int64(1_048_576), remaining))
                let data = try input.read(upToCount: toRead) ?? Data()
                if data.isEmpty { break }
                try outputHandle.write(contentsOf: data)
                remaining -= Int64(data.count)
            }
            AppLog.write("Recovery carving: \(candidate.kind.rawValue) @\(candidate.offset) -> \(output.path)")
            return output
        }
    }

    static func previewData(for candidate: RecoveryCandidate) -> Data? {
        guard [.jpeg, .png, .gif].contains(candidate.kind) else { return nil }
        guard let handle = try? FileHandle(forReadingFrom: candidate.source) else { return nil }
        defer { try? handle.close() }
        try? handle.seek(toOffset: UInt64(max(0, candidate.offset)))
        return try? handle.read(upToCount: 512_000)
    }

    // MARK: - Extent

    private static func estimateExtent(_ candidate: RecoveryCandidate, maxSize: Int64) -> (size: Int64, confidence: Double) {
        switch candidate.kind {
        case .sqlite:
            if let header = readBytes(candidate.source, offset: candidate.offset, count: 100), header.count >= 32 {
                let pageSize = Int64(UInt16(header[16]) << 8 | UInt16(header[17]))
                let pageCount = Int64(UInt32(header[28]) << 24 | UInt32(header[29]) << 16 | UInt32(header[30]) << 8 | UInt32(header[31]))
                if pageSize > 0, pageCount > 0 {
                    return (min(maxSize, pageSize * pageCount), 0.92)
                }
            }
            return (4096, 0.4)
        case .mp4:
            return mp4Extent(candidate.source, offset: candidate.offset, maxSize: maxSize)
        case .zip:
            if let eocd = findMarker(candidate.source, offset: candidate.offset, marker: [0x50, 0x4B, 0x05, 0x06], maxLength: min(maxSize, 80_000_000)) {
                if let comment = readBytes(candidate.source, offset: eocd + 20, count: 2), comment.count == 2 {
                    let commentLength = Int64(UInt16(comment[0]) << 8 | UInt16(comment[1]))
                    return (min(maxSize, (eocd - candidate.offset) + 22 + commentLength), 0.9)
                }
                return (min(maxSize, (eocd - candidate.offset) + 22), 0.8)
            }
            return (1_048_576, 0.4)
        case .jpeg:
            return markerExtent(candidate, marker: [0xFF, 0xD9], extra: 2, maxSize: min(maxSize, 64_000_000), confidence: 0.9)
        case .png:
            return markerExtent(candidate, marker: Array("IEND".utf8), extra: 8, maxSize: min(maxSize, 64_000_000), confidence: 0.9)
        case .pdf:
            return markerExtent(candidate, marker: Array("%%EOF".utf8), extra: 1, maxSize: min(maxSize, 64_000_000), confidence: 0.9)
        case .gif:
            return markerExtent(candidate, marker: [0x3B], extra: 1, maxSize: min(maxSize, 32_000_000), confidence: 0.55)
        case .other:
            return (0, 0)
        }
    }

    private static func markerExtent(
        _ candidate: RecoveryCandidate,
        marker: [UInt8],
        extra: Int64,
        maxSize: Int64,
        confidence: Double
    ) -> (size: Int64, confidence: Double) {
        if let found = findMarker(candidate.source, offset: candidate.offset, marker: marker, maxLength: maxSize) {
            let size = found - candidate.offset + extra
            return (max(1, min(maxSize, size)), confidence)
        }
        return (1_048_576, 0.35)
    }

    private static func mp4Extent(_ source: URL, offset: Int64, maxSize: Int64) -> (size: Int64, confidence: Double) {
        var cursor: Int64 = 0
        var end: Int64 = 0
        while cursor < maxSize {
            guard let header = readBytes(source, offset: offset + cursor, count: 16), header.count >= 8 else { break }
            var boxSize = Int64(UInt32(header[0]) << 24 | UInt32(header[1]) << 16 | UInt32(header[2]) << 8 | UInt32(header[3]))
            if boxSize == 1, header.count >= 16 {
                boxSize = Int64(UInt64(header[8]) << 56 | UInt64(header[9]) << 48 | UInt64(header[10]) << 40 | UInt64(header[11]) << 32
                    | UInt64(header[12]) << 24 | UInt64(header[13]) << 16 | UInt64(header[14]) << 8 | UInt64(header[15]))
            }
            if boxSize == 0 { boxSize = maxSize - cursor }
            guard boxSize >= 8 else { break }
            cursor += boxSize
            end = cursor
            if cursor > maxSize { break }
        }
        if end > 0 { return (min(maxSize, end), 0.85) }
        return (1_048_576, 0.3)
    }

    private static func findMarker(_ source: URL, offset: Int64, marker: [UInt8], maxLength: Int64) -> Int64? {
        guard let handle = try? FileHandle(forReadingFrom: source) else { return nil }
        defer { try? handle.close() }
        try? handle.seek(toOffset: UInt64(max(0, offset)))
        var scanned: Int64 = 0
        var carry: [UInt8] = []
        while scanned < maxLength {
            let toRead = Int(min(Int64(1_048_576), maxLength - scanned))
            guard let data = try? handle.read(upToCount: toRead), !data.isEmpty else { break }
            let bytes = carry + [UInt8](data)
            let base = offset + scanned - Int64(carry.count)
            if bytes.count >= marker.count {
                for i in 0...(bytes.count - marker.count) {
                    if bytes[i] == marker[0], matches(bytes, at: i, pattern: marker) {
                        return base + Int64(i)
                    }
                }
            }
            carry = Array(bytes.suffix(max(0, marker.count - 1)))
            scanned += Int64(data.count)
        }
        return nil
    }

    // MARK: - Helpers

    private static func matches(_ bytes: [UInt8], at index: Int, pattern: [UInt8]) -> Bool {
        guard index + pattern.count <= bytes.count else { return false }
        for i in 0..<pattern.count where bytes[index + i] != pattern[i] { return false }
        return true
    }

    private static func readBytes(_ url: URL, offset: Int64, count: Int) -> [UInt8]? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        do {
            try handle.seek(toOffset: UInt64(max(0, offset)))
            guard let data = try handle.read(upToCount: count) else { return nil }
            return [UInt8](data)
        } catch {
            return nil
        }
    }

    private static func fileSize(_ url: URL, deep: Bool) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .totalFileAllocatedSizeKey])
        return Int64(values?.totalFileAllocatedSize ?? values?.fileSize ?? 0)
    }

    private static func kindForExtension(_ ext: String) -> RecoveryKind? {
        switch ext.lowercased() {
        case "jpg", "jpeg": return .jpeg
        case "png": return .png
        case "gif": return .gif
        case "pdf": return .pdf
        case "zip", "docx", "xlsx", "pptx": return .zip
        case "mp4", "m4v", "mov": return .mp4
        case "sqlite", "db": return .sqlite
        default: return nil
        }
    }

    private static func isPermissionError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSPOSIXErrorDomain {
            return nsError.code == EPERM || nsError.code == EACCES
        }
        return nsError.domain == NSCocoaErrorDomain
            && (nsError.code == CocoaError.fileReadNoPermission.rawValue
                || nsError.code == CocoaError.fileWriteNoPermission.rawValue)
    }
}

enum RecoveryError: LocalizedError {
    case cannotRead(String)
    case cannotWrite(String)

    var errorDescription: String? {
        switch self {
        case .cannotRead(let path): return "Impossibile leggere \(path)"
        case .cannotWrite(let path): return "Impossibile scrivere \(path)"
        }
    }
}
