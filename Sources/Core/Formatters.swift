import Foundation

enum ByteFormatter {
    static func string(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 B" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = bytes >= 1_000_000_000 ? [.useGB, .useTB] : [.useMB, .useKB, .useBytes]
        formatter.includesUnit = true
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: bytes)
    }

    /// Formato compatto per le card: 1,4 GB / 820 MB.
    static func compact(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "0 MB" }
        let gb = Double(bytes) / 1_000_000_000
        if gb >= 1 {
            return String(format: "%.1f GB", locale: Locale(identifier: "it_IT"), gb)
        }
        let mb = Double(bytes) / 1_000_000
        if mb >= 1 {
            return String(format: "%.0f MB", locale: Locale(identifier: "it_IT"), mb)
        }
        let kb = Double(bytes) / 1_000
        return String(format: "%.0f KB", locale: Locale(identifier: "it_IT"), kb)
    }

    static func precise(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useAll]
        formatter.includesUnit = true
        return formatter.string(fromByteCount: bytes)
    }
}

enum DateText {
    private static let shortFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "it_IT")
        f.dateFormat = "d MMM yyyy"
        return f
    }()

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "it_IT")
        f.dateFormat = "HH:mm"
        return f
    }()

    private static let fullFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "it_IT")
        f.dateFormat = "d MMMM yyyy, HH:mm"
        return f
    }()

    static func short(_ date: Date?) -> String {
        guard let date else { return "Mai" }
        return shortFormatter.string(from: date)
    }

    static func time(_ date: Date) -> String {
        timeFormatter.string(from: date)
    }

    static func full(_ date: Date?) -> String {
        guard let date else { return "Data sconosciuta" }
        return fullFormatter.string(from: date)
    }

    static func relative(_ date: Date?) -> String {
        guard let date else { return "Mai usata" }
        let seconds = Date().timeIntervalSince(date)
        if seconds < 60 { return "Ora" }
        if seconds < 3600 { return "\(Int(seconds / 60)) min fa" }
        if seconds < 86_400 { return "\(Int(seconds / 3600)) h fa" }
        let days = Int(seconds / 86_400)
        if days == 1 { return "Ieri" }
        if days < 30 { return "\(days) giorni fa" }
        if days < 365 { return "\(max(1, days / 30)) mesi fa" }
        return "\(max(1, days / 365)) anni fa"
    }
}

enum Fmt {
    static func percent(_ value: Double) -> String {
        String(format: "%.0f%%", locale: Locale(identifier: "it_IT"), max(0, min(1, value)) * 100)
    }

    static func count(_ value: Int, singular: String, plural: String) -> String {
        "\(value) \(value == 1 ? singular : plural)"
    }

    static func abbreviatedPath(_ url: URL) -> String {
        (url.path as NSString).abbreviatingWithTildeInPath
    }

    static func initials(_ name: String) -> String {
        let parts = name.split(separator: " ").prefix(2)
        return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
}
