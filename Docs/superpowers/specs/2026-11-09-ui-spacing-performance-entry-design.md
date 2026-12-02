# UI Spacing and Performance Entry

## Intent

Give every CleanMyDevice screen consistent spacing between cards, notices, summaries, and lists. Make the existing performance analysis easier to find without suggesting that Smart Scan already runs it or that a one-click action can safely speed up every Mac.

## Goals

- Use one vertical rhythm for the shared `.page` container so the change applies to every route.
- Increase spacing between card groups and leave enough scroll room below the sticky cleanup bar.
- Add a Dashboard action that starts the existing read-only performance scan.
- Keep startup changes and maintenance tasks manual.

## Non-goals and anti-goals

- Do not change spacing between individual file rows.
- Do not add performance checks to Smart Scan.
- Do not run maintenance automatically or promise a measurable speed increase.

## Approaches

- **Shared page rhythm (chosen):** use the existing common `.page` wrapper to normalize top-level spacing and increase card-grid gaps. A small set of style changes addresses crowding across sections while leaving row density unchanged.
- **Per-screen spacing patches:** tune each route separately. This risks inconsistent screens and duplicates layout rules.
- **Automatic “speed up” routine:** rejected because maintenance includes troubleshooting, Spotlight reindexing, and irreversible removal of local snapshots.

For performance access, add a Dashboard button that starts the existing `performance` scan. The scan reads startup items and memory; the user still chooses any later operation in Performance.

## Constraints and implementation notes

- Keep the current macOS, Swift, and WebKit architecture; add no dependencies.
- Let the hero action row wrap in narrow windows.
- Use accurate copy such as “Analyze performance”; do not describe diagnostics as automatic optimization.
- The user selected the guided Dashboard button and asked to proceed without a mockup, approving this design direction.
