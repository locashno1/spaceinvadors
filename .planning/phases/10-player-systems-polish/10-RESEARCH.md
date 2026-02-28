# Phase 10: Player Systems & Polish - Research

**Researched:** 2026-02-28
**Domain:** Roblox player retention systems, tutorial flow, data persistence, settings UI
**Confidence:** HIGH

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- Tutorial is **optional** -- accessible via a "Tutorial starten" button in the lobby (not forced on first login)
- Presentation via a **recurring NPC guide** character (e.g., Commander/Kommandant) who speaks to the player
- The NPC guide is a **recurring character** that also appears later to explain new mechanics (shop, daily rewards, etc.)
- **Fixed two-wave structure:** Wave 1 (Movement + Shooting), Wave 2 (Shop tutorial)
- Tutorial waves are separate from the regular wave progression
- **Game Over screen shows:** Round statistics (kills, waves survived, credits earned), comparison with personal highscore ("Neuer Rekord!" or "Noch X Wellen bis zum Rekord"), whether player kept items/currencies
- **Post-Game-Over options:** Both buttons -- "Nochmal" (restart from Wave 1) AND "Zurueck zur Lobby"
- Game Over always restarts from Wave 1, but all currencies, weapons, and items are retained
- **Daily reward popup:** Appears **automatically on login** (when player joins the server)
- **7-day non-punitive cycle:** No penalty for missed days, cycle resets after day 7
- **Highscores:** Global **leaderboard** visible in the lobby
- **Leaderboard categories:** Multiple tabs -- highest wave, most kills, best single round, etc.
- Leaderboard uses Roblox OrderedDataStore for persistence
- **Settings menu:** Graphics quality, audio volume, and control sensitivity options (as specified in PLYR-04)

### Claude's Discretion
- Checkpoint resume flow (lobby choice vs auto-resume)
- Daily reward UI layout style
- Daily reward amounts and reward types (aligned with economy)
- Promo code entry point location
- Achievement categories and tiers
- Whether to include in-game achievement panel beyond Roblox badges
- Game Over "items retained" display prominence
- Settings menu layout and control ranges
- NPC guide visual design and dialogue tone

### Deferred Ideas (OUT OF SCOPE)
None -- discussion stayed within phase scope
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|-----------------|
| PLYR-01 | Tutorial waves (1-2 guided waves) teaching movement, shooting, and shop for new players | Tutorial system pattern with NPC guide dialogue, tutorial WaveService integration, enemy spawning in tutorial context |
| PLYR-02 | Wave checkpoint system -- player can resume from last boss wave beaten (wave 10, 20, etc.) | PlayerTemplate already has `highestCheckpointWave` field; GameConfig has `CHECKPOINT_INTERVAL = 10`; lobby UI or auto-resume flow needed |
| PLYR-03 | Game Over restarts from Wave 1 -- player keeps all earned currencies, weapons, and items | Game Over state already exists in WaveService as terminal; need Game Over UI screen, server-side restart logic, currencies already persist via ProfileStore |
| PLYR-04 | Settings menu with graphics quality, audio volume, control sensitivity options | PlayerTemplate has `settings` table; Validators already have settings validators; AudioService has SoundGroup hierarchy for volume; UserSettings/SavedQualityLevel for graphics |
| PLYR-05 | Daily login rewards on 7-day non-punitive cycle (no penalty for missed days) | PlayerTemplate has `dailyRewardDay` + `lastClaimDate`; GameConfig has `DAILY_REWARD_CYCLE = 7`; os.time() server-side for date comparison; EconomyService for currency awards |
| PLYR-06 | Promo codes system redeemable for currencies and items | PlayerTemplate has `redeemedCodes` array; server-side code table validation; EconomyService for currency grants |
| PLYR-07 | Achievement/badge system using Roblox BadgeService (kill milestones, wave milestones, etc.) | PlayerTemplate has 12 pre-defined achievements; GameConfig has `ACHIEVEMENT_THRESHOLDS`; BadgeService:AwardBadgeAsync API; in-game tracking via stats |
| PLYR-08 | Persistent highscore tracking per player | PlayerTemplate has `stats.highestWave`; OrderedDataStore for global leaderboard; GameConfig has `HIGHSCORE` scoring formula |
</phase_requirements>

## Summary

Phase 10 implements eight player-facing systems that span the full game lifecycle: tutorial onboarding, wave checkpoints, Game Over flow, settings, daily rewards, promo codes, achievements, and leaderboards. The critical finding is that **the data schema is already fully prepared** -- PlayerTemplate.luau defines all required fields (settings, achievements, dailyRewardDay, lastClaimDate, redeemedCodes, highestCheckpointWave, stats) with sensible defaults, and GameConfig.luau already has ACHIEVEMENT_THRESHOLDS, DAILY_REWARD_CYCLE, CHECKPOINT_INTERVAL, and HIGHSCORE scoring constants.

The architecture splits cleanly into server-side services (PlayerSystemsService for achievements/daily rewards/promo codes/checkpoints, LeaderboardService for OrderedDataStore management, TutorialService for tutorial wave flow) and client-side controllers (SettingsController, GameOverController, DailyRewardController, TutorialController, LeaderboardController). The existing RemoteService pattern (RegisterHandler + FireClient/FireAllClients) and Loader bootstrap pattern (OnInit/OnStart) provide the established integration approach.

**Primary recommendation:** Create a PlayerSystemsService as the central server-side hub for daily rewards, promo codes, achievements, and checkpoint tracking. Keep the leaderboard in a separate LeaderboardService due to its distinct OrderedDataStore dependency. Use the existing EconomyService as the sole currency gateway for daily reward and promo code payouts. The tutorial system should be a lightweight TutorialService that coordinates with WaveService/EnemyService for isolated tutorial waves.

## Standard Stack

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| ProfileStore | (already integrated) | Player data persistence for all Phase 10 fields | Already sole DataStore gateway via DataService; all new fields use existing UpdateData pattern |
| BadgeService | Roblox built-in | Achievement badge awards | Official API; rate limit 50+35*users/min; server-side only; yields |
| OrderedDataStore | Roblox built-in | Global leaderboard ranking | Standard Roblox pattern for sorted numeric leaderboards; GetSortedAsync with pagination |
| SoundGroup hierarchy | (already integrated) | Audio volume settings | AudioService already creates Master > Music/Ambient/SFX groups; settings adjust group volumes |
| t library | (already integrated) | Settings value validation | Validators.luau already has isGraphicsQuality, isAudioVolume, isControlSensitivity |
| Net (RbxUtil) | (already integrated) | RemoteEvent access | Used by all existing controllers for client-server communication |
| Signal (RbxUtil) | (already integrated) | Inter-service events | Used by WaveService, CombatService, DataService for signal-based communication |
| Trove (RbxUtil) | (already integrated) | Connection cleanup | Used in WaveService and other services for per-feature lifecycle management |

### Supporting
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| TweenService | Roblox built-in | UI animations (settings sliders, daily reward popups, leaderboard transitions) | All client-side UI polish |
| UserInputService | Roblox built-in | Touch detection for mobile-friendly settings controls | Already used in HUDController for mobile detection |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| OrderedDataStore for leaderboard | ProfileStore stats only (no global ranking) | OrderedDataStore is required for sorted global ranking; ProfileStore only stores per-player data |
| BadgeService only | BadgeService + in-game achievement panel | In-game panel gives richer feedback without leaving the game; recommended to include both |
| Server-side promo code table | External API for promo code management | Server-side table is simpler and sufficient for v1; external API is v2 concern |

## Architecture Patterns

### Recommended Project Structure
```
src/
  server/Services/
    PlayerSystemsService.luau   # Daily rewards, promo codes, achievements, checkpoints
    LeaderboardService.luau     # OrderedDataStore leaderboard management
    TutorialService.luau        # Tutorial wave coordination
  client/Controllers/
    SettingsController.luau     # Settings menu UI + application
    GameOverController.luau     # Game Over screen UI + restart/lobby flow
    DailyRewardController.luau  # Daily reward popup UI
    TutorialController.luau     # Tutorial NPC dialogue UI + client guidance
    LeaderboardController.luau  # Leaderboard display UI in lobby
  shared/Config/
    GameConfig.luau             # Add DAILY_REWARDS table, PROMO_CODES table, TUTORIAL config
  shared/Remotes/
    RemoteDefinitions.luau      # Add Phase 10 remotes (uncomment UpdateSettings, add new ones)
```

### Pattern 1: Server-Side Date Comparison for Daily Rewards
**What:** Use os.time() on server to generate UTC date string, compare with `lastClaimDate` in player data.
**When to use:** Daily reward claim validation.
**Example:**
```luau
-- Server-side date string generation (UTC, tamper-proof)
local function getTodayUTC(): string
    return os.date("!%Y-%m-%d", os.time())
end

local function canClaimDaily(data): boolean
    local today = getTodayUTC()
    if data.lastClaimDate == today then
        return false -- Already claimed today
    end
    return true
end

local function claimDailyReward(player, data)
    local today = getTodayUTC()
    local nextDay = data.dailyRewardDay + 1
    if nextDay > GameConfig.DAILY_REWARD_CYCLE then
        nextDay = 1 -- Reset cycle
    end
    data.dailyRewardDay = nextDay
    data.lastClaimDate = today
    -- Award reward for day `nextDay` via EconomyService
end
```

### Pattern 2: Achievement Progress Tracking via Existing Stats
**What:** Piggyback on existing `data.stats` fields (totalKills, highestWave, bossesDefeated, etc.) that are already tracked by WeaponService and EconomyService. Check achievement thresholds on stat update.
**When to use:** Achievement unlock detection.
**Example:**
```luau
-- Called after each kill, wave completion, purchase, etc.
local function checkAchievements(player, data)
    local thresholds = GameConfig.ACHIEVEMENT_THRESHOLDS

    -- Kill milestones
    if data.stats.totalKills >= 1 then
        tryUnlock(player, data, "FIRST_KILL", data.stats.totalKills, 1)
    end
    if data.stats.totalKills >= thresholds.KILL_100 then
        tryUnlock(player, data, "KILL_100", data.stats.totalKills, thresholds.KILL_100)
    end
    -- ... etc for each achievement
end

local function tryUnlock(player, data, achievementId, currentProgress, threshold)
    local entry = data.achievements[achievementId]
    if not entry or entry.unlocked then return end

    entry.progress = currentProgress
    if currentProgress >= threshold then
        entry.unlocked = true
        entry.unlockedAt = os.time()
        -- Award Roblox badge via BadgeService:AwardBadgeAsync
        -- Notify client with achievement popup
    end
end
```

### Pattern 3: OrderedDataStore Leaderboard with Server-Side Caching
**What:** Cache leaderboard data in a server-side table, refresh every 60 seconds. Client requests cached data rather than hitting DataStore directly.
**When to use:** Leaderboard display to prevent DataStore rate limiting.
**Example:**
```luau
-- Server-side (LeaderboardService)
local DSS = game:GetService("DataStoreService")
local waveStore = DSS:GetOrderedDataStore("Leaderboard_HighestWave")
local killStore = DSS:GetOrderedDataStore("Leaderboard_TotalKills")

local _cachedBoards = {}
local CACHE_INTERVAL = 60 -- seconds

local function refreshLeaderboard(storeName, store, count)
    local ok, pages = pcall(function()
        return store:GetSortedAsync(false, count) -- descending, top N
    end)
    if ok and pages then
        local data = pages:GetCurrentPage()
        _cachedBoards[storeName] = data
    end
end

-- Update player score on game over or wave completion
local function updateScore(store, userId, score)
    pcall(function()
        store:SetAsync(tostring(userId), score)
    end)
end
```

### Pattern 4: Tutorial as Isolated Wave Sequence
**What:** TutorialService runs a separate mini-wave-loop independent of WaveService. It spawns a handful of easy enemies for practice, uses the NPC guide for dialogue boxes, and transitions back to lobby when complete.
**When to use:** Tutorial flow that does not interfere with the real game loop.
**Example:**
```luau
-- TutorialService coordinates with EnemyService for spawning
-- but does NOT use WaveService state machine
function TutorialService:StartTutorial(player)
    self._activeTutorials[player.UserId] = true
    -- Teleport player to tutorial area or use lobby space
    -- Wave 1: Spawn 3 Scouts, NPC explains movement + shooting
    -- Wave 2: NPC guides player to shop, explains purchasing
    -- On completion: mark tutorial done in player data, return to lobby
end
```

### Pattern 5: Game Over Screen with Server-Coordinated Restart
**What:** Client shows Game Over overlay UI with stats, buttons. "Nochmal" button fires remote to server, server resets WaveService/CombatService/EnemyService state and transitions back to Countdown. "Zurueck zur Lobby" teleports back.
**When to use:** Game Over -> restart or lobby return flow.
**Example:**
```luau
-- Server-side restart handler (new service or extension of WaveService)
function handleRestart()
    -- Reset base HP
    CombatService:ResetBase()
    -- Clear all enemies
    EnemyService:ClearAllEnemies()
    -- Reset wave counter
    WaveService._currentWave = 0
    WaveService._state = "Idle"
    -- Respawn all players
    for _, player in Players:GetPlayers() do
        player:LoadCharacter()
    end
    -- Start game loop again
    WaveService:StartGame()
end
```

### Pattern 6: Settings Applied Client-Side with Server Persistence
**What:** Settings (graphics, audio, sensitivity) are applied immediately on the client for responsiveness. The updated values are sent to the server via UpdateSettings remote for DataService persistence. On next login, server sends saved settings to client.
**When to use:** Settings that affect client-side experience but need to persist.
**Example:**
```luau
-- Client-side application (SettingsController)
local function applyGraphicsQuality(level: number)
    -- Roblox built-in quality level
    settings().Rendering.QualityLevel = Enum.QualityLevel["Level" .. string.format("%02d", level)]
end

local function applyAudioVolume(volume: number)
    -- Adjust SoundService descendant SoundGroups
    local masterGroup = SoundService:FindFirstChild("Master")
    if masterGroup and masterGroup:IsA("SoundGroup") then
        masterGroup.Volume = volume / 100
    end
end

local function applySensitivity(level: number)
    -- Adjust UserInputService.MouseDeltaSensitivity
    UserInputService.MouseDeltaSensitivity = level * 0.2 -- 0.2 to 2.0 range
end
```

### Anti-Patterns to Avoid
- **Client-side time for daily rewards:** NEVER use client os.time() for daily reward date checks; always server-side to prevent clock manipulation
- **Direct DataStore calls from controllers:** NEVER bypass DataService; all data mutations go through DataService:UpdateData
- **Blocking BadgeService calls in hot paths:** BadgeService:AwardBadgeAsync yields; wrap in task.spawn and pcall to avoid blocking game loops
- **OrderedDataStore on every kill:** Batch leaderboard updates on game over, not per-kill; OrderedDataStore has rate limits
- **Hardcoded promo codes in client:** Promo code validation MUST be server-side; client only sends the code string
- **Modifying WaveService state directly from controllers:** Use remotes and server services; never allow client to set _currentWave

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Badge system | Custom badge tracking only | BadgeService + in-game tracking | BadgeService gives official Roblox badges visible on profile; in-game panel supplements for richer UX |
| Leaderboard ranking | Custom sort algorithm on ProfileStore | OrderedDataStore.GetSortedAsync | Built-in sorted retrieval with pagination; handles large player populations |
| Date calculation | Manual epoch math for day boundaries | os.date("!%Y-%m-%d", os.time()) | UTC date string comparison is simpler and timezone-safe |
| Volume control | Per-sound volume adjustment | SoundGroup.Volume hierarchy | Already built in AudioService; Master > Music/Ambient/SFX groups handle cascading volume |
| Session stat tracking | New tracking system | Existing WeaponService._sessionStats + DataService stats | Stats are already tracked per-kill, per-wave; achievements piggyback on existing data |

**Key insight:** Most of Phase 10's data infrastructure was forward-planned in Phase 1. The PlayerTemplate, GameConfig thresholds, and Validators are all pre-built. The work is primarily in creating services/controllers that connect these existing pieces.

## Common Pitfalls

### Pitfall 1: os.time() Client vs Server for Daily Rewards
**What goes wrong:** Using client-side os.time() for daily reward date checks allows players to manipulate their system clock to claim rewards multiple times per day.
**Why it happens:** Developers forget that os.time() returns the machine's local time, which the client controls.
**How to avoid:** All daily reward logic (claim validation, date comparison, reward granting) runs server-side only. Client only displays UI and fires a "ClaimDailyReward" remote.
**Warning signs:** Daily reward claim logic in a LocalScript or Controller that references os.time().

### Pitfall 2: BadgeService Rate Limiting
**What goes wrong:** Mass-awarding badges on game over (e.g., checking all 12 achievements at once for 8 players) can hit the 50+35*N per minute rate limit, causing silent failures.
**Why it happens:** BadgeService:AwardBadgeAsync yields and is rate-limited. Batch checking after wave completion for 8 players = 96 potential calls.
**How to avoid:** Check achievements incrementally (on each kill, on each wave end) rather than all at once. Use pcall and task.spawn for non-blocking calls. Skip AwardBadgeAsync if the in-game achievement entry already shows unlocked (local dedup before API call). Use CheckUserBadgesAsync for batch ownership checks on join.
**Warning signs:** Multiple AwardBadgeAsync calls in a tight loop without pcall.

### Pitfall 3: OrderedDataStore Rate Limits
**What goes wrong:** Updating leaderboard scores too frequently hits DataStore rate limits (60 + 10*players per minute for SetAsync).
**Why it happens:** Developers update scores on every kill or wave rather than batching.
**How to avoid:** Update leaderboard scores only on game over (once per game session). Cache leaderboard reads server-side and refresh every 60 seconds. Use pcall for all DataStore operations.
**Warning signs:** OrderedDataStore:SetAsync calls inside kill handlers or wave-end handlers.

### Pitfall 4: Game Over Restart State Leaks
**What goes wrong:** After restart ("Nochmal"), leftover state from the previous game session causes bugs: enemies still alive, base HP not reset, wave counter wrong, dead players not respawned.
**Why it happens:** Not resetting ALL game state across all services before starting a new game.
**How to avoid:** Create a comprehensive reset function that cleans up: CombatService (base HP, dead players), EnemyService (clear all enemies), WaveService (state to Idle, wave to 0), BossService (clear boss). Then call WaveService:StartGame().
**Warning signs:** Testing "Nochmal" and seeing enemies from previous round or wrong wave number.

### Pitfall 5: Tutorial Interfering with Main Game Loop
**What goes wrong:** Tutorial spawns enemies via the regular WaveService, which then triggers wave completion logic, achievement tracking, and economy awards during what should be a sandboxed tutorial.
**Why it happens:** Reusing the production wave system for tutorial without isolation.
**How to avoid:** Tutorial uses its own spawning logic (direct EnemyService:SpawnEnemy calls with tutorial-specific settings). Do NOT trigger WaveService state transitions during tutorial. Do NOT award economy credits during tutorial kills.
**Warning signs:** Players earning dollars/stars during tutorial, or tutorial completion triggering wave checkpoints.

### Pitfall 6: Daily Reward Cycle Reset Logic
**What goes wrong:** Off-by-one errors in the 7-day cycle cause day 8 rewards, skipped days granting wrong day's reward, or the cycle never resetting.
**Why it happens:** Confusion between 0-indexed and 1-indexed cycle, or not handling the first-ever claim (dailyRewardDay = 0).
**How to avoid:** First claim: if dailyRewardDay == 0, set to 1. Subsequent claims: increment and wrap with modulo. Day 7 wraps back to day 1. Test all 7 days plus the wraparound explicitly.
**Warning signs:** dailyRewardDay values outside 1-7 range in production data.

### Pitfall 7: Promo Code Case Sensitivity and Whitespace
**What goes wrong:** Players type "STARS100" but the code is stored as "stars100", or they paste " STARS100 " with leading/trailing spaces.
**Why it happens:** No input normalization before comparison.
**How to avoid:** Normalize all promo code input: string.upper(string.gsub(code, "%s+", "")) before looking up in the code table. Store all codes uppercase.
**Warning signs:** Support tickets about "code doesn't work" when the code is valid.

### Pitfall 8: Checkpoint Resume with Game Modes
**What goes wrong:** Player earned a checkpoint on Normal mode wave 10, but tries to resume on Hard mode or Endlos mode, getting an unfair advantage or broken difficulty.
**Why it happens:** Checkpoint stored without game mode context.
**How to avoid:** For v1, keep it simple: checkpoints apply regardless of mode (the player earned them). The checkpoint only skips early waves; difficulty still scales from the checkpoint wave. This is an acceptable tradeoff for v1.
**Warning signs:** Players complaining about difficulty mismatch on checkpoint resume.

## Code Examples

### Daily Reward Server-Side Claim Flow
```luau
-- In PlayerSystemsService
local DAILY_REWARDS = {
    { dollars = 25, stars = 0 },    -- Day 1
    { dollars = 50, stars = 0 },    -- Day 2
    { dollars = 0, stars = 5 },     -- Day 3
    { dollars = 75, stars = 0 },    -- Day 4
    { dollars = 0, stars = 10 },    -- Day 5
    { dollars = 100, stars = 5 },   -- Day 6
    { dollars = 150, stars = 15 },  -- Day 7 (jackpot)
}

function PlayerSystemsService:ClaimDailyReward(player)
    local data = DataService:GetData(player)
    if not data then return false, "No data" end

    local today = os.date("!%Y-%m-%d", os.time())
    if data.lastClaimDate == today then
        return false, "Already claimed today"
    end

    -- Advance day in cycle
    local nextDay = (data.dailyRewardDay % GameConfig.DAILY_REWARD_CYCLE) + 1
    local reward = DAILY_REWARDS[nextDay]

    -- Update data
    DataService:UpdateData(player, function(d)
        d.dailyRewardDay = nextDay
        d.lastClaimDate = today
    end)

    -- Award via EconomyService (sole currency gateway)
    if reward.dollars > 0 then
        EconomyService:AwardDollars(player, reward.dollars, "DailyReward")
    end
    if reward.stars > 0 then
        EconomyService:AwardStars(player, reward.stars, "DailyReward")
    end

    return true, nextDay, reward
end
```

### Promo Code Server-Side Validation
```luau
-- Promo code table (server-side only, never sent to client)
local PROMO_CODES = {
    LAUNCH2026 = { dollars = 100, stars = 10, expires = "2026-06-01" },
    GALACTIC = { dollars = 50, stars = 5, expires = "2026-12-31" },
}

function PlayerSystemsService:RedeemCode(player, rawCode)
    -- Normalize input
    local code = string.upper(string.gsub(rawCode, "%s+", ""))

    -- Check code exists
    local codeData = PROMO_CODES[code]
    if not codeData then
        return false, "Invalid code"
    end

    -- Check expiry
    local today = os.date("!%Y-%m-%d", os.time())
    if codeData.expires and today > codeData.expires then
        return false, "Code expired"
    end

    -- Check already redeemed
    local data = DataService:GetData(player)
    if not data then return false, "No data" end

    for _, redeemed in data.redeemedCodes do
        if redeemed == code then
            return false, "Already redeemed"
        end
    end

    -- Redeem
    DataService:UpdateData(player, function(d)
        table.insert(d.redeemedCodes, code)
    end)

    if codeData.dollars and codeData.dollars > 0 then
        EconomyService:AwardDollars(player, codeData.dollars, "PromoCode")
    end
    if codeData.stars and codeData.stars > 0 then
        EconomyService:AwardStars(player, codeData.stars, "PromoCode")
    end

    return true, codeData
end
```

### Checkpoint Update on Boss Wave Completion
```luau
-- Listen to WaveService.OnWaveEnded
WaveService.OnWaveEnded:Connect(function(waveNumber)
    if waveNumber % GameConfig.CHECKPOINT_INTERVAL == 0 then
        -- Boss wave completed: update checkpoint for all surviving players
        for _, player in Players:GetPlayers() do
            local data = DataService:GetData(player)
            if data and waveNumber > data.highestCheckpointWave then
                DataService:UpdateData(player, function(d)
                    d.highestCheckpointWave = waveNumber
                end)
            end
        end
    end
end)
```

### Settings Application (Client-Side)
```luau
-- SettingsController applies settings locally for immediate feedback
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

function SettingsController:ApplySettings(settingKey, value)
    if settingKey == "graphicsQuality" then
        -- Roblox rendering quality (1-10 maps to Enum.QualityLevel)
        local renderSettings = settings().Rendering
        renderSettings.QualityLevel = value
    elseif settingKey == "audioVolume" then
        -- Adjust Master SoundGroup volume (0-100 -> 0.0-1.0)
        local masterGroup = SoundService:FindFirstChild("Master")
        if masterGroup and masterGroup:IsA("SoundGroup") then
            masterGroup.Volume = value / 100
        end
    elseif settingKey == "musicVolume" then
        -- Adjust Music SoundGroup volume
        local masterGroup = SoundService:FindFirstChild("Master")
        local musicGroup = masterGroup and masterGroup:FindFirstChild("Music")
        if musicGroup and musicGroup:IsA("SoundGroup") then
            musicGroup.Volume = value / 100
        end
    elseif settingKey == "controlSensitivity" then
        -- Adjust mouse sensitivity (1-10 -> 0.2-2.0)
        UserInputService.MouseDeltaSensitivity = value * 0.2
    end

    -- Persist to server
    Net:RemoteEvent("UpdateSettings"):FireServer(settingKey, value)
end
```

### OrderedDataStore Leaderboard Read
```luau
-- LeaderboardService cached read pattern
local DSS = game:GetService("DataStoreService")

local BOARDS = {
    HighestWave = DSS:GetOrderedDataStore("LB_HighestWave"),
    TotalKills = DSS:GetOrderedDataStore("LB_TotalKills"),
    BestRoundScore = DSS:GetOrderedDataStore("LB_BestRoundScore"),
}

local _cache = {}
local TOP_COUNT = 50

function LeaderboardService:RefreshAll()
    for name, store in BOARDS do
        local ok, pages = pcall(function()
            return store:GetSortedAsync(false, TOP_COUNT) -- descending
        end)
        if ok and pages then
            local entries = pages:GetCurrentPage()
            _cache[name] = entries -- { { key = "userId", value = score }, ... }
        end
    end
end

function LeaderboardService:GetCachedBoard(boardName)
    return _cache[boardName] or {}
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| tick() for timestamps | os.time() for persistent, os.clock() for relative | Roblox 2022+ | tick() deprecated; os.time() is server UTC, os.clock() for in-session timing |
| Humanoid.Died + wait() for respawn | task.delay with manual LoadCharacter | Roblox 2023+ | Per-player respawn timing (VIP 3s vs normal 5s) already implemented |
| DataStoreService raw | ProfileStore with session locking | 2023+ | Already using ProfileStore; Phase 10 continues the pattern |
| Single leaderboard stat | Multiple OrderedDataStores per category | Standard | One OrderedDataStore per ranking category (wave, kills, score) |
| CheckUserBadgesAsync (new) | Batch badge ownership check | 2025-2026 | New API accepts array of up to 10 badge IDs; more efficient than individual UserHasBadgeAsync calls |

**Deprecated/outdated:**
- tick(): Deprecated in favor of os.time() and os.clock()
- BadgeService:IsDisabled(): Deprecated; use GetBadgeInfoAsync().IsEnabled
- BadgeService:IsLegal(): Deprecated; always returns true

## Open Questions

1. **Badge IDs**
   - What we know: BadgeService requires numeric badge IDs created in the Roblox Creator Dashboard
   - What's unclear: The actual badge IDs (must be created manually in the dashboard before code references them)
   - Recommendation: Use placeholder ID 0 pattern (same as existing asset IDs in GameConfig). Add a BADGE_IDS table to GameConfig with placeholder 0 values. Guard AwardBadgeAsync calls with `if badgeId ~= 0` checks.

2. **Tutorial Area Location**
   - What we know: Tutorial must be separate from main game; NPC guide presents dialogue
   - What's unclear: Whether tutorial runs in the lobby server or a separate reserved server
   - Recommendation: Run tutorial in the lobby server itself using a fenced-off area or the existing spawn zone. No teleport needed. This avoids ProfileStore session lock complexity and keeps it simple.

3. **Checkpoint Resume UX**
   - What we know: Player has highestCheckpointWave stored; decision is Claude's discretion
   - What's unclear: Best UX for presenting checkpoint choice
   - Recommendation: Auto-resume approach: when game starts on a game server, if any player has a checkpoint > 0, show a brief "Resume from Wave X?" vote. If all agree, start from checkpoint. Otherwise start from Wave 1. Simpler alternative: lobby shows a "Start from Wave X" dropdown next to mode selection.

4. **Leaderboard Player Name Resolution**
   - What we know: OrderedDataStore keys are UserIds (numbers stored as strings)
   - What's unclear: How to display player names alongside scores
   - Recommendation: Use Players:GetNameFromUserIdAsync(userId) with pcall and caching. Store results in a name cache table. This is the standard Roblox pattern.

## Sources

### Primary (HIGH confidence)
- PlayerTemplate.luau -- Forward-planned schema with all Phase 10 fields
- GameConfig.luau -- Pre-configured achievement thresholds, checkpoint interval, daily reward cycle, highscore formula
- Validators.luau -- Pre-built settings validators (isGraphicsQuality, isAudioVolume, isControlSensitivity)
- RemoteDefinitions.luau -- Phase 10 UpdateSettings remote placeholder (commented, ready to uncomment)
- DataService.luau -- UpdateData/GetData pattern for all data mutations
- EconomyService.luau -- AwardDollars/AwardStars as sole currency gateway
- WaveService.luau -- Game state machine with GameOver terminal state and OnWaveEnded signal
- CombatService.luau -- ResetBase method and dead player tracking
- AudioService.luau -- SoundGroup hierarchy (Master > Music/Ambient/SFX) for volume control
- [BadgeService API](https://create.roblox.com/docs/reference/engine/classes/BadgeService) -- AwardBadgeAsync, CheckUserBadgesAsync, rate limits
- [OrderedDataStore API](https://create.roblox.com/docs/reference/engine/classes/OrderedDataStore) -- GetSortedAsync with pagination

### Secondary (MEDIUM confidence)
- [Roblox DevForum - Daily Reward System](https://devforum.roblox.com/t/daily-reward-system/1166179) -- os.time() server-side date pattern
- [Roblox DevForum - Redeem Code System](https://devforum.roblox.com/t/redeem-code-system/1342240) -- Server-side code validation pattern
- [Roblox DevForum - OrderedDataStore Leaderboard](https://devforum.roblox.com/t/making-a-leaderboard-with-ordereddatastore/742339) -- Caching and pagination patterns

### Tertiary (LOW confidence)
- Graphics quality via `settings().Rendering.QualityLevel` -- confirmed property exists but exact enum mapping needs testing in Studio
- `UserInputService.MouseDeltaSensitivity` -- confirmed writable property but exact range behavior needs testing

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH -- All core libraries already integrated; Roblox built-in APIs well-documented
- Architecture: HIGH -- Follows established project patterns (Service/Controller, Loader bootstrap, RemoteService mediation)
- Pitfalls: HIGH -- Based on concrete codebase analysis and documented Roblox API limitations
- Data schema: HIGH -- PlayerTemplate already defines all required fields with sensible defaults
- UI patterns: MEDIUM -- Client-side settings application details (exact Rendering.QualityLevel API) need Studio testing

**Research date:** 2026-02-28
**Valid until:** 2026-03-28 (stable domain; Roblox APIs change slowly)
