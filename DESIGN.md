# CleanMyDevice — Design Document

> Version 1.0 — November 6, 2026
> Author: AI-assisted development (clean-room)
> Operational plan and gap analysis: [`NEXT_STEPS.md`](NEXT_STEPS.md)

---

## 1. Vision

CleanMyDevice is a single macOS app for **maintenance, cleanup, protection, and data recovery** across Mac, iPhone/iPad, and Android. It brings together categories commonly covered by CleanMyMac 5 (Mac cleanup and protection) and Disk Drill 6 (data recovery and disk diagnostics), with tools for connected mobile devices.

The experience centers on **one Smart Scan**, one visual language, and one place to review recoverable storage, risks, disk health, and connected devices.

### Principles

1. **Safety first** — no permanent deletion without explicit confirmation; prefer Trash; allowlist paths; no `sudo`; no writes to system volumes.
2. **Transparency** — each item shows its path, size, category, and risk. The user chooses what to clean.
3. **Reversibility** — move items to Trash, quarantine malware, and keep a local operation log.
4. **Native** — AppKit shell with WKWebView and a Swift backend for direct file access, a genuine macOS window, and precise visual control without external runtimes.
5. **Clean-room** — functionality is inspired by publicly documented products; no code, assets, icons, strings, or marks are copied from CleanMyMac or Disk Drill.
6. **Privacy** — no data leaves the Mac; no telemetry; logs remain local.

### Non-goals for v1

- It is not an antivirus with cloud definitions. It is a heuristic detector for adware/PUPs and persistence mechanisms.
- It is not a general partitioning or formatting tool; it does not write to the system disk structure.
- It does not bypass FileVault, SIP, TCC, or iOS protections.
- It does not promise to recover every file. Full APFS recovery requires raw access and additional implementation stages.
- Windows and Linux are not supported as host systems (roadmap).

---

## 2. Reference analysis

### 2.1 CleanMyMac 5.7.3 (MacPaw) — feature inventory

Based on an installed bundle, Info.plist, public localizations, and vendor documentation. No code or assets were copied.

| Area | Observed features | CleanMyDevice priority |
| --- | --- | --- |
| Smart Care | One scan, score, guided cleanup | P0 |
| System Junk | User caches, logs, Trash, leftovers, iOS backups, developer data | P0 |
| Large & Old Files | Large and old files, filters, previews | P0 |
| Duplicates | Content-based duplicates, automatic selection | P0 |
| Applications | App inventory, sizes, uninstall with leftovers | P0 |
| Privacy | Browser caches/history, recent items, clipboard | P0 |
| Malware Removal | Adware/PUP scan, quarantine | P0 |
| Protection | Persistent monitoring, notifications | P1 |
| Performance | Maintenance, login items, startup agents | P1 |
| Space Lens | Visual storage map | P2 |
| Shredder | Secure deletion | P2 (with warnings) |
| Menu bar / scheduler | Scheduled cleanup | P2 |

### 2.2 Disk Drill 6.3 (CleverFiles) — feature inventory

Based on the bundle, nib files, and public documentation.

| Area | Observed features | CleanMyDevice priority |
| --- | --- | --- |
| Recovery | Quick/deep scan, previews, filters, sessions | P0 (carving from images/folders) |
| Disks | Physical disks, volumes, RAID, NAS/SSH, Time Machine | P1 |
| Health | S.M.A.R.T., bad blocks, diagnostics | P0 (S.M.A.R.T. via `diskutil`) |
| Backup | Byte-to-byte, SHA-256 | P1 |
| Duplicates / Cleanup | Duplicates and storage | P0 (shared with Duplicates module) |
| iOS | Photos, messages, contacts, calendars, notes, history | P1 (local backups) |
| Android | Disk, files, media | P0 (ADB) |
| Data protection | Continuous recovery, snapshots | P2 |
| Boot disk / installer | Safe workflow | P2 |

### 2.3 Phones

- **Android:** ADB is installed on the development machine. We can read storage, main folders, and large files, back up photos/videos, and trim caches with documented shell commands.
- **iOS:** Direct scanning requires `libimobiledevice` and the user to select “Trust This Computer.” Otherwise, the app detects the USB device, shows local backups, and guides the user. It does not bypass passcodes or encryption.
- **Rule:** copy phone data first; delete only after explicit selection. Never delete system data.

---

## 3. Requirements

### 3.1 Functional (v1 MVP)

**Mac**

- RF-M1 Smart Scan with progress, cancellation, and summary.
- RF-M2 System Junk categories with sizes, risk, and selection.
- RF-M3 Large/old files with configurable thresholds and Finder/Trash actions.
- RF-M4 Duplicates grouped by SHA-256 with conservative selection.
- RF-M5 App inventory, size, version, and uninstall to Trash.
- RF-M6 Privacy: browser caches and recent items, distinguishing “safe” from “review.”
- RF-M7 Malware: scan LaunchAgents/Daemons and suspicious plugins; support quarantine.
- RF-M8 Disk health: capacity, purgeable space, S.M.A.R.T., and FileVault.
- RF-M9 Cleanup with confirmation, Trash, log, and recovered-space summary.
- RF-M10 CLI self-test and JSON mode for automated verification.
- RF-M11 Guided onboarding for permissions, safety, and the first scan.
- RF-M12 Persistent exclusions enforced by scanners and cleanup.
- RF-M13 Quarantine manifest and restore to the original location or Downloads.

**Devices**

- RF-D1 Detect Android through ADB; show storage, model, OS version, and main folders.
- RF-D2 Back up Android photos/videos to a selected local folder.
- RF-D3 Trim Android caches with confirmation and a report.
- RF-D4 Detect iOS over USB; show local backups, sizes, and dates.
- RF-D5 Move outdated iOS backups to Trash with confirmation.

**Recovery**

- RF-R1 Scan folders and disk images (`.dmg`, `.img`, `.iso`, `.raw`) and carve JPEG, PNG, GIF, PDF, ZIP, MP4, and SQLite.
- RF-R2 Preview metadata, offset, estimated size, and confidence.
- RF-R3 Recover candidates to a separate destination without writing to the source.
- RF-R4 Explain APFS/TRIM limitations and the need for raw access for deeper recovery.

### 3.2 Non-functional

- Cold start under 2 seconds; UI remains at 60 fps during background scans.
- Use `du` for large cache directories with limits and cancellation.
- No crash on protected/TCC paths; collect and display errors.
- Reproducible build with `./build.sh`; no required external dependencies.
- Works offline. Log at `~/Library/Logs/CleanMyDevice.log`.
- Accessibility: VoiceOver labels, contrast, targets of at least 28 pt, keyboard navigation.

---

## 4. Architecture

```
┌──────────────────────────────────────────────────────────────┐
│              AppKit + WKWebView (macOS 14+)                  │
│  Sidebar · Dashboard · Module Views · Modal · Toast (HTML/CSS)│
│                  WebBridge (JS ⇄ Swift)                       │
└───────────────────────────┬──────────────────────────────────┘
                            │ JSON commands / state snapshots
┌───────────────────────────▼──────────────────────────────────┐
│                         Backend                               │
│ background queue · progress · cancellation · errors · state  │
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

### 4.1 Modules

| Module | Responsibility | Dependencies |
| --- | --- | --- |
| `AppDelegate` | AppKit window, menus, UI loading, diagnostic snapshots | WebKit |
| `WebBridge` | JSON channel between JS and Swift; state/events | WebKit |
| `Backend` | App state, UI commands, orchestration | scanners, cleaner |
| `JunkScanner` | Allowlist rules, sizes, risk | Shell, Safety |
| `LargeFilesScanner` | Home-folder enumeration and thresholds | FileManager |
| `DuplicateScanner` | Group by size + SHA-256 | CryptoKit |
| `ApplicationScanner` | App bundles, size, metadata, icons | Bundle/FileManager |
| `PrivacyScanner` | Browser caches/history and recent items | FileManager |
| `MalwareScanner` | LaunchAgents/Daemons, heuristics, quarantine | Shell/plist |
| `DiskHealthService` | Volumes, capacity, S.M.A.R.T. | diskutil |
| `PhoneService` | ADB, iOS USB, local backups | adb, system_profiler |
| `RecoveryService` | Carving from images/folders | FileHandle |
| `CleanerService` | Trash, quarantine, log | NSWorkspace/FileManager |
| `SafetyPolicy` | Allowlist and protected paths | — |

### 4.2 Technology choices

- **AppKit + WKWebView:** native window and lifecycle; HTML/CSS/JS bundled locally for precise visual control. The Swift backend remains the only layer that touches files and processes. No external runtime or server.
- **Original 3D icons:** modeled and rendered with Blender 5.2, then optimized in `Resources/web/icons`; reproducible scripts live in `Tools/`.
- **No SPM required:** direct `swiftc` compilation and `.app` bundle generated by `build.sh`, following the user's reference project.
- **No third-party dependencies:** CryptoKit for SHA-256 and `Process` for `diskutil`/`adb`/`mdls`.
- **Concurrency:** `DispatchQueue.global` with callbacks on the main queue; Swift 5 language mode for compatibility.
- **Persistence:** in-memory state and a local log. No sensitive data is retained or sent.
- **Distribution:** local ad-hoc signing (`codesign -s -`); hardened runtime is optional in a later phase.

---

## 5. Data model (excerpt)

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

## 6. Safety rules

### 6.1 Cleanup allowlist

Only paths under:

- `~/Library/Caches`
- `~/Library/Logs`
- `~/Library/Developer/Xcode/DerivedData`
- `~/Library/Developer/Xcode/iOS DeviceSupport`
- `~/Library/Developer/CoreSimulator/Caches`
- `~/Library/Saved Application State`
- `~/.Trash` (explicit empty operation)
- Known browser caches
- Files selected by the user in Large Files / Duplicates / Applications

### 6.2 Absolute prohibitions

- `/`, `/System`, `/Library`, `/usr`, `/bin`, `/sbin`, `/private`, the `/Applications` root, the home folder itself, and `~/Library` itself.
- System files, kernel extensions, configuration profiles, certificates, Keychain, Mail/Photos databases.
- `sudo`, `rm -rf` on unverified paths, or writes to raw devices.

### 6.3 Risk levels

- **safe:** regenerable caches, logs, DerivedData — preselected.
- **review:** Xcode archives, iOS backups, browser history, app caches — not preselected.
- **protected:** never selectable; shown for information only.

### 6.4 Deletion

1. Run `SafetyPolicy.validate(url)` and resolve symlinks.
2. Use `FileManager.trashItem` (or `removeItem` only inside Trash, with a second confirmation).
3. Check the result, refresh storage, and write to the log.
4. On error, do not retry destructively; show the user a message.

### 6.5 Malware quarantine

- Move the suspicious file to `~/Library/Application Support/CleanMyDevice/Quarantine/<timestamp>/`.
- Do not run, upload, or delete system binaries.
- For a LaunchAgent, move its plist so it does not load at login.
- Keep a log and provide a manual restore option.

---

## 7. UI / design system

### 7.1 Inspiration

The **style** reference is CleanMyMac 5: translucent dark sidebar, light content area with pastel gradients, rounded cards, scan ring, colorful icons, and SF Pro Rounded typography. No assets, icons, sounds, text, or marks are reused.

### 7.2 Palette

| Token | Value |
| --- | --- |
| `ink` | #17171C |
| `sidebar` | #1C1C22 (85% opacity) |
| `canvasTop` | #F8F6FF |
| `canvasBottom` | #EAF3FF |
| `violet` | #7C5CFC |
| `pink` | #FF5FA2 |
| `cyan` | #38C6F4 |
| `mint` | #35D6A4 |
| `amber` | #FFB84D |
| `danger` | #FF5D5D |
| `card` | #FFFFFF at 72% |
| `stroke` | #FFFFFF at 55% |

### 7.3 Typography

- Display: SF Pro Rounded, 34–40 pt, semibold.
- Headings: 22–28 pt, semibold.
- Body: 13–15 pt, regular.
- Labels: 11–12 pt, medium, 0.4 tracking.
- Numbers: tabular digits for sizes and percentages.

### 7.4 Layout

- Window: 1180×760, minimum 1000×680, hidden title bar, translucent background.
- Sidebar: 236 pt with logo, Smart Scan, sections, storage card, and footer.
- Content: 72 pt header, scroll area, 28–32 pt padding.
- Cards: 22 pt radius, soft shadow, light border, elevated hover state.
- Scan ring: 220–260 pt, violet-to-pink-to-cyan gradient, smooth animation, centered percentage.
- Micro-animations: 0.35–0.5 spring, scan shimmer, opacity/scale transitions.
- Modules: responsive three-column grid; two columns in narrow windows.

### 7.5 Main flows

1. **Smart Scan:** open → “Scan” CTA → animated ring → category summary → “Clean selected” → confirmation → result.
2. **Module:** sidebar → description header → “Scan” → checkbox list → sticky action bar → confirmation.
3. **Phone:** connect USB → authorize debugging/trust → device card → scan → backup/trim → report.
4. **Recovery:** choose source → choose depth → scan → filter → select → choose destination → recover.

---

## 8. Feature coverage and roadmap

### Phase 1 — MVP (this build)

- Dashboard, Smart Scan, System Junk, Large Files, Duplicates, Applications, Privacy, Malware, Disk Health.
- Cleanup to Trash with confirmation and log.
- Android via ADB (scan, photo backup, cache trim).
- iOS USB detection and local backup management.
- Recovery by carving folders and disk images.
- CLI self-test and `.app` build.

### Phase 2 — Advanced coverage

- Visual Space Lens, background protection monitoring, login items/launch agents through `launchctl`.
- Mail attachments and deeper app-leftover rules.
- iOS photos/contacts/notes from backups with `libimobiledevice`; incremental backups.
- Controlled privileged raw APFS recovery, sessions, filters, full preview.
- Byte-to-byte backups with SHA-256, bad-block checks, RAID/NAS/SSH.
- Scheduler and menu bar.

### Phase 3 — Platform

- Windows/Linux host, Android companion, multi-device reports, backup encryption, notarization.

---

## 9. Tests and verification

- **Unit-like self-test** (`--self-test`): safety rules, formatting, hashes, junk scan, fixture duplicates, carving a synthetic image, `diskutil` parsing, and missing ADB.
- **Build check:** `./build.sh` completes without blocking warnings.
- **Manual QA:** denied permissions, empty directories, locked files, missing devices, and mid-scan cancellation.
- **Safety tests:** cleanup attempts on `/`, home, `~/Library`, or a symlink to `/System` must fail.
- **Performance:** cache scan under 5 seconds on a typical home folder; responsive UI.
- **Accessibility:** VoiceOver coverage for every card and button.

### MVP acceptance criteria

1. The app builds and launches as an `.app` bundle.
2. Smart Scan returns category sizes and does not crash on TCC-protected paths.
3. Cleanup moves files to Trash and reports recovered space.
4. Safety rules block prohibited paths.
5. An authorized Android device is detected; otherwise, the app shows instructions.
6. Recovery finds and saves at least one JPEG/PDF from a test image.
7. No network access and no data sent externally.

---

## 10. Risks and mitigations

| Risk | Impact | Mitigation |
| --- | --- | --- |
| TCC/Full Disk Access limits scans | Partial results | Permission banner, clear errors, user folders |
| Accidental deletion | Data loss | Trash, confirmation, risk level, allowlist |
| APFS/TRIM makes files unrecoverable | User expectations | Clear message, image carving, later raw-scan phase |
| ADB missing or device unauthorized | Empty module | Detect tool, instructions, connection status |
| Ad-hoc app signature | Gatekeeper warning | Local build, `xattr` instructions, Developer ID in phase 2 |
| Third-party marks | Legal risk | Different name, original assets, documented clean-room process |
| Slow scans on large home folders | Poor UX | Limits, `du`, background work, cancellation |

---

## 11. Repository structure

```
CleanMyDevice/
├── DESIGN.md
├── README.md
├── build.sh
├── run.sh
├── Sources/
│   ├── AppKit/       # main, AppDelegate, WebBridge
│   ├── Backend/      # state, commands, orchestration
│   ├── Core/         # models, safety, shell, formatting
│   ├── Services/     # scanners, phone, recovery, cleanup
│   └── App/          # self-test CLI
├── Resources/
│   ├── web/          # index.html, styles.css, app.js
│   └── AppIcon.icns
├── Docs/             # app screenshots
└── Tools/
    └── IconGen.swift
```

## 12. Build and use

```bash
./build.sh          # creates CleanMyDevice.app
open CleanMyDevice.app
./CleanMyDevice.app/Contents/MacOS/CleanMyDevice --self-test
./CleanMyDevice.app/Contents/MacOS/CleanMyDevice --scan-cli --json
```

---

## 13. Implementation status (v1.1)

- [x] Smart Scan, Junk, Large Files, Duplicates, Applications, Privacy, Malware, Disk.
- [x] Android/iOS phone backups; recovery carving; cleanup to Trash.
- [x] Onboarding, persistent exclusions, quarantine with restore.
- [x] UI 1.1 with original 3D icons, glass cards, orbital scan ring, illustrated onboarding.
- [x] CI, self-test (30 PASS), and ad-hoc signed `.app` build.
- [ ] Notarization, signed updates, localization, complete accessibility.
- [ ] Space Lens, Performance, continuous Protection, raw APFS, HFS+/NTFS/exFAT.

See [`NEXT_STEPS.md`](NEXT_STEPS.md) for the full operational plan.

---

## 14. Clean-room and legal note

CleanMyDevice is an independent project. It contains no code, binaries, graphic resources, icons, sounds, text, or marks from CleanMyMac, Disk Drill, or MacPaw/CleverFiles. Analysis of installed bundles was used only to map publicly observable features. The interface follows general design conventions (sidebar, cards, scan ring) and uses SF Symbols and project-generated graphics. The user is responsible for holding licenses for reference software and using the app on devices they own or are authorized to manage. No feature bypasses licenses, DRM, FileVault, SIP, or device protections.
