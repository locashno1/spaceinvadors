# Phase 8: Multiplayer & Lobby - Research

**Researched:** 2026-02-25
**Domain:** Roblox multiplayer infrastructure (TeleportService, MemoryStoreService, co-op scaling)
**Confidence:** MEDIUM-HIGH

## Summary

Phase 8 converts the current single-server wave shooter into a lobby-based multiplayer experience supporting up to 8 co-op players with three game modes (Normal, Hard, Endlos). The core technical challenge is threefold: (1) cross-server matchmaking via MemoryStoreService to discover and merge half-full lobbies, (2) TeleportService:TeleportAsync with reserved servers to move matched groups into private game servers, and (3) dynamic difficulty scaling that adjusts enemy count and HP based on player count while never reducing when players leave.

The existing codebase is well-structured for this transition. WaveService already has a state machine (Idle -> Countdown -> Active -> Intermission -> GameOver), EnemyService uses pure data tables with no Instances, and DataService handles ProfileStore session locking. The primary architectural decision is whether to use a separate lobby Place (two-place architecture) or keep everything in a single Place with a lobby zone. The user's context specifies a physical hangar lobby room, suggesting a single-Place approach where the lobby is an area within the game server, but matchmaking still happens cross-server before players are teleported into a shared reserved game server.

**Primary recommendation:** Implement a MatchmakingService using MemoryStoreSortedMap keyed by `{mode}:{lobbyId}` with lobby metadata (player count, creation time, access code). Lobby servers poll for merge candidates. When matched, TeleportAsync with ReservedServerAccessCode moves groups into a shared game server. On the game server, a LobbyService manages the physical hangar, ready system, and countdown. WaveService gains player-count scaling multipliers. A simple bot replacement (30s timer, basic AI) handles disconnections gracefully.

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- Raumstation-Hangar als physischer Lobby-Raum (passend zum Space Station Environment aus Phase 2)
- Spieler laufen frei herum, sehen andere Spieler, konnen Emotes nutzen
- Shop-NPC ist in der Lobby zuganglich -- Waffen kaufen/upgraden vor dem Spiel
- Kleiner Ubungsbereich (Schiessstand) zum Waffen-Testen wahrend man wartet
- Arcade-Aufregung als Atmosphare: Neon-Lichter, pulsierende Elektronik-Musik, leuchtende Countdown-Displays
- Ready-System mit 60-Sekunden-Timer: alle Ready = sofortiger Start, Timer-Ablauf startet auch fur nicht-ready Spieler
- Timer startet bei 2+ Spielern in der Lobby
- Auto-Match plus Freunde-Einladung (Invite-Button fur private Lobbies)
- Matchmaking nach gewahltem Modus (Normal / Hard / Endlos) -- nur gleiche Modi gematcht
- Halbvolle Lobbies werden per MemoryStoreService gemergt bevor der Timer ablauft
- Ziel: Moglichst volle Lobbies durch Merge-Mechanik
- Spieler spawnt direkt beim Team mit kurzem Schutzschild (3-5s Unverwundbarkeit)
- Behalt eigenes gespeichertes Inventar (Waffen, Upgrades aus ProfileStore)
- Beitreten nur bis zum ersten Boss-Wave (Wave 10) moglich -- danach Session geschlossen
- Beim Verlassen: 30-Sekunden Bot-Ersatz (einfache KI), dann verschwindet der Bot
- Team bekommt Nachricht bei Join und Leave
- Feind-Skalierung: Beides kombiniert -- mehr Feinde UND hohere HP pro zusatzlichem Spieler
- Schwierigkeit reduziert sich NICHT beim Verlassen (per MULT-06)
- Hard-Modus: +50% Feind-HP/Schaden, schnellere Waves (kurzere Pausen), zufallige Wave-Modifier
- Endlos-Modus: Endlose Waves mit steigender Schwierigkeit, Bonus-Belohnungen alle 10 Waves, Highscore basiert auf hochster Wave
- Weniger Drops ist NICHT Teil des Hard-Modus -- Belohnungen bleiben gleich

### Claude's Discretion
- Solo-Spieler-Balance (machbar vs fordernd -- Claude optimiert so dass beides Spass macht)
- Genaue Skalierungs-Multiplikatoren pro Spieler (z.B. +25% oder +30% HP pro Spieler)
- Bot-KI-Verhalten beim 30s-Ersatz (einfach halten)
- Lobby-Merge-Algorithmus (MemoryStoreService-Implementierung)
- Spawn-Schutzschild-Dauer (3-5 Sekunden)
- Ubungsbereich-Layout im Hangar
- Endlos-Modus Belohnungs-Skalierung pro 10-Wave-Meilenstein

### Deferred Ideas (OUT OF SCOPE)
None -- discussion stayed within phase scope
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|-----------------|
| MULT-01 | Server supports up to 8 simultaneous players | GameConfig.MAX_PLAYERS already set to 8. Reserved server via TeleportAsync enforces player cap. Players.MaxPlayers = 8 in game settings. |
| MULT-02 | Lobby area where players wait before game starts (ready system or timer) | LobbyService with physical hangar zone, ReadyUp remote handler, 60s countdown timer starting at 2+ players, all-ready instant start |
| MULT-03 | TeleportService transfers players from lobby to game server | TeleportAsync with ShouldReserveServer=true for initial group, ReservedServerAccessCode for mid-session joins. Retry pattern with pcall + TeleportInitFailed handler. |
| MULT-04 | Enemy count and strength scales with number of active players | Player scaling multipliers in GameConfig. WaveService._calculateEnemyCount and _calculateHPMultiplier modified to incorporate player count factor. Recommended: +25% enemies and +20% HP per additional player beyond 1. |
| MULT-05 | Players can join mid-session -- new players start with base equipment | Join gate: wave <= 10 (first boss wave). Late joiner receives game state snapshot (wave, enemies, boss). Spawn with 4s invulnerability shield. Players keep their own ProfileStore inventory (not "base equipment" -- user decision overrides requirement text). |
| MULT-06 | If a player leaves, enemy difficulty does not reduce | Track `peakPlayerCount` on game server. Scaling uses max(currentPlayers, peakPlayerCount) so difficulty never drops. Bot replacement for 30s softens the transition. |
| MULT-07 | MemoryStoreService-based matchmaking for lobby queues | MemoryStoreSortedMap per game mode, keyed by lobbyId with player count as sort key. Polling loop discovers and merges half-full lobbies. Expiration at 120s prevents stale entries. |
</phase_requirements>

## Standard Stack

### Core

| Library/API | Version | Purpose | Why Standard |
|-------------|---------|---------|--------------|
| TeleportService | Built-in | Transport players between places/servers | Only way to move players across servers in Roblox |
| MemoryStoreService | Built-in | Cross-server matchmaking state | Designed for ephemeral cross-server data; replaces MessagingService for matchmaking |
| MemoryStoreSortedMap | Built-in | Lobby registration and discovery | Ordered by player count enables filling lobbies efficiently |
| TeleportOptions | Built-in | Configure teleport behavior | ShouldReserveServer and ReservedServerAccessCode for private game servers |
| ProfileStore | lm-loleris/profilestore@^1.0.0 | Player data persistence across teleports | Already in use; session locking handles teleport transitions |

### Supporting

| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| Signal | sleitnick/signal@2.0.3 | Inter-service events | LobbyService signals (OnPlayerReady, OnLobbyFull, OnGameStart) |
| Trove | sleitnick/trove@1.8.0 | Connection cleanup | Per-lobby and per-bot cleanup on state transitions |
| Net | sleitnick/net@0.2.0 | Remote event creation | New lobby/matchmaking remotes |
| Timer | sleitnick/timer@2.0.0 | Lobby countdown timer | 60s ready countdown, matchmaking poll interval |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| MemoryStoreSortedMap | MemoryStoreQueue | Queue lacks random access for lobby merging; SortedMap allows GetRangeAsync to find half-full lobbies |
| MemoryStoreSortedMap | MessagingService | MessagingService has 150 msg/min/server limit; MemoryStore scales better for frequent polling |
| Two-place architecture (separate lobby Place) | Single-place with lobby zone | Two-place adds teleport latency and complexity; single-place with zones is simpler for this game's scope |
| Custom matchmaking | MatchmakingService library | Community library adds dependency; custom is straightforward for mode-based matching with 8-player cap |

## Architecture Patterns

### Recommended Architecture: Single-Place with Lobby Zone + Reserved Game Servers

```
Experience Structure:
  Place 1 (Start Place / Lobby Hub):
    - Physical hangar lobby with shop, practice range
    - MatchmakingService polls MemoryStoreSortedMap for merge candidates
    - LobbyService manages ready-up, countdown, game mode selection
    - On match: TeleportAsync with ShouldReserveServer=true to Place 2

  Place 2 (Game Server):
    - Existing game loop (WaveService, EnemyService, CombatService, etc.)
    - ScalingService applies player-count multipliers
    - Mid-session join via ReservedServerAccessCode stored in MemoryStore
    - BotService manages 30s bot replacements on disconnect
    - GameModeService applies Hard/Endlos modifiers

Server Modules (new for Phase 8):
  src/server/Services/
    MatchmakingService.luau   -- MemoryStore lobby registration + merge polling
    LobbyService.luau         -- Ready system, countdown, mode selection, teleport
    ScalingService.luau       -- Player-count difficulty multipliers
    BotService.luau           -- 30s disconnect bot replacement
    GameModeService.luau      -- Normal/Hard/Endlos rule modifiers

Client Modules (new for Phase 8):
  src/client/Controllers/
    LobbyController.luau      -- Lobby UI, ready button, mode selector, countdown
    MatchmakingController.luau -- Queue status display, cancel button
```

### Pattern 1: MemoryStore Lobby Registration

**What:** Each lobby server registers itself in a MemoryStoreSortedMap keyed by game mode. Other servers can discover and merge with it.

**When to use:** During lobby phase when waiting for players.

```lua
-- Source: Roblox MemoryStoreService official docs + community patterns
local MSS = game:GetService("MemoryStoreService")

-- One sorted map per game mode for isolation
local lobbyMaps = {
    Normal = MSS:GetSortedMap("Matchmaking_Normal"),
    Hard = MSS:GetSortedMap("Matchmaking_Hard"),
    Endlos = MSS:GetSortedMap("Matchmaking_Endlos"),
}

-- Register this lobby server
local function registerLobby(mode: string, playerCount: number, accessCode: string)
    local map = lobbyMaps[mode]
    local lobbyId = game.JobId  -- unique per server

    local success, err = pcall(function()
        map:SetAsync(lobbyId, {
            playerCount = playerCount,
            maxPlayers = 8,
            accessCode = accessCode,
            createdAt = os.time(),
            serverId = game.JobId,
        }, 120)  -- 120s expiration, refreshed on heartbeat
    end)

    if not success then
        warn("[MatchmakingService] Failed to register lobby: " .. tostring(err))
    end
end

-- Find merge candidates (lobbies with room)
local function findMergeCandidates(mode: string, neededSlots: number)
    local map = lobbyMaps[mode]
    local success, items = pcall(function()
        return map:GetRangeAsync(Enum.SortDirection.Descending, 10)
    end)

    if not success or not items then return nil end

    for _, item in items do
        local data = item.value
        if data.playerCount + neededSlots <= data.maxPlayers then
            return data  -- Found a lobby with enough room
        end
    end
    return nil
end
```

### Pattern 2: Safe Teleport with Retry

**What:** TeleportAsync wrapped in pcall with exponential backoff retry and TeleportInitFailed handler.

**When to use:** Every teleport call.

```lua
-- Source: Roblox official docs "Teleporting Between Places"
local TeleportService = game:GetService("TeleportService")

local ATTEMPT_LIMIT = 5
local RETRY_DELAY = 1
local FLOOD_DELAY = 15

local function safeTeleport(placeId: number, players: {Player}, options: TeleportOptions?)
    local attemptIndex = 0
    local success, result

    repeat
        attemptIndex += 1
        success, result = pcall(function()
            return TeleportService:TeleportAsync(placeId, players, options)
        end)

        if not success then
            -- Check if flood error (needs longer delay)
            if string.find(tostring(result), "Flood") then
                task.wait(FLOOD_DELAY)
            else
                task.wait(RETRY_DELAY)
            end
        end
    until success or attemptIndex >= ATTEMPT_LIMIT

    if not success then
        warn("[Teleport] Failed after " .. attemptIndex .. " attempts: " .. tostring(result))
    end

    return success, result
end

-- TeleportInitFailed handler for retrying failed-in-progress teleports
TeleportService.TeleportInitFailed:Connect(function(player, teleportResult, errorMessage, placeId, teleportOptions)
    if teleportResult == Enum.TeleportResult.Flooded then
        task.wait(FLOOD_DELAY)
    elseif teleportResult == Enum.TeleportResult.Failure then
        task.wait(RETRY_DELAY)
    else
        warn("[Teleport] Unrecoverable failure for " .. player.Name .. ": " .. errorMessage)
        return
    end

    -- Retry with the same options (preserves reserved server code)
    safeTeleport(placeId, {player}, teleportOptions)
end)
```

### Pattern 3: Player-Count Difficulty Scaling

**What:** Scaling multipliers based on player count, with peak tracking to prevent difficulty reduction.

**When to use:** In WaveService wave parameter calculations.

```lua
-- Recommended scaling multipliers (Claude's discretion)
local SCALING = {
    ENEMY_COUNT_PER_PLAYER = 0.25,  -- +25% enemies per additional player
    ENEMY_HP_PER_PLAYER = 0.20,     -- +20% HP per additional player
    ENEMY_SPEED_PER_PLAYER = 0.0,   -- No speed scaling (frustrating)
    ENEMY_DAMAGE_PER_PLAYER = 0.10, -- +10% damage per additional player
}

-- Peak tracking: difficulty never drops
local peakPlayerCount = 1

local function getScalingFactor(stat: string): number
    local currentPlayers = #Players:GetPlayers()
    peakPlayerCount = math.max(peakPlayerCount, currentPlayers)

    local effectivePlayers = peakPlayerCount  -- MULT-06: never reduce
    local additionalPlayers = math.max(0, effectivePlayers - 1)

    local perPlayerRate = SCALING[stat .. "_PER_PLAYER"] or 0
    return 1 + (additionalPlayers * perPlayerRate)
end

-- Modified enemy count calculation:
-- baseCount * waveScaling * playerCountScaling
local function calculateScaledEnemyCount(wave: number): number
    local baseCount = GameConfig.WAVE.INITIAL_ENEMY_COUNT + (wave - 1) * GameConfig.WAVE.ENEMY_COUNT_INCREMENT
    local playerFactor = getScalingFactor("ENEMY_COUNT")
    return math.floor(baseCount * playerFactor)
end
```

### Pattern 4: Game Mode Modifiers

**What:** Hard and Endlos mode apply rule modifications via a GameModeService that wraps existing services.

**When to use:** On game server initialization based on teleport data.

```lua
-- Game mode modifiers applied to GameConfig values
local MODE_MODIFIERS = {
    Normal = {
        hpMultiplier = 1.0,
        damageMultiplier = 1.0,
        intermissionMultiplier = 1.0,
        maxWaves = 20,  -- finite
        waveModifiers = false,
    },
    Hard = {
        hpMultiplier = 1.5,     -- +50% HP
        damageMultiplier = 1.5,  -- +50% damage
        intermissionMultiplier = 0.7,  -- shorter breaks
        maxWaves = 20,
        waveModifiers = true,  -- random modifiers per wave
    },
    Endlos = {
        hpMultiplier = 1.0,  -- starts normal, scales infinitely
        damageMultiplier = 1.0,
        intermissionMultiplier = 1.0,
        maxWaves = math.huge,  -- infinite
        waveModifiers = false,
        milestoneRewardsEvery = 10,  -- bonus every 10 waves
    },
}

-- Wave modifiers for Hard mode (random selection per wave)
local WAVE_MODIFIERS = {
    { name = "ShieldedEnemies", description = "All enemies have shields", effect = "all_shielded" },
    { name = "DoubleSpeed", description = "Enemies move 2x faster", effect = "speed_x2" },
    { name = "ArmoredBombers", description = "Bombers have +100% HP", effect = "bomber_hp_x2" },
    { name = "SwarmRush", description = "+50% enemy count, -30% HP", effect = "swarm" },
    { name = "EliteHunters", description = "Hunters fire twice as fast", effect = "hunter_fire_x2" },
}
```

### Pattern 5: Bot Replacement on Disconnect

**What:** When a player disconnects mid-game, spawn a simple bot that mimics basic behavior for 30 seconds, then remove it.

**When to use:** PlayerRemoving during Active or Intermission wave state.

```lua
-- Bot replacement: simple NPC that stands and shoots nearest enemy
-- Uses the disconnected player's last position and weapon
local function spawnBotReplacement(player: Player, lastPosition: CFrame, weaponId: string)
    -- Create a simple NPC model (clone from character template or pre-built)
    local botModel = createBotModel(player.Name, lastPosition)

    -- Simple AI: face nearest enemy, fire weapon at fixed interval
    local botConnection = RunService.Heartbeat:Connect(function(dt)
        local nearestEnemy = findNearestEnemy(botModel.PrimaryPart.Position)
        if nearestEnemy then
            -- Face enemy
            botModel:PivotTo(CFrame.lookAt(botModel.PrimaryPart.Position, nearestEnemy.position))
            -- Fire at fixed rate (simplified)
            -- ... weapon fire logic using WeaponService pattern
        end
    end)

    -- Notify team
    RemoteService:FireAllClients("PlayerLeftNotice", player.Name, "bot_active")

    -- Remove after 30 seconds
    task.delay(30, function()
        botConnection:Disconnect()
        botModel:Destroy()
        RemoteService:FireAllClients("PlayerLeftNotice", player.Name, "bot_removed")
    end)
end
```

### Anti-Patterns to Avoid

- **Using MessagingService for matchmaking:** Limited to 150 messages/min/server. MemoryStoreService scales far better for polling-based matchmaking.
- **Storing access codes in TeleportData:** Visible to clients, exploitable. Store reserved server access codes in MemoryStoreService and retrieve server-side only.
- **Reducing difficulty when players leave:** Explicitly prohibited by MULT-06. Track peakPlayerCount and use it for scaling calculations.
- **Humanoid-based bots:** The project uses custom NPC system. Bot replacement should use simple data-driven behavior like enemies, not full Humanoid characters with pathfinding.
- **Synchronous MemoryStore calls without pcall:** All MemoryStoreService calls are async and can fail. Every call must be wrapped in pcall.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Cross-server state | Custom HTTP service, MessagingService relay | MemoryStoreSortedMap | Built-in, no external dependencies, designed for this use case |
| Teleport retries | Single pcall attempt | Retry loop with TeleportInitFailed handler | Teleports fail transiently; Roblox recommends retry pattern |
| Session locking across teleports | Manual DataStore locking | ProfileStore EndSession before teleport | ProfileStore handles session handoff; EndSession before TeleportAsync ensures clean transition |
| Lobby countdown timer | Manual os.clock tracking | Timer library (already in wally.toml) | Reliable interval/countdown with cleanup |
| Player invulnerability on join | Custom damage tracking | ForceField Instance (3-4s Duration) | Roblox's built-in ForceField auto-blocks Humanoid:TakeDamage; already used in CombatService |

**Key insight:** The critical infrastructure (MemoryStoreService, TeleportService, ProfileStore, ForceField) all exist as first-party Roblox APIs. The custom work is orchestration and integration, not building primitives.

## Common Pitfalls

### Pitfall 1: ProfileStore Session Conflict on Teleport
**What goes wrong:** Player's ProfileStore session is still locked on the source server when the destination server tries to load it. Session loading fails, player gets kicked with "Failed to load data."
**Why it happens:** TeleportAsync is async. The source server may not have called EndSession before the destination server's PlayerAdded fires.
**How to avoid:** Call `profile:EndSession()` BEFORE calling TeleportAsync. Add a small delay (0.5s) between EndSession and teleport. On destination server, DataService already handles StartSessionAsync with retry/cancel logic.
**Warning signs:** Players report losing data or getting kicked after teleporting.

### Pitfall 2: MemoryStore Rate Limiting / Throttling
**What goes wrong:** MemoryStoreService calls start failing with throttle errors during peak matchmaking.
**Why it happens:** Rate limit is 1000 + 100*(concurrent users) units/minute per partition. Aggressive polling or too many concurrent lobby registrations hit limits.
**How to avoid:** Poll at 3-5 second intervals (not every frame). Use a single sorted map per mode (3 total). Batch operations where possible. Set reasonable expiration (120s) so stale entries auto-clean.
**Warning signs:** pcall returns false with throttle-related error messages.

### Pitfall 3: TeleportAsync Cannot Be Tested in Studio
**What goes wrong:** TeleportService does not work in Roblox Studio playtest mode. All TeleportAsync calls silently fail.
**Why it happens:** Roblox limitation -- teleports only work in published experiences.
**How to avoid:** Build a Studio bypass: detect RunService:IsStudio() and skip teleport logic, instead directly starting the game loop. Add debug flags in GameConfig for testing lobby/matchmaking logic without actual teleports.
**Warning signs:** Everything works in Studio but fails in production, or vice versa.

### Pitfall 4: Stale Lobby Entries in MemoryStore
**What goes wrong:** A server crashes or shuts down without removing its lobby entry from MemoryStore. Other servers try to merge players into a dead lobby.
**Why it happens:** No cleanup on unexpected server shutdown. BindToClose has a 30-second budget but MemoryStore calls may fail.
**How to avoid:** Set short expiration (120s) on all MemoryStore entries. Refresh entries on a heartbeat (every 30-60s). When teleporting to a merge candidate, wrap in pcall and fall back to creating a new server if the target is unreachable.
**Warning signs:** Players get stuck in "joining..." state or teleport to empty servers.

### Pitfall 5: Peak Player Count Reset Across Waves
**What goes wrong:** peakPlayerCount gets reset when a new wave starts, causing difficulty to drop after players leave.
**Why it happens:** Developer stores peak count in per-wave state instead of per-session state.
**How to avoid:** Store `peakPlayerCount` as a session-level variable in WaveService or ScalingService, never reset it during a game session.
**Warning signs:** Difficulty visibly drops when players leave mid-session.

### Pitfall 6: Mid-Session Join Race Condition
**What goes wrong:** A player joins during the exact moment a wave transitions. They receive inconsistent state (e.g., Countdown wave number but Active enemy data).
**Why it happens:** PlayerAdded fires asynchronously. State machine may transition between the snapshot send and the player fully connecting.
**How to avoid:** WaveService already handles late-joiners in PlayerAdded (line 528-570). Extend this to include game mode, scaling factor, and peak player count in the snapshot. Gate mid-session joins on wave number (only <= 10).
**Warning signs:** Late joiners see wrong wave numbers or missing enemies.

### Pitfall 7: Bot Model Replication to All Clients
**What goes wrong:** Bot replacement model doesn't look right because it lacks proper character structure (HumanoidRootPart, Humanoid, etc.).
**Why it happens:** Creating a full character model programmatically is complex with animation rigs, Motor6D joints, etc.
**How to avoid:** Use `Players:CreateHumanoidModelFromUserId(userId)` to generate a proper character model, or keep the disconnected player's character alive for 30s with a simple script driving it. The simpler approach: don't destroy the character immediately, just drive it with simple AI.
**Warning signs:** Bot model appears as a gray blob or T-poses.

### Pitfall 8: Conflicting TeleportOptions Parameters
**What goes wrong:** TeleportAsync throws an error because incompatible options were set.
**Why it happens:** Cannot combine ShouldReserveServer with ServerInstanceId or ReservedServerAccessCode.
**How to avoid:** For initial group: use ShouldReserveServer=true (creates new reserved server). For mid-session joins: use ReservedServerAccessCode (joins existing server). Never mix these.
**Warning signs:** "Conflicting parameters" error from TeleportAsync.

## Code Examples

### Lobby Ready System
```lua
-- Source: Roblox patterns + project architecture
-- LobbyService: manages ready-up and countdown
local COUNTDOWN_DURATION = 60
local MIN_PLAYERS_TO_START = 2

local readyPlayers: { [Player]: boolean } = {}
local countdownActive = false
local countdownTimer = COUNTDOWN_DURATION

function LobbyService:PlayerReady(player: Player)
    readyPlayers[player] = true
    RemoteService:FireAllClients("LobbyReadyUpdate", player.Name, true)

    -- Check if all players ready (instant start)
    local allReady = true
    for _, p in Players:GetPlayers() do
        if not readyPlayers[p] then
            allReady = false
            break
        end
    end

    if allReady and #Players:GetPlayers() >= MIN_PLAYERS_TO_START then
        self:StartGame()
        return
    end

    -- Start countdown if enough players and not already counting
    if not countdownActive and #Players:GetPlayers() >= MIN_PLAYERS_TO_START then
        countdownActive = true
        countdownTimer = COUNTDOWN_DURATION
        -- Timer tick handled in Heartbeat
    end
end
```

### MemoryStore Lobby Merge Pattern
```lua
-- Source: Roblox MemoryStoreSortedMap docs + conceptual matchmaking pattern
local function attemptLobbyMerge(mode: string, currentPlayers: number)
    local map = lobbyMaps[mode]

    -- Get all lobbies for this mode, sorted by player count descending
    local success, items = pcall(function()
        return map:GetRangeAsync(Enum.SortDirection.Descending, 20)
    end)

    if not success or not items then return nil end

    -- Find a lobby that can fit our players
    for _, item in items do
        local lobbyData = item.value
        -- Skip our own lobby
        if lobbyData.serverId == game.JobId then continue end
        -- Check if lobby has room
        if lobbyData.playerCount + currentPlayers <= lobbyData.maxPlayers then
            return lobbyData.accessCode, lobbyData.serverId
        end
    end

    return nil
end

-- Merge execution
local function executeMerge(accessCode: string, players: {Player}, gameMode: string)
    -- End profiles before teleport (Pitfall 1)
    for _, player in players do
        DataService:_releaseProfile(player)
    end
    task.wait(0.5)  -- Brief delay for session cleanup

    local options = Instance.new("TeleportOptions")
    options.ReservedServerAccessCode = accessCode
    options:SetTeleportData({ gameMode = gameMode })

    safeTeleport(GAME_PLACE_ID, players, options)
end
```

### Mid-Session Join Gate
```lua
-- Source: Project architecture (WaveService.PlayerAdded pattern)
-- On game server: check if mid-session join is allowed
Players.PlayerAdded:Connect(function(player: Player)
    local currentWave = WaveService:GetCurrentWave()
    local gameState = WaveService:GetState()

    -- Gate: only allow joins before first boss wave
    local maxJoinWave = GameConfig.BOSS.SPAWN_WAVE_INTERVAL  -- 10
    if currentWave > maxJoinWave then
        -- Send to lobby instead
        player:Kick("Game session is closed (past wave " .. maxJoinWave .. ")")
        return
    end

    -- Apply spawn protection (ForceField)
    local character = player.Character or player.CharacterAdded:Wait()
    local forceField = Instance.new("ForceField")
    forceField.Name = "JoinProtection"
    forceField.Parent = character
    task.delay(4, function()  -- 4 seconds protection
        if forceField.Parent then
            forceField:Destroy()
        end
    end)

    -- Send game state snapshot
    RemoteService:FireClient("GameStateUpdate", player, gameState)
    RemoteService:FireClient("WaveUpdate", player, currentWave, ...)
    -- ... enemy snapshot, boss state, etc. (already implemented in WaveService)

    -- Notify team
    RemoteService:FireAllClients("PlayerJoinedNotice", player.Name)

    -- Update peak player count for scaling
    ScalingService:UpdatePeakPlayerCount()
end)
```

### Endlos Mode Milestone Rewards
```lua
-- Source: Project architecture (EconomyService pattern)
-- Called in WaveService Intermission enter for Endlos mode
local function awardEndlosMilestone(waveNumber: number)
    if waveNumber % 10 ~= 0 then return end

    local milestoneIndex = waveNumber / 10  -- 1, 2, 3, ...

    -- Scaling rewards: base + milestone bonus
    local bonusDollars = 20 + (milestoneIndex * 10)  -- 30, 40, 50, ...
    local bonusStars = 2 + milestoneIndex              -- 3, 4, 5, ...

    for _, player in Players:GetPlayers() do
        local character = player.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if humanoid and humanoid.Health > 0 then
            EconomyService:AwardDollars(player, bonusDollars, "EndlosMilestone")
            EconomyService:AwardStars(player, bonusStars, "EndlosMilestone")
        end
    end

    -- Notify clients of milestone
    RemoteService:FireAllClients("EndlosMilestone", waveNumber, bonusDollars, bonusStars)
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| TeleportToPrivateServer() | TeleportAsync() with TeleportOptions | 2022 | TeleportAsync is the unified API; old methods deprecated |
| MessagingService for matchmaking | MemoryStoreService | 2022 | MemoryStore supports structured data with expiration; MessagingService limited to 150 msg/min |
| ReserveServer() + TeleportToPrivateServer() | TeleportAsync(ShouldReserveServer=true) | 2022 | Single API call instead of two-step process |
| Custom DataStore locking for teleports | ProfileStore session locking | Ongoing | ProfileStore handles session handoff; EndSession + StartSessionAsync is the standard pattern |

**Deprecated/outdated:**
- `TeleportService:Teleport()` -- use TeleportAsync instead
- `TeleportService:TeleportToPrivateServer()` -- use TeleportAsync with ReservedServerAccessCode
- `TeleportService:TeleportPartyAsync()` -- superseded by TeleportAsync with player array
- `TeleportService.CustomizedTeleportUI` -- no longer functional

## Open Questions

1. **Two-place vs single-place architecture**
   - What we know: User wants a physical hangar lobby. TeleportService only works between places (or to reserved servers of the same place).
   - What's unclear: Whether the lobby is Place 1 (start place) that teleports to Place 2 (game), or if it's a zone within the same Place where the game server transitions from lobby to combat. If single-place, no TeleportService is needed for the initial group (only for matchmaking merges).
   - Recommendation: Use a two-place architecture. Place 1 is the lobby hub (hangar, shop, practice range, matchmaking). Place 2 is the game server (combat). This cleanly separates concerns and allows the lobby to be more social while game servers are performance-focused. The user's mention of TeleportService in MULT-03 confirms this approach. However, "same place reserved server" also works -- TeleportAsync can teleport to a reserved server of the SAME placeId. This is simpler (one codebase) but requires detecting whether the server is a lobby or game instance. **Recommend: single Place with reserved server detection (simpler Rojo setup, single codebase).**

2. **Private lobby invite mechanism**
   - What we know: User wants invite button for friends. Roblox has SocialService:PromptGameInvite() for share links.
   - What's unclear: Whether "private lobby" means a reserved server that friends join via access code, or just a social invite to join the same queue.
   - Recommendation: Implement as a reserved server invite. Create lobby with ShouldReserveServer=true, store access code in MemoryStore, share via SocialService:PromptGameInvite() or in-game invite UI that sends access code via MessagingService.

3. **Bot character model source**
   - What we know: 30-second bot replacement needed. Player character should persist briefly.
   - What's unclear: Whether to use the departing player's actual character model or create a new one.
   - Recommendation: Keep the departing player's character alive (don't destroy on PlayerRemoving) and drive it with simple AI for 30s. This avoids model creation complexity and preserves the player's appearance. Risk: Roblox may auto-destroy character on PlayerRemoving. Test this behavior.

## Sources

### Primary (HIGH confidence)
- [TeleportService official docs](https://create.roblox.com/docs/reference/engine/classes/TeleportService) - TeleportAsync API, TeleportOptions, deprecations
- [Roblox Teleport guide](https://create.roblox.com/docs/projects/teleport) - Reserved servers, data passing, failure handling
- [MemoryStoreSortedMap official docs](https://create.roblox.com/docs/cloud-services/memory-stores/sorted-map) - API methods, limits, expiration
- [MemoryStoreQueue official docs](https://create.roblox.com/docs/cloud-services/memory-stores/queue) - Queue API, invisibility timeout
- [MemoryStore best practices](https://create.roblox.com/docs/cloud-services/memory-stores/best-practices) - Rate limits, sharding, optimization

### Secondary (MEDIUM confidence)
- [Conceptual matchmaking with MemoryStore](https://devforum.roblox.com/t/conceptual-implementation-building-a-custom-matchmaking-service-with-memorystore/3652856) - Architecture patterns, coordinator election, merge logic
- [MemoryStoreQueue matchmaking tutorial](https://devforum.roblox.com/t/matchmaking-how-to-use-memorystorequeue/1515961) - Queue-based implementation, code examples
- [Simplified teleport error handling](https://devforum.roblox.com/t/simplified-teleport-error-handling/1652500) - TeleportInitFailed retry pattern
- [MatchMaker module (2025)](https://devforum.roblox.com/t/betav022025-matchmaker-a-flexible-matchmaking-module-built-on-promises-and-memorystores/3663545) - Community library reference

### Tertiary (LOW confidence)
- Difficulty scaling multiplier recommendations (Claude's discretion, based on general game design principles, not verified source)
- Bot replacement character persistence behavior (needs testing -- Roblox may auto-destroy characters on PlayerRemoving)
- Wave modifier effects for Hard mode (custom design, no reference implementation)

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - TeleportService and MemoryStoreService are well-documented first-party APIs with official Roblox documentation
- Architecture: MEDIUM-HIGH - Two-place vs single-place decision affects everything; the matchmaking pattern is well-established but implementation details vary
- Scaling multipliers: MEDIUM - Recommended values are reasonable game design but need playtesting to validate feel
- Bot replacement: MEDIUM - Character persistence on disconnect needs verification; simple AI approach is sound
- Pitfalls: HIGH - Well-documented across Roblox developer forums and official docs

**Research date:** 2026-02-25
**Valid until:** 2026-03-25 (stable Roblox APIs, unlikely to change)
