import Foundation
import AppKit
import Darwin

/// Elementi che si avviano da soli (LaunchAgents / LaunchDaemons) con consiglio.
struct LaunchItem: Identifiable {
    let id = UUID()
    var label: String
    var plistPath: String
    var program: String?
    var scope: String          // "Utente", "Tutti gli utenti", "Sistema (daemon)"
    var isUserScope: Bool
    var runAtLoad: Bool
    var keepAlive: Bool
    var loaded: Bool
    var disabled: Bool
    var programExists: Bool
    var vendor: String
    var advice: FileAdvice
}

struct ProcessInfoRow: Identifiable {
    let id = UUID()
    var pid: Int32
    var name: String
    var cpu: Double
    var memory: Int64
    var isApp: Bool
    var bundleID: String?
}

struct MonitoredProcess: Identifiable {
    var id: Int32 { pid }
    var pid: Int32
    var parentPID: Int32
    var uid: Int32
    var user: String
    var name: String
    var executablePath: String
    var cpuPercent: Double
    var memoryPercent: Double
    var residentMemory: Int64
    var virtualMemory: Int64
    var state: String
    var elapsed: String
    var isApp: Bool
    var bundleID: String?
    var canTerminate: Bool
    var protectionReason: String?
}

struct MemoryStatus {
    var total: Int64
    var used: Int64
    var compressed: Int64
    var swapUsed: Int64
    var pressure: String   // "Normale", "Attenzione", "Critica"
}

struct MaintenanceTask {
    let id: String
    let title: String
    let detail: String
    let needsAdmin: Bool
}

enum PerformanceService {
    // MARK: - Elementi di avvio

    static func launchItems() -> [LaunchItem] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let sources: [(String, String, Bool)] = [
            (home + "/Library/LaunchAgents", "Utente", true),
            ("/Library/LaunchAgents", "Tutti gli utenti", false),
            ("/Library/LaunchDaemons", "Sistema (daemon)", false)
        ]
        let loadedLabels = loadedUserLabels()
        let disabledLabels = disabledUserLabels()
        var items: [LaunchItem] = []
        for (dir, scope, isUser) in sources {
            let files = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
            for file in files where file.hasSuffix(".plist") {
                let path = dir + "/" + file
                guard let dict = NSDictionary(contentsOfFile: path) as? [String: Any] else { continue }
                let label = dict["Label"] as? String ?? String(file.dropLast(6))
                var program = dict["Program"] as? String
                if program == nil, let args = dict["ProgramArguments"] as? [String] { program = args.first }
                let exists = program.map { FileManager.default.fileExists(atPath: $0) } ?? true
                let runAtLoad = dict["RunAtLoad"] as? Bool ?? false
                let keepAlive = (dict["KeepAlive"] as? Bool) ?? (dict["KeepAlive"] != nil)
                let loaded = isUser ? loadedLabels.contains(label) : false
                let disabled = (dict["Disabled"] as? Bool ?? false) || disabledLabels.contains(label)
                let vendor = vendorName(label: label, program: program)
                items.append(LaunchItem(
                    label: label, plistPath: path, program: program, scope: scope, isUserScope: isUser,
                    runAtLoad: runAtLoad, keepAlive: keepAlive, loaded: loaded, disabled: disabled,
                    programExists: exists, vendor: vendor,
                    advice: advice(label: label, program: program, exists: exists, isUser: isUser, vendor: vendor)
                ))
            }
        }
        return items.sorted {
            if $0.advice.verdict != $1.advice.verdict { return $0.advice.verdict.rawValue < $1.advice.verdict.rawValue }
            return $0.label.lowercased() < $1.label.lowercased()
        }
    }

    private static func advice(label: String, program: String?, exists: Bool, isUser: Bool, vendor: String) -> FileAdvice {
        let lower = label.lowercased() + " " + (program ?? "").lowercased()
        if !exists {
            return FileAdvice(owner: "Orfano", isSystem: false, verdict: .recommended,
                              reason: "Il programma che dovrebbe avviare non esiste più: è un residuo di un'app disinstallata.")
        }
        let suspicious = ["adware", "searchbar", "mackeeper", "genieo", "vsearch", "pirrit", "bundlore", "shlayer", "crossrider", "spigot"]
        if suspicious.contains(where: { lower.contains($0) }) {
            return FileAdvice(owner: "Sospetto", isSystem: false, verdict: .recommended,
                              reason: "Corrisponde a un adware noto: controlla anche la sezione Malware.")
        }
        if lower.contains("com.apple.") {
            return FileAdvice(owner: "Apple", isSystem: true, verdict: .avoid,
                              reason: "Componente Apple: serve al funzionamento di macOS.")
        }
        let essential = ["keystone", "update", "updater", "helper", "vpn", "nordvpn", "security", "antivirus", "backup", "driver", "audio", "blackmagic", "logitech", "wacom", "elgato"]
        if essential.contains(where: { lower.contains($0) }) {
            return FileAdvice(owner: vendor, isSystem: true, verdict: .review,
                              reason: "Aggiornamenti, driver o servizi di un'app che usi: disattivalo solo se non ti serve quell'app.")
        }
        return FileAdvice(owner: vendor, isSystem: false, verdict: .review,
                          reason: isUser
                            ? "Si avvia a ogni accesso. Se non riconosci l'app o non la usi, puoi disattivarlo."
                            : "Si avvia per tutti gli utenti. Disattivarlo richiede la password di amministratore.")
    }

    private static func vendorName(label: String, program: String?) -> String {
        if let program, let range = program.range(of: ".app/") {
            let appPath = String(program[..<range.lowerBound]) + ".app"
            return (appPath as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: "")
        }
        if let program, let range = program.range(of: "/Application Support/") {
            let rest = program[range.upperBound...]
            if let first = rest.split(separator: "/").first { return String(first) }
        }
        let parts = label.split(separator: ".")
        if parts.count >= 2 { return String(parts[1]).capitalized }
        let words = label.split(whereSeparator: { $0 == "_" || $0 == "-" || $0 == " " })
        return words.first.map(String.init) ?? label
    }

    private static func loadedUserLabels() -> Set<String> {
        guard let launchctl = Shell.which("launchctl") else { return [] }
        let out = Shell.run(launchctl, ["list"], timeout: 10).stdout
        return Set(out.split(separator: "\n").dropFirst().compactMap { line in
            line.split(separator: "\t").last.map(String.init)
        })
    }

    private static func disabledUserLabels() -> Set<String> {
        guard let launchctl = Shell.which("launchctl") else { return [] }
        let out = Shell.run(launchctl, ["print-disabled", "gui/\(getuid())"], timeout: 10).stdout
        var result = Set<String>()
        for line in out.split(separator: "\n") where line.contains("=> disabled") || line.contains("=> true") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let first = trimmed.split(separator: "\"").dropFirst().first { result.insert(String(first)) }
        }
        return result
    }

    /// Disattiva (o riattiva) un agente utente senza cancellarlo.
    static func setEnabled(_ item: LaunchItem, enabled: Bool) -> (Bool, String) {
        guard let launchctl = Shell.which("launchctl") else { return (false, "launchctl non disponibile") }
        let domain = "gui/\(getuid())"
        if item.isUserScope {
            if enabled {
                _ = Shell.run(launchctl, ["enable", "\(domain)/\(item.label)"], timeout: 10)
                let r = Shell.run(launchctl, ["bootstrap", domain, item.plistPath], timeout: 15)
                return (true, r.succeeded ? "\(item.label) riattivato" : "\(item.label) riattivato al prossimo accesso")
            }
            _ = Shell.run(launchctl, ["bootout", "\(domain)/\(item.label)"], timeout: 15)
            let r = Shell.run(launchctl, ["disable", "\(domain)/\(item.label)"], timeout: 10)
            return (r.succeeded, r.succeeded ? "\(item.label) disattivato" : r.stderr)
        }
        let target = item.scope.hasPrefix("Sistema") ? "system" : "gui/\(getuid())"
        let verb = enabled ? "enable" : "disable"
        let service = "\(target)/\(item.label)"
        var commands: [[String]] = []
        if !enabled { commands.append(["/bin/launchctl", "bootout", service]) }
        commands.append(["/bin/launchctl", verb, service])
        let result = PrivilegedCommandService.runSequence(commands, timeout: 30)
        AppLog.write("Admin launch item \(item.label.prefix(60)) -> \(result.status)")
        return (result.succeeded, result.succeeded ? "\(item.label) \(enabled ? "riattivato" : "disattivato")" : "Operazione annullata o non riuscita")
    }

    // MARK: - Processi e memoria

    static func topProcesses(limit: Int = 14) -> [ProcessInfoRow] {
        guard let ps = Shell.which("ps") else { return [] }
        let out = Shell.run(ps, ["-axo", "pid=,pcpu=,rss=,comm="], timeout: 10).stdout
        let apps = Dictionary(NSWorkspace.shared.runningApplications.map { ($0.processIdentifier, $0) }, uniquingKeysWith: { a, _ in a })
        var rows: [ProcessInfoRow] = []
        for line in out.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
            guard parts.count == 4, let pid = Int32(parts[0]), let cpu = Double(parts[1]), let rss = Int64(parts[2]) else { continue }
            let command = String(parts[3])
            let app = apps[pid]
            let name = app?.localizedName ?? (command as NSString).lastPathComponent
            rows.append(ProcessInfoRow(pid: pid, name: name, cpu: cpu, memory: rss * 1024,
                                       isApp: app?.activationPolicy == .regular, bundleID: app?.bundleIdentifier))
        }
        // Raggruppa per nome (es. tanti processi di Chrome) per una lettura più chiara.
        var grouped: [String: ProcessInfoRow] = [:]
        for row in rows {
            if var g = grouped[row.name] {
                g.cpu += row.cpu; g.memory += row.memory
                if row.isApp { g.pid = row.pid; g.isApp = true; g.bundleID = row.bundleID }
                grouped[row.name] = g
            } else {
                grouped[row.name] = row
            }
        }
        return Array(grouped.values.sorted { $0.memory > $1.memory }.prefix(limit))
    }

    /// Elenco completo dei processi, con dati letti in sola lettura da `ps`.
    static func allProcesses() -> [MonitoredProcess] {
        guard let ps = Shell.which("ps") else { return [] }
        let out = Shell.run(ps, ["-axo", "pid=,ppid=,uid=,user=,pcpu=,pmem=,rss=,vsz=,state=,etime=,comm="], timeout: 15).stdout
        let apps = Dictionary(NSWorkspace.shared.runningApplications.map { ($0.processIdentifier, $0) }, uniquingKeysWith: { first, _ in first })
        let currentUID = Int32(getuid())
        let ownPID = Int32(ProcessInfo.processInfo.processIdentifier)
        let protectedNames: Set<String> = [
            "launchd", "kernel_task", "windowserver", "loginwindow", "finder", "dock",
            "controlcenter", "notificationcenter", "runningboardd", "backboardd", "tccd",
            "cfprefsd", "notifyd", "securityd", "trustd", "powerd", "coreaudiod",
            "locationd", "syspolicyd", "CleanMyDevice".lowercased()
        ]
        let protectedPrefixes = ["/System/", "/usr/libexec/", "/usr/sbin/", "/usr/bin/", "/sbin/", "/bin/", "/Library/Apple/"]

        return out.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 10, omittingEmptySubsequences: true)
            guard parts.count == 11,
                  let pid = Int32(parts[0]),
                  let parentPID = Int32(parts[1]),
                  let uid = Int32(parts[2]),
                  let cpu = Double(parts[4]),
                  let memoryPercent = Double(parts[5]),
                  let rssKB = Int64(parts[6]),
                  let virtualKB = Int64(parts[7]) else { return nil }

            let user = String(parts[3])
            let state = String(parts[8])
            let elapsed = String(parts[9])
            let executablePath = String(parts[10])
            let app = apps[pid]
            let name = app?.localizedName ?? (executablePath as NSString).lastPathComponent
            let lowerName = name.lowercased()
            let pathIsSystem = protectedPrefixes.contains { executablePath.hasPrefix($0) }
            let reason: String?
            if pid <= 1 || pid == ownPID || protectedNames.contains(lowerName) || pathIsSystem {
                reason = "Processo di sistema protetto"
            } else if uid != currentUID {
                reason = "Appartiene a un altro utente"
            } else {
                reason = nil
            }

            return MonitoredProcess(
                pid: pid,
                parentPID: parentPID,
                uid: uid,
                user: user,
                name: name,
                executablePath: executablePath,
                cpuPercent: cpu,
                memoryPercent: memoryPercent,
                residentMemory: rssKB * 1024,
                virtualMemory: virtualKB * 1024,
                state: state,
                elapsed: elapsed,
                isApp: app?.activationPolicy == .regular,
                bundleID: app?.bundleIdentifier,
                canTerminate: reason == nil,
                protectionReason: reason
            )
        }
    }

    /// Invia SIGTERM solo dopo aver ricontrollato PID, proprietario e percorso del processo.
    /// Le app grafiche ricevono prima la richiesta di chiusura di macOS.
    static func terminateProcess(pid: Int32, expectedPath: String) -> (Bool, String) {
        guard let process = allProcesses().first(where: { $0.pid == pid }) else {
            return (false, "Il processo non è più in esecuzione")
        }
        guard process.executablePath == expectedPath else {
            return (false, "Il processo è cambiato dall'ultimo aggiornamento; aggiorna l'elenco")
        }
        guard process.canTerminate else {
            return (false, process.protectionReason ?? "Il processo è protetto")
        }

        if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular {
            return app.terminate()
                ? (true, "Richiesta di chiusura inviata a \(process.name)")
                : (false, "\(process.name) non ha accettato la richiesta di chiusura")
        }
        guard Darwin.kill(pid, SIGTERM) == 0 else {
            return (false, "macOS non ha consentito di terminare \(process.name)")
        }
        return (true, "Segnale di chiusura inviato a \(process.name)")
    }

    static func memoryStatus() -> MemoryStatus {
        let total = Int64(ProcessInfo.processInfo.physicalMemory)
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        let page = Int64(vm_kernel_page_size)
        var used: Int64 = 0
        var compressed: Int64 = 0
        if result == KERN_SUCCESS {
            let active = Int64(stats.active_count) * page
            let wired = Int64(stats.wire_count) * page
            compressed = Int64(stats.compressor_page_count) * page
            let purgeable = Int64(stats.purgeable_count) * page
            used = max(0, active + wired + compressed - purgeable)
        }
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        sysctlbyname("vm.swapusage", &swap, &size, nil, 0)
        let swapUsed = Int64(swap.xsu_used)
        var level: Int32 = 0
        var levelSize = MemoryLayout<Int32>.size
        sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &levelSize, nil, 0)
        let pressure = level >= 4 ? "Critica" : level >= 2 ? "Attenzione" : "Normale"
        return MemoryStatus(total: total, used: min(total, used), compressed: compressed, swapUsed: swapUsed, pressure: pressure)
    }

    static func quitApp(pid: Int32) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular else { return false }
        return app.terminate()
    }

    // MARK: - Manutenzione

    static let tasks: [MaintenanceTask] = [
        MaintenanceTask(id: "dns", title: "Svuota cache DNS", detail: "Risolve siti che non si aprono o reindirizzano male.", needsAdmin: true),
        MaintenanceTask(id: "launchservices", title: "Ricostruisci database \"Apri con\"", detail: "Elimina app duplicate nel menu Apri con e icone sbagliate.", needsAdmin: false),
        MaintenanceTask(id: "spotlight", title: "Reindicizza Spotlight", detail: "Ripara ricerche che non trovano file. Il Mac sarà più lento per qualche ora.", needsAdmin: true),
        MaintenanceTask(id: "snapshots", title: "Elimina snapshot locali", detail: "Libera lo spazio degli snapshot Time Machine locali. Dopo non potrai più recuperare file eliminati da questi snapshot.", needsAdmin: true),
        MaintenanceTask(id: "quicklook", title: "Ripristina anteprime Quick Look", detail: "Rigenera le miniature e le anteprime dei file.", needsAdmin: false),
        MaintenanceTask(id: "dock", title: "Riavvia Dock e Finder", detail: "Risolve Dock bloccato, icone mancanti o Finder lento.", needsAdmin: false)
    ]

    static func run(task id: String) -> (Bool, String) {
        switch id {
        case "dns":
            let result = PrivilegedCommandService.runSequence([
                ["/usr/bin/dscacheutil", "-flushcache"],
                ["/usr/bin/killall", "-HUP", "mDNSResponder"]
            ], timeout: 30)
            let ok = result.succeeded
            return (ok, ok ? "Cache DNS svuotata" : "Operazione annullata")
        case "launchservices":
            let tool = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
            let r = Shell.run(tool, ["-kill", "-r", "-domain", "local", "-domain", "system", "-domain", "user"], timeout: 240)
            return (r.succeeded, r.succeeded ? "Database \"Apri con\" ricostruito" : "Ricostruzione non riuscita")
        case "spotlight":
            let ok = PrivilegedCommandService.run(arguments: ["/usr/bin/mdutil", "-E", "/"], timeout: 120).succeeded
            return (ok, ok ? "Spotlight sta reindicizzando il disco" : "Operazione annullata")
        case "snapshots":
            let ok = PrivilegedCommandService.run(arguments: ["/usr/bin/tmutil", "thinlocalsnapshots", "/", "999999999999", "4"], timeout: 300).succeeded
            return (ok, ok ? "Snapshot locali eliminati" : "Operazione annullata")
        case "quicklook":
            let r = Shell.run("/usr/bin/qlmanage", ["-r", "cache"], timeout: 30)
            _ = Shell.run("/usr/bin/qlmanage", ["-r"], timeout: 30)
            return (r.succeeded, "Anteprime Quick Look ripristinate")
        case "dock":
            _ = Shell.run("/usr/bin/killall", ["Dock"], timeout: 10)
            _ = Shell.run("/usr/bin/killall", ["Finder"], timeout: 10)
            return (true, "Dock e Finder riavviati")
        default:
            return (false, "Operazione sconosciuta")
        }
    }

}
