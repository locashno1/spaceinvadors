---
phase: 07-economy-progression
plan: 02
subsystem: economy
tags: [star-pickup, currency, magnet, despawn, neon, roblox-parts]

# Dependency graph
requires:
  - phase: 07-economy-progression/01
    provides: "EconomyService currency gateway (AwardStars, AwardDollars, GetBalance)"
  - phase: 06-enemy-variety-bosses/02
    provides: "BossService._defeatBoss loot distribution, EnemyService.DamageEnemy death handler"
provides:
  - "EconomyService:SpawnStarPickup -- physical Star pickup spawning with magnet, collection, and despawn"
  - "10% Star drop on enemy death in EnemyService DamageEnemy handler"
  - "3-5 guaranteed Star drops on boss defeat in BossService._defeatBoss"
  - "Shared Heartbeat magnet movement pulling Stars toward nearby players"
  - "50-Star active cap for performance safety"
affects: [08-multiplayer-lobby, 10-player-systems-polish]

# Tech tracking
tech-stack:
  added: []
  patterns: ["Shared Heartbeat iteration for per-Part server logic", "claimed boolean guard for first-touch race prevention", "task.delay despawn with claimed+Parent double-check"]

key-files:
  created: []
  modified:
    - "src/server/Services/EconomyService.luau"
    - "src/server/Services/EnemyService.luau"
    - "src/server/Services/BossService.luau"

key-decisions:
  - "Single shared Heartbeat for magnet movement instead of per-Star connections -- O(n*m) with n<=50, m<=8 is fine"
  - "Direct Position lerp for magnet instead of TweenService -- simpler and avoids overhead for many Stars"
  - "Pulsing visual via math.sin size modulation on server Parts -- replicates automatically to all clients"
  - "BossMinion deaths explicitly excluded from Star drops to prevent exploit farming"

patterns-established:
  - "claimed boolean guard: local boolean set immediately on Touched to prevent double-award race condition"
  - "_cleanupStar idempotent cleanup: disconnect, remove from array, Destroy -- safe to call multiple times"
  - "_starMeta table: per-Part metadata keyed by Part reference for claimed state and connections"

requirements-completed: [ECON-04, ECON-05, ECON-06]

# Metrics
duration: 5min
completed: 2026-02-25
---

# Phase 7 Plan 02: Star Pickups Summary

**Physical Star pickup system with 10% enemy drop chance, 3-5 boss drops, first-touch collection, server-side magnet pull, 35s despawn, and 50-Star active cap**

## Performance

- **Duration:** 5 min
- **Started:** 2026-02-25T07:06:43Z
- **Completed:** 2026-02-25T07:13:20Z
- **Tasks:** 2
- **Files modified:** 3

## Accomplishments
- Star pickup spawning as server-owned neon Ball Parts with PointLight and pulsing visual
- First-come-first-serve Touched collection with claimed boolean guard preventing double-award
- Server-side shared Heartbeat magnet movement pulling Stars toward nearest player within 12 studs
- 10% drop chance wired into EnemyService DamageEnemy death handler (excluding BossMinions)
- 3-5 guaranteed Star drops on boss defeat wired into BossService._defeatBoss

## Task Commits

Each task was committed atomically:

1. **Task 1: Add Star pickup spawning, collection, magnet movement, and despawn to EconomyService** - `821d835` (feat)
2. **Task 2: Wire Star drops into EnemyService death handler and BossService defeat** - `b551cdb` (feat)

## Files Created/Modified
- `src/server/Services/EconomyService.luau` - Added SpawnStarPickup method, _cleanupStar helper, _activeStars/_activeStarCount tracking, _starMeta per-Part metadata, shared Heartbeat for magnet+pulse
- `src/server/Services/EnemyService.luau` - Added EconomyService lazy reference, 10% Star drop roll in DamageEnemy death handler with BossMinion exclusion
- `src/server/Services/BossService.luau` - Added 3-5 guaranteed Star pickup spawns in _defeatBoss after loot distribution

## Decisions Made
- Used single shared Heartbeat in OnStart for all Star magnet movement and pulsing instead of per-Star connections -- with n<=50 stars and m<=8 players, the O(n*m) = 400 iterations per frame is well within budget
- Used direct Position lerp (CFrame addition with Unit * moveAmount) instead of TweenService for magnet -- simpler, no TweenService overhead for many concurrent Stars
- Pulsing visual effect modulates Part.Size server-side via math.sin(os.clock() * 4) -- Part property changes replicate automatically to all clients without separate remote
- BossMinion deaths are explicitly excluded from Star drops via enemyType check to prevent exploit farming of boss minion spawns

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered
None

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness
- Star pickup system complete and wired into enemy/boss death handlers
- Ready for Plan 03: Shop UI, wave bonus, and economy integration polish
- All Star awards route through EconomyService:AwardStars (sole gateway enforced)

## Self-Check: PASSED

- FOUND: src/server/Services/EconomyService.luau
- FOUND: src/server/Services/EnemyService.luau
- FOUND: src/server/Services/BossService.luau
- FOUND: commit 821d835
- FOUND: commit b551cdb

---
*Phase: 07-economy-progression*
*Completed: 2026-02-25*
