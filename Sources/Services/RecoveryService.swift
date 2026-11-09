import Foundation
import AppKit
import Darwin

@_silgen_name("cleanmydevice_map_file_extent")
private func cleanmydevice_map_file_extent(
    _ fileDescriptor: Int32,
    _ logicalOffset: Int64,
    _ requestedBytes: Int64,
    _ deviceOffset: UnsafeMutablePointer<Int64>,
    _ contiguousBytes: UnsafeMutablePointer<Int64>
) -> Int32

enum RecoveryMode: String {
    case trash   // file eliminati ancora nel Cestino di qualunque disco
    case backup  // file eliminati dal disco ma presenti in Time Machine / snapshot APFS
    case raw     // carving in sola lettura del volume montato
    case image   // carving di un'immagine disco (avanzato)
}

struct RecoveryTarget: Identifiable, Hashable {
    var id: String { device }
    let device: String
    let name: String
    let mountPoint: String
    let size: Int64
    let fileSystem: String
    let physicalDisks: Set<String>
    let blockSize: Int64
    let isInternal: Bool
    let isEncrypted: Bool

    var rawDevice: String { "/dev/r\(device)" }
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
    struct RawRecoveryOutcome {
        var recovered: [URL]
        var bytes: Int64
        var errors: [String]
    }

    private struct RawScanOutcome {
        var candidates: [RecoveryCandidate]
        var scannedBytes: Int64
        var errors: [String]
    }

    private final class AllocatedBlockMap {
        let volumeSize: Int64
        let blockSize: Int64
        var skippedCompressedFiles = 0
        private let blockCount: Int64
        private let bytes: UnsafeMutablePointer<UInt8>
        private let byteCount: Int

        init(volumeSize: Int64, blockSize: Int64) {
            self.volumeSize = volumeSize
            self.blockSize = max(512, blockSize)
            blockCount = (volumeSize + self.blockSize - 1) / self.blockSize
            byteCount = Int((blockCount + 7) / 8)
            bytes = .allocate(capacity: byteCount)
            bytes.initialize(repeating: 0, count: byteCount)
        }

        deinit { bytes.deallocate() }

        func markAllocated(start: Int64, end: Int64) {
            guard start >= 0, end > start, start < volumeSize else { return }
            var first = max(0, start / blockSize)
            var last = min(blockCount, (min(end, volumeSize) + blockSize - 1) / blockSize)
            while first < last && first % 8 != 0 {
                setBit(first)
                first += 1
            }
            while first < last && last % 8 != 0 {
                last -= 1
                setBit(last)
            }
            if first < last {
                let firstByte = Int(first / 8)
                let count = Int((last - first) / 8)
                memset(bytes.advanced(by: firstByte), 0xFF, count)
            }
        }

        func isAllocated(offset: Int64) -> Bool {
            guard offset >= 0, offset < volumeSize else { return true }
            let block = offset / blockSize
            return (bytes[Int(block / 8)] & (UInt8(1) << UInt8(block % 8))) != 0
        }

        func isFullyAllocated(start: Int64, end: Int64) -> Bool {
            guard start >= 0, end > start, end <= volumeSize else { return false }
            var first = start / blockSize
            let last = min(blockCount, (end + blockSize - 1) / blockSize)
            guard first < last else { return false }
            while first < last && first % 8 != 0 {
                if !isBlockAllocated(first) { return false }
                first += 1
            }
            while first + 8 <= last {
                if bytes[Int(first / 8)] != 0xFF { return false }
                first += 8
            }
            while first < last {
                if !isBlockAllocated(first) { return false }
                first += 1
            }
            return true
        }

        func containsAllocated(start: Int64, end: Int64) -> Bool {
            guard start >= 0, end > start, end <= volumeSize else { return true }
            var first = start / blockSize
            let last = min(blockCount, (end + blockSize - 1) / blockSize)
            while first < last && first % 8 != 0 {
                if isBlockAllocated(first) { return true }
                first += 1
            }
            while first + 8 <= last {
                if bytes[Int(first / 8)] != 0 { return true }
                first += 8
            }
            while first < last {
                if isBlockAllocated(first) { return true }
                first += 1
            }
            return false
        }

        private func isBlockAllocated(_ block: Int64) -> Bool {
            (bytes[Int(block / 8)] & (UInt8(1) << UInt8(block % 8))) != 0
        }

        private func setBit(_ block: Int64) {
            bytes[Int(block / 8)] |= UInt8(1) << UInt8(block % 8)
        }
    }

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

    static func rawTargets() -> [RecoveryTarget] {
        let dataPath = "/System/Volumes/Data"
        var mountPoints = [dataPath]
        mountPoints.append(contentsOf: ScanRoots.externalVolumes().map(\.path))
        var seen = Set<String>()
        let targets = mountPoints.compactMap { path -> RecoveryTarget? in
            guard let info = diskInfo(for: path),
                  let device = info["DeviceIdentifier"] as? String,
                  device.range(of: #"^disk[0-9]+s[0-9]+$"#, options: .regularExpression) != nil,
                  seen.insert(device).inserted,
                  let size = int64(info["TotalSize"] ?? info["Size"]), size > 0 else { return nil }
            let mountPoint = (info["MountPoint"] as? String) ?? path
            guard mountPoint == dataPath || mountPoint.hasPrefix("/Volumes/") else { return nil }
            let volumeName = (info["VolumeName"] as? String) ?? URL(fileURLWithPath: mountPoint).lastPathComponent
            let name = mountPoint == dataPath ? "Macintosh HD · Dati" : volumeName
            return RecoveryTarget(
                device: device,
                name: name,
                mountPoint: mountPoint,
                size: size,
                fileSystem: (info["FilesystemUserVisibleName"] as? String) ?? (info["FilesystemName"] as? String) ?? "Disco",
                physicalDisks: physicalDiskIDs(for: info),
                blockSize: int64(info["DeviceBlockSize"] ?? info["VolumeAllocationBlockSize"]) ?? 4096,
                isInternal: bool(info["Internal"]) ?? (mountPoint == dataPath),
                isEncrypted: bool(info["FileVault"]) ?? bool(info["Encryption"]) ?? false
            )
        }
        return targets.sorted {
            if $0.isInternal != $1.isInternal { return $0.isInternal }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    static func validateRawDestination(_ destination: URL, target: RecoveryTarget) throws {
        let resolved = destination.standardizedFileURL.resolvingSymlinksInPath()
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: resolved.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw RecoveryError.cannotWrite(destination.path)
        }
        guard let info = diskInfo(for: resolved.path) else {
            throw RecoveryError.unsafeDestination("macOS non riesce a identificare il disco di destinazione.")
        }
        let destinationDisks = physicalDiskIDs(for: info)
        guard !target.physicalDisks.isEmpty, !destinationDisks.isEmpty else {
            throw RecoveryError.unsafeDestination("Non posso verificare che la destinazione sia su un altro disco fisico.")
        }
        guard target.physicalDisks.isDisjoint(with: destinationDisks) else {
            throw RecoveryError.unsafeDestination("Scegli un disco fisico diverso da quello da cui recuperi i file.")
        }
    }

    /// Entry point used only by the one-shot administrator-authorized helper process.
    static func runPrivilegedRawCLI(_ encodedRequest: String) -> Int32 {
        func emit(_ value: [String: Any]) -> Int32 {
            guard JSONSerialization.isValidJSONObject(value),
                  let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]),
                  let text = String(data: data, encoding: .utf8) else {
                print("{\"error\":\"Risposta di recupero non valida.\"}")
                return 0
            }
            print(text)
            return 0
        }

        guard geteuid() == 0 else { return emit(["error": "La scansione del disco richiede l’autorizzazione amministratore di macOS."]) }
        guard let payload = Data(base64Encoded: encodedRequest),
              let request = try? JSONSerialization.jsonObject(with: payload) as? [String: Any],
              let mode = request["mode"] as? String else {
            return emit(["error": "Richiesta di recupero non valida."])
        }
        do {
            switch mode {
            case "scan":
                let source = try validatedRawSource(request)
                let probeFD = open(source.deviceNode, O_RDONLY)
                guard probeFD >= 0 else {
                    let code = errno
                    let reason = String(cString: strerror(code))
                    return emit(["error": "macOS ha negato la lettura di \(source.deviceNode) (\(code): \(reason)). Controlla Accesso completo al disco per CleanMyDevice e riavvia l’app; la password amministratore non concede questo permesso."])
                }
                close(probeFD)
                let cancelPath = request["cancelPath"] as? String ?? ""
                let progressPath = request["progressPath"] as? String ?? ""
                writePrivilegedProgress(path: progressPath, uid: requestUID(request), fraction: 0.01, status: "Mappo i blocchi attualmente occupati")
                let allocationResult = mapCurrentAllocations(
                    source: source,
                    uid: requestUID(request),
                    progressPath: progressPath,
                    cancelPath: cancelPath
                )
                guard let allocationMap = allocationResult.map else {
                    return emit(["error": allocationResult.error ?? "Impossibile distinguere lo spazio libero dai file esistenti."])
                }
                var lastProgress = 0.0
                let options = RecoveryOptions(mode: .raw, deep: true, maxCandidates: 400, maxCandidateSize: 2_000_000_000)
                let sourceURL = URL(fileURLWithPath: source.deviceNode)
                let candidates = scanImage(
                    sourceURL,
                    options: options,
                    sourceSize: source.size,
                    origin: .raw,
                    allocationMap: allocationMap,
                    progress: { fraction, status in
                        if status.hasPrefix("Scansione firme") {
                            lastProgress = max(lastProgress, min(1, fraction / 0.9))
                        }
                        let scaled: Double
                        if status.hasPrefix("Scansione firme") {
                            scaled = 0.25 + 0.65 * min(1, fraction / 0.9)
                        } else if status == "Stima dimensioni" {
                            scaled = 0.93
                        } else {
                            scaled = 0.98
                        }
                        writePrivilegedProgress(path: progressPath, uid: requestUID(request), fraction: scaled, status: status)
                    },
                    isCancelled: { !cancelPath.isEmpty && FileManager.default.fileExists(atPath: cancelPath) }
                ).filter { $0.confidence >= options.minConfidence }
                let scannedBytes = Int64(Double(source.size) * min(1, lastProgress))
                var errors: [String] = []
                if allocationMap.skippedCompressedFiles > 0 {
                    errors.append("Ho escluso dalla mappatura \(allocationMap.skippedCompressedFiles.formatted()) file compressi che macOS non espone come blocchi raw. Verifica i candidati: alcuni potrebbero provenire da residui di sistema.")
                }
                if candidates.isEmpty {
                    errors.append("Nessuna firma integra trovata. Su SSD/APFS TRIM, cifratura o frammentazione possono rendere irrecuperabili i dati.")
                }
                if candidates.count >= options.maxCandidates {
                    errors.append("Raggiunto il limite di 400 risultati per scansione. Seleziona i file trovati e recuperali prima di avviare una nuova scansione.")
                }
                return emit([
                    "candidates": candidates.map(rawCandidateJSON),
                    "scannedBytes": NSNumber(value: scannedBytes),
                    "errors": errors
                ])
            case "recover":
                let outcome = try privilegedRawRecover(request)
                return emit([
                    "recovered": outcome.recovered.map(\.path),
                    "bytes": NSNumber(value: outcome.bytes),
                    "errors": outcome.errors
                ])
            default:
                return emit(["error": "Operazione di recupero non riconosciuta."])
            }
        } catch {
            return emit(["error": error.localizedDescription])
        }
    }

    private static func privilegedRawScan(
        target: RecoveryTarget,
        progress: ((Double, String) -> Void)?,
        isCancelled: () -> Bool
    ) -> RawScanOutcome {
        let cancelMarker = FileManager.default.temporaryDirectory
            .appendingPathComponent("cleanmydevice-recovery-cancel-\(UUID().uuidString)")
        let progressFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("cleanmydevice-recovery-progress-\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: progressFile.path, contents: Data()) else {
            return RawScanOutcome(candidates: [], scannedBytes: 0, errors: ["Impossibile preparare la scansione del disco."])
        }
        defer {
            try? FileManager.default.removeItem(at: cancelMarker)
            try? FileManager.default.removeItem(at: progressFile)
        }
        guard let executable = Bundle.main.executablePath,
              let request = try? JSONSerialization.data(withJSONObject: [
                "mode": "scan",
                "device": target.device,
                "mountPoint": target.mountPoint,
                "uid": NSNumber(value: getuid()),
                "cancelPath": cancelMarker.path,
                "progressPath": progressFile.path
              ]),
              FileManager.default.isExecutableFile(atPath: executable) else {
            return RawScanOutcome(candidates: [], scannedBytes: 0, errors: ["Componente di scansione raw non disponibile."])
        }
        let encoded = request.base64EncodedString()
        let result = PrivilegedCommandService.runCancellable(
            arguments: [executable, "--recovery-raw-cli", encoded],
            timeout: 14_400,
            cancelMarker: cancelMarker,
            progressFile: progressFile,
            progress: progress,
            isCancelled: isCancelled
        )
        guard result.succeeded,
              let data = result.stdout.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            let detail = result.combined.trimmingCharacters(in: .whitespacesAndNewlines)
            return RawScanOutcome(
                candidates: [],
                scannedBytes: 0,
                errors: [detail.isEmpty ? "La richiesta di scansione amministratore non è riuscita o è stata annullata." : detail]
            )
        }
        if let error = object["error"] as? String {
            return RawScanOutcome(candidates: [], scannedBytes: 0, errors: [error])
        }
        let source = URL(fileURLWithPath: target.rawDevice)
        let candidates = (object["candidates"] as? [[String: Any]] ?? []).compactMap { row -> RecoveryCandidate? in
            guard let kindRaw = row["kind"] as? String,
                  let kind = RecoveryKind(rawValue: kindRaw),
                  let offset = int64(row["offset"]),
                  let size = int64(row["size"]),
                  let confidence = (row["confidence"] as? NSNumber)?.doubleValue,
                  let name = row["name"] as? String,
                  let ext = row["extension"] as? String else { return nil }
            return RecoveryCandidate(
                id: UUID(uuidString: row["id"] as? String ?? "") ?? UUID(),
                kind: kind,
                offset: offset,
                size: size,
                confidence: confidence,
                source: source,
                note: row["note"] as? String ?? "Nome originale non disponibile",
                displayName: name,
                origin: .raw,
                fileExtension: ext
            )
        }
        return RawScanOutcome(
            candidates: candidates,
            scannedBytes: int64(object["scannedBytes"]) ?? 0,
            errors: object["errors"] as? [String] ?? []
        )
    }

    static func privilegedRawRecover(
        _ candidates: [RecoveryCandidate],
        target: RecoveryTarget,
        to destination: URL,
        progress: ((Double, String) -> Void)? = nil,
        isCancelled: () -> Bool = { false }
    ) -> RawRecoveryOutcome {
        do {
            try validateRawDestination(destination, target: target)
        } catch {
            return RawRecoveryOutcome(recovered: [], bytes: 0, errors: [error.localizedDescription])
        }
        guard !candidates.isEmpty,
              candidates.allSatisfy({ $0.origin == .raw && $0.source.path == target.rawDevice }),
              let executable = Bundle.main.executablePath,
              FileManager.default.isExecutableFile(atPath: executable) else {
            return RawRecoveryOutcome(recovered: [], bytes: 0, errors: ["La selezione di recupero non è più valida. Ripeti la scansione."])
        }
        let cancelMarker = FileManager.default.temporaryDirectory
            .appendingPathComponent("cleanmydevice-recovery-copy-cancel-\(UUID().uuidString)")
        let progressFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("cleanmydevice-recovery-copy-progress-\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: progressFile.path, contents: Data()) else {
            return RawRecoveryOutcome(recovered: [], bytes: 0, errors: ["Impossibile preparare il recupero dei file."])
        }
        defer {
            try? FileManager.default.removeItem(at: cancelMarker)
            try? FileManager.default.removeItem(at: progressFile)
        }
        let rows: [[String: Any]] = candidates.map { candidate in
            [
                "kind": candidate.kind.rawValue,
                "offset": NSNumber(value: candidate.offset),
                "size": NSNumber(value: candidate.size),
                "confidence": NSNumber(value: candidate.confidence),
                "name": candidate.displayName
            ]
        }
        guard let request = try? JSONSerialization.data(withJSONObject: [
            "mode": "recover",
            "device": target.device,
            "mountPoint": target.mountPoint,
            "destination": destination.standardizedFileURL.resolvingSymlinksInPath().path,
            "uid": NSNumber(value: getuid()),
            "gid": NSNumber(value: getgid()),
            "cancelPath": cancelMarker.path,
            "progressPath": progressFile.path,
            "candidates": rows
        ]) else {
            return RawRecoveryOutcome(recovered: [], bytes: 0, errors: ["Impossibile preparare l’elenco dei file selezionati."])
        }
        let result = PrivilegedCommandService.runCancellable(
            arguments: [executable, "--recovery-raw-cli", request.base64EncodedString()],
            timeout: 14_400,
            cancelMarker: cancelMarker,
            progressFile: progressFile,
            progress: progress,
            isCancelled: isCancelled
        )
        guard result.succeeded,
              let data = result.stdout.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            let detail = result.combined.trimmingCharacters(in: .whitespacesAndNewlines)
            return RawRecoveryOutcome(recovered: [], bytes: 0, errors: [detail.isEmpty ? "Il recupero amministratore non è riuscito o è stato annullato." : detail])
        }
        if let error = object["error"] as? String {
            return RawRecoveryOutcome(recovered: [], bytes: 0, errors: [error])
        }
        let recovered = (object["recovered"] as? [String] ?? []).map { URL(fileURLWithPath: $0) }
        return RawRecoveryOutcome(
            recovered: recovered,
            bytes: int64(object["bytes"]) ?? 0,
            errors: object["errors"] as? [String] ?? []
        )
    }

    private struct ValidatedRawSource {
        let device: String
        let deviceNode: String
        let mountPoint: String
        let size: Int64
        let physicalDisks: Set<String>
        let blockSize: Int64
    }

    private static func validatedRawSource(_ request: [String: Any]) throws -> ValidatedRawSource {
        guard let device = request["device"] as? String,
              device.range(of: #"^disk[0-9]+s[0-9]+$"#, options: .regularExpression) != nil,
              let requestedMount = request["mountPoint"] as? String,
              requestedMount == "/System/Volumes/Data" || requestedMount.hasPrefix("/Volumes/"),
              let info = diskInfo(for: device),
              (info["DeviceIdentifier"] as? String) == device,
              (info["MountPoint"] as? String) == requestedMount,
              FileManager.default.fileExists(atPath: requestedMount),
              let size = int64(info["TotalSize"] ?? info["Size"]), size > 0 else {
            throw RecoveryError.cannotRead("volume selezionato non montato, non accessibile o non valido")
        }
        let deviceNode = "/dev/r\(device)"
        guard FileManager.default.fileExists(atPath: deviceNode) else {
            throw RecoveryError.cannotRead(deviceNode)
        }
        let filesystem = ((info["FilesystemName"] as? String)
            ?? (info["FilesystemUserVisibleName"] as? String)
            ?? "").lowercased()
        guard filesystem.contains("apfs") || filesystem.contains("hfs") else {
            throw RecoveryError.cannotRead("il volume usa \(filesystem.isEmpty ? "un file system non riconosciuto" : filesystem); la mappatura sicura delle aree occupate è disponibile qui solo per APFS e Mac OS Extended (HFS+)")
        }
        let physicalDisks = physicalDiskIDs(for: info)
        guard !physicalDisks.isEmpty else {
            throw RecoveryError.unsafeDestination("macOS non ha identificato il disco fisico sorgente.")
        }
        return ValidatedRawSource(
            device: device,
            deviceNode: deviceNode,
            mountPoint: requestedMount,
            size: size,
            physicalDisks: physicalDisks,
            blockSize: max(512, int64(info["DeviceBlockSize"] ?? info["VolumeAllocationBlockSize"]) ?? 4096)
        )
    }

    private static func privilegedRawRecover(_ request: [String: Any]) throws -> RawRecoveryOutcome {
        let source = try validatedRawSource(request)
        guard let requestedDestination = request["destination"] as? String else {
            throw RecoveryError.unsafeDestination("Scegli una cartella su un disco diverso.")
        }
        let destination = URL(fileURLWithPath: requestedDestination).standardizedFileURL.resolvingSymlinksInPath()
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: destination.path, isDirectory: &isDirectory), isDirectory.boolValue,
              let destinationInfo = diskInfo(for: destination.path) else {
            throw RecoveryError.unsafeDestination("La cartella di destinazione non è disponibile.")
        }
        let destinationDisks = physicalDiskIDs(for: destinationInfo)
        guard !destinationDisks.isEmpty, source.physicalDisks.isDisjoint(with: destinationDisks) else {
            throw RecoveryError.unsafeDestination("La destinazione deve trovarsi su un disco fisico diverso dalla sorgente.")
        }
        let uid = requestUID(request)
        let gid = (request["gid"] as? NSNumber)?.intValue ?? -1
        guard uid > 0, gid >= 0,
              let rows = request["candidates"] as? [[String: Any]], !rows.isEmpty, rows.count <= 400 else {
            throw RecoveryError.unsafeDestination("L’elenco dei file selezionati non è valido.")
        }
        let sourceFD = open(source.deviceNode, O_RDONLY)
        guard sourceFD >= 0 else { throw RecoveryError.cannotRead(source.deviceNode) }
        defer { close(sourceFD) }

        let cancelPath = request["cancelPath"] as? String ?? ""
        let progressPath = request["progressPath"] as? String ?? ""
        let uidValue = uid_t(uid)
        let gidValue = gid_t(gid)
        var recovered: [URL] = []
        var recoveredBytes: Int64 = 0
        var errors: [String] = []
        var counters: [RecoveryKind: Int] = [:]

        for (index, row) in rows.enumerated() {
            if !cancelPath.isEmpty && FileManager.default.fileExists(atPath: cancelPath) {
                errors.append("Recupero interrotto dall’utente.")
                break
            }
            guard let rawKind = row["kind"] as? String,
                  let kind = RecoveryKind(rawValue: rawKind), kind != .other,
                  let offset = int64(row["offset"]), offset >= 0,
                  let size = int64(row["size"]), size > 0, size <= 2_000_000_000,
                  offset <= source.size, size <= source.size - offset,
                  let confidence = (row["confidence"] as? NSNumber)?.doubleValue, confidence >= 0.8 else {
                errors.append("Elemento \(index + 1): intervallo o formato non valido.")
                continue
            }
            counters[kind, default: 0] += 1
            let base = "\(kind.fileExtension.uppercased())_recuperato_\(String(format: "%04d", counters[kind] ?? 1))"
            let ext = kind.fileExtension
            var output: URL?
            var outputFD: Int32 = -1
            var suffix = 1
            while outputFD < 0 && suffix < 10_000 {
                let name = suffix == 1 ? "\(base).\(ext)" : "\(base)-\(suffix).\(ext)"
                let candidate = destination.appendingPathComponent(name)
                outputFD = open(candidate.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, S_IRUSR | S_IWUSR)
                if outputFD >= 0 { output = candidate }
                else if errno == EEXIST { suffix += 1 }
                else { break }
            }
            guard let output, outputFD >= 0 else {
                errors.append("\(base).\(ext): impossibile creare il file sul disco di destinazione.")
                continue
            }

            var copied: Int64 = 0
            var copyError: String?
            while copied < size {
                if !cancelPath.isEmpty && FileManager.default.fileExists(atPath: cancelPath) {
                    copyError = "Recupero interrotto dall’utente."
                    break
                }
                let count = Int(min(Int64(1_048_576), size - copied))
                var buffer = [UInt8](repeating: 0, count: count)
                let readCount = buffer.withUnsafeMutableBytes { bytes -> Int in
                    guard let baseAddress = bytes.baseAddress else { return -1 }
                    return pread(sourceFD, baseAddress, count, off_t(offset + copied))
                }
                guard readCount > 0 else {
                    copyError = "Il contenuto del disco termina prima della fine del file."
                    break
                }
                var written = 0
                while written < readCount {
                    let writeCount = buffer.withUnsafeBytes { bytes -> Int in
                        guard let baseAddress = bytes.baseAddress else { return -1 }
                        return write(outputFD, baseAddress.advanced(by: written), readCount - written)
                    }
                    guard writeCount > 0 else {
                        copyError = "Spazio insufficiente o errore di scrittura sul disco di destinazione."
                        break
                    }
                    written += writeCount
                }
                if copyError != nil { break }
                copied += Int64(readCount)
            }
            if copyError == nil {
                _ = fchown(outputFD, uidValue, gidValue)
                _ = fchmod(outputFD, S_IRUSR | S_IWUSR)
                _ = fsync(outputFD)
            }
            close(outputFD)
            if let copyError {
                try? FileManager.default.removeItem(at: output)
                errors.append("\(output.lastPathComponent): \(copyError)")
            } else {
                recovered.append(output)
                recoveredBytes += copied
            }
            let fraction = 0.05 + 0.94 * Double(index + 1) / Double(rows.count)
            writePrivilegedProgress(path: progressPath, uid: uid, fraction: fraction,
                                    status: "Recupero \(index + 1) di \(rows.count)")
        }
        return RawRecoveryOutcome(recovered: recovered, bytes: recoveredBytes, errors: errors)
    }

    private static func mapCurrentAllocations(
        source: ValidatedRawSource,
        uid: Int,
        progressPath: String,
        cancelPath: String
    ) -> (map: AllocatedBlockMap?, error: String?) {
        let map = AllocatedBlockMap(volumeSize: source.size, blockSize: source.blockSize)
        let sourceFD = open(source.deviceNode, O_RDONLY)
        guard sourceFD >= 0 else { return (nil, "macOS non consente la lettura in sola lettura del volume selezionato.") }
        defer { close(sourceFD) }

        var fileCount = 0
        var mappedBytes: Int64 = 0
        var lastMappedProgress: Int64 = 0
        var enumerationError: Error?
        var mappingError: String?
        var verifiedOffsets = false
        let root = URL(fileURLWithPath: source.mountPoint, isDirectory: true)
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [],
            errorHandler: { _, error in
                enumerationError = error
                return false
            }
        ) else {
            return (nil, "Impossibile elencare i file attualmente presenti nel volume.")
        }

        for case let url as URL in enumerator {
            if !cancelPath.isEmpty && FileManager.default.fileExists(atPath: cancelPath) {
                return (nil, "Scansione annullata.")
            }
            guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  values.isSymbolicLink != true else {
                enumerator.skipDescendants()
                continue
            }
            if enumerator.level == 1, url.lastPathComponent == "Volumes" {
                enumerator.skipDescendants()
                continue
            }
            if values.isDirectory == true { continue }
            var fileInfo = stat()
            guard lstat(url.path, &fileInfo) == 0 else {
                mappingError = "Non riesco a verificare i blocchi occupati di \(url.lastPathComponent)."
                break
            }
            guard (fileInfo.st_mode & S_IFMT) == S_IFREG else { continue }
            let fileSize = Int64(fileInfo.st_size)
            guard fileSize > 0 else { continue }
            if (fileInfo.st_flags & UInt32(UF_COMPRESSED)) != 0 {
                map.skippedCompressedFiles += 1
                fileCount += 1
                continue
            }
            let fileFD = open(url.path, O_RDONLY | O_NOFOLLOW)
            guard fileFD >= 0 else {
                mappingError = "Accesso negato durante la mappatura di \(url.lastPathComponent). Attiva Accesso completo al disco e riprova."
                break
            }

            var logicalOffset: Int64 = 0
            while logicalOffset < fileSize {
                // F_LOG2PHYS_EXT maps a file offset to one device offset. Darwin's
                // header explicitly says the returned contiguous length is not
                // implemented, so query and mark one allocation block at a time.
                let requested = min(source.blockSize, fileSize - logicalOffset)
                var physicalOffset: Int64 = 0
                var contiguousBytes: Int64 = 0
                let status = cleanmydevice_map_file_extent(
                    fileFD,
                    logicalOffset,
                    requested,
                    &physicalOffset,
                    &contiguousBytes
                )
                guard status == 0 else {
                    let reason = String(cString: strerror(status))
                    mappingError = "macOS non riesce a mappare \(url.lastPathComponent) (errore \(status): \(reason)). Nessun risultato grezzo verrà mostrato."
                    break
                }
                if physicalOffset >= 0 {
                    guard physicalOffset < source.size,
                          requested <= source.size - physicalOffset else {
                        mappingError = "La mappa APFS non corrisponde al dispositivo selezionato. Scansione interrotta per evitare risultati falsi."
                        break
                    }
                    if !verifiedOffsets {
                        let verifyCount = Int(requested)
                        var fileBytes = [UInt8](repeating: 0, count: verifyCount)
                        var deviceBytes = [UInt8](repeating: 0, count: verifyCount)
                        let fileRead = fileBytes.withUnsafeMutableBytes { bytes -> Int in
                            guard let base = bytes.baseAddress else { return -1 }
                            return pread(fileFD, base, verifyCount, off_t(logicalOffset))
                        }
                        let deviceRead = deviceBytes.withUnsafeMutableBytes { bytes -> Int in
                            guard let base = bytes.baseAddress else { return -1 }
                            return pread(sourceFD, base, verifyCount, off_t(physicalOffset))
                        }
                        guard fileRead == verifyCount, deviceRead == verifyCount,
                              fileBytes == deviceBytes else {
                            mappingError = "Il volume cifrato non espone blocchi confrontabili con i file aperti. La scansione è stata fermata senza mostrare file attivi come cancellati."
                            break
                        }
                        verifiedOffsets = true
                    }
                    let blockStart = physicalOffset - (physicalOffset % source.blockSize)
                    map.markAllocated(start: blockStart, end: blockStart + source.blockSize)
                } else if physicalOffset != -1 {
                    mappingError = "macOS ha restituito una mappa APFS non valida. Scansione interrotta per sicurezza."
                    break
                }
                logicalOffset += requested
                mappedBytes += requested
                if mappedBytes - lastMappedProgress >= 16 * 1024 * 1024 {
                    lastMappedProgress = mappedBytes
                    let fraction = 0.02 + 0.22 * min(1, Double(mappedBytes) / Double(max(1, source.size)))
                    writePrivilegedProgress(
                        path: progressPath,
                        uid: uid,
                        fraction: fraction,
                        status: "Escludo i blocchi dei file · \(mappedBytes / 1_048_576) MB"
                    )
                }
            }
            close(fileFD)
            if mappingError != nil { break }
            fileCount += 1
            if fileCount % 512 == 0 {
                let fraction = 0.02 + 0.22 * Double(fileCount) / Double(fileCount + 100_000)
                writePrivilegedProgress(
                    path: progressPath,
                    uid: uid,
                    fraction: fraction,
                    status: "Escludo i blocchi occupati · \(fileCount.formatted()) file"
                )
            }
        }
        if let mappingError { return (nil, mappingError) }
        if let enumerationError {
            return (nil, "La mappa dei file presenti è incompleta: \(enumerationError.localizedDescription)")
        }
        guard verifiedOffsets else {
            return (nil, "Il volume non contiene file leggibili da mappare.")
        }
        writePrivilegedProgress(path: progressPath, uid: uid, fraction: 0.25, status: "Blocchi occupati esclusi · avvio scansione")
        return (map, nil)
    }

    private static func rawCandidateJSON(_ candidate: RecoveryCandidate) -> [String: Any] {
        [
            "id": candidate.id.uuidString,
            "kind": candidate.kind.rawValue,
            "extension": candidate.fileExtension,
            "offset": NSNumber(value: candidate.offset),
            "size": NSNumber(value: candidate.size),
            "confidence": NSNumber(value: candidate.confidence),
            "name": candidate.displayName,
            "note": candidate.note
        ]
    }

    private static func writePrivilegedProgress(path: String, uid: Int, fraction: Double, status: String) {
        guard !path.isEmpty, path.hasPrefix("/var/folders/"), uid > 0 else { return }
        let fileDescriptor = open(path, O_WRONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fileDescriptor >= 0 else { return }
        defer { close(fileDescriptor) }
        var fileInfo = stat()
        guard fstat(fileDescriptor, &fileInfo) == 0,
              (fileInfo.st_mode & S_IFMT) == S_IFREG,
              Int(fileInfo.st_uid) == uid,
              fileInfo.st_nlink == 1,
              ftruncate(fileDescriptor, 0) == 0 else { return }
        let row: [String: Any] = ["progress": min(1, max(0, fraction)), "status": status]
        guard let data = try? JSONSerialization.data(withJSONObject: row) else { return }
        data.withUnsafeBytes { bytes in
            guard let baseAddress = bytes.baseAddress else { return }
            _ = write(fileDescriptor, baseAddress, bytes.count)
        }
    }

    private static func requestUID(_ request: [String: Any]) -> Int {
        (request["uid"] as? NSNumber)?.intValue ?? -1
    }

    private static func diskInfo(for path: String) -> [String: Any]? {
        guard let result = Shell.runTool("diskutil", ["info", "-plist", path], timeout: 20),
              result.succeeded,
              let data = result.stdout.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            return nil
        }
        return plist
    }

    private static func physicalDiskIDs(for info: [String: Any]) -> Set<String> {
        let stores = (info["APFSPhysicalStores"] as? [[String: Any]] ?? [])
            .compactMap { $0["APFSPhysicalStore"] as? String }
        if !stores.isEmpty {
            let parents = stores.compactMap { store -> String? in
                let storeInfo = diskInfo(for: store)
                if let parent = storeInfo?["ParentWholeDisk"] as? String { return parent }
                if let parent = storeInfo?["PartOfWhole"] as? String { return parent }
                return wholeDiskName(for: store)
            }
            return Set(parents)
        }
        if let parent = info["ParentWholeDisk"] as? String { return [parent] }
        if let parent = info["PartOfWhole"] as? String { return [parent] }
        if let device = info["DeviceIdentifier"] as? String, let whole = wholeDiskName(for: device) { return [whole] }
        return []
    }

    private static func wholeDiskName(for device: String) -> String? {
        guard let range = device.range(of: #"^disk[0-9]+"#, options: .regularExpression) else { return nil }
        return String(device[range])
    }

    private static func int64(_ value: Any?) -> Int64? {
        if let number = value as? NSNumber { return number.int64Value }
        if let int = value as? Int64 { return int }
        if let int = value as? Int { return Int64(int) }
        if let string = value as? String { return Int64(string) }
        return nil
    }

    private static func bool(_ value: Any?) -> Bool? {
        if let bool = value as? Bool { return bool }
        if let number = value as? NSNumber { return number.boolValue }
        return nil
    }

    static func scan(
        source: URL?,
        rawTarget: RecoveryTarget? = nil,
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
        case .raw:
            guard let rawTarget else {
                result.errors.append("Seleziona il volume in cui erano i file eliminati.")
                return result
            }
            result.source = URL(fileURLWithPath: rawTarget.rawDevice)
            let found = privilegedRawScan(target: rawTarget, progress: progress, isCancelled: isCancelled)
            result.candidates = found.candidates
            result.errors = found.errors
            result.scannedBytes = found.scannedBytes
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
        sourceSize: Int64? = nil,
        origin: RecoveryOrigin = .carving,
        allocationMap: AllocatedBlockMap? = nil,
        progress: ((Double, String) -> Void)?,
        isCancelled: () -> Bool
    ) -> [RecoveryCandidate] {
        guard let handle = try? FileHandle(forReadingFrom: source) else { return [] }
        defer { try? handle.close() }
        let size = sourceSize ?? fileSize(source, deep: true)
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
            let nextOffset = offset + Int64(toRead)
            if allocationMap?.isFullyAllocated(start: offset, end: nextOffset) == true {
                do {
                    try handle.seek(toOffset: UInt64(nextOffset))
                } catch {
                    break
                }
                offset = nextOffset
                carry.removeAll(keepingCapacity: true)
                let percent = min(1, Double(offset) / Double(limit))
                let bucket = Int(percent * 100)
                if bucket != lastReported {
                    lastReported = bucket
                    progress?(percent * 0.9, "Scansione firme: \(Fmt.percent(percent))")
                }
                continue
            }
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
                        if absolute >= 0,
                           allocationMap?.isAllocated(offset: absolute) != true,
                           seenOffsets.insert(absolute).inserted {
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
                    if absolute >= 0,
                       allocationMap?.isAllocated(offset: absolute) != true,
                       seenOffsets.insert(absolute).inserted {
                        candidates.append(
                            RecoveryCandidate(
                                kind: .mp4,
                                offset: absolute,
                                size: 0,
                                confidence: 0.45,
                                source: source,
                                note: "Container MP4 trovato nella sorgente"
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
        if let allocationMap {
            candidates = candidates.filter { candidate in
                let end = candidate.offset.addingReportingOverflow(candidate.size)
                return !end.overflow
                    && !allocationMap.containsAllocated(start: candidate.offset, end: end.partialValue)
            }
        }
        candidates.sort { $0.offset < $1.offset }
        var counters: [RecoveryKind: Int] = [:]
        for index in candidates.indices {
            let kind = candidates[index].kind
            counters[kind, default: 0] += 1
            let number = String(format: "%04d", counters[kind] ?? 1)
            candidates[index].displayName = "\(kind.fileExtension.uppercased())_recuperato_\(number).\(kind.fileExtension)"
            candidates[index].note = origin == .raw
                ? "Nome e cartella originali non disponibili · ricostruito dal contenuto"
                : "Nome originale non disponibile (ricostruito dal contenuto)"
            candidates[index].origin = origin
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
        case .raw:
            throw RecoveryError.cannotRead("la scansione del dispositivo richiede il servizio amministratore di recupero")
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
    case unsafeDestination(String)

    var errorDescription: String? {
        switch self {
        case .cannotRead(let path): return "Impossibile leggere \(path)"
        case .cannotWrite(let path): return "Impossibile scrivere \(path)"
        case .unsafeDestination(let detail): return detail
        }
    }
}
