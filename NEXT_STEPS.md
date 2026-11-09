# CleanMyDevice — Cosa manca e prossimi passi

> Aggiornato: 9 novembre 2026
> Stato: **v1.6.1 — aggiunta scansione raw APFS/HFS+ in sola lettura con destinazione obbligatoria su disco fisico diverso**
> Riferimenti: CleanMyMac 5.7.3, Disk Drill 6.3, REA (morluto/rea)

---

## ▶︎ Da fare adesso (in ordine)

> Lista breve e operativa. Il dettaglio completo è nelle sezioni sotto.

1. **Build v1.6.1** ✅ — compilata, firmata con l’identità locale stabile; self-test **57 PASS / 0 FAIL**. Aggiornati gli screenshot di Ricerca file e Recupero file. La verifica visiva interattiva resta da fare quando il Mac è sbloccato.
2. **Accesso completo al disco** — manca ancora sul Mac. Va abilitato dall’utente in Impostazioni di Sistema → Privacy e sicurezza → Accesso completo al disco, poi riavviare l’app. macOS non permette di preconcederlo durante una normale installazione. Recupero file, Ricerca file e Utility Disco hanno un collegamento diretto alle impostazioni.
3. **Privilegi amministratore per funzione** ✅ — Ricerca file può chiedere la password e leggere come amministratore in sola lettura; Recupero file chiede la password solo dopo un errore di accesso e riprova sul Cestino; ripristino, Utility Disco, manutenzione e azioni di sistema richiedono l’autorizzazione macOS quando serve. L’app grafica resta sempre nella sessione utente; Accesso completo al disco resta separato.
4. **Prova reale delle azioni** (non automatizzabili senza toccare dati veri): Svuota Cestino, "Rimetti al suo posto", disattiva/riattiva un elemento di avvio utente, una manutenzione con password e formattazione/partizionamento solo su un disco di prova vuoto.
4. **Centro errori** ✅ — pannello unico per permessi mancanti, cartelle non leggibili e operazioni fallite, con apertura diretta del log.
5. **File grandi: filtri** ✅ — soglia regolabile (50 MB–5 GB) e filtri per ultima apertura (6/12 mesi). I file senza data di accesso restano esclusi dai filtri per età. L’ordinamento per data resta da fare.
6. **Duplicati: anteprime** ✅ — confronto affiancato per foto e video prima di scegliere, verificato nell’app con anteprime caricate. Mostra fino a quattro copie per gruppo; per i video usa un fotogramma a 1 secondo.
7. **Space Lens: analisi completa di Macintosh HD** e memoria dell'ultima analisi. Implementati Macintosh HD come radice predefinita e salvataggio/ripristino della mappa. Verifica reale e screenshot restano da rifare: la scansione si è fermata a 9/11 cartelle per oltre 12 minuti; il Mac si è bloccato prima della verifica finale.
8. **Protezione**: scansione pianificata + notifiche (agente in background opzionale) (P1, L).
9. **Malware**: rimozione completa con `launchctl bootout` + quarantena, regole aggiornabili da file locale (P1, L).
10. **Dark mode** (P1, M). Lingua automatica/manuale italiano-inglese aggiunta in v1.3.
11. **Menu bar** ✅ — icona app e popover verificati sul Mac; resta disponibile a finestra principale chiusa. Mostra spazio, memoria, pressione, processo più attivo, permessi, dischi esterni, ultimo controllo malware e Smart Scan rapido. Screenshot: `Docs/menuBar.png`. Il controllo malware è manuale, senza monitoraggio continuo.
12. **Recupero da schede SD/USB**: parser FAT/exFAT, voci di directory e nomi originali (P1, XL). La scansione raw attuale si limita ad APFS/HFS+ montati.

13. **Utility Disco** ✅ — formattazione e creazione di 2–3 partizioni sui soli dischi esterni fisici; blocco del disco di avvio e di quello che ospita l’app, conferma digitando l’identificativo, password amministratore richiesta da macOS.
14. **Duplicati** ✅ — selezione manuale del singolo file duplicato. Il comando di gruppo seleziona solo le copie raccomandate e non tocca la cartella che le contiene.
15. **Monitor processi** ✅ — tabella aggiornata ogni 5 secondi e ordinabile cliccando sulle intestazioni; include processo, PID/PPID, CPU, memoria residente/virtuale, utente, stato e durata. GPU mostra N/D perché il campionamento per processo di macOS richiede privilegi amministratore. Terminazione confermata e limitata ai processi dell'utente, con protezione dei componenti essenziali di macOS.

Fuori ambito per scelta: notarizzazione e account Apple Developer (app solo locale).

---

## 0. Sintesi esecutiva

CleanMyDevice oggi è un **MVP reale**, non un mockup: scansiona il Mac, mostra risultati veri, sposta nel Cestino, mette in quarantena, legge S.M.A.R.T., rileva Android via ADB, analizza backup iOS e offre recupero da Cestino, backup, immagini e carving raw APFS/HFS+.

Non è ancora un sostituto completo di CleanMyMac + Disk Drill. La differenza principale non è l'interfaccia: sono **profondità di scansione, privilegi controllati, database di regole, recupero filesystem, protezione continua, aggiornamenti e rifinitura**.

Stima realistica per arrivare a una **parità funzionale percepita**: 3–5 mesi di lavoro di una persona con assistenza AI, oppure 6–10 settimane con 2–3 sviluppatori. La parità 1:1 assoluta non è un obiettivo ragionevole: i due prodotti di riferimento hanno anni di sviluppo, helper privilegiati, database proprietari, ricerca sul recupero dati e design team dedicati.

---

## 1. Cosa funziona già (v1.1)

Novità rispetto alla prima build:

- [x] Onboarding guidato con spiegazione dei permessi e della sicurezza.
- [x] Esclusioni persistenti ("non toccare mai") applicate a scanner e cleaner.
- [x] Quarantena con manifest e ripristino nella posizione originale o in Download.
- [x] Icone 3D originali generate con Blender 5.2, integrate in card e header.
- [x] UI 1.1: sidebar glossy, card glass, anello con orbite, gradienti, micro-animazioni.
- [x] CI (`Tests/run-tests.sh` + GitHub Actions) e 30 self-test PASS.
- [x] 3D icon build riproducibile (`Tools/build_3d_icons.sh`).
- [x] Hotfix **Svuota Cestino**: diagnosi permessi, messaggio esplicito e fallback Finder.
- [x] Hotfix **Salute disco** su macOS 26: path `diskutil`, spazio APFS, file system, S.M.A.R.T., FileVault e tipo volume.
- [x] Hotfix **finestra trascinabile** con drag strip nativo sopra la WebView.
- [x] Hotfix **permessi live**: ricontrollo al ritorno da Impostazioni, pulsante Ricontrolla e **Riavvia app** per applicare TCC; il banner sparisce quando il permesso è attivo.
- [x] Verifica drag reale della finestra con evento mouse sintetico: la finestra si sposta.
- [x] **File grandi** su tutte le cartelle home + volumi esterni + Musica via Spotlight, senza accesso diretto alla Media Library.
- [x] **Duplicati** su home + volumi esterni, filtro Trash/Library/Music, hashing campionato per file >64 MB, copie non preselezionate.
- [x] **Space Lens**: mappa a ciambella interattiva con drill-down, percorso a briciole, elenco con percentuali, consigli per cartella (cache rigenerabili, dati app, cartelle personali), spostamento nel Cestino; analisi di Inizio, di ogni disco o di una cartella a scelta. La mappa viene salvata localmente e ripristinata all'avvio. Home (900 mila file, 98 GB) misurata in ~17 s con scansione parallela; l'analisi completa di Macintosh HD resta da validare.
- [x] **Prestazioni**: memoria usata/compressa/swap e pressione reale, app che usano più memoria con "Chiudi", elementi di avvio (LaunchAgents/Daemons) con consiglio, rilevamento orfani, disattiva/riattiva (password per quelli di sistema), rimozione degli orfani utente; manutenzione: DNS, "Apri con", Spotlight, snapshot locali, Quick Look, Dock/Finder.
- [x] **Sidebar compatta** per finestre basse (più voci senza tagliare il riquadro del disco).
- [x] **Consigli sui file** (File grandi e Duplicati): sistema/personale, "Consigliato rimuovere / Da valutare / Meglio evitare" con motivazione, filtri, selezione dei soli consigliati, avviso in conferma, scelta intelligente della copia da conservare.
- [x] **Firma locale stabile**: i permessi TCC (Accesso completo al disco, Apple Music) non vengono più richiesti a ogni build.
- [x] **Recupero file riprogettato**: solo file eliminati realmente recuperabili, con nome, tipologia e data; Cestino di tutti i dischi con posizione originale (".DS_Store" del Finder) e "Rimetti al suo posto"; Time Machine / snapshot APFS; carving solo con fine verificata; filtri per periodo, tipologia e nome.
- [x] **Scansione raw APFS/HFS+**: helper amministratore monouso, apertura raw in sola lettura, mappatura a blocchi (senza assumere che macOS restituisca lunghezze degli extent), carving di firme supportate e recupero su disco fisico diverso. I file compressi non esposti da macOS vengono saltati e segnalati. Non è un parser APFS completo: risultati senza nomi originali, da verificare; cifratura, TRIM e frammentazione possono impedire il recupero.
- [x] **Duplicati su tutti i dischi e tutti i tipi di file**: scelta dischi, dimensione minima, filtri per tipo/disco, paginazione, esclusione dell'interno delle app.
- [x] **Flicker UI**: rimossa l'animazione di pagina a ogni render, ridotta la sfocatura, eliminati render doppi dopo le scansioni.
- [x] **Ricerca file avanzata**: cartella scelta, nome contiene/inizia/finisce con, tipo, fasce dimensionali, file nascosti e apertura nel Finder; scansione in sola lettura.
- [x] **Lingua app**: rilevamento automatico dalla lingua di macOS, selezione italiano/inglese nelle Impostazioni e localizzazione dell'interfaccia.
- [x] **Monitor processi**: elenco per PID con CPU, memoria residente/virtuale, utente, processo padre, stato e durata; aggiornamento automatico, ricerca, ordinamento e terminazione confermata con protezione dei processi di sistema.

| Area | Stato |
| --- | --- |
| Smart Scan | Cache, file grandi, privacy, malware, dischi in un unico flusso |
| System Junk | Cache utente, log, Cestino, Xcode, supporto iOS, backup iOS, Mail Downloads, npm/pnpm |
| File grandi | Soglia 50 MB–5 GB, filtri ultima apertura 6/12 mesi, home + volumi esterni + Musica via Spotlight, Finder, Cestino |
| Ricerca file | Home o cartella/disco scelto, nome, tipo, fasce di dimensione, nascosti, Finder |
| Lingua | Automatico da macOS oppure selezione Italiano/English nelle Impostazioni |
| Duplicati | SHA-256 su home + esterni, campione per file >64 MB, copie non preselezionate, anteprime affiancate foto/video |
| Applicazioni | Inventario, icone reali, dimensioni, ultimo uso, residui, disinstallazione |
| Privacy | Safari, Chrome, Brave, Edge, Arc, Firefox, recenti macOS |
| Malware | Euristiche LaunchAgents/Daemons, plugin, estensioni, quarantena locale |
| Salute disco | Capacità, purgeable, S.M.A.R.T., FileVault, volumi |
| Telefono | Android ADB (storage, cartelle, backup foto, trim cache), iOS USB/backup |
| Recupero | Cestino di tutti i dischi, Time Machine/snapshot APFS, carving immagini e raw APFS/HFS+ con autorizzazione; destinazione su altro disco fisico |
| UI | Sidebar scura, hero con anello, card glass, icone 3D, orbite, gradienti, micro-animazioni |
| Sicurezza | Allowlist, Cestino, conferme, privilegi solo su richiesta macOS, niente rete, log locale |
| Test | 57 self-test PASS (Space Lens, memoria e processi inclusi), inclusi carving verificato, "Rimetti al suo posto", categorie e filtri per età |

---

## 2. Gap vs CleanMyMac 5

Legenda: **P0** = necessario per un prodotto usabile; **P1** = parità percepita; **P2** = rifinitura/avanzato. Stima: S ≤ 1 giorno, M 2–5 giorni, L 1–2 settimane, XL 3–6 settimane.

| Funzione CleanMyMac | Stato CleanMyDevice | Cosa manca | Priorità | Stima |
| --- | --- | --- | --- | --- |
| Smart Care | Parziale | Punteggio di salute, flusso guidato "pulisci tutto", cronologia, notifiche | P1 | M |
| System Junk | Parziale | Scansione profonda contenitori app, cache di sistema leggibili, vecchi installer, linguaggi/architetture non usate, regole versionate | P1 | L |
| Mail Attachments | Parziale | Database Mail, allegati per account, anteprima, selezione per data | P1 | M |
| Trash Bins | Base | Cestini di volumi esterni, .Trashes, ripristino | P1 | S |
| Large & Old Files | Parziale | Esclusioni, anteprima, ordinamento per data | P1 | M |
| Duplicates | Parziale | Foto/iCloud, regole automatiche, esclusione cartelle | P1 | L |
| Applications | Parziale | Login item, background items, ricevute pkg, App Store, aggiornamenti, residui completi | P1 | L |
| Privacy | Parziale | Cookie per sito, profili multipli, estensioni, clipboard, recenti per app, ripristino | P1 | M |
| Malware Removal | Euristico | Definizioni firmate/aggiornabili, quarantena con ripristino, `launchctl` unload, scansione pianificata | P0 | L |
| Protection | Assente | Monitoraggio continuo, notifiche, protezione download, background agent | P2 | XL |
| Performance | **Fatto v1.2** | Background items di macOS (richiede `sfltool`/root), CPU nel tempo | P2 | M |
| Space Lens | **Fatto v1.2** | Più anelli concentrici, analisi del volume intero con privilegi, cache dell'ultima analisi | P2 | M |
| Shredder | Assente | Cancellazione sicura con avvisi SSD/TRIM | P2 | M |
| Menu bar | **Fatto v1.2** | Spazio, memoria, processo, permessi, volumi, malware su richiesta, Smart Scan e collegamenti rapidi; screenshot `Docs/menuBar.png` | P2 | M |
| Scheduler | Assente | Pulizia pianificata, notifiche | P2 | M |
| Localizzazione | Solo italiano | Inglese e altre lingue, plurali, date | P1 | M |
| Onboarding | **Fatto v1.1** | Spiegazione permessi, sicurezza, primo scan | — | — |
| Accessibilità | Parziale | VoiceOver completo, focus, contrasto, reduced motion | P0 | M |
| Dark mode | Assente | Tema scuro nativo | P1 | M |
| Aggiornamenti | Assente | Sparkle/firma, canale beta, changelog | P1 | M |
| Notarizzazione | Assente | Developer ID, hardened runtime, notarizzazione | P0 | S |

### Funzioni richieste dai riferimenti visivi

Le immagini sono riferimenti per stile e copertura. Le voci già presenti aprono la schermata CleanMyDevice corrispondente; quelle parziali o assenti restano attività da implementare.

| Funzione richiesta | Stato attuale | Schermata/attività |
| --- | --- | --- |
| Pannello nella barra menu | Implementato e verificato sul Mac | Stato Mac, spazio, memoria, processo attivo, permessi, volumi esterni, controllo malware e scorciatoie; screenshot `Docs/menuBar.png` |
| Cura browser e privacy | Parziale | Privacy: cache, cronologie e recenti; mancano controlli granulari per profilo/sito |
| Modalità pulizia schermo | Da fare | Overlay temporaneo con uscita sicura da tastiera |
| Disordine AI | Da fare | Inventario cache/modelli locali con selezione prudente, senza rimozione automatica |
| Pulizia email e allegati Mail | Parziale | System Junk include Mail Downloads; mancano database Mail, anteprima e filtro data/account |
| Aggiornamento app | Da fare | Controllo versioni e sorgenti attendibili |
| Attività di manutenzione | Presente | Prestazioni: DNS, Spotlight, Quick Look, Dock/Finder e snapshot locali |
| Cestini | Base | Cestino utente; mancano cestini esterni e ripristino integrato per tutti i volumi |
| Disinstallazione e residui | Parziale | Applicazioni: rimozione app e residui rilevati; copertura da ampliare |
| Cartella Download | Parziale | File grandi; manca una vista dedicata ai download usati una sola volta |
| Elementi di login | Presente | Prestazioni: LaunchAgents/Daemons utente e di sistema |
| Elementi in background | Parziale | Prestazioni; mancano gli elementi registrati dal sistema con `sfltool` |
| File grandi e vecchi | Presente | File grandi: soglia e filtri di 6/12 mesi |
| Immagini simili | Da fare | Duplicati confronta contenuto identico; manca il confronto visivo percettivo |
| Istantanee Time Machine | Parziale | Manutenzione può assottigliare snapshot; Recupero cerca copie disponibili |
| Permessi app | Da fare | Pannello informativo e collegamento a Impostazioni di Sistema; niente modifica diretta al database TCC |
| Ricerca duplicati | Presente | Hash SHA-256 su tutti i dischi, con anteprime foto/video |
| Rilevamento malware | Presente, euristico | Scansione manuale e quarantena; restano regole aggiornabili e gestione completa degli agenti |
| Spazzatura di sistema | Parziale | System Junk con cache, log, Cestino e aree note; servono regole più ampie e aggiornabili |

---

## 3. Gap vs Disk Drill 6

| Funzione Disk Drill | Stato CleanMyDevice | Cosa manca | Priorità | Stima |
| --- | --- | --- | --- | --- |
| Quick Scan | Cestino + Time Machine/snapshot | Diff snapshot su tutto il volume dati, non solo cartelle utente | P1 | M |
| Deep Scan | Carving immagini e raw APFS/HFS+ con firme | Mappa spazio libero nativa, file frammentati, formati e sessioni aggiuntive | P1 | XL |
| Recupero APFS | Carving raw esplorativo | Superblock, object map, B-tree, free queue, metadati originali, FileVault | P1 | XL |
| HFS+/NTFS/exFAT | Assente | Parser read-only | P2 | XL |
| Lost Partitions | Assente | Ricostruzione partizioni | P2 | XL |
| RAID / NAS / SSH | Assente | Montaggio e scansione remota | P2 | XL |
| Sessioni | Assente | Salvataggio/caricamento scan, export | P2 | M |
| Preview / HEX | Base | Anteprima completa, HEX, filtri, ordinamento | P2 | M |
| Byte-to-byte backup | Assente | Copia a blocchi, SHA-256, bad block | P2 | L |
| S.M.A.R.T. esteso | Base | Test lunghi, temperatura, settori riallocati, monitoraggio | P2 | M |
| Data protection | Assente | Monitoraggio continuo, snapshot | P2 | XL |
| iOS recovery | Solo backup | `libimobiledevice`, foto/contatti/note da backup, acquisti | P2 | L |
| Android recovery | Solo ADB base | MediaStore, deep scan, root opzionale | P2 | L |
| Boot disk / installer | Assente | Piano sicuro, creazione installer | P2 | L |
| Shredder / free space | Assente | Cancellazione sicura e spazio libero | P2 | M |
| Duplicates / Cleanup | Base | Integrazione con recovery e regole automatiche | P1 | M |

> Nota: la scansione raw apre `/dev/rdiskN` tramite un comando monouso autorizzato da macOS e non scrive sulla sorgente. La mappatura esclude i blocchi riconducibili ai file correnti, ma non sostituisce la mappa libera nativa APFS; i candidati possono includere residui e metadati. Su SSD con TRIM molti file sono già irrecuperabili. Il recupero completo richiede ancora parser APFS e verifica su immagini di prova.

---

## 4. Gap trasversali (spesso più importanti delle singole funzioni)

### 4.1 Prestazioni e architettura

- [ ] Scansioni **incrementali** e cache dei risultati (SQLite) per non rileggere tutto ogni volta.
- [ ] Progresso **granulare per file/categoria**, non solo per regola.
- [ ] Cancellazione **cooperativa** anche durante `du`/`find` (oggi il timeout può ritardare l'annullamento).
- [ ] Scansione app in parallelo controllato (4–6 worker) e uso di LaunchServices/Spotlight per le dimensioni.
- [ ] Scansione cache con limiti di I/O e priorità bassa per non saturare il Mac.
- [ ] Separare `Backend` in coordinator per modulo (Junk, Privacy, Apps, Phone, Recovery).
- [ ] Migrare a Swift 6 / concorrenza strutturata quando il toolchain lo consente.
- [ ] Evitare base64 delle icone app in ogni snapshot: usare custom URL scheme o cache su disco.

### 4.2 Sicurezza e robustezza

- [ ] Test di path traversal, symlink, race condition, TOCTOU.
- [ ] Allowlist versionata e firmata, non hardcoded.
- [ ] Helper privilegiato XPC con audit e principio del minimo privilegio (solo per APFS/raw).
- [ ] Firma Developer ID, hardened runtime, notarizzazione.
- [ ] Aggiornamenti firmati (Sparkle 2) e rollback.
- [ ] Crash reporting **opt-in**, senza dati personali.
- [ ] Ripristino dalla quarantena e undo delle pulizie (oltre al Cestino).
- [ ] Esclusioni utente e "non toccare mai" persistenti.
- [ ] Log con rotazione e dimensione massima.

### 4.3 UX e prodotto

- [ ] Onboarding permessi (Full Disk Access, Desktop/Documenti/Download, USB).
- [x] Centro errori/permessi con spiegazioni, azione per Accesso completo al disco e link al log.
- [ ] Tooltip, scorciatoie da tastiera, menu contestuali.
- [ ] Stato "scansione in corso" persistente tra le pagine.
- [ ] Cronologia scansioni e report esportabile.
- [ ] Impostazioni: soglie, esclusioni, pianificazione, lingua, tema.
- [ ] Dark mode completa.
- [ ] Localizzazione IT/EN (e struttura per altre lingue).
- [ ] Accessibilità: VoiceOver, focus visibile, contrasto AA, reduced motion.
- [ ] Suoni discreti e opzionali per scan/pulizia (oggi assenti).

### 4.4 Qualità e release

- [ ] Test unitari XCTest per SafetyPolicy/Cleaner/scanner.
- [ ] Test di integrazione su fixture (APFS image, HFS+ image, NTFS image).
- [ ] Test UI automatici (XCUITest o Playwright sul web layer).
- [ ] CI macOS (GitHub Actions) con build, self-test, lint.
- [ ] Code coverage ≥ 80% su core safety/cleaner.
- [ ] Performance budget: avvio < 2 s, Smart Scan < 60 s su home tipica, UI 60 fps.
- [ ] Matrice macOS 14/15/26, Intel/Apple Silicon (oggi testato su Apple Silicon/macOS 26).
- [ ] Localizzazione e screenshot automatici per lo store/README.

---

## 5. Roadmap consigliata

### Fase 0 — Stabilizzazione (2–4 giorni)

Obiettivo: rendere la base affidabile prima di aggiungere funzioni.

1. CI + self-test automatico su ogni push.
2. Test unitari SafetyPolicy e CleanerService.
3. ~~Centro errori/permessi in UI.~~ ✅ v1.2
4. Onboarding Full Disk Access + spiegazione sicurezza.
5. Esclusioni utente (cartelle da non toccare).
6. Ripristino quarantena.
7. Notarizzazione e hardened runtime.
8. Fix `page-head`/responsive e accessibilità base.

**Stato v1.2:** CI + self-test + JSON ✅, onboarding ✅, esclusioni ✅, ripristino quarantena ✅, centro errori ✅. Restano notarizzazione e XCTest completo.

**Done:** build notarizzata, self-test verde, nessun crash su permessi negati, esclusioni rispettate.

### Fase 1 — Parità percepita CleanMyMac (3–5 settimane)

1. ~~**Space Lens**~~ ✅ v1.2
2. ~~**Performance**~~ ✅ v1.2 (restano i background items di macOS).
3. **Protection**: scansione pianificata, notifiche, monitoraggio download.
4. **Malware**: definizioni firmate, `launchctl` unload, quarantena con ripristino.
5. **Mail attachments** e **Trash Bins** completi.
6. **Duplicati**: foto/iCloud, filtri e regole automatiche (anteprima foto/video ✅ v1.2).
7. **Privacy**: cookie per sito, profili, estensioni, clipboard.
8. **Shredder** con avvisi SSD/TRIM.
9. ~~**Menu bar**~~ ✅ pannello locale implementato; **scheduler** ancora da fare.
10. **Dark mode**, **EN**, accessibilità completa.

**Done:** un utente può sostituire CleanMyMac per pulizia, spazio, privacy, app e protezione di base senza sentire la mancanza di funzioni primarie.

### Fase 2 — Parità Disk Drill (6–10 settimane)

1. Helper privilegiato XPC per `/dev/rdiskN` con audit.
2. Parser APFS read-only: superblock, object map, B-tree, free queue, snapshot.
3. Recupero metadati orfani con nomi/date/extents; gestione FileVault.
4. HFS+, exFAT, NTFS read-only; lost partitions.
5. Sessioni, filtri, preview/HEX, export.
6. Byte-to-byte backup con SHA-256 e bad block.
7. S.M.A.R.T. esteso e monitoraggio.
8. iOS `libimobiledevice`; Android deep scan.
9. RAID/NAS/SSH (montati) e boot disk/installer.

**Done:** recupero reale di file cancellati su APFS/HFS+ in scenari controllati, con risultati confrontabili a Disk Drill sulle stesse immagini.

### Fase 3 — Rifinitura e distribuzione (2–3 settimane)

- Notarizzazione, DMG, Sparkle, changelog.
- Localizzazioni, sito/landing, privacy policy, licenza.
- Telemetria opt-in e crash report.
- Beta channel e feedback.
- Documentazione utente e video.

---

## 6. Backlog prioritizzato (top 20)

| # | Task | Priorità | Stima | Dipende da |
| --- | --- | --- | --- | --- |
| 1 | CI + self-test + JSON (XCTest ancora da fare) | P0 | M | — ✅ v1.1 |
| 2 | Onboarding permessi + centro errori | P0 | S | — ✅ v1.1 |
| 3 | Esclusioni utente persistenti | P0 | M | ✅ v1.1 |
| 4 | Ripristino quarantena | P0 | S | — ✅ v1.1 |
| 5 | Notarizzazione + hardened runtime | P0 | S | Developer ID |
| 6 | Space Lens | P1 | L | — ✅ v1.2 |
| 7 | Login item / launch agents | P1 | L | — ✅ v1.2 |
| 8 | Monitoraggio protezione + scheduler | P1 | L | background agent |
| 9 | Definizioni malware firmate | P1 | L | update service |
| 10 | Mail attachments completo | P1 | M | FDA |
| 11 | Foto/iCloud e regole automatiche per duplicati (anteprima foto/video ✅) | P1 | L | — |
| 12 | Privacy granulare per profilo/cookie | P1 | M | — |
| 13 | Shredder con avvisi | P1 | M | — |
| 14 | Menu bar | P1 | M | — |
| 15 | Dark mode + EN + accessibilità | P1 | M | — |
| 16 | Scansioni incrementali + SQLite | P1 | L | architettura |
| 17 | Helper XPC + APFS parser | P1 | XL | security review |
| 18 | HFS+/NTFS/exFAT | P2 | XL | helper |
| 19 | Byte-to-byte backup | P2 | L | helper |
| 20 | iOS libimobiledevice + Android deep | P2 | L | — |

---

## 7. Piano grafico — da v1.1 a stile "originale"

### Già fatto in v1.1

- Icone 3D **originali** per 11 moduli, modellate e renderizzate con Blender 5.2, con script riproducibile.
- Onboarding illustrato con step su permessi, sola lettura e conferme.
- Sidebar più profonda, glow viola, texture puntinata, logo glossy.
- Pulsante Smart Scan con riflesso animato e pulse durante la scansione.
- Card in vetro con gradienti, ombre multi-livello e bordo luminoso.
- Icone "3D": tile con highlight, inner shadow e drop shadow.
- Hero con anello glow, orbite animate, testo "respirare" in gradiente.
- Module card con alone colorato per modulo e hover con elevazione.
- Header di pagina con icona modulo, ghost icon decorativa e tipografia più grande.
- Background con mesh gradient e pattern a puntini.
- Progress bar con gradiente animato.
- Toast/modale con vetro e ombre profonde.

### Prossimi step grafici

1. **Rifinire le illustrazioni 3D** già create (cestino, disco, copie, griglia, lucchetto, scudo, cuore, telefono, freccia, ingranaggio) e aggiungere Space Lens/empty state illustrati. Sono asset originali Blender, non copiati.
2. **Dark mode** completa: sidebar nera, canvas #101018, card #1C1B24, accenti più luminosi.
3. **Hero scan interattivo**: bottone circolare centrale "Scansiona", anello che si riempie, particelle/orbite, conteggio numerico animato.
4. **Space Lens**: treemap animato con zoom, colori per categoria, tooltip.
5. **Micro-interazioni**: hover con tilt leggero, press, ripple, transizioni tra pagine, skeleton loading.
6. **Empty state illustrati**: non solo icone, ma piccole scene 3D.
7. **Suoni opzionali** discreti per scan/completamento.
8. **Typography**: scala più precisa, titoli 40–44 px nelle pagine hero, numeri tabellari.
9. **Accessibilità**: focus ring, contrasto, reduced motion, VoiceOver.
10. **Coerenza**: stessa famiglia di icone, stessi raggi, stessa ombra, nessun modulo "piatto".

### Riferimenti di stile (non copiare)

- Sidebar scura + canvas chiaro.
- Card bianche traslucide con ombre morbide.
- Icone sature con profondità.
- Anello di scansione come elemento centrale.
- Palette viola/rosa/ciano con accenti arancio.
- Titoli rounded, label piccole in maiuscolo.
- Molto spazio negativo, pochi elementi per schermata.

---

## 8. Architettura futura

```
AppKit shell
  └─ WKWebView UI
       └─ WebBridge
            └─ Backend / Coordinator
                 ├─ Scanner modules
                 ├─ Cleaner / Safety
                 ├─ Persistence (SQLite)
                 ├─ Scheduler / Background agent
                 ├─ Update service (Sparkle)
                 └─ Privileged helper (XPC, solo recovery raw)
```

- **SQLite**: cache scan, cronologia, esclusioni, sessioni recovery.
- **SMAppService/launchd**: helper e scheduler.
- **DiskArbitration**: mount/unmount e volumi.
- **EndpointSecurity/FSEvents**: monitoraggio protezione (con entitlement e attenzione).
- **Sparkle 2**: aggiornamenti firmati.
- **Swift 6**: concorrenza strutturata, `Task` cancellabili, attori per stato.

---

## 9. Test plan per "completo"

### Sicurezza
- [ ] Path traversal, symlink, hardlink, race condition.
- [ ] Cancellazione su `/`, `/System`, `/Library`, home, Keychain, Mail, Messages, Foto.
- [ ] Permessi negati e TCC in ogni combinazione.
- [ ] Quarantena/ripristino.
- [ ] Fuzz su path e nomi file.

### Funzionale
- [ ] Fixture APFS/HFS+/NTFS/exFAT per recovery.
- [ ] Immagini disco con JPEG/PDF/ZIP/MP4 frammentati.
- [ ] Backup iOS reali e crittografati.
- [ ] Android con e senza debug USB, con e senza permessi.
- [ ] App con residui, app di sistema, App Store.
- [ ] Browser con profili multipli e browser aperto.

### Performance
- [ ] Home 1 TB / 2 milioni file: scan < 60 s.
- [ ] Memoria < 300 MB.
- [ ] UI 60 fps durante scan.
- [ ] Avvio < 2 s.

### UI/UX
- [ ] VoiceOver su tutte le schermate.
- [ ] Contrasto AA.
- [ ] Dark mode.
- [ ] IT/EN.
- [ ] Finestra 1000×680 e 4K.
- [ ] Reduced motion.

---

## 10. Release checklist

- [ ] Developer ID + hardened runtime.
- [ ] Notarizzazione e staple.
- [ ] DMG firmato.
- [ ] Sparkle appcast + chiave EdDSA.
- [ ] Privacy policy e licenza.
- [ ] README, DESIGN, NEXT_STEPS aggiornati.
- [ ] Screenshot e video.
- [ ] Self-test + CI verde.
- [ ] Test su macOS 14, 15, 26.
- [ ] Backup/rollback.
- [ ] Canale beta.

---

## 11. Definizione di "completo"

CleanMyDevice può dirsi completo quando:

1. Copre tutte le funzioni P0/P1 della matrice CleanMyMac.
2. Recupera file cancellati su APFS/HFS+ in scenari controllati con risultati comparabili a Disk Drill.
3. È notarizzato, aggiornabile e localizzato.
4. Non esegue mai azioni distruttive senza conferma e consente il ripristino.
5. Ha test automatici su sicurezza, cleaner, scanner e recovery.
6. Rispetta accessibilità e dark mode.
7. Ha un onboarding che spiega permessi e rischi.
8. Non invia dati senza consenso esplicito.

Fino ad allora, la definizione corretta è: **MVP avanzato, utile per pulizia e recupero di base, non ancora sostituto completo**.

---

## 12. Nota legale e clean-room

CleanMyDevice è un progetto indipendente. Le funzionalità sono ispirate a prodotti pubblicamente documentati; non vengono copiati codice, asset, icone, suoni, testi o marchi di MacPaw/CleverFiles. Le illustrazioni e le icone devono restare originali. L'utente è responsabile di possedere le licenze dei software di riferimento e di usare l'app su dispositivi propri o autorizzati.
