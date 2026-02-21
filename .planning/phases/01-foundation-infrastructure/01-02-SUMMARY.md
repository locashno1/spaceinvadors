---
phase: 01-foundation-infrastructure
plan: 02
subsystem: infra
tags: [luau, profilestore, session-locking, remote-events, validation, rate-limiting, loader, net, signal]

# Dependency graph
requires:
  - phase: 01-foundation-infrastructure
    plan: 01
    provides: Rojo project structure, PlayerTemplate schema, RemoteDefinitions registry, GameConfig constants
provides:
  - Single server Script bootstrap with Loader lifecycle (OnInit/OnStart)
  - DataService as sole ProfileStore gateway with session locking and reconciliation
  - RemoteService validation middleware with per-player rate limiting
  - BindToClose safety net for parallel profile saves on shutdown
  - PlayerDataLoaded client notification after profile load
affects: [01-03, 03-combat-loop, 04-weapons-shooting, 07-economy-progression, 08-multiplayer-lobby]

# Tech tracking
tech-stack:
  added: []
  patterns: [service-lifecycle-oninit-onstart, sole-datastore-gateway, remote-validation-middleware, per-player-rate-limiting, silent-reject-with-server-warn]

key-files:
  created:
    - src/server/init.server.luau
    - src/server/Services/DataService.luau
    - src/server/Services/RemoteService.luau
  modified: []

key-decisions:
  - "DataService is the sole ProfileStore gateway -- no other module touches DataStoreService"
  - "BindToClose explicitly ends all sessions as safety net alongside ProfileStore internal handling"
  - "RemoteService silently rejects bad/rate-limited data with server-side warn (no client error info)"
  - "Per-player per-event cooldown tracking with os.clock for rate limiting"
  - "RemoteFunction and UnreliableRemoteEvent creation with pcall fallback for Net API gaps"

patterns-established:
  - "Service lifecycle: OnInit (sync wiring) then OnStart (async startup) via Loader"
  - "Sole DataStore gateway: only DataService requires ProfileStore"
  - "Remote handler registration: services call RemoteService:RegisterHandler() instead of connecting directly"
  - "Silent validation rejection: warn server-side, return nil to client, never kick for malformed data"
  - "Cooldown cleanup on PlayerRemoving to prevent memory leaks"

requirements-completed: [INFRA-02, INFRA-03, INFRA-04, INFRA-05, INFRA-06]

# Metrics
duration: 4min
completed: 2026-02-21
---

# Phase 1 Plan 2: Server Bootstrap & Core Services Summary

**ProfileStore data persistence with session locking via DataService, RemoteEvent validation middleware with per-player rate limiting via RemoteService, and Loader-based single-script server bootstrap**

## Performance

- **Duration:** 4 min
- **Started:** 2026-02-21T21:52:29Z
- **Completed:** 2026-02-21T21:56:19Z
- **Tasks:** 2
- **Files modified:** 3

## Accomplishments
- Server bootstrap via Loader with two-phase lifecycle (OnInit synchronous, OnStart async) loading all *Service modules
- DataService wrapping ProfileStore as the sole data gateway: session-locked profile loading, schema reconciliation, GDPR userId tracking, BindToClose parallel saves, Studio race condition handling, and UpdateData for safe mutations
- RemoteService creating all remote instances from RemoteDefinitions, providing RegisterHandler with t-library validation and per-player os.clock-based rate limiting, silently rejecting bad/fast requests with server-side warn logging

## Task Commits

Each task was committed atomically:

1. **Task 1: Server bootstrap and DataService with ProfileStore** - `1e2ea3d` (feat)
2. **Task 2: RemoteService validation middleware with rate limiting** - `691720c` (feat)

## Files Created/Modified
- `src/server/init.server.luau` - Single server Script using Loader to bootstrap all *Service modules with OnInit/OnStart lifecycle
- `src/server/Services/DataService.luau` - ProfileStore wrapper: profile load/release/reconcile, BindToClose, signals (OnPlayerDataLoaded, OnPlayerDataReleasing), GetData/GetProfile/IsDataLoaded/UpdateData API
- `src/server/Services/RemoteService.luau` - Remote validation middleware: creates remotes from definitions, RegisterHandler with validation + rate limiting, CleanupPlayer, FireClient/FireAllClients utilities

## Decisions Made
- DataService fires `OnPlayerDataReleasing` signal BEFORE calling `EndSession()` in `_releaseProfile`, giving other services a chance to save derived data before the profile closes
- RemoteService uses pcall fallback for RemoteFunction and UnreliableRemoteEvent creation since Net v0.2.0 API coverage is uncertain for these types
- UpdateData method added to DataService for safe mutation through a callback pattern, ensuring all writes are traceable through a known code path
- `type(def) == "table"` guard in RemoteService iteration to safely handle any non-table exports from RemoteDefinitions

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered

None.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness
- Server infrastructure complete: bootstrap, data persistence, and networking middleware all operational
- Ready for Plan 03 (client bootstrap, loading screen, LoadingController)
- Other services register handlers via `RemoteService:RegisterHandler()` and read data via `DataService:GetData()`
- DataService signals (`OnPlayerDataLoaded`, `OnPlayerDataReleasing`) available for future services to subscribe to

## Self-Check: PASSED

All 3 created files verified on disk. Both task commits (1e2ea3d, 691720c) verified in git log. SUMMARY.md exists at expected path.

---
*Phase: 01-foundation-infrastructure*
*Completed: 2026-02-21*
