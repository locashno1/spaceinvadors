---
phase: 03-core-combat-loop
plan: 01
subsystem: combat
tags: [wave-system, state-machine, game-config, remote-events, luau]

# Dependency graph
requires:
  - phase: 01-foundation-infrastructure
    provides: "Loader bootstrap, RemoteService, GameConfig, Signal, Trove, Net packages"
  - phase: 02-space-station-environment
    provides: "AudioService with SetMusicState/PlayWaveStartJingle/PlayWaveEndJingle, station geometry"
provides:
  - "GameConfig Phase 3 constants: WAVE, INTERMISSION, ENEMIES, PLAYER, BASE, TURRET, TEMP_WEAPON, NETWORK, SPAWN_POINTS, BASE_TARGET"
  - "9 active combat remote definitions: FireWeapon, PlayerDamaged, EnemyPositions, EnemySpawned, EnemyDied, WaveUpdate, BaseHPUpdate, GameStateUpdate, EnemySnapshot"
  - "WaveService state machine with 5 states driving the game loop"
  - "Wave scaling API: GetWaveParameters, GetActiveSpawnDirections"
  - "Inter-service signals: OnWaveStarted, OnWaveEnded, OnGameOver"
affects: [03-02, 03-03, 04-weapons-shooting, 05-hud-player-interface, 08-multiplayer-lobby]

# Tech tracking
tech-stack:
  added: []
  patterns: [state-machine-with-enter-tick, dynamic-intermission-scaling, direction-unlock-per-wave, lazy-service-resolution-via-pcall]

key-files:
  created:
    - src/server/Services/WaveService.luau
  modified:
    - src/shared/Config/GameConfig.luau
    - src/shared/Remotes/RemoteDefinitions.luau

key-decisions:
  - "Wave number increments in Countdown enter (before Active) so clients see correct wave during countdown"
  - "Service references (EnemyService, CombatService) resolved lazily via pcall in OnStart -- gracefully nil if not yet created"
  - "Internal fallback counter (waveEnemiesRemaining) allows WaveService to operate even before EnemyService exists"
  - "GameOver is terminal state -- no restart logic (deferred to Phase 10)"
  - "TakeDamage placeholder renamed to PlayerDamaged to match research naming convention"

patterns-established:
  - "State machine with enter/tick pattern: each game state has an enter function (called on transition) and a tick function (called every Heartbeat)"
  - "Lazy service resolution: pcall-wrapped require in OnStart for cross-service dependencies that may not exist yet"
  - "Dynamic intermission scaling: intermission length increases with wave number for shop/prep time"
  - "Direction unlock system: spawn directions progressively unlock at configured wave thresholds"

requirements-completed: [CMBT-01, CMBT-15, CMBT-09]

# Metrics
duration: 4min
completed: 2026-02-23
---

# Phase 3 Plan 01: Config, Remotes, and Wave State Machine Summary

**Phase 3 shared config with wave/enemy/network constants, 9 active combat remotes, and WaveService state machine driving Idle-Countdown-Active-Intermission-GameOver game loop with dynamic intermissions and direction unlock**

## Performance

- **Duration:** 4 min
- **Started:** 2026-02-23T19:50:04Z
- **Completed:** 2026-02-23T19:53:58Z
- **Tasks:** 2
- **Files modified:** 3

## Accomplishments
- Added all Phase 3 constants to GameConfig: wave scaling, enemy stats (Scout/Hunter), player/base HP, turret/weapon values, network sync config, spawn point positions, and base target
- Activated 9 combat remote definitions in RemoteDefinitions, replacing commented placeholders with typed entries including FireWeapon with Vector3 validation and EnemyPositions as UnreliableEvent
- Created WaveService with a 5-state machine (Idle/Countdown/Active/Intermission/GameOver) that drives the entire game loop with Heartbeat-based ticking
- Implemented dynamic intermission scaling (15s early, 25s mid, 35s late) and direction unlock (front-only to all directions) following user decisions from CONTEXT.md
- Built wave scaling API (GetWaveParameters, GetActiveSpawnDirections) for EnemyService integration
- Added late-joining player support with enemy snapshot delivery

## Task Commits

Each task was committed atomically:

1. **Task 1: Add Phase 3 constants to GameConfig and activate combat remotes** - `f8e2959` (feat)
2. **Task 2: Create WaveService state machine with dynamic intermissions and wave progression** - `0953a38` (feat)

## Files Created/Modified
- `src/shared/Config/GameConfig.luau` - Added WAVE, INTERMISSION, ENEMIES, PLAYER, BASE, TURRET, TEMP_WEAPON, NETWORK, SPAWN_POINTS, BASE_TARGET sections; removed old Phase 3 comment placeholders
- `src/shared/Remotes/RemoteDefinitions.luau` - Activated 9 combat remotes (FireWeapon, PlayerDamaged, EnemyPositions, EnemySpawned, EnemyDied, WaveUpdate, BaseHPUpdate, GameStateUpdate, EnemySnapshot); renamed TakeDamage to PlayerDamaged
- `src/server/Services/WaveService.luau` - New 557-line state machine service with Loader lifecycle, 5 game states, wave scaling formulas, direction unlock, AudioService/RemoteService integration, inter-service signals, and late-join handling

## Decisions Made
- Wave number increments in Countdown enter (before Active) so clients see the correct wave number during the countdown display
- Service references (EnemyService, CombatService) resolved lazily via pcall in OnStart -- they return nil gracefully since they will be created in Plans 02/03
- Internal fallback counter (waveEnemiesRemaining + allEnemiesSpawned) allows WaveService to track wave completion even before EnemyService exists
- GameOver is a terminal state with no restart logic -- Phase 10 handles the restart/lobby flow
- Renamed TakeDamage placeholder to PlayerDamaged to match the research naming convention

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered

None.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness
- GameConfig constants are ready for EnemyService (Plan 02) and CombatService (Plan 03) to consume
- All 9 combat remotes are registered and will be created by RemoteService.OnInit automatically
- WaveService signals (OnWaveStarted, OnWaveEnded, OnGameOver) are ready for Plan 02/03 services to connect
- WaveService public API (NotifyEnemyDied, NotifyAllEnemiesSpawned, CheckGameOver, GetWaveParameters, GetActiveSpawnDirections) provides the integration points Plans 02/03 need

## Self-Check: PASSED

All files verified on disk. All commit hashes found in git log.

---
*Phase: 03-core-combat-loop*
*Completed: 2026-02-23*
