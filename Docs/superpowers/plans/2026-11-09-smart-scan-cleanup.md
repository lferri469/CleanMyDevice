# Revisione Smart Scan e pulizia Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rendere visibili e selezionabili i risultati Smart Scan per categoria, con scelta esplicita tra Cestino ed eliminazione definitiva.

**Architecture:** Il backend mantiene le scansioni correnti per junk, file grandi e privacy. L'interfaccia Smart Scan riusa tali risultati in un unico riepilogo raggruppato e invia ID selezionati più modalità di pulizia. Il servizio di pulizia valida ogni elemento contro il tipo di scansione e i percorsi protetti.

**Tech Stack:** Swift 5, AppKit, HTML/CSS/JavaScript locale in WKWebView.

**Spec:** `docs/superpowers/specs/2026-11-09-smart-scan-and-space-lens.md`

## Global Constraints

- macOS 14 o successivo; nessuna dipendenza aggiuntiva.
- La scansione non modifica i file.
- Cronologia e cookie non sono mai selezionati automaticamente.
- L'eliminazione definitiva richiede selezione manuale e conferma esplicita.
- Esclusioni persistenti e percorsi protetti continuano a prevalere.

## Review Focus

- Cookie e cronologia: presenti in elenco, deselezionati di default e selezionabili solo con consenso esplicito.
- Elementi già nel Cestino: restano marcati come eliminazione definitiva, mai presentati come spostabili nuovamente nel Cestino.
- Directory annidate selezionate insieme ai figli: rimozione delle duplicazioni annidate prima della pulizia.
- Elementi scomparsi o esclusi dopo la scansione: errore per singolo elemento senza eliminare altro.
- Risultati che eccedono il primo gruppo visibile: tutti consultabili nel dettaglio Smart Scan.

---

### Task 1: Elenco completo dei risultati Smart Scan

**Files:**
- Modify: `Resources/web/app.js`
- Modify: `Resources/web/styles.css`
- Modify: `Sources/Services/PrivacyScanner.swift`

**Interfaces:**
- Consumes: snapshot `junk.groups`, `large`, `privacy` già forniti dal backend.
- Produces: gruppi Smart Scan per junk, file grandi e privacy; righe per ogni candidato; Firefox history/cookie come elementi `.review` non selezionati.

- [ ] Aggiungere i percorsi browser Firefox per cronologia e cookie alla scansione per profilo, preservando `risk: .review` e `selected: false`.
- [ ] Renderizzare in Smart Scan i gruppi di junk, file grandi e privacy usando i rispettivi insiemi di selezione esistenti.
- [ ] Mostrare tutti gli elementi dei gruppi nel dettaglio Smart Scan e conservare i pulsanti per aprire le pagine di categoria.
- [ ] Impostare l'altezza uniforme delle schede di riepilogo dashboard e gestire testo lungo senza disallineare la riga.
- [ ] Ricompilare l'app e controllare che l'interfaccia si avvii.

### Task 2: Modalità di pulizia esplicita

**Files:**
- Modify: `Sources/Core/Safety.swift`
- Modify: `Sources/Services/CleanerService.swift`
- Modify: `Sources/Backend/Backend.swift`
- Modify: `Resources/web/app.js`
- Modify: `Resources/web/styles.css`

**Interfaces:**
- Consumes: ID delle righe selezionate nei risultati correnti.
- Produces: comando `clean` con `mode` uguale a `trash` o `permanent`; validazione permanente limitata a elementi scannerizzati e percorsi non protetti.

- [ ] Distinguere la modalità scelta dall'utente dal marcatore esistente `ScanItem.permanent`, che indica gli elementi già nel Cestino.
- [ ] Aggiungere pulizia permanente per candidati selezionati di junk, privacy e file grandi, con validazione diversa per ciascuno scope e controllo delle esclusioni.
- [ ] Mantenere il comportamento Cestino per impostazione predefinita e la cancellazione intrinsecamente definitiva per gli elementi già nel Cestino.
- [ ] Presentare due azioni separate; l'azione permanente apre una conferma che mostra gli elementi e chiarisce che non sono recuperabili.
- [ ] Dopo ogni operazione, rimuovere dalla UI solo i percorsi riusciti e aggiornare conteggi e spazio.
- [ ] Ricompilare l'app e controllare che si avvii.
