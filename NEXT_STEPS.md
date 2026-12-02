# CleanMyDevice — Current Gaps and Next Steps

> Updated: December 2, 2026
> Status: **v1.6.1 — read-only raw APFS/HFS+ scan with a required destination on a different physical drive**
> References: CleanMyMac 5.7.3, Disk Drill 6.3, REA (`morluto/rea`)

---

## ▶︎ Immediate follow-ups

> Short, actionable list. The sections below contain the detailed roadmap.

1. **Build v1.6.1** ✅ — built and signed with the stable local identity; self-test: **57 PASS / 0 FAIL**. File Search and File Recovery screenshots were refreshed. Interactive visual review still needs to be completed when the Mac is unlocked.
2. **Full Disk Access** ✅ — enabled on the development Mac. macOS requires the user to grant this permission in **System Settings → Privacy & Security → Full Disk Access**, then restart the app. File Recovery, File Search, and Disk Utility include a shortcut to these settings.
3. **Per-operation administrator privileges** ✅ — File Search can ask for a password and read as administrator in read-only mode; File Recovery asks only after an access error and retries the Trash scan. Restore, Disk Utility, maintenance, and system actions request macOS authorization when needed. The GUI remains in the user session; Full Disk Access is a separate permission.
4. **Real action checks** — require real data and are not automated: Empty Trash, Put Back, disable/enable a user startup item, run password-protected maintenance, and format/partition only an empty test drive.
5. **Error Center** ✅ — one panel for missing permissions, unreadable folders, and failed operations, with a direct link to the log.
6. **Large Files filters** ✅ — adjustable 50 MB–5 GB threshold and last-opened filters (6/12 months). Files without an access date are excluded from age filters. Date sorting remains to be done.
7. **Duplicate previews** ✅ — side-by-side photo/video comparisons before selection, checked in the app with previews loaded. Up to four copies per group; video preview uses a frame at one second.
8. **Full Macintosh HD Space Lens scan** — Macintosh HD is the default root, and the map is saved/restored. The real scan and screenshot need another review: one scan stopped at 9/11 folders for over 12 minutes and the Mac froze before final verification.
9. **Protection** — scheduled scans and notifications through an optional background agent (P1, L).
10. **Malware** — full removal through `launchctl bootout` plus quarantine, with rules updateable from a local file (P1, L).
11. **Dark mode** (P1, M). Automatic/manual Italian-English language selection was added in v1.3.
12. **Menu bar** ✅ — app icon and popover checked on Mac; available while the main window is closed. Shows storage, memory, pressure, busiest process, permissions, external drives, latest malware check, and quick Smart Scan. Screenshot: `Docs/menuBar.png`. Malware checks are manual, with no continuous monitoring.
13. **SD/USB recovery** — FAT/exFAT parser, directory entries, and original names (P1, XL). Current raw scan is limited to mounted APFS/HFS+.
14. **Disk Utility** ✅ — format and create two or three partitions on external physical drives only. The startup drive and the drive containing the app are blocked; confirmation requires typing the drive identifier, and macOS requests an administrator password.
15. **Duplicates** ✅ — manual selection of an individual duplicate file. The group action selects only recommended copies and does not touch the folder containing them.
16. **Process Monitor** ✅ — table refreshed every five seconds and sortable by column; includes process, PID/PPID, CPU, resident/virtual memory, user, state, and duration. GPU shows N/A because per-process sampling on macOS requires administrator privileges. Quitting is confirmed, limited to the user's processes, and protects essential macOS components.

Deliberately out of scope: notarization and an Apple Developer account (the app is currently local-only).

---

## 0. Executive summary

CleanMyDevice is now a **working MVP**, not a mockup. It scans the Mac, shows real results, moves items to Trash, quarantines suspicious files, reads S.M.A.R.T., detects Android through ADB, analyzes iOS backups, and offers recovery from Trash, backups, disk images, and raw APFS/HFS+ carving.

It is not a full replacement for CleanMyMac + Disk Drill. The main gaps are **scan depth, controlled privileges, rule databases, file-system recovery, continuous protection, updates, and polish**.

Estimated effort to reach **perceived feature parity**: 3–5 months for one developer with AI assistance, or 6–10 weeks for 2–3 developers. Absolute 1:1 parity is not a reasonable target: the reference products have years of development, privileged helpers, proprietary databases, recovery research, and dedicated design teams.

---

## 1. What already works

Implemented since the first build:

- [x] Guided onboarding explains permissions and safety.
- [x] Persistent “never touch” exclusions are enforced by scanners and cleanup.
- [x] Quarantine has a manifest and restores to the original location or Downloads.
- [x] Original 3D icons made with Blender 5.2 are used in cards and headers.
- [x] UI 1.1: glossy sidebar, glass cards, orbital scan ring, gradients, and micro-animations.
- [x] CI (`Tests/run-tests.sh` + GitHub Actions) and 30 passing self-tests.
- [x] Reproducible 3D icon build (`Tools/build_3d_icons.sh`).
- [x] **Empty Trash** permission diagnosis, clear error message, and Finder fallback.
- [x] **Disk Health** fix for macOS 26: `diskutil` paths, APFS space, file system, S.M.A.R.T., FileVault, and volume type.
- [x] **Draggable window** using a native drag strip above the WebView.
- [x] **Live permissions:** recheck after returning from Settings, a Check Again button, and **Restart app** to apply TCC changes. The banner disappears when the permission is enabled.
- [x] Real window-drag check with a synthesized mouse event.
- [x] **Large Files** scans home folders, external volumes, and Music via Spotlight, without direct access to the Media Library.
- [x] **Duplicates** scans Home and external volumes, filters Trash/Library/Music, samples hashes for files over 64 MB, and leaves copies unselected by default.
- [x] **Space Lens:** interactive donut map with drill-down, breadcrumbs, percentages, folder recommendations (regenerable caches, app data, personal folders), and move-to-Trash action. Scans Home, any drive, or a chosen folder. The map is saved locally and restored on launch. A Home scan (900,000 files, 98 GB) took about 17 seconds with parallel scanning; a full Macintosh HD scan still needs validation.
- [x] **Performance:** used/compressed memory, swap and pressure; high-memory apps with a Quit action; startup items (LaunchAgents/Daemons) with recommendations; orphan detection; disable/enable (password for system items); remove user orphans; maintenance for DNS, Open With, Spotlight, local snapshots, Quick Look, Dock, and Finder.
- [x] **Compact sidebar** for short windows, showing more entries without clipping the drive card.
- [x] **File recommendations** in Large Files and Duplicates: system/personal classification; “Recommended to remove / Review / Avoid” with reasons; filters; select-recommended action; confirmation warning; and smart choice of which duplicate to keep.
- [x] **Stable local signature:** TCC permissions (Full Disk Access, Apple Music) are not requested again on every build.
- [x] **Redesigned File Recovery:** show only deleted files considered recoverable, with name, type, and date; Trash on all drives with original locations (`.DS_Store`) and Put Back; Time Machine/APFS snapshots; verified carving end points; filters for date range, type, and name.
- [x] **Raw APFS/HFS+ scan:** one-time administrator helper, read-only raw access, block mapping (without assuming macOS returns extent lengths), supported-signature carving, and recovery to another physical drive. Compressed files not exposed by macOS are skipped and reported. This is not a full APFS parser: candidates lack original names and need review; encryption, TRIM, and fragmentation can prevent recovery.
- [x] **Duplicates on all drives and file types:** drive selection, minimum size, type/drive filters, pagination, and exclusion of app contents.
- [x] **UI flicker fix:** removed page animation on every render, reduced blur, and removed duplicate post-scan renders.
- [x] **Advanced File Search:** chosen folder, name contains/starts/ends with, type, size ranges, hidden files, Finder reveal, and read-only scanning.
- [x] **App language:** automatic macOS language detection or manual Italian/English selection in Settings.
- [x] **Process Monitor:** PID list with CPU, resident/virtual memory, user, parent process, state, and duration; auto-refresh, search, sorting, and confirmed termination with system-process protection.

| Area | Current coverage |
| --- | --- |
| Smart Scan | Caches, large files, privacy, malware, and drives in one flow |
| System Junk | User caches, logs, Trash, Xcode, iOS support/backups, Mail Downloads, npm/pnpm |
| Large Files | 50 MB–5 GB threshold, 6/12-month filters, Home + external drives + Music via Spotlight, Finder, Trash |
| File Search | Home or selected folder/drive, name, type, size ranges, hidden files, Finder |
| Language | Automatic from macOS or Italian/English in Settings |
| Duplicates | SHA-256 on Home + external drives, sampling for files over 64 MB, no default selection, side-by-side photo/video previews |
| Applications | Inventory, real icons, sizes, last used, leftovers, uninstall |
| Privacy | Safari, Chrome, Brave, Edge, Arc, Firefox, macOS recent items |
| Malware | LaunchAgents/Daemons, plugins, extensions, heuristics, local quarantine |
| Disk Health | Capacity, purgeable space, S.M.A.R.T., FileVault, volumes |
| Phone | Android ADB (storage, folders, photo backup, cache trim), iOS USB/backups |
| Recovery | Trash on all drives, Time Machine/APFS snapshots, image and raw APFS/HFS+ carving with authorization; save to another physical drive |
| UI | Dark sidebar, scan-ring hero, glass cards, 3D icons, orbits, gradients, micro-animations |
| Safety | Allowlist, Trash, confirmations, macOS authorization when required, no network, local log |
| Self-test | 57 PASS, including Space Lens, memory/processes, verified carving, Put Back, categories, and age filters |

---

## 2. Gaps versus CleanMyMac 5

**P0** = needed for a usable product; **P1** = perceived parity; **P2** = advanced/polish. Estimates: S ≤ 1 day, M 2–5 days, L 1–2 weeks, XL 3–6 weeks.

| CleanMyMac feature | CleanMyDevice status | Remaining work | Priority | Estimate |
| --- | --- | --- | --- | --- |
| Smart Care | Partial | Health score, guided “clean everything” flow, history, notifications | P1 | M |
| System Junk | Partial | Deep app-container scans, readable system caches, old installers, unused languages/architectures, versioned rules | P1 | L |
| Mail Attachments | Partial | Mail database, per-account attachments, preview, date selection | P1 | M |
| Trash Bins | Basic | External volume Trash, `.Trashes`, integrated restore | P1 | S |
| Large & Old Files | Partial | Exclusions, preview, date sorting | P1 | M |
| Duplicates | Partial | Photos/iCloud, automatic rules, folder exclusions | P1 | L |
| Applications | Partial | Login/background items, pkg receipts, App Store, updates, full leftover coverage | P1 | L |
| Privacy | Partial | Per-site cookies, multiple profiles, extensions, clipboard, per-app recent items, restore | P1 | M |
| Malware Removal | Heuristic | Signed/updateable definitions, restorable quarantine, `launchctl` unload, scheduled scan | P0 | L |
| Protection | Missing | Continuous monitoring, notifications, download protection, background agent | P2 | XL |
| Performance | **Done in v1.2** | macOS background items (`sfltool`/root required), CPU over time | P2 | M |
| Space Lens | **Done in v1.2** | More concentric rings, privileged full-volume scan, last-scan cache | P2 | M |
| Shredder | Missing | Secure deletion with SSD/TRIM warnings | P2 | M |
| Menu bar | **Done in v1.2** | Storage, memory, process, permissions, volumes, on-demand malware check, Smart Scan, shortcuts; `Docs/menuBar.png` | P2 | M |
| Scheduler | Missing | Scheduled cleanup and notifications | P2 | M |
| Localization | Italian and English UI | More languages, plurals, localized dates | P1 | M |
| Onboarding | **Done in v1.1** | Permission, safety, and first-scan guidance | — | — |
| Accessibility | Partial | Full VoiceOver, focus, contrast, reduced motion | P0 | M |
| Dark mode | Missing | Native dark theme | P1 | M |
| Updates | Missing | Sparkle/signing, beta channel, changelog | P1 | M |
| Notarization | Missing | Developer ID, hardened runtime, notarization | P0 | S |

### Features from visual references

Reference images indicate style and coverage. Existing entries open the corresponding CleanMyDevice screen; partial or missing entries remain implementation work.

| Requested feature | Current status | Screen / work |
| --- | --- | --- |
| Menu bar panel | Implemented and checked on Mac | Mac status, storage, memory, active process, permissions, external volumes, malware check, shortcuts; `Docs/menuBar.png` |
| Browser care and privacy | Partial | Privacy includes caches, history, recent items; per-profile/site controls are missing |
| Clean screen mode | Planned | Temporary overlay with safe keyboard exit |
| AI clutter | Planned | Inventory local caches/models with cautious selection; no automatic removal |
| Email and Mail attachment cleanup | Partial | System Junk includes Mail Downloads; Mail database, previews, and date/account filters are missing |
| App updates | Planned | Check versions and trusted sources |
| Maintenance tasks | Present | Performance: DNS, Spotlight, Quick Look, Dock/Finder, local snapshots |
| Trash bins | Basic | User Trash; external Trash and integrated restore for every volume are missing |
| Uninstall and leftovers | Partial | Applications removes apps and detected leftovers; coverage should expand |
| Downloads folder | Partial | Large Files; a dedicated view for one-time downloads is missing |
| Login items | Present | Performance: user and system LaunchAgents/Daemons |
| Background items | Partial | Performance; system-registered items through `sfltool` are missing |
| Large and old files | Present | Large Files with thresholds and 6/12-month filters |
| Similar images | Planned | Duplicates finds identical content; perceptual visual comparison is missing |
| Time Machine snapshots | Partial | Maintenance can thin snapshots; Recovery searches available copies |
| App permissions | Planned | Information panel and System Settings shortcut; no direct TCC database changes |
| Duplicate search | Present | SHA-256 on all drives with photo/video previews |
| Malware detection | Present, heuristic | Manual scan and quarantine; updateable rules and complete agent management remain |
| System junk | Partial | System Junk covers caches, logs, Trash, and known locations; broader updateable rules are needed |

---

## 3. Gaps versus Disk Drill 6

| Disk Drill feature | CleanMyDevice status | Remaining work | Priority | Estimate |
| --- | --- | --- | --- | --- |
| Quick Scan | Trash + Time Machine/snapshots | Compare snapshots across the full data volume, not only user folders | P1 | M |
| Deep Scan | Image and raw APFS/HFS+ carving by signatures | Native free-space map, fragmented files, more formats and sessions | P1 | XL |
| APFS recovery | Exploratory raw carving | Superblock, object map, B-tree, free queue, original metadata, FileVault | P1 | XL |
| HFS+/NTFS/exFAT | Missing | Read-only parsers | P2 | XL |
| Lost partitions | Missing | Partition reconstruction | P2 | XL |
| RAID / NAS / SSH | Missing | Mounting and remote scans | P2 | XL |
| Sessions | Missing | Save/load scans and export | P2 | M |
| Preview / HEX | Basic | Full preview, HEX, filters, sorting | P2 | M |
| Byte-to-byte backup | Missing | Block copy, SHA-256, bad-block handling | P2 | L |
| Extended S.M.A.R.T. | Basic | Long tests, temperature, reallocated sectors, monitoring | P2 | M |
| Data protection | Missing | Continuous monitoring and snapshots | P2 | XL |
| iOS recovery | Backups only | `libimobiledevice`, recover photos/contacts/notes from backups, purchases | P2 | L |
| Android recovery | Basic ADB | MediaStore, deep scan, optional root | P2 | L |
| Boot disk / installer | Missing | Safe workflow and installer creation | P2 | L |
| Shredder / free space | Missing | Secure deletion and free-space cleanup | P2 | M |
| Duplicates / Cleanup | Basic | Recovery integration and automatic rules | P1 | M |

> Raw scanning opens `/dev/rdiskN` through a one-time command authorized by macOS and does not write to the source. It excludes blocks associated with current files but does not replace APFS's native free-space map; candidates may include remnants and metadata. TRIM may make many SSD files unrecoverable. Full recovery still requires an APFS parser and verification against test images.

---

## 4. Cross-cutting gaps

### 4.1 Performance and architecture

- [ ] Incremental scans and an SQLite result cache to avoid rereading everything.
- [ ] Granular progress by file/category, not only by rule.
- [ ] Cooperative cancellation during `du`/`find` (timeouts can currently delay cancellation).
- [ ] Controlled parallel app scanning (4–6 workers) and LaunchServices/Spotlight for sizes.
- [ ] I/O limits and low priority for cache scans to avoid saturating the Mac.
- [ ] Split `Backend` into per-module coordinators (Junk, Privacy, Apps, Phone, Recovery).
- [ ] Migrate to Swift 6 / structured concurrency when the toolchain allows it.
- [ ] Avoid base64-encoding app icons in every snapshot; use a custom URL scheme or disk cache.

### 4.2 Safety and robustness

- [ ] Tests for path traversal, symlinks, race conditions, and TOCTOU.
- [ ] Versioned and signed allowlist instead of hard-coded rules.
- [ ] Audited privileged XPC helper with least privilege (raw APFS only).
- [ ] Developer ID signature, hardened runtime, notarization.
- [ ] Signed updates (Sparkle 2) and rollback.
- [ ] Opt-in crash reports without personal data.
- [ ] Quarantine restore and cleanup undo beyond Trash.
- [ ] Persistent user exclusions and “never touch” folders.
- [ ] Log rotation and maximum size.

### 4.3 UX and product

- [ ] Permission onboarding for Full Disk Access, Desktop/Documents/Downloads, and USB.
- [x] Error/permission center with explanations, Full Disk Access action, and log link.
- [ ] Tooltips, keyboard shortcuts, context menus.
- [ ] Keep “scan in progress” state visible across pages.
- [ ] Scan history and exportable reports.
- [ ] Settings for thresholds, exclusions, scheduling, language, and theme.
- [ ] Complete dark mode.
- [ ] Localization for IT/EN and a structure for more languages.
- [ ] Accessibility: VoiceOver, visible focus, AA contrast, reduced motion.
- [ ] Optional subtle scan/cleanup sounds (none today).

### 4.4 Quality and release

- [ ] XCTest unit tests for SafetyPolicy/Cleaner/scanners.
- [ ] Integration tests with APFS, HFS+, and NTFS image fixtures.
- [ ] Automated UI tests (XCUITest or Playwright for the web layer).
- [ ] macOS CI (GitHub Actions) for build, self-test, and lint.
- [ ] At least 80% coverage for core safety/cleanup code.
- [ ] Performance budget: startup under 2 s, Smart Scan under 60 s on a typical Home folder, UI at 60 fps.
- [ ] macOS 14/15/26 and Intel/Apple Silicon matrix (currently tested on Apple Silicon/macOS 26).
- [ ] Automated localization and screenshots for the store/README.

---

## 5. Recommended roadmap

### Phase 0 — Stabilization (2–4 days)

Goal: make the foundation reliable before adding features.

1. CI + automatic self-test on every push.
2. Unit tests for SafetyPolicy and CleanerService.
3. ~~Error/permission center in UI.~~ ✅ v1.2
4. Full Disk Access onboarding and safety explanation.
5. User exclusions (folders that must not be touched).
6. Quarantine restore.
7. Notarization and hardened runtime.
8. `page-head`/responsive fixes and basic accessibility.

**v1.2 status:** CI + self-test + JSON ✅, onboarding ✅, exclusions ✅, quarantine restore ✅, Error Center ✅. Notarization and complete XCTest coverage remain.

**Done when:** notarized build, passing self-test, no crash on denied permissions, exclusions respected.

### Phase 1 — Perceived CleanMyMac parity (3–5 weeks)

1. ~~**Space Lens**~~ ✅ v1.2
2. ~~**Performance**~~ ✅ v1.2 (macOS background items remain).
3. **Protection:** scheduled scan, notifications, download monitoring.
4. **Malware:** signed definitions, `launchctl` unload, restorable quarantine.
5. Complete **Mail attachments** and **Trash Bins**.
6. **Duplicates:** photos/iCloud, filters, automatic rules (photo/video previews ✅ v1.2).
7. **Privacy:** per-site cookies, profiles, extensions, clipboard.
8. **Shredder** with SSD/TRIM warnings.
9. ~~**Menu bar**~~ ✅ local panel implemented; scheduler remains.
10. **Dark mode**, **English**, and complete accessibility.

**Done when:** users can use it for cleanup, storage, privacy, apps, and basic protection without missing core functions.

### Phase 2 — Disk Drill parity (6–10 weeks)

1. Privileged XPC helper for `/dev/rdiskN` with auditing.
2. Read-only APFS parser: superblock, object map, B-tree, free queue, snapshots.
3. Recover orphaned metadata with names/dates/extents; handle FileVault.
4. Read-only HFS+, exFAT, NTFS; lost partitions.
5. Sessions, filters, preview/HEX, export.
6. Byte-to-byte backup with SHA-256 and bad-block handling.
7. Extended S.M.A.R.T. and monitoring.
8. iOS `libimobiledevice`; Android deep scan.
9. Mounted RAID/NAS/SSH and boot disk/installer.

**Done when:** controlled APFS/HFS+ tests recover deleted files with results comparable to Disk Drill on the same images.

### Phase 3 — Polish and distribution (2–3 weeks)

- Notarization, DMG, Sparkle, changelog.
- Localizations, website/landing page, privacy policy, license.
- Opt-in telemetry and crash reports.
- Beta channel and feedback.
- User documentation and video.

---

## 6. Prioritized backlog (top 20)

| # | Task | Priority | Estimate | Dependency |
| --- | --- | --- | --- | --- |
| 1 | CI + self-test + JSON (XCTest remains) | P0 | M | — ✅ v1.1 |
| 2 | Permission onboarding + Error Center | P0 | S | — ✅ v1.1 |
| 3 | Persistent user exclusions | P0 | M | ✅ v1.1 |
| 4 | Quarantine restore | P0 | S | — ✅ v1.1 |
| 5 | Notarization + hardened runtime | P0 | S | Developer ID |
| 6 | Space Lens | P1 | L | — ✅ v1.2 |
| 7 | Login items / launch agents | P1 | L | — ✅ v1.2 |
| 8 | Protection monitoring + scheduler | P1 | L | background agent |
| 9 | Signed malware definitions | P1 | L | update service |
| 10 | Complete Mail attachments | P1 | M | FDA |
| 11 | Photos/iCloud and duplicate rules (photo/video previews ✅) | P1 | L | — |
| 12 | Per-profile/cookie privacy controls | P1 | M | — |
| 13 | Shredder with warnings | P1 | M | — |
| 14 | Menu bar | P1 | M | — |
| 15 | Dark mode + English + accessibility | P1 | M | — |
| 16 | Incremental scans + SQLite | P1 | L | architecture |
| 17 | XPC helper + APFS parser | P1 | XL | security review |
| 18 | HFS+/NTFS/exFAT | P2 | XL | helper |
| 19 | Byte-to-byte backup | P2 | L | helper |
| 20 | iOS libimobiledevice + Android deep scan | P2 | L | — |

---

## 7. Visual roadmap — from v1.1 to an original style

### Already implemented in v1.1

- Original 3D icons for 11 modules, modeled/rendered with Blender 5.2 using a reproducible script.
- Illustrated onboarding for permissions, read-only mode, and confirmations.
- Deeper sidebar, violet glow, dotted texture, glossy logo.
- Smart Scan button with animated reflection and scan pulse.
- Glass cards with gradients, layered shadows, and luminous borders.
- 3D-style icon tiles with highlight, inner shadow, and drop shadow.
- Hero with glowing ring, animated orbits, and gradient “breathe” text.
- Module cards with color accents and elevated hover state.
- Module headers with decorative ghost icon and larger typography.
- Mesh-gradient background and dotted pattern.
- Animated gradient progress bar.
- Toasts/modals with glass and deep shadows.

### Next visual steps

1. Refine existing original 3D illustrations (Trash, drive, duplicates, grid, lock, shield, heart, phone, arrow, gear) and add Space Lens/empty-state illustrations. Keep Blender assets original.
2. Complete **Dark mode:** black sidebar, `#101018` canvas, `#1C1B24` cards, brighter accents.
3. Interactive **scan hero:** central “Scan” button, filling ring, particles/orbits, animated count.
4. **Space Lens:** animated treemap with zoom, category colors, and tooltips.
5. **Micro-interactions:** light hover tilt, press, ripple, page transitions, skeleton loading.
6. **Illustrated empty states:** small 3D scenes rather than only icons.
7. Optional subtle sounds for scan/completion.
8. **Typography:** precise scale, 40–44 px hero headings, tabular numbers.
9. **Accessibility:** focus ring, contrast, reduced motion, VoiceOver.
10. **Consistency:** one icon family, radii, and shadow system; no flat module screens.

### Style references (do not copy)

- Dark sidebar with a light canvas.
- Translucent white cards with soft shadows.
- Saturated icons with depth.
- Scan ring as the central element.
- Violet/pink/cyan palette with orange accents.
- Rounded headings and small uppercase labels.
- Generous negative space and few elements per screen.

---

## 8. Future architecture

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
                 └─ Privileged helper (XPC, raw recovery only)
```

- **SQLite:** scan cache, history, exclusions, recovery sessions.
- **SMAppService/launchd:** helper and scheduler.
- **DiskArbitration:** mount/unmount and volumes.
- **EndpointSecurity/FSEvents:** protection monitoring (requires entitlements and care).
- **Sparkle 2:** signed updates.
- **Swift 6:** structured concurrency, cancellable `Task`s, actors for state.

---

## 9. Completion test plan

### Safety

- [ ] Path traversal, symlinks, hard links, race conditions.
- [ ] Deletion attempts on `/`, `/System`, `/Library`, Home, Keychain, Mail, Messages, and Photos.
- [ ] Denied permissions and every TCC combination.
- [ ] Quarantine and restore.
- [ ] Fuzz paths and file names.

### Functional

- [ ] APFS/HFS+/NTFS/exFAT recovery fixtures.
- [ ] Disk images with fragmented JPEG/PDF/ZIP/MP4 files.
- [ ] Real and encrypted iOS backups.
- [ ] Android with/without USB debugging and permissions.
- [ ] Apps with leftovers, system apps, and App Store apps.
- [ ] Multiple browser profiles and an open browser.

### Performance

- [ ] Home folder with 1 TB / 2 million files: scan under 60 seconds.
- [ ] Memory under 300 MB.
- [ ] UI at 60 fps during scans.
- [ ] Startup under 2 seconds.

### UI/UX

- [ ] VoiceOver on every screen.
- [ ] AA contrast.
- [ ] Dark mode.
- [ ] Italian/English.
- [ ] 1000×680 and 4K windows.
- [ ] Reduced motion.

---

## 10. Release checklist

- [ ] Developer ID + hardened runtime.
- [ ] Notarization and stapling.
- [ ] Signed DMG.
- [ ] Sparkle appcast + EdDSA key.
- [ ] Privacy policy and license.
- [ ] Update README, DESIGN, and NEXT_STEPS.
- [ ] Screenshots and video.
- [ ] Self-test + green CI.
- [ ] Test on macOS 14, 15, and 26.
- [ ] Backup/rollback plan.
- [ ] Beta channel.

---

## 11. Definition of “complete”

CleanMyDevice is complete when it:

1. Covers all P0/P1 features in the CleanMyMac matrix.
2. Recovers deleted files on APFS/HFS+ in controlled scenarios with results comparable to Disk Drill.
3. Is notarized, updateable, and localized.
4. Never performs a destructive action without confirmation and supports restore.
5. Has automated safety, cleanup, scanner, and recovery tests.
6. Supports accessibility and dark mode.
7. Explains permissions and risks through onboarding.
8. Sends no data without explicit consent.

Until then, the accurate description is: **advanced MVP for cleanup and basic recovery, not yet a full replacement**.

---

## 12. Legal and clean-room note

CleanMyDevice is an independent project. Its features are inspired by publicly documented products; it does not copy code, assets, icons, sounds, text, or marks from MacPaw/CleverFiles. Illustrations and icons must remain original. The user is responsible for holding licenses to any reference software and using the app on devices they own or are authorized to manage.
