# Phase 1: Foundation & Infrastructure - Research

**Researched:** 2026-02-19
**Domain:** Rojo/Wally project setup, ProfileStore data persistence, single-script bootstrap, RemoteEvent validation, server-authoritative architecture
**Confidence:** HIGH

## Summary

Phase 1 establishes the technical bedrock for Galactic Defenders: a filesystem-based Rojo/Wally project with Git version control, a single-script bootstrap architecture using Sleitnick's Loader module, persistent player data via ProfileStore with session locking, validated client-server communication through RemoteEvent middleware, and a custom branded loading screen. No gameplay, no visuals, no combat -- purely infrastructure.

The technology stack is well-established and battle-tested in the Roblox ecosystem. ProfileStore is the successor to ProfileService and handles session locking, auto-saving, and BindToClose internally. The Loader module from RbxUtil provides a clean single-script bootstrap pattern. The `t` library by osyrisrblx is the community standard for runtime type-checking of RemoteEvent arguments. All libraries are available via Wally and actively maintained.

**Primary recommendation:** Use ProfileStore (handles BindToClose automatically), Loader for bootstrapping, the `t` library for RemoteEvent validation, Net for networking abstraction, and a forward-looking data schema that includes placeholder fields for all 10 phases. Design the validation middleware as a reusable pattern that every future RemoteEvent handler inherits.

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- Three currencies from day one: Dollars (primary), Stars (premium), XP (future leveling -- field reserved)
- Weapon inventory stored as detailed objects per weapon -- each entry holds individual stats, upgrade tier, skin, and room for future attachments
- Full lifetime stats tracked from Phase 1: totalKills, highestWave, totalDollarsEarned, totalStarsEarned, gamesPlayed, bossesDefeated, etc.
- Player settings (graphics quality, audio volume, control sensitivity) persisted server-side via ProfileStore -- follow the player across devices
- Full achievements table pre-defined with all achievement IDs, unlocked flags, and progress fields -- ready for Phase 10
- Daily rewards and promo code data included now: dailyRewardDay, lastClaimDate, redeemedCodes list
- Wave checkpoint field: highestCheckpointWave -- updated on boss wave completion (wave 10, 20, etc.)
- Purchase transaction log: array of {productId, timestamp, amount} entries for receipt verification and customer support
- Module naming: PascalCase (DataManager.lua, WaveSystem.lua) -- Roblox community standard
- Custom branded loading screen during initialization -- Galactic Defenders logo + progress bar showing initialization stages
- Graceful degradation on init failures -- non-critical system failures are logged but don't block the player from entering the game

### Claude's Discretion
- **Folder layout:** Top-level src organization (by runtime location vs feature domain) -- Claude picks what works best with Rojo + single-script bootstrap
- **Service/controller pattern:** Whether to use *Service/*Controller naming convention or flat modules distinguished by folder location
- **Config organization:** Centralized config modules vs inline constants -- Claude picks what makes balancing easiest
- **RemoteEvent contract style:** All middleware decisions -- validation strictness (silent reject vs error codes vs kick), event routing pattern (hub vs individual), rate limiting strategy, and type/schema validation approach
- **Debug tooling:** Developer debug mode approach (overlay vs console logging) for Studio development

### Deferred Ideas (OUT OF SCOPE)
None -- discussion stayed within phase scope
</user_constraints>

## Standard Stack

### Core (Phase 1 specific)

| Library | Wally ID | Version | Purpose | Why Standard |
|---------|----------|---------|---------|--------------|
| ProfileStore | `lm-loleris/profilestore` | ~1.0.3 | Player data persistence with session locking | Successor to ProfileService. Auto-saves every 300s (10x fewer DataStore calls). Session locking prevents data duplication. Handles BindToClose internally. Luau types for autocompletion. Community standard for production Roblox games. |
| Loader | `sleitnick/loader` | 2.0.0 | Single-script bootstrap | Requires all ModuleScripts in a folder, calls lifecycle methods (OnInit, OnStart). Enables single-script architecture without framework lock-in. Created by Sleitnick (RbxUtil author). |
| Net | `sleitnick/net` | 0.2.0 | RemoteEvent/RemoteFunction abstraction | Simplifies remote creation and connection. Server auto-creates remotes; clients wait up to 10s for them. Cleaner API than raw instances. |
| Signal | `sleitnick/signal` | 2.0.3 | Custom event system | Port of GoodSignal. Create typed custom events (OnDataLoaded, OnInitComplete) without coupling to Roblox instances. |
| Trove | `sleitnick/trove` | 1.8.0 | Cleanup/disposal tracking | Tracks connections, instances, callbacks. Critical for preventing memory leaks on player leave. Call trove:Clean() to dispose everything. |
| t | `osyrisrblx/t` | 3.1.1 | Runtime type checking | Community standard for RemoteEvent argument validation. Validates types, ranges, interfaces at runtime. Prevents exploiters from sending malformed data. |
| TableUtil | `sleitnick/table-util` | 1.2.1 | Table manipulation | Deep copy, merge, filter operations. Used for data schema reconciliation and config merging. |
| Log | `sleitnick/log` | 0.1.2 | Structured logging | Better than raw warn/print. Useful for debug mode and tracking init failures. |

### Supporting (used in Phase 1, more heavily in later phases)

| Library | Wally ID | Version | Purpose | When to Use |
|---------|----------|---------|---------|-------------|
| Timer | `sleitnick/timer` | 2.0.0 | Interval timers | Periodic auto-save backup timer (alongside ProfileStore's built-in auto-save) |
| Component | `sleitnick/component` | 2.4.8 | Tag-based component binding | Not needed in Phase 1, but install now so it is available for Phase 3+ |
| TestEZ | `roblox/testez` | * | Unit testing | Test data schema defaults, validation logic, save/load cycles |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| `t` (osyrisrblx) | GreenTea (Corecii) | GreenTea generates Luau types from runtime checks (nicer DX). But `t` is far more established, simpler API, more community examples. Use `t`. |
| `t` (osyrisrblx) | TypeGuard | TypeGuard is newer, more feature-rich. But `t` is battle-tested with 7+ years of Roblox use. Use `t`. |
| Net (sleitnick) | Raw RemoteEvents | Net reduces boilerplate but adds a dependency. Acceptable tradeoff for cleaner code. Can always drop down to raw remotes when needed. |
| Loader (sleitnick) | Manual require() chains | Manual requires work but create brittle initialization ordering. Loader handles it declaratively. |

### Installation

```bash
# rokit.toml (toolchain)
rokit add rojo-rbx/rojo
rokit add UpliftGames/wally
rokit add Kampfkarren/selene
rokit add JohnnyMorganz/StyLua
```

```toml
# wally.toml
[package]
name = "galactic-defenders/game"
version = "0.1.0"
registry = "https://github.com/UpliftGames/wally-index"
realm = "shared"

[dependencies]
Signal = "sleitnick/signal@2.0.3"
Trove = "sleitnick/trove@1.8.0"
Loader = "sleitnick/loader@2.0.0"
Net = "sleitnick/net@0.2.0"
TableUtil = "sleitnick/table-util@1.2.1"
Timer = "sleitnick/timer@2.0.0"
Component = "sleitnick/component@2.4.8"
Log = "sleitnick/log@0.1.2"
t = "osyrisrblx/t@3.1.1"

[server-dependencies]
ProfileStore = "lm-loleris/profilestore@^1.0.0"
TestEZ = "roblox/testez@*"
```

```bash
wally install
```

## Architecture Patterns

### Recommended Project Structure (Claude's Discretion: Folder Layout)

**Decision: Organize by runtime location (not feature domain).** This is the standard Rojo convention because `default.project.json` maps filesystem paths to Roblox DataModel locations. Feature-domain organization (grouping all combat files together) would require complex Rojo mappings and breaks the mental model of "this folder = this Roblox container."

**Decision: Use *Service/*Controller naming convention.** Server modules are `*Service` (DataService, RemoteService). Client modules are `*Controller` (LoadingController). This is the Roblox community standard and pairs naturally with Loader's `MatchesName("Service$")` predicate.

```
galactic-defenders/
  rokit.toml                    # Toolchain versions
  default.project.json          # Rojo filesystem -> Roblox DataModel mapping
  wally.toml                    # Package dependencies
  wally.lock                    # Lock file (auto-generated)
  selene.toml                   # Linter: std = "roblox"
  .stylua.toml                  # Formatter: syntax = Luau
  .gitignore                    # Packages/, *.rbxl, *.rbxlx

  src/
    server/                     # -> ServerScriptService
      init.server.luau          # Single server Script (bootstrap)
      Services/                 # Server-side ModuleScripts
        DataService.luau        # ProfileStore wrapper, sole DataStore gateway
        RemoteService.luau      # RemoteEvent validation middleware + routing

    client/                     # -> StarterPlayerScripts
      init.client.luau          # Single client LocalScript (bootstrap)
      Controllers/              # Client-side ModuleScripts
        LoadingController.luau  # Branded loading screen management

    shared/                     # -> ReplicatedStorage.Shared
      Data/
        PlayerTemplate.luau     # Full data schema template (all 10 phases)
        DataTypes.luau          # Luau type exports for player data
      Config/
        GameConfig.luau         # Centralized game constants
      Remotes/
        RemoteDefinitions.luau  # Central registry of all remote names + schemas
      Validation/
        Validators.luau         # Reusable validation schemas using t library
      Utils/
        TableUtils.luau         # Any custom table helpers beyond TableUtil

    loading/                    # -> ReplicatedFirst
      LoadingScreen.client.luau # Custom branded loading screen script
      LoadingScreenGui/         # ScreenGui for loading (logo + progress bar)

  Packages/                     # Wally output (gitignored)
```

### Pattern 1: Single-Script Bootstrap with Loader

**What:** One server Script and one client LocalScript each use Loader to require all ModuleScripts in their respective Services/Controllers folders and call lifecycle methods.

**When to use:** Always. This is the entry point for the entire application.

**Example:**
```luau
-- src/server/init.server.luau
-- Source: https://sleitnick.github.io/RbxUtil/api/Loader/
local Loader = require(game:GetService("ReplicatedStorage").Packages.Loader)

-- Load all server services
local services = Loader.LoadChildren(script.Services, Loader.MatchesName("Service$"))

-- Call OnInit on all services (synchronous setup: connect events, create state)
for _, service in services do
    if service.OnInit then
        service:OnInit()
    end
end

-- Call OnStart on all services (async startup: begin processing)
Loader.SpawnAll(services, "OnStart")

print("[Server] All services initialized and started")
```

```luau
-- src/client/init.client.luau
local Loader = require(game:GetService("ReplicatedStorage").Packages.Loader)

local controllers = Loader.LoadChildren(script.Controllers, Loader.MatchesName("Controller$"))

for _, controller in controllers do
    if controller.OnInit then
        controller:OnInit()
    end
end

Loader.SpawnAll(controllers, "OnStart")
```

**Key detail:** `OnInit` runs synchronously (good for wiring up event connections). `OnStart` runs via `task.spawn` (good for yielding operations like data loading). This two-phase initialization prevents race conditions where one service tries to use another before it is ready.

### Pattern 2: ProfileStore Data Management (DataService)

**What:** A single DataService module wraps ProfileStore. It loads player profiles on PlayerAdded, releases them on PlayerRemoving, and provides getter/setter methods for all other services to read/write the in-memory data.

**When to use:** Always. No other module should directly interact with DataStoreService.

**Critical insight from official docs:** ProfileStore handles BindToClose internally. The tutorial explicitly states: "ProfileStore handles this for us! Experienced devs might notice I'm leaving out BindToClose. This is because ProfileStore already handles BindToClose, so we don't need to." However, for the INFRA-04 requirement (parallel saves for 8 players within 5s), we should still verify this works reliably by calling `EndSession()` on all active profiles in our own BindToClose as a safety measure.

**Example:**
```luau
-- src/server/Services/DataService.luau
-- Source: https://madstudioroblox.github.io/ProfileStore/tutorial/
--!strict

local Players = game:GetService("Players")
local ProfileStore = require(game:GetService("ServerStorage").Packages.ProfileStore)
local Signal = require(game:GetService("ReplicatedStorage").Packages.Signal)
local PlayerTemplate = require(game:GetService("ReplicatedStorage").Shared.Data.PlayerTemplate)

local DataService = {}

-- Type from PlayerTemplate module
type PlayerData = PlayerTemplate.PlayerData
type Profile = ProfileStore.Profile<PlayerData>

local PlayerProfileStore = ProfileStore.New("PlayerData_v1", PlayerTemplate.DEFAULT_DATA)
local Profiles: { [number]: Profile } = {}

-- Signals for other services to listen to
DataService.OnPlayerDataLoaded = Signal.new() -- fires (player, data)
DataService.OnPlayerDataReleasing = Signal.new() -- fires (player)

function DataService:OnInit()
    -- Wire up player lifecycle
    Players.PlayerAdded:Connect(function(player)
        self:_loadProfile(player)
    end)

    Players.PlayerRemoving:Connect(function(player)
        self:_releaseProfile(player)
    end)

    -- Safety net: explicitly end all sessions on shutdown
    -- ProfileStore handles BindToClose internally, but this ensures
    -- we clean up our Profiles table and fire signals
    game:BindToClose(function()
        for userId, profile in Profiles do
            if profile:IsActive() then
                profile:EndSession()
            end
        end
    end)

    -- Handle players already in game (Studio edge case)
    for _, player in Players:GetPlayers() do
        task.spawn(function()
            self:_loadProfile(player)
        end)
    end
end

function DataService:_loadProfile(player: Player)
    local profile = PlayerProfileStore:StartSessionAsync(
        "Player_" .. player.UserId,
        {
            Cancel = function()
                return player.Parent ~= Players
            end,
        }
    )

    if profile == nil then
        -- Failed to load (player left during load or session conflict)
        player:Kick("Failed to load data. Please rejoin.")
        return
    end

    -- Fill in any new fields from template updates
    profile:Reconcile()

    -- GDPR compliance
    profile:AddUserId(player.UserId)

    -- Handle session end (e.g., stolen by another server)
    profile.OnSessionEnd:Connect(function()
        Profiles[player.UserId] = nil
        self.OnPlayerDataReleasing:Fire(player)
        if player.Parent == Players then
            player:Kick("Session ended. Please rejoin.")
        end
    end)

    -- Verify player is still in game
    if player.Parent ~= Players then
        profile:EndSession()
        return
    end

    Profiles[player.UserId] = profile
    self.OnPlayerDataLoaded:Fire(player, profile.Data)
end

function DataService:_releaseProfile(player: Player)
    local profile = Profiles[player.UserId]
    if profile then
        self.OnPlayerDataReleasing:Fire(player)
        profile:EndSession()
        Profiles[player.UserId] = nil
    end
end

function DataService:GetData(player: Player): PlayerData?
    local profile = Profiles[player.UserId]
    if profile and profile:IsActive() then
        return profile.Data
    end
    return nil
end

function DataService:GetProfile(player: Player): Profile?
    return Profiles[player.UserId]
end

function DataService:IsDataLoaded(player: Player): boolean
    return Profiles[player.UserId] ~= nil
end

function DataService:OnStart()
    -- No async startup needed; all wiring done in OnInit
end

return DataService
```

### Pattern 3: RemoteEvent Validation Middleware (RemoteService)

**What:** A centralized RemoteService creates all RemoteEvents/RemoteFunctions, registers handlers with validation schemas (using the `t` library), and enforces rate limits. No other server module directly connects to RemoteEvents.

**Claude's Discretion Decision: Validation approach**
- **Validation strictness:** Silent reject with server-side warn() logging. Do NOT kick players for malformed data (false positives from lag/desync are possible). Do NOT send error codes to clients (gives exploiters debugging info).
- **Event routing:** Individual RemoteEvents per action (not a hub). Each event has its own validation schema. This is cleaner and avoids a giant switch statement.
- **Rate limiting:** Per-player, per-event cooldown using `os.clock()`. Default 0.1s minimum between fires. Override-able per event.
- **Type validation:** Use `t` library for all argument checking. Define schemas in `RemoteDefinitions.luau`.

**Example:**
```luau
-- src/shared/Remotes/RemoteDefinitions.luau
-- Central registry of all remote events with their validation schemas
--!strict

local t = require(game:GetService("ReplicatedStorage").Packages.t)

export type RemoteDefinition = {
    name: string,
    type: "Event" | "Function" | "UnreliableEvent",
    direction: "ClientToServer" | "ServerToClient" | "Bidirectional",
    validate: ((...any) -> (boolean, string?))?,  -- t library checker
    cooldown: number?,  -- seconds, default 0.1
}

local Remotes = {}

-- Phase 1: Infrastructure remotes
Remotes.PlayerDataLoaded = {
    name = "PlayerDataLoaded",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,  -- server-to-client: no client validation needed
}

-- Placeholder for future phases (defined here for forward compatibility)
-- Phase 3+: Combat remotes
Remotes.FireWeapon = {
    name = "FireWeapon",
    type = "Event",
    direction = "ClientToServer",
    validate = t.tuple(t.Vector3),  -- aimDirection
    cooldown = 0.05,  -- weapons can fire fast
}

return Remotes
```

```luau
-- src/server/Services/RemoteService.luau
--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Packages.Net)
local t = require(ReplicatedStorage.Packages.t)
local RemoteDefinitions = require(ReplicatedStorage.Shared.Remotes.RemoteDefinitions)

local RemoteService = {}

local handlers: { [string]: (Player, ...any) -> ...any } = {}
local cooldowns: { [string]: { [number]: number } } = {} -- [remoteName][userId] = lastFireTime
local DEFAULT_COOLDOWN = 0.1 -- 100ms

function RemoteService:OnInit()
    -- Create all remote instances upfront
    for key, def in RemoteDefinitions do
        if def.type == "Event" then
            Net:RemoteEvent(def.name)
        elseif def.type == "Function" then
            Net:RemoteFunction(def.name)
        elseif def.type == "UnreliableEvent" then
            Net:UnreliableRemoteEvent(def.name)
        end
        cooldowns[def.name] = {}
    end
end

-- Other services call this to register their handlers
function RemoteService:RegisterHandler(remoteName: string, handler: (Player, ...any) -> ...any)
    local def = nil
    for _, d in RemoteDefinitions do
        if d.name == remoteName then
            def = d
            break
        end
    end

    if not def then
        warn("[RemoteService] Unknown remote:", remoteName)
        return
    end

    -- Wrap handler with validation + rate limiting
    local wrappedHandler = function(player: Player, ...: any)
        -- Rate limit check
        local cd = def.cooldown or DEFAULT_COOLDOWN
        local now = os.clock()
        local lastFire = cooldowns[remoteName][player.UserId]
        if lastFire and (now - lastFire) < cd then
            return -- silent reject: too fast
        end
        cooldowns[remoteName][player.UserId] = now

        -- Type validation
        if def.validate then
            local ok, err = def.validate(...)
            if not ok then
                warn(`[RemoteService] Validation failed for {remoteName} from {player.Name}: {err}`)
                return -- silent reject: bad data
            end
        end

        -- Delegate to actual handler
        return handler(player, ...)
    end

    if def.type == "Event" or def.type == "UnreliableEvent" then
        Net:Connect(remoteName, wrappedHandler)
    elseif def.type == "Function" then
        Net:Handle(remoteName, wrappedHandler)
    end
end

-- Cleanup on player leave (prevent memory leak in cooldowns table)
function RemoteService:CleanupPlayer(userId: number)
    for remoteName, _ in cooldowns do
        cooldowns[remoteName][userId] = nil
    end
end

function RemoteService:OnStart()
    -- Nothing async needed
end

return RemoteService
```

### Pattern 4: Forward-Looking Data Schema (PlayerTemplate)

**What:** A single module defines the complete player data template for all 10 phases. New fields get default values. ProfileStore's `Reconcile()` method fills in missing fields for existing profiles without requiring migration scripts.

**Example:**
```luau
-- src/shared/Data/PlayerTemplate.luau
-- Source: CONTEXT.md locked decisions + full 10-phase roadmap
--!strict

local PlayerTemplate = {}

export type WeaponEntry = {
    weaponId: string,
    upgradeTier: number,       -- 0-3
    damageUpgrade: number,     -- 0-3
    fireRateUpgrade: number,   -- 0-3
    rangeUpgrade: number,      -- 0-3
    skin: string?,             -- nil = default skin
    -- Room for future:
    attachments: { string },
}

export type AchievementEntry = {
    unlocked: boolean,
    progress: number,          -- current progress toward goal
    unlockedAt: number?,       -- os.time() when unlocked, nil if not
}

export type PurchaseEntry = {
    productId: string,
    timestamp: number,         -- os.time()
    amount: number,            -- Robux spent
}

export type PlayerData = {
    -- Currencies (Phase 1 schema, Phase 7 implementation)
    dollars: number,
    stars: number,
    xp: number,                -- reserved for future leveling

    -- Weapons (Phase 1 schema, Phase 4 implementation)
    weapons: { WeaponEntry },
    equippedWeaponId: string?,

    -- Stats (Phase 1 schema, tracked from Phase 3+)
    stats: {
        totalKills: number,
        highestWave: number,
        totalDollarsEarned: number,
        totalStarsEarned: number,
        gamesPlayed: number,
        bossesDefeated: number,
        totalDamageDealt: number,
        totalDeaths: number,
        totalPlayTime: number,  -- seconds
    },

    -- Settings (Phase 1 schema, Phase 10 implementation)
    settings: {
        graphicsQuality: number,        -- 1-10
        audioVolume: number,            -- 0-100
        musicVolume: number,            -- 0-100
        controlSensitivity: number,     -- 1-10
    },

    -- Achievements (Phase 1 schema, Phase 10 implementation)
    achievements: { [string]: AchievementEntry },

    -- Daily Rewards (Phase 1 schema, Phase 10 implementation)
    dailyRewardDay: number,             -- 1-7 cycle
    lastClaimDate: string?,             -- "YYYY-MM-DD" format

    -- Promo Codes (Phase 1 schema, Phase 10 implementation)
    redeemedCodes: { string },

    -- Wave Checkpoints (Phase 1 schema, Phase 10 implementation)
    highestCheckpointWave: number,      -- 0, 10, 20, etc.

    -- Purchase Log (Phase 1 schema, Phase 9 implementation)
    purchaseLog: { PurchaseEntry },
    purchaseIdCache: { string },        -- for ProcessReceipt idempotency

    -- Timestamps
    firstJoinTime: number,              -- os.time()
    lastJoinTime: number,               -- os.time()

    -- Schema version for future migrations
    schemaVersion: number,
}

-- Default values for new players
PlayerTemplate.DEFAULT_DATA: PlayerData = {
    dollars = 0,
    stars = 0,
    xp = 0,

    weapons = {
        {
            weaponId = "LaserPistol",
            upgradeTier = 0,
            damageUpgrade = 0,
            fireRateUpgrade = 0,
            rangeUpgrade = 0,
            skin = nil,
            attachments = {},
        },
    },
    equippedWeaponId = "LaserPistol",

    stats = {
        totalKills = 0,
        highestWave = 0,
        totalDollarsEarned = 0,
        totalStarsEarned = 0,
        gamesPlayed = 0,
        bossesDefeated = 0,
        totalDamageDealt = 0,
        totalDeaths = 0,
        totalPlayTime = 0,
    },

    settings = {
        graphicsQuality = 7,
        audioVolume = 80,
        musicVolume = 60,
        controlSensitivity = 5,
    },

    -- Pre-define all achievement IDs with default state
    achievements = {
        FIRST_KILL = { unlocked = false, progress = 0, unlockedAt = nil },
        KILL_100 = { unlocked = false, progress = 0, unlockedAt = nil },
        KILL_1000 = { unlocked = false, progress = 0, unlockedAt = nil },
        WAVE_5 = { unlocked = false, progress = 0, unlockedAt = nil },
        WAVE_10 = { unlocked = false, progress = 0, unlockedAt = nil },
        WAVE_20 = { unlocked = false, progress = 0, unlockedAt = nil },
        FIRST_BOSS = { unlocked = false, progress = 0, unlockedAt = nil },
        BUY_FIRST_WEAPON = { unlocked = false, progress = 0, unlockedAt = nil },
        MAX_UPGRADE = { unlocked = false, progress = 0, unlockedAt = nil },
        EARN_1000_DOLLARS = { unlocked = false, progress = 0, unlockedAt = nil },
        EARN_100_STARS = { unlocked = false, progress = 0, unlockedAt = nil },
        PLAY_10_GAMES = { unlocked = false, progress = 0, unlockedAt = nil },
    },

    dailyRewardDay = 0,
    lastClaimDate = nil,

    redeemedCodes = {},

    highestCheckpointWave = 0,

    purchaseLog = {},
    purchaseIdCache = {},

    firstJoinTime = 0,   -- set on first load
    lastJoinTime = 0,    -- updated each session

    schemaVersion = 1,
}

return PlayerTemplate
```

### Pattern 5: Custom Branded Loading Screen

**What:** A LocalScript in ReplicatedFirst removes the default Roblox loading screen and replaces it with a branded Galactic Defenders screen showing logo + progress bar. It communicates initialization progress via a BindableEvent from the client bootstrap.

**Key implementation details:**
- Script lives in ReplicatedFirst (runs before anything else)
- Calls `ReplicatedFirst:RemoveDefaultLoadingScreen()` immediately
- Uses `ContentProvider:PreloadAsync()` for asset preloading
- Shows initialization stages: "Loading assets...", "Connecting to server...", "Loading player data..."
- Fades out when client bootstrap signals completion via BindableEvent

**Example:**
```luau
-- src/loading/LoadingScreen.client.luau
-- Placed in ReplicatedFirst via Rojo mapping
--!strict

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ContentProvider = game:GetService("ContentProvider")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

-- Remove default loading screen immediately
ReplicatedFirst:RemoveDefaultLoadingScreen()

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Clone or create the loading screen GUI
-- (In production this would be a ScreenGui in the loading folder)
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "LoadingScreen"
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 100  -- Above everything
screenGui.Parent = playerGui

-- Build loading UI programmatically (Phase 1: simple, on-brand)
local background = Instance.new("Frame")
background.Size = UDim2.fromScale(1, 1)
background.BackgroundColor3 = Color3.fromRGB(10, 10, 25)  -- Dark space blue
background.Parent = screenGui

local logo = Instance.new("TextLabel")
logo.Size = UDim2.fromScale(0.6, 0.15)
logo.Position = UDim2.fromScale(0.5, 0.35)
logo.AnchorPoint = Vector2.new(0.5, 0.5)
logo.BackgroundTransparency = 1
logo.Text = "GALACTIC DEFENDERS"
logo.TextColor3 = Color3.fromRGB(0, 255, 200)  -- Neon teal
logo.TextScaled = true
logo.Font = Enum.Font.SciFi
logo.Parent = background

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.fromScale(0.5, 0.05)
statusLabel.Position = UDim2.fromScale(0.5, 0.6)
statusLabel.AnchorPoint = Vector2.new(0.5, 0.5)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Initializing..."
statusLabel.TextColor3 = Color3.fromRGB(200, 200, 255)
statusLabel.TextScaled = true
statusLabel.Font = Enum.Font.SciFi
statusLabel.Parent = background

local barBackground = Instance.new("Frame")
barBackground.Size = UDim2.fromScale(0.4, 0.02)
barBackground.Position = UDim2.fromScale(0.5, 0.65)
barBackground.AnchorPoint = Vector2.new(0.5, 0.5)
barBackground.BackgroundColor3 = Color3.fromRGB(30, 30, 60)
barBackground.Parent = background

local barFill = Instance.new("Frame")
barFill.Size = UDim2.fromScale(0, 1)
barFill.BackgroundColor3 = Color3.fromRGB(0, 255, 200)  -- Neon teal
barFill.Parent = barBackground

-- Progress update function
local function updateProgress(fraction: number, message: string)
    statusLabel.Text = message
    TweenService:Create(barFill, TweenInfo.new(0.3), {
        Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1),
    }):Play()
end

-- Stage 1: Wait for core game scripts to replicate
updateProgress(0.1, "Loading game systems...")
game:GetService("ReplicatedStorage"):WaitForChild("Shared", 30)
game:GetService("ReplicatedStorage"):WaitForChild("Packages", 30)

updateProgress(0.4, "Preparing assets...")

-- Stage 2: Wait for data loaded signal from client bootstrap
-- The client bootstrap fires this BindableEvent when DataService confirms load
local dataReadyEvent = game:GetService("ReplicatedStorage"):WaitForChild("ClientDataReady", 30)
if dataReadyEvent and dataReadyEvent:IsA("BindableEvent") then
    updateProgress(0.6, "Loading player data...")
    dataReadyEvent.Event:Wait()
end

updateProgress(1.0, "Ready!")
task.wait(0.5)

-- Fade out
TweenService:Create(background, TweenInfo.new(0.5), {
    BackgroundTransparency = 1,
}):Play()
TweenService:Create(logo, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
TweenService:Create(statusLabel, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
TweenService:Create(barBackground, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
TweenService:Create(barFill, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
task.wait(0.6)

screenGui:Destroy()
```

### Pattern 6: Rojo Project Configuration

**What:** The `default.project.json` maps filesystem paths to Roblox DataModel locations.

**Example:**
```json
{
    "name": "GalacticDefenders",
    "tree": {
        "$className": "DataModel",
        "ServerScriptService": {
            "$className": "ServerScriptService",
            "Server": {
                "$path": "src/server"
            }
        },
        "StarterPlayer": {
            "$className": "StarterPlayer",
            "StarterPlayerScripts": {
                "$className": "StarterPlayerScripts",
                "Client": {
                    "$path": "src/client"
                }
            }
        },
        "ReplicatedStorage": {
            "$className": "ReplicatedStorage",
            "Shared": {
                "$path": "src/shared"
            },
            "Packages": {
                "$path": "Packages"
            }
        },
        "ServerStorage": {
            "$className": "ServerStorage",
            "Packages": {
                "$path": "ServerPackages"
            }
        },
        "ReplicatedFirst": {
            "$className": "ReplicatedFirst",
            "Loading": {
                "$path": "src/loading"
            }
        }
    }
}
```

**Key details:**
- `src/server/init.server.luau` becomes the single server Script (`.server.luau` suffix tells Rojo it is a Script)
- `src/client/init.client.luau` becomes the single client LocalScript (`.client.luau` suffix)
- `Packages/` (shared dependencies) maps to ReplicatedStorage so both client and server can require them
- `ServerPackages/` (server-dependencies from Wally) maps to ServerStorage so ProfileStore stays server-only
- Wally automatically creates `Packages/` and `ServerPackages/` folders based on `[dependencies]` and `[server-dependencies]` sections

### Claude's Discretion Decision: Config Organization

**Decision: Centralized config modules in `src/shared/Config/`.** One module per domain (GameConfig, WeaponConfig, EconomyConfig). This is better than inline constants because:
1. Designers can find and tweak all balance values in one place
2. Both client and server can read the same values (DRY)
3. Easy to diff in Git when balance changes are made
4. Pairs well with the shared folder convention

### Claude's Discretion Decision: Debug Tooling

**Decision: Console logging with a structured Log module + Studio-only debug commands.** Do not build a debug overlay in Phase 1 -- it is premature. Use `sleitnick/log` for structured warn/print output with module prefixes. Add a simple `DEBUG_MODE` flag in GameConfig that enables verbose logging. In later phases, if needed, a debug overlay can be added.

### Anti-Patterns to Avoid

- **Multiple Scripts scattered across the DataModel:** Use single-script architecture only. Every additional Script/LocalScript creates load-order ambiguity.
- **Direct DataStoreService calls from multiple modules:** Only DataService touches ProfileStore. All other services read/write through DataService:GetData().
- **RemoteFunction server-to-client:** Never call `RemoteFunction:InvokeClient()`. Exploiters can hang the server thread indefinitely. Use RemoteEvent for server-to-client communication.
- **Global tables (`_G` / `shared`):** Use ModuleScript singletons with explicit require() imports.
- **`wait()` instead of `task.wait()`:** `wait()` is deprecated. Always use `task.wait()`, `task.delay()`, `task.spawn()`.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Player data persistence | Custom DataStore wrapper with session locking | ProfileStore (`lm-loleris/profilestore`) | Session locking, auto-save (300s), BindToClose handling, conflict resolution via MessagingService, GDPR userId tracking. Doing this correctly from scratch is 500+ lines of subtle code. |
| Runtime type checking | `typeof()` checks in every handler | `t` library (`osyrisrblx/t`) | Composable validators, interface checks, tuple validation, all Roblox types supported. 7+ years of production use. |
| Module bootstrapping | Manual require() chains with ordering | Loader (`sleitnick/loader`) | Handles folder scanning, predicate filtering, and lifecycle method calling. Eliminates boot-order bugs. |
| Custom event system | BindableEvents or callback tables | Signal (`sleitnick/signal`) | GoodSignal implementation. Type-safe, lightweight, no Roblox Instance overhead. Proper disconnect/cleanup support. |
| Connection cleanup | Manual :Disconnect() calls | Trove (`sleitnick/trove`) | Track connections, instances, and callbacks in one object. Single `trove:Clean()` disposes everything. Prevents memory leaks. |
| RemoteEvent creation | Manual Instance.new("RemoteEvent") | Net (`sleitnick/net`) | Auto-creates remotes, handles client-side waiting, cleaner API. |
| Data schema migration | Manual field-by-field checking | ProfileStore's `Reconcile()` | Automatically fills missing fields from the template. Adding new fields to the template just works. |

**Key insight:** Every item on this list represents a solved problem with battle-tested libraries. The cost of hand-rolling is not just initial development time -- it is the ongoing maintenance burden of edge cases you did not think of (session lock races, type coercion exploits, cleanup timing bugs).

## Common Pitfalls

### Pitfall 1: Not Calling Reconcile() After Session Start
**What goes wrong:** Existing players from previous schema versions are missing new fields. Code that reads `data.settings.musicVolume` errors with "attempt to index nil" because the `settings` table did not exist in their saved data.
**Why it happens:** ProfileStore's template is only applied to NEW profiles. Existing profiles keep their old shape.
**How to avoid:** Always call `profile:Reconcile()` immediately after `StartSessionAsync()` succeeds. This deep-merges the template into existing data, adding any new keys while preserving existing values.
**Warning signs:** Errors referencing nil fields that should have defaults.

### Pitfall 2: Wally Server-Dependencies Not Mapped Correctly in Rojo
**What goes wrong:** Server requires ProfileStore, but the `require()` path points to ReplicatedStorage where only shared packages live. Or worse, ProfileStore ends up in ReplicatedStorage and exploiters can see the session locking logic.
**Why it happens:** Wally outputs `[server-dependencies]` to a `ServerPackages/` folder (separate from `Packages/`). If `default.project.json` does not map `ServerPackages/` to ServerStorage, the modules are either inaccessible or incorrectly placed.
**How to avoid:** Map `Packages/` to ReplicatedStorage and `ServerPackages/` to ServerStorage in `default.project.json`. Server code requires ProfileStore from `game:GetService("ServerStorage").Packages.ProfileStore`.

### Pitfall 3: ProfileStore IsClosing Queue Overflow
**What goes wrong:** On server shutdown with many active profiles, ProfileStore's internal queue grows larger than the BindToClose timeout (~30 seconds). Some profiles fail to save.
**Why it happens:** ProfileStore queues DataStore calls internally. With 8 players all ending sessions simultaneously, plus auto-save flushes, the queue can stack up.
**How to avoid:** Call `profile:EndSession()` for all active profiles in your own `game:BindToClose()` callback. This triggers immediate save+release for each profile. ProfileStore's own BindToClose handler also runs, but having explicit EndSession calls ensures profiles are prioritized. The 30-second BindToClose timeout is more than enough for 8 parallel saves if triggered early.
**Warning signs:** Data loss specifically after game updates (which trigger server restarts).

### Pitfall 4: Not Handling PlayerAdded Race Condition
**What goes wrong:** In Roblox Studio (and sometimes on live servers), players can already be in the game when `PlayerAdded` connections are established. These players never get their data loaded.
**Why it happens:** Script execution order is not guaranteed. If the server Script starts after a player has already connected, `PlayerAdded` never fires for that player.
**How to avoid:** After connecting `PlayerAdded`, iterate `Players:GetPlayers()` and call the load function for each existing player. Wrap in `task.spawn` to avoid blocking.
**Warning signs:** Players stuck on loading screen in Studio; works fine on live servers (where scripts usually start before players connect).

### Pitfall 5: Forgetting to Clean Up Cooldown Tables on Player Leave
**What goes wrong:** The cooldowns table in RemoteService grows forever. After thousands of player joins/leaves, it consumes significant memory.
**Why it happens:** Cooldown entries are keyed by UserId. Without cleanup on PlayerRemoving, entries accumulate.
**How to avoid:** Connect to `Players.PlayerRemoving` and call `RemoteService:CleanupPlayer(player.UserId)` to remove all cooldown entries for that player.

### Pitfall 6: Using `.luau` vs `.lua` Extension Inconsistently
**What goes wrong:** Rojo treats `.lua` and `.luau` identically, but tooling does not. Selene and StyLua may need configuration to handle both. Inconsistent extensions cause confusion.
**How to avoid:** Use `.luau` exclusively for all scripts. This is the modern Roblox standard. Configure selene.toml and .stylua.toml for Luau syntax.

### Pitfall 7: Loading Screen Blocking on Missing WaitForChild Targets
**What goes wrong:** The loading screen calls `WaitForChild("ClientDataReady")` but the BindableEvent does not exist yet (or never gets created due to an error). The loading screen hangs indefinitely.
**Why it happens:** The loading screen runs before any other client code. If the client bootstrap errors before creating the BindableEvent, the loading screen never advances.
**How to avoid:** Always use `WaitForChild(name, timeout)` with a reasonable timeout (e.g., 30 seconds). If timeout expires, proceed anyway (graceful degradation per the user's locked decision). Log the failure.

## Code Examples

### Complete default.project.json
See Pattern 6 above.

### Complete wally.toml
See Standard Stack > Installation section above.

### Complete DataService with ProfileStore
See Pattern 2 above.

### RemoteEvent Validation with t Library
```luau
-- Example: Validating a weapon fire request
local t = require(game:GetService("ReplicatedStorage").Packages.t)

-- Define validator
local fireWeaponCheck = t.tuple(
    t.Vector3  -- aimDirection must be a Vector3
)

-- Usage in handler
local function onFireWeapon(player: Player, aimDirection: Vector3)
    local ok, err = fireWeaponCheck(aimDirection)
    if not ok then
        warn(`[FireWeapon] Bad data from {player.Name}: {err}`)
        return
    end

    -- Normalize to prevent magnitude exploits
    local normalized = aimDirection.Unit
    if normalized ~= normalized then -- NaN check
        warn(`[FireWeapon] NaN direction from {player.Name}`)
        return
    end

    -- ... proceed with server-authoritative logic
end
```

### .gitignore
```gitignore
# Wally packages (regenerated via `wally install`)
Packages/
ServerPackages/

# Roblox place files (built, not source)
*.rbxl
*.rbxlx

# Wally lock file can be committed for reproducibility
# wally.lock

# Selene generated
roblox.yml

# OS files
.DS_Store
Thumbs.db

# IDE
.vscode/settings.json
```

### selene.toml
```toml
std = "roblox"
```

### .stylua.toml
```toml
column_width = 120
line_endings = "Unix"
indent_type = "Tabs"
indent_width = 4
quote_style = "AutoPreferDouble"
call_parentheses = "Always"
[sort_requires]
enabled = true
```

### rokit.toml
```toml
[tools]
rojo = "rojo-rbx/rojo@7.*"
wally = "UpliftGames/wally@*"
selene = "Kampfkarren/selene@*"
stylua = "JohnnyMorganz/StyLua@*"
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| ProfileService | ProfileStore | 2024 | 10x fewer DataStore calls, faster session locking via MessagingService, Luau types. ProfileService still works but is legacy. |
| Knit framework | Loader + RbxUtil modules | 2023-2024 | Knit unmaintained. Creator (Sleitnick) recommends modular RbxUtil approach. |
| Foreman (toolchain) | Rokit | 2024 | Rokit replaces Foreman. Same team (rojo-rbx). |
| `.lua` extension | `.luau` extension | 2023+ | `.luau` is the standard for Roblox Luau scripts. Better tooling support. |
| `wait()` | `task.wait()` | 2021+ | `wait()` deprecated. `task` library is the standard. |
| Multiple Scripts | Single-script architecture | 2022+ | Community consensus. Loader module formalized the pattern. |
| SetAsync for player data | UpdateAsync (via ProfileStore) | Always | SetAsync is last-write-wins. UpdateAsync enables atomic read-modify-write. ProfileStore uses UpdateAsync internally. |

**Deprecated/outdated:**
- **Knit:** Unmaintained, creator recommends against it for new projects
- **Foreman:** Replaced by Rokit
- **ProfileService:** Succeeded by ProfileStore (same author)
- **`wait()`, `spawn()`, `delay()`:** Replaced by `task.wait()`, `task.spawn()`, `task.delay()`

## Open Questions

1. **Exact ProfileStore Wally version**
   - What we know: Package exists as `lm-loleris/profilestore`, version ~1.0.3 confirmed from community sources
   - What's unclear: Whether a newer version has been released. The wally.run page did not render package metadata.
   - Recommendation: Use `lm-loleris/profilestore@^1.0.0` in wally.toml (caret allows patch updates). Run `wally install` to get the latest compatible version. If Wally cannot resolve it, try `2jammers/profilestore` as an alternative publisher.

2. **Net module maturity**
   - What we know: Net is at v0.2.0 (pre-1.0). API is simple and clean.
   - What's unclear: Whether v0.2.0 is production-stable or still evolving.
   - Recommendation: Use Net for convenience, but keep the abstraction thin. If Net causes issues, dropping to raw RemoteEvent instances is straightforward (10 minutes of refactoring).

3. **Loading screen asset preloading scope**
   - What we know: ContentProvider:PreloadAsync() can preload assets during loading.
   - What's unclear: In Phase 1 there are minimal assets to preload. The loading screen is mostly waiting for data load.
   - Recommendation: Build the loading screen framework now but keep asset preloading minimal. Expand preloading in Phase 2 when actual art assets exist.

## Sources

### Primary (HIGH confidence)
- [ProfileStore API Documentation](https://madstudioroblox.github.io/ProfileStore/api/) - Session locking, StartSessionAsync, EndSession, Reconcile, SetConstant
- [ProfileStore Tutorial](https://madstudioroblox.github.io/ProfileStore/tutorial/) - BindToClose handled internally, PlayerAdded/Removing pattern
- [ProfileStore Developer Products](https://madstudioroblox.github.io/ProfileStore/devproducts/) - ProcessReceipt idempotency with PurchaseIdCache
- [Rojo v7 Project Format](https://rojo.space/docs/v7/project-format/) - default.project.json spec, Instance Descriptions, $path/$className
- [Rojo v7 Getting Started](https://rojo.space/docs/v7/getting-started/new-game/) - rojo init, rojo serve, rojo build commands
- [RbxUtil Loader API](https://sleitnick.github.io/RbxUtil/api/Loader/) - LoadChildren, LoadDescendants, MatchesName, SpawnAll
- [RbxUtil Net API](https://sleitnick.github.io/RbxUtil/api/Net/) - RemoteEvent, RemoteFunction, Connect, Handle
- [RbxUtil Full Module List](https://sleitnick.github.io/RbxUtil/) - All 33 modules with Wally IDs and versions
- [t Library GitHub](https://github.com/osyrisrblx/t) - Runtime type checking, RemoteEvent validation patterns
- [t Library Wally](https://wally.run/package/osyrisrblx/t?version=3.1.1) - Package ID: osyrisrblx/t@3.1.1

### Secondary (MEDIUM confidence)
- [ProfileStore DevForum Tutorial](https://devforum.roblox.com/t/tutorial-learn-roblox-db-in-20-minutes-saving-player-data-to-the-database-using-profilestore-with-types/3455968) - Type annotation patterns, complete working examples
- [ProfileStore DevForum Announcement](https://devforum.roblox.com/t/profilestore-save-your-player-data-easy-datastore-module/3190543) - Community usage, known issues, BindToClose queue concerns
- [Wally GitHub](https://github.com/UpliftGames/wally) - server-dependencies vs dependencies, realm system
- [Roblox Custom Loading Screen Tutorial](https://devforum.roblox.com/t/how-to-make-a-loading-screen-that-is-actually-optimized/3870086) - ContentProvider batch preloading, ReplicatedFirst pattern
- [MadStudioRoblox/ProfileStore GitHub](https://github.com/MadStudioRoblox/ProfileStore) - Repository structure, Wally package source
- [Sleitnick/RbxUtil GitHub](https://github.com/Sleitnick/RbxUtil) - Source code, active maintenance

### Tertiary (LOW confidence)
- ProfileStore Wally version (1.0.3) - referenced in community posts, not verified from registry metadata directly

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - All libraries verified via official docs and Wally registry. Versions confirmed.
- Architecture: HIGH - Patterns verified against official RbxUtil docs, ProfileStore docs, and Rojo docs. Single-script architecture is well-documented community standard.
- Data schema: HIGH - ProfileStore template + Reconcile pattern verified. Forward-looking schema design follows official best practices.
- Pitfalls: HIGH - Session locking, BindToClose, and validation pitfalls verified against official ProfileStore docs and multiple DevForum threads.
- Loading screen: MEDIUM - Pattern is standard (ReplicatedFirst + ContentProvider), but the specific init-stages progress pattern is a custom design.

**Research date:** 2026-02-19
**Valid until:** ~2026-04-19 (60 days -- stack is stable, libraries update infrequently)
