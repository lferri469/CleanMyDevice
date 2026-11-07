import Foundation

enum PhoneService {
    static func snapshot() -> PhoneSnapshot {
        let adb = Shell.which("adb")
        let idevice = Shell.which("ideviceinfo")
        var notes: [String] = []
        var devices: [PhoneDevice] = []

        if let adb {
            devices.append(contentsOf: androidDevices(adb: adb))
        } else {
            notes.append("ADB non è installato. Per gestire Android: brew install android-platform-tools.")
        }

        if idevice != nil {
            devices.append(contentsOf: iosDevicesWithLibimobiledevice())
        } else {
            let detected = iosDevicesFromUSB()
            devices.append(contentsOf: detected)
            if !detected.isEmpty {
                notes.append("iPhone/iPad rilevato via USB. Per i dettagli installa libimobiledevice (brew install libimobiledevice).")
            }
        }

        let backups = iosBackups()
        if devices.isEmpty && backups.isEmpty {
            notes.append("Collega un dispositivo con un cavo, sbloccalo e autorizza il computer.")
        }
        if !backups.isEmpty {
            notes.append("Trovati \(backups.count) backup iOS locali sul Mac.")
        }

        return PhoneSnapshot(
            devices: devices,
            backups: backups,
            adbAvailable: adb != nil,
            libimobiledeviceAvailable: idevice != nil,
            notes: notes,
            scannedAt: Date()
        )
    }

    // MARK: - Android

    private static func androidDevices(adb: String) -> [PhoneDevice] {
        let result = Shell.run(adb, ["devices", "-l"], timeout: 8)
        guard result.succeeded else { return [] }
        var devices: [PhoneDevice] = []
        for line in result.stdout.split(separator: "\n").dropFirst() {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard parts.count >= 2 else { continue }
            let serial = parts[0]
            let state = parts[1]
            var advertised: [String: String] = [:]
            for token in parts.dropFirst(2) {
                if let colon = token.firstIndex(of: ":") {
                    advertised[String(token[..<colon])] = String(token[token.index(after: colon)...])
                }
            }
            if state == "unauthorized" {
                devices.append(
                    PhoneDevice(
                        id: serial,
                        platform: .android,
                        name: advertised["model"]?.replacingOccurrences(of: "_", with: " ") ?? "Dispositivo Android",
                        model: advertised["model"] ?? "—",
                        osVersion: "—",
                        serial: serial,
                        connection: .unauthorized,
                        storageTotal: 0,
                        storageFree: 0,
                        folders: [],
                        note: "Sblocca il telefono e autorizza il debug USB."
                    )
                )
                continue
            }
            guard state == "device" else { continue }
            let model = getProp(adb, serial, "ro.product.model") ?? advertised["model"] ?? "Dispositivo Android"
            let manufacturer = getProp(adb, serial, "ro.product.manufacturer") ?? ""
            let release = getProp(adb, serial, "ro.build.version.release") ?? "—"
            let storage = androidStorage(adb, serial)
            let folders = androidFolders(adb, serial)
            let displayName = [manufacturer, model]
                .map { $0.replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            devices.append(
                PhoneDevice(
                    id: serial,
                    platform: .android,
                    name: displayName.isEmpty ? "Dispositivo Android" : displayName,
                    model: model,
                    osVersion: "Android \(release)",
                    serial: serial,
                    connection: .connected,
                    storageTotal: storage.total,
                    storageFree: storage.free,
                    folders: folders,
                    note: "Debug USB autorizzato. Backup e pulizia solo su selezione."
                )
            )
        }
        return devices
    }

    private static func getProp(_ adb: String, _ serial: String, _ key: String) -> String? {
        let result = Shell.run(adb, ["-s", serial, "shell", "getprop", key], timeout: 6)
        guard result.succeeded else { return nil }
        let value = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func androidStorage(_ adb: String, _ serial: String) -> (total: Int64, free: Int64) {
        for path in ["/sdcard", "/data"] {
            let result = Shell.run(adb, ["-s", serial, "shell", "df", "-k", path], timeout: 8)
            guard result.succeeded else { continue }
            let lines = result.stdout.split(separator: "\n").map(String.init)
            for line in lines.reversed() {
                let fields = line.split(separator: " ", omittingEmptySubsequences: true)
                guard fields.count >= 4,
                      let blocks = Int64(fields[1]),
                      let available = Int64(fields[3]) else { continue }
                return (blocks * 1024, available * 1024)
            }
        }
        return (0, 0)
    }

    private static func androidFolders(_ adb: String, _ serial: String) -> [PhoneFolder] {
        let paths = [
            "/sdcard/DCIM",
            "/sdcard/Pictures",
            "/sdcard/Download",
            "/sdcard/Movies",
            "/sdcard/Music",
            "/sdcard/Android/data",
            "/sdcard/WhatsApp/Media"
        ]
        let result = Shell.run(adb, ["-s", serial, "shell", "du", "-sk"] + paths, timeout: 20)
        guard !result.stdout.isEmpty, !result.timedOut else { return [] }
        var folders: [PhoneFolder] = []
        for line in result.stdout.split(separator: "\n") {
            let parts = line.split(separator: "\t", omittingEmptySubsequences: true)
            guard parts.count >= 2, let kb = Int64(parts[0]) else { continue }
            let path = String(parts[1])
            folders.append(
                PhoneFolder(
                    name: (path as NSString).lastPathComponent,
                    path: path,
                    size: kb * 1024
                )
            )
        }
        folders.sort { $0.size > $1.size }
        return folders
    }

    static func backupAndroidPhotos(serial: String, destination: URL) -> (Bool, String) {
        guard let adb = Shell.which("adb") else {
            return (false, "ADB non disponibile")
        }
        do {
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        } catch {
            return (false, "Impossibile creare la destinazione: \(error.localizedDescription)")
        }
        let source = "/sdcard/DCIM/"
        let result = Shell.run(adb, ["-s", serial, "pull", source, destination.path], timeout: 900)
        if result.succeeded {
            AppLog.write("Android photo backup da \(serial) verso \(destination.path)")
            return (true, "Foto e video copiati in \(destination.path)")
        }
        return (false, result.combined.isEmpty ? "Backup non riuscito" : result.combined)
    }

    static func trimAndroidCaches(serial: String) -> (Bool, String) {
        guard let adb = Shell.which("adb") else {
            return (false, "ADB non disponibile")
        }
        let result = Shell.run(adb, ["-s", serial, "shell", "pm", "trim-caches", "2G"], timeout: 60)
        if result.succeeded {
            AppLog.write("Android trim-caches su \(serial)")
            return (true, result.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Cache delle app ripulite dal sistema Android."
                : result.stdout)
        }
        return (false, result.combined.isEmpty ? "Operazione non riuscita" : result.combined)
    }

    // MARK: - iOS

    private static func iosDevicesWithLibimobiledevice() -> [PhoneDevice] {
        guard let ideviceinfo = Shell.which("ideviceinfo") else { return [] }
        let udids = Shell.run(ideviceinfo, ["-l"], timeout: 6).stdout
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var devices: [PhoneDevice] = []
        for udid in udids {
            func value(_ key: String) -> String {
                Shell.run(ideviceinfo, ["-u", udid, "-k", key], timeout: 6).stdout
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let name = value("DeviceName")
            let model = value("ProductType")
            let version = value("ProductVersion")
            let total = Int64(value("TotalDiskCapacity")) ?? 0
            let free = Int64(value("TotalDataAvailable")) ?? 0
            devices.append(
                PhoneDevice(
                    id: udid,
                    platform: .ios,
                    name: name.isEmpty ? "iPhone / iPad" : name,
                    model: model.isEmpty ? "—" : model,
                    osVersion: version.isEmpty ? "—" : "iOS \(version)",
                    serial: udid,
                    connection: .connected,
                    storageTotal: total,
                    storageFree: free,
                    folders: [],
                    note: "Dispositivo iOS collegato. La pulizia diretta è limitata dalle protezioni Apple."
                )
            )
        }
        return devices
    }

    private static func iosDevicesFromUSB() -> [PhoneDevice] {
        guard let result = Shell.runTool("/usr/sbin/system_profiler", ["SPUSBDataType", "-json"], timeout: 15),
              result.succeeded,
              let data = result.stdout.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) else {
            return []
        }
        var devices: [PhoneDevice] = []
        var seen = Set<String>()

        func walk(_ value: Any) {
            if let dict = value as? [String: Any] {
                if let name = dict["_name"] as? String,
                   name.contains("iPhone") || name.contains("iPad") {
                    let serial = (dict["serial_num"] as? String) ?? name
                    if seen.insert(serial).inserted {
                        devices.append(
                            PhoneDevice(
                                id: serial,
                                platform: .ios,
                                name: name,
                                model: name,
                                osVersion: "—",
                                serial: serial,
                                connection: .backupOnly,
                                storageTotal: 0,
                                storageFree: 0,
                                folders: [],
                                note: "Collegato via USB. Apri Finder per backup e foto; per i dettagli installa libimobiledevice."
                            )
                        )
                    }
                }
                for (_, child) in dict { walk(child) }
            } else if let array = value as? [Any] {
                for child in array { walk(child) }
            }
        }
        walk(object)
        return devices
    }

    static func iosBackups() -> [IOSBackup] {
        let root = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/MobileSync/Backup", isDirectory: true)
        guard FileTools.exists(root) else { return [] }
        var backups: [IOSBackup] = []
        for folder in FileTools.topLevelChildren(of: root, includeHidden: true) where FileTools.isDirectory(folder) {
            let plistURL = folder.appendingPathComponent("Info.plist")
            var deviceName = "Backup iOS"
            var productType = "—"
            var version = "—"
            var lastBackup: Date?
            if let data = try? Data(contentsOf: plistURL),
               let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] {
                deviceName = (plist["Device Name"] as? String) ?? deviceName
                productType = (plist["Product Type"] as? String) ?? productType
                version = (plist["Product Version"] as? String) ?? version
                lastBackup = plist["Last Backup Date"] as? Date
            }
            backups.append(
                IOSBackup(
                    path: folder,
                    deviceName: deviceName,
                    productType: productType,
                    osVersion: version,
                    lastBackup: lastBackup,
                    size: FileTools.directorySize(folder)
                )
            )
        }
        backups.sort { ($0.lastBackup ?? .distantPast) > ($1.lastBackup ?? .distantPast) }
        return backups
    }
}
