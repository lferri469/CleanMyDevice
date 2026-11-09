import Foundation
import AppKit
import UniformTypeIdentifiers

final class Backend {
    private struct OperationFailure {
        let id = UUID()
        let category: String
        let title: String
        let detail: String
        let path: String?
        let date = Date()
    }

    weak var bridge: WebBridge?

    private var isScanning = false
    private var isCleaning = false
    private var isPhoneBusy = false
    private var activeModule: ModuleKind?
    private var progress: Double = 0
    private var statusText = "Pronto"
    private var token = CancellationToken()
    private var lastScan: Date?
    private var lastReport: CleanReport?
    private var operationFailures: [OperationFailure] = []

    private var junk: JunkResult?
    private var largeFiles: [ScanItem] = []
    private var largeFilesMinSize: Int64 = 100_000_000
    private var largeFilesOlderThanDays = 0
    private var duplicates: [DuplicateGroup] = []
    private var apps: [AppInfo] = []
    private var privacyItems: [ScanItem] = []
    private var malware: MalwareResult?
    private var volumes: [VolumeInfo] = []
    private var diskUtilityDisks: [[String: Any]] = []
    private var diskUtilityBusy = false
    private var phone: PhoneSnapshot?
    private var recovery: RecoveryScanResult?
    private var recoveryTargets: [RecoveryTarget] = []
    private var recoveryTargetID: String?
    private var recoveryTargetsRefreshing = false
    private var fileSearchResults: [ScanItem] = []
    private var fileSearchRoot = FileManager.default.homeDirectoryForCurrentUser.path
    private var fileSearchName = ""
    private var fileSearchNameMatch = FileNameMatch.contains
    private var fileSearchType = FileTypeFilter.any
    private var fileSearchSize = FileSizeTarget.any
    private var fileSearchIncludeHidden = false
    private var fileSearchAsAdmin: Bool {
        get { UserDefaults.standard.bool(forKey: "cleanmydevice.fileSearchAsAdmin") }
        set { UserDefaults.standard.set(newValue, forKey: "cleanmydevice.fileSearchAsAdmin") }
    }
    private var fileSearchError: String?
    private var fileSearchHasSearched = false
    private var fileSearchScannedEntries = 0
    private var fileSearchUnreadableFolders = 0
    private var fileSearchTruncated = false
    private var recoverySource: URL?
    private var recoveryDestination: URL?
    private var recoveryDeep = false
    private var recoveryMode: RecoveryMode = .raw
    private var duplicateMinSize: Int64 = 1_000_000
    private var spaceLensTree: SpaceLensTree?
    private var spaceLensRoot = "/"
    private var spaceLensPath: String?
    private var launchItems: [LaunchItem] = []
    private var processes: [ProcessInfoRow] = []
    private var processMonitorRefreshing = false
    private var memory: MemoryStatus?
    private var runningTask: String?
    private var duplicateVolumes: Set<String>? = nil

    private var itemsByID: [String: ScanItem] = [:]
    private var appsByID: [String: AppInfo] = [:]
    private var threatsByID: [String: ThreatFinding] = [:]
    private var recoveryByID: [String: RecoveryCandidate] = [:]
    private var stateCount = 0
    private var appIconCache: [String: String] = [:]
    private let exclusions = ExclusionStore.shared
    private var lastPermissionState = false

    @MainActor
    private func publishDuplicatePreview(groupID: String, previews: [[String: Any]], total: Int) {
        bridge?.send(["type": "duplicate-preview", "groupID": groupID, "previews": previews, "total": total])
    }
    private var onboardingSeen: Bool {
        get { UserDefaults.standard.bool(forKey: "cleanmydevice.onboardingSeen") }
        set { UserDefaults.standard.set(newValue, forKey: "cleanmydevice.onboardingSeen") }
    }
    private var uiLanguagePreference: String {
        get {
            let value = UserDefaults.standard.string(forKey: "cleanmydevice.language") ?? "auto"
            return ["auto", "it", "en"].contains(value) ? value : "auto"
        }
        set { UserDefaults.standard.set(["auto", "it", "en"].contains(newValue) ? newValue : "auto", forKey: "cleanmydevice.language") }
    }

    init() {
        lastPermissionState = PermissionService.hasFullDiskAccess
        let fm = FileManager.default
        let safari = fm.fileExists(atPath: fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Safari/History.db").path)
        let mail = fm.fileExists(atPath: fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mail").path)
        AppLog.write("Permessi: FDA=\(lastPermissionState), Safari=\(safari), Mail=\(mail), Trash=\(PermissionService.canReadTrash)")
        volumes = DiskHealthService.volumes()
        recoveryTargets = RecoveryService.rawTargets()
        recoveryTargetID = recoveryTargets.first?.id
        if let savedTree = SpaceLensTree.loadLastScan() {
            spaceLensTree = savedTree
            spaceLensRoot = savedTree.root
            spaceLensPath = savedTree.root
            AppLog.write("Space Lens: ripristinata analisi del \(ISO8601DateFormatter().string(from: savedTree.scannedAt))")
        }
    }

    func refreshPermission(alwaysSend: Bool = false) {
        let current = PermissionService.hasFullDiskAccess
        let changed = current != lastPermissionState
        lastPermissionState = current
        if changed || alwaysSend {
            sendState()
        }
        if changed && current {
            sendToast("Accesso completo al disco rilevato", style: "success")
        }
    }

    /// Stato leggero per il pannello della barra menu. I valori di disco sono
    /// quelli già rilevati; memoria e processi vengono letti al momento.
    func menuBarStatus() -> [String: Any] {
        let memory = PerformanceService.memoryStatus()
        let busiestProcess = PerformanceService.topProcesses(limit: 8).max { $0.cpu < $1.cpu }
        let liveVolumes = DiskHealthService.refreshCapacity(volumes)
        let bootVolume = liveVolumes.first(where: \.isBoot)
        let externalVolumes = liveVolumes.filter { !$0.isInternal }.prefix(4).map { volume in
            [
                "name": volume.name,
                "mountPoint": volume.mountPoint,
                "free": NSNumber(value: volume.free),
                "total": NSNumber(value: volume.total),
                "readOnly": volume.isReadOnly
            ] as [String: Any]
        }
        let malwareState: [String: Any]
        if let malware {
            malwareState = [
                "checked": true,
                "findings": malware.findings.count,
                "scanned": malware.scannedCount,
                "summary": malware.findings.isEmpty
                    ? "Nessun elemento sospetto nell'ultimo controllo"
                    : "\(malware.findings.count) elementi da rivedere",
                "detail": "Controllo manuale · \(malware.scannedCount.formatted()) elementi esaminati"
            ]
        } else {
            malwareState = [
                "checked": false,
                "findings": 0,
                "scanned": 0,
                "summary": "Scansione non ancora eseguita",
                "detail": "Il controllo è manuale e non resta attivo in background"
            ]
        }
        return [
            "disk": bootVolume.map { volume in
                [
                    "name": volume.name,
                    "free": NSNumber(value: volume.free),
                    "total": NSNumber(value: volume.total),
                    "usedRatio": volume.usedRatio,
                    "health": volume.healthLabel
                ] as [String: Any]
            } ?? NSNull(),
            "memory": [
                "total": NSNumber(value: memory.total),
                "used": NSNumber(value: memory.used),
                "compressed": NSNumber(value: memory.compressed),
                "swap": NSNumber(value: memory.swapUsed),
                "pressure": memory.pressure
            ],
            "cpu": busiestProcess.map { [
                "name": $0.name,
                "usage": $0.cpu
            ] as [String: Any] } ?? NSNull(),
            "externalVolumes": externalVolumes,
            "malware": malwareState,
            "permission": PermissionService.hasFullDiskAccess,
            "diagnosticCount": diagnosticsJSON().count,
            "scanning": isScanning,
            "progress": progress,
            "scanStatus": statusText,
            "lastScan": lastScan.map { ISO8601DateFormatter().string(from: $0) } ?? NSNull(),
            "language": uiLanguagePreference,
            "systemLanguage": Locale.preferredLanguages.first ?? Locale.current.identifier,
            "version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.2"
        ]
    }

    func refreshMenuBarVolumes() {
        refreshVolumes(announce: false)
    }

    // MARK: - Bridge

    func handle(command: String, payload: [String: Any]) {
        switch command {
        case "ready":
            AppLog.write("Web UI ready")
            sendState()
        case "js-error":
            let message = payload["message"] as? String ?? "errore sconosciuto"
            let source = payload["source"] as? String ?? ""
            let line = payload["line"] as? Int ?? 0
            AppLog.write("JS ERROR: \(message) @ \(source):\(line)")
            recordFailure(category: "Interfaccia", title: "Errore dell’interfaccia", detail: message, path: source.isEmpty ? nil : "\(source):\(line)")
            if let stack = payload["stack"] as? String, !stack.isEmpty {
                AppLog.write("JS STACK: \(stack)")
            }
        case "scan":
            guard let raw = payload["module"] as? String, let module = ModuleKind(rawValue: raw) else { return }
            scan(module)
        case "set-language":
            uiLanguagePreference = payload["language"] as? String ?? "auto"
            (NSApp.delegate as? AppDelegate)?.refreshMenuLanguage()
            sendState()
        case "pick-file-search-root":
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.allowsMultipleSelection = false
            panel.directoryURL = URL(fileURLWithPath: fileSearchRoot, isDirectory: true)
            panel.title = "Scegli dove cercare i file"
            panel.prompt = "Scegli cartella"
            if panel.runModal() == .OK, let url = panel.url {
                fileSearchRoot = url.standardizedFileURL.path
                fileSearchResults = []
                fileSearchHasSearched = false
                fileSearchError = nil
                sendState()
            }
        case "search-files":
            guard !isScanning, !isCleaning else { sendToast("Attendi la fine dell’operazione in corso", style: "warning"); return }
            if let raw = payload["root"] as? String, !raw.isEmpty { fileSearchRoot = URL(fileURLWithPath: raw).standardizedFileURL.path }
            fileSearchName = payload["name"] as? String ?? ""
            fileSearchNameMatch = FileNameMatch(rawValue: payload["nameMatch"] as? String ?? "contains") ?? .contains
            fileSearchType = FileTypeFilter(rawValue: payload["fileType"] as? String ?? "any") ?? .any
            fileSearchSize = FileSizeTarget(rawValue: payload["sizeTarget"] as? String ?? "any") ?? .any
            fileSearchIncludeHidden = payload["includeHidden"] as? Bool ?? false
            fileSearchAsAdmin = payload["asAdmin"] as? Bool ?? false
            let hasFilter = !fileSearchName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || fileSearchType != .any || fileSearchSize != .any || fileSearchIncludeHidden || fileSearchAsAdmin
            guard hasFilter else {
                sendToast("Inserisci un nome o scegli almeno un filtro prima di cercare", style: "info")
                return
            }
            fileSearchHasSearched = true
            fileSearchResults = []
            fileSearchError = nil
            scan(.fileSearch)
        case "cancel":
            cancelScan()
        case "clean":
            guard let scope = payload["scope"] as? String, let ids = payload["ids"] as? [String] else { return }
            let mode = CleanMode(rawValue: payload["mode"] as? String ?? "") ?? .trash
            clean(scope: scope, ids: ids, mode: mode)
        case "uninstall":
            guard let id = payload["appID"] as? String else { return }
            uninstall(appID: id, includeLeftovers: payload["includeLeftovers"] as? Bool ?? true)
        case "quarantine":
            guard let ids = payload["ids"] as? [String] else { return }
            quarantine(ids: ids)
        case "phone-refresh":
            refreshPhone(announce: true)
        case "phone-backup":
            guard let id = payload["deviceID"] as? String else { return }
            backupAndroid(deviceID: id)
        case "phone-trim":
            guard let id = payload["deviceID"] as? String else { return }
            trimAndroid(deviceID: id)
        case "backup-delete":
            guard let path = payload["path"] as? String else { return }
            deleteBackup(path: path)
        case "empty-trash":
            emptyTrash()
        case "pick-recovery-source":
            pickRecoverySource(kind: payload["kind"] as? String ?? "folder")
        case "pick-recovery-destination":
            pickRecoveryDestination()
        case "refresh-recovery-targets":
            refreshRecoveryTargets()
        case "set-recovery-target":
            guard let device = payload["device"] as? String,
                  recoveryTargets.contains(where: { $0.id == device }) else { return }
            recoveryTargetID = device
            recovery = nil
            recoveryByID.removeAll()
            sendState()
        case "set-recovery-depth":
            recoveryDeep = payload["deep"] as? Bool ?? false
            sendState()
        case "spacelens-root":
            if let path = payload["path"] as? String {
                spaceLensRoot = path
                spaceLensTree = nil
                spaceLensPath = nil
                scan(.spaceLens)
            }
        case "spacelens-pick":
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.title = "Scegli la cartella o il disco da analizzare"
            if panel.runModal() == .OK, let url = panel.url {
                spaceLensRoot = url.path
                spaceLensTree = nil
                spaceLensPath = nil
                scan(.spaceLens)
            }
        case "spacelens-open":
            if let path = payload["path"] as? String, spaceLensTree != nil {
                spaceLensPath = path
                sendState()
            }
        case "open-url":
            if let raw = payload["url"] as? String, let url = URL(string: raw),
               ["x-apple.systempreferences"].contains(url.scheme ?? "") {
                NSWorkspace.shared.open(url)
            }
        case "perf-refresh":
            refreshProcesses()
        case "process-monitor-refresh":
            refreshProcessMonitor()
        case "process-monitor-terminate":
            guard let pid = (payload["pid"] as? NSNumber)?.int32Value,
                  let expectedPath = payload["path"] as? String else { return }
            let (ok, message) = PerformanceService.terminateProcess(pid: pid, expectedPath: expectedPath)
            if !ok {
                recordFailure(category: "Monitor processi", title: "Processo non terminato", detail: message, path: expectedPath)
            }
            sendToast(message, style: ok ? "success" : "warning")
            refreshProcessMonitor()
        case "perf-toggle":
            guard let id = payload["id"] as? String, let item = launchItems.first(where: { $0.id.uuidString == id }) else { return }
            let enable = payload["enabled"] as? Bool ?? false
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let (ok, message) = PerformanceService.setEnabled(item, enabled: enable)
                DispatchQueue.main.async {
                    self?.launchItems = PerformanceService.launchItems()
                    if !ok { self?.recordFailure(category: "Operazioni", title: "Elemento di avvio non modificato", detail: message, path: item.plistPath) }
                    self?.sendState()
                    self?.sendToast(message, style: ok ? "success" : "warning")
                }
            }
        case "perf-trash":
            guard let id = payload["id"] as? String, let item = launchItems.first(where: { $0.id.uuidString == id }) else { return }
            guard item.isUserScope else {
                sendToast("Gli elementi per tutti gli utenti si possono solo disattivare (richiede password)", style: "info")
                return
            }
            let (disabled, disableMessage) = PerformanceService.setEnabled(item, enabled: false)
            if !disabled { recordFailure(category: "Operazioni", title: "Elemento di avvio non disattivato", detail: disableMessage, path: item.plistPath) }
            let report = CleanerService.clean([ScanItem(url: URL(fileURLWithPath: item.plistPath), name: item.label, size: FileTools.size(of: URL(fileURLWithPath: item.plistPath)), category: "Avvio", detail: "Agente di avvio", risk: .review, selected: true, kind: .file)])
            report.failed.forEach { recordFailure(category: "Operazioni", title: "Elemento di avvio non rimosso", detail: $0.1, path: $0.0) }
            launchItems = PerformanceService.launchItems()
            sendState()
            sendToast(report.failed.isEmpty ? "\(item.label) spostato nel Cestino" : "Impossibile rimuovere \(item.label)", style: report.failed.isEmpty ? "success" : "warning")
        case "perf-quit":
            guard let pid = (payload["pid"] as? NSNumber)?.int32Value else { return }
            let ok = PerformanceService.quitApp(pid: pid)
            sendToast(ok ? "Richiesta di chiusura inviata" : "Si possono chiudere solo le app", style: ok ? "success" : "info")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.refreshProcesses() }
        case "perf-task":
            guard let id = payload["id"] as? String, runningTask == nil else { return }
            runningTask = id
            sendState()
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let (ok, message) = PerformanceService.run(task: id)
                DispatchQueue.main.async {
                    self?.runningTask = nil
                    if !ok { self?.recordFailure(category: "Operazioni", title: "Manutenzione non completata", detail: message) }
                    self?.sendState()
                    self?.sendToast(message, style: ok ? "success" : "info")
                }
            }
        case "set-duplicate-options":
            if let size = payload["minSize"] as? NSNumber { duplicateMinSize = size.int64Value }
            if let list = payload["volumes"] as? [String] {
                duplicateVolumes = list.isEmpty ? nil : Set(list)
            }
            sendState()
        case "set-large-options":
            guard !isScanning, !isCleaning else { sendToast("Attendi la fine dell’operazione in corso", style: "warning"); return }
            if let size = payload["minSizeMB"] as? NSNumber {
                let megabytes = min(5_000, max(50, size.int64Value))
                largeFilesMinSize = megabytes * 1_000_000
            }
            if let days = payload["olderThanDays"] as? NSNumber {
                let value = days.intValue
                largeFilesOlderThanDays = [0, 180, 365].contains(value) ? value : 0
            }
            largeFiles = []
            scanLargeFiles()
        case "set-recovery-mode":
            recoveryMode = RecoveryMode(rawValue: payload["mode"] as? String ?? "trash") ?? .trash
            recovery = nil
            recoveryByID.removeAll()
            sendState()
        case "recovery-scan":
            scanRecovery(deep: payload["deep"] as? Bool ?? recoveryDeep)
        case "recovery-restore-original":
            recover(ids: payload["ids"] as? [String] ?? [], toOriginal: true)
        case "recovery-recover":
            guard let ids = payload["ids"] as? [String] else { return }
            recover(ids: ids)
        case "duplicate-preview":
            guard let rawID = payload["groupID"] as? String,
                  let id = UUID(uuidString: rawID),
                  let group = duplicates.first(where: { $0.id == id }) else { return }
            let files = Array(group.files.prefix(4))
            Task.detached(priority: .utility) { [weak self] in
                var previews: [[String: Any]] = []
                for url in files {
                    var row: [String: Any] = [
                        "path": url.path,
                        "name": url.lastPathComponent
                    ]
                    if let dataURL = await PreviewThumbnailService.dataURL(for: url.path) {
                        row["dataURL"] = dataURL
                    } else {
                        row["dataURL"] = NSNull()
                    }
                    previews.append(row)
                }
                await self?.publishDuplicatePreview(groupID: rawID, previews: previews, total: group.files.count)
            }
        case "reveal":
            guard let path = payload["path"] as? String else { return }
            FileTools.revealInFinder(URL(fileURLWithPath: path))
        case "open-fda":
            PermissionService.openFullDiskAccessSettings()
        case "relaunch":
            relaunch()
        case "open-quarantine":
            openQuarantine()
        case "open-log":
            NSWorkspace.shared.open(AppLog.fileURL)
        case "open-disk-utility":
            DiskHealthService.openDiskUtility()
        case "disk-utility-refresh":
            refreshDiskUtilityDisks()
        case "disk-utility-format":
            guard let device = payload["device"] as? String,
                  let identity = payload["identity"] as? String,
                  let filesystem = payload["filesystem"] as? String,
                  let name = payload["name"] as? String,
                  let scheme = payload["scheme"] as? String else { return }
            runDiskUtilityOperation {
                DiskUtilityService.formatDisk(device: device, identity: identity, filesystem: filesystem, name: name, scheme: scheme)
            }
        case "disk-utility-partition":
            guard let device = payload["device"] as? String,
                  let identity = payload["identity"] as? String,
                  let scheme = payload["scheme"] as? String,
                  let rawPartitions = payload["partitions"] as? [[String: Any]] else { return }
            let partitions = rawPartitions.map { row in
                row.reduce(into: [String: String]()) { result, item in
                    if let value = item.value as? String { result[item.key] = value }
                }
            }
            runDiskUtilityOperation {
                DiskUtilityService.partitionDisk(device: device, identity: identity, scheme: scheme, partitions: partitions)
            }
        case "permission-check":
            refreshPermission()
        case "onboarding-complete":
            onboardingSeen = true
            sendState()
        case "add-exclusion":
            addExclusion()
        case "remove-exclusion":
            if let path = payload["path"] as? String {
                exclusions.remove(path)
                applyExclusionsToCurrentState()
                sendState()
                sendToast("Esclusione rimossa. Riavvia una scansione per rivedere gli elementi.", style: "info")
            }
        case "clear-exclusions":
            exclusions.clear()
            sendState()
            sendToast("Esclusioni azzerate. Riavvia una scansione per rivedere gli elementi.", style: "info")
        case "restore-quarantine":
            if let path = payload["path"] as? String {
                restoreQuarantine(path)
            }
        case "refresh-volumes":
            refreshVolumes(announce: true)
        default:
            break
        }
    }

    private func sendState() {
        guard let bridge else { return }
        stateCount += 1
        if stateCount <= 3 {
            AppLog.write("Stato UI #\(stateCount): volumi=\(volumes.count), junk=\(junk?.itemCount ?? 0), perm=\(PermissionService.hasFullDiskAccess)")
        }
        bridge.send(["type": "state", "data": snapshot()])
    }

    private func sendProgress(_ value: Double, _ text: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.progress = min(1, max(0, value))
            self.statusText = text
            self.bridge?.send(["type": "progress", "progress": self.progress, "status": text])
        }
    }

    private func sendToast(_ text: String, style: String = "info") {
        bridge?.send(["type": "toast", "text": text, "style": style])
    }

    // MARK: - Snapshot

    private func relaunch() {
        let path = Bundle.main.bundleURL.path
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "sleep 1.2; /usr/bin/open \"\(path)\""]
        try? process.run()
        NSApp.terminate(nil)
    }

    private func addExclusion() {
        let panel = NSOpenPanel()
        panel.title = "Scegli una cartella da non toccare mai"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if exclusions.add(url) {
            applyExclusionsToCurrentState()
            sendState()
            sendToast("Esclusione aggiunta: \(url.lastPathComponent)", style: "success")
        } else {
            sendToast("Cartella già esclusa o non valida", style: "info")
        }
    }

    private func restoreQuarantine(_ path: String) {
        guard let entry = CleanerService.quarantineEntries().first(where: { $0.quarantinedPath == path }) else {
            sendToast("Elemento di quarantena non trovato", style: "warning")
            return
        }
        do {
            let destination = try CleanerService.restoreQuarantine(entry)
            sendState()
            sendToast("Ripristinato in \(destination.lastPathComponent)", style: "success")
        } catch {
            recordFailure(category: "Operazioni", title: "Ripristino quarantena non riuscito", detail: error.localizedDescription, path: entry.originalPath)
            sendToast("Ripristino non riuscito: \(error.localizedDescription)", style: "error")
            sendState()
        }
    }

    private func applyExclusionsToCurrentState() {
        if let current = junk { junk = filterJunk(current) }
        largeFiles = exclusions.filter(largeFiles)
        privacyItems = exclusions.filter(privacyItems)
        duplicates = filterDuplicates(duplicates)
        rebuildRegistry()
    }

    private func filterJunk(_ result: JunkResult) -> JunkResult {
        var filtered = result
        for index in filtered.groups.indices {
            filtered.groups[index].items.removeAll { exclusions.isExcluded($0.url) }
        }
        filtered.groups.removeAll { $0.items.isEmpty }
        return filtered
    }

    private func filterDuplicates(_ groups: [DuplicateGroup]) -> [DuplicateGroup] {
        groups.compactMap { group in
            var copy = group
            copy.files.removeAll { exclusions.isExcluded($0) }
            guard copy.files.count > 1 else { return nil }
            if !copy.files.contains(copy.keepURL), let first = copy.files.first {
                copy.keepURL = first
            }
            copy.selectedFiles = copy.selectedFiles.filter { copy.files.contains($0) }
            return copy
        }
    }

    private func quarantineJSON(_ entry: QuarantineEntry) -> [String: Any] {
        [
            "name": entry.name,
            "originalPath": entry.originalPath,
            "quarantinedPath": entry.quarantinedPath,
            "date": ISO8601DateFormatter().string(from: entry.date),
            "size": NSNumber(value: FileTools.size(of: URL(fileURLWithPath: entry.quarantinedPath)))
        ]
    }

    private func snapshot() -> [String: Any] {
        var dict: [String: Any] = [
            "permission": PermissionService.hasFullDiskAccess,
            "onboardingSeen": onboardingSeen,
            "exclusions": exclusions.paths,
            "quarantine": CleanerService.quarantineEntries().map(quarantineJSON),
            "userName": NSFullUserName(),
            "currentUID": NSNumber(value: getuid()),
            "scanning": isScanning,
            "cleaning": isCleaning,
            "phoneBusy": isPhoneBusy,
            "activeModule": orNull(activeModule?.rawValue),
            "progress": progress,
            "status": statusText,
            "logPath": AppLog.fileURL.path,
            "diagnostics": diagnosticsJSON(),
            "quarantinePath": CleanerService.quarantineRoot().path,
            "recoverySource": orNull(recoverySource?.path),
            "recoveryDestination": orNull(recoveryDestination?.path),
            "recoveryDeep": recoveryDeep,
            "recoveryMode": recoveryMode.rawValue,
            "recoveryTargets": recoveryTargets.map(recoveryTargetJSON),
            "recoveryTarget": orNull(recoveryTargetID),
            "recoveryTargetsRefreshing": recoveryTargetsRefreshing,
            "language": uiLanguagePreference,
            "systemLanguage": Locale.preferredLanguages.first ?? Locale.current.identifier,
            "fileSearchRoot": fileSearchRoot,
            "fileSearchSettings": [
                "name": fileSearchName,
                "nameMatch": fileSearchNameMatch.rawValue,
                "fileType": fileSearchType.rawValue,
                "sizeTarget": fileSearchSize.rawValue,
                "includeHidden": fileSearchIncludeHidden,
                "asAdmin": fileSearchAsAdmin
            ],
            "fileSearchHasSearched": fileSearchHasSearched,
            "fileSearchAsAdmin": fileSearchAsAdmin,
            "fileSearchError": orNull(fileSearchError),
            "fileSearchResults": fileSearchResults.map(itemJSON),
            "fileSearchScannedEntries": fileSearchScannedEntries,
            "fileSearchUnreadableFolders": fileSearchUnreadableFolders,
            "fileSearchTruncated": fileSearchTruncated,
            "duplicateMinSize": NSNumber(value: duplicateMinSize),
            "largeMinSize": NSNumber(value: largeFilesMinSize),
            "largeOlderThanDays": largeFilesOlderThanDays,
            "spaceLens": orNull(spaceLensJSON()),
            "spaceLensRoot": spaceLensRoot,
            "homePath": FileManager.default.homeDirectoryForCurrentUser.path,
            "performance": performanceJSON(),
            "duplicateVolumes": duplicateVolumes.map { Array($0) } ?? NSNull(),
            "lastScan": orNull(lastScan.map { ISO8601DateFormatter().string(from: $0) }),
            "lastReport": orNull(lastReport.map(reportJSON)),
            "volumes": volumes.map(volumeJSON),
            "diskUtilityDisks": diskUtilityDisks,
            "diskUtilityBusy": diskUtilityBusy,
            "junk": orNull(junk.map(junkJSON)),
            "large": largeFiles.map { item -> [String: Any] in
                var json = itemJSON(item)
                json["advice"] = FileAdvisor.assess(path: item.url.path).json
                return json
            },
            "duplicates": duplicates.map(duplicateJSON),
            "apps": apps.map(appJSON),
            "privacy": privacyItems.map(itemJSON),
            "malware": orNull(malware.map(malwareJSON)),
            "phone": orNull(phone.map(phoneJSON)),
            "recovery": orNull(recovery.map(recoveryJSON))
        ]
        dict["version"] = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        return dict
    }

    private func orNull<T>(_ value: T?) -> Any {
        guard let value else { return NSNull() }
        return value
    }

    private func recordFailure(category: String, title: String, detail: String, path: String? = nil) {
        guard !detail.isEmpty else { return }
        operationFailures.append(OperationFailure(category: category, title: title, detail: detail, path: path))
        if operationFailures.count > 100 { operationFailures.removeFirst(operationFailures.count - 100) }
        AppLog.write("Centro errori [\(category)] \(title): \(detail)\(path.map { " · \($0)" } ?? "")")
    }

    private func diagnosticsJSON() -> [[String: Any]] {
        var rows: [[String: Any]] = []
        var seen = Set<String>()
        func add(_ category: String, _ title: String, _ detail: String, path: String? = nil, date: Date = Date(), action: String? = nil) {
            let key = [category, title, detail, path ?? ""].joined(separator: "\u{1f}")
            guard seen.insert(key).inserted else { return }
            var row: [String: Any] = [
                "id": UUID().uuidString,
                "category": category,
                "title": title,
                "detail": detail,
                "date": ISO8601DateFormatter().string(from: date)
            ]
            if let path { row["path"] = path }
            if let action { row["action"] = action }
            rows.append(row)
        }

        if !PermissionService.hasFullDiskAccess {
            add("Permessi", "Accesso completo al disco mancante", "Alcune cartelle protette da macOS non sono leggibili.", action: "open-fda")
        }
        if !PermissionService.canReadTrash {
            add("Permessi", "Cestino non leggibile direttamente", "Svuota il Cestino può usare Finder come alternativa.", action: PermissionService.hasFullDiskAccess ? nil : "open-fda")
        }
        if let tree = spaceLensTree {
            for path in tree.unreadable {
                add("Cartelle non leggibili", "Cartella non accessibile", "Space Lens non ha potuto leggere il contenuto di questa cartella.", path: path)
            }
        }
        for error in junk?.errors ?? [] {
            add("Scansione", "Problema durante System Junk", error)
        }
        for error in malware?.errors ?? [] {
            add("Scansione", "Problema durante il controllo malware", error)
        }
        for error in recovery?.errors ?? [] {
            add("Scansione", "Problema durante il recupero file", error)
        }
        for failure in operationFailures {
            add(failure.category, failure.title, failure.detail, path: failure.path, date: failure.date)
        }
        return rows.sorted { ($0["date"] as? String ?? "") > ($1["date"] as? String ?? "") }
    }

    private func reportJSON(_ report: CleanReport) -> [String: Any] {
        [
            "removed": report.removedCount,
            "freed": NSNumber(value: report.freedBytes),
            "failed": report.failed.count,
            "permanent": report.permanent,
            "summary": report.summary
        ]
    }

    private func itemJSON(_ item: ScanItem) -> [String: Any] {
        [
            "id": item.id.uuidString,
            "name": item.name,
            "path": item.url.path,
            "size": NSNumber(value: item.size),
            "category": item.category,
            "detail": item.detail,
            "risk": item.risk.label,
            "riskLevel": item.risk.rawValue,
            "kind": item.kind.rawValue,
            "permanent": item.permanent,
            "lastOpened": orNull(item.lastOpened.map { ISO8601DateFormatter().string(from: $0) }),
            "selectable": item.isSelectable,
            "selected": item.selected
        ]
    }

    private func junkJSON(_ result: JunkResult) -> [String: Any] {
        [
            "total": NSNumber(value: result.totalSize),
            "itemCount": result.itemCount,
            "safeSize": NSNumber(value: result.safeSize),
            "groups": result.groups.map { group -> [String: Any] in
                [
                    "id": group.id,
                    "title": group.title,
                    "symbol": group.symbol,
                    "accent": group.accentKey,
                    "explanation": group.explanation,
                    "total": NSNumber(value: group.totalSize),
                    "items": group.items.map(itemJSON)
                ]
            }
        ]
    }

    private func duplicateJSON(_ group: DuplicateGroup) -> [String: Any] {
        [
            "id": group.id.uuidString,
            "hash": group.hash,
            "size": NSNumber(value: group.size),
            "wasted": NSNumber(value: group.wastedBytes),
            "keep": group.keepURL.path,
            "category": FileCategory.of(extension: group.keepURL.pathExtension).rawValue,
            "files": group.files.map { url in
                [
                    "path": url.path,
                    "name": url.lastPathComponent,
                    "size": NSNumber(value: group.size),
                    "volume": Self.volumeName(for: url.path),
                    "advice": FileAdvisor.assess(path: url.path, isDuplicateCopy: url != group.keepURL).json
                ]
            }
        ]
    }

    static func volumeName(for path: String) -> String {
        guard path.hasPrefix("/Volumes/") else { return "Macintosh HD" }
        return path.dropFirst("/Volumes/".count).split(separator: "/").first.map(String.init) ?? "Macintosh HD"
    }

    private func appJSON(_ app: AppInfo) -> [String: Any] {
        [
            "id": app.id.uuidString,
            "name": app.name,
            "bundleID": app.bundleID,
            "version": app.version,
            "path": app.url.path,
            "size": NSNumber(value: app.size),
            "lastUsed": app.lastUsed.map { ISO8601DateFormatter().string(from: $0) } ?? NSNull(),
            "isSystem": app.isSystem,
            "icon": appIconDataURL(app) ?? NSNull(),
            "leftovers": app.leftovers.map(itemJSON),
            "leftoversSize": NSNumber(value: app.leftoversSize)
        ]
    }

    private func appIconDataURL(_ app: AppInfo) -> String? {
        if let cached = appIconCache[app.id.uuidString] { return cached }
        let image = NSWorkspace.shared.icon(forFile: app.url.path)
        let size = NSSize(width: 64, height: 64)
        let resized = NSImage(size: size)
        resized.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(origin: .zero, size: size), from: .zero, operation: .sourceOver, fraction: 1)
        resized.unlockFocus()
        guard let tiff = resized.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return nil }
        let encoded = "data:image/png;base64," + png.base64EncodedString()
        appIconCache[app.id.uuidString] = encoded
        return encoded
    }

    private func malwareJSON(_ result: MalwareResult) -> [String: Any] {
        [
            "scanned": result.scannedCount,
            "duration": result.duration,
            "findings": result.findings.map { finding -> [String: Any] in
                [
                    "id": finding.id.uuidString,
                    "name": finding.name,
                    "path": finding.path.path,
                    "reason": finding.reason,
                    "severity": finding.severity.label,
                    "severityLevel": finding.severity.rawValue,
                    "canQuarantine": finding.canQuarantine
                ]
            }
        ]
    }

    private func volumeJSON(_ volume: VolumeInfo) -> [String: Any] {
        [
            "id": volume.id,
            "name": volume.name,
            "mountPoint": volume.mountPoint,
            "device": volume.device,
            "fileSystem": volume.fileSystem,
            "busProtocol": volume.busProtocol,
            "total": NSNumber(value: volume.total),
            "free": NSNumber(value: volume.free),
            "used": NSNumber(value: volume.used),
            "purgeable": NSNumber(value: volume.purgeable),
            "smartStatus": volume.smartStatus,
            "fileVault": volume.fileVault,
            "solidState": volume.solidState,
            "isInternal": volume.isInternal,
            "isBoot": volume.isBoot,
            "isReadOnly": volume.isReadOnly,
            "healthScore": volume.healthScore,
            "healthLabel": volume.healthLabel,
            "usedRatio": volume.usedRatio
        ]
    }

    private func phoneJSON(_ snapshot: PhoneSnapshot) -> [String: Any] {
        [
            "adb": snapshot.adbAvailable,
            "libimobiledevice": snapshot.libimobiledeviceAvailable,
            "notes": snapshot.notes,
            "devices": snapshot.devices.map { device -> [String: Any] in
                [
                    "id": device.id,
                    "platform": device.platform.rawValue,
                    "name": device.name,
                    "model": device.model,
                    "osVersion": device.osVersion,
                    "serial": device.serial,
                    "connection": device.connection.rawValue,
                    "connectionLabel": device.connection.label,
                    "storageTotal": NSNumber(value: device.storageTotal),
                    "storageFree": NSNumber(value: device.storageFree),
                    "storageUsed": NSNumber(value: device.storageUsed),
                    "usedRatio": device.usedRatio,
                    "note": device.note,
                    "folders": device.folders.map { folder in
                        ["name": folder.name, "path": folder.path, "size": NSNumber(value: folder.size)]
                    }
                ]
            },
            "backups": snapshot.backups.map { backup -> [String: Any] in
                [
                    "id": backup.id,
                    "path": backup.path.path,
                    "deviceName": backup.deviceName,
                    "productType": backup.productType,
                    "osVersion": backup.osVersion,
                    "lastBackup": backup.lastBackup.map { ISO8601DateFormatter().string(from: $0) } ?? NSNull(),
                    "size": NSNumber(value: backup.size)
                ]
            }
        ]
    }

    private func spaceLensJSON() -> [String: Any]? {
        guard let tree = spaceLensTree else { return nil }
        let path = spaceLensPath ?? tree.root
        var crumbs: [[String: Any]] = []
        var current = path
        while true {
            let name = current == "/" ? "Macintosh HD" : (current == FileManager.default.homeDirectoryForCurrentUser.path ? "Inizio" : (current as NSString).lastPathComponent)
            crumbs.insert(["name": name, "path": current], at: 0)
            if current == tree.root || current.count <= tree.root.count { break }
            current = (current as NSString).deletingLastPathComponent
        }
        let items = tree.items(in: path, limit: 40).map { node -> [String: Any] in
            let isRest = node.path.hasSuffix("/…")
            var json: [String: Any] = [
                "path": node.path,
                "name": node.name,
                "size": NSNumber(value: node.size),
                "isDir": node.isDirectory && !node.isPackage,
                "isPackage": node.isPackage,
                "count": node.fileCount,
                "isRest": isRest
            ]
            if !isRest {
                let advice = node.isDirectory && !node.isPackage
                    ? FileAdvisor.assessFolder(path: node.path)
                    : FileAdvisor.assess(path: node.path)
                json["advice"] = advice.json
            }
            return json
        }
        return [
            "root": tree.root,
            "path": path,
            "size": NSNumber(value: tree.size(of: path)),
            "rootSize": NSNumber(value: tree.size(of: tree.root)),
            "files": tree.totalFiles,
            "unreadable": tree.unreadable.count,
            "scannedAt": ISO8601DateFormatter().string(from: tree.scannedAt),
            "crumbs": crumbs,
            "items": items
        ]
    }

    private func performanceJSON() -> [String: Any] {
        [
            "items": launchItems.map { item -> [String: Any] in
                [
                    "id": item.id.uuidString,
                    "label": item.label,
                    "plist": item.plistPath,
                    "program": item.program ?? NSNull(),
                    "scope": item.scope,
                    "isUser": item.isUserScope,
                    "runAtLoad": item.runAtLoad,
                    "keepAlive": item.keepAlive,
                    "loaded": item.loaded,
                    "disabled": item.disabled,
                    "programExists": item.programExists,
                    "vendor": item.vendor,
                    "advice": item.advice.json
                ]
            },
            "processes": processes.map { p -> [String: Any] in
                ["pid": NSNumber(value: p.pid), "name": p.name, "cpu": p.cpu, "memory": NSNumber(value: p.memory), "isApp": p.isApp]
            },
            "memory": memory.map { m -> [String: Any] in
                ["total": NSNumber(value: m.total), "used": NSNumber(value: m.used), "compressed": NSNumber(value: m.compressed),
                 "swap": NSNumber(value: m.swapUsed), "pressure": m.pressure]
            } ?? NSNull(),
            "tasks": PerformanceService.tasks.map { ["id": $0.id, "title": $0.title, "detail": $0.detail, "admin": $0.needsAdmin] },
            "runningTask": orNull(runningTask)
        ]
    }

    private func scanSpaceLens() {
        beginScan(.spaceLens, status: "Misuro le cartelle")
        let token = self.token
        let root = spaceLensRoot
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let tree = SpaceLensTree(root: root)
            tree.build(progress: { p, s in self.sendProgress(p, s) }, isCancelled: { token.isCancelled })
            if token.isCancelled { self.cancelOnMain(); return }
            var snapshotSaved = true
            do {
                try tree.saveLastScan()
            } catch {
                snapshotSaved = false
                AppLog.write("Space Lens: impossibile salvare l'ultima analisi: \(error.localizedDescription)")
            }
            DispatchQueue.main.async {
                self.spaceLensTree = tree
                self.spaceLensPath = root
                AppLog.write("Space Lens: \(root) \(tree.totalFiles) file, \(ByteFormatter.compact(tree.size(of: root)))")
                if !snapshotSaved {
                    self.recordFailure(category: "Archiviazione", title: "Ultima analisi Space Lens non salvata", detail: "La mappa è disponibile fino alla chiusura dell'app, ma non potrà essere riaperta al prossimo avvio.")
                }
                self.finishScan("\(ByteFormatter.compact(tree.size(of: root))) in \(tree.totalFiles.formatted()) file")
            }
        }
    }

    private func scanPerformance() {
        beginScan(.performance, status: "Analizzo avvio e memoria")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let items = PerformanceService.launchItems()
            let procs = PerformanceService.topProcesses()
            let mem = PerformanceService.memoryStatus()
            DispatchQueue.main.async {
                guard let self else { return }
                self.launchItems = items
                self.processes = procs
                self.memory = mem
                let orphans = items.filter { !$0.programExists }.count
                self.finishScan(orphans > 0 ? "\(items.count) elementi di avvio, \(orphans) orfani" : "\(items.count) elementi di avvio")
            }
        }
    }

    private func refreshProcesses() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let procs = PerformanceService.topProcesses()
            let mem = PerformanceService.memoryStatus()
            DispatchQueue.main.async {
                self?.processes = procs
                self?.memory = mem
                self?.sendState()
            }
        }
    }

    private func refreshProcessMonitor() {
        guard !processMonitorRefreshing else { return }
        processMonitorRefreshing = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let rows = PerformanceService.allProcesses()
            let payload: [[String: Any]] = rows.map { process in
                [
                    "pid": NSNumber(value: process.pid),
                    "parentPID": NSNumber(value: process.parentPID),
                    "uid": NSNumber(value: process.uid),
                    "user": process.user,
                    "name": process.name,
                    "path": process.executablePath,
                    "cpu": process.cpuPercent,
                    "memoryPercent": process.memoryPercent,
                    "residentMemory": NSNumber(value: process.residentMemory),
                    "virtualMemory": NSNumber(value: process.virtualMemory),
                    "state": process.state,
                    "elapsed": process.elapsed,
                    "isApp": process.isApp,
                    "bundleID": process.bundleID ?? NSNull(),
                    "canTerminate": process.canTerminate,
                    "protectionReason": process.protectionReason ?? NSNull()
                ]
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.processMonitorRefreshing = false
                self.bridge?.send([
                    "type": "process-monitor-data",
                    "rows": payload,
                    "updatedAt": ISO8601DateFormatter().string(from: Date())
                ])
            }
        }
    }

    private func recoveryJSON(_ result: RecoveryScanResult) -> [String: Any] {
        let iso = ISO8601DateFormatter()
        return [
            "source": result.source.path,
            "mode": result.mode,
            "isImage": result.isImage,
            "scannedBytes": NSNumber(value: result.scannedBytes),
            "duration": result.duration,
            "errors": result.errors,
            "candidates": result.candidates.map { candidate -> [String: Any] in
                [
                    "id": candidate.id.uuidString,
                    "name": candidate.displayName,
                    "ext": candidate.fileExtension.lowercased(),
                    "category": candidate.category.rawValue,
                    "categoryTitle": candidate.category.title,
                    "origin": candidate.origin.rawValue,
                    "originTitle": candidate.origin.title,
                    "date": candidate.date.map { iso.string(from: $0) } ?? NSNull(),
                    "originalPath": candidate.originalPath ?? NSNull(),
                    "kind": candidate.kind.rawValue,
                    "kindTitle": candidate.kind.title,
                    "offset": NSNumber(value: candidate.offset),
                    "size": NSNumber(value: candidate.size),
                    "confidence": candidate.confidence,
                    "note": candidate.note,
                    "source": candidate.source.path
                ]
            }
        ]
    }

    private func recoveryTargetJSON(_ target: RecoveryTarget) -> [String: Any] {
        [
            "id": target.id,
            "name": target.name,
            "device": target.device,
            "mountPoint": target.mountPoint,
            "size": NSNumber(value: target.size),
            "fileSystem": target.fileSystem,
            "internal": target.isInternal,
            "encrypted": target.isEncrypted
        ]
    }

    // MARK: - Scansioni

    private func scan(_ module: ModuleKind) {
        switch module {
        case .smart: scanSmart()
        case .junk: scanJunk()
        case .largeFiles: scanLargeFiles()
        case .duplicates: scanDuplicates()
        case .applications: loadApplications()
        case .privacy: scanPrivacy()
        case .malware: scanMalware()
        case .diskHealth: refreshVolumes(announce: true)
        case .phone: refreshPhone(announce: true)
        case .recovery: scanRecovery(deep: recoveryDeep)
        case .spaceLens: scanSpaceLens()
        case .performance: scanPerformance()
        case .fileSearch: scanFileSearch()
        }
    }

    private func scanFileSearch() {
        let root = URL(fileURLWithPath: fileSearchRoot, isDirectory: true)
        let options = AdvancedFileSearchOptions(
            root: root,
            name: fileSearchName,
            nameMatch: fileSearchNameMatch,
            fileType: fileSearchType,
            sizeTarget: fileSearchSize,
            includeHidden: fileSearchIncludeHidden,
            asAdmin: fileSearchAsAdmin
        )
        beginScan(.fileSearch, status: "Cerco i file nella cartella scelta")
        let scanToken = token
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let result = AdvancedFileFinder.scan(
                options: options,
                progress: { value, status in self.sendProgress(value, status) },
                isCancelled: { scanToken.isCancelled }
            )
            if scanToken.isCancelled { self.cancelOnMain(); return }
            DispatchQueue.main.async {
                self.fileSearchResults = result.items
                self.fileSearchScannedEntries = result.scannedEntries
                self.fileSearchUnreadableFolders = result.unreadableFolders
                self.fileSearchTruncated = result.truncated
                self.fileSearchError = result.error
                if let error = result.error {
                    self.recordFailure(category: "Ricerca file", title: "Cartella non leggibile", detail: error, path: root.path)
                }
                if result.unreadableFolders > 0 {
                    self.recordFailure(
                        category: "Ricerca file",
                        title: "Alcune cartelle non leggibili",
                        detail: "Cartelle ignorate: \(result.unreadableFolders)",
                        path: root.path
                    )
                }
                let note = result.truncated ? " · raggiunto il limite di risultati o elementi" : ""
                self.finishScan("Trovati \(result.items.count) file su \(result.scannedEntries) elementi\(note)", style: result.error == nil ? "success" : "warning")
            }
        }
    }

    private func beginScan(_ module: ModuleKind, status: String) {
        guard !isScanning, !isCleaning else { return }
        token.reset()
        isScanning = true
        activeModule = module
        progress = 0
        statusText = status
        bridge?.send(["type": "scan-start", "module": module.rawValue])
        sendState()
    }

    private func finishScan(_ message: String? = nil, style: String = "success") {
        isScanning = false
        progress = 1
        activeModule = nil
        lastScan = Date()
        statusText = "Completato"
        rebuildRegistry()
        if let message { sendToast(message, style: style) }
        refreshVolumes(announce: false)
    }

    private func cancelOnMain() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isScanning = false
            self.activeModule = nil
            self.statusText = "Annullato"
            self.sendState()
        }
    }

    func cancelScan() {
        token.cancel()
        isScanning = false
        activeModule = nil
        statusText = "Annullato"
        sendState()
        sendToast("Scansione annullata", style: "info")
    }

    func startScanFromMenu(_ moduleName: String) {
        guard let module = ModuleKind(rawValue: moduleName) else { return }
        scan(module)
    }

    private func scanSmart() {
        beginScan(.smart, status: "Avvio Smart Scan")
        let token = self.token
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let junk = JunkScanner.scan(
                progress: { p, s in self.sendProgress(p * 0.40, s) },
                isCancelled: { token.isCancelled }
            )
            if token.isCancelled { self.cancelOnMain(); return }

            let home = FileManager.default.homeDirectoryForCurrentUser
            let quickRoots = ["Downloads", "Desktop", "Documents"]
                .map { home.appendingPathComponent($0, isDirectory: true) }
                .filter { FileTools.exists($0) }
            let large = LargeFilesScanner.scan(
                options: LargeFilesOptions(minSize: 500_000_000, maxResults: 30, roots: quickRoots, includeHomeFiles: false),
                progress: { p, s in self.sendProgress(0.40 + p * 0.16, s) },
                isCancelled: { token.isCancelled }
            )
            if token.isCancelled { self.cancelOnMain(); return }

            let privacy = PrivacyScanner.scan(
                progress: { p, s in self.sendProgress(0.56 + p * 0.18, s) },
                isCancelled: { token.isCancelled }
            )
            if token.isCancelled { self.cancelOnMain(); return }

            let malware = MalwareScanner.scan(
                progress: { p, s in self.sendProgress(0.74 + p * 0.16, s) },
                isCancelled: { token.isCancelled }
            )
            if token.isCancelled { self.cancelOnMain(); return }

            self.sendProgress(0.94, "Controllo dischi")
            let volumes = DiskHealthService.volumes()

            DispatchQueue.main.async {
                self.junk = self.filterJunk(junk)
                self.largeFiles = self.exclusions.filter(large)
                self.privacyItems = self.exclusions.filter(privacy)
                self.malware = malware
                self.volumes = volumes
                self.finishScan("Smart Scan completato · \(ByteFormatter.compact(junk.safeSize + privacy.filter { $0.risk == .safe }.reduce(0) { $0 + $1.size })) recuperabili")
            }
        }
    }

    private func scanJunk() {
        beginScan(.junk, status: "Analisi dei file temporanei")
        let token = self.token
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let result = JunkScanner.scan(
                progress: { p, s in self.sendProgress(p, s) },
                isCancelled: { token.isCancelled }
            )
            if token.isCancelled { self.cancelOnMain(); return }
            DispatchQueue.main.async {
                self.junk = self.filterJunk(result)
                self.finishScan("Trovati \(ByteFormatter.compact(result.totalSize)) di file temporanei")
            }
        }
    }

    private func scanLargeFiles() {
        beginScan(.largeFiles, status: "Cerco i file più grandi")
        let token = self.token
        let options = LargeFilesOptions(minSize: largeFilesMinSize, olderThanDays: largeFilesOlderThanDays)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let result = LargeFilesScanner.scan(
                options: options,
                progress: { p, s in self.sendProgress(p, s) },
                isCancelled: { token.isCancelled }
            )
            if token.isCancelled { self.cancelOnMain(); return }
            DispatchQueue.main.async {
                self.largeFiles = self.exclusions.filter(result)
                self.finishScan("Trovati \(result.count) file grandi")
            }
        }
    }

    private func scanDuplicates() {
        beginScan(.duplicates, status: "Confronto i file")
        let token = self.token
        let options = DuplicateOptions(minSize: duplicateMinSize, volumes: duplicateVolumes)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let result = DuplicateScanner.scan(
                options: options,
                progress: { p, s in self.sendProgress(p, s) },
                isCancelled: { token.isCancelled }
            )
            if token.isCancelled { self.cancelOnMain(); return }
            DispatchQueue.main.async {
                let filtered = self.filterDuplicates(result)
                AppLog.write("Duplicate UI: raw=\(result.count), filtered=\(filtered.count), exclusions=\(self.exclusions.paths)")
                self.duplicates = filtered
                let wasted = result.reduce(Int64(0)) { $0 + $1.wastedBytes }
                self.finishScan(result.isEmpty
                    ? "Nessun duplicato trovato"
                    : "\(result.count) gruppi · \(ByteFormatter.compact(wasted)) duplicati")
            }
        }
    }

    private func loadApplications() {
        beginScan(.applications, status: "Inventario applicazioni")
        let token = self.token
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let result = ApplicationScanner.scan(
                progress: { p, s in self.sendProgress(p, s) },
                isCancelled: { token.isCancelled }
            )
            if token.isCancelled { self.cancelOnMain(); return }
            DispatchQueue.main.async {
                self.apps = result
                self.finishScan("\(result.count) applicazioni trovate")
            }
        }
    }

    private func scanPrivacy() {
        beginScan(.privacy, status: "Analisi privacy")
        let token = self.token
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let result = PrivacyScanner.scan(
                progress: { p, s in self.sendProgress(p, s) },
                isCancelled: { token.isCancelled }
            )
            if token.isCancelled { self.cancelOnMain(); return }
            DispatchQueue.main.async {
                self.privacyItems = self.exclusions.filter(result)
                self.finishScan("\(result.count) elementi di privacy")
            }
        }
    }

    private func scanMalware() {
        beginScan(.malware, status: "Controllo minacce")
        let token = self.token
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let result = MalwareScanner.scan(
                progress: { p, s in self.sendProgress(p, s) },
                isCancelled: { token.isCancelled }
            )
            if token.isCancelled { self.cancelOnMain(); return }
            DispatchQueue.main.async {
                self.malware = result
                self.finishScan(result.findings.isEmpty
                    ? "Nessuna minaccia rilevata"
                    : "\(result.findings.count) elementi sospetti",
                    style: result.findings.isEmpty ? "success" : "warning")
            }
        }
    }

    private func refreshVolumes(announce: Bool) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let volumes = DiskHealthService.volumes()
            DispatchQueue.main.async {
                guard let self else { return }
                self.volumes = volumes
                self.sendState()
                if announce { self.sendToast("Volumi aggiornati", style: "info") }
            }
        }
    }

    private func refreshDiskUtilityDisks() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let disks = DiskUtilityService.externalPhysicalDisks().map(\.json)
            DispatchQueue.main.async {
                guard let self else { return }
                self.diskUtilityDisks = disks
                self.sendState()
            }
        }
    }

    private func runDiskUtilityOperation(_ operation: @escaping () -> (Bool, String)) {
        guard !diskUtilityBusy else { return }
        diskUtilityBusy = true
        sendState()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = operation()
            let disks = DiskUtilityService.externalPhysicalDisks().map(\.json)
            DispatchQueue.main.async {
                guard let self else { return }
                self.diskUtilityBusy = false
                self.diskUtilityDisks = disks
                self.sendState()
                if result.0 {
                    self.sendToast(result.1, style: "success")
                    self.refreshVolumes(announce: false)
                } else {
                    self.recordFailure(category: "Utility Disco", title: "Operazione non completata", detail: result.1)
                    self.sendToast(result.1, style: "error")
                }
            }
        }
    }

    // MARK: - Pulizia

    private func clean(scope: String, ids: [String], mode: CleanMode = .trash) {
        guard !isCleaning else { return }
        guard !isScanning else { sendToast("Attendi la fine della scansione", style: "warning"); return }
        if mode == .permanent && !["smart", "junk", "privacy", "large"].contains(scope) {
            sendToast("L'eliminazione definitiva è disponibile solo per elementi della scansione", style: "warning")
            return
        }
        let idSet = Set(ids)
        var items: [ScanItem] = []
        switch scope {
        case "smart":
            let candidates = (junk?.groups.flatMap { $0.items } ?? []) + privacyItems + largeFiles
            items = candidates.filter { idSet.contains($0.id.uuidString) }
        case "junk":
            items = junk?.groups.flatMap { $0.items }.filter { idSet.contains($0.id.uuidString) } ?? []
        case "privacy":
            items = privacyItems.filter { idSet.contains($0.id.uuidString) }
        case "large":
            items = largeFiles.filter { idSet.contains($0.id.uuidString) }
        case "duplicates":
            for group in duplicates {
                for url in group.files where idSet.contains(url.path) && url != group.keepURL {
                    items.append(
                        ScanItem(
                            url: url,
                            name: url.lastPathComponent,
                            size: group.size,
                            category: "Duplicati",
                            detail: "Copia duplicata",
                            risk: .review,
                            selected: true,
                            kind: .file
                        )
                    )
                }
            }
        case "spacelens":
            items = ids.filter { !$0.hasSuffix("/…") }.map { path in
                let url = URL(fileURLWithPath: path)
                let size = spaceLensTree?.size(of: path) ?? 0
                return ScanItem(url: url, name: url.lastPathComponent, size: size > 0 ? size : FileTools.size(of: url),
                                category: "Space Lens", detail: path, risk: .review, selected: true, kind: .file)
            }
        default:
            return
        }
        // The frontend sends only the IDs the user checked. Reflect that explicit
        // selection here so manually chosen review items (for example browser
        // history/cookies) are not filtered out by their scan-time default.
        items = items
            .filter { !exclusions.isExcluded($0.url) }
            .map { item in
                var selectedItem = item
                selectedItem.selected = true
                return selectedItem
            }
        guard !items.isEmpty else {
            sendToast("Gli elementi selezionati sono esclusi dalle tue impostazioni", style: "info")
            return
        }
        performClean(items: items, mode: mode)
    }

    private func performClean(items: [ScanItem], mode: CleanMode = .trash) {
        isCleaning = true
        progress = 0
        statusText = "Pulizia in corso"
        sendState()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let permanentCandidatePaths = mode == .permanent
                ? Set(items.map { SafetyPolicy.normalized($0.url).path })
                : []
            let report = CleanerService.clean(items, mode: mode, permanentCandidatePaths: permanentCandidatePaths) { p, s in
                self.sendProgress(p, s)
            }
            DispatchQueue.main.async {
                self.isCleaning = false
                self.lastReport = report
                report.failed.forEach { self.recordFailure(category: "Operazioni", title: "Elemento non rimosso", detail: $0.1, path: $0.0) }
                self.removeCleaned(report.removedPaths)
                self.progress = 1
                self.sendToast(
                    report.failed.isEmpty
                        ? "\(report.removedCount) elementi rimossi · \(ByteFormatter.compact(report.freedBytes)) liberati"
                        : "\(report.removedCount) rimossi, \(report.failed.count) non riusciti",
                    style: report.failed.isEmpty ? "success" : "warning"
                )
                self.refreshVolumes(announce: false)
            }
        }
    }

    private func removeCleaned(_ paths: [String]) {
        let removed = Set(paths)
        if var result = junk {
            for gi in result.groups.indices {
                result.groups[gi].items.removeAll { removed.contains($0.url.standardizedFileURL.path) }
            }
            result.groups.removeAll { $0.items.isEmpty }
            junk = result.groups.isEmpty ? nil : result
        }
        privacyItems.removeAll { removed.contains($0.url.standardizedFileURL.path) }
        largeFiles.removeAll { removed.contains($0.url.standardizedFileURL.path) }
        if let tree = spaceLensTree {
            for path in removed {
                let size = tree.size(of: path)
                tree.remove(path: path, size: size > 0 ? size : (tree.items(in: (path as NSString).deletingLastPathComponent, limit: 400).first { $0.path == path }?.size ?? 0))
            }
            if !removed.isEmpty {
                do {
                    try tree.saveLastScan()
                } catch {
                    recordFailure(category: "Archiviazione", title: "Mappa Space Lens non aggiornata", detail: "La mappa salvata potrebbe mostrare ancora file rimossi.")
                }
            }
        }
        duplicates = duplicates.compactMap { group in
            var group = group
            group.files.removeAll { removed.contains($0.standardizedFileURL.path) }
            group.selectedFiles = group.selectedFiles.filter { !removed.contains($0.standardizedFileURL.path) }
            if group.files.count > 1, group.files.contains(group.keepURL) { return group }
            return nil
        }
        rebuildRegistry()
    }

    private func uninstall(appID: String, includeLeftovers: Bool) {
        guard !isScanning else { sendToast("Attendi la fine della scansione", style: "warning"); return }
        guard !isCleaning, let app = appsByID[appID] else { return }
        guard !exclusions.isExcluded(app.url) else {
            sendToast("Questa app è in una cartella esclusa", style: "warning")
            return
        }
        isCleaning = true
        progress = 0
        statusText = "Disinstallazione di \(app.name)"
        sendState()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let report = CleanerService.uninstall(app: app, includeLeftovers: includeLeftovers, isExcluded: { self.exclusions.isExcluded($0) })
            DispatchQueue.main.async {
                self.isCleaning = false
                self.lastReport = report
                report.failed.forEach { self.recordFailure(category: "Operazioni", title: "Disinstallazione incompleta", detail: $0.1, path: $0.0) }
                if report.removedPaths.contains(app.url.standardizedFileURL.path) {
                    self.apps.removeAll { $0.id == app.id }
                }
                self.removeCleaned(report.removedPaths)
                self.sendToast(
                    report.failed.isEmpty
                        ? "\(app.name) disinstallata · \(ByteFormatter.compact(report.freedBytes)) liberati"
                        : "\(app.name): \(report.failed.count) elementi non rimossi",
                    style: report.failed.isEmpty ? "success" : "warning"
                )
                self.refreshVolumes(announce: false)
            }
        }
    }

    private func quarantine(ids: [String]) {
        guard !isScanning else { sendToast("Attendi la fine della scansione", style: "warning"); return }
        guard !isCleaning else { return }
        let idSet = Set(ids)
        let findings = (malware?.findings ?? []).filter { idSet.contains($0.id.uuidString) && $0.canQuarantine }
        guard !findings.isEmpty else {
            sendToast("Nessun elemento in quarantena disponibile", style: "info")
            return
        }
        isCleaning = true
        sendState()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let report = CleanerService.quarantine(findings)
            DispatchQueue.main.async {
                self.isCleaning = false
                self.lastReport = report
                report.failed.forEach { self.recordFailure(category: "Operazioni", title: "Elemento non messo in quarantena", detail: $0.1, path: $0.0) }
                if var result = self.malware {
                    let removed = Set(report.removedPaths)
                    result.findings.removeAll { removed.contains($0.path.standardizedFileURL.path) }
                    self.malware = result
                }
                self.rebuildRegistry()
                self.sendState()
                self.sendToast("\(report.removedCount) elementi in quarantena", style: "success")
            }
        }
    }

    private func emptyTrash() {
        guard !isScanning else { sendToast("Attendi la fine della scansione", style: "warning"); return }
        guard !isCleaning else { return }
        isCleaning = true
        sendState()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let report = CleanerService.emptyTrash()
            DispatchQueue.main.async {
                self.isCleaning = false
                self.lastReport = report
                if !report.failed.isEmpty {
                    let fallback = FinderService.emptyTrash()
                    if fallback.0 {
                        self.lastReport = CleanReport(removedCount: report.removedCount, freedBytes: 0, failed: [], permanent: true)
                        self.sendToast(fallback.1, style: "success")
                        self.sendState()
                        self.refreshVolumes(announce: false)
                        return
                    }
                    let detail = report.failed.first?.1 ?? "operazione non riuscita"
                    self.recordFailure(category: "Operazioni", title: "Cestino non svuotato", detail: "\(detail). Finder: \(fallback.1)", path: NSHomeDirectory() + "/.Trash")
                    let permissionHint = detail.lowercased().contains("permitted") || detail.lowercased().contains("permission")
                        ? " Concedi Accesso completo al disco a CleanMyDevice e riprova."
                        : ""
                    self.sendToast("Cestino non svuotato: \(detail). Fallback Finder: \(fallback.1)\(permissionHint)", style: "error")
                } else if report.removedCount == 0 {
                    self.sendToast("Il Cestino è già vuoto", style: "info")
                } else {
                    self.sendToast("Cestino svuotato · \(ByteFormatter.compact(report.freedBytes)) liberati", style: "success")
                }
                self.refreshVolumes(announce: false)
            }
        }
    }

    // MARK: - Telefono

    private func refreshPhone(announce: Bool) {
        guard !isPhoneBusy else { return }
        isPhoneBusy = true
        sendState()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let snapshot = PhoneService.snapshot()
            DispatchQueue.main.async {
                guard let self else { return }
                self.isPhoneBusy = false
                self.phone = snapshot
                self.sendState()
                if announce {
                    let count = snapshot.devices.count + snapshot.backups.count
                    self.sendToast(count > 0 ? "\(count) elementi trovati" : "Nessun dispositivo collegato", style: "info")
                }
            }
        }
    }

    private func backupAndroid(deviceID: String) {
        guard let device = phone?.devices.first(where: { $0.id == deviceID }) else { return }
        let panel = NSOpenPanel()
        panel.title = "Scegli dove salvare le foto"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        isPhoneBusy = true
        sendState()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = PhoneService.backupAndroidPhotos(serial: device.serial, destination: destination)
            DispatchQueue.main.async {
                guard let self else { return }
                self.isPhoneBusy = false
                if !result.0 { self.recordFailure(category: "Operazioni", title: "Backup Android non completato", detail: result.1) }
                self.sendState()
                self.sendToast(result.1, style: result.0 ? "success" : "error")
            }
        }
    }

    private func trimAndroid(deviceID: String) {
        guard let device = phone?.devices.first(where: { $0.id == deviceID }) else { return }
        isPhoneBusy = true
        sendState()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = PhoneService.trimAndroidCaches(serial: device.serial)
            DispatchQueue.main.async {
                guard let self else { return }
                self.isPhoneBusy = false
                if !result.0 { self.recordFailure(category: "Operazioni", title: "Manutenzione Android non completata", detail: result.1) }
                self.sendState()
                self.sendToast(result.1, style: result.0 ? "success" : "error")
                self.refreshPhone(announce: false)
            }
        }
    }

    private func deleteBackup(path: String) {
        guard let backup = phone?.backups.first(where: { $0.path.path == path }) else { return }
        isPhoneBusy = true
        sendState()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let report = CleanerService.trashBackup(backup)
            DispatchQueue.main.async {
                guard let self else { return }
                self.isPhoneBusy = false
                self.lastReport = report
                report.failed.forEach { self.recordFailure(category: "Operazioni", title: "Backup non rimosso", detail: $0.1, path: $0.0) }
                if var snapshot = self.phone {
                    snapshot.backups.removeAll { $0.id == backup.id }
                    self.phone = snapshot
                }
                self.sendToast(
                    report.failed.isEmpty
                        ? "Backup rimosso · \(ByteFormatter.compact(report.freedBytes)) liberati"
                        : "Impossibile rimuovere il backup",
                    style: report.failed.isEmpty ? "success" : "error"
                )
                self.refreshVolumes(announce: false)
            }
        }
    }

    // MARK: - Recupero

    private func refreshRecoveryTargets() {
        guard !recoveryTargetsRefreshing else { return }
        recoveryTargetsRefreshing = true
        sendState()
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let targets = RecoveryService.rawTargets()
            DispatchQueue.main.async {
                guard let self else { return }
                self.recoveryTargets = targets
                if let current = self.recoveryTargetID,
                   targets.contains(where: { $0.id == current }) {
                    // Keep the user's selected source when it is still mounted.
                } else {
                    self.recoveryTargetID = targets.first?.id
                }
                self.recoveryTargetsRefreshing = false
                self.sendState()
            }
        }
    }

    private func pickRecoverySource(kind: String) {
        let panel = NSOpenPanel()
        panel.title = kind == "folder" ? "Scegli una cartella o un volume" : "Scegli un'immagine disco"
        panel.canChooseDirectories = kind == "folder"
        panel.canChooseFiles = kind == "image"
        panel.allowsMultipleSelection = false
        if kind == "image" {
            panel.allowedContentTypes = [.data, .diskImage]
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        recoverySource = url
        recovery = nil
        recoveryByID.removeAll()
        sendState()
    }

    private func pickRecoveryDestination() {
        let panel = NSOpenPanel()
        panel.title = "Cartella di destinazione"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        recoveryDestination = url
        sendState()
        sendToast("Destinazione: \(url.lastPathComponent)", style: "info")
    }

    private func scanRecovery(deep: Bool) {
        guard !isScanning, !isCleaning else { return }
        let source = recoverySource
        let rawTarget = recoveryTargets.first { $0.id == recoveryTargetID }
        if recoveryMode == .image, source == nil {
            sendToast("Scegli prima un'immagine disco", style: "warning")
            pickRecoverySource(kind: "image")
            return
        }
        if recoveryMode == .raw, rawTarget == nil {
            refreshRecoveryTargets()
            sendToast("Collega o seleziona un volume, poi aggiorna l’elenco dei dischi.", style: "warning")
            return
        }
        if recoveryMode == .raw, !PermissionService.hasFullDiskAccess {
            sendToast("Per leggere il volume grezzo attiva Accesso completo al disco per CleanMyDevice, poi riavvia l’app.", style: "warning")
            return
        }
        let mode = recoveryMode
        recoveryDeep = deep
        beginScan(.recovery, status: mode == .raw ? "Mappatura e scansione del disco" : "Scansione recupero")
        let token = self.token
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let result = RecoveryService.scan(
                source: source,
                rawTarget: rawTarget,
                options: RecoveryOptions(mode: mode, deep: deep),
                progress: { p, s in self.sendProgress(p, s) },
                isCancelled: { token.isCancelled }
            )
            if token.isCancelled { self.cancelOnMain(); return }
            DispatchQueue.main.async {
                self.recovery = result
                self.rebuildRegistry()
                let successSummary = mode == .raw
                    ? "\(result.candidates.count) candidati trovati · verifica i file dopo il recupero"
                    : "\(result.candidates.count) file eliminati recuperabili"
                self.finishScan(result.candidates.isEmpty
                    ? (result.errors.first ?? (mode == .raw ? "Nessun candidato ricostruibile" : "Nessun file eliminato recuperabile"))
                    : successSummary,
                    style: result.candidates.isEmpty ? "warning" : "success")
            }
        }
    }

    private func recover(ids: [String], toOriginal: Bool = false) {
        let idSet = Set(ids)
        let candidates = (recovery?.candidates ?? []).filter { idSet.contains($0.id.uuidString) }
        guard !candidates.isEmpty else {
            sendToast("Seleziona i file da recuperare", style: "info")
            return
        }
        if toOriginal && candidates.contains(where: { $0.originalPath == nil }) {
            sendToast("La posizione originale non è disponibile per tutti i file selezionati. Scegli una cartella di destinazione.", style: "warning")
            return
        }
        if !toOriginal && recoveryDestination == nil {
            pickRecoveryDestination()
            return
        }
        guard !isCleaning else { return }
        let fallback = recoveryDestination
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop/File recuperati", isDirectory: true)
        let destination = fallback
        let rawTarget = recoveryTargets.first { $0.id == recoveryTargetID }
        if candidates.contains(where: { $0.origin == .raw }) && rawTarget == nil {
            sendToast("Il volume sorgente non è più disponibile. Aggiorna i dischi e ripeti la scansione.", style: "error")
            return
        }
        isCleaning = true
        sendState()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            if candidates.allSatisfy({ $0.origin == .raw }), let rawTarget {
                let outcome = RecoveryService.privilegedRawRecover(
                    candidates,
                    target: rawTarget,
                    to: destination,
                    progress: { p, s in self.sendProgress(p, s) }
                )
                DispatchQueue.main.async {
                    self.isCleaning = false
                    self.progress = 1
                    outcome.errors.forEach {
                        self.recordFailure(category: "Recupero", title: "File non recuperato", detail: $0)
                    }
                    self.sendState()
                    let complete = outcome.errors.isEmpty && outcome.recovered.count == candidates.count
                    self.sendToast(
                        outcome.recovered.isEmpty
                            ? (outcome.errors.first ?? "Nessun file recuperato")
                            : "\(outcome.recovered.count) file recuperati · \(ByteFormatter.compact(outcome.bytes)) in \(destination.lastPathComponent)",
                        style: complete ? "success" : "warning"
                    )
                }
                return
            }
            var recovered = 0
            var bytes: Int64 = 0
            var failures: [String] = []
            for (index, candidate) in candidates.enumerated() {
                self.sendProgress(Double(index) / Double(max(1, candidates.count)), "Recupero \(candidate.displayName)")
                do {
                    var target = destination
                    if toOriginal, let original = candidate.originalPath {
                        target = URL(fileURLWithPath: original).deletingLastPathComponent()
                    }
                    _ = try RecoveryService.recover(candidate, to: target)
                    recovered += 1
                    bytes += candidate.size
                } catch {
                    failures.append(error.localizedDescription)
                }
            }
            DispatchQueue.main.async {
                self.isCleaning = false
                self.progress = 1
                failures.forEach { self.recordFailure(category: "Operazioni", title: "File non recuperato", detail: $0) }
                // I file ripristinati dal Cestino non sono più "eliminati": li tolgo dalla lista.
                let done = Set(candidates.map(\.id))
                if failures.isEmpty, var current = self.recovery {
                    current.candidates.removeAll { done.contains($0.id) && $0.origin == .trash }
                    self.recovery = current
                    self.rebuildRegistry()
                }
                self.sendState()
                self.sendToast(
                    failures.isEmpty
                        ? (toOriginal ? "\(recovered) file ripristinati nella posizione originale" : "\(recovered) file recuperati in \(destination.lastPathComponent)")
                        : "\(recovered) recuperati, \(failures.count) non riusciti",
                    style: failures.isEmpty ? "success" : "warning"
                )
            }
        }
    }

    // MARK: - Utility

    private func rebuildRegistry() {
        itemsByID.removeAll()
        for group in junk?.groups ?? [] {
            for item in group.items { itemsByID[item.id.uuidString] = item }
        }
        for item in privacyItems { itemsByID[item.id.uuidString] = item }
        for item in largeFiles { itemsByID[item.id.uuidString] = item }
        appsByID = Dictionary(uniqueKeysWithValues: apps.map { ($0.id.uuidString, $0) })
        threatsByID = Dictionary(uniqueKeysWithValues: (malware?.findings ?? []).map { ($0.id.uuidString, $0) })
        recoveryByID = Dictionary(uniqueKeysWithValues: (recovery?.candidates ?? []).map { ($0.id.uuidString, $0) })
    }

    private func openQuarantine() {
        let root = CleanerService.quarantineRoot()
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        NSWorkspace.shared.open(root)
    }
}
