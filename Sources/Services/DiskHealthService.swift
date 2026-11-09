import Foundation
import AppKit

enum DiskHealthService {
    /// Refresh only capacity values from mounted-volume resource keys. This is
    /// cheap enough for the menu bar and avoids rerunning diskutil on every tick.
    static func refreshCapacity(_ volumes: [VolumeInfo]) -> [VolumeInfo] {
        volumes.map { volume in
            let url = URL(fileURLWithPath: volume.mountPoint, isDirectory: true)
            guard let values = try? url.resourceValues(forKeys: [
                .volumeTotalCapacityKey,
                .volumeAvailableCapacityKey,
                .volumeAvailableCapacityForImportantUsageKey
            ]) else { return volume }

            var updated = volume
            if let total = values.volumeTotalCapacity, total > 0 {
                updated.total = Int64(total)
            }
            if let free = values.volumeAvailableCapacity {
                updated.free = max(0, Int64(free))
            }
            if let important = values.volumeAvailableCapacityForImportantUsage {
                updated.purgeable = max(0, Int64(important) - updated.free)
            }
            return updated
        }
    }

    static func volumes() -> [VolumeInfo] {
        let keys: [URLResourceKey] = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeIsInternalKey,
            .volumeIsReadOnlyKey,
            .volumeIsBrowsableKey
        ]
        let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: keys,
            options: [.skipHiddenVolumes]
        ) ?? []

        var result: [VolumeInfo] = []
        for url in urls {
            let path = url.standardizedFileURL.path
            guard path == "/" || path.hasPrefix("/Volumes/") else { continue }
            if path.hasPrefix("/System/Volumes/") { continue }
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            let info = diskInfo(mountPoint: path) ?? [:]
            let total = int64(info["TotalSize"])
                ?? int64(info["Size"])
                ?? Int64(values.volumeTotalCapacity ?? 0)
            let resourceFree = Int64(values.volumeAvailableCapacity ?? 0)
            let containerFree = int64(info["APFSContainerFree"]) ?? 0
            let plistFree = int64(info["FreeSpace"]) ?? 0
            let free = max(resourceFree, containerFree, plistFree)
            let important = Int64(values.volumeAvailableCapacityForImportantUsage ?? 0)
            let purgeable = max(0, important - free)
            let name = (info["VolumeName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? values.volumeName
                ?? (path == "/" ? "Disco di avvio" : url.lastPathComponent)
            let device = (info["DeviceIdentifier"] as? String) ?? "—"
            let fs = (info["FilesystemUserVisibleName"] as? String)
                ?? (info["FilesystemName"] as? String)
                ?? (info["FilesystemType"] as? String)
                ?? "—"
            let bus = (info["BusProtocol"] as? String) ?? "—"
            let smartRaw = (info["SMARTStatus"] as? String) ?? "Non disponibile"
            let smart: String
            switch smartRaw.lowercased() {
            case "verified": smart = "Verificato"
            case "not supported": smart = "Non supportato"
            case "failing": smart = "In errore"
            default: smart = smartRaw
            }
            let fileVault = bool(info["FileVault"]) ?? false
            let solid = bool(info["SolidState"]) ?? (bus == "Apple Fabric" || bus.contains("PCI"))
            let internalDisk = bool(info["Internal"]) ?? (values.volumeIsInternal ?? (path == "/"))
            let readOnly = values.volumeIsReadOnly ?? bool(info["ReadOnlyVolume"]) ?? false
            result.append(
                VolumeInfo(
                    name: name,
                    mountPoint: path,
                    device: device,
                    fileSystem: fs,
                    busProtocol: bus,
                    total: total,
                    free: free,
                    purgeable: purgeable,
                    smartStatus: smart,
                    fileVault: fileVault,
                    solidState: solid,
                    isInternal: internalDisk,
                    isBoot: path == "/",
                    isReadOnly: readOnly
                )
            )
        }

        if result.isEmpty {
            let home = FileManager.default.homeDirectoryForCurrentUser
            if let values = try? home.resourceValues(forKeys: Set(keys)) {
                result.append(
                    VolumeInfo(
                        name: values.volumeName ?? "Disco",
                        mountPoint: "/",
                        device: "—",
                        fileSystem: "APFS",
                        busProtocol: "—",
                        total: Int64(values.volumeTotalCapacity ?? 0),
                        free: Int64(values.volumeAvailableCapacity ?? 0),
                        purgeable: 0,
                        smartStatus: "Non disponibile",
                        fileVault: false,
                        solidState: true,
                        isInternal: true,
                        isBoot: true,
                        isReadOnly: false
                    )
                )
            }
        }
        result.sort {
            if $0.isBoot != $1.isBoot { return $0.isBoot }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        return result
    }

    static func openDiskUtility() {
        let url = URL(fileURLWithPath: "/System/Applications/Utilities/Disk Utility.app")
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    private static func diskInfo(mountPoint: String) -> [String: Any]? {
        guard let result = Shell.runTool("diskutil", ["info", "-plist", mountPoint], timeout: 15),
              result.succeeded,
              let data = result.stdout.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            return nil
        }
        return plist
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
        if let string = value as? String {
            if string.lowercased() == "yes" || string.lowercased() == "true" { return true }
            if string.lowercased() == "no" || string.lowercased() == "false" { return false }
        }
        return nil
    }
}
