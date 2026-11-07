import Foundation

struct JunkRule {
    let title: String
    let symbol: String
    let accentKey: String
    let explanation: String
    let path: String
    let risk: RiskLevel
    let kind: ItemKind
    let permanent: Bool

    var url: URL { FileTools.expand(path) }
}

enum JunkScanner {
    static let rules: [JunkRule] = [
        JunkRule(
            title: "Cache utente",
            symbol: "internaldrive",
            accentKey: "violet",
            explanation: "File temporanei che le app ricreano quando servono.",
            path: "~/Library/Caches",
            risk: .safe,
            kind: .cache,
            permanent: false
        ),
        JunkRule(
            title: "Log di sistema",
            symbol: "doc.text.magnifyingglass",
            accentKey: "cyan",
            explanation: "Registri e report diagnostici della tua utenza.",
            path: "~/Library/Logs",
            risk: .safe,
            kind: .log,
            permanent: false
        ),
        JunkRule(
            title: "Cestino",
            symbol: "trash",
            accentKey: "pink",
            explanation: "Gli elementi nel Cestino occupano spazio finché non lo svuoti.",
            path: "~/.Trash",
            risk: .review,
            kind: .trash,
            permanent: true
        ),
        JunkRule(
            title: "Xcode DerivedData",
            symbol: "hammer",
            accentKey: "amber",
            explanation: "Indici e build temporanee di Xcode, rigenerabili.",
            path: "~/Library/Developer/Xcode/DerivedData",
            risk: .safe,
            kind: .cache,
            permanent: false
        ),
        JunkRule(
            title: "Supporto dispositivi iOS",
            symbol: "iphone.gen3",
            accentKey: "mint",
            explanation: "Versioni iOS usate da Xcode per il debug. Si riscaricano.",
            path: "~/Library/Developer/Xcode/iOS DeviceSupport",
            risk: .safe,
            kind: .cache,
            permanent: false
        ),
        JunkRule(
            title: "Archivi Xcode",
            symbol: "archivebox",
            accentKey: "blue",
            explanation: "Build archiviate per la distribuzione: trattale come dati utente.",
            path: "~/Library/Developer/Xcode/Archives",
            risk: .review,
            kind: .other,
            permanent: false
        ),
        JunkRule(
            title: "Cache simulatore",
            symbol: "rectangle.on.rectangle",
            accentKey: "cyan",
            explanation: "Cache dei simulatori iOS: rigenerabili al prossimo avvio.",
            path: "~/Library/Developer/CoreSimulator/Caches",
            risk: .safe,
            kind: .cache,
            permanent: false
        ),
        JunkRule(
            title: "Stato applicazioni",
            symbol: "macwindow.on.rectangle",
            accentKey: "violet",
            explanation: "Stati di ripristino delle finestre delle app.",
            path: "~/Library/Saved Application State",
            risk: .safe,
            kind: .cache,
            permanent: false
        ),
        JunkRule(
            title: "Backup iOS locali",
            symbol: "externaldrive.badge.icloud",
            accentKey: "amber",
            explanation: "Backup dei tuoi dispositivi salvati sul Mac: verifica prima di eliminarli.",
            path: "~/Library/Application Support/MobileSync/Backup",
            risk: .review,
            kind: .backup,
            permanent: false
        ),
        JunkRule(
            title: "Allegati Mail",
            symbol: "envelope",
            accentKey: "blue",
            explanation: "Allegati già scaricati dal client Mail.",
            path: "~/Library/Containers/com.apple.mail/Data/Library/Mail Downloads",
            risk: .review,
            kind: .other,
            permanent: false
        ),
        JunkRule(
            title: "Cache npm",
            symbol: "shippingbox",
            accentKey: "pink",
            explanation: "Pacchetti npm in cache: si riscaricano quando servono.",
            path: "~/.npm/_cacache",
            risk: .safe,
            kind: .cache,
            permanent: false
        ),
        JunkRule(
            title: "Store pnpm",
            symbol: "square.stack.3d.up",
            accentKey: "amber",
            explanation: "Store dei pacchetti pnpm: occupa spazio ma velocizza i progetti.",
            path: "~/Library/pnpm/store",
            risk: .review,
            kind: .cache,
            permanent: false
        )
    ]

    static func scan(
        progress: ((Double, String) -> Void)? = nil,
        isCancelled: () -> Bool = { false }
    ) -> JunkResult {
        let started = Date()
        var groups: [JunkGroup] = []
        let errors: [String] = []
        let totalRules = max(1, rules.count)

        for (index, rule) in rules.enumerated() {
            if isCancelled() { break }
            progress?(Double(index) / Double(totalRules), "Analisi: \(rule.title)")
            let root = rule.url
            guard FileTools.exists(root), FileTools.isDirectory(root) else { continue }

            var items: [ScanItem] = []
            for child in FileTools.topLevelChildren(of: root) {
                if isCancelled() { break }
                if (try? child.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true {
                    continue
                }
                let childSize = FileTools.size(of: child)
                if childSize <= 0 { continue }
                let name = child.lastPathComponent
                let detail = detailText(for: rule, name: name, url: child)
                let item = ScanItem(
                    url: child,
                    name: name,
                    size: childSize,
                    category: rule.title,
                    detail: detail,
                    risk: rule.risk,
                    selected: rule.risk == .safe,
                    kind: rule.kind,
                    permanent: rule.permanent
                )
                items.append(item)
            }

            items.sort { $0.size > $1.size }
            if !items.isEmpty {
                groups.append(
                    JunkGroup(
                        title: rule.title,
                        symbol: rule.symbol,
                        accentKey: rule.accentKey,
                        explanation: rule.explanation,
                        items: items
                    )
                )
            }
        }

        progress?(0.98, "Riepilogo")
        AppLog.write("Junk scan: \(groups.count) categorie, \(groups.reduce(0) { $0 + $1.items.count }) elementi")
        return JunkResult(
            groups: groups,
            startedAt: started,
            duration: Date().timeIntervalSince(started),
            errors: errors
        )
    }

    private static func detailText(for rule: JunkRule, name: String, url: URL) -> String {
        switch rule.kind {
        case .trash:
            return "Eliminazione definitiva al momento della pulizia"
        case .backup:
            return "Backup locale: controlla data e dispositivo prima di eliminarlo"
        case .log:
            return "Log locale"
        case .cache:
            if rule.title == "Supporto dispositivi iOS" { return "Supporto debug Xcode" }
            return "Cache rigenerabile"
        default:
            if rule.title == "Archivi Xcode" { return "Archivio di distribuzione Xcode" }
            if rule.title == "Allegati Mail" { return "Allegato scaricato da Mail" }
            return "Dati locali"
        }
    }
}
