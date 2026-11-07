import Foundation
import CryptoKit
import AppKit

enum FileTools {
    static func expand(_ path: String) -> URL {
        URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
    }

    static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    static func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    static func size(of url: URL) -> Int64 {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey]) else {
            return 0
        }
        if values.isRegularFile == true {
            return Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }
        return directorySize(url)
    }

    static func directorySize(_ url: URL) -> Int64 {
        guard isDirectory(url) else { return size(ofFileAt: url) }
        if let du = Shell.runTool("/usr/bin/du", ["-sk", url.path], timeout: 15),
           du.succeeded,
           let first = du.stdout.split(separator: "\n").first,
           let kb = Int64(first.split(separator: "\t").first ?? "") {
            return kb * 1024
        }
        return enumerateSize(url)
    }

    private static func size(ofFileAt url: URL) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .totalFileAllocatedSizeKey])
        return Int64(values?.totalFileAllocatedSize ?? values?.fileSize ?? 0)
    }

    private static func enumerateSize(_ url: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return 0 }
        var total: Int64 = 0
        var count = 0
        for case let child as URL in enumerator {
            count += 1
            if count > 200_000 { break }
            guard let values = try? child.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey]),
                  values.isRegularFile == true else { continue }
            total += Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }
        return total
    }

    static func topLevelChildren(of root: URL, includeHidden: Bool = true) -> [URL] {
        guard isDirectory(root) else { return [] }
        let options: FileManager.DirectoryEnumerationOptions = includeHidden ? [] : [.skipsHiddenFiles]
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey],
            options: options
        ) else { return [] }
        return children.filter { $0.lastPathComponent != ".DS_Store" }
    }

    static func enumerateFiles(
        roots: [URL],
        skipsHidden: Bool = true,
        includePackages: Bool = false,
        maxFiles: Int = 250_000
    ) -> [URL] {
        var result: [URL] = []
        var options: FileManager.DirectoryEnumerationOptions = []
        if skipsHidden { options.insert(.skipsHiddenFiles) }
        if !includePackages { options.insert(.skipsPackageDescendants) }
        for root in roots where exists(root) {
            guard let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
                options: options
            ) else { continue }
            for case let url as URL in enumerator {
                if result.count >= maxFiles { return result }
                guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                      values.isRegularFile == true,
                      values.isSymbolicLink != true else { continue }
                result.append(url)
            }
        }
        return result
    }

    static func sha256Prefix(of url: URL, length: Int = 65_536) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        do {
            let data = try handle.read(upToCount: length) ?? Data()
            guard !data.isEmpty else { return nil }
            let digest = SHA256.hash(data: data)
            return digest.map { String(format: "%02x", $0) }.joined()
        } catch {
            return nil
        }
    }

    static func sha256Sample(of url: URL, chunk: Int = 1_048_576) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        do {
            let size = try handle.seekToEnd()
            var hasher = SHA256()
            try handle.seek(toOffset: 0)
            if let first = try handle.read(upToCount: chunk) { hasher.update(data: first) }
            if size > UInt64(chunk) {
                let start = size > UInt64(chunk) ? size - UInt64(chunk) : 0
                try handle.seek(toOffset: start)
                if let last = try handle.read(upToCount: chunk) { hasher.update(data: last) }
            }
            var sizeBytes = size.bigEndian
            withUnsafeBytes(of: &sizeBytes) { hasher.update(bufferPointer: $0) }
            return hasher.finalize().map { String(format: "%02x", $0) }.joined()
        } catch {
            return nil
        }
    }

    static func sha256(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        do {
            while true {
                let data = try handle.read(upToCount: 1_048_576) ?? Data()
                if data.isEmpty { break }
                hasher.update(data: data)
            }
        } catch {
            return nil
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func uniqueDestination(_ base: URL, name: String, ext: String) -> URL {
        let safeName = name.replacingOccurrences(of: "/", with: "-")
        var candidate = base.appendingPathComponent("\(safeName).\(ext)")
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = base.appendingPathComponent("\(safeName)-\(index).\(ext)")
            index += 1
        }
        return candidate
    }

    static func removeNestedDuplicates(_ urls: [URL]) -> [URL] {
        let sorted = urls.sorted { $0.path.count < $1.path.count }
        var kept: [URL] = []
        for url in sorted {
            let path = url.standardizedFileURL.path
            if kept.contains(where: { path == $0.path || path.hasPrefix($0.path + "/") }) {
                continue
            }
            kept.append(url)
        }
        return kept
    }

    static func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    static func isReadable(_ url: URL) -> Bool {
        FileManager.default.isReadableFile(atPath: url.path)
    }
}
