# farmacia-ios

SwiftUI iOS app (iOS 17+, Xcode 15+, Swift 5.9) for the Farmacia multi-location
pharmacy system — mobile front end to the `farmacia-ops` NestJS API. Device
(deviceToken) + employee-PIN (sessionToken) auth, inventory receiving/adjustments,
reports (COGS, margin, valuation, P&L), expenses, Square sync visibility.

> Global rules live in `~/dev/CLAUDE.md` and `~/CLAUDE.md`. This file is project-specific only.

## Session checklist — if working on X, read Y

- **Architecture / "where does X live" / data flow** → `graphify query "<question>"` (graph at `graphify-out/`). Don't browse `FarmaciaApp/` blind.
- **README.md** has the full auth flow, API headers, and feature breakdown — read it before touching Auth or Network code.
- **Any new or restyled screen** → `docs/design/design-language.md` first (colors, which shared piece to use, roles; forms: `form-screen-style.md`), then its board in `docs/design/boards/`.
- **SwiftUI code** (views, state, `@Observable`, navigation) → the `swiftui-pro` skill. **SwiftUI perf / slow scrolling / excessive body updates** → `swiftui-performance`.
- **Swift concurrency** (async/await, actors, `Sendable`) → the `swift-concurrency-pro` skill.
- **API contract** — the backend is `farmacia-ops` (`apps/api`). Endpoints live in its NestJS controllers; models mirror `farmacia-ops/prisma/schema.prisma`.
- After changing code, run `graphify update .` (AST-only, no API cost).

## Agent roles

Roles live in `.claude/agents/`. Pick by risk: `explorer` (Haiku, read-only lookups), `implementer-light` (Sonnet,
copy / layout / small single-file changes), `implementer` (Opus, auth, money, dates, offline queue, Square, payroll,
stock, multi-file). All follow the Workflow and TDD below, fix High/Critical and Medium items first, and never commit
or push. Every implementer run is checked by `reviewer` (Opus) before the work goes to the reviewer session.

## Workflow

- Branch: `feature/{desc}`, `fix/{desc}`, or `docs/{desc}` (docs/epics only) — never develop on `main`.
- Review follow-ups and out-of-scope items go in `tasks/{area}-review-followups-epic.md`.
- Commit: `{type}: {description}` (feat/fix/refactor/test/docs/chore).
- Commit or push only when asked.

## Build & test

```
xcodebuild -project FarmaciaApp.xcodeproj -scheme FarmaciaApp -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData build
```

- Release build + install: `scripts/release-build-install.sh`
- Simulator run / UI / logs / screenshots → the XcodeBuildMCP server (`.mcp.json`, config in `.mobilebuildmcp/config.yaml`).

## Local test

Business logic lives in the local package `FarmaciaKit/` (Foundation only) and is tested with Swift Testing on the Mac host — no simulator:

```
cd FarmaciaKit && swift test
```

- Any behavior change → follow the `swift-tdd` skill (red/green/refactor, migrate-as-touched). Commands: `/task` (plan), `/execute` (TDD steps), `/tdd-review`.
- Simulator/UI checks only for critical flows (activation → PIN → location switch, receiving, report date ranges, expense create).

## Rules

- Don't persist the session token to the Keychain. Instead keep it in memory only (4-hour expiry); only the device token goes to Keychain.
  Because: sessions are short-lived and per-employee, and persisting them defeats the PIN gate.
- Don't commit build output. Instead keep `build/` gitignored.
  Because: xcarchives and exports are large binaries that bloat history.
- Don't hand-maintain an architecture doc. Instead update the graphify graph (`graphify update .`).
  Because: prose docs drift; the graph regenerates from the AST.
- Don't import SwiftUI/UIKit/SwiftData in `FarmaciaKit`. Instead keep UI-only members (e.g. `Color`) as app-side extensions.
  Because: the package must build and test on macOS with `swift test` in seconds.
- Don't hand-roll `yyyy-MM-dd` formatters. Instead use `LocalDay.string(from:)` / `LocalDay.date(from:)`.
  Because: `ISO8601DateFormatter` defaults to GMT and sent the wrong day to the API (1d7d355).
- Don't compare or format lot expiry dates with `Date()` / `.formatted`. Instead use `Expiry.daysUntil` / `tone` / `display`.
  Because: expiry is a calendar day stored as Mexico City noon or legacy UTC midnight; local-time math showed lots expired (and dated) a day early.
- Don't branch on server error `message` text. Instead use `AuthErrorCode.resolve` / `NetworkError.from` (the API's stable `code`, exact-message fallback for old servers).
  Because: substring matching mis-read "Session expired" (capital S) and "Account not set up for device activation" (says "device"), and dropped "PIN incorrecto".
- Don't send an agent to do a repeatable mechanical check (counts, diffs, file classification, contract greps). Instead script it once and run the script; use agents only for judgment (risky logic, reviewing a diff), and make small edits in the main session.
  Because: a script costs nothing per run and gives the same answer every time; an agent starts cold and re-reads context (Fredy is on the Pro plan).
