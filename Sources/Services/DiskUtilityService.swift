import Foundation

struct DiskUtilityTarget {
    let device: String
    let name: String
    let size: Int64
    let identity: String
    let isRunningDisk: Bool

    var json: [String: Any] {
        [
            "device": device,
            "name": name,
            "size": NSNumber(value: size),
            "identity": identity,
            "isRunningDisk": isRunningDisk
        ]
    }
}

enum DiskUtilityService {
    private static let diskutil = "/usr/sbin/diskutil"

    static func externalPhysicalDisks() -> [DiskUtilityTarget] {
        guard let result = Shell.runTool("diskutil", ["list", "-plist", "external", "physical"], timeout: 20),
              result.succeeded,
              let data = result.stdout.data(using: .utf8),
              let root = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let ids = root["WholeDisks"] as? [String] else { return [] }

        let runningDisks = Set([
            wholeDiskID(for: "/"),
            Bundle.main.executablePath.flatMap(wholeDiskID(for:))
        ].compactMap { $0 })

        return ids.compactMap { id in
            guard validDevice(id), let info = info(for: id),
                  (info["WholeDisk"] as? Bool) == true,
                  (info["Internal"] as? Bool) == false,
                  (info["OSInternalMedia"] as? Bool) != true,
                  (info["VirtualOrPhysical"] as? String)?.lowercased() == "physical",
                  (info["RemovableMediaOrExternalDevice"] as? Bool) == true,
                  let size = number(info["Size"]), size > 0 else { return nil }

            let name = (info["MediaName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? (info["DeviceName"] as? String)
                ?? "Disco esterno"
            let identity = [
                info["MediaUUID"] as? String ?? "",
                info["DeviceTreePath"] as? String ?? "",
                String(size),
                name
            ].joined(separator: "|")
            return DiskUtilityTarget(
                device: id,
                name: name,
                size: size,
                identity: identity,
                isRunningDisk: runningDisks.contains(id)
            )
        }.sorted { $0.device.localizedStandardCompare($1.device) == .orderedAscending }
    }

    static func formatDisk(device: String, identity: String, filesystem: String, name: String, scheme: String) -> (Bool, String) {
        guard let target = validatedTarget(device: device, identity: identity) else {
            return (false, "Il disco selezionato non è più disponibile o non è un disco esterno sicuro da modificare.")
        }
        guard !target.isRunningDisk else { return (false, "Non puoi formattare il disco che contiene il sistema o l’app.") }
        guard allowedFilesystems.contains(filesystem), allowedSchemes.contains(scheme),
              !(scheme == "MBR" && filesystem == "APFS"), validVolumeName(name) else {
            return (false, "Formato, schema o nome del volume non valido.")
        }
        return runAsAdmin([
            diskutil, "eraseDisk", filesystem, name, scheme, "/dev/\(device)"
        ])
    }

    static func partitionDisk(device: String, identity: String, scheme: String, partitions: [[String: String]]) -> (Bool, String) {
        guard let target = validatedTarget(device: device, identity: identity) else {
            return (false, "Il disco selezionato non è più disponibile o non è un disco esterno sicuro da modificare.")
        }
        guard !target.isRunningDisk else { return (false, "Non puoi partizionare il disco che contiene il sistema o l’app.") }
        guard allowedSchemes.contains(scheme), (2...3).contains(partitions.count) else {
            return (false, "Schema o numero di partizioni non valido.")
        }

        var args = [diskutil, "partitionDisk", "/dev/\(device)", String(partitions.count), scheme]
        for (index, partition) in partitions.enumerated() {
            guard let filesystem = partition["filesystem"], allowedFilesystems.contains(filesystem),
                  !(scheme == "MBR" && filesystem == "APFS"),
                  let name = partition["name"], validVolumeName(name),
                  let size = partition["size"], validPartitionSize(size, isLast: index == partitions.count - 1) else {
                return (false, "Controlla formato, nome e dimensione di ogni partizione. L’ultima deve usare lo spazio rimanente.")
            }
            args += [filesystem, name, size]
        }
        guard partitions.last?["size"] == "R" else {
            return (false, "L’ultima partizione deve usare tutto lo spazio rimanente (R).")
        }
        return runAsAdmin(args)
    }

    private static let allowedFilesystems: Set<String> = ["APFS", "ExFAT", "JHFS+", "MS-DOS FAT32"]
    private static let allowedSchemes: Set<String> = ["GPT", "MBR"]

    private static func validatedTarget(device: String, identity: String) -> DiskUtilityTarget? {
        guard validDevice(device),
              let target = externalPhysicalDisks().first(where: { $0.device == device && $0.identity == identity }) else { return nil }
        return target
    }

    private static func validDevice(_ value: String) -> Bool {
        value.range(of: #"^disk[0-9]+$"#, options: .regularExpression) != nil
    }

    private static func validVolumeName(_ value: String) -> Bool {
        guard value.count <= 32, !value.hasSuffix(" ") else { return false }
        return value.range(of: #"^[A-Za-z0-9][A-Za-z0-9 _-]*$"#, options: .regularExpression) != nil
    }

    private static func validPartitionSize(_ value: String, isLast: Bool) -> Bool {
        if isLast { return value == "R" }
        return value.range(of: #"^[1-9][0-9]{0,5}G$"#, options: .regularExpression) != nil
    }

    private static func info(for device: String) -> [String: Any]? {
        guard let result = Shell.runTool("diskutil", ["info", "-plist", "/dev/\(device)"], timeout: 15),
              result.succeeded,
              let data = result.stdout.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else { return nil }
        return plist
    }

    private static func wholeDiskID(for path: String) -> String? {
        let result = Shell.run("/bin/df", ["-P", path], timeout: 10)
        guard result.succeeded,
              let line = result.stdout.split(separator: "\n").last,
              let source = line.split(whereSeparator: \.isWhitespace).first else { return nil }
        let sourceName = URL(fileURLWithPath: String(source)).lastPathComponent
        guard sourceName.range(of: #"^disk[0-9]+(?:s[0-9]+)*$"#, options: .regularExpression) != nil else { return nil }
        if let range = sourceName.range(of: #"s[0-9]+"#, options: .regularExpression) {
            return String(sourceName[..<range.lowerBound])
        }
        return sourceName
    }

    private static func number(_ value: Any?) -> Int64? {
        if let number = value as? NSNumber { return number.int64Value }
        if let string = value as? String { return Int64(string) }
        return nil
    }

    private static func runAsAdmin(_ arguments: [String]) -> (Bool, String) {
        let result = PrivilegedCommandService.run(arguments: arguments, timeout: 600)
        if result.succeeded {
            AppLog.write("Utility Disco: operazione amministratore completata")
            return (true, "Operazione completata.")
        }
        let detail = result.combined.lowercased().contains("-128")
            ? "Richiesta di amministratore annullata."
            : (result.combined.isEmpty ? "Operazione non completata." : result.combined)
        AppLog.write("Utility Disco: operazione amministratore non completata (\(result.status))")
        return (false, detail)
    }

}
