import Foundation
import AppKit

enum CleanMode: String {
    case trash
    case permanent
}

enum CleanerService {
    static func clean(
        _ items: [ScanItem],
        mode: CleanMode = .trash,
        permanentCandidatePaths: Set<String> = [],
        progress: ((Double, String) -> Void)? = nil
    ) -> CleanReport {
        let selected = items.filter { $0.selected && $0.isSelectable }
        let urls = FileTools.removeNestedDuplicates(selected.map(\.url))
        let allowedPermanentPaths = mode == .permanent
            ? permanentCandidatePaths
            : Set(selected.filter(\.permanent).map { SafetyPolicy.normalized($0.url).path })
        var report = CleanReport(
            removedCount: 0,
            freedBytes: 0,
            failed: [],
            permanent: mode == .permanent && !selected.isEmpty || selected.contains(where: \.permanent)
        )
        let total = max(1, urls.count)

        for (index, url) in urls.enumerated() {
            progress?(Double(index) / Double(total), "Pulizia: \(url.lastPathComponent)")
            let matching = selected.first { $0.url.standardizedFileURL.path == url.standardizedFileURL.path }
            let size = matching?.size ?? FileTools.size(of: url)
            let isPermanent = mode == .permanent || (matching?.permanent ?? false)
            do {
                if isPermanent {
                    try SafetyPolicy.validatePermanentDelete(url, scannedCandidatePaths: allowedPermanentPaths)
                } else {
                    try SafetyPolicy.validateForTrash(url)
                }
                if isPermanent {
                    try FileManager.default.removeItem(at: url)
                } else {
                    var resulting: NSURL?
                    try FileManager.default.trashItem(at: url, resultingItemURL: &resulting)
                }
                report.removedCount += 1
                report.freedBytes += size
                report.removedPaths.append(url.standardizedFileURL.path)
                AppLog.write("Rimosso: \(url.path) (\(ByteFormatter.compact(size)))")
            } catch {
                report.failed.append((url.path, error.localizedDescription))
                AppLog.write("Errore rimozione \(url.path): \(error.localizedDescription)")
            }
        }

        progress?(1, "Pulizia completata")
        return report
    }

    static func uninstall(app: AppInfo, includeLeftovers: Bool, isExcluded: (URL) -> Bool = { _ in false }) -> CleanReport {
        guard isUninstallableApplication(app) else {
            return CleanReport(
                removedCount: 0,
                freedBytes: 0,
                failed: [(app.url.path, "Questa applicazione è protetta o si trova fuori dalle cartelle Applicazioni consentite.")],
                permanent: false
            )
        }
        let application = ScanItem(
            url: app.url,
            name: app.name,
            size: app.size,
            category: "Applicazioni",
            detail: app.bundleID,
            risk: .review,
            selected: true,
            kind: .application
        )
        var report = CleanReport(removedCount: 0, freedBytes: 0, failed: [], permanent: false)
        do {
            try SafetyPolicy.validateForTrash(application.url)
            try moveApplicationToTrash(application.url)
            report.removedCount = 1
            report.freedBytes = application.size
            report.removedPaths = [application.url.standardizedFileURL.path]
            AppLog.write("Rimosso: \(application.url.path) (\(ByteFormatter.compact(application.size)))")
        } catch {
            report.failed.append((application.url.path, error.localizedDescription))
            AppLog.write("Errore rimozione \(application.url.path): \(error.localizedDescription)")
        }
        guard report.removedPaths.contains(app.url.standardizedFileURL.path) else {
            AppLog.write("Disinstallazione \(app.name): residui conservati perché l'app non è stata spostata nel Cestino")
            return report
        }

        if includeLeftovers {
            let leftovers = app.leftovers
                .filter { !isExcluded($0.url) }
                .map { item -> ScanItem in
                    var selectedItem = item
                    selectedItem.selected = true
                    return selectedItem
                }
            let userResidues = leftovers.filter { !ApplicationScanner.isSystemResidue($0.url) }
            let systemResidues = leftovers.filter { ApplicationScanner.isSystemResidue($0.url) }
            append(clean(userResidues), to: &report)
            append(moveSystemResiduesToTrash(systemResidues), to: &report)
        }
        AppLog.write("Disinstallazione \(app.name): \(report.removedCount) elementi")
        return report
    }

    private final class RecycleOutcome: @unchecked Sendable {
        private let lock = NSLock()
        private var movedURLs: [URL: URL] = [:]
        private var error: Error?

        func set(movedURLs: [URL: URL], error: Error?) {
            lock.lock()
            self.movedURLs = movedURLs
            self.error = error
            lock.unlock()
        }

        func result(for url: URL) -> (URL?, Error?) {
            lock.lock()
            defer { lock.unlock() }
            let moved = movedURLs.first { $0.key.standardizedFileURL.path == url.standardizedFileURL.path }?.value
            return (moved, error)
        }
    }

    private static func isUninstallableApplication(_ app: AppInfo) -> Bool {
        guard !app.isSystem, app.url.pathExtension.lowercased() == "app" else { return false }
        let allowedRoots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        ]
        return allowedRoots.contains { SafetyPolicy.isWithin(app.url, root: $0) }
    }

    /// Use Finder for ordinary apps. Moving an app out of /Applications requires
    /// directory write access, so request a one-operation macOS admin authorization
    /// and move only this selected bundle into the current user's Trash.
    private static func moveApplicationToTrash(_ url: URL) throws {
        let parent = url.deletingLastPathComponent()
        if !FileManager.default.isWritableFile(atPath: parent.path) {
            try moveToTrashAsAdministrator(url)
            return
        }

        do {
            try recycleUsingFinder(url)
            if !FileManager.default.fileExists(atPath: url.path) { return }
            throw NSError(
                domain: NSCocoaErrorDomain,
                code: CocoaError.Code.fileWriteNoPermission.rawValue,
                userInfo: [NSLocalizedDescriptionKey: "Finder non ha spostato l'app nel Cestino."]
            )
        } catch {
            if !FileManager.default.fileExists(atPath: url.path) { return }
            try moveToTrashAsAdministrator(url)
        }
    }

    private static func recycleUsingFinder(_ url: URL) throws {
        let semaphore = DispatchSemaphore(value: 0)
        let outcome = RecycleOutcome()
        NSWorkspace.shared.recycle([url]) { movedURLs, error in
            outcome.set(movedURLs: movedURLs, error: error)
            semaphore.signal()
        }
        semaphore.wait()
        let (movedURL, error) = outcome.result(for: url)
        if let error { throw error }
        guard movedURL != nil else {
            throw NSError(
                domain: NSCocoaErrorDomain,
                code: CocoaError.Code.fileWriteNoPermission.rawValue,
                userInfo: [NSLocalizedDescriptionKey: "Finder non ha spostato l'elemento nel Cestino."]
            )
        }
    }

    private static func moveToTrashAsAdministrator(_ url: URL) throws {
        let trash = SafetyPolicy.trash
        try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
        let destination = FileTools.uniqueDestination(
            trash,
            name: url.deletingPathExtension().lastPathComponent,
            ext: url.pathExtension
        )
        let result = PrivilegedCommandService.run(arguments: ["/bin/mv", "-n", url.path, destination.path], timeout: 600)
        guard result.succeeded,
              !FileManager.default.fileExists(atPath: url.path),
              FileManager.default.fileExists(atPath: destination.path) else {
            let output = result.combined.trimmingCharacters(in: .whitespacesAndNewlines)
            let wasCancelled = output.localizedCaseInsensitiveContains("-128")
                || output.localizedCaseInsensitiveContains("cancel")
            let detail = wasCancelled
                ? "Richiesta di amministratore annullata."
                : (output.isEmpty ? "macOS non ha spostato l'app nel Cestino." : output)
            throw NSError(
                domain: NSCocoaErrorDomain,
                code: result.status == 0 ? CocoaError.Code.fileWriteNoPermission.rawValue : Int(result.status),
                userInfo: [NSLocalizedDescriptionKey: detail]
            )
        }
        AppLog.write("Spostata nel Cestino con autorizzazione amministratore: \(url.path)")
    }

    private static func moveSystemResiduesToTrash(_ items: [ScanItem]) -> CleanReport {
        var report = CleanReport(removedCount: 0, freedBytes: 0, failed: [], permanent: false)
        let trash = SafetyPolicy.trash
        do {
            try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
        } catch {
            report.failed.append(contentsOf: items.map { ($0.url.path, error.localizedDescription) })
            return report
        }

        var moves: [(item: ScanItem, source: URL, destination: URL)] = []
        for item in items {
            let source = SafetyPolicy.normalized(item.url)
            guard ApplicationScanner.isSystemResidue(source),
                  FileManager.default.fileExists(atPath: source.path) else {
                report.failed.append((item.url.path, "Il residuo non si trova più in un percorso di sistema previsto."))
                continue
            }
            moves.append((item, source, uniqueTrashDestination(for: source, in: trash)))
        }
        guard !moves.isEmpty else { return report }

        let commands = moves.map { ["/bin/mv", "-n", $0.source.path, $0.destination.path] }
        let result = PrivilegedCommandService.runSequence(commands, timeout: 600)
        let output = result.combined.trimmingCharacters(in: .whitespacesAndNewlines)
        let wasCancelled = output.localizedCaseInsensitiveContains("-128")
            || output.localizedCaseInsensitiveContains("cancel")
        let failure = wasCancelled
            ? "Richiesta di amministratore annullata."
            : (output.isEmpty ? "macOS non ha spostato il residuo nel Cestino." : output)

        for move in moves {
            if !FileManager.default.fileExists(atPath: move.source.path),
               FileManager.default.fileExists(atPath: move.destination.path) {
                let size = move.item.size > 0 ? move.item.size : FileTools.size(of: move.destination)
                report.removedCount += 1
                report.freedBytes += size
                report.removedPaths.append(move.item.url.standardizedFileURL.path)
                AppLog.write("Residuo di sistema nel Cestino: \(move.source.path)")
            } else {
                report.failed.append((move.item.url.path, failure))
                AppLog.write("Errore rimozione residuo di sistema \(move.item.url.path): \(failure)")
            }
        }
        return report
    }

    private static func uniqueTrashDestination(for source: URL, in trash: URL) -> URL {
        let originalName = source.lastPathComponent
        var candidate = trash.appendingPathComponent(originalName)
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            let ext = source.pathExtension
            let base = ext.isEmpty ? originalName : source.deletingPathExtension().lastPathComponent
            let name = ext.isEmpty ? "\(base)-\(index)" : "\(base)-\(index).\(ext)"
            candidate = trash.appendingPathComponent(name)
            index += 1
        }
        return candidate
    }

    private static func append(_ addition: CleanReport, to report: inout CleanReport) {
        report.removedCount += addition.removedCount
        report.freedBytes += addition.freedBytes
        report.failed.append(contentsOf: addition.failed)
        report.removedPaths.append(contentsOf: addition.removedPaths)
    }

    static func quarantine(_ findings: [ThreatFinding]) -> CleanReport {
        let root = quarantineRoot()
        var report = CleanReport(removedCount: 0, freedBytes: 0, failed: [], permanent: false)
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        } catch {
            report.failed.append((root.path, error.localizedDescription))
            return report
        }

        var manifest = loadQuarantineManifest()
        for finding in findings where finding.canQuarantine {
            do {
                try SafetyPolicy.validateForTrash(finding.path)
                let destination = FileTools.uniqueDestination(
                    root,
                    name: "\(finding.path.deletingPathExtension().lastPathComponent)-\(UUID().uuidString.prefix(6))",
                    ext: finding.path.pathExtension.isEmpty ? "item" : finding.path.pathExtension
                )
                try FileManager.default.moveItem(at: finding.path, to: destination)
                manifest.append(
                    QuarantineEntry(
                        name: finding.path.lastPathComponent,
                        originalPath: finding.path.standardizedFileURL.path,
                        quarantinedPath: destination.path,
                        date: Date()
                    )
                )
                report.removedCount += 1
                report.removedPaths.append(finding.path.standardizedFileURL.path)
                AppLog.write("Quarantena: \(finding.path.path) -> \(destination.path)")
            } catch {
                report.failed.append((finding.path.path, error.localizedDescription))
            }
        }
        saveQuarantineManifest(manifest)
        return report
    }

    static func quarantineEntries() -> [QuarantineEntry] {
        var manifest = loadQuarantineManifest()
        let existing = manifest.filter { FileManager.default.fileExists(atPath: $0.quarantinedPath) }
        if existing.count != manifest.count {
            manifest = existing
            saveQuarantineManifest(manifest)
        }
        return existing.sorted { $0.date > $1.date }
    }

    @discardableResult
    static func restoreQuarantine(_ entry: QuarantineEntry) throws -> URL {
        let root = quarantineRoot()
        let quarantined = URL(fileURLWithPath: entry.quarantinedPath).standardizedFileURL
        guard SafetyPolicy.isWithin(quarantined, root: root),
              FileManager.default.fileExists(atPath: quarantined.path) else {
            throw RecoveryError.cannotRead(entry.quarantinedPath)
        }

        let original = URL(fileURLWithPath: entry.originalPath).standardizedFileURL
        let parent = original.deletingLastPathComponent()
        var destination = original
        let safeOriginal = !SafetyPolicy.isForbidden(original) && original.path != "/"
        if !safeOriginal || !FileManager.default.fileExists(atPath: parent.path)
            || FileManager.default.fileExists(atPath: original.path) {
            let downloads = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Downloads/CleanMyDevice-Restored", isDirectory: true)
            try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
            destination = FileTools.uniqueDestination(
                downloads,
                name: original.deletingPathExtension().lastPathComponent,
                ext: original.pathExtension.isEmpty ? "item" : original.pathExtension
            )
        }
        try FileManager.default.moveItem(at: quarantined, to: destination)
        var manifest = loadQuarantineManifest()
        manifest.removeAll { $0.quarantinedPath == entry.quarantinedPath }
        saveQuarantineManifest(manifest)
        AppLog.write("Ripristino quarantena: \(quarantined.path) -> \(destination.path)")
        return destination
    }

    static var quarantineManifestURL: URL {
        quarantineRoot().appendingPathComponent("manifest.json")
    }

    private static func loadQuarantineManifest() -> [QuarantineEntry] {
        guard let data = try? Data(contentsOf: quarantineManifestURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([QuarantineEntry].self, from: data)) ?? []
    }

    private static func saveQuarantineManifest(_ entries: [QuarantineEntry]) {
        do {
            try FileManager.default.createDirectory(at: quarantineRoot(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(entries)
            try data.write(to: quarantineManifestURL, options: .atomic)
        } catch {
            AppLog.write("Errore manifest quarantena: \(error.localizedDescription)")
        }
    }

    static func trashBackup(_ backup: IOSBackup) -> CleanReport {
        let item = ScanItem(
            url: backup.path,
            name: backup.deviceName,
            size: backup.size,
            category: "Backup iOS",
            detail: DateText.full(backup.lastBackup),
            risk: .review,
            selected: true,
            kind: .backup
        )
        return clean([item])
    }

    static func emptyTrash(progress: ((Double, String) -> Void)? = nil) -> CleanReport {
        let trash = SafetyPolicy.trash
        var report = CleanReport(removedCount: 0, freedBytes: 0, failed: [], permanent: true)
        let children: [URL]
        do {
            children = try FileManager.default.contentsOfDirectory(
                at: trash,
                includingPropertiesForKeys: [.fileSizeKey, .totalFileAllocatedSizeKey],
                options: []
            )
        } catch {
            report.failed.append((trash.path, error.localizedDescription))
            AppLog.write("Cestino non leggibile: \(error.localizedDescription)")
            return report
        }
        AppLog.write("Cestino: \(children.count) elementi da rimuovere")
        let items = children
            .filter { $0.lastPathComponent != ".DS_Store" }
            .map {
                ScanItem(
                    url: $0,
                    name: $0.lastPathComponent,
                    size: FileTools.size(of: $0),
                    category: "Cestino",
                    detail: "Eliminazione definitiva",
                    risk: .review,
                    selected: true,
                    kind: .trash,
                    permanent: true
                )
            }
        return clean(items, progress: progress)
    }

    static func quarantineRoot() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/CleanMyDevice/Quarantine", isDirectory: true)
    }
}
