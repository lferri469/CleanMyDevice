import Foundation

struct SpotlightCandidates {
    var urls: [URL]
    var succeeded: Bool
}

/// Fast file discovery through Spotlight. This avoids walking multi-terabyte
/// external volumes and avoids touching protected media libraries directly.
enum SpotlightFiles {
    static func candidates(
        in roots: [URL],
        minSize: Int64,
        maxFiles: Int = 100_000,
        timeout: TimeInterval = 30,
        excluding excludedRoots: [URL] = [],
        isCancelled: () -> Bool = { false }
    ) -> SpotlightCandidates {
        let excluded = excludedRoots.map { $0.standardizedFileURL.resolvingSymlinksInPath().path }
        guard let mdfind = Shell.which("mdfind") else {
            return SpotlightCandidates(urls: [], succeeded: false)
        }
        var urls: [URL] = []
        var seen = Set<String>()
        var anySucceeded = false
        for root in roots {
            if isCancelled() || urls.count >= maxFiles { break }
            let query = "kMDItemFSSize >= \(minSize)"
            let result = Shell.run(mdfind, ["-onlyin", root.path, query], timeout: timeout)
            guard !result.timedOut else { continue }
            anySucceeded = true
            for line in result.stdout.split(separator: "\n") {
                if urls.count >= maxFiles || isCancelled() { break }
                let path = String(line)
                let url = URL(fileURLWithPath: path)
                let normalized = url.standardizedFileURL.resolvingSymlinksInPath().path
                if excluded.contains(where: { normalized == $0 || normalized.hasPrefix($0 + "/") }) { continue }
                guard seen.insert(normalized).inserted else { continue }
                guard FileTools.exists(url), !FileTools.isDirectory(url) else { continue }
                let size = FileTools.size(of: url)
                if size >= minSize { urls.append(url) }
            }
        }
        return SpotlightCandidates(urls: urls, succeeded: anySucceeded)
    }
}
