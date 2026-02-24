---
phase: 05-hud-player-interface
plan: 01
subsystem: ui, api
tags: [remotes, killfeed, scoreboard, hud-config, luau]

# Dependency graph
requires:
  - phase: 04-weapons-shooting
    provides: WeaponService hit handlers, GameConfig.WEAPONS, WeaponController scroll cycling
  - phase: 03-core-combat-loop
    provides: EnemyService DamageEnemy/GetEnemyById, CombatService DamageBase, RemoteService pattern
provides:
  - KillFeedEntry remote broadcasting kill credit data (player name, weapon, enemy type) on every enemy kill
  - BaseDamageEntry remote broadcasting base damage events (enemy type, damage amount)
  - ScoreboardData/RequestScoreboard remotes for per-player stats on demand
  - GameConfig.HUD configuration constants for all HUD elements
  - Per-session kill/damage tracking in WeaponService._sessionStats
  - Scroll-zoom conflict resolution (scroll wheel reserved for camera)
affects: [05-02-hud-controller, 05-03-scoreboard, 06-enemy-variety-bosses, 07-economy-progression]

# Tech tracking
tech-stack:
  added: []
  patterns: [server-broadcast killfeed, session stats tracking, scoreboard request-response]

key-files:
  created: []
  modified:
    - src/shared/Remotes/RemoteDefinitions.luau
    - src/shared/Config/GameConfig.luau
    - src/client/Controllers/WeaponController.luau
    - src/server/Services/WeaponService.luau
    - src/server/Services/CombatService.luau
    - src/server/Services/EnemyService.luau

key-decisions:
  - "KillFeedEntry fires from all 5 hit handlers individually (not centralized) for accurate per-kill weapon/enemy data"
  - "Session stats (_sessionStats) keyed by UserId, not persisted -- reset each game session"
  - "BaseDamageEntry fired from CombatService.DamageBase (single entry point) with enemyType passed from EnemyService"
  - "Scroll wheel weapon cycling removed entirely; _cycleSlot method retained for potential mobile use"
  - "Dollars field in session stats initialized to 0, populated when Phase 7 economy is implemented"

patterns-established:
  - "Server-broadcast pattern: RemoteService:FireAllClients for game events all clients need"
  - "Session stats pattern: per-player tracking tables initialized in PlayerAdded, cleaned in PlayerRemoving"
  - "Scoreboard request-response: client fires RequestScoreboard, server builds stats array and fires ScoreboardData back"

requirements-completed: [HUD-07, HUD-08]

# Metrics
duration: 7min
completed: 2026-02-24
---

# Phase 5 Plan 01: HUD Server Data Infrastructure Summary

**Server-side killfeed broadcasting, scoreboard data endpoints, HUD config constants, and scroll-zoom conflict resolution for Phase 5 HUD client integration**

## Performance

- **Duration:** 7 min
- **Started:** 2026-02-24T21:00:19Z
- **Completed:** 2026-02-24T21:07:00Z
- **Tasks:** 2
- **Files modified:** 6

## Accomplishments
- 4 new HUD remote definitions (KillFeedEntry, BaseDamageEntry, ScoreboardData, RequestScoreboard)
- Per-session kill/damage tracking across all 5 weapon hit types with KillFeedEntry broadcasting
- CombatService fires BaseDamageEntry when enemies damage the base
- GameConfig.HUD section with 35+ display constants for all HUD elements
- Scroll-wheel weapon cycling removed so camera zoom works unimpeded

## Task Commits

Each task was committed atomically:

1. **Task 1: Add HUD remote definitions, GameConfig HUD section, and fix scroll-weapon conflict** - `7d53e27` (feat)
2. **Task 2: Add kill tracking, killfeed broadcasting, and scoreboard data to server services** - `df650f8` (feat)

## Files Created/Modified
- `src/shared/Remotes/RemoteDefinitions.luau` - Added KillFeedEntry, BaseDamageEntry, ScoreboardData, RequestScoreboard remote definitions
- `src/shared/Config/GameConfig.luau` - Added GameConfig.HUD section with HP bars, killfeed, scoreboard, weapon bar, wave info, UI color constants
- `src/client/Controllers/WeaponController.luau` - Removed scroll wheel weapon cycling InputChanged handler
- `src/server/Services/WeaponService.luau` - Added _sessionStats tracking, KillFeedEntry broadcasting in all 5 hit handlers, RequestScoreboard handler
- `src/server/Services/CombatService.luau` - Added BaseDamageEntry broadcasting in DamageBase, added enemyType parameter
- `src/server/Services/EnemyService.luau` - Pass enemyType to CombatService:DamageBase call on base collision

## Decisions Made
- KillFeedEntry fires from each individual hit handler (not centralized post-fire) because each handler has different kill-detection logic (single vs penetrate loop vs AoE direct+splash)
- Session stats are keyed by UserId (not Player object) for consistency with _playerStates pattern
- BaseDamageEntry is fired from CombatService.DamageBase rather than EnemyService because DamageBase is the canonical single entry point for all base damage
- DamageBase method signature extended with optional `enemyType` parameter (backward compatible -- defaults to "Unknown")
- Dollars tracking stays at 0 until Phase 7 economy implementation

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing Critical] Pass enemyType from EnemyService to CombatService.DamageBase**
- **Found during:** Task 2 (BaseDamageEntry broadcasting)
- **Issue:** CombatService.DamageBase had no access to enemy type data; EnemyService calls DamageBase with only damage amount
- **Fix:** Added optional `enemyType` parameter to DamageBase signature, updated EnemyService call to pass `enemy.enemyType`
- **Files modified:** src/server/Services/CombatService.luau, src/server/Services/EnemyService.luau
- **Verification:** grep confirms BaseDamageEntry fires with enemyType parameter
- **Committed in:** df650f8 (Task 2 commit)

---

**Total deviations:** 1 auto-fixed (1 missing critical)
**Impact on plan:** Essential for BaseDamageEntry to include meaningful enemy type data. No scope creep.

## Issues Encountered
None

## User Setup Required
None - no external service configuration required.

## Next Phase Readiness
- All server-side data infrastructure is ready for client HUD consumption
- Plan 02 (HUDController) can now connect to KillFeedEntry, BaseDamageEntry, ScoreboardData remotes
- GameConfig.HUD constants are available for all HUD element styling and behavior
- Scroll wheel is free for camera zoom, no conflict with weapon switching

---
*Phase: 05-hud-player-interface*
*Completed: 2026-02-24*
