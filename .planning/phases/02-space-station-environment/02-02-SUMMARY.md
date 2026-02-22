---
phase: 02-space-station-environment
plan: 02
subsystem: audio
tags: [luau, soundservice, soundgroup, tweenservice, spatial-audio, crossfade, signal]

# Dependency graph
requires:
  - phase: 01-foundation-infrastructure
    plan: 01
    provides: GameConfig with AUDIO constants, Loader lifecycle pattern, Signal library
  - phase: 02-space-station-environment
    plan: 01
    provides: Station geometry (Map folder with SpawnZone, ShopZone, CombatZone, BlastDoor) for spatial sound attachment
provides:
  - AudioService with SoundGroup hierarchy (Master > Music, Ambient, SFX)
  - SetMusicState calm/combat crossfade via TweenService
  - Spatial ambient sounds (hums, beeps) attached to station geometry with InverseTapered rolloff
  - PlayWaveStartJingle/PlayWaveEndJingle for wave transitions
  - RegisterSFX/PlaySFX extensible SFX system (clone-play-destroy for overlapping)
  - SetCategoryVolume API for settings menu volume control
  - OnMusicStateChanged Signal for inter-service communication
affects: [03-core-combat-loop, 04-weapons-shooting, 06-enemy-variety-bosses, 10-player-systems-polish]

# Tech tracking
tech-stack:
  added: []
  patterns: [soundgroup-hierarchy-volume-control, tweenservice-crossfade, clone-play-destroy-sfx, spatial-audio-rolloff, placeholder-asset-guard]

key-files:
  created:
    - src/server/Services/AudioService.luau
  modified: []

key-decisions:
  - "All audio created server-side under SoundService for automatic client replication"
  - "Clone-play-destroy pattern for SFX supports overlapping sounds without pooling complexity"
  - "Graceful degradation: all sounds skip playback when SoundId is rbxassetid://0 (placeholder guard)"
  - "Spatial ambient sounds use FindFirstChild with fallback to first BasePart child for resilient attachment"
  - "Combat crossfade at 1.5s, calm crossfade at 2s for asymmetric mood transitions"

patterns-established:
  - "SoundGroup hierarchy: Master > category groups, all sounds assigned to their SoundGroup for nested volume multiplication"
  - "Placeholder asset guard: check SoundId ~= rbxassetid://0 before Play() throughout all audio code"
  - "RegisterSFX/PlaySFX extensible pattern: future phases register sounds, AudioService handles playback lifecycle"
  - "TweenService crossfade for music state transitions (not instant volume changes)"

requirements-completed: [ENV-07]

# Metrics
duration: 3min
completed: 2026-02-22
---

# Phase 2 Plan 2: Audio Service Summary

**Server-side AudioService with SoundGroup hierarchy, TweenService calm/combat music crossfade, spatial ambient sounds on station geometry, wave jingles, and extensible RegisterSFX/PlaySFX API**

## Performance

- **Duration:** 3 min
- **Started:** 2026-02-22T19:44:33Z
- **Completed:** 2026-02-22T19:47:08Z
- **Tasks:** 2
- **Files modified:** 1

## Accomplishments
- Complete SoundGroup hierarchy (Master > Music, Ambient, SFX) with configurable volumes from GameConfig, providing independent volume control for each audio category
- Dynamic calm/combat music crossfade via TweenService with asymmetric transition times (1.5s to combat, 2s back to calm)
- Spatial ambient sounds (mechanical hums, electronic beeps) attached to station geometry Parts with InverseTapered rolloff for realistic distance-based volume
- Extensible SFX system: RegisterSFX creates templates, PlaySFX uses clone-play-destroy pattern supporting overlapping sounds
- Wave jingle playback (start/end) for arcade-style wave transitions
- Volume control API (SetCategoryVolume) ready for Phase 10 settings menu
- All audio gracefully handles placeholder asset IDs (rbxassetid://0) with no errors or silent crashes

## Task Commits

Each task was committed atomically:

1. **Task 1: AudioService with SoundGroup hierarchy, ambient music, and dynamic calm/combat state switching** - `44c2531` (feat)
2. **Task 2: Wave jingle playback, SFX placeholder structure, and volume control API** - included in `44c2531` (both tasks operate on same file, implemented as single atomic unit)

## Files Created/Modified
- `src/server/Services/AudioService.luau` - Complete audio management service: SoundGroup hierarchy, calm/combat music crossfade via TweenService, spatial ambient sounds with InverseTapered rolloff, wave jingles, RegisterSFX/PlaySFX clone-play-destroy pattern, SetCategoryVolume API, OnMusicStateChanged signal

## Decisions Made
- Combined both tasks into a single commit since they operate on the same file and the AudioService is most coherent as a single atomic implementation
- Used asymmetric crossfade times: 1.5 seconds for calm-to-combat transition (faster urgency), 2 seconds for combat-to-calm (slower relaxation)
- Spatial ambient sounds use FindFirstChild with fallback logic (tries named child first, then first BasePart) for resilient attachment even if zone geometry naming varies
- Clone-play-destroy SFX pattern chosen over object pooling for simplicity; future phases can switch to pooling if performance demands it
- OnMusicStateChanged Signal exposed for inter-service communication (e.g., Phase 5 HUD can react to music state)

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered

None.

## User Setup Required

None - no external service configuration required. Audio asset IDs are currently placeholders (rbxassetid://0) in GameConfig.AUDIO. Replace with verified Roblox audio asset IDs when available.

## Next Phase Readiness
- AudioService automatically discovered by Loader pattern (matches *Service naming convention)
- Phase 3 GameManager can call AudioService:SetMusicState("combat"/"calm") for wave transitions
- Phase 3 can call AudioService:PlayWaveStartJingle()/PlayWaveEndJingle() for wave jingles
- Future phases register SFX via AudioService:RegisterSFX(name, assetId) and play via AudioService:PlaySFX(name)
- Phase 10 settings menu uses AudioService:SetCategoryVolume(category, volume) for player preferences
- Audio asset IDs need to be updated in GameConfig.AUDIO with verified Roblox audio assets when available

## Self-Check: PASSED

All 1 created file verified on disk. Task commit (44c2531) verified in git log. SUMMARY.md exists at expected path.

---
*Phase: 02-space-station-environment*
*Completed: 2026-02-22*
