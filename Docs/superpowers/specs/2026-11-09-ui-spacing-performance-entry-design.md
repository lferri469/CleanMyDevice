# UI spacing and performance entry

## Intent

Give every CleanMyDevice screen consistent breathing room between cards, notices, summaries, and lists. Make the existing performance analysis easier to find without implying that Smart Scan already performs it or that a one-click action can safely speed up every Mac.

## Goals

- Use one vertical rhythm for the shared `.page` container so the fix covers all routes.
- Increase separation between card groups and keep enough scroll space below the sticky cleanup bar.
- Add a Dashboard action that starts the existing read-only performance scan.
- Keep startup changes and maintenance tasks manual.

## Non-goals and anti-goals

- Do not change spacing between individual file rows.
- Do not add performance checks to Smart Scan.
- Do not run maintenance automatically or promise a measurable speed increase.

## Approaches

- **Shared page rhythm (chosen):** use the existing common `.page` wrapper to normalize top-level spacing and increase card-grid gaps. This fixes related crowding across all sections with a small set of styles. Keep row density unchanged.
- **Per-screen spacing patches:** tune each route separately. This risks inconsistent screens and duplicates layout rules.
- **Automatic “speed up” routine:** rejected because maintenance includes troubleshooting actions, Spotlight reindexing, and irreversible local-snapshot removal.

For performance access, the chosen approach is a Dashboard button that starts the existing `performance` scan. The scan reads startup items and memory; the user still chooses any later operation in Prestazioni.

## Constraints and builder calls

- Keep the existing macOS, Swift, and WebKit architecture; add no dependencies.
- Make the hero action row wrap on narrow windows.
- Use accurate copy such as “Analizza prestazioni”; do not label diagnostics as automatic optimization.
- Treat the user's selection of the guided Dashboard button and request to proceed without a mockup as approval of this design direction.
