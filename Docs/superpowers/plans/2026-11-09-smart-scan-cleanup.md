# Smart Scan Review and Cleanup — Implementation Plan

> **For agentic workers:** Follow the `superpowers:executing-plans` skill and implement this plan task by task. Track progress with the checkboxes below.

**Goal:** Show and let users select Smart Scan results by category, with an explicit choice between Trash and permanent deletion.

**Architecture:** The backend keeps current scans for junk, large files, and privacy. Smart Scan reuses those results in one grouped summary and sends selected IDs plus the cleanup mode. The cleanup service validates each item against its scan type and protected paths.

**Tech stack:** Swift 5, AppKit, local HTML/CSS/JavaScript in WKWebView.

**Spec:** `Docs/superpowers/specs/2026-11-09-smart-scan-and-space-lens.md`

## Global constraints

- macOS 14 or later; no additional dependencies.
- Scanning does not modify files.
- History and cookies are never selected automatically.
- Permanent deletion requires manual selection and explicit confirmation.
- Persistent exclusions and protected paths always take precedence.

## Review focus

- Cookies and history appear in the list, are unselected by default, and can be selected only with explicit consent.
- Items already in Trash remain marked for permanent deletion and are never presented as movable to Trash again.
- If a directory and its child are selected together, remove nested duplicates before cleanup.
- If an item disappears or becomes excluded after scanning, report an item-level error without deleting anything else.
- Every result beyond the first visible group remains available in Smart Scan details.

---

### Task 1: Full Smart Scan results list

**Files:**
- Modify: `Resources/web/app.js`
- Modify: `Resources/web/styles.css`
- Modify: `Sources/Services/PrivacyScanner.swift`

**Interfaces:**
- Consumes: `junk.groups`, `large`, and `privacy` snapshots already supplied by the backend.
- Produces: Smart Scan groups for junk, large files, and privacy; one row per candidate; Firefox history/cookies as unselected `.review` items.

- [ ] Add Firefox profile history and cookie paths to scanning, preserving `risk: .review` and `selected: false`.
- [ ] Render junk, large-file, and privacy groups in Smart Scan using their existing selection sets.
- [ ] Show every group item in Smart Scan details and keep the buttons that open category pages.
- [ ] Give Dashboard summary cards a uniform height and handle long text without misaligning the row.
- [ ] Rebuild the app and check that the interface starts.

### Task 2: Explicit cleanup mode

**Files:**
- Modify: `Sources/Core/Safety.swift`
- Modify: `Sources/Services/CleanerService.swift`
- Modify: `Sources/Backend/Backend.swift`
- Modify: `Resources/web/app.js`
- Modify: `Resources/web/styles.css`

**Interfaces:**
- Consumes: IDs of rows selected in current scan results.
- Produces: a `clean` command with `mode` set to `trash` or `permanent`; permanent deletion is validated against scanned items and unprotected paths.

- [ ] Separate the user-selected cleanup mode from the existing `ScanItem.permanent` marker, which means an item is already in Trash.
- [ ] Add permanent cleanup for selected junk, privacy, and large-file candidates, with scope-specific validation and exclusion checks.
- [ ] Keep Trash as the default and preserve permanent deletion for items already in Trash.
- [ ] Show two separate actions. Permanent deletion opens a confirmation that lists the items and explains they cannot be recovered.
- [ ] After each operation, remove only successful paths from the UI and update counts and storage.
- [ ] Rebuild the app and check that it starts.
