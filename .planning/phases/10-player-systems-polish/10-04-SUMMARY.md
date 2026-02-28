---
phase: 10-player-systems-polish
plan: 04
subsystem: gameplay
tags: [tutorial, npc, dialogue, typewriter, onboarding, luau]

# Dependency graph
requires:
  - phase: 10-player-systems-polish/01
    provides: "PlayerSystemsService, DataService integration, PlayerTemplate with tutorialCompleted field"
provides:
  - "TutorialService with isolated 2-wave tutorial and NPC Kommandant dialogue"
  - "TutorialController with typewriter dialogue UI and tutorial HUD overlay"
  - "Kommandant NPC model with ProximityPrompt in lobby zone"
  - "5 tutorial remotes (RequestTutorial, TutorialState, TutorialDialogue, TutorialComplete, TutorialEnemySpawned)"
affects: [player-onboarding, lobby-experience]

# Tech tracking
tech-stack:
  added: []
  patterns: [tutorial-isolation-flag, typewriter-text-animation, npc-dialogue-system]

key-files:
  created:
    - src/server/Services/TutorialService.luau
    - src/client/Controllers/TutorialController.luau
  modified:
    - src/server/Services/EnvironmentService.luau
    - src/shared/Remotes/RemoteDefinitions.luau

key-decisions:
  - "Tutorial enemies use negative IDs to avoid collision with EnemyService IDs"
  - "_isTutorialEnemy flag sent with enemy data so client-side systems can differentiate"
  - "Shop interaction detected by listening on OpenShop, PurchaseWeapon, OpenRobuxShop remotes"
  - "Kommandant NPC placed near shooting range entrance in lobby for discoverability"
  - "Tutorial can be replayed even if previously completed (optional)"
  - "Typewriter effect at 30 chars/second with click-to-skip"

patterns-established:
  - "Tutorial isolation: _isTutorialEnemy flag prevents economy/achievement/checkpoint leaks"
  - "NPC dialogue system: server sends dialogue data, client renders with typewriter animation"

requirements-completed: [PLYR-01]

# Metrics
duration: 5min
completed: 2026-02-28
---

# Phase 10 Plan 04: Tutorial System Summary

**Optional 2-wave tutorial with NPC Kommandant guide, typewriter dialogue UI, and isolated enemy spawning**

## Performance

- **Duration:** 5 min
- **Started:** 2026-02-28T11:04:11Z
- **Completed:** 2026-02-28T11:09:26Z
- **Tasks:** 2
- **Files modified:** 4

## Accomplishments
- TutorialService runs isolated 2-wave tutorial with NPC Kommandant dialogue in German
- Tutorial enemies have _isTutorialEnemy flag so economy, achievements, and checkpoints skip them
- Kommandant NPC with ProximityPrompt and BillboardGui placed in lobby environment
- TutorialController shows NPC dialogue with typewriter text effect and tutorial HUD overlay
- Tutorial completion saved to player data and can be replayed

## Task Commits

Each task was committed atomically:

1. **Task 1: Create TutorialService with NPC guide and isolated tutorial waves** - `a1236fe` (feat)
2. **Task 2: Create TutorialController with NPC dialogue UI and tutorial button** - `b20f66d` (feat)

## Files Created/Modified
- `src/server/Services/TutorialService.luau` - Server tutorial service with 2-wave flow, NPC dialogue, enemy isolation
- `src/client/Controllers/TutorialController.luau` - Client dialogue UI with typewriter effect, HUD overlay, ProximityPrompt connection
- `src/server/Services/EnvironmentService.luau` - Added Kommandant NPC model in lobby zone with ProximityPrompt
- `src/shared/Remotes/RemoteDefinitions.luau` - Added 5 tutorial remotes (RequestTutorial, TutorialState, TutorialDialogue, TutorialComplete, TutorialEnemySpawned)

## Decisions Made
- Tutorial enemies use negative IDs (based on os.clock) to avoid collision with EnemyService's sequential positive IDs
- _isTutorialEnemy flag included in enemy spawn data so other services can check and skip processing
- Shop interaction detected by listening on multiple remotes (OpenShop, PurchaseWeapon, OpenRobuxShop) to cover all entry points
- Kommandant NPC positioned near the shooting range entrance in the lobby for natural discoverability
- Tutorial is replayable even for returning players (not blocked after completion)
- Typewriter effect runs at 30 characters/second with click/touch-to-skip interruption

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered
None

## User Setup Required
None - no external service configuration required.

## Next Phase Readiness
- Tutorial system complete and ready for integration testing
- Other Phase 10 plans (02-05) can proceed independently
- Kommandant NPC character established as recurring guide motif

## Self-Check: PASSED

- All created files exist on disk
- All commit hashes verified in git log
- Verification criteria met for both tasks

---
*Phase: 10-player-systems-polish*
*Completed: 2026-02-28*
