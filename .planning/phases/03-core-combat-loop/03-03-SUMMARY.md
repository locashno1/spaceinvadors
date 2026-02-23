---
phase: 03-core-combat-loop
plan: 03
subsystem: combat
tags: [combat-service, player-hp, base-hp, raycast, auto-turrets, death-camera, crosshair, laser-visuals, luau]

# Dependency graph
requires:
  - phase: 01-foundation-infrastructure
    provides: "Loader bootstrap, RemoteService, GameConfig, Signal, Net packages"
  - phase: 02-space-station-environment
    provides: "Station geometry with CombatZone folder, SpawnLocation with ForceField"
  - phase: 03-core-combat-loop (plan 01)
    provides: "GameConfig combat constants, RemoteDefinitions (FireWeapon, PlayerDamaged, BaseHPUpdate, LaserFired, TurretFired), WaveService with CheckGameOver"
  - phase: 03-core-combat-loop (plan 02)
    provides: "EnemyService with GetAllAliveEnemies, DamageEnemy, data-table enemy positions"
provides:
  - "CombatService: server-authoritative player HP (100), base HP (1000), damage application, game over detection"
  - "Temporary laser weapon: server-side ray-sphere intersection against data-table enemies (10 dmg, 0.3s fire rate)"
  - "4 auto-turrets at combat zone perimeter (8 dmg, 0.8s fire rate, 120 stud range)"
  - "Player death tracking with respawn ForceField (3s) and all-players-dead game over"
  - "CombatController: crosshair UI, fire input (mouse+touch), laser/turret beam visuals, death camera, damage flash"
  - "Signals: OnPlayerDied, OnPlayerRespawned, OnBaseDamaged for inter-service communication"
affects: [04-weapons-shooting, 05-hud-player-interface, 06-enemy-variety-bosses, 08-multiplayer-lobby, 10-player-systems-polish]

# Tech tracking
tech-stack:
  added: []
  patterns: [server-authoritative-damage, ray-sphere-intersection, death-camera-with-scriptable-mode, vignette-damage-flash, turret-targeting-loop]

key-files:
  created:
    - src/server/Services/CombatService.luau
    - src/client/Controllers/CombatController.luau
  modified: []

key-decisions:
  - "Server-side ray-sphere intersection against data-table enemies (3 stud hit radius) since workspace:Raycast cannot hit data-only enemies"
  - "Per-player fire rate tracking in CombatService beyond RemoteService cooldown (0.3s vs 0.05s) for gameplay balance enforcement"
  - "Death camera uses CFrame.lookAt from offset position (0,5,8) looking down at body for atmospheric feel"
  - "Damage flash uses UIGradient vignette (edges red, center clear) for subtle not jarring feedback per user decision"
  - "EnemyService method name is GetAllAliveEnemies (not GetAliveEnemies) -- matched to actual API"
  - "Auto-turrets created as visible Part models in workspace.Map.CombatZone.Turrets with magenta neon accents"

patterns-established:
  - "Server-authoritative damage flow: all damage goes through CombatService methods, never client-originated"
  - "Ray-sphere intersection for data-only entities: project enemy position onto ray, check perpendicular distance"
  - "Heartbeat turret tick: each turret independently tracks lastFireTime and finds nearest enemy per tick"
  - "Death camera pattern: Scriptable camera on RenderStepped with overlay countdown, restore Custom on CharacterAdded"
  - "Cosmetic beam pattern: create neon Part, TweenService fade, Debris:AddItem safety net"

requirements-completed: [CMBT-10, CMBT-11, CMBT-12, CMBT-13]

# Metrics
duration: 6min
completed: 2026-02-23
---

# Phase 3 Plan 03: Combat Mechanics Summary

**Server-authoritative CombatService with player HP/death/respawn, base HP tracking, temp laser via ray-sphere intersection, 4 auto-turrets, and CombatController providing crosshair, beam visuals, death camera with countdown, and subtle damage flash**

## Performance

- **Duration:** 6 min
- **Started:** 2026-02-23T19:59:08Z
- **Completed:** 2026-02-23T20:05:21Z
- **Tasks:** 2
- **Files modified:** 2

## Accomplishments
- Built server-authoritative CombatService handling all damage: player HP (100, Humanoid:TakeDamage with ForceField support), base HP (1000), game over on base destruction or total party wipe
- Implemented temporary laser weapon with server-side ray-sphere intersection against EnemyService data-table enemies (10 damage, 0.3s fire rate, 150 stud range), with fire rate enforcement beyond RemoteService cooldown
- Created 4 auto-turrets at combat zone perimeter that target nearest enemies via Heartbeat loop (8 damage, 0.8s fire rate, 120 stud range)
- Built CombatController with centered crosshair (retro-neon style), mouse/touch fire input, cyan laser beam visuals, magenta turret beams, death camera with countdown overlay, and subtle red vignette damage flash
- SpawnLocation ForceField duration reduced from 10s to 3s for respawn protection

## Task Commits

Each task was committed atomically:

1. **Task 1: Create CombatService with player HP, base HP, temp weapon raycasting, auto-turrets, and game over logic** - `0719016` (feat)
   - Bug fix: `794b321` (fix) -- corrected GetAliveEnemies to GetAllAliveEnemies matching EnemyService API
2. **Task 2: Create CombatController with crosshair, fire input, laser visuals, death camera, and damage feedback** - `61cc775` (feat)

## Files Created/Modified
- `src/server/Services/CombatService.luau` - 643-line server-authoritative combat service: player HP via Humanoid:TakeDamage, base HP with damage tracking, temp laser using ray-sphere intersection, 4 auto-turrets with nearest-enemy targeting, fire rate enforcement, game over detection, player death/respawn tracking, inter-service signals
- `src/client/Controllers/CombatController.luau` - 647-line client combat controller: centered crosshair with cyan glow, mouse+touch fire input, neon laser beam visuals (local + other players), magenta turret beams, death camera with Scriptable mode and countdown overlay, subtle red vignette damage flash, all cleanup via Debris:AddItem

## Decisions Made
- Server-side ray-sphere intersection uses 3-stud hit radius and nearest-hit selection since enemies are data-only (no server Instances to raycast against)
- Fire rate enforcement at 0.3s in CombatService provides gameplay balance beyond RemoteService's 0.05s cooldown
- Death camera offset (0, 5, 8) with CFrame.lookAt gives atmospheric overhead view of the battle continuing around the dead player
- Damage flash uses UIGradient vignette (red edges, clear center) fading from 0.7 to 1.0 transparency -- subtle not jarring per user decision
- Auto-turrets use magenta neon accent Parts matching the station's synthwave aesthetic

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Corrected EnemyService method name**
- **Found during:** Task 1 (CombatService implementation)
- **Issue:** Plan referenced `GetAliveEnemies` but EnemyService (from Plan 02) uses `GetAllAliveEnemies`
- **Fix:** Updated all 4 references in CombatService to use correct method name
- **Files modified:** src/server/Services/CombatService.luau
- **Verification:** Method name matches EnemyService:GetAllAliveEnemies() signature
- **Committed in:** `794b321` (separate fix commit)

---

**Total deviations:** 1 auto-fixed (1 bug)
**Impact on plan:** Essential fix for EnemyService integration. No scope creep.

## Issues Encountered

None.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness
- CombatService provides DamagePlayer/DamageBase APIs ready for Phase 4 weapon system integration
- CombatController crosshair and fire input pattern ready to be extended for multiple weapon types in Phase 4
- Auto-turrets can be repurposed or upgraded in Phase 6 (enemy variety/bosses) or Phase 7 (economy/progression)
- Death camera and respawn flow complete for Phase 5 HUD integration
- Game over detection ready for Phase 10 restart/lobby flow
- Signals (OnPlayerDied, OnPlayerRespawned, OnBaseDamaged) ready for Phase 5 HUD, Phase 8 multiplayer, and Phase 10 systems

## Self-Check: PASSED

All files verified on disk. All commit hashes found in git log.

---
*Phase: 03-core-combat-loop*
*Completed: 2026-02-23*
