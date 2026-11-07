# CleanMyDevice — Documento di progettazione

> Versione 1.0 — 6 novembre 2026
> Autore: sviluppo assistito (clean-room)
> Cartella progetto: `/Volumes/Acasis SSD 1/python_script/Antigravity/CleanMyDevice`
> Piano operativo e gap analysis: [`NEXT_STEPS.md`](NEXT_STEPS.md)

---

## 1. Visione

CleanMyDevice è un'app macOS unica per **manutenzione, pulizia, protezione e recupero dati** su Mac, iPhone/iPad e Android. Unisce in un solo prodotto le funzioni che oggi richiedono CleanMyMac 5 (pulizia e protezione del Mac) e Disk Drill 6 (recupero dati e diagnostica dischi), aggiungendo la gestione dei dispositivi mobili collegati.

Obiettivo esperienziale: **un solo Smart Scan**, un solo linguaggio visivo, un solo posto dove vedere spazio recuperabile, rischi, salute del disco e dispositivi collegati.

### Principi

1. **Sicurezza prima di tutto** — nessuna cancellazione definitiva senza conferma esplicita; preferenza assoluta per il Cestino; allowlist di percorsi; niente `sudo`; niente scritture su volumi di sistema.
2. **Trasparenza** — ogni elemento mostra percorso, dimensione, categoria e livello di rischio. L'utente seleziona cosa pulire.
3. **Reversibilità** — pulizia verso Cestino, quarantena per i malware, log locale delle operazioni.
4. **Nativo** — shell AppKit con WKWebView e backend Swift: accesso diretto ai file, finestra macOS autentica e controllo visivo preciso senza runtime esterni.
5. **Clean-room** — funzionalità ispirate a prodotti pubblicamente documentati; nessun codice, asset, icona, stringa o marchio copiato da CleanMyMac o Disk Drill.
6. **Privacy** — nessun dato lascia il Mac; nessuna telemetria; log solo locale.

### Non-obiettivi della v1

- Non è un antivirus con definizioni cloud: è un rilevatore euristico di adware/PUP e persistence.
- Non è un tool di partizionamento o formattazione: non scrive mai sulla struttura del disco.
- Non bypassa FileVault, SIP, TCC o le protezioni di iOS.
- Non promette il recupero di ogni file: il recupero APFS completo richiede accesso raw e fasi successive.
- Non gestisce Windows/Linux come host (roadmap).

---

## 2. Analisi dei riferimenti

### 2.1 CleanMyMac 5.7.3 (MacPaw) — inventario funzionale

Ricavato da bundle installato, Info.plist, localizzazioni pubbliche e documentazione del produttore. Nessun codice o asset è stato copiato.

| Area | Funzioni osservate | Priorità CleanMyDevice |
| --- | --- | --- |
| Smart Care | scansione unica, punteggio, pulizia guidata | P0 |
| System Junk | cache utente, log, cestino, residui, backup iOS, dati sviluppatore | P0 |
| Large & Old Files | file grandi, vecchi, filtri, anteprima | P0 |
| Duplicates | duplicati per contenuto, selezione automatica | P0 |
| Applications | inventario app, dimensioni, disinstallazione con residui | P0 |
| Privacy | cache e cronologie browser, recenti, clipboard | P0 |
| Malware Removal | scansione adware/PUP, quarantena | P0 |
| Protection | monitoraggio persistente, notifiche | P1 |
| Performance | manutenzione, login item, agenti di avvio | P1 |
| Space Lens | mappa visiva dello spazio | P2 |
| Shredder | cancellazione sicura | P2 (solo con avvisi) |
| Menu bar / scheduler | pulizia pianificata | P2 |

### 2.2 Disk Drill 6.3 (CleverFiles) — inventario funzionale

Ricavato da bundle, nib e documentazione pubblica.

| Area | Funzioni osservate | Priorità CleanMyDevice |
| --- | --- | --- |
| Recovery | scansione rapida/profonda, anteprima, filtri, sessioni | P0 (carving su immagini/cartelle) |
| Disks | dischi fisici, volumi, RAID, NAS/SSH, Time Machine | P1 |
| Health | S.M.A.R.T., bad block, diagnostica | P0 (S.M.A.R.T. via diskutil) |
| Backup | byte-to-byte, SHA-256 | P1 |
| Duplicates / Cleanup | duplicati e spazio | P0 (condiviso con modulo Duplicati) |
| iOS | foto, messaggi, contatti, calendari, note, cronologia | P1 (backup locali) |
| Android | disco, file, media | P0 (ADB) |
| Data protection | recupero continuo, snapshot | P2 |
| Boot disk / installer | piano sicuro | P2 |

### 2.3 Telefono

- **Android**: ADB è già installato sulla macchina di sviluppo. Possiamo leggere storage, cartelle principali, file grandi, fare backup di foto/video e trimming delle cache con comandi shell documentati.
- **iOS**: la scansione diretta richiede `libimobiledevice` e il consenso "Fidati di questo computer". In assenza, l'app rileva il dispositivo via USB, mostra i backup locali e guida l'utente. Nessun bypass di passcode/criptografia.
- **Regola**: sui telefoni si copia prima, si cancella solo su selezione esplicita; mai cancellare dati di sistema.

---

## 3. Requisiti

### 3.1 Funzionali (MVP v1)

**Mac**
- RF-M1 Scansione Smart con progresso, annullamento e riepilogo.
- RF-M2 System Junk con categorie, dimensioni, rischio e selezione.
- RF-M3 File grandi/vecchi con soglie configurabili e azioni Finder/Cestino.
- RF-M4 Duplicati con hash SHA-256, gruppi, selezione conservativa.
- RF-M5 Inventario applicazioni, dimensione, versione, disinstallazione nel Cestino.
- RF-M6 Privacy: cache browser e recenti, con distinzione "sicuro" / "da rivedere".
- RF-M7 Malware: scansione LaunchAgents/Daemons e plugin sospetti, quarantena.
- RF-M8 Salute disco: capacità, spazio purgeable, S.M.A.R.T., FileVault.
- RF-M9 Pulizia con conferma, Cestino, log e riepilogo spazio liberato.
- RF-M10 Self-test CLI e modalità JSON per verifica automatica.
- RF-M11 Onboarding guidato su permessi, sicurezza e primo scan.
- RF-M12 Esclusioni persistenti applicate da scanner e cleaner.
- RF-M13 Quarantena con manifest e ripristino nella posizione originale o in Download.

**Dispositivi**
- RF-D1 Rilevamento Android via ADB; storage, modello, versione, cartelle principali.
- RF-D2 Backup foto/video Android in una cartella locale scelta.
- RF-D3 Trim cache Android con conferma e report.
- RF-D4 Rilevamento iOS via USB; backup locali con dimensioni e date.
- RF-D5 Eliminazione backup iOS obsoleti (Cestino) con conferma.

**Recupero**
- RF-R1 Scansione di cartelle e immagini disco (`.dmg`, `.img`, `.iso`, `.raw`) con carving di JPEG, PNG, GIF, PDF, ZIP, MP4, SQLite.
- RF-R2 Anteprima metadati, offset, dimensione stimata, confidenza.
- RF-R3 Recupero dei candidati in una destinazione separata, senza scrivere sulla sorgente.
- RF-R4 Avviso esplicito sui limiti APFS/TRIM e necessità di accesso raw per il recupero completo.

### 3.2 Non funzionali

- Avvio a freddo < 2 s; UI a 60 fps durante scansioni (lavoro su background).
- Scansione cache: usare `du` per directory grandi, con limiti e cancellazione.
- Nessun crash su percorsi protetti/TCC: errori raccolti e mostrati.
- Build riproducibile con `./build.sh`; nessuna dipendenza esterna obbligatoria.
- Funziona offline. Log in `~/Library/Logs/CleanMyDevice.log`.
- Accessibilità: etichette VoiceOver, contrasto, target ≥ 28 pt, navigazione da tastiera.

---

## 4. Architettura

```
┌──────────────────────────────────────────────────────────────┐
│              AppKit + WKWebView (macOS 14+)                  │
│  Sidebar · Dashboard · Module Views · Modal · Toast (HTML/CSS)│
│                  WebBridge (JS ⇄ Swift)                       │
└───────────────────────────┬──────────────────────────────────┘
                            │ comandi JSON / snapshot di stato
┌───────────────────────────▼──────────────────────────────────┐
│                         Backend                               │
│  coda background · progresso · cancellazione ·errori · stato   │
└───────┬─────────┬─────────┬─────────┬─────────┬──────────────┘
        │         │         │         │         │
   JunkScanner LargeFiles Duplicates Apps   Privacy
        │         │         │         │         │
   MalwareScanner DiskHealth PhoneService RecoveryService
        │
┌───────▼──────────────────────────────────────────────────────┐
│ Core: Shell · FileSize · Hash · SafetyPolicy · Models · Log   │
└───────────────────────────┬──────────────────────────────────┘
                            │
        FileManager · Process · CryptoKit · diskutil · adb · system_profiler
```

### 4.1 Moduli

| Modulo | Responsabilità | Dipendenze |
| --- | --- | --- |
| `AppDelegate` | finestra AppKit, menu, caricamento UI, snapshot diagnostici | WebKit |
| `WebBridge` | canale JSON JS ⇄ Swift, invio stato/eventi | WebKit |
| `Backend` | stato applicativo, comandi UI, orchestrazione | scanner, cleaner |
| `JunkScanner` | regole allowlist, dimensioni, rischio | Shell, Safety |
| `LargeFilesScanner` | enumerazione home con soglie | FileManager |
| `DuplicateScanner` | grouping per size + SHA-256 | CryptoKit |
| `ApplicationScanner` | bundle .app, size, metadati, icone | Bundle/FileManager |
| `PrivacyScanner` | cache/cronologie browser e recenti | FileManager |
| `MalwareScanner` | LaunchAgents/Daemons, euristiche, quarantena | Shell/plist |
| `DiskHealthService` | volumi, capacità, SMART | diskutil |
| `PhoneService` | ADB, USB iOS, backup locali | adb, system_profiler |
| `RecoveryService` | carving su immagini/cartelle | FileHandle |
| `CleanerService` | Cestino, quarantena, log | NSWorkspace/FileManager |
| `SafetyPolicy` | allowlist e protezione percorsi | — |

### 4.2 Scelte tecnologiche

- **AppKit + WKWebView**: finestra e ciclo di vita nativi, interfaccia HTML/CSS/JS inclusa nel bundle per un controllo visivo preciso; il backend Swift resta l'unico a toccare file e processi. Nessun runtime o server esterno.
- **Icone 3D originali**: modellate e renderizzate con Blender 5.2, poi ottimizzate in `Resources/web/icons`; script riproducibile in `Tools/`.
- **SPM non necessario**: compilazione diretta con `swiftc` e bundle `.app` generato da `build.sh`, come nel progetto di riferimento dell'utente.
- **Nessuna dipendenza di terze parti**: CryptoKit per SHA-256, `Process` per `diskutil`/`adb`/`mdls`.
- **Concorrenza**: `DispatchQueue.global` + callback su main; Swift 5 language mode per compatibilità.
- **Persistenza**: stato in memoria; log locale su file. Nessun dato sensibile viene conservato o inviato.
- **Distribuzione**: build locale ad-hoc firmata (`codesign -s -`), hardened runtime opzionale in fase 2.

---

## 5. Modello dati (estratto)

```swift
enum ModuleKind { case smart, junk, largeFiles, duplicates, applications,
                       privacy, malware, diskHealth, phone, recovery }

enum RiskLevel { case safe, review, protected }

struct ScanItem: Identifiable {
    let id: UUID
    var url: URL
    var name: String
    var size: Int64
    var category: String
    var detail: String
    var risk: RiskLevel
    var selected: Bool
    var kind: ItemKind // file, directory, app, browserData, launchAgent, backup
}

struct JunkGroup { let title, icon, color; var items: [ScanItem] }

struct DuplicateGroup: Identifiable {
    let id: UUID
    let hash: String
    let size: Int64
    var files: [URL]
    var keep: URL
}

struct AppInfo: Identifiable { let bundleID, name, version; let url; let size; let lastUsed }

struct ThreatFinding: Identifiable { let severity; let name; let path; let reason; let canQuarantine }

struct VolumeInfo { name, mountPoint, total, free, smart, fileVault, solidState }

struct PhoneDevice { platform, name, model, osVersion, serial, storageTotal, storageFree, connected }
```

---

## 6. Regole di sicurezza

### 6.1 Allowlist di pulizia

Solo percorsi sotto:

- `~/Library/Caches`
- `~/Library/Logs`
- `~/Library/Developer/Xcode/DerivedData`
- `~/Library/Developer/Xcode/iOS DeviceSupport`
- `~/Library/Developer/CoreSimulator/Caches`
- `~/Library/Saved Application State`
- `~/.Trash` (svuotamento esplicito)
- cache browser note
- file selezionati dall'utente in Large Files / Duplicati / App

### 6.2 Divieti assoluti

- `/`, `/System`, `/Library`, `/usr`, `/bin`, `/sbin`, `/private`, `/Applications` (la root), la home stessa, `~/Library` stessa.
- File di sistema, kext, profili di configurazione, certificati, keychain, database Mail/Foto.
- Uso di `sudo`, `rm -rf` su percorsi non verificati, scrittura su dispositivi raw.

### 6.3 Livelli di rischio

- **safe**: cache rigenerabili, log, DerivedData — preselezionati.
- **review**: archivi Xcode, backup iOS, cronologie browser, cache app — non preselezionati.
- **protected**: mai selezionabili, mostrati solo informativamente.

### 6.4 Cancellazione

1. `SafetyPolicy.validate(url)` + risoluzione symlink.
2. `FileManager.trashItem` (o `removeItem` solo per il Cestino, con doppia conferma).
3. Verifica esito, aggiornamento spazio, log.
4. In caso di errore: nessun retry distruttivo, messaggio all'utente.

### 6.5 Quarantena malware

- Sposta il file sospetto in `~/Library/Application Support/CleanMyDevice/Quarantine/<timestamp>/`.
- Non esegue, non carica, non cancella binari di sistema.
- Per i LaunchAgent: sposta il plist, così non viene ricaricato al login.
- Log e possibilità di ripristino manuale.

---

## 7. UI / Design system

### 7.1 Ispirazione

L'ispirazione è lo **stile** di CleanMyMac 5: sidebar scura traslucida, area contenuti chiara con gradienti pastello, card arrotondate, anello di scansione, icone colorate, tipografia SF Pro Rounded. Non vengono riutilizzati asset, icone, suoni, testi o marchi.

### 7.2 Palette

| Token | Valore |
| --- | --- |
| `ink` | #17171C |
| `sidebar` | #1C1C22 (85% opacità) |
| `canvasTop` | #F8F6FF |
| `canvasBottom` | #EAF3FF |
| `violet` | #7C5CFC |
| `pink` | #FF5FA2 |
| `cyan` | #38C6F4 |
| `mint` | #35D6A4 |
| `amber` | #FFB84D |
| `danger` | #FF5D5D |
| `card` | #FFFFFF a 72% |
| `stroke` | #FFFFFF a 55% |

### 7.3 Tipografia

- Display: SF Pro Rounded, 34–40 pt, semibold.
- Titoli: 22–28 pt, semibold.
- Corpo: 13–15 pt, regular.
- Label: 11–12 pt, medium, tracking 0.4.
- Numeri: monospaced digit per dimensioni e percentuali.

### 7.4 Struttura

- Finestra 1180×760, min 1000×680, title bar nascosta, sfondo traslucido.
- Sidebar 236 pt: logo, Smart Scan, sezioni, card spazio, footer.
- Contenuto: header 72 pt, scroll, padding 28–32.
- Card: raggio 22, ombra morbida, bordo chiaro, hover con elevazione.
- Anello scan: 220–260 pt, gradiente viola→rosa→ciano, animazione fluida, percentuale al centro.
- Micro-animazioni: spring 0.35–0.5, shimmer durante scansione, transizioni opacity/scale.
- Moduli: griglia 3 colonne adattiva; su finestre strette 2.

### 7.5 Flussi principali

1. **Smart Scan**: apertura → CTA "Scansiona" → anello animato → riepilogo per categoria → "Pulisci selezionati" → conferma → risultato.
2. **Modulo**: sidebar → header con descrizione → "Scansiona" → lista con checkbox → barra azioni sticky → conferma.
3. **Telefono**: collega USB → autorizza debug/fidati → card dispositivo → analisi → backup/trim → report.
4. **Recupero**: scegli sorgente → profondità → scansione → filtri → selezione → destinazione → recupero.

---

## 8. Feature parity e roadmap

### Fase 1 — MVP (questa build)

- Dashboard, Smart Scan, System Junk, Large Files, Duplicati, Applicazioni, Privacy, Malware, Salute disco.
- Pulizia su Cestino con conferma e log.
- Android via ADB (analisi, backup foto, trim cache).
- iOS: rilevamento USB e gestione backup locali.
- Recupero: carving su cartelle e immagini disco.
- Self-test CLI e build `.app`.

### Fase 2 — Parity avanzata

- Space Lens visuale, monitoraggio protezione in background, login item/launch agents con `launchctl`.
- Pulizia Mail attachments e residui app con regole più profonde.
- iOS: `libimobiledevice` per foto/contatti/note da backup; backup incrementale.
- Recupero APFS raw con accesso privilegiato controllato, sessioni, filtri, anteprima completa.
- Backup byte-to-byte con SHA-256, bad block, RAID/NAS/SSH.
- Scheduler e menu bar.

### Fase 3 — Piattaforma

- Windows/Linux host, Android companion, report multi-device, crittografia dei backup, notarizzazione.

---

## 9. Test e verifica

- **Unit-like self-test** (`--self-test`): regole sicurezza, formattazione, hash, scansione junk, duplicati su fixture, carving su immagine sintetica, parsing diskutil, ADB assente.
- **Build test**: `./build.sh` senza warning bloccanti.
- **Manual QA**: permessi negati, directory vuote, file bloccati, dispositivo assente, annullamento a metà.
- **Safety test**: tentativi di pulizia su `/`, home, `~/Library`, symlink a `/System` → devono fallire.
- **Performance**: scansione cache < 5 s su una home tipica; UI reattiva.
- **Accessibilità**: VoiceOver su tutte le card e i bottoni.

### Criteri di accettazione MVP

1. L'app si compila e si avvia come bundle `.app`.
2. Smart Scan produce categorie con dimensioni reali e non crasha su TCC.
3. La pulizia sposta nel Cestino e riporta lo spazio liberato.
4. Le regole di sicurezza bloccano i percorsi vietati.
5. Android viene rilevato se collegato e autorizzato; in assenza mostra istruzioni.
6. Il recupero trova e salva almeno un JPEG/PDF da un'immagine di test.
7. Nessuna rete, nessun dato inviato all'esterno.

---

## 10. Rischi e mitigazioni

| Rischio | Impatto | Mitigazione |
| --- | --- | --- |
| TCC/Full Disk Access limita le scansioni | risultati parziali | banner permessi, errori espliciti, cartelle utente |
| Cancellazione accidentale | perdita dati | Cestino, conferma, risk level, allowlist |
| APFS/TRIM rende irrecuperabili i file | aspettative | messaggio chiaro, carving su immagini, fase 2 raw |
| adb assente o device non autorizzato | modulo vuoto | detezione tool, istruzioni, stato connessione |
| App firmata ad-hoc | Gatekeeper | build locale, istruzioni `xattr`, firma Developer ID in fase 2 |
| Marchi di terzi | legale | nome diverso, asset originali, clean-room documentata |
| Scansioni lente su home grandi | UX | limiti, `du`, background, annullamento |

---

## 11. Struttura del repository

```
CleanMyDevice/
├── DESIGN.md
├── README.md
├── build.sh
├── run.sh
├── Sources/
│   ├── AppKit/       # main, AppDelegate, WebBridge
│   ├── Backend/      # stato, comandi, orchestrazione
│   ├── Core/         # modelli, sicurezza, shell, formati
│   ├── Services/     # scanner, telefono, recupero, cleaner
│   └── App/          # self-test CLI
├── Resources/
│   ├── web/          # index.html, styles.css, app.js
│   └── AppIcon.icns
├── Docs/             # screenshot dell'app
└── Tools/
    └── IconGen.swift
```

## 12. Build e uso

```bash
./build.sh          # produce CleanMyDevice.app
open CleanMyDevice.app
./CleanMyDevice.app/Contents/MacOS/CleanMyDevice --self-test
./CleanMyDevice.app/Contents/MacOS/CleanMyDevice --scan-cli --json
```

---

## 13. Stato implementazione (v1.1)

- [x] Smart Scan, Junk, File grandi, Duplicati, Applicazioni, Privacy, Malware, Disco.
- [x] Telefono Android/iOS backup; Recupero carving; pulizia con Cestino.
- [x] Onboarding, esclusioni persistenti, quarantena con ripristino.
- [x] UI 1.1 con icone 3D originali, card glass, anello con orbite e onboarding illustrato.
- [x] CI, self-test (30 PASS) e build `.app` firmata ad-hoc.
- [ ] Notarizzazione, aggiornamenti firmati, localizzazione, accessibilità completa.
- [ ] Space Lens, Performance, Protection continua, APFS raw, HFS+/NTFS/exFAT.

Vedi [`NEXT_STEPS.md`](NEXT_STEPS.md) per il piano operativo completo.

---

## 14. Nota clean-room e legale

CleanMyDevice è un progetto indipendente. Non contiene codice, binari, risorse grafiche, icone, suoni, testi o marchi di CleanMyMac, Disk Drill o MacPaw/CleverFiles. L'analisi dei bundle installati è servita esclusivamente a costruire una mappa delle funzionalità pubblicamente osservabili. L'interfaccia è ispirata a convenzioni di design generali (sidebar, card, anello di scansione) e usa esclusivamente SF Symbols e grafica generata dal progetto. L'utente è responsabile di possedere le licenze dei software di riferimento e di usare l'app su dispositivi propri o autorizzati. Nessuna funzione aggira licenze, DRM, FileVault, SIP o protezioni dei dispositivi.
