import Foundation

enum PrivilegedFileSearch {
    static func scan(
        options: AdvancedFileSearchOptions,
        progress: ((Double, String) -> Void)?,
        isCancelled: () -> Bool
    ) -> AdvancedFileSearchResult {
        let script = Bundle.main.resourceURL?.appendingPathComponent("privileged_file_search.py")
        guard let script, FileManager.default.isReadableFile(atPath: script.path) else {
            return AdvancedFileSearchResult(items: [], scannedEntries: 0, unreadableFolders: 0, truncated: false, error: "Componente di ricerca amministratore non disponibile.")
        }
        var payload: [String: Any] = [
            "root": options.root.path,
            "name": options.name,
            "nameMatch": options.nameMatch.rawValue,
            "fileType": options.fileType.rawValue,
            "sizeTarget": options.sizeTarget.rawValue,
            "includeHidden": options.includeHidden,
            "maxResults": options.maxResults,
            "maxEntries": options.maxEntries
        ]
        let cancelMarker = FileManager.default.temporaryDirectory
            .appendingPathComponent("cleanmydevice-cancel-\(UUID().uuidString)")
        payload["cancelPath"] = cancelMarker.path
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else {
            return AdvancedFileSearchResult(items: [], scannedEntries: 0, unreadableFolders: 0, truncated: false, error: "Impossibile preparare la ricerca amministratore.")
        }

        progress?(0.02, "Richiesta autorizzazione amministratore a macOS")
        let result = PrivilegedCommandService.runCancellable(
            arguments: ["/usr/bin/python3", script.path, data.base64EncodedString()],
            timeout: 600,
            cancelMarker: cancelMarker,
            isCancelled: isCancelled
        )
        try? FileManager.default.removeItem(at: cancelMarker)
        guard result.succeeded,
              let output = result.stdout.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: output) as? [String: Any] else {
            let detail = result.combined.isEmpty ? "La ricerca amministratore non è riuscita o la richiesta password è stata annullata." : result.combined
            return AdvancedFileSearchResult(items: [], scannedEntries: 0, unreadableFolders: 0, truncated: false, error: detail)
        }
        if let error = object["error"] as? String {
            return AdvancedFileSearchResult(items: [], scannedEntries: 0, unreadableFolders: 0, truncated: false, error: error)
        }
        let items = (object["items"] as? [[String: Any]] ?? []).compactMap { row -> ScanItem? in
            guard let path = row["path"] as? String, let name = row["name"] as? String else { return nil }
            let url = URL(fileURLWithPath: path)
            let size = (row["size"] as? NSNumber)?.int64Value ?? 0
            return ScanItem(
                url: url,
                name: name,
                size: size,
                category: "Ricerca file",
                detail: url.deletingLastPathComponent().path,
                risk: .safe,
                selected: false,
                kind: .file
            )
        }
        progress?(0.98, "Ricerca amministratore completata · \(items.count) risultati")
        return AdvancedFileSearchResult(
            items: items,
            scannedEntries: (object["scannedEntries"] as? NSNumber)?.intValue ?? 0,
            unreadableFolders: (object["unreadableFolders"] as? NSNumber)?.intValue ?? 0,
            truncated: (object["truncated"] as? Bool) ?? false,
            error: nil
        )
    }
}
