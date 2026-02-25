---
phase: 08-multiplayer-lobby
plan: 02
subsystem: multiplayer
tags: [memorystore, teleportservice, matchmaking, lobby, bot-replacement, profilestore]

# Dependency graph
requires:
  - phase: 01-foundation-infrastructure
    provides: DataService (ProfileStore session management), RemoteService, Loader lifecycle pattern
  - phase: 03-core-combat-loop
    provides: WaveService (wave state machine), CombatService (damage system), EnemyService (enemy data)
  - phase: 08-multiplayer-lobby plan 01
    provides: GameConfig.MULTIPLAYER constants, Phase 8 remote definitions, ScalingService
provides:
  - MatchmakingService for cross-server lobby discovery and merge via MemoryStoreSortedMap
  - LobbyService for ready-up, countdown, game mode selection, teleport orchestration, mid-join gating
  - BotService for 30-second AI bot replacement on player disconnect
  - DataService.ReleaseProfileForTeleport for clean session handoff before teleport
  - CombatService ForceField damage guard for mid-join spawn protection
affects: [08-multiplayer-lobby plan 03, 09-monetization, 10-player-systems-polish]

# Tech tracking
tech-stack:
  added: [MemoryStoreService, MemoryStoreSortedMap, TeleportService, TeleportOptions]
  patterns: [MemoryStore pcall-wrapped operations, safe teleport retry with flood handling, Studio bypass for MemoryStore/Teleport, lobby/game server role detection via PrivateServerId]

key-files:
  created:
    - src/server/Services/MatchmakingService.luau
    - src/server/Services/LobbyService.luau
    - src/server/Services/BotService.luau
  modified:
    - src/server/Services/DataService.luau
    - src/server/Services/CombatService.luau
    - src/shared/Config/GameConfig.luau

key-decisions:
  - "CombatService uses Humanoid:TakeDamage which respects ForceField automatically; added explicit guard to prevent false damage notifications"
  - "Bot AI intentionally simple: stand in place, face nearest enemy, deal fixed damage at 0.3s intervals (no pathfinding/movement)"
  - "Server role detection via PrivateServerId check: reserved servers (PrivateServerId ~= '' and PrivateServerOwnerId == 0) are game servers"
  - "Lobby merge polling at 5s intervals to balance responsiveness with MemoryStore rate limits"
  - "Profile release before teleport with 0.5s delay ensures clean session handoff (Pitfall 1)"

patterns-established:
  - "MemoryStore pcall pattern: all calls wrapped in pcall with warn on failure, nil/false return on error"
  - "Studio bypass pattern: detect RunService:IsStudio() and skip MemoryStore/Teleport calls"
  - "Safe teleport pattern: retry loop with 5 attempts, 1s delay, 15s for flood errors"
  - "Server role detection: PrivateServerId + PrivateServerOwnerId == 0 identifies reserved game servers"
  - "Bot replacement pattern: keep departing character alive, reparent to workspace, drive with Heartbeat AI"

requirements-completed: [MULT-02, MULT-03, MULT-05, MULT-07]

# Metrics
duration: 7min
completed: 2026-02-25
---

# Phase 8 Plan 02: Matchmaking, Lobby, Teleport & Bot Systems Summary

**MemoryStore-based matchmaking with lobby merge polling, ready-up countdown with teleport orchestration, and 30-second bot replacement on disconnect**

## Performance

- **Duration:** 7 min
- **Started:** 2026-02-25T12:26:06Z
- **Completed:** 2026-02-25T12:33:42Z
- **Tasks:** 2
- **Files modified:** 6

## Accomplishments
- MatchmakingService registers/discovers/merges lobbies via MemoryStoreSortedMap per game mode with Studio bypass
- LobbyService manages ready-up flow with 60s countdown, all-ready instant start, teleport to reserved game server, lobby merge execution, and mid-session join gating at wave 10
- BotService replaces disconnected players with simple AI bots for 30 seconds (faces enemies, deals Laser Pistol damage)
- DataService exposes ReleaseProfileForTeleport for clean session handoff before TeleportAsync
- CombatService guards DamagePlayer with ForceField check to prevent false damage notifications during mid-join protection

## Task Commits

Each task was committed atomically:

1. **Task 1: Create MatchmakingService and LobbyService** - `29b32e2` (feat)
2. **Task 2: Create BotService and modify DataService/CombatService** - `68976c2` (feat)

**Plan metadata:** (pending final commit)

## Files Created/Modified
- `src/server/Services/MatchmakingService.luau` - Cross-server lobby discovery and merge orchestration via MemoryStoreSortedMap (329 lines)
- `src/server/Services/LobbyService.luau` - Ready system, countdown, teleport orchestration, mid-join gating, game server lifecycle (686 lines)
- `src/server/Services/BotService.luau` - 30-second simple AI bot replacement on player disconnect (294 lines)
- `src/server/Services/DataService.luau` - Added ReleaseProfileForTeleport public method for clean session handoff
- `src/server/Services/CombatService.luau` - Added ForceField guard in DamagePlayer to prevent false damage notifications
- `src/shared/Config/GameConfig.luau` - Added TELEPORT retry constants and BOT combat constants to MULTIPLAYER section

## Decisions Made
- CombatService already uses Humanoid:TakeDamage which respects ForceField automatically; added explicit guard to also prevent false PlayerDamaged remote notifications during ForceField protection
- Bot AI kept intentionally simple per user decision ("einfach halten"): no pathfinding, no movement, no weapon switching -- just face nearest enemy and deal basic damage
- Server role detection uses PrivateServerId check (PrivateServerId ~= "" and PrivateServerOwnerId == 0) to distinguish reserved game servers from lobby servers
- MemoryStore polling at 5s intervals balances responsiveness with rate limit considerations (1000 + 100*CCU units/min)
- Profile release 0.5s before teleport prevents session lock conflicts on destination server (Pitfall 1 from research)

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing Critical] Added TELEPORT and BOT constants to GameConfig**
- **Found during:** Task 1 (MatchmakingService and LobbyService creation)
- **Issue:** Plan referenced TELEPORT retry constants (RETRY_ATTEMPTS, RETRY_DELAY, FLOOD_DELAY, PROFILE_RELEASE_DELAY) and BOT constants (FIRE_INTERVAL, DAMAGE) that were not in GameConfig.MULTIPLAYER
- **Fix:** Added TELEPORT and BOT subsections to GameConfig.MULTIPLAYER
- **Files modified:** src/shared/Config/GameConfig.luau
- **Verification:** Both services reference the config constants correctly
- **Committed in:** 29b32e2 (Task 1 commit)

---

**Total deviations:** 1 auto-fixed (1 missing critical)
**Impact on plan:** Essential for correctness -- services need centralized config constants. No scope creep.

## Issues Encountered
None

## User Setup Required
None - no external service configuration required.

## Next Phase Readiness
- Matchmaking, lobby, teleport, and bot systems are complete
- Phase 8 Plan 03 (client lobby UI, hangar environment, HUD notifications) can proceed
- LobbyService provides all server-side hooks that the client controllers will connect to

---
*Phase: 08-multiplayer-lobby*
*Completed: 2026-02-25*
