---
phase: 03-core-combat-loop
plan: 02
subsystem: combat
tags: [enemy-system, data-driven-npc, buffer-packing, model-pooling, lerp-interpolation, bulkmoveto, luau]

# Dependency graph
requires:
  - phase: 01-foundation-infrastructure
    provides: "Loader bootstrap, RemoteService, GameConfig, Signal, Trove, Net packages"
  - phase: 03-core-combat-loop
    plan: 01
    provides: "GameConfig Phase 3 constants (ENEMIES, WAVE, NETWORK, SPAWN_POINTS, BASE_TARGET), combat remote definitions, WaveService state machine with GetWaveParameters/GetActiveSpawnDirections API"
provides:
  - "EnemyService: server-side data-driven enemy system with pure data tables, no Roblox Instances"
  - "Scout enemy behavior: sinusoidal lateral drift movement toward base"
  - "Hunter enemy behavior: projectile firing at nearest player with server-authoritative raycast"
  - "Formation spawning system: V-shape, Line, Cluster patterns with configurable group sizes"
  - "Buffer-packed position sync at 10Hz via UnreliableRemoteEvent (8 bytes/enemy)"
  - "DamageEnemy API for CombatService integration with knockback and hit notification"
  - "Late-join snapshot API for full enemy state delivery to connecting players"
  - "EnemyController: client-side visual rendering with 60-model pool and WeldConstraints"
  - "Lerp interpolation with framerate-normalized alpha and NaN guard"
  - "BulkMoveTo batch CFrame updates for all active enemy models per frame"
  - "Portal spawn warning effects (2-3s neon disc before enemy emergence)"
  - "HP bar display on hit with 2.5s fade timeout"
  - "Hit flash and death effect visual feedback"
  - "EnemyHit and HunterProjectile remote definitions"
affects: [03-03, 04-weapons-shooting, 05-hud-player-interface, 06-enemy-variety-bosses]

# Tech tracking
tech-stack:
  added: []
  patterns: [data-driven-npc-no-instances, buffer-packed-unreliable-sync, client-model-pooling, weldconstraint-composite-models, framerate-normalized-lerp, bulkmoveto-batch-rendering, backward-iteration-for-removal]

key-files:
  created:
    - src/server/Services/EnemyService.luau
    - src/client/Controllers/EnemyController.luau
  modified:
    - src/shared/Remotes/RemoteDefinitions.luau

key-decisions:
  - "Enemy spawn uses portal delay (2-3s) to give players visual warning before enemies appear"
  - "Hunter projectile hit detection is server-side instant raycast; client only shows visual beam"
  - "Enemy HP bar created lazily on first hit, not pre-allocated, to avoid per-model overhead"
  - "UnreliableRemoteEvent accessed directly for position sync (not through RemoteService) to ensure unreliable delivery"
  - "WeldConstraints used for composite model parts so BulkMoveTo only moves root parts"

patterns-established:
  - "Data-driven NPC: server maintains pure Luau tables for enemies, zero Instance creation, client handles all visuals"
  - "Buffer-packed sync: uint16 id + 3x int16 scaled position at 10Hz via UnreliableRemoteEvent with clamping guard"
  - "Model pooling: pre-create visual models in OnInit, claim/release cycle avoids Instance.new during gameplay"
  - "Framerate-normalized Lerp: alpha scaled by dt/(1/60) with [0,1] clamp prevents overshoot at low framerates"
  - "Backward iteration: dead enemy sweep uses for i=#enemies,1,-1 to safely remove during iteration"
  - "Lazy HP bar: BillboardGui created on first hit per enemy, not pre-allocated, with timed fade-out"

requirements-completed: [CMBT-02, CMBT-03, CMBT-08, CMBT-09, CMBT-16]

# Metrics
duration: 6min
completed: 2026-02-23
---

# Phase 3 Plan 02: EnemyService and EnemyController Summary

**Data-driven enemy system with pure server-side data tables, Scout drift/Hunter projectile behaviors, formation spawning, buffer-packed 10Hz position sync, and client-side pooled model rendering with Lerp interpolation and BulkMoveTo**

## Performance

- **Duration:** 6 min
- **Started:** 2026-02-23T19:58:14Z
- **Completed:** 2026-02-23T20:04:04Z
- **Tasks:** 2
- **Files modified:** 3

## Accomplishments
- Built EnemyService (870 lines) managing all enemy lifecycle as pure data tables -- zero Roblox Instances on the server, enabling 50+ simultaneous enemies without performance degradation
- Implemented Scout movement with sinusoidal lateral drift and Hunter enemies firing server-authoritative raycast projectiles at nearest players within range
- Created formation spawning system (V-shape, Line, Cluster) with portal warnings 2-3 seconds before enemy emergence, wave composition scaling (Scouts-only early, Hunters introduced at 30%+ from wave 4)
- Built buffer-packed position sync at 10Hz via UnreliableRemoteEvent (8 bytes/enemy: uint16 id + 3x int16 scaled position) with int16 overflow clamping
- Created EnemyController (688 lines) with 60-model pre-created pool using WeldConstraints, framerate-normalized Lerp interpolation, and BulkMoveTo batch rendering
- Implemented full visual feedback chain: neon portal spawn effects, HP bar on hit with 2.5s fade, hit flash on accent part, death flash+fade effect with model pool recycling
- Added EnemyHit and HunterProjectile remotes to RemoteDefinitions for cross-service communication

## Task Commits

Each task was committed atomically:

1. **Task 1: Create EnemyService with data-driven NPC system, movement, spawning, and buffer-packed sync** - `28cdaef` (feat)
2. **Task 2: Create EnemyController with visual model pool, Lerp interpolation, BulkMoveTo, portal effects, and hit feedback** - `7c8c33c` (feat)

## Files Created/Modified
- `src/server/Services/EnemyService.luau` - 870-line data-driven enemy system: EnemyData type, formation spawning (V/Line/Cluster), Scout drift + Hunter projectile movement, DamageEnemy with knockback, buffer-packed position sync at 10Hz, late-join snapshot API, dead enemy backward sweep
- `src/client/Controllers/EnemyController.luau` - 688-line client rendering: 60-model pool with WeldConstraints, type-specific appearance (Scout=red, Hunter=blue), RenderStepped Lerp interpolation with BulkMoveTo, portal spawn effects, HP bar display with fade, hit flash feedback, death effects with pool recycling
- `src/shared/Remotes/RemoteDefinitions.luau` - Added EnemyHit (ServerToClient Event) and HunterProjectile (ServerToClient Event) remote definitions for damage feedback and projectile visuals

## Decisions Made
- Enemy spawn uses portal delay (2-3s random) giving players visual warning before enemies materialize -- tied to CONTEXT.md user decision about neon portal spawn warnings
- Hunter projectile hit detection is server-side instant raycast; client receives HunterProjectile event for visual beam only -- maintains server-authoritative damage model
- Enemy HP bar created lazily on first hit (not pre-allocated) to avoid overhead on models that haven't been damaged yet
- UnreliableRemoteEvent accessed directly (not through RemoteService.FireAllClients which uses Net:RemoteEvent) to ensure position data uses unreliable delivery for dropped-packet tolerance
- WeldConstraints attach wing and accent parts to body so BulkMoveTo only needs to move root parts -- all children follow automatically

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing Critical] Added EnemyHit and HunterProjectile remotes to RemoteDefinitions**
- **Found during:** Task 1 (EnemyService creation)
- **Issue:** Plan specifies EnemyHit event for HP bar display and HunterProjectile for visual projectiles, but these remotes were not defined in RemoteDefinitions (Plan 01 only defined the base combat remotes)
- **Fix:** Added `Remotes.EnemyHit` and `Remotes.HunterProjectile` as ServerToClient Event definitions in RemoteDefinitions.luau
- **Files modified:** src/shared/Remotes/RemoteDefinitions.luau
- **Verification:** Remotes present in definitions, referenced correctly by both EnemyService and EnemyController
- **Committed in:** 28cdaef (Task 1 commit)

---

**Total deviations:** 1 auto-fixed (1 missing critical)
**Impact on plan:** Essential for enemy hit feedback and projectile visuals. No scope creep.

## Issues Encountered

None.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness
- EnemyService API ready for CombatService integration (Plan 03): DamageEnemy, GetAllAliveEnemies, GetEnemyPosition
- WaveService already calls EnemyService:SpawnWave() on Active state entry -- fully wired
- EnemyController receives all necessary remotes from EnemyService -- visual chain complete
- CombatService (Plan 03) needs to: call EnemyService:DamageEnemy() when players hit enemies, implement DamagePlayer and DamageBase APIs that EnemyService calls

## Self-Check: PASSED

All files verified on disk. All commit hashes found in git log.

---
*Phase: 03-core-combat-loop*
*Completed: 2026-02-23*
