# Smart Scan Review and Space Lens Fix

## Intent

Show every item found by Smart Scan in one detailed view, including browser data, and let users choose after scanning whether to move items to Trash or permanently delete them. History and cookies can be selected by the user but are never preselected. Dashboard cards should have consistent heights and alignment.

Space Lens must exclude the virtual `/.nofollow/` directory and must not restore saved maps with the incorrect count.

## Approach

Use a single Smart Scan results view, grouped into System Junk, large files, and privacy/browser data. Keep each individual tool page available. We considered keeping only Smart Scan summaries and sending users to separate detail pages, but that would not make browser data visible in the scan details.

## Behavior

- Scanning remains non-destructive and shows the available rows in every category. Results must not be hidden behind a count without a clear way to open them.
- Safe caches may retain their existing default selection. History, cookies, and other personal data remain unselected.
- After scanning, the user chooses Trash or permanent deletion. Permanent deletion requires a separate confirmation showing the count, space, and selected item names.
- Actions accept only current scanner results and respect exclusions and protected paths. Items already in Trash are always treated as permanent deletions.
- PrivacyScanner also includes Firefox profile history and cookie databases and marks them as personal data.
- Dashboard cards use uniform row heights and keep longer text readable.
- Space Lens compares excluded paths after trimming trailing slashes and invalidates incompatible snapshots. A new scan is required the first time after the fix.

## Constraints and non-goals

- Never delete automatically during or immediately after a scan.
- System items, excluded paths, and folder roots must never become deletable.
- Do not change app-uninstall, file-recovery, disk-formatting, or malware-quarantine flows.
- Do not add external dependencies.
