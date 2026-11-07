import Foundation

enum ScanRoots {
    /// Home folders that are safe to enumerate without asking for Media Library
    /// access. Music is handled separately through Spotlight.
    static let skippedHomeNames: Set<String> = ["Library", ".Trash", "Music"]

    static func personal(includeExternal: Bool = true) -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
        var roots: [URL] = []
        if let children = try? FileManager.default.contentsOfDirectory(
            at: home,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) {
            for child in children {
                guard let values = try? child.resourceValues(forKeys: Set(keys)),
                      values.isDirectory == true,
                      values.isSymbolicLink != true else { continue }
                if skippedHomeNames.contains(child.lastPathComponent) { continue }
                roots.append(child)
            }
        }
        if includeExternal {
            roots.append(contentsOf: externalVolumes())
        }
        var seen = Set<String>()
        return roots.filter { seen.insert($0.standardizedFileURL.path).inserted }
    }

    /// Tutti i dischi: la home (inclusa Musica), /Users/Shared e ogni volume montato.
    static func allDisks(volumes: Set<String>? = nil) -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var roots: [URL] = []
        if volumes == nil || volumes!.contains("/") {
            let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
            let children = (try? FileManager.default.contentsOfDirectory(
                at: home, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
            )) ?? []
            for child in children {
                guard let v = try? child.resourceValues(forKeys: Set(keys)),
                      v.isDirectory == true, v.isSymbolicLink != true,
                      child.lastPathComponent != "Library" else { continue }
                roots.append(child)
            }
            let shared = URL(fileURLWithPath: "/Users/Shared", isDirectory: true)
            if FileManager.default.fileExists(atPath: shared.path) { roots.append(shared) }
        }
        for volume in externalVolumes() where volumes == nil || volumes!.contains(volume.path) {
            roots.append(volume)
        }
        return roots
    }

    static func externalVolumes() -> [URL] {
        let keys: [URLResourceKey] = [.volumeIsInternalKey, .volumeIsBrowsableKey, .volumeIsReadOnlyKey]
        let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: keys,
            options: [.skipHiddenVolumes]
        ) ?? []
        return urls.filter { url in
            let path = url.standardizedFileURL.path
            guard path.hasPrefix("/Volumes/") else { return false }
            guard let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.volumeIsBrowsable != false else { return false }
            return true
        }
    }
}
