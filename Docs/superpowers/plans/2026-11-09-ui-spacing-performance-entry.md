# UI Spacing and Performance Entry Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Improve spacing consistently across all sections and add a one-click, read-only performance analysis entry on Dashboard.

**Architecture:** Use the existing `.page` wrapper for a shared vertical rhythm, update shared card-grid gaps, and add a Dashboard button that invokes the existing `performance` scan route. No backend or maintenance behavior changes are needed.

**Tech Stack:** Swift, vanilla JavaScript, HTML, CSS, macOS WebKit.

**Spec:** `Docs/superpowers/specs/2026-11-09-ui-spacing-performance-entry-design.md`

## Global Constraints

- Keep the current macOS and WebKit architecture; add no dependencies.
- Keep file-row spacing unchanged.
- Keep performance analysis read-only and all maintenance actions manual.
- Do not add or run automated tests unless requested; use build, syntax checks, and visual inspection.

## Review Focus

- Consecutive top-level cards and banners: confirm the common spacing is visible on routes that previously had no gaps.
- Dense cards such as large result groups: confirm row spacing and selection controls remain unchanged.
- Narrow windows: confirm the three Dashboard hero actions wrap without clipping.
- Sticky cleanup actions: confirm the last content row can scroll clear of the fixed action bar.
- Performance CTA: confirm it opens the existing performance scan, not a maintenance task.

---

### Task 1: Normalize the shared layout rhythm

**Files:**
- Modify: `Resources/web/styles.css`
- Modify: `Resources/web/app.js` only for inline gaps that bypass the shared card rhythm

- [ ] Set `.page` to a vertical flow with an 18px gap, remove top-level child margins that duplicate or omit that gap, and provide enough bottom padding for the sticky action bar at all viewport widths.
- [ ] Set shared card stacks and grids to an 18px gap; leave individual row spacing unchanged.
- [ ] Check System Junk, Privacy, Dashboard, Settings, and Smart Scan at the current window size and at a narrower size.

### Task 2: Add the guided performance entry

**Files:**
- Modify: `Resources/web/app.js`
- Modify: `Resources/web/styles.css` if the hero action row needs wrapping rules
- Modify: `Resources/web/i18n.js`

- [ ] Add an “Analizza prestazioni” button to the Dashboard hero with `data-action="scan"` and `data-module="performance"`.
- [ ] Allow the hero action row to wrap on narrow windows.
- [ ] Add its English translation and confirm the existing scan-start routing opens Prestazioni.

### Task 3: Build and inspect

**Files:**
- No additional files

- [ ] Run `node --check Resources/web/app.js` and `node --check Resources/web/i18n.js`.
- [ ] Run `git diff --check`.
- [ ] Run `./build.sh`, relaunch the app, and visually inspect Dashboard, System Junk, Privacy, and Prestazioni.
- [ ] Confirm the Dashboard performance button opens the read-only scan and that the cards no longer touch.
