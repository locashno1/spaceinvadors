---
phase: 10-player-systems-polish
plan: 01
subsystem: server-services
tags: [daily-rewards, promo-codes, achievements, leaderboard, ordered-datastore, badge-service, wave-checkpoints, settings]

# Dependency graph
requires:
  - phase: 01-foundation-infrastructure
    provides: "DataService, RemoteService, GameConfig, PlayerTemplate, Validators"
  - phase: 07-economy-progression
    provides: "EconomyService AwardDollars/AwardStars sole currency gateway"
provides:
  - "PlayerSystemsService: daily rewards, promo codes, achievements, checkpoints, settings persistence"
  - "LeaderboardService: 3 OrderedDataStore global rankings with 60s cache"
  - "WaveService.RestartGame: game reset from GameOver state"
  - "GameConfig Phase 10 sections: DAILY_REWARDS, PROMO_CODES, TUTORIAL, LEADERBOARD, SETTINGS"
  - "13 Phase 10 remote definitions"
  - "4 new validators: isLeaderboardCategory, isSettingsKey, isSettingsValue, isPromoCode"
affects: [10-02, 10-03, 10-04, 10-05]

# Tech tracking
tech-stack:
  added: [OrderedDataStore, BadgeService]
  patterns: [UTC-date-comparison, modulo-wrap-cycle, task-spawn-pcall-badge, cache-refresh-loop]

key-files:
  created:
    - src/server/Services/PlayerSystemsService.luau
    - src/server/Services/LeaderboardService.luau
  modified:
    - src/shared/Config/GameConfig.luau
    - src/shared/Remotes/RemoteDefinitions.luau
    - src/shared/Validation/Validators.luau
    - src/shared/Data/PlayerTemplate.luau
    - src/server/Services/WaveService.luau

key-decisions:
  - "UTC date comparison via os.date('!%Y-%m-%d') for daily reward clock manipulation prevention"
  - "Promo codes stored in GameConfig for v1 simplicity (not external API)"
  - "Badge awarding always task.spawn + pcall to prevent blocking game loop"
  - "Leaderboard uses SetAsync (not UpdateAsync) since only called on game over"
  - "Settings handler clamps values to per-key ranges from GameConfig.SETTINGS"
  - "GameOverData fired from PlayerSystemsService via OnGameOver signal (not WaveService directly)"

patterns-established:
  - "UTC date string comparison pattern for time-gated features"
  - "Modulo wrap pattern: (day % CYCLE) + 1 for non-punitive cycling"
  - "OrderedDataStore cache-refresh-loop with task.spawn infinite loop"
  - "Badge batch check on player join via CheckUserBadgesAsync"

requirements-completed: [PLYR-02, PLYR-04, PLYR-05, PLYR-06, PLYR-07, PLYR-08]

# Metrics
duration: 6min
completed: 2026-02-28
---

# Phase 10 Plan 01: Server Player Systems Summary

**PlayerSystemsService (daily rewards, promo codes, achievements, checkpoints, settings) and LeaderboardService (3 OrderedDataStore global rankings with 60s cache) with WaveService restart integration**

## Performance

- **Duration:** 6 min
- **Started:** 2026-02-28T10:53:43Z
- **Completed:** 2026-02-28T10:59:52Z
- **Tasks:** 2
- **Files modified:** 7

## Accomplishments
- Created PlayerSystemsService as central hub for all Phase 10 player systems (daily rewards, promo codes, achievements, wave checkpoints, settings persistence)
- Created LeaderboardService with 3 OrderedDataStore categories, 60s cached reads, and player name resolution
- Added WaveService.RestartGame() for clean game-over-to-wave-1 reset flow
- Added all Phase 10 config constants (DAILY_REWARDS, PROMO_CODES, TUTORIAL, LEADERBOARD, SETTINGS)
- Added 13 Phase 10 remote definitions and 4 validators

## Task Commits

Each task was committed atomically:

1. **Task 1: Add Phase 10 constants, remote definitions, and validators** - `1466a92` (feat)
2. **Task 2: Create PlayerSystemsService and LeaderboardService with WaveService/EconomyService integration** - `fb75c28` (feat)

## Files Created/Modified
- `src/server/Services/PlayerSystemsService.luau` - Central hub: daily rewards (UTC date cycle), promo codes (normalize+expiry), achievements (stat threshold + BadgeService), wave checkpoints, settings persistence
- `src/server/Services/LeaderboardService.luau` - 3 OrderedDataStore leaderboards (HighestWave, TotalKills, BestRoundScore) with periodic cache refresh and player name resolution
- `src/shared/Config/GameConfig.luau` - Added DAILY_REWARDS (7 entries), PROMO_CODES (3 codes), TUTORIAL, LEADERBOARD, SETTINGS sections
- `src/shared/Remotes/RemoteDefinitions.luau` - Added 13 Phase 10 remotes (ClaimDailyReward, DailyRewardResult, DailyRewardStatus, RedeemCode, RedeemCodeResult, AchievementUnlocked, RequestLeaderboard, LeaderboardData, UpdateSettings, GameOverData, RequestRestart, RequestReturnToLobby, CheckpointUpdate)
- `src/shared/Validation/Validators.luau` - Added isLeaderboardCategory, isSettingsKey, isSettingsValue, isPromoCode validators
- `src/shared/Data/PlayerTemplate.luau` - Added sfxVolume field to settings schema
- `src/server/Services/WaveService.luau` - Added RestartGame() method, resolved Phase 10 service references, updated GameOver state

## Decisions Made
- UTC date comparison via `os.date("!%Y-%m-%d")` for daily reward clock manipulation prevention -- client cannot fake server UTC time
- Promo codes stored in GameConfig for v1 simplicity (can move to external API in v2)
- Badge awarding always wrapped in `task.spawn(function() pcall(...) end)` to prevent blocking
- Leaderboard uses `SetAsync` (not `UpdateAsync`) since only called on game over -- simpler and sufficient
- Settings handler clamps values to per-key ranges from GameConfig.SETTINGS instead of rejecting
- GameOverData fired from PlayerSystemsService via OnGameOver signal -- keeps WaveService focused on state machine

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing Critical] Added sfxVolume to PlayerTemplate settings schema**
- **Found during:** Task 1
- **Issue:** Plan references sfxVolume as a settings key but PlayerTemplate.settings only had 4 fields (graphicsQuality, audioVolume, musicVolume, controlSensitivity)
- **Fix:** Added sfxVolume: number (0-100) to PlayerTemplate type and DEFAULT_DATA (default 90)
- **Files modified:** src/shared/Data/PlayerTemplate.luau
- **Verification:** Settings key validator includes sfxVolume, PlayerTemplate has matching field
- **Committed in:** 1466a92 (Task 1 commit)

---

**Total deviations:** 1 auto-fixed (1 missing critical)
**Impact on plan:** Essential for sfxVolume settings persistence. No scope creep.

## Issues Encountered
None

## User Setup Required
None - no external service configuration required.

## Next Phase Readiness
- All server-side Phase 10 logic is operational and registered via RemoteService
- Plans 02-05 can connect client UI controllers to these server handlers
- Daily reward, promo code, achievement, checkpoint, leaderboard, and settings flows are ready for client integration

## Self-Check: PASSED

All 8 files verified present. Both task commits (1466a92, fb75c28) verified in git log.

---
*Phase: 10-player-systems-polish*
*Completed: 2026-02-28*
