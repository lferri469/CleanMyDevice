# Space Lens dimensioni Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Impedire a Space Lens di contare la directory virtuale `/.nofollow/` come parte del disco e di ripristinare risultati che la includono.

**Architecture:** Normalizzare i percorsi prima di confrontarli con l'elenco delle directory escluse. Versionare gli snapshot per rifiutare mappe salvate con il confronto non corretto; una nuova scansione produce i dati aggiornati.

**Tech Stack:** Swift 5, Foundation, AppKit.

**Spec:** `docs/superpowers/specs/2026-11-09-smart-scan-and-space-lens.md`

## Global Constraints

- macOS 14 o successivo; nessuna dipendenza aggiuntiva.
- Non seguire link simbolici e non includere directory virtuali fuori dal volume.
- Non mostrare una mappa salvata con conteggi contaminati.

## Review Focus

- Percorso `/.nofollow/` con barra finale: deve essere escluso come `/.nofollow`.
- Percorso radice `/`: la normalizzazione deve preservarlo correttamente.
- Snapshot versione precedente: non deve essere caricato.
- Radice cartella scelta dall'utente: scansione invariata per percorsi diversi dal volume di avvio.
- Risultato al riavvio: resta disponibile solo dopo una scansione compatibile.

---

### Task 1: Esclusione e snapshot Space Lens

**Files:**
- Modify: `Sources/Services/SpaceLensService.swift`

**Interfaces:**
- Consumes: percorsi restituiti da `FileManager.contentsOfDirectory` e snapshot salvati in plist.
- Produces: confronto dei percorsi che ignora la barra finale e snapshot versione 2.

- [ ] Normalizzare i percorsi dei candidati prima di confrontarli con `skip`, mantenendo `/` valido.
- [ ] Incrementare la versione snapshot e caricare solo il formato corretto.
- [ ] Ricompilare e avviare l'app; la mappa incompatibile deve richiedere una nuova scansione invece di mostrare 632 GB.
