---
phase: 10-player-systems-polish
plan: 05
subsystem: client-ui
tags: [leaderboard, checkpoint-resume, ordered-datastore, lobby, start-wave, tabbed-ui, competitive]

# Dependency graph
requires:
  - phase: 10-player-systems-polish
    provides: "LeaderboardService (3 OrderedDataStore rankings), PlayerSystemsService (checkpoints), GameConfig.LEADERBOARD/CHECKPOINT_INTERVAL"
  - phase: 08-multiplayer-lobby
    provides: "LobbyService lobby infrastructure, LobbyController UI, WaveService state machine"
provides:
  - "LeaderboardController: tabbed leaderboard UI with WELLE/KILLS/PUNKTE categories in lobby"
  - "Checkpoint resume: Start-Welle selector in lobby, minimum-wave multiplayer fairness, WaveService startWave support"
  - "SelectStartWave and LobbyCheckpointInfo remote definitions"
affects: []

# Tech tracking
tech-stack:
  added: []
  patterns: [tabbed-category-ui, cached-tab-data, minimum-wave-fairness, checkpoint-resume-flow]

key-files:
  created:
    - src/client/Controllers/LeaderboardController.luau
  modified:
    - src/client/Controllers/LobbyController.luau
    - src/server/Services/LobbyService.luau
    - src/server/Services/WaveService.luau
    - src/shared/Remotes/RemoteDefinitions.luau
    - src/shared/Validation/Validators.luau

key-decisions:
  - "Leaderboard panel at left side of lobby (DisplayOrder 60) with toggle button for hide/show"
  - "Tab data cached per category with 60s staleness check matching server cache interval"
  - "Checkpoint selector uses minimum-of-all-players rule for multiplayer fairness"
  - "WaveService.StartGame accepts optional startWave parameter; sets _currentWave = startWave - 1 before Countdown"
  - "Start wave included in teleport data for game server handoff"
  - "LobbyCheckpointInfo sent on player join after DataService loads player data"

patterns-established:
  - "Tabbed category UI: tab buttons with color-coded underline indicators and dimmed inactive state"
  - "Minimum-wave fairness: multiplayer start wave = min(all selected waves) prevents boosting"
  - "Checkpoint data flow: DataService -> LobbyService -> LobbyCheckpointInfo remote -> LobbyController"

requirements-completed: [PLYR-02, PLYR-08]

# Metrics
duration: 8min
completed: 2026-02-28
---

# Phase 10 Plan 05: Leaderboard & Checkpoint Resume Summary

**Global leaderboard UI with 3 tabbed categories (WELLE/KILLS/PUNKTE) in lobby and checkpoint start-wave selector with minimum-wave multiplayer fairness for returning players**

## Performance

- **Duration:** 8 min
- **Started:** 2026-02-28T11:14:53Z
- **Completed:** 2026-02-28T11:22:57Z
- **Tasks:** 2
- **Files modified:** 6

## Accomplishments
- Created LeaderboardController with full tabbed UI showing top 50 players across 3 categories with gold/silver/bronze styling for top 3 and personal rank display
- Integrated checkpoint start-wave selector into LobbyController with dynamic wave options based on player's highestCheckpointWave
- Added minimum-wave calculation in LobbyService for multiplayer fairness (prevents checkpoint boosting)
- Extended WaveService.StartGame to accept optional startWave parameter for checkpoint resume on game server

## Task Commits

Each task was committed atomically:

1. **Task 1: Create LeaderboardController with tabbed category display** - `f4c7829` (feat)
2. **Task 2: Integrate checkpoint resume into lobby start flow** - `594df52` (feat)

## Files Created/Modified
- `src/client/Controllers/LeaderboardController.luau` - Tabbed leaderboard panel: BESTENLISTE title, WELLE/KILLS/PUNKTE tabs with color-coded indicators, ScrollingFrame for top 50 entries, medal styling for top 3, personal stats (Dein Rekord/Rang), per-category data caching, toggle visibility, auto-hide on game start
- `src/client/Controllers/LobbyController.luau` - Added Start-Welle checkpoint selector below mode buttons, wave option buttons (W1, W10, W20...) with locked/available styling, SelectStartWave remote fire, LobbyCheckpointInfo remote listener
- `src/server/Services/LobbyService.luau` - Added _playerStartWaves state, SelectStartWave handler with validation, _calculateStartWave (minimum of all players), _sendCheckpointInfo on player join, startWave in teleport data
- `src/server/Services/WaveService.luau` - StartGame now accepts optional startWave parameter, sets _currentWave = startWave - 1 before Countdown enter
- `src/shared/Remotes/RemoteDefinitions.luau` - Added SelectStartWave (client->server) and LobbyCheckpointInfo (server->client) remote definitions
- `src/shared/Validation/Validators.luau` - Added isStartWave validator (integer >= 1)

## Decisions Made
- Leaderboard panel positioned on left side to avoid overlap with existing right-side player list
- Per-category tab data cached with 60s staleness check matching LeaderboardService server-side cache interval
- Checkpoint selector uses minimum-of-all-players' selections to prevent boosting in multiplayer
- WaveService.StartGame sets `_currentWave = startWave - 1` so Countdown:enter correctly increments to target wave
- Start wave passed via teleport data for game server consumption (same pattern as gameMode)
- LobbyCheckpointInfo sent asynchronously with retry loop waiting up to 5s for DataService to load player data

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered
None

## User Setup Required
None - no external service configuration required.

## Next Phase Readiness
- Phase 10 is now complete with all 5 plans executed
- All player systems (daily rewards, promo codes, achievements, tutorial, leaderboard, checkpoints, settings, game over) are operational
- Project is feature-complete for v1: all 10 phases covering 81 requirements implemented

## Self-Check: PASSED

All 6 files verified present. Both task commits (f4c7829, 594df52) verified in git log.

---
*Phase: 10-player-systems-polish*
*Completed: 2026-02-28*
