# CleanMyDevice

> A native macOS app for cleanup, storage management, privacy, disk health, and file recovery. It also includes tools for connected Android and iOS devices.
> Independent clean-room project inspired by publicly observable product categories. No third-party code, assets, or trademarks are used.
>
> **Status:** v1.6.1, in development. File recovery is experimental and still needs further verification and improvement. macOS requests administrator privileges for individual operations when required. See the [roadmap](NEXT_STEPS.md).

![CleanMyDevice dashboard](Docs/dashboard.png)

The app supports Italian and English. This screenshot shows the English interface.

## Features

| Area | Features |
| --- | --- |
| **Smart Scan** | One scan for caches, large files, privacy, malware, and disk health. |
| **System Junk** | User caches, logs, Trash, Xcode DerivedData, iOS support files and local backups, Mail attachments, and npm/pnpm caches. |
| **Large Files** | Adjustable 50 MB–5 GB threshold, last-opened filters (6/12 months), home and external volumes, and Music via Spotlight. No direct access to the media library. |
| **File Search** | Search your Home folder or a chosen folder or drive by name, type, size, and hidden-file status. An optional read-only administrator search lets macOS request a password when needed. |
| **Space Lens** | Analyze Macintosh HD or a selected folder, excluding protected macOS directories. The latest map is saved locally so it can be reopened without another scan. |
| **Duplicates** | Compare all file types across selected drives, including Home, Music, `/Users/Shared`, and external volumes. Filter by type, drive, and minimum size; compare photo and video previews side by side (up to four copies). Spotlight falls back to direct reads on unindexed drives. App and library contents are excluded. |
| **Applications** | Inventory `/Applications` and `~/Applications`, with real icons, size, last-used date, and related leftovers found by app name and bundle ID. Review candidates before confirming; macOS may request authorization before moving protected system items to Trash. |
| **Process Monitor** | Table refreshed every five seconds, sortable by process, PID/PPID, CPU, resident/virtual memory, user, state, and duration. Per-process GPU sampling is unavailable because macOS requires administrator privileges. Quitting is confirmed, limited to your processes, and blocked for essential macOS components. |
| **Privacy** | Caches and history for Safari, Chrome, Brave, Edge, Arc, and Firefox, plus recent macOS items. |
| **Malware** | Heuristic checks for suspicious LaunchAgents/LaunchDaemons, browser plugins, and extensions, with a local quarantine. |
| **Disk Health** | Capacity, purgeable space, S.M.A.R.T., FileVault, file system, drive type, and mounted volumes (corrected for macOS 26). |
| **Disk Utility** | Format external drives or create two or three APFS, ExFAT, Mac OS Extended, or FAT32 partitions. The startup drive and the drive containing the app are excluded. macOS requests administrator authorization after you confirm the drive identifier. |
| **Phone** | Android via ADB (storage, folders, photo/video backups, cache trim), iPhone/iPad over USB, and local iOS backups. |
| **File Recovery** | Trash on all drives (with **Put Back**), Time Machine/APFS snapshots, disk images, and read-only raw scans of mounted APFS/HFS+ volumes. Raw scans require Full Disk Access and macOS administrator authorization. Results are saved to a different physical drive. Original names and folders cannot be reconstructed, so review recovered files. |
| **Menu bar** | Quick panel with free storage and memory, the busiest process, permissions, external volumes, the latest malware check, and shortcuts. Volume changes refresh the list. The panel remains available after the main window closes; malware checks are manual. |
| **Onboarding** | Guided introduction to permissions, read-only scanning, and confirmations. |
| **Exclusions** | Persistent “never scan or clean” folders respected by scanners and cleanup operations. |
| **Quarantine** | Review suspicious items and restore them to their original location or Downloads. |
| **Language** | Detect macOS language automatically or choose Italian or English in Settings. |

## Security and privacy

- No permanent deletion without explicit confirmation.
- Cleanup uses **Trash** when possible. Permanent deletion is limited to items already in Trash and requires a separate warning.
- Allowlisted locations include caches, logs, developer data, Trash, backups, and files selected by the user.
- The app never cleans `/`, `/System`, `/Library`, `/usr`, `/bin`, `/sbin`, `/private`, Keychain, Mail, Messages, Photos, Accounts, or system volumes.
- The interface never runs as root. macOS requests privileges for individual tasks when required: file search, maintenance, Disk Utility, and read-only raw recovery. Raw recovery does not write to its source and requires a different physical drive for results. The administrator password does not replace Full Disk Access, which is a separate macOS privacy permission. Formatting uses `diskutil` only on confirmed external physical drives; the startup drive and the drive containing the app are excluded.
- Moving a protected app from `/Applications` to Trash requires a per-operation macOS authorization. The interface is not elevated, and the password is not stored.
- Malware quarantine is local and can be restored. The local log is at `~/Library/Logs/CleanMyDevice.log`.
- **Empty Trash** uses Finder as an authorized fallback if macOS blocks direct access to `~/.Trash`.
- User exclusions persist. Excluded folders are never scanned or cleaned.
- **No network access or telemetry:** the app does not send data externally.
- **No recurring Apple Music prompt:** Large Files uses Spotlight for the Music folder; Duplicate scanning excludes Music to avoid reading media contents.

## Requirements

- macOS 14 or later (tested on macOS 26.6.2, Apple Silicon).
- Xcode Command Line Tools (`swiftc`) to rebuild.
- Android: `adb` (`brew install android-platform-tools`).
- Optional iOS details: `libimobiledevice` (`brew install libimobiledevice`).
- Grant Full Disk Access once in **System Settings → Privacy & Security → Full Disk Access**. macOS does not let the app grant this permission to itself. Restart the app after enabling it. An administrator password for a search does not replace Full Disk Access. Rebuilds keep a stable local signature.
- Keep the phone unlocked and authorized. iOS asks you to select **Trust This Computer**.

## Build

```bash
./build.sh
open CleanMyDevice.app
```

The build produces `CleanMyDevice.app`, signed with a stable local identity. If macOS blocks the app, right-click it and choose **Open**, or run `xattr -dr com.apple.quarantine CleanMyDevice.app`.

### Tests

```bash
./Tests/run-tests.sh
# or
./CleanMyDevice.app/Contents/MacOS/CleanMyDevice --self-test
./CleanMyDevice.app/Contents/MacOS/CleanMyDevice --scan-cli
./CleanMyDevice.app/Contents/MacOS/CleanMyDevice --scan-cli --json
```

The self-test covers formatting, safety rules, duplicates, JPEG/PDF carving, volumes, phones, scanner rules, exclusions, and quarantine/restore. Its cleanup fixture is temporary and removed afterward.

### 3D icons (development)

```bash
./Tools/build_3d_icons.sh
```

Requires Blender 5.2 in `/Applications/Blender.app` and Pillow for trimming.

### File recommendations

**Large Files** and **Duplicates** classify each item by owner and give a removal recommendation:

- **Owner:** System, App, App Data, Backup, Development, AI Model, Cache, Installer, Archive, Cloud, or Personal.
- **Recommendation:** 🟢 *Recommended to remove* (caches, installers, identical copies of your files); 🟠 *Review* (unique personal files, AI models, projects, cloud folders); 🔴 *Avoid* (macOS, apps, databases, backups, Git).

Each item includes a one-line reason. **Select recommended** only selects green items. The confirmation warns if orange or red items are included. For duplicates, the app intelligently recommends which copy to keep: it favors system/app and personal folders, and suggests removing copies in Downloads or caches. Classification uses paths and extensions (`Sources/Core/FileAdvisor.swift`); it does not read file contents.

### Permissions that persist between builds

`build.sh` signs the app with a stable local identity (“CleanMyDevice Local Signing,” created once in `~/Library/Application Support/CleanMyDevice/signing`). On first launch, add CleanMyDevice in **System Settings → Privacy & Security → Full Disk Access**, then restart the app. macOS does not let a regular app grant itself this permission during installation. A stable signature avoids repeating setup after each rebuild; an Apple Developer account is not required.

### Trash and permissions

If **Empty Trash** fails, the app explains why and tries Finder as a fallback. Direct reads require **Full Disk Access**; the Finder fallback for emptying Trash requires **Automation → Finder**.

File Recovery and Disk Utility provide a shortcut to permission settings when needed. If macOS blocks Trash access, File Recovery requests one administrator authorization to retry a read-only scan. If restoring a selected item is blocked, macOS requests authorization for that individual move. The app does not run as root. Administrator authorization does not grant **Full Disk Access**; enable the separate privacy permission and restart the app if a folder remains unreadable.

After Full Disk Access is granted, macOS may require an app restart. Use **Restart app** in the banner or Settings. The permission is checked again after restart and the banner disappears.

To move the window, drag the strip below the traffic-light controls. The web interface no longer blocks window dragging.

If `~/.Trash` remains unreadable with Full Disk Access, the app uses Finder. Grant **Automation → Finder** when prompted.

### Diagnostic snapshots (development)

The app can capture its own UI through WKWebView without Screen Recording permission:

```bash
./CleanMyDevice.app/Contents/MacOS/CleanMyDevice \
  --snapshot=/tmp/ui.png --route=junk --scan=junk
```

## Architecture

```
AppKit + WKWebView  ──  WebBridge (JSON)  ──  Swift backend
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

- **AppKit** manages the window, menus, lifecycle, and WKWebView.
- **WKWebView** loads the local interface at `Resources/web/index.html` (CSS/JS bundled with the app). No server or network is used.
- Module 3D icons are original Blender 5.2 renders (`Tools/blender_icons_objects.py`), optimized in `Resources/web/icons/`.
- The **Swift backend** is the only layer that reads files or launches processes (`diskutil`, `du`, `adb`, `system_profiler`).
- **WebBridge** exchanges commands and JSON snapshots with the UI.
- Scanners run on background `DispatchQueue`s; the UI receives progress, status, and results.
- Scanning is **non-destructive**. Cleanup is a separate step that requires confirmation.

## Repository structure

```
CleanMyDevice/
├── DESIGN.md              # full design document
├── README.md
├── build.sh
├── Sources/
│   ├── AppKit/            # main, AppDelegate, WebBridge
│   ├── Backend/           # state, commands, orchestration
│   ├── Core/              # models, safety, shell, formatting
│   ├── Services/          # scanners, phone, recovery, cleanup
│   └── App/               # self-test
├── Resources/
│   ├── web/               # index.html, styles.css, app.js
│   │   └── icons/         # original 3D Blender icons
│   └── AppIcon.icns
├── Docs/                  # screenshots
├── Tests/run-tests.sh     # build + self-test + JSON
└── Tools/                 # IconGen, Blender, icon trimming
```

## Known limitations

- **APFS/TRIM:** after Trash is emptied, macOS may tell the SSD that blocks are free. If the device has invalidated them, no software can reconstruct their data. Check Time Machine and local snapshots. Raw scanning carves supported file signatures; it is not a full APFS map parser. It maps blocks one at a time, skips compressed files macOS does not expose, may miss fragmented files, and returns candidates that need review. Original names and folders are unavailable. Mounted APFS/HFS+ volumes are supported; exFAT/FAT/NTFS are not. Encryption and TRIM may prevent recovery entirely.
- **iOS:** Apple protections do not allow direct photo/message deletion from a macOS app. The app analyzes local backups and guides you to Finder.
- **Android:** cache trimming depends on vendor permissions; some `Android/data` folders may be unreadable.
- **Malware:** the scanner uses heuristics; it is not an antivirus with cloud definitions.
- **Signing:** local ad-hoc builds are not notarized.
- **Performance:** the first cache and app scan may take time; later scans are faster.

## Roadmap

- Full APFS parser for original metadata, names, and directories; saved scan sessions and additional file systems.
- Visual Space Lens and background protection monitoring.
- Login items and launch agents through `launchctl`.
- Byte-to-byte backups with SHA-256, RAID/NAS/SSH, and bad-block checks.
- iOS photo/contact/note recovery from backups with `libimobiledevice`.
- Scheduler and multi-device reports.

See [NEXT_STEPS.md](NEXT_STEPS.md) for estimates, acceptance criteria, and prioritized backlog.

## Clean-room statement

CleanMyDevice is an independent project. Analysis of installed bundles (CleanMyMac 5.7.3, Disk Drill 6.3) was used only to map publicly observable features. The repository contains no code, binaries, icons, sounds, text, or trademarks from MacPaw/CleverFiles. The interface uses original HTML/CSS/JS and a project-generated logo. No feature bypasses licenses, DRM, FileVault, SIP, or device protections.

See [DESIGN.md](DESIGN.md) for requirements, feature coverage, data model, safety rules, UI design system, tests, and roadmap.
