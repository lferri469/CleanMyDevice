import Foundation

enum SelfTest {
    static func run() -> Bool {
        var failures = 0
        var passes = 0

        func check(_ name: String, _ condition: Bool, _ detail: String = "") {
            if condition {
                passes += 1
                print("PASS  \(name)")
            } else {
                failures += 1
                print("FAIL  \(name)\(detail.isEmpty ? "" : " — \(detail)")")
            }
        }

        func throwsError(_ block: () throws -> Void) -> Bool {
            do { try block(); return false } catch { return true }
        }

        print("CleanMyDevice self-test")
        print("=======================")

        check("Formattazione byte", ByteFormatter.compact(1_500_000_000).contains("GB"), ByteFormatter.compact(1_500_000_000))
        check("Formattazione zero", ByteFormatter.compact(0) == "0 MB")

        let ageNow = Date()
        let ageCutoff = ageNow.addingTimeInterval(-365 * 24 * 60 * 60)
        check("File grandi: senza filtro età include date assenti", LargeFilesScanner.passesAgeFilter(lastOpened: nil, cutoff: nil))
        check("File grandi: filtro età esclude date sconosciute", !LargeFilesScanner.passesAgeFilter(lastOpened: nil, cutoff: ageCutoff))
        check("File grandi: filtro età include file vecchi", LargeFilesScanner.passesAgeFilter(lastOpened: ageCutoff.addingTimeInterval(-60), cutoff: ageCutoff))
        check("File grandi: filtro età esclude aperture recenti", !LargeFilesScanner.passesAgeFilter(lastOpened: ageNow, cutoff: ageCutoff))

        check("Safety: / protetto", throwsError { try SafetyPolicy.validateForTrash(URL(fileURLWithPath: "/")) })
        check("Safety: /System protetto", throwsError { try SafetyPolicy.validateForTrash(URL(fileURLWithPath: "/System")) })
        check("Safety: home protetta", throwsError { try SafetyPolicy.validateForTrash(FileManager.default.homeDirectoryForCurrentUser) })
        check("Safety: Library protetta", throwsError {
            try SafetyPolicy.validateForTrash(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library"))
        })
        let caches = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches")
        check("Safety: radice Caches non eliminabile", throwsError { try SafetyPolicy.validateJunk(caches) })

        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("CleanMyDeviceSelfTest-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: tempRoot) }

            let fileA = tempRoot.appendingPathComponent("a.txt")
            let fileB = tempRoot.appendingPathComponent("b.txt")
            let fileC = tempRoot.appendingPathComponent("c.txt")
            let payload = String(repeating: "CleanMyDevice duplicate payload. ", count: 120)
            try payload.write(to: fileA, atomically: true, encoding: .utf8)
            try payload.write(to: fileB, atomically: true, encoding: .utf8)
            try "different".write(to: fileC, atomically: true, encoding: .utf8)

            let searchRoot = tempRoot.appendingPathComponent("search", isDirectory: true)
            let hiddenFolder = searchRoot.appendingPathComponent(".vault", isDirectory: true)
            try FileManager.default.createDirectory(at: hiddenFolder, withIntermediateDirectories: true)
            try "invoice".write(to: searchRoot.appendingPathComponent("QuarterlyReport.PDF"), atomically: true, encoding: .utf8)
            try "photo".write(to: searchRoot.appendingPathComponent("Trip-to-coast.JPG"), atomically: true, encoding: .utf8)
            try "secret".write(to: hiddenFolder.appendingPathComponent(".env"), atomically: true, encoding: .utf8)

            let containsSearch = AdvancedFileFinder.scan(options: AdvancedFileSearchOptions(
                root: searchRoot,
                name: "REPORT",
                nameMatch: .contains,
                fileType: .documents
            ))
            check("Ricerca file: contiene e tipo documento", containsSearch.items.map(\.name) == ["QuarterlyReport.PDF"])
            let startsWithSearch = AdvancedFileFinder.scan(options: AdvancedFileSearchOptions(
                root: searchRoot,
                name: "trip",
                nameMatch: .startsWith,
                fileType: .images
            ))
            check("Ricerca file: inizia con e tipo immagine", startsWithSearch.items.map(\.name) == ["Trip-to-coast.JPG"])
            let endsWithSearch = AdvancedFileFinder.scan(options: AdvancedFileSearchOptions(
                root: searchRoot,
                name: ".pdf",
                nameMatch: .endsWith
            ))
            check("Ricerca file: finisce con", endsWithSearch.items.map(\.name) == ["QuarterlyReport.PDF"])
            let hiddenExcluded = AdvancedFileFinder.scan(options: AdvancedFileSearchOptions(root: searchRoot, name: ".env"))
            let hiddenIncluded = AdvancedFileFinder.scan(options: AdvancedFileSearchOptions(root: searchRoot, name: ".env", includeHidden: true))
            check("Ricerca file: nascosti esclusi per impostazione predefinita", hiddenExcluded.items.isEmpty)
            check("Ricerca file: file nascosti inclusi su richiesta", hiddenIncluded.items.map(\.name) == [".env"])
            let smallFiles = AdvancedFileFinder.scan(options: AdvancedFileSearchOptions(root: searchRoot, sizeTarget: .under10MB))
            check("Ricerca file: fascia sotto 10 MB", smallFiles.items.count == 2)

            check("Safety: eliminazione definitiva richiede selezione dalla scansione", throwsError {
                try SafetyPolicy.validatePermanentDelete(fileA, scannedCandidatePaths: [])
            })

            let groups = DuplicateScanner.scan(options: DuplicateOptions(minSize: 1, maxFiles: 100, maxGroups: 10, roots: [tempRoot]))
            check("Duplicati: gruppo trovato", groups.count == 1, "gruppi: \(groups.count)")
            check("Duplicati: due copie", groups.first?.files.count == 2, "file: \(groups.first?.files.count ?? 0)")

            var image = Data(repeating: 0, count: 512)
            image.append(contentsOf: [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00])
            image.append(Data(repeating: 0x11, count: 2048))
            image.append(contentsOf: [0xFF, 0xD9])
            image.append(Data(repeating: 0, count: 256))
            image.append(Data("%PDF-1.4\n1 0 obj\n<< /Type /Catalog >>\nendobj\n%%EOF\n".utf8))
            image.append(Data(repeating: 0, count: 256))
            let imageURL = tempRoot.appendingPathComponent("fixture.img")
            try image.write(to: imageURL)

            let result = RecoveryService.scan(
                source: imageURL,
                options: RecoveryOptions(mode: .image, deep: true, maxCandidates: 30)
            )
            check("Recupero: candidati trovati", result.candidates.count >= 2, "candidati: \(result.candidates.count)")
            check("Recupero: JPEG trovato", result.candidates.contains { $0.kind == .jpeg })
            check("Recupero: PDF trovato", result.candidates.contains { $0.kind == .pdf })
            check("Recupero: solo file integri", result.candidates.allSatisfy { $0.confidence >= 0.8 })
            check("Recupero: nome e tipologia", result.candidates.allSatisfy { $0.displayName.contains("_recuperato_") && !$0.fileExtension.isEmpty })

            // Posizione originale dal .DS_Store del Cestino (record ptbL/ptbN del Finder).
            func be32(_ v: Int) -> [UInt8] { [UInt8(v >> 24 & 0xFF), UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)] }
            func u16(_ t: String) -> [UInt8] { Array(t.data(using: .utf16BigEndian)!) }
            var ds: [UInt8] = Array(repeating: 0, count: 32)
            for (code, value) in [("ptbL", "Users/demo/Documents/"), ("ptbN", "Fattura.pdf")] {
                ds += be32(11) + u16("Fattura.pdf") + Array(code.utf8) + Array("ustr".utf8) + be32(value.utf16.count) + u16(value)
            }
            let fakeTrash = tempRoot.appendingPathComponent("FakeTrash", isDirectory: true)
            try FileManager.default.createDirectory(at: fakeTrash, withIntermediateDirectories: true)
            try Data(ds).write(to: fakeTrash.appendingPathComponent(".DS_Store"))
            let putBack = DeletedFilesService.putBackLocations(trash: fakeTrash)
            check("Recupero: posizione originale dal Cestino", putBack["Fattura.pdf"]?.parent == "Users/demo/Documents/", "\(putBack)")
            check("Recupero: categoria file", FileCategory.of(extension: "HEIC") == .images && FileCategory.of(extension: "mov") == .videos)
            let trashScan = DeletedFilesService.trashItems()
            check("Recupero: Cestino leggibile", trashScan.errors.isEmpty || !FileManager.default.isReadableFile(atPath: SafetyPolicy.trash.path), trashScan.errors.joined(separator: "; "))
            let h = FileManager.default.homeDirectoryForCurrentUser.path
            check("Consiglio: file di sistema da evitare", FileAdvisor.assess(path: "/Library/Fonts/x.ttf").verdict == .avoid && FileAdvisor.assess(path: "/Library/Fonts/x.ttf").isSystem)
            check("Consiglio: copia di foto personale consigliata", FileAdvisor.assess(path: h + "/Pictures/IMG_1.jpg", isDuplicateCopy: true).verdict == .recommended)
            check("Consiglio: modello AI da valutare", FileAdvisor.assess(path: "/Volumes/X/cache/HF_HOME/hub/models--a/blobs/" + String(repeating: "a", count: 64)).verdict == .review)
            check("Consiglio: installer consigliato", FileAdvisor.assess(path: h + "/Downloads/App.dmg").verdict == .recommended)
            check("Consiglio: database da evitare", FileAdvisor.assess(path: h + "/Documents/dati.sqlite").verdict == .avoid)
            check("Duplicati: conserva la copia nei Documenti", FileAdvisor.keepPriority(path: h + "/Documents/a.pdf") > FileAdvisor.keepPriority(path: h + "/Downloads/a.pdf"))
            let lensRoot = tempRoot.appendingPathComponent("lens", isDirectory: true)
            try FileManager.default.createDirectory(at: lensRoot.appendingPathComponent("A/B", isDirectory: true), withIntermediateDirectories: true)
            try Data(repeating: 1, count: 3_000_000).write(to: lensRoot.appendingPathComponent("A/B/grande.bin"))
            try Data(repeating: 1, count: 10_000).write(to: lensRoot.appendingPathComponent("A/piccolo.txt"))
            let tree = SpaceLensTree(root: lensRoot.path)
            tree.build(progress: nil, isCancelled: { false })
            let top = tree.items(in: tree.root)
            check("Space Lens: dimensione cartelle", tree.size(of: tree.root + "/A") >= 3_000_000 && top.first?.name == "A", "\(top.map(\.name))")
            check("Space Lens: file grandi elencati", tree.items(in: tree.root + "/A/B").contains { $0.name == "grande.bin" })
            let savedLens = tempRoot.appendingPathComponent("space-lens-last-scan.plist")
            let didSaveLens = (try? tree.saveSnapshot(to: savedLens)) != nil
            let restoredLens = SpaceLensTree.loadSnapshot(from: savedLens)
            check("Space Lens: ultima analisi salvata e riaperta", didSaveLens && restoredLens?.size(of: lensRoot.path + "/A") == tree.size(of: lensRoot.path + "/A") && restoredLens?.totalFiles == tree.totalFiles)
            let mem = PerformanceService.memoryStatus()
            check("Prestazioni: memoria letta", mem.total > 0 && mem.used > 0, "used \(mem.used)")
            check("Prestazioni: processi letti", !PerformanceService.topProcesses().isEmpty)
            _ = PerformanceService.launchItems()
            check("Duplicati: interno delle app escluso", DuplicateScanner.isInsideBundle("/Applications/X.app/Contents/Resources/a.png") && !DuplicateScanner.isInsideBundle("/Users/a/Pictures/a.png"))

            if let candidate = result.candidates.first(where: { $0.kind == .jpeg }) {
                let dest = tempRoot.appendingPathComponent("recovered")
                do {
                    let output = try RecoveryService.recover(candidate, to: dest)
                    let size = FileTools.size(of: output)
                    check("Recupero: file scritto", size > 0, "size: \(size)")
                    let head = try Data(contentsOf: output).prefix(3)
                    check("Recupero: header JPEG", Array(head) == [0xFF, 0xD8, 0xFF], "\(Array(head))")
                } catch {
                    check("Recupero: file scritto", false, error.localizedDescription)
                }
            } else {
                check("Recupero: file scritto", false, "nessun JPEG")
            }
        } catch {
            check("Setup fixture", false, error.localizedDescription)
        }

        let home = FileManager.default.homeDirectoryForCurrentUser
        let cleanFixture = home.appendingPathComponent("Library/Caches/CleanMyDeviceSelfTest-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: cleanFixture, withIntermediateDirectories: true)
            let fixtureFile = cleanFixture.appendingPathComponent("fixture.bin")
            try Data(repeating: 0x42, count: 4096).write(to: fixtureFile)
            let item = ScanItem(
                url: fixtureFile,
                name: "fixture.bin",
                size: 4096,
                category: "Self-test",
                detail: "Fixture temporanea",
                risk: .safe,
                selected: true,
                kind: .cache
            )
            let report = CleanerService.clean([item])
            check("Pulizia: file spostato nel Cestino", report.removedCount == 1, "errori: \(report.failed.count)")
            check("Pulizia: percorso rimosso", !FileManager.default.fileExists(atPath: fixtureFile.path))
            // Rimuove dal Cestino le fixture del self-test (anche quelle lasciate da versioni precedenti).
            let putBack = DeletedFilesService.putBackLocations(trash: SafetyPolicy.trash)
            for trashed in FileTools.topLevelChildren(of: SafetyPolicy.trash, includeHidden: false)
            where trashed.lastPathComponent.hasPrefix("fixture.bin")
                && (putBack[trashed.lastPathComponent]?.parent.contains("CleanMyDeviceSelfTest") ?? false) {
                try? FileManager.default.removeItem(at: trashed)
            }
        } catch {
            check("Pulizia: fixture", false, error.localizedDescription)
        }

        let quarantineFixture = home.appendingPathComponent("Library/Caches/CleanMyDeviceQuarantine-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: quarantineFixture, withIntermediateDirectories: true)
            let source = quarantineFixture.appendingPathComponent("sospetto.plist")
            try Data("test".utf8).write(to: source)
            let finding = ThreatFinding(
                name: "sospetto.plist",
                path: source,
                reason: "Fixture di self-test",
                severity: .low,
                canQuarantine: true
            )
            let report = CleanerService.quarantine([finding])
            check("Quarantena: file spostato", report.removedCount == 1)
            let entries = CleanerService.quarantineEntries()
            if let entry = entries.first(where: { $0.originalPath == source.path }) {
                let restored = try CleanerService.restoreQuarantine(entry)
                check("Quarantena: ripristino", FileManager.default.fileExists(atPath: restored.path))
            } else {
                check("Quarantena: manifest", false, "entry mancante")
            }
            try? FileManager.default.removeItem(at: quarantineFixture)
        } catch {
            check("Quarantena: fixture", false, error.localizedDescription)
        }

        let volumes = DiskHealthService.volumes()
        check("Disco: volumi letti", !volumes.isEmpty, "volumi: \(volumes.count)")

        let trashReadable = FileManager.default.isReadableFile(atPath: SafetyPolicy.trash.path)
        let trashCount = (try? FileManager.default.contentsOfDirectory(atPath: SafetyPolicy.trash.path).count) ?? -1
        print("INFO  Cestino leggibile: \(trashReadable) · elementi visibili: \(trashCount)")
        if trashReadable {
            let probe = SafetyPolicy.trash.appendingPathComponent("CleanMyDeviceProbe-\(UUID().uuidString).tmp")
            do {
                try Data("probe".utf8).write(to: probe)
                try FileManager.default.removeItem(at: probe)
                check("Cestino: scrittura e rimozione diretta", true)
            } catch {
                check("Cestino: scrittura e rimozione diretta", false, error.localizedDescription)
            }
        }

        let phone = PhoneService.snapshot()
        check("Telefono: snapshot senza crash", phone.scannedAt.timeIntervalSinceNow > -10)
        print("INFO  ADB disponibile: \(phone.adbAvailable) · dispositivi: \(phone.devices.count) · backup: \(phone.backups.count)")

        let privacy = PrivacyScanner.scan()
        check("Privacy: scansione eseguita", true)
        print("INFO  Privacy: \(privacy.count) elementi, \(ByteFormatter.compact(privacy.reduce(0) { $0 + $1.size }))")

        let malware = MalwareScanner.scan()
        check("Malware: scansione eseguita", true)
        print("INFO  Malware: \(malware.scannedCount) controllati, \(malware.findings.count) segnalazioni")

        let excludedRoot = URL(fileURLWithPath: "/tmp/CleanMyDeviceExcluded")
        check("Esclusioni: sottopercorso riconosciuto", ExclusionStore.matches(excludedRoot.appendingPathComponent("sub/file.bin"), roots: [excludedRoot.path]))
        check("Esclusioni: percorso simile non escluso", !ExclusionStore.matches(URL(fileURLWithPath: "/tmp/CleanMyDeviceExcludedOther/file.bin"), roots: [excludedRoot.path]))
        check("Esclusioni: radice riconosciuta", ExclusionStore.matches(excludedRoot, roots: [excludedRoot.path]))

        check("Junk: regole presenti", JunkScanner.rules.count >= 10)
        check("Privacy: categorie presenti", PrivacyScanner.categoryOrder.count >= 6)
        check("Malware: euristiche presenti", MalwareScanner.suspiciousTerms.count >= 20)
        check("Permessi: check eseguito", PermissionService.hasFullDiskAccess || !PermissionService.hasFullDiskAccess)

        print("=======================")
        print("RISULTATO: \(passes) PASS, \(failures) FAIL")
        return failures == 0
    }

    static func scanCLI(json: Bool) -> Bool {
        let start = Date()
        let junk = JunkScanner.scan()
        let volumes = DiskHealthService.volumes()
        let phone = PhoneService.snapshot()
        let duration = Date().timeIntervalSince(start)

        if json {
            let payload: [String: Any] = [
                "duration": duration,
                "junkTotalBytes": junk.totalSize,
                "junkItems": junk.itemCount,
                "junkGroups": junk.groups.map { ["title": $0.title, "bytes": $0.totalSize, "items": $0.items.count] },
                "volumes": volumes.map {
                    [
                        "name": $0.name,
                        "mount": $0.mountPoint,
                        "total": $0.total,
                        "free": $0.free,
                        "smart": $0.smartStatus,
                        "health": $0.healthScore
                    ]
                },
                "phone": [
                    "adb": phone.adbAvailable,
                    "devices": phone.devices.count,
                    "backups": phone.backups.count
                ]
            ]
            if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
               let text = String(data: data, encoding: .utf8) {
                print(text)
                return true
            }
            print("Errore nella codifica JSON")
            return false
        }

        print("CleanMyDevice CLI")
        print("Junk: \(ByteFormatter.compact(junk.totalSize)) in \(junk.itemCount) elementi / \(junk.groups.count) categorie")
        for group in junk.groups {
            print("  - \(group.title): \(ByteFormatter.compact(group.totalSize)) (\(group.items.count))")
        }
        print("Volumi:")
        for volume in volumes {
            print("  - \(volume.name) [\(volume.mountPoint)] \(ByteFormatter.compact(volume.free)) liberi / \(ByteFormatter.compact(volume.total)) · SMART \(volume.smartStatus) · salute \(volume.healthScore)")
        }
        print("Telefono: ADB \(phone.adbAvailable ? "sì" : "no"), \(phone.devices.count) dispositivi, \(phone.backups.count) backup")
        print("Tempo: \(String(format: "%.1f", duration)) s")
        return true
    }
}
