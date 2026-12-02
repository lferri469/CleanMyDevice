# Space Lens Size Accounting — Implementation Plan

> **For agentic workers:** Follow the `superpowers:executing-plans` skill and implement this plan task by task. Track progress with the checkboxes below.

**Goal:** Prevent Space Lens from counting the virtual `/.nofollow/` directory as part of the disk and from restoring results that include it.

**Architecture:** Normalize paths before comparing them with the excluded-directory list. Version snapshots so maps saved with the incorrect comparison are rejected; a new scan produces updated data.

**Tech stack:** Swift 5, Foundation, AppKit.

**Spec:** `Docs/superpowers/specs/2026-11-09-smart-scan-and-space-lens.md`

## Global constraints

- macOS 14 or later; no additional dependencies.
- Do not follow symbolic links or include virtual directories outside the volume.
- Do not display a saved map with contaminated counts.

## Review focus

- A `/.nofollow/` path with a trailing slash must be excluded as `/.nofollow`.
- Path normalization must preserve the root `/` correctly.
- Snapshots from the previous version must not be loaded.
- A user-selected folder root must still scan normally when it is not the startup volume.
- After restart, show results only when they were produced by a compatible scan.

---

### Task 1: Space Lens exclusion and snapshots

**Files:**
- Modify: `Sources/Services/SpaceLensService.swift`

**Interfaces:**
- Consumes: paths returned by `FileManager.contentsOfDirectory` and snapshots saved as plist files.
- Produces: path comparisons that ignore trailing slashes and version 2 snapshots.

- [ ] Normalize candidate paths before comparing them with `skip`, while keeping `/` valid.
- [ ] Increment the snapshot version and load only the matching format.
- [ ] Rebuild and launch the app. An incompatible map must request a new scan instead of showing 632 GB.
