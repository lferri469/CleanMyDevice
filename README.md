# CleanMyDevice

> Pulizia, protezione, spazio e recupero dati in un'unica app per Mac, Android e iPhone.
> Progetto indipendente e clean-room, ispirato alle categorie funzionali di CleanMyMac e Disk Drill. Nessun codice, asset o marchio di terzi.
>
> **Stato:** v1.6.1 (privilegi amministratore richiesti per singola funzione quando servono, Utility Disco per dischi esterni, ricerca file amministratore facoltativa). Per il piano operativo: [NEXT_STEPS.md](NEXT_STEPS.md).

![Dashboard](Docs/dashboard.png)

## Cosa fa

CleanMyDevice riunisce in un'unica interfaccia:

| Area | Funzioni |
| --- | --- |
| **Smart Scan** | Un'unica scansione per cache, file grandi, privacy, malware e salute del disco. |
| **System Junk** | Cache utente, log, Cestino, Xcode DerivedData, supporto iOS, backup iOS locali, allegati Mail, cache npm/pnpm. |
| **File grandi** | Soglia regolabile da 50 MB a 5 GB, filtri per ultima apertura (6/12 mesi), cartelle home e volumi esterni, Musica via Spotlight; nessun accesso diretto alla libreria multimediale. |
| **Ricerca file** | Cerca nella cartella Inizio o in una cartella/disco scelto. Nome contiene/inizia/finisce con, tipo, dimensione e file nascosti. Opzione per eseguire la sola ricerca come amministratore: macOS chiede la password e l’azione resta in sola lettura. |
| **Space Lens** | Analizza Macintosh HD o una cartella scelta, con esclusione delle cartelle protette di macOS; salva localmente l’ultima mappa per riaprirla senza ripetere la scansione. |
| **Duplicati** | Tutti i tipi di file su **tutti i dischi** (home, Musica, /Users/Shared, volumi esterni), scelta dischi e dimensione minima (100 KB–100 MB), filtri per tipo e disco; confronto affiancato delle anteprime per foto e video (fino a quattro copie). Spotlight con fallback a lettura diretta per i volumi non indicizzati. Escluso l'interno di app e librerie. |
| **Applicazioni** | Inventario di `/Applications` e `~/Applications`, icone reali, dimensioni, ultimo uso e residui associati cercati per nome e identificativo nelle Librerie utente e di sistema. I candidati vengono mostrati prima della conferma; macOS può chiedere l'autorizzazione per spostare quelli di sistema nel Cestino. |
| **Monitor processi** | Tabella aggiornata ogni 5 secondi, ordinabile cliccando sulle intestazioni (processo, PID/PPID, CPU, memoria residente/virtuale, utente, stato e durata). GPU è mostrata come non disponibile: il campionamento per processo di macOS richiede privilegi amministratore. La chiusura è confermata, limitata ai processi dell'utente e bloccata per i componenti essenziali di macOS. |
| **Privacy** | Cache e cronologie di Safari, Chrome, Brave, Edge, Arc, Firefox e recenti di macOS. |
| **Malware** | Controllo euristico di LaunchAgents/LaunchDaemons, plugin browser ed estensioni sospette, con quarantena locale. |
| **Salute disco** | Capacità, spazio purgeable, S.M.A.R.T., FileVault, file system, tipo di disco e volumi montati (corretto per macOS 26). |
| **Utility disco** | Formatta dischi esterni o crea 2–3 partizioni con APFS, ExFAT, Mac OS Extended o FAT32. Esclude disco di avvio e disco che ospita l’app; richiede conferma digitando l’identificativo e l’autorizzazione amministratore di macOS. |
| **Telefono** | Android via ADB (storage, cartelle, backup foto/video, trim cache), iPhone/iPad via USB e backup iOS locali. |
| **Recupero file** | **Cestino** di tutti i dischi (con "Rimetti al suo posto"), **Time Machine / snapshot APFS**, immagini disco e scansione raw in sola lettura di volumi APFS/HFS+ montati. La scansione raw richiede Accesso completo al disco e un’autorizzazione amministratore macOS; mappa i blocchi attuali uno alla volta, cerca firme supportate e salva i candidati su un altro disco fisico. Nomi originali e cartelle non sono ricostruibili; i risultati vanno verificati. |
| **Menu bar** | Pannello rapido con spazio libero e memoria aggiornati ogni 2 secondi, processo più attivo, permessi, volumi esterni, risultato dell'ultimo controllo malware e scorciatoie agli strumenti. I collegamenti e scollegamenti dei dischi aggiornano l'elenco dei volumi. Rimane disponibile anche dopo aver chiuso la finestra principale; il controllo malware resta manuale. |
| **Onboarding** | Introduzione guidata a permessi, scansione in sola lettura e conferme. |
| **Esclusioni** | Cartelle "non toccare mai" persistenti, rispettate da scanner e cleaner. |
| **Quarantena** | Elenco elementi sospetti con ripristino nella posizione originale o in Download. |
| **Lingua** | Rilevamento automatico dalla lingua di macOS; scelta manuale italiano o inglese in Impostazioni. |

![Pannello Menu bar](Docs/menuBar.png)

![System Junk](Docs/junk.png)

![Applicazioni](Docs/applications.png)

![Onboarding](Docs/onboarding.png)

![Salute disco corretta](Docs/diskHealth.png)

![File grandi con filtri e consigli](Docs/largeFiles.png)

![Ricerca avanzata dei file](Docs/fileSearch.png)

![Impostazione della lingua](Docs/settingsLanguage.png)

![Duplicati](Docs/duplicates.png)

![Recupero file](Docs/recovery.png)

Schermata Space Lens da rigenerare dopo la verifica della scansione completa di Macintosh HD.

![Prestazioni](Docs/performance.png)

![Monitor processi](Docs/processMonitor.png)

![Centro errori](Docs/errorCenter.png)


## Sicurezza

- Nessuna cancellazione definitiva senza conferma esplicita.
- Pulizia verso il **Cestino** quando possibile; l'eliminazione definitiva è limitata al Cestino e richiede un avviso rosso.
- Allowlist di percorsi: cache, log, dati sviluppatore, Cestino, backup e file scelti dall'utente.
- Divieto assoluto su `/`, `/System`, `/Library`, `/usr`, `/bin`, `/sbin`, `/private`, Keychain, Mail, Messaggi, Foto, Account e volumi di sistema.
- L’interfaccia non viene mai eseguita come root. Le funzioni che richiedono privilegi li chiedono a macOS per la singola attività: ricerca file, manutenzione, Utility Disco e recupero raw in sola lettura. La scansione raw non scrive sulla sorgente e richiede di salvare i risultati su un disco fisico diverso. La password amministratore non sostituisce Accesso completo al disco, che resta un permesso privacy separato di macOS. La formattazione usa `diskutil`, solo su dischi esterni fisici dopo conferma digitando l’identificativo. Il disco di avvio e quello che ospita l’app sono esclusi dalle operazioni di formattazione.
- Per spostare nel Cestino un’app protetta dentro `/Applications`, CleanMyDevice chiede a macOS un’autorizzazione amministratore limitata al singolo spostamento. L’interfaccia non viene elevata e la password non viene memorizzata.
- Quarantena locale per i malware, con manifest e ripristino; log locale in `~/Library/Logs/CleanMyDevice.log`.
- **Svuota Cestino**: se macOS non consente la lettura diretta di `~/.Trash`, l'app chiede il permesso e usa Finder come fallback autorizzato.
- Esclusioni utente persistenti: una cartella esclusa non viene analizzata né pulita.
- **Nessuna rete e nessuna telemetria**: l'app non invia dati all'esterno.
- **Nessun prompt Apple Music ricorrente**: la scansione dei file grandi usa Spotlight per la cartella Musica; i duplicati escludono la musica per non leggere i contenuti multimediali.

## Requisiti

- macOS 14 o successivo (testato su macOS 26.6.2, Apple Silicon).
- Xcode Command Line Tools (`swiftc`) per ricompilare.
- Per Android: `adb` (`brew install android-platform-tools`).
- Per i dettagli iOS: opzionale `libimobiledevice` (`brew install libimobiledevice`).
- Accesso completo al disco da concedere una volta in Impostazioni di Sistema → Privacy e sicurezza → Accesso completo al disco. macOS non permette all’app di concederselo da sola; dopo aver abilitato CleanMyDevice, riavvia l’app. La richiesta password amministratore per una ricerca non sostituisce questo permesso. Le ricompilazioni mantengono la firma locale stabile.
- Il telefono deve essere sbloccato e autorizzato; iOS richiede “Fidati di questo computer”.

## Build

```bash
cd "/Volumes/Acasis SSD 1/python_script/Antigravity/CleanMyDevice"
./build.sh
open CleanMyDevice.app
```

La build produce `CleanMyDevice.app`, firmata con l'identità locale stabile. Se macOS blocca l'apertura:
tasto destro sull'app → **Apri**, oppure `xattr -dr com.apple.quarantine CleanMyDevice.app`.

### Test

```bash
./Tests/run-tests.sh
# oppure
./CleanMyDevice.app/Contents/MacOS/CleanMyDevice --self-test
./CleanMyDevice.app/Contents/MacOS/CleanMyDevice --scan-cli
./CleanMyDevice.app/Contents/MacOS/CleanMyDevice --scan-cli --json
```

Il self-test verifica formattazione, regole di sicurezza, duplicati, carving JPEG/PDF, volumi, telefono, regole degli scanner, esclusioni e ciclo quarantena/ripristino. La fixture di pulizia è temporanea e viene rimossa.

### Icone 3D (sviluppo)

```bash
./Tools/build_3d_icons.sh
```

Richiede Blender 5.2 installato in `/Applications/Blender.app` e Pillow per il trim.

### Consigli sui file

In **File grandi** e **Duplicati** ogni file riceve due indicazioni:

- **Di chi è**: Sistema, App, Dati app, Backup, Sviluppo, Modello AI, Cache, Installer, Archivio, Cloud, Personale.
- **Consiglio**: 🟢 *Consigliato rimuovere* (cache, installer, copie identiche di tuoi file), 🟠 *Da valutare* (tuoi file unici, modelli AI, progetti, cartelle cloud), 🔴 *Meglio evitare* (macOS, app, database, backup, Git).

Sotto ogni file c'è il motivo in una riga. I pulsanti "Seleziona consigliati" prendono solo i verdi; se nella selezione ci sono file arancioni o rossi, la conferma lo segnala.
Nei duplicati la copia da conservare è scelta in modo intelligente: resta quella di sistema/app o nelle cartelle personali, si propone di togliere quella in Download o cache.
La classificazione si basa su percorso ed estensione (`Sources/Core/FileAdvisor.swift`) e non legge il contenuto dei file.

### Permessi che non si ripresentano

`build.sh` firma l'app con un'identità locale stabile ("CleanMyDevice Local Signing", creata una volta in `~/Library/Application Support/CleanMyDevice/signing`). Al primo avvio, aggiungi CleanMyDevice in Impostazioni di Sistema → Privacy e sicurezza → Accesso completo al disco e riavvia l'app. macOS non consente a un’app normale di preconcedersi questo permesso durante l’installazione. La firma stabile evita di ripetere la procedura dopo ogni ricompilazione; non serve un account Apple Developer.

### Cestino e permessi

Se `Svuota Cestino` non riesce, l'app mostra il motivo e tenta Finder come fallback.
Per la lettura diretta servono **Accesso completo al disco** e, per il fallback di svuotamento, l'autorizzazione **Automazione → Finder**.
Le pagine Recupero file e Utility disco mostrano un collegamento per aprire le impostazioni dei permessi quando serve.

Se la lettura del Cestino è negata, Recupero file chiede una sola autorizzazione amministratore per riprovare la scansione in sola lettura. Se anche il ripristino scelto dall’utente incontra un blocco di permessi, macOS chiede di nuovo la password per spostare quel singolo file. L’app grafica non diventa root. La password amministratore non concede **Accesso completo al disco**: se macOS continua a negare una cartella, attiva CleanMyDevice nelle impostazioni privacy e riavvia l’app.

Dopo aver concesso **Accesso completo al disco**, macOS può richiedere il riavvio dell'app: usa **Riavvia app** nel banner o in Impostazioni. Al riavvio il permesso viene riletto e il banner sparisce.

Per spostare la finestra, trascina dalla fascia superiore (sotto i semafori): l'interfaccia web non blocca più il trascinamento. È stato verificato con un drag reale della finestra.

Se `~/.Trash` non è leggibile nemmeno con FDA, l'app usa Finder: concedi **Automazione → Finder** quando richiesto.

### Snapshot diagnostici (sviluppo)

L'app può catturare la propria UI tramite WKWebView, senza permessi di registrazione schermo:

```bash
./CleanMyDevice.app/Contents/MacOS/CleanMyDevice \
  --snapshot=/tmp/ui.png --route=junk --scan=junk
```

## Architettura

```
AppKit + WKWebView  ──  WebBridge (JSON)  ──  Backend Swift
                                                 │
        ┌────────────────────────────────────────┼────────────────────────┐
        │                │               │       │        │               │
   JunkScanner     LargeFiles     Duplicates  Privacy  Malware      DiskHealth
        │                │               │       │        │               │
        └────────────────┴───────────────┴───────┴────────┴───────────────┘
                                   │
                    CleanerService · SafetyPolicy · Shell
                    PhoneService · RecoveryService · FileTools
```

- **AppKit** gestisce finestra, menu, ciclo di vita e WKWebView.
- **WKWebView** carica l'interfaccia locale `Resources/web/index.html` (CSS/JS inclusi nel bundle). Nessun server, nessuna rete.
- Le icone 3D dei moduli sono render originali creati con Blender 5.2 (`Tools/blender_icons_objects.py`) e ottimizzati in `Resources/web/icons/`.
- **Backend Swift** è l'unico a leggere file e lanciare processi (`diskutil`, `du`, `adb`, `system_profiler`).
- **WebBridge** scambia comandi e snapshot JSON con la UI.
- Gli scanner girano su `DispatchQueue` in background; la UI riceve progresso, stato e risultati.
- La scansione è **non distruttiva**; la pulizia è un passaggio separato con conferma.

## Struttura

```
CleanMyDevice/
├── DESIGN.md              # documento di progettazione completo
├── README.md
├── build.sh
├── Sources/
│   ├── AppKit/            # main, AppDelegate, WebBridge
│   ├── Backend/           # stato, comandi, orchestrazione
│   ├── Core/              # modelli, sicurezza, shell, formati
│   ├── Services/          # scanner, telefono, recupero, cleaner
│   └── App/               # self-test
├── Resources/
│   ├── web/               # index.html, styles.css, app.js
│   │   └── icons/         # icone 3D originali (Blender)
│   └── AppIcon.icns
├── Docs/                  # screenshot
├── Tests/run-tests.sh     # build + self-test + JSON
└── Tools/                 # IconGen, Blender, trim icone
```

## Limiti dichiarati

- **APFS/TRIM**: dopo lo svuotamento macOS può comunicare al disco SSD che alcuni blocchi sono liberi; quando il dispositivo li ha invalidati, nessun software può ricostruirne i dati. Controlla Time Machine e gli snapshot locali. La scansione raw è carving per firme, non un parser completo della mappa APFS: mappa i blocchi uno alla volta, ma i file compressi non esposti da macOS vengono esclusi e segnalati. Può non trovare file frammentati e mostra candidati da verificare; nomi e cartelle originali non sono disponibili. Supporta qui APFS/HFS+ montati, non exFAT/FAT/NTFS. Cifratura e TRIM possono impedire completamente il recupero.
- **iOS**: la cancellazione diretta di foto/messaggi non è consentita dalle protezioni Apple. L'app analizza i backup locali e guida all'uso di Finder.
- **Android**: il trim cache dipende dai permessi del produttore; alcune cartelle di `Android/data` possono essere non leggibili.
- **Malware**: è un rilevatore euristico, non un antivirus con definizioni cloud.
- **Firma**: build ad-hoc, non notarizzata.
- **Prestazioni**: la prima scansione delle cache e delle app può richiedere tempo; le successive sono più rapide.

## Roadmap

- Parser APFS completo con recupero di metadati, nomi e directory originali; sessioni di scansione e altri file system.
- Space Lens visuale e monitoraggio protezione in background.
- Login item e launch agents con `launchctl`.
- Backup byte-to-byte con SHA-256, RAID/NAS/SSH, bad block.
- iOS con `libimobiledevice` per foto/contatti/note da backup.
- Scheduler, report multi-device.

Piano dettagliato, stime, criteri di accettazione e backlog prioritizzato: [NEXT_STEPS.md](NEXT_STEPS.md).

## Clean-room

CleanMyDevice è un progetto indipendente. L'analisi dei bundle installati (CleanMyMac 5.7.3, Disk Drill 6.3) è servita solo a costruire una mappa delle funzionalità pubblicamente osservabili. Non contiene codice, binari, icone, suoni, testi o marchi di MacPaw/CleverFiles. L'interfaccia usa HTML/CSS/JS originali e il logo è generato dal progetto. Nessuna funzione aggira licenze, DRM, FileVault, SIP o protezioni dei dispositivi.

Vedi [DESIGN.md](DESIGN.md) per requisiti, feature parity, modello dati, regole di sicurezza, UI design system, test e roadmap.
