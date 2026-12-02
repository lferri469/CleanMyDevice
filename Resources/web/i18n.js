(() => {
  "use strict";

  const EN = {
    "Tutto in uno": "All in one",
    "Panoramica": "Overview", "Pulizia": "Cleanup", "Protezione": "Protection", "Dispositivi": "Devices", "Strumenti": "Tools",
    "File grandi": "Large Files", "Ricerca file": "File Search", "Duplicati": "Duplicates", "Applicazioni": "Applications",
    "Salute disco": "Disk Health", "Telefono": "Phone", "Recupero file": "File Recovery", "Impostazioni": "Settings",
    "System Junk": "System Junk", "Prestazioni": "Performance", "Privacy": "Privacy", "Malware": "Malware", "Space Lens": "Space Lens",
    "Dashboard": "Dashboard", "Smart Scan": "Smart Scan", "Centro errori": "Error Center",
    "Lingua": "Language", "Rileva la lingua del Mac in automatico o scegli tu quella dell'app.": "Detect your Mac's language automatically or choose the app language.",
    "Automatica (sistema)": "Automatic (system)", "Italiano": "Italian", "English": "English",
    "Cerca in": "Search in", "Scegli cartella": "Choose folder", "Nome del file": "File name", "Corrispondenza nome": "Name matching",
    "Contiene": "Contains", "Inizia con": "Starts with", "Finisce con": "Ends with", "Tipo di file": "File type",
    "Tutti i tipi": "All file types", "Immagini": "Images", "Video": "Videos", "Audio": "Audio", "Documenti": "Documents",
    "Archivi": "Archives", "Codice": "Code", "Installer e immagini disco": "Installers and disk images", "Altri tipi": "Other types",
    "Dimensione": "Size", "Qualsiasi dimensione": "Any size", "Meno di 10 MB": "Under 10 MB", "10–100 MB": "10–100 MB",
    "100 MB–1 GB": "100 MB–1 GB", "1–10 GB": "1–10 GB", "Oltre 10 GB": "Over 10 GB",
    "Includi file e cartelle nascosti": "Include hidden files and folders", "(nomi che iniziano con un punto)": "(names that start with a dot)",
    "Ricerca in sola lettura. I file non vengono modificati.": "Read-only search. Your files are not changed.", "Cerca file": "Search files",
    "Ricerca in corso…": "Searching…", "Cerca in una cartella": "Search a folder", "Inserisci un nome o scegli un filtro. La ricerca parte dalla cartella Inizio, oppure scegli una cartella o un disco.": "Enter a name or choose a filter. Search starts in your Home folder, or choose a folder or drive.",
    "Trova file per nome, tipo, dimensione e contenuti nascosti.": "Find files by name, type, size, and hidden status.",
    "Imposta i filtri e premi Cerca file per aggiornare i risultati.": "Adjust the filters and select Search files to update the results.",
    "I filtri sono cambiati. Cerca di nuovo per aggiornare i risultati.": "The filters changed. Search again to update the results.",
    "es. preventivo, .env, vacanze": "e.g. budget, .env, photos",
    "Controllati": "Checked", "risultati limitati per mantenere la ricerca rapida": "results limited to keep the search fast",
    "Cartella Inizio": "Home folder", "Scegli dove cercare i file": "Choose where to search for files",
    "Rileva la lingua del Mac in automatico o scegli tu quella dell'app.": "Detect your Mac's language automatically or choose the app language.",
    "Scansione in corso": "Scan in progress", "Analizzati": "Checked", "elementi": "items", "file analizzati": "files scanned",
    "Ultimo uso": "Last used", "pacchetto": "package", "file piccoli": "small files", "Pacchetto": "Package",
    "Nessun file corrisponde ai filtri.": "No files match the filters.", "Nessuna app corrisponde alla ricerca.": "No apps match your search.",
    "Cerca app": "Search apps", "Ordina per dimensione": "Sort by size", "Ordina per nome": "Sort by name",
    "Pulisci selezionati": "Clean selected", "Sposta nel Cestino": "Move to Trash", "Elimina": "Delete", "Rimuovi": "Remove",
    "System Junk": "System Junk", "Cache, log e cestino": "Caches, logs, and Trash", "Cache, log, cestino e dati sviluppatore": "Caches, logs, Trash, and developer data",
    "Cache e file temporanei": "Caches and temporary files", "File grandi": "Large Files", "File eliminati": "Deleted files",
    "Scegli dove cercare": "Choose where to search", "Nessun file trovato": "No files found",
    "Permessi, sicurezza, esclusioni e informazioni sul progetto.": "Permissions, security, exclusions, and project information.",
    "Scegli una cartella o un disco da analizzare": "Choose a folder or drive to scan",
    "Scansione": "Scanning", "STATO MAC": "MAC STATUS", "SCANSIONE": "SCANNING",
    "Il Mac è protetto": "Your Mac is protected", "Minacce": "Threats", "File temporanei": "Junk files",
    "Avvio": "Startup", "Memoria": "Memory", "Utilizzo": "Usage", "Libera": "Free", "Disponibile": "Available",
    "Nessun elemento trovato": "No items found", "Nessuna analisi ancora": "No scan yet", "Nessun dato disponibile": "No data available",
    "Controlla cosa parte da solo all'avvio, quali app usano più memoria e ti propongo operazioni di manutenzione.": "Review startup items, see which apps use the most memory, and run suggested maintenance tasks.",
    "Fai andare il Mac più veloce": "Make your Mac run faster", "Elementi di avvio, memoria e manutenzione.": "Login items, memory, and maintenance.",
    "Pulizia, protezione, spazio e recupero dati in un'unica app per Mac, Android e iPhone.": "Cleaning, protection, storage, and file recovery in one app for Mac, Android, and iPhone.",
    "Nessun file trovato": "No files found", "Non ci sono file che corrispondono ai filtri scelti in questa cartella.": "No files in this folder match the selected filters.",
    "Mostra nel Finder": "Show in Finder", "Mostra altri": "Show more", "file": "files", "elementi": "items", "cartelle non leggibili": "unreadable folders",
    "File e cartelle nascosti": "Hidden files and folders", "Ricerca completata": "Search complete",
    "Spazio": "Storage", "File grandi": "Large Files", "Soglia e ultima apertura": "Size threshold and last opened",
    "Cerca file per nome, tipo, dimensione e contenuti nascosti.": "Find files by name, type, size, and hidden status.",
    "Ultima apertura": "Last opened", "Tutte": "Any time", "Non aperti da 6 mesi": "Not opened in 6 months", "Non aperti da 12 mesi": "Not opened in 12 months",
    "Dimensione minima": "Minimum size", "Scansiona ora": "Scan now", "Scansiona": "Scan", "Annulla": "Cancel", "In corso…": "In progress…",
    "Selezionati": "Selected", "Seleziona tutto": "Select all", "Deseleziona tutto": "Deselect all", "Seleziona consigliati": "Select recommended",
    "Seleziona sicuri": "Select safe", "Sposta nel Cestino": "Move to Trash", "Pulisci selezionati": "Clean selected", "Rimuovi": "Remove",
    "Chiudi": "Close", "Annulla": "Cancel", "Indietro": "Back", "Apri": "Open", "Mostra": "Show", "Cerca": "Search", "Aggiorna": "Refresh",
    "Tutti": "All", "Da valutare": "Review", "Consigliati": "Recommended", "Meglio evitare": "Avoid", "Sicuro": "Safe", "Protetto": "Protected",
    "Nessuna analisi ancora": "No scan yet", "Nessun file corrisponde alla ricerca.": "No files match your search.", "Analizza ora": "Scan now",
    "Accesso completo al disco": "Full Disk Access", "Concesso: le cartelle protette sono leggibili.": "Granted: protected folders can be read.",
    "Non concesso: alcune aree saranno escluse.": "Not granted: some areas will be skipped.", "Attivo": "Enabled", "Da attivare": "Needs setup",
    "Serve per leggere Mail, Safari e altre aree protette da macOS. CleanMyDevice non usa sudo e non modifica i permessi di sistema.": "Required to read Mail, Safari, and other areas protected by macOS. CleanMyDevice does not use sudo or change system permissions.",
    "Apri Impostazioni di sistema": "Open System Settings", "Ricontrolla": "Check again", "Riavvia app": "Restart app",
    "Esclusioni": "Exclusions", "Cartelle che CleanMyDevice non deve mai analizzare né pulire": "Folders CleanMyDevice must never scan or clean",
    "Aggiungi cartella": "Add folder", "Nessuna esclusione. Le cartelle che aggiungi qui non verranno mai toccate.": "No exclusions. Folders added here will never be touched.",
    "Manutenzione": "Maintenance", "Svuota il Cestino": "Empty Trash", "Log locale": "Local log", "Utility Disco": "Disk Utility", "Introduzione": "Getting started",
    "Rivedi": "Review", "Sicurezza e privacy": "Security and privacy", "Nessun dato inviato in rete": "No data sent over the network", "Nessun uso di sudo o root": "No sudo or root access",
    "Pulizia verso il Cestino quando possibile": "Clean to Trash when possible", "Quarantena locale con ripristino": "Local quarantine with restore", "Quarantena": "Quarantine",
    "Elementi sospetti spostati qui, mai eseguiti": "Suspicious items moved here and never run", "Apri cartella": "Open folder", "Nessun elemento in quarantena.": "No quarantined items.",
    "Ripristina": "Restore", "Informazioni": "About", "Permessi, sicurezza, esclusioni e informazioni sul progetto.": "Permissions, security, exclusions, and app information.",
    "Pulizia": "Cleanup", "Trova file per nome, tipo, dimensione e contenuti nascosti.": "Find files by name, type, size, and hidden status.",
    "Ciao": "Hello", "Fai respirare il tuo Mac.": "Give your Mac room to breathe.", "Spazio recuperabile": "Recoverable space", "Spazio libero": "Free space",
    "File temporanei": "Junk files", "Minacce": "Threats", "Vedi dettagli": "View details", "Avvia Smart Scan": "Start Smart Scan",
    "Oggi": "Today", "Preparazione…": "Loading…", "Sto collegando l'interfaccia al motore di scansione.": "Connecting the interface to the scan engine.",
    "Nessun file trovato": "No files found", "Nessun risultato": "No results", "File": "Files", "Pacchetto": "Package", "Mai": "Never",
    "Mostra altri risultati": "Show more results", "Pulizia completata": "Cleanup complete", "Scansione annullata": "Scan cancelled", "Completato": "Complete",
    "Scegli dove cercare": "Choose where to search", "Scegli una cartella da non toccare mai": "Choose a folder to always exclude", "Tutto pulito": "All clean",
    "Cartella Inizio": "Home folder", "Altra cartella…": "Other folder…", "Tutti i dischi": "All drives", "Avvio Smart Scan": "Starting Smart Scan",
    "Mostra meno": "Show less", "Data sconosciuta": "Unknown date", "Da": "From", "A": "To", "Periodo": "Date range",
    "Categoria": "Category", "Tipo": "Type", "Dimensione file": "File size", "Elementi trovati": "Items found", "Cartelle analizzate": "Folders scanned",
    "Velocità": "Performance", "Elementi di avvio, memoria e manutenzione.": "Login items, memory, and maintenance.",
    "Impostazioni": "Settings", "Spazio": "Storage", "Disco": "Disk", "Disco quasi pieno": "Disk almost full",
    "Nessun problema rilevato": "No issues found", "Tutto bene": "Everything looks good", "Attenzione": "Attention", "Errore": "Error",
    "Minacce rilevate": "Threats found", "Nessuna minaccia": "No threats", "Analisi": "Scan", "Ultima analisi": "Last scan", "Stato Mac": "Mac status",
    "File eliminati": "Deleted files", "Recupera file": "Recover files", "Nessun file eliminato recuperabile": "No recoverable deleted files",
    "Sistema": "System", "Utente": "User", "Altro": "Other", "Torna": "Back", "Continua": "Continue", "Salva": "Save", "Sì": "Yes", "No": "No"
  };

  Object.assign(EN, {
    "Il tuo Mac ha bisogno di una rinfrescata?": "Could your Mac use a refresh?",
    "Spazio quasi esaurito.": "Almost out of storage.",
    "Avvia Smart Scan per liberare cache e file temporanei.": "Run Smart Scan to clear caches and temporary files.",
    "Cache, file grandi, privacy e protezione: pochi secondi e avrai il quadro completo.": "Caches, large files, privacy, and protection: get the full picture in seconds.",
    "Un'unica scansione per liberare spazio, proteggere i dati e tenere sotto controllo ogni dispositivo.": "One scan to free up storage, protect your data, and keep track of every device.",
    "Tutto ciò che serve, in un unico posto": "Everything you need, in one place",
    "Fai ": "Let your Mac ", "respirare": "breathe", " il tuo Mac.": " smoothly.",
    "Pulizia, protezione e spazio: un solo percorso guidato.": "Cleaning, protection, and storage in one guided scan.",
    "Cache, log, cestino e dati sviluppatore: decidi tu cosa eliminare.": "Caches, logs, Trash, and developer files. You choose what to remove.",
    "Avvia la scansione per vedere cache, log, cestino e dati sviluppatore.": "Scan to find caches, logs, Trash, and developer files.",
    "Non ho trovato file temporanei da rimuovere nelle aree consentite.": "No temporary files to remove were found in the available locations.",
    "Ogni file è classificato: di sistema o tuo, e se conviene rimuoverlo.": "Each file is classified by owner and whether it is suitable for removal.",
    "Tutte": "Any", "File grandi": "Large files", "Dimensione minima": "Minimum size",
    "Nessun duplicato": "No duplicates", "Avvia la scansione: confronto il contenuto (SHA-256) di tutti i tipi di file, su tutti i dischi selezionati.": "Scan to compare the contents (SHA-256) of all file types on the selected drives.",
    "Copie identiche di qualsiasi tipo di file, su tutti i dischi collegati.": "Identical copies of any file type across connected drives.",
    "Inventario non ancora caricato": "App inventory not loaded yet", "Leggo le app in /Applications e ~/Applications, con dimensioni e identificativo del bundle.": "Read apps in /Applications and ~/Applications, including size and bundle ID.",
    "Carica applicazioni": "Load applications", "Inventario delle app installate, dimensioni e residui associati.": "Installed apps, their sizes, and related leftovers.",
    "Aggiorna": "Refresh", "Nessun dato trovato": "No data found", "Avvia la scansione per vedere cache e cronologie di Safari, Chrome, Brave, Edge, Arc e Firefox.": "Scan to find caches and history from Safari, Chrome, Brave, Edge, Arc, and Firefox.",
    "Cache, cronologie e attività dei browser. Seleziona solo ciò che vuoi rimuovere.": "Browser caches, history, and activity. Select only what you want to remove.",
    "Protezione non avviata": "Protection has not run yet", "Il controllo cerca pattern noti di adware e programmi indesiderati, senza inviare dati a servizi esterni.": "Check for known adware and unwanted software patterns without sending data to external services.",
    "Avvia controllo": "Start check", "Nessuna minaccia rilevata": "No threats found", "La scansione è euristica e non sostituisce un antivirus.": "This heuristic scan does not replace antivirus software.",
    "Controllo euristico di adware, PUP, agenti di avvio ed estensioni sospette.": "Heuristic checks for adware, PUPs, startup items, and suspicious extensions.",
    "Lettura dei volumi": "Reading drives", "Sto interrogando diskutil per capacità e stato S.M.A.R.T.": "Checking drive capacity and S.M.A.R.T. status.",
    "Cerca dispositivi": "Find devices", "CleanMyDevice rileva Android con ADB e iPhone/iPad via USB. I backup iOS locali sono sempre analizzabili.": "CleanMyDevice finds Android devices with ADB and iPhone or iPad over USB. Local iOS backups can always be scanned.",
    "Nessun dispositivo": "No devices", "Collega un telefono con un cavo, sbloccalo e autorizza il computer. Per Android serve il debug USB; per iPhone serve “Fidati di questo computer”.": "Connect and unlock a phone, then trust this computer. Android requires USB debugging; iPhone requires “Trust This Computer.”",
    "Analizza Android via ADB e gestisci i backup iPhone/iPad sul Mac.": "Scan Android with ADB and manage iPhone or iPad backups on your Mac.",
    "Solo file eliminati e realmente recuperabili, con nome, tipologia e data.": "Only deleted files that can actually be recovered, with name, type, and date.",
    "Scegli dove cercare e premi Cerca file eliminati. Vengono mostrati solo i file che è davvero possibile recuperare, con nome e tipologia.": "Choose where to search and select Find deleted files. Only files that can actually be recovered are shown.",
    "Permessi mancanti, cartelle non leggibili e operazioni fallite.": "Missing permissions, unreadable folders, and failed operations.",
    "Mappa interattiva delle cartelle più pesanti.": "Interactive map of the folders using the most storage.",
    "Guarda dove finisce lo spazio": "See what's using your storage", "Space Lens misura ogni cartella e mostra una mappa interattiva: clicca un settore per entrarci, togli quello che non serve.": "Space Lens measures each folder and shows an interactive map. Select a section to open it and remove what you don't need.",
    "Fai andare il Mac più veloce": "Help your Mac run faster", "Controllo cosa parte da solo all'avvio, quali app usano più memoria e ti propongo operazioni di manutenzione.": "Review startup items, see which apps use the most memory, and get maintenance suggestions.",
    "Elementi di avvio, memoria e manutenzione.": "Startup items, memory, and maintenance.",
    "Permessi, sicurezza, esclusioni e informazioni sul progetto.": "Permissions, security, exclusions, and project information.",
    "Svuota": "Empty", "Apri il log": "Open log", "Riprova": "Try again", "Cerca ora": "Find now", "Cerca dispositivi": "Find devices",
    "Inizializza": "Initialize", "File selezionati": "Selected files", "Seleziona": "Select", "Selezionati": "Selected",
    "Ultima apertura: ": "Last opened: ", "non disponibile": "unavailable", "Tutto pulito": "All clean",
    "Ultimo scan": "Last scan", "Nessun file eliminato recuperabile": "No recoverable deleted files", "Il Cestino è vuoto su tutti i dischi.": "Trash is empty on all drives.",
    "Collega il disco di Time Machine e riprova.": "Connect your Time Machine drive and try again.", "Nell'immagine non ci sono file integri.": "No intact files were found in this image.",
    "Il contenuto del Cestino verrà eliminato definitivamente. Questa azione non può essere annullata.": "Trash contents will be permanently deleted. This action cannot be undone.",
    "Seleziona solo ciò che vuoi rimuovere.": "Select only what you want to remove.", "Apri CleanMyDevice": "Open CleanMyDevice",
    "Il tuo Mac ha bisogno di una rinfrescata?": "Could your Mac use a refresh?", "Spazio recuperabile": "Recoverable space",
    "Risultati limitati per mantenere la ricerca rapida": "Results limited to keep the search fast", "Cerca file per nome": "Search files by name",
    "Avvia scansione": "Start scan", "Aggiornamento": "Update", "Preparazione": "Preparing", "Errore durante la ricerca": "Search error",
    "Fai": "Let your Mac", "il tuo Mac.": "smoothly.", "Locale": "Local", "Ultima attività": "Recent activity",
    "Cosa è successo sul Mac": "What happened on your Mac", "Ancora nessuna attività. Avvia Smart Scan per iniziare.": "No activity yet. Run Smart Scan to get started.",
    "Suggerimento: esegui Smart Scan una volta a settimana e tieni d'occhio i backup iOS locali, spesso tra i file più pesanti.": "Tip: run Smart Scan weekly and check local iOS backups, which can take up a lot of space.",
    "Un attimo di pazienza.": "One moment…", "Il quadro è pronto.": "Your overview is ready.", "Iniziamo da qui.": "Let's start here.",
    "Pulizia consigliata": "Recommended cleanup", "Le categorie più pesanti, già selezionate quando sicure": "Largest categories, preselected when safe",
    "Apri System Junk": "Open System Junk", "I filtri per età usano la data di ultimo accesso registrata da macOS. I file senza questa data non compaiono nei risultati per età.": "Age filters use the last access date recorded by macOS. Files without this date are excluded from age-filtered results.",
    "In ogni gruppo conservo la copia più importante (sistema, app o cartelle personali; a parità la più vecchia). File oltre 64 MB: verifica campionata (primi/ultimi 1 MB).": "Each group keeps the most important copy (system, app, or personal folder; ties go to the oldest). Files over 64 MB are sample-checked (first and last 1 MB).",
    "Gravità massima": "Highest severity", "Alta": "High", "Media": "Medium", "Bassa": "Low",
    "La memoria è sufficiente: non serve \"liberare RAM\".": "Memory is sufficient. There is no need to “free RAM.”",
    "Chiudi le app che usano più memoria qui accanto.": "Close the apps using the most memory here.", "App che usano più memoria": "Apps using the most memory",
    "Le cronologie e i cookie sono dati personali: eliminarli è irreversibile. Chiudi il browser prima di procedere.": "History and cookies are personal data. Deleting them cannot be undone. Close the browser first.",
    "Svuota Cestino richiede un permesso.": "Emptying Trash requires permission.", "Concedi Accesso completo al disco a CleanMyDevice, oppure autorizza Finder quando richiesto: l'app userà Finder come fallback.": "Grant CleanMyDevice Full Disk Access, or authorize Finder if prompted. The app will use Finder as a fallback.",
    "Capacità, spazio purgeable, S.M.A.R.T. e volumi montati.": "Capacity, purgeable space, S.M.A.R.T., and mounted volumes.",
    "Sto interrogando diskutil per capacità e stato S.M.A.R.T.": "Checking capacity and S.M.A.R.T. status.",
    "Lo spazio purgeable è la parte che macOS può liberare automaticamente. CleanMyDevice non formatta, non partiziona e non smonta volumi.": "Purgeable space is storage macOS can free automatically. CleanMyDevice does not format, partition, or unmount drives.",
    "Nome originale non disponibile: il file è ricostruito dal contenuto": "Original name unavailable: file reconstructed from its contents",
    "Disco / SSD": "Drive / SSD", "Cestino": "Trash", "Eliminati dal disco": "Deleted from drive", "Immagine disco": "Disk image",
    "Cerca firme recuperabili nelle aree libere del volume selezionato.": "Search recoverable signatures in free areas of the selected volume.",
    "File eliminati ancora nel Cestino di tutti i dischi: nome, tipo e contenuto intatti.": "Files still in Trash on all drives, with original names and contents.",
    "File cancellati definitivamente ma presenti nell'ultimo backup Time Machine o snapshot APFS.": "Files permanently deleted but still present in the latest Time Machine backup or APFS snapshot.",
    "Ricostruisce file riconosciuti da un'immagine .dmg/.img/.iso.": "Reconstruct files recognized in a .dmg/.img/.iso image.",
    "Cerca file cancellati": "Search for deleted files", "Cerca contenuti ricostruibili nei blocchi non associati ai file correnti.": "Search for reconstructable content in blocks not associated with current files.",
    "Cerca contenuti ricostruibili nei blocchi non associati ai file correnti.": "Search for reconstructable content in blocks not associated with current files.",
    "Scansione grezza in sola lettura.": "Read-only raw scan.",
    "Richiede sia Accesso completo al disco sia l’autorizzazione amministratore di macOS: sono permessi distinti.": "Requires both Full Disk Access and macOS administrator authorization; these are separate permissions.",
    "Attiva Accesso completo al disco per CleanMyDevice in Impostazioni di Sistema, poi riavvia l’app.": "Enable Full Disk Access for CleanMyDevice in System Settings, then restart the app.",
    "Apri permessi": "Open permissions", "Riavvia app": "Restart app",
    "La mappatura esclude i blocchi dei file attuali che il file system consente di identificare; firme residue e metadati possono produrre candidati da verificare. Salva sempre su un disco fisico diverso.": "The map excludes current-file blocks the file system can identify; leftover signatures and metadata may produce candidates that need review. Always save to a different physical drive.",
    "Contenuti ricostruiti per firma: il nome originale non è disponibile e l’integrità va verificata": "Content reconstructed from signatures: the original name is unavailable, and integrity must be checked.",
    "Candidati trovati": "Candidates found",
    "Cerca contenuti rimasti sul disco": "Search for content left on the drive",
    "Scegli il volume che conteneva i file. La scansione legge il disco senza modificarlo e cerca firme ricostruibili; non può garantire che i dati non siano stati sovrascritti o rimossi da TRIM.": "Choose the volume that held the files. The scan reads without modifying the drive and searches for reconstructable signatures; it cannot guarantee the data was not overwritten or removed by TRIM.",
    "Nessun candidato trovato": "No candidates found",
    "Non ho trovato firme integre nei blocchi analizzati. TRIM, sovrascrittura, cifratura o frammentazione possono aver reso i dati irrecuperabili.": "No intact signatures were found in the scanned blocks. TRIM, overwriting, encryption, or fragmentation may have made the data unrecoverable.",
    "La scansione cerca JPEG, PNG, GIF, PDF, MP4, ZIP e database SQLite nei blocchi non associati ai file attuali. Metadati e residui possono generare candidati non validi; file frammentati e formati non riconosciuti potrebbero non essere ricostruiti. APFS cifrato e SSD con TRIM possono impedire il recupero. I nomi originali non sono disponibili.": "The scan searches for JPEG, PNG, GIF, PDF, MP4, ZIP, and SQLite signatures in blocks not associated with current files. Metadata and residue may produce invalid candidates; fragmented files and unrecognized formats may not be reconstructed. Encrypted APFS and SSD TRIM may prevent recovery. Original names are unavailable.",
    "Il ripristino sposta il file fuori dal Cestino": "Restore moves the file out of Trash", "Il recupero copia il file dal backup, che resta intatto": "Recovery copies the file from the backup, which stays untouched",
    "Cosa è recuperabile": "What can be recovered", "Più tardi": "Later",
    "Mettere in quarantena?": "Move to quarantine?", "Metti in quarantena": "Move to quarantine", "Ripulire la cache di Android?": "Clear Android cache?",
    "Eliminare il backup?": "Delete backup?", "Rimuovere l'elemento di avvio?": "Remove startup item?", "Svuotare il Cestino?": "Empty Trash?",
    "Questa operazione non può essere annullata.": "This action cannot be undone.", "Questa azione non può essere annullata.": "This action cannot be undone.",
    "Il file di configurazione verrà spostato nel Cestino e non partirà più all'accesso.": "The configuration file will be moved to Trash and will no longer run at login.",
    "Il backup locale verrà spostato nel Cestino. Potrai ripristinarlo da Finder.": "The local backup will be moved to Trash. You can restore it from Finder.",
    "Inserisci un nome o scegli almeno un filtro prima di cercare": "Enter a name or choose at least one filter before searching",
    "Trovati": "Found", "Nessuna analisi ancora": "No scan yet", "Avvia la scansione": "Start scan", "Ultimo accesso": "Last access",
    "Non disponibile": "Unavailable", "Non trovato": "Not found",
    "Cerco i file nella cartella scelta": "Searching the selected folder for files",
    "Cartella scelta non è disponibile.": "The selected folder is unavailable.",
    "La cartella scelta non è disponibile.": "The selected folder is unavailable.",
    "Non riesco a leggere la cartella scelta.": "The selected folder cannot be read.",
    "Installer e immagini disco": "Installers and disk images",
    "Monitor processi": "Process Monitor", "CPU, memoria e processi attivi": "CPU, memory, and active processes",
    "Controlla risorse, proprietario e stato di ogni processo in esecuzione.": "Review resource use, owner, and status for every running process.",
    "Aggiorna ora": "Refresh now", "Cerca processo": "Search processes", "Nome, PID, utente o percorso": "Name, PID, user, or path",
    "Elenco": "List", "Tutti i processi": "All processes", "Solo il mio utente": "My user only", "Ordina per": "Sort by",
    "Uso CPU": "CPU usage", "Memoria residente": "Resident memory", "Nome": "Name", "Stato · tempo": "Status · elapsed",
    "Memoria": "Memory", "Virtuale": "Virtual", "Utente": "User", "Stato": "State", "Tempo": "Time", "Azione": "Action",
    "Processi rilevati": "Processes found", "CPU complessiva": "Combined CPU", "Memoria residente (RSS)": "Resident memory (RSS)",
    "La somma può superare 100% su più core": "The total can exceed 100% across multiple cores",
    "Stima aggregata dei processi elencati": "Estimated total for the listed processes",
    "Aggiornamento automatico ogni 5 secondi mentre questa sezione è aperta.": "Refreshes every 5 seconds while this section is open.",
    "Clicca un’intestazione per ordinare; scorri orizzontalmente per le altre colonne. Aggiornamento automatico ogni 5 secondi.": "Click a heading to sort; scroll horizontally to see the other columns. Refreshes every 5 seconds.",
    "I dati GPU per singolo processo richiedono il campionamento privilegiato di macOS; al momento la colonna mostra N/D.": "Per-process GPU data requires privileged macOS sampling; the column currently shows N/A.",
    "Dati GPU non disponibili: macOS richiede privilegi amministratore per il campionamento per processo.": "GPU data unavailable: macOS requires administrator privileges for per-process sampling.",
    "Dato GPU non disponibile senza campionamento privilegiato": "GPU data unavailable without privileged sampling.",
    "Elenco processi": "Process list", "App": "App", "Processo": "Process", "Termina": "Quit", "Termina processo": "Quit process",
    "Protetto": "Protected", "Processo di sistema protetto": "Protected system process", "Appartiene a un altro utente": "Owned by another user",
    "Puoi terminare i processi del tuo utente. App e processi protetti da macOS non si possono terminare qui. La chiusura può far perdere dati non salvati.": "You can quit processes owned by your account. macOS protected processes and apps cannot be stopped here. Quitting may lose unsaved data.",
    "Lettura dei processi in corso…": "Loading processes…", "Nessun processo corrisponde ai filtri.": "No processes match these filters.", "Nessun processo trovato.": "No processes found.",
    "Terminare questo processo?": "Quit this process?", "Il processo non è più in esecuzione": "The process is no longer running",
    "Il processo è cambiato dall'ultimo aggiornamento; aggiorna l'elenco": "The process changed since the last refresh. Refresh the list.",
    "Il processo è protetto": "This process is protected",
    "La richiesta di chiusura inviata a": "Quit request sent to", "Segnale di chiusura inviato a": "Quit signal sent to",
    "non ha accettato la richiesta di chiusura": "did not accept the quit request", "macOS non ha consentito di terminare": "macOS did not allow",
    "L'aggiornamento automatico è in corso": "Automatic refresh is running",
    "Risultati dettagliati": "Detailed results",
    "Analizza prestazioni": "Analyze performance",
    "Tutti gli elementi trovati, raggruppati per sezione": "Every result found, grouped by section",
    "Cronologia e cookie richiedono una tua selezione esplicita.": "History and cookies require your explicit selection.",
    "Privacy e browser": "Privacy and browsers",
    "Nessun elemento trovato in questa sezione.": "No items found in this section.",
    "Apri strumento": "Open tool",
    "Elimina definitivamente": "Delete permanently",
    "Già nel Cestino": "Already in Trash",
    "Utility disco": "Disk Utility", "Utility Disco": "Disk Utility",
    "Pronto": "Ready", "Analizza": "Scan", "Soglia 100 MB": "100 MB threshold",
    "Confronto SHA-256": "SHA-256 comparison", "Inventario": "Inventory",
    "App e residui": "Apps and leftovers", "Browser e recenti": "Browsers and recent items",
    "Adware e persistenza": "Adware and persistence", "S.M.A.R.T. e capacità": "S.M.A.R.T. and capacity",
    "Collega Android, iPhone e backup": "Connect Android, iPhone, or backups",
    "Mappa dello spazio": "Storage map", "Avvio e memoria": "Startup and memory",
    "Dispositivo": "Device", "Telefono collegato": "Phone connected", "Nessun telefono": "No phone connected",
    "Collega Android o iPhone via USB": "Connect an Android or iPhone via USB",
    "Android, iPhone e backup": "Android, iPhone, and backups",
    "Spazio disco": "Disk storage", "Volume di avvio": "Startup volume", "Dettagli": "Details",
    "Apri log": "Open log", "Nessuna analisi": "No scan yet",
    "Log solo in ~/Library/Logs/CleanMyDevice.log": "Log stored only at ~/Library/Logs/CleanMyDevice.log",
    "Progetto indipendente e clean-room. Ispirato alle categorie funzionali di CleanMyMac e Disk Drill; nessun codice, asset o marchio di terzi.": "Independent clean-room project inspired by CleanMyMac and Disk Drill feature categories; no third-party code, assets, or trademarks.",
    "Progetto indipendente, senza telemetria e senza rete.": "Independent project with no telemetry or network access.",
    "Questa eliminazione è irreversibile. Controlla l'elenco prima di confermare.": "This deletion cannot be undone. Review the list before confirming.",
    "elementi sono già nel Cestino e verranno eliminati definitivamente; gli altri saranno spostati nel Cestino.": "items are already in Trash and will be permanently deleted; the rest will be moved to Trash.",
    "La selezione include cronologia o cookie. I browser dovrebbero essere chiusi prima della pulizia.": "The selection includes browser history or cookies. Close browsers before cleanup."
  });

  function translate(text, locale) {
    if (!String(locale || "").toLowerCase().startsWith("en")) return text;
    const trimmed = String(text).trim();
    if (EN[trimmed]) return text.replace(trimmed, EN[trimmed]);
    let match = trimmed.match(/^(\d+) elementi nelle sezioni di pulizia$/);
    if (match) return text.replace(trimmed, `${match[1]} items across cleanup sections`);
    match = trimmed.match(/^(\d+) elementi$/);
    if (match) return text.replace(trimmed, `${match[1]} items`);
    match = trimmed.match(/^(\d+) selezionati$/);
    if (match) return text.replace(trimmed, `${match[1]} selected`);
    match = trimmed.match(/^(\d+) elementi sono già nel Cestino e verranno eliminati definitivamente; gli altri saranno spostati nel Cestino\.$/);
    if (match) return text.replace(trimmed, `${match[1]} items are already in Trash and will be permanently deleted; the rest will be moved to Trash.`);
    match = trimmed.match(/^Ciao,\s+(.+)$/);
    if (match) return text.replace(trimmed, `Hello, ${match[1]}`);
    match = trimmed.match(/^Non ci sono file sopra (.+?) con questo filtro per età\.$/);
    if (match) return text.replace(trimmed, `There are no files over ${match[1]} that match this age filter.`);
    match = trimmed.match(/^(.+?) · Il tuo Mac ha bisogno di una rinfrescata\?$/);
    if (match) return text.replace(trimmed, `${match[1]} · Could your Mac use a refresh?`);
    match = trimmed.match(/^Spazio quasi esaurito\.\s+Restano\s+(.+?)\s+su\s+(.+?)\.\s+Avvia Smart Scan per liberare cache e file temporanei\.$/);
    if (match) return text.replace(trimmed, `Almost out of storage. ${match[1]} free of ${match[2]}. Run Smart Scan to clear caches and temporary files.`);
    match = trimmed.match(/^Restano\s+(.+?)\s+su\s+(.+?)\.\s+Avvia Smart Scan per liberare cache e file temporanei\.$/);
    if (match) return text.replace(trimmed, `${match[1]} free of ${match[2]}. Run Smart Scan to clear caches and temporary files.`);
    match = trimmed.match(/^([\d.,]+)\s+GB liberi di\s+([\d.,]+)\s+GB$/);
    if (match) return text.replace(trimmed, `${match[1]} GB free of ${match[2]} GB`);
    match = trimmed.match(/^([\d.,]+)\s+GB liberi$/);
    if (match) return text.replace(trimmed, `${match[1]} GB free`);
    match = trimmed.match(/^Trovati\s+(\d+)\s+file\s+su\s+([\d.,]+)\s+elementi(.*)$/);
    if (match) return text.replace(trimmed, `Found ${match[1]} files across ${match[2]} items${match[3] ? " · reached the result or scan limit" : ""}`);
    match = trimmed.match(/^Analizzati\s+([\d.,]+)\s+elementi\s+·\s+([\d.,]+)\s+risultati$/);
    if (match) return text.replace(trimmed, `Checked ${match[1]} items · ${match[2]} results`);
    match = trimmed.match(/^Analizzati\s+(\d+)\s+elementi\s+·\s+(\d+)\s+risultati$/);
    if (match) return text.replace(trimmed, `Checked ${match[1]} items · ${match[2]} results`);
    match = trimmed.match(/^Controllati\s+([\d.,]+)\s+elementi(?:\s+·\s+(\d+)\s+cartelle non leggibili)?(?:\s+·\s+risultati limitati per mantenere la ricerca rapida)?$/);
    if (match) return text.replace(trimmed, `Checked ${match[1]} items${match[2] ? ` · ${match[2]} unreadable folders` : ""}${trimmed.includes("risultati limitati") ? " · results limited to keep the search fast" : ""}`);
    match = trimmed.match(/^([\d.,]+)\+?\s+file\s+·\s+(.+)$/);
    if (match) return text.replace(trimmed, `${match[1]}${trimmed.includes("+") ? "+" : ""} files · ${match[2]}`);
    match = trimmed.match(/^Ricerca completata\s+·\s+([\d.,]+)\s+risultati$/);
    if (match) return text.replace(trimmed, `Search complete · ${match[1]} results`);
    match = trimmed.match(/^Trovati\s+(\d+)\s+file grandi$/);
    if (match) return text.replace(trimmed, `Found ${match[1]} large files`);
    match = trimmed.match(/^Gravità\s+(.+)$/);
    if (match) return text.replace(trimmed, `Severity ${translate(match[1], locale).trim().toLowerCase()}`);
    match = trimmed.match(/^(\d+) di (\d+) file recuperabili · (.+)$/);
    if (match) return text.replace(trimmed, `${match[1]} of ${match[2]} recoverable files · ${match[3]}`);
    match = trimmed.match(/^(\d+) di (\d+) candidati trovati · (.+)$/);
    if (match) return text.replace(trimmed, `${match[1]} of ${match[2]} candidates found · ${match[3]}`);
    match = trimmed.match(/^(\d+) candidati trovati · verifica i file dopo il recupero$/);
    if (match) return text.replace(trimmed, `${match[1]} candidates found · check files after recovery`);
    match = trimmed.match(/^Ho escluso dalla mappatura ([\d.,]+) file compressi che macOS non espone come blocchi raw\. Verifica i candidati: alcuni potrebbero provenire da residui di sistema\.$/);
    if (match) return text.replace(trimmed, `Excluded ${match[1]} compressed files that macOS does not expose as raw blocks. Review candidates because some may come from system remnants.`);
    match = trimmed.match(/^Nessun file sopra\s+(.+)\s+con questo filtro per età\.$/);
    if (match) return text.replace(trimmed, `No files larger than ${match[1]} match this last-opened filter.`);
    match = trimmed.match(/^Mostra altri\s+(\d+)$/);
    if (match) return text.replace(trimmed, `Show ${match[1]} more`);
    match = trimmed.match(/^Cartelle ignorate:\s+(\d+)$/);
    if (match) return text.replace(trimmed, `Folders skipped: ${match[1]}`);
    match = trimmed.match(/^(.+) \(PID (\d+)\) riceverà una richiesta di chiusura\. Il programma potrebbe perdere dati non salvati\.$/);
    if (match) return text.replace(trimmed, `${match[1]} (PID ${match[2]}) will receive a quit request. The program may lose unsaved data.`);
    match = trimmed.match(/^Richiesta di chiusura inviata a (.+)$/);
    if (match) return text.replace(trimmed, `Quit request sent to ${match[1]}`);
    match = trimmed.match(/^Segnale di chiusura inviato a (.+)$/);
    if (match) return text.replace(trimmed, `Quit signal sent to ${match[1]}`);
    match = trimmed.match(/^(.+) non ha accettato la richiesta di chiusura$/);
    if (match) return text.replace(trimmed, `${match[1]} did not accept the quit request`);
    match = trimmed.match(/^macOS non ha consentito di terminare (.+)$/);
    if (match) return text.replace(trimmed, `macOS did not allow ${match[1]} to quit`);
    match = trimmed.match(/^(\d+) app$/);
    if (match) return text.replace(trimmed, `${match[1]} apps`);
    return text;
  }

  function apply(root, locale) {
    if (!root || !String(locale || "").toLowerCase().startsWith("en")) return;
    const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    const nodes = [];
    while (walker.nextNode()) nodes.push(walker.currentNode);
    for (const node of nodes) {
      const parent = node.parentElement;
      if (parent?.closest(".name, .code, .file-search-path, [data-no-translate]")) continue;
      node.nodeValue = translate(node.nodeValue, locale);
    }
    for (const element of root.querySelectorAll("[placeholder], [title], [aria-label]")) {
      for (const attr of ["placeholder", "title", "aria-label"]) {
        if (element.hasAttribute(attr)) element.setAttribute(attr, translate(element.getAttribute(attr), locale));
      }
    }
  }

  window.CleanMyDeviceI18N = { apply, translate };
})();
