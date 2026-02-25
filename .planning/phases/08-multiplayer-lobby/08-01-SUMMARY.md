---
phase: 08-multiplayer-lobby
plan: 01
subsystem: multiplayer
tags: [scaling, game-modes, difficulty, wave-modifiers, endlos, co-op]

# Dependency graph
requires:
  - phase: 03-core-combat-loop
    provides: WaveService state machine, EnemyService data-driven enemies
  - phase: 06-enemy-variety-bosses
    provides: 5 enemy types, boss waves, wave composition
  - phase: 07-economy-progression
    provides: EconomyService currency gateway, Star/Dollar awards
provides:
  - ScalingService with peak-tracked player-count difficulty multipliers (MULT-06)
  - GameModeService with Normal/Hard/Endlos mode modifiers and wave modifier system
  - MULTIPLAYER config section with 6 subsections (SCALING, MODES, WAVE_MODIFIERS, LOBBY, ENDLOS, MATCHMAKING)
  - 13 Phase 8 remote definitions for lobby, matchmaking, and multiplayer events
  - WaveService integration with player scaling and mode multipliers in wave parameters
  - EnemyService integration with HP/damage scaling and 5 wave modifier effects
affects: [08-multiplayer-lobby, 09-monetization, 10-player-systems-polish]

# Tech tracking
tech-stack:
  added: []
  patterns: [peak-tracking-scaling, mode-modifier-pattern, wave-modifier-effects-at-spawn]

key-files:
  created:
    - src/server/Services/ScalingService.luau
    - src/server/Services/GameModeService.luau
  modified:
    - src/shared/Config/GameConfig.luau
    - src/shared/Remotes/RemoteDefinitions.luau
    - src/server/Services/WaveService.luau
    - src/server/Services/EnemyService.luau

key-decisions:
  - "Peak player count never decreases -- difficulty scales up only (MULT-06)"
  - "Solo players get 0.7x enemy count multiplier for solo-friendly experience"
  - "Wave modifier effects applied at spawn time (HP/speed/shield) and tick time (fire rate)"
  - "all_shielded modifier uses virtual shield source (id=-1) to bypass drone-based aura logic"
  - "Endlos milestone rewards increment per milestone: dollars 20+10n, stars 2+1n"

patterns-established:
  - "Peak tracking pattern: ScalingService.GetEffectivePlayers() returns max(current, peak)"
  - "Mode modifier pattern: GameModeService.GetModifiers() returns mode-specific multiplier table"
  - "Wave modifier dispatch: effects checked at both spawn time and tick time depending on effect type"

requirements-completed: [MULT-01, MULT-04, MULT-06]

# Metrics
duration: 7min
completed: 2026-02-25
---

# Phase 8 Plan 01: Multiplayer Scaling Infrastructure Summary

**ScalingService with peak-tracked player-count difficulty, GameModeService with Normal/Hard/Endlos modes and 5 wave modifiers, integrated into WaveService and EnemyService**

## Performance

- **Duration:** 7 min
- **Started:** 2026-02-25T12:25:52Z
- **Completed:** 2026-02-25T12:32:38Z
- **Tasks:** 2
- **Files modified:** 6

## Accomplishments
- ScalingService tracks peak player count and provides enemy count/HP/damage multipliers that never decrease when players leave (MULT-06)
- GameModeService manages 3 game modes with distinct rule modifiers: Normal (standard), Hard (+50% HP/damage, wave modifiers), Endlos (infinite waves, milestone rewards)
- WaveService wave parameters now incorporate player-count scaling and mode multipliers; Endlos mode prevents game-over from wave completion
- EnemyService applies combined HP/damage multipliers at spawn and all 5 wave modifier effects (all_shielded, speed_x2, bomber_hp_x2, swarm, hunter_fire_x2)
- Complete MULTIPLAYER config section with 6 subsections and 13 Phase 8 remote definitions

## Task Commits

Each task was committed atomically:

1. **Task 1: Add Phase 8 config constants and remote definitions** - `967657a` (feat)
2. **Task 2: Create ScalingService, GameModeService, and integrate with WaveService/EnemyService** - `c73a631` (feat)

## Files Created/Modified
- `src/server/Services/ScalingService.luau` - Player-count difficulty scaling with peak tracking (135 lines)
- `src/server/Services/GameModeService.luau` - Normal/Hard/Endlos mode management with wave modifiers and milestone rewards (292 lines)
- `src/shared/Config/GameConfig.luau` - Added MULTIPLAYER section with SCALING, MODES, WAVE_MODIFIERS, LOBBY, ENDLOS, MATCHMAKING
- `src/shared/Remotes/RemoteDefinitions.luau` - Added 13 Phase 8 remotes (lobby, game mode, matchmaking, multiplayer)
- `src/server/Services/WaveService.luau` - Integrated ScalingService/GameModeService into wave parameters, intermission, and game-over logic
- `src/server/Services/EnemyService.luau` - Applied HP/damage multipliers and wave modifier effects at spawn and tick time

## Decisions Made
- Peak player count never decreases during a session -- difficulty only scales up (MULT-06 requirement)
- Solo players get SOLO_ENEMY_MULTIPLIER (0.7x) enemy count for balanced solo experience
- Wave modifier effects split between spawn-time (HP, speed, shield) and tick-time (fire rate) based on what makes mechanical sense
- "all_shielded" modifier uses virtual shield source id=-1 to integrate with existing aura damage reduction without requiring a real ShieldDrone
- Endlos milestone rewards use linear increment formula: base + (milestoneIndex - 1) * increment
- Intermission duration has 10-second floor after mode multiplier to prevent zero-length breaks in Hard mode

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered
None

## User Setup Required
None - no external service configuration required.

## Next Phase Readiness
- ScalingService and GameModeService are ready for Plan 02 (LobbyService) to call SetGameMode and ResetPeakPlayerCount on game start
- All 13 Phase 8 remotes registered and ready for lobby/matchmaking UI in Plans 02-03
- MULTIPLAYER.LOBBY config constants ready for lobby countdown and mid-join logic

## Self-Check: PASSED

All 6 files verified present. Both task commits (967657a, c73a631) verified in git log.

---
*Phase: 08-multiplayer-lobby*
*Completed: 2026-02-25*
