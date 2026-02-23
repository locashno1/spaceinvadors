---
phase: 04-weapons-shooting
plan: 01
subsystem: combat
tags: [weapons, server-authoritative, ammo, loadout, motor6d, aoe, penetration, frost-slow, emp]

# Dependency graph
requires:
  - phase: 03-core-combat-loop
    provides: "CombatService with ray-sphere hit detection, EnemyService data-table enemies, WaveService state machine"
provides:
  - "WeaponService: server-authoritative weapon system with 5 hit type handlers"
  - "GameConfig.WEAPONS: 7 weapon stat definitions with all balance values"
  - "Magazine ammo per player per slot with reload nonce cancellation"
  - "3-slot loadout management with intermission-only changes"
  - "Part-based weapon model creation with Motor6D attachment"
  - "EnemyService slow/shield-disable effect fields and decay logic"
  - "8 weapon remotes (WeaponFired, SwitchWeaponSlot, RequestReload, ReloadStarted, ReloadCompleted, AmmoUpdate, WeaponEquipped, UpdateLoadout)"
affects: [05-hud-player-interface, 06-enemy-variety-bosses, 07-economy-progression, 04-weapons-shooting]

# Tech tracking
tech-stack:
  added: []
  patterns: [weapon-fire-dispatch, nonce-reload-cancellation, per-slot-ammo-tracking, motor6d-weapon-attachment, slow-effect-decay]

key-files:
  created:
    - src/server/Services/WeaponService.luau
  modified:
    - src/shared/Config/GameConfig.luau
    - src/shared/Validation/Validators.luau
    - src/shared/Remotes/RemoteDefinitions.luau
    - src/shared/Data/PlayerTemplate.luau
    - src/server/Services/EnemyService.luau
    - src/server/Services/CombatService.luau

key-decisions:
  - "WeaponService registers FireWeapon handler directly instead of CombatService delegating -- cleaner ownership"
  - "Per-slot ammo tracking (SlotAmmo type) so each weapon retains its ammo state when switching slots"
  - "Reload nonce pattern: incrementing integer cancels pending task.delay callbacks on weapon switch"
  - "EnemyService exposes ApplySlow/ApplyShieldDisable API rather than WeaponService modifying enemy data directly"
  - "Slot 1 required non-empty in loadout validation to ensure player always has at least one weapon"

patterns-established:
  - "Weapon fire dispatch: single HandleFire method resolves equipped weapon, validates fire rate + ammo, dispatches to hitType-specific handler"
  - "Nonce-based reload cancellation: reloadNonce increments on switch, task.delay callback checks nonce match before completing"
  - "Motor6D weapon attachment: Part-based Model parented to character, Motor6D Part0=RightHand Part1=Handle with config gripOffset"
  - "Effect application via EnemyService API: ApplySlow/ApplyShieldDisable encapsulate enemy data mutation"

requirements-completed: [WEAP-01, WEAP-02, WEAP-03, WEAP-04, WEAP-05, WEAP-06, WEAP-07, WEAP-09]

# Metrics
duration: 8min
completed: 2026-02-23
---

# Phase 4 Plan 1: Server Weapon System Summary

**Server-authoritative 7-weapon system with per-type hit detection (single/penetrate/aoe/emp/frost), magazine ammo with nonce-based reload, 3-slot loadout, and Motor6D weapon models**

## Performance

- **Duration:** 8 min
- **Started:** 2026-02-23T21:59:56Z
- **Completed:** 2026-02-23T22:08:17Z
- **Tasks:** 2
- **Files modified:** 7

## Accomplishments
- Created WeaponService (1112 lines) as the authoritative server weapon system with 5 weapon-specific hit detection handlers
- Defined all 7 weapons in GameConfig.WEAPONS with complete stat tables (damage, fireRate, range, magazineSize, reloadTime, hitType, special fields)
- Implemented magazine ammo per-player per-slot with server-side reload timing and nonce-based cancellation on weapon switch
- Added 3-slot loadout management validated against WaveService intermission state and DataService weapon ownership
- Created Part-based weapon model factory with Motor6D attachment to RightHand, visible to all players
- Added Frost Ray slow effect (stackable 15% per hit, max 75%, with time-based decay) and EMP shield disable to EnemyService
- Refactored CombatService to cleanly delegate all weapon fire handling to WeaponService

## Task Commits

Each task was committed atomically:

1. **Task 1: Add weapon stats, remotes, validators, and enemy effect fields** - `3a67d86` (feat)
2. **Task 2: Create WeaponService and refactor CombatService delegation** - `c481eaa` (feat)

## Files Created/Modified
- `src/server/Services/WeaponService.luau` - New server weapon system: fire dispatch, hit detection (5 types), ammo/reload, loadout, weapon model attachment
- `src/shared/Config/GameConfig.luau` - WEAPONS table (7 entries), WEAPON_IDS, LOADOUT, WEAPON_MODELS sections; TEMP_WEAPON commented out
- `src/shared/Validation/Validators.luau` - Updated isWeaponId to match actual 7 weapon names; added isLoadoutSlot
- `src/shared/Remotes/RemoteDefinitions.luau` - Activated 8 weapon remotes (WeaponFired, SwitchWeaponSlot, RequestReload, ReloadStarted, ReloadCompleted, AmmoUpdate, WeaponEquipped, UpdateLoadout)
- `src/shared/Data/PlayerTemplate.luau` - Added loadout field to PlayerData type and DEFAULT_DATA
- `src/server/Services/EnemyService.luau` - Added slowFactor/shieldDisabled fields to EnemyData, slow decay and shield expiry in movement tick, ApplySlow/ApplyShieldDisable/GetEnemyById API
- `src/server/Services/CombatService.luau` - Removed _handleFireWeapon and _lastFireTime, added WeaponService reference, delegated fire handling

## Decisions Made
- WeaponService registers FireWeapon handler directly rather than CombatService delegating: cleaner single-owner pattern, avoids circular dependency
- Per-slot ammo tracking using SlotAmmo type: each weapon retains its magazine state when switching between slots
- Reload nonce pattern using incrementing integer: simple, reliable cancellation of pending task.delay callbacks without tracking thread references
- EnemyService owns effect application (ApplySlow, ApplyShieldDisable) rather than WeaponService modifying enemy data directly: preserves encapsulation and type safety
- Slot 1 always required non-empty in loadout validation: ensures player can never be left weaponless
- Loadout changes allowed in both Intermission and Idle states (not just Intermission) for initial game start flexibility

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing Critical] Added EnemyService API methods for effect application**
- **Found during:** Task 1 (EnemyService effect fields)
- **Issue:** Plan specified adding slow/shield fields to EnemyData but WeaponService needs a clean API to apply these effects from outside EnemyService
- **Fix:** Added ApplySlow(), ApplyShieldDisable(), and GetEnemyById() public API methods to EnemyService
- **Files modified:** src/server/Services/EnemyService.luau
- **Verification:** Methods exist and are called by WeaponService hit handlers
- **Committed in:** 3a67d86 (Task 1 commit)

---

**Total deviations:** 1 auto-fixed (1 missing critical)
**Impact on plan:** Essential for WeaponService to apply effects to enemies without breaking EnemyService encapsulation. No scope creep.

## Issues Encountered
None

## User Setup Required
None - no external service configuration required.

## Next Phase Readiness
- Server weapon system complete and ready for Plan 02 (client-side WeaponController for visuals, fire input, projectiles, recoil)
- WeaponFired remote broadcasts all info needed for client-side projectile rendering (player, weaponId, origin, aimDir, hitPoint)
- AmmoUpdate, ReloadStarted, ReloadCompleted remotes ready for HUD integration (Phase 5)
- EnemyService slow/shield fields ready for Phase 6 Shield Drone integration

---
*Phase: 04-weapons-shooting*
*Completed: 2026-02-23*
