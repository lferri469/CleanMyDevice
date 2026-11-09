# Revisione Smart Scan e correzione Space Lens

## Intento

Mostrare in un unico dettaglio Smart Scan tutti gli elementi rilevati nelle categorie di pulizia, compresi i dati dei browser, e consentire di scegliere dopo la scansione se spostarli nel Cestino o eliminarli definitivamente. Cronologia e cookie sono selezionabili dall'utente ma non sono preselezionati. Le schede della dashboard devono avere altezze e allineamenti coerenti.

Space Lens deve escludere la directory virtuale `/.nofollow/` e non ripristinare mappe salvate che includono il conteggio errato.

## Approccio

Si adotta una revisione unica in Smart Scan, con risultati raggruppati per System Junk, file grandi e privacy/browser. Le pagine dei singoli strumenti restano disponibili. È stata considerata l'alternativa di mantenere solo i riepiloghi Smart Scan e indirizzare ai dettagli separati; non la scegliamo perché non risolve il problema di trovare i dati browser nel dettaglio della scansione.

## Comportamento

- La scansione resta non distruttiva e mostra le righe disponibili per ogni categoria; nessun risultato è nascosto dietro un conteggio senza un modo chiaro di aprirlo.
- Cache sicure possono mantenere la selezione predefinita esistente. Cronologia, cookie e altri dati personali restano deselezionati.
- Dopo la scansione, l'utente sceglie Cestino o eliminazione definitiva. La seconda richiede una conferma distinta con quantità, spazio e nomi degli elementi selezionati.
- Le azioni accettano solo risultati correnti degli scanner, rispettano esclusioni e percorsi protetti; gli elementi già nel Cestino sono sempre definitivi.
- PrivacyScanner include anche i database di cronologia e cookie dei profili Firefox, marcandoli come dati personali.
- Le schede della dashboard si allineano su righe di altezza uniforme e mantengono leggibili i testi lunghi.
- Space Lens confronta i percorsi esclusi dopo normalizzazione della barra finale e invalida gli snapshot incompatibili; al primo avvio dopo la correzione sarà necessaria una nuova scansione.

## Vincoli e non obiettivi

- Nessuna cancellazione automatica durante o subito dopo la scansione.
- Nessun elemento di sistema, percorso escluso o radice di cartella può diventare cancellabile.
- Non si cambia il flusso di disinstallazione app, recupero file, formattazione dischi o quarantena malware.
- Non si aggiungono dipendenze esterne.
