import Foundation
import AppKit

enum CleanerService {
    static func clean(_ items: [ScanItem], progress: ((Double, String) -> Void)? = nil) -> CleanReport {
        let selected = items.filter { $0.selected && $0.isSelectable }
        let urls = FileTools.removeNestedDuplicates(selected.map(\.url))
        var report = CleanReport(removedCount: 0, freedBytes: 0, failed: [], permanent: selected.contains(where: \.permanent))
        let total = max(1, urls.count)

        for (index, url) in urls.enumerated() {
            progress?(Double(index) / Double(total), "Pulizia: \(url.lastPathComponent)")
            let matching = selected.first { $0.url.standardizedFileURL.path == url.standardizedFileURL.path }
            let size = matching?.size ?? FileTools.size(of: url)
            let isPermanent = matching?.permanent ?? false
            do {
                if isPermanent {
                    try SafetyPolicy.validatePermanentDelete(url)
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
        var items: [ScanItem] = [
            ScanItem(
                url: app.url,
                name: app.name,
                size: app.size,
                category: "Applicazioni",
                detail: app.bundleID,
                risk: .review,
                selected: true,
                kind: .application
            )
        ]
        if includeLeftovers {
            items.append(contentsOf: app.leftovers
                .filter { !isExcluded($0.url) }
                .map {
                    var item = $0
                    item.selected = true
                    return item
                })
        }
        let report = clean(items)
        AppLog.write("Disinstallazione \(app.name): \(report.removedCount) elementi")
        return report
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
