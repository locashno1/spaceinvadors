# Architecture Research: Galactic Defenders

**Domain:** Roblox multiplayer co-op wave shooter with pet/economy systems
**Researched:** 2026-02-19
**Confidence:** MEDIUM-HIGH (official Roblox docs verified core patterns; community patterns verified across multiple DevForum sources)

## Standard Architecture

### System Overview

```
CLIENT (per player)                                SERVER (authoritative)
================================                   ================================

StarterGui/                                        ServerScriptService/
  HUDController                                      GameManager (orchestrator)
  ShopUI                                             WaveManager
  PetInventoryUI                                     EnemyManager
  LobbyUI                                            WeaponManager
                                                     EconomyManager
StarterPlayerScripts/                                PetManager
  InputController                                    DataManager
  CameraController                                   ShopManager
  WeaponViewController                               LobbyManager
  EnemyVisualController
  SoundController                                  ServerStorage/
  PetVisualController                                EnemyTemplates/
                                                     WeaponTemplates/
ReplicatedStorage/ (shared)                          PetTemplates/
  RemoteEvents/                                      MapAssets/
  RemoteFunctions/
  SharedModules/
    Config (weapon stats, enemy stats, etc.)
    Types (shared type definitions)
    Utils (math helpers, formatters)
  Assets/
    UI templates, shared VFX
```

### Component Responsibilities

| Component | Side | Responsibility | Typical Implementation |
|-----------|------|----------------|------------------------|
| **GameManager** | Server | Top-level orchestrator: lobby phase, wave phase, game-over phase, session lifecycle | Single Script in ServerScriptService, requires all other managers |
| **WaveManager** | Server | Wave progression, enemy composition per wave, intermission timers, difficulty scaling, boss wave triggers | ModuleScript required by GameManager |
| **EnemyManager** | Server | Enemy spawning, pooling, HP tracking, damage application, death/loot drops, pathfinding/movement | ModuleScript with OOP per-enemy-type classes |
| **WeaponManager** | Server | Authoritative hit detection (raycasting), damage calculation, ammo validation, weapon ownership | ModuleScript; processes fire requests from clients |
| **EconomyManager** | Server | Currency ledger (Dollars + Stars), purchase validation, price lookups, Robux purchase processing via MarketplaceService | ModuleScript; never trusts client-reported values |
| **PetManager** | Server | Pet inventory, gacha roll logic, equip/unequip, buff calculation, recycle-for-Stars | ModuleScript with pet data tables |
| **DataManager** | Server | DataStoreService wrapper: load on PlayerAdded, save on PlayerRemoving, autosave every 60s, BindToClose | ModuleScript; single source of truth for persistence |
| **ShopManager** | Server | Validates purchase requests (weapon shop, egg shop, Robux shop), delegates to EconomyManager | ModuleScript processing RemoteFunction invocations |
| **LobbyManager** | Server | Player ready state, countdown, min/max player logic, mid-session join handling | ModuleScript; transitions GameManager to wave phase |
| **InputController** | Client | Key/mouse/touch input capture, fires RemoteEvents for actions (shoot, interact, buy) | LocalScript in StarterPlayerScripts |
| **CameraController** | Client | First-person / third-person toggle, camera follow, aim assist feel | LocalScript |
| **WeaponViewController** | Client | Muzzle flash, recoil animation, projectile trail VFX, ammo counter sync | LocalScript; renders weapon visuals client-side |
| **EnemyVisualController** | Client | Client-side enemy animation, health bar display, death VFX, damage numbers | LocalScript; reads replicated enemy state |
| **HUDController** | Client | All UI updates: HP bars, currency, wave info, killfeed, scoreboard | LocalScript in StarterGui |
| **SoundController** | Client | Spatial audio for weapons, enemy sounds, ambient music, UI feedback sounds | LocalScript |
| **PetVisualController** | Client | Pet model rendering, follow-player animation, buff indicator display | LocalScript |

## Recommended Project Structure (Roblox Data Model)

```
game
├── Workspace/
│   ├── Map/                           # Space station geometry, spawn points
│   │   ├── DefenseZone/               # Where players fight (turrets, cover)
│   │   ├── SpawnPoints/               # Player spawn locations
│   │   ├── EnemySpawnPoints/          # Where aliens appear (multiple directions)
│   │   ├── ShopArea/                  # Weapon Shop NPC + Egg Shop NPC locations
│   │   └── LobbyArea/                # Pre-game waiting zone
│   ├── Lighting/                      # Neon lighting effects
│   └── Terrain/                       # Skybox anchor (space environment)
│
├── ServerScriptService/
│   ├── Main.server.lua                # Entry point: requires all managers, boots game
│   ├── Services/                      # Server-side manager modules
│   │   ├── GameManager.lua            # State machine: Lobby → Wave → GameOver
│   │   ├── WaveManager.lua            # Wave definitions, spawning schedule
│   │   ├── EnemyManager.lua           # Enemy lifecycle, pooling, AI
│   │   ├── WeaponManager.lua          # Hit detection, damage, ammo
│   │   ├── EconomyManager.lua         # Currency ledger, purchase validation
│   │   ├── PetManager.lua             # Gacha rolls, inventory, buffs
│   │   ├── DataManager.lua            # DataStoreService CRUD
│   │   ├── ShopManager.lua            # Purchase request handler
│   │   └── LobbyManager.lua           # Ready system, countdown
│   └── Handlers/                      # RemoteEvent/Function connection scripts
│       ├── WeaponHandler.lua          # Connects weapon remotes to WeaponManager
│       ├── ShopHandler.lua            # Connects shop remotes to ShopManager
│       └── PetHandler.lua             # Connects pet remotes to PetManager
│
├── ServerStorage/
│   ├── EnemyTemplates/                # Enemy model prefabs (6 types + bosses)
│   │   ├── Scout.rbxm
│   │   ├── Fighter.rbxm
│   │   ├── Bomber.rbxm
│   │   ├── Tank.rbxm
│   │   ├── Swarm.rbxm
│   │   ├── Stealth.rbxm
│   │   └── Bosses/
│   ├── WeaponTemplates/               # Weapon model prefabs (7 weapons)
│   ├── PetTemplates/                  # Pet model prefabs (by rarity tier)
│   └── VFX/                          # Server-spawned visual effects
│
├── ReplicatedStorage/
│   ├── Remotes/                       # All RemoteEvents and RemoteFunctions
│   │   ├── WeaponRemotes/
│   │   │   ├── FireWeapon (RemoteEvent)
│   │   │   ├── ReloadWeapon (RemoteEvent)
│   │   │   └── SwitchWeapon (RemoteEvent)
│   │   ├── ShopRemotes/
│   │   │   ├── BuyWeapon (RemoteFunction)
│   │   │   ├── UpgradeWeapon (RemoteFunction)
│   │   │   ├── BuyEgg (RemoteFunction)
│   │   │   └── PromptRobuxPurchase (RemoteEvent)
│   │   ├── PetRemotes/
│   │   │   ├── EquipPet (RemoteFunction)
│   │   │   ├── UnequipPet (RemoteFunction)
│   │   │   └── RecyclePet (RemoteFunction)
│   │   ├── GameRemotes/
│   │   │   ├── PlayerReady (RemoteEvent)
│   │   │   ├── WaveStarted (RemoteEvent)
│   │   │   ├── WaveCompleted (RemoteEvent)
│   │   │   ├── GameOver (RemoteEvent)
│   │   │   └── PlayerDied (RemoteEvent)
│   │   └── DataRemotes/
│   │       └── PlayerDataLoaded (RemoteEvent)
│   ├── SharedModules/
│   │   ├── Config/
│   │   │   ├── WeaponConfig.lua       # Weapon stats (damage, fire rate, range)
│   │   │   ├── EnemyConfig.lua        # Enemy stats (HP, speed, damage, rewards)
│   │   │   ├── WaveConfig.lua         # Wave compositions, timing
│   │   │   ├── PetConfig.lua          # Pet stats, rarity weights, buff values
│   │   │   ├── EconomyConfig.lua      # Prices, currency reward values
│   │   │   └── GameConfig.lua         # Player HP, base HP, respawn time, etc.
│   │   ├── Types.lua                  # Shared type definitions
│   │   └── Utils.lua                  # Math helpers, string formatters
│   └── Assets/
│       ├── UITemplates/               # Reusable UI component templates
│       └── SharedVFX/                 # VFX both client and server reference
│
├── StarterGui/
│   ├── HUD/                          # Main gameplay HUD
│   │   ├── HUDController.client.lua
│   │   ├── HealthBar (ScreenGui)
│   │   ├── BaseHealthBar (ScreenGui)
│   │   ├── CurrencyDisplay (ScreenGui)
│   │   ├── WaveInfo (ScreenGui)
│   │   ├── Killfeed (ScreenGui)
│   │   ├── WeaponInfo (ScreenGui)
│   │   └── Scoreboard (ScreenGui)
│   ├── ShopUI/                       # Shop interface
│   │   └── ShopController.client.lua
│   ├── PetUI/                        # Pet inventory interface
│   │   └── PetController.client.lua
│   ├── LobbyUI/                      # Lobby/ready screen
│   │   └── LobbyController.client.lua
│   └── GameOverUI/                   # Game over screen
│       └── GameOverController.client.lua
│
├── StarterPlayerScripts/
│   ├── InputController.client.lua     # Input capture and remote firing
│   ├── CameraController.client.lua    # FPS/TPS toggle, aim
│   ├── WeaponViewController.client.lua # Client-side weapon visuals
│   ├── EnemyVisualController.client.lua # Client-side enemy rendering
│   ├── SoundController.client.lua     # Audio management
│   └── PetVisualController.client.lua # Pet following + visual effects
│
├── StarterCharacterScripts/
│   └── CharacterSetup.client.lua      # Per-character initialization
│
├── ReplicatedFirst/
│   └── LoadingScreen.client.lua       # Loading screen (runs before anything else)
│
├── Lighting/                         # Neon atmosphere, ColorCorrection, Bloom
│
└── SoundService/                     # Global sound settings
```

### Structure Rationale

- **ServerScriptService/Services/:** All server logic lives as ModuleScripts required by a single `Main.server.lua` entry point. This "single-script architecture" gives explicit control over initialization order and avoids race conditions between scripts.
- **ServerScriptService/Handlers/:** Thin adapter layer that connects RemoteEvents to manager methods. Keeps networking concerns separate from game logic. Each handler validates input, rate-limits, and delegates.
- **ServerStorage/:** Templates and prefabs the client should never see until spawned. Cloning from ServerStorage to Workspace is the standard Roblox pattern for enemy/weapon instantiation.
- **ReplicatedStorage/Remotes/:** All RemoteEvents and RemoteFunctions organized by system. Both client and server can reference them. Naming convention: verb-noun (FireWeapon, BuyEgg).
- **ReplicatedStorage/SharedModules/Config/:** Configuration tables readable by both client (for UI display, predictions) and server (for authoritative logic). Single source of truth for game balance values.
- **StarterGui/:** UI ScreenGuis with per-screen LocalScript controllers. Each UI system is self-contained.
- **StarterPlayerScripts/:** Client-side controllers that persist across character respawns. Input, camera, and visual controllers go here because they should not restart on death.
- **StarterCharacterScripts/:** Scripts that run per-character-spawn. Only CharacterSetup goes here for things that need to reset on respawn.
- **ReplicatedFirst/:** Loading screen only. Runs before any other client code, ensuring players see a loading screen while assets stream in.

## Architectural Patterns

### Pattern 1: Server-Authoritative State Machine (GameManager)

**What:** The GameManager runs a finite state machine with states: `Lobby`, `Countdown`, `WaveActive`, `Intermission`, `GameOver`. All state transitions happen server-side and are broadcast to clients via RemoteEvents.

**When to use:** Always. This is the backbone of the game loop. No client should ever determine what phase the game is in.

**Trade-offs:** Adds latency to phase transitions (clients learn about state changes after the server decides), but prevents exploits and ensures all 8 players see consistent state.

**Example:**
```lua
-- ServerScriptService/Services/GameManager.lua
local GameManager = {}

local STATE = {
    LOBBY = "Lobby",
    COUNTDOWN = "Countdown",
    WAVE_ACTIVE = "WaveActive",
    INTERMISSION = "Intermission",
    GAME_OVER = "GameOver",
}

local currentState = STATE.LOBBY

function GameManager.TransitionTo(newState: string)
    currentState = newState
    -- Broadcast to all clients
    Remotes.GameRemotes.StateChanged:FireAllClients(newState)

    if newState == STATE.WAVE_ACTIVE then
        WaveManager.StartNextWave()
    elseif newState == STATE.INTERMISSION then
        task.delay(30, function() -- 30-second intermission
            GameManager.TransitionTo(STATE.WAVE_ACTIVE)
        end)
    elseif newState == STATE.GAME_OVER then
        DataManager.SaveAllPlayers()
    end
end

return GameManager
```

### Pattern 2: Client-Predicted, Server-Validated Actions

**What:** The client fires a weapon locally (plays animation, muzzle flash, sound) and simultaneously sends a fire request to the server. The server performs the authoritative raycast, calculates damage, and applies it. If the server rejects the action (e.g., no ammo), the client rolls back.

**When to use:** For all weapon fire events. Provides responsive feel despite network latency.

**Trade-offs:** Slight visual desync possible (client shows hit but server says miss). Acceptable for a co-op PvE game where millisecond accuracy matters less than in PvP.

**Example:**
```lua
-- CLIENT: StarterPlayerScripts/InputController.client.lua
local function onShoot()
    -- Immediate local feedback
    WeaponViewController.PlayMuzzleFlash()
    SoundController.PlayWeaponSound(equippedWeapon)
    -- Send to server for authoritative processing
    Remotes.WeaponRemotes.FireWeapon:FireServer(aimDirection)
end

-- SERVER: ServerScriptService/Handlers/WeaponHandler.lua
Remotes.WeaponRemotes.FireWeapon.OnServerEvent:Connect(function(player, aimDirection)
    -- Validate
    if not WeaponManager.HasAmmo(player) then return end
    if not WeaponManager.CanFire(player) then return end -- rate limit

    -- Server raycast from player's weapon position
    local hit, target = WeaponManager.PerformRaycast(player, aimDirection)
    if hit and target then
        EnemyManager.ApplyDamage(target, WeaponManager.GetDamage(player))
    end
    WeaponManager.ConsumeAmmo(player)
end)
```

### Pattern 3: Centralized Data Manager with Session Cache

**What:** All player data loads once on `PlayerAdded` into an in-memory session cache (Luau table). All systems read/write to this cache. Persistence happens on `PlayerRemoving`, periodic autosave (every 60 seconds), and `game:BindToClose`. DataStoreService is never called during gameplay except for saves.

**When to use:** Always for DataStoreService interaction. Direct DataStore calls scattered across modules cause race conditions, throttling, and data loss.

**Trade-offs:** All data must fit in a single DataStore key per player (4MB limit, but player data will be far under this). Requires careful session-locking if the same player joins two servers simultaneously.

**Example:**
```lua
-- ServerScriptService/Services/DataManager.lua
local DataManager = {}
local DataStoreService = game:GetService("DataStoreService")
local playerStore = DataStoreService:GetDataStore("PlayerData_v1")
local sessionData = {} -- { [userId] = { dollars = 0, stars = 0, weapons = {}, pets = {}, ... } }

local DEFAULT_DATA = {
    dollars = 0,
    stars = 0,
    weapons = { "Pistol" },
    weaponUpgrades = {},
    pets = {},
    equippedPet = nil,
    highestWave = 0,
    checkpoint = 0,
}

function DataManager.LoadPlayer(player: Player)
    local userId = player.UserId
    local success, data = pcall(function()
        return playerStore:GetAsync("Player_" .. userId)
    end)
    if success and data then
        sessionData[userId] = data
    else
        sessionData[userId] = table.clone(DEFAULT_DATA)
    end
    return sessionData[userId]
end

function DataManager.GetData(player: Player): typeof(DEFAULT_DATA)
    return sessionData[player.UserId]
end

function DataManager.SavePlayer(player: Player)
    local userId = player.UserId
    local data = sessionData[userId]
    if not data then return end
    local success, err = pcall(function()
        playerStore:SetAsync("Player_" .. userId, data)
    end)
    if not success then
        warn("[DataManager] Save failed for", userId, ":", err)
    end
end

return DataManager
```

### Pattern 4: OOP Enemy Classes with Centralized Manager

**What:** Each enemy type is a Luau class (using metatables) with shared interface: `new()`, `Update()`, `TakeDamage()`, `Die()`, `GetPosition()`. The EnemyManager holds all active enemy instances in a flat table and iterates them on a Heartbeat loop. Enemies are cloned from ServerStorage templates.

**When to use:** For managing the 6 enemy types + bosses. OOP per-enemy-type keeps behavior encapsulated while the centralized manager controls lifecycle and iteration.

**Trade-offs:** OOP with metatables is idiomatic Luau and works well up to ~100-200 active enemies. Beyond that, consider entity pooling and disabling Humanoids.

**Example:**
```lua
-- ServerScriptService/Services/EnemyManager.lua
local EnemyManager = {}
local activeEnemies = {} -- { [id] = enemyObject }
local nextId = 0

function EnemyManager.SpawnEnemy(enemyType: string, spawnPosition: Vector3)
    nextId += 1
    local template = ServerStorage.EnemyTemplates:FindFirstChild(enemyType)
    local model = template:Clone()
    model:SetPrimaryPartCFrame(CFrame.new(spawnPosition))
    model.Parent = workspace.Enemies

    local EnemyClass = require(script.EnemyClasses[enemyType])
    local enemy = EnemyClass.new(nextId, model)
    activeEnemies[nextId] = enemy
    return enemy
end

function EnemyManager.Update(dt: number)
    for id, enemy in activeEnemies do
        enemy:Update(dt)
        if enemy:HasReachedBase() then
            BaseManager.TakeDamage(enemy.baseDamage)
            enemy:Die()
            activeEnemies[id] = nil
        end
    end
end

-- Connected to RunService.Heartbeat in Main.server.lua
return EnemyManager
```

### Pattern 5: RemoteEvent Validation Layer (Handlers)

**What:** Thin handler scripts sit between RemoteEvents and manager modules. They validate all incoming client data: type-check arguments, rate-limit per player, verify player state (alive? in correct game phase?), then delegate to the appropriate manager.

**When to use:** Every RemoteEvent and RemoteFunction. Never connect a remote directly to a manager method without validation.

**Trade-offs:** Adds a layer of indirection. Worth it because exploiters will send malformed data, fire events at wrong times, and spam requests.

**Example:**
```lua
-- ServerScriptService/Handlers/ShopHandler.lua
local RATE_LIMIT = 1 -- 1 purchase per second per player
local lastPurchase = {} -- { [userId] = tick() }

Remotes.ShopRemotes.BuyWeapon.OnServerInvoke = function(player, weaponName)
    -- Type validation
    if typeof(weaponName) ~= "string" then return false, "Invalid request" end

    -- Rate limit
    local now = tick()
    if lastPurchase[player.UserId] and (now - lastPurchase[player.UserId]) < RATE_LIMIT then
        return false, "Too fast"
    end
    lastPurchase[player.UserId] = now

    -- Game state validation
    if GameManager.GetState() == "WaveActive" then
        return false, "Cannot shop during wave" -- or allow it, design decision
    end

    -- Delegate to manager
    return ShopManager.ProcessWeaponPurchase(player, weaponName)
end
```

## Data Flow

### Core Game Loop Data Flow

```
[Wave Start - Server]
    |
    v
WaveManager                       EnemyManager
 defines composition  --------->   spawns enemies from templates
                                        |
                                        v
                              Enemy:Update() each Heartbeat
                              (move toward base or players)
                                        |
                          +-------------+-------------+
                          |                           |
                    Enemy reaches base          Player shoots
                          |                           |
                          v                           v
                    BaseTakeDamage            FireWeapon RemoteEvent
                    (Base HP -= dmg)          (client --> server)
                          |                           |
                          v                           v
                    If Base HP <= 0           WeaponHandler validates
                    GameOver                  WeaponManager raycasts
                                                      |
                                                      v
                                              EnemyManager.ApplyDamage()
                                                      |
                                              +-------+-------+
                                              |               |
                                        Enemy alive      Enemy dies
                                        (HP updated,     (loot drop,
                                         replicated)      remove model)
                                                               |
                                                               v
                                                      EconomyManager
                                                      (award Dollars to killer,
                                                       maybe spawn Star pickup)
                                                               |
                                                               v
                                                      If all enemies dead:
                                                      WaveManager.WaveComplete()
                                                               |
                                                               v
                                                      Intermission (30s)
                                                      then next wave
```

### Client-Server Communication Map

```
CLIENT --> SERVER (RemoteEvents, player-initiated)
=====================================================
FireWeapon          : aimDirection (Vector3)
ReloadWeapon        : (no args)
SwitchWeapon        : weaponName (string)
PlayerReady         : (no args)
PromptRobuxPurchase : productId (number)
EquipPet            : petId (string) --> returns success (RemoteFunction)
UnequipPet          : (no args) --> returns success (RemoteFunction)
RecyclePet          : petId (string) --> returns success (RemoteFunction)
BuyWeapon           : weaponName (string) --> returns success, message (RemoteFunction)
UpgradeWeapon       : weaponName, stat (string) --> returns success (RemoteFunction)
BuyEgg              : eggTier (string) --> returns success, petResult (RemoteFunction)

SERVER --> ALL CLIENTS (RemoteEvents, broadcast)
=====================================================
StateChanged        : newState (string)
WaveStarted         : waveNumber (number), enemyCount (number)
WaveCompleted       : waveNumber (number), rewards (table)
GameOver            : stats (table)
EnemySpawned        : enemyId, enemyType, position (for client-side VFX)
EnemyDied           : enemyId, killerName (for killfeed)
BaseHealthChanged   : newHP (number)

SERVER --> SPECIFIC CLIENT (RemoteEvents, targeted)
=====================================================
PlayerDataLoaded    : initialData (table)
CurrencyChanged     : dollars (number), stars (number)
WeaponAcquired      : weaponName (string)
PetAcquired         : petData (table)
PlayerDied          : respawnTime (number)
PlayerRespawned     : (no args)
DamageDealt         : amount (number), enemyId -- for damage numbers UI
```

### State Management

```
SERVER (source of truth)
    |
    +--> sessionData[userId] table       (in-memory, modified by managers)
    |       |
    |       +--> DataStoreService        (persisted on save/leave/autosave)
    |
    +--> gameState (GameManager)         (Lobby/Wave/Intermission/GameOver)
    |       |
    |       +--> FireAllClients          (replicated to all clients)
    |
    +--> activeEnemies table             (server-authoritative enemy state)
    |       |
    |       +--> Enemy models in Workspace (automatically replicated by Roblox)
    |
    +--> Roblox auto-replication         (Instance property changes on server
            |                             auto-sync to clients via data model)
            +--> Humanoid.Health
            +--> IntValue/StringValue changes (leaderboard stats)
            +--> Model position/CFrame
```

### Key Data Flows

1. **Player Joins:** `PlayerAdded` --> `DataManager.LoadPlayer()` --> session cache populated --> `PlayerDataLoaded:FireClient()` --> client HUD initializes with player's currencies, weapons, pets

2. **Weapon Fire:** Client input --> local VFX prediction --> `FireWeapon:FireServer(aim)` --> handler validates --> `WeaponManager.PerformRaycast()` --> hit? --> `EnemyManager.ApplyDamage()` --> enemy dies? --> `EconomyManager.AwardKill()` --> `CurrencyChanged:FireClient()`

3. **Shop Purchase:** Client clicks buy --> `BuyWeapon:InvokeServer(name)` --> handler validates --> `EconomyManager.CanAfford()?` --> deduct currency --> add weapon to session data --> return success --> client updates UI

4. **Gacha Roll:** Client clicks buy egg --> `BuyEgg:InvokeServer(tier)` --> validate Stars balance --> weighted random roll against PetConfig rarity table --> add pet with unique ID to session data --> return pet result --> client plays egg-opening animation

5. **Wave Completion:** All enemies dead --> `WaveManager.WaveComplete()` --> update checkpoint if boss wave --> `WaveCompleted:FireAllClients()` --> start intermission timer --> `WaveStarted:FireAllClients()` after 30s

6. **Data Save:** `PlayerRemoving` --> `DataManager.SavePlayer()` --> pcall `SetAsync` --> also triggered every 60s by autosave coroutine --> also triggered by `game:BindToClose` for server shutdown

## Scaling Considerations

| Scale | Architecture Adjustments |
|-------|--------------------------|
| 1-4 players, 20 enemies | No optimization needed. Standard Humanoid NPCs work fine. Server handles all AI on Heartbeat. |
| 5-8 players, 50-80 enemies | Avoid per-enemy scripts. Use centralized EnemyManager iterating a flat table. Consider disabling `Humanoid.AutoRotate` and unnecessary Humanoid states to reduce overhead. |
| 8 players, 100-200 enemies (endless waves) | **Drop Humanoids entirely** for enemies -- use simple Parts with CFrame manipulation for movement. Client-side rendering controller interpolates positions. Pool enemy models instead of Clone/Destroy. Use `workspace:BulkMoveTo()` for batch CFrame updates. |
| High wave counts (50+) | Enemy stat scaling via config multipliers, not new enemy types. Reduce particle effects. Cull off-screen enemies on client. Server-side spatial hashing for raycast optimization. |

### Scaling Priorities

1. **First bottleneck: Enemy count on server.** Humanoids are expensive. At 50+ enemies, switch from Humanoid-based movement to CFrame-based movement updated in a single Heartbeat loop. This alone can push capacity from ~80 to ~300+ enemies.

2. **Second bottleneck: Network traffic.** Replicating 100+ enemy model movements generates significant network traffic. Mitigation: use `StreamingEnabled` with aggressive `StreamingMinRadius`, and consider sending batched position updates via a single RemoteEvent rather than relying on automatic replication for enemy positions in endless mode.

3. **Third bottleneck: Client rendering.** 100+ enemy models with full mesh/texture detail will lag low-end clients (many Roblox players are on mobile). Mitigation: LOD system via client controller -- reduce detail/disable particles for distant enemies. Use `Model.LevelOfDetail = StreamingMesh` where supported.

## Anti-Patterns

### Anti-Pattern 1: One Script Per Enemy

**What people do:** Place a Script inside each enemy model that manages its own AI, pathfinding, and health.
**Why it's wrong:** 50+ scripts running independently causes severe server lag. Each script has its own coroutine overhead, makes centralized management impossible, and creates race conditions when enemies need to coordinate (e.g., boss spawning minions).
**Do this instead:** Single EnemyManager module with a flat table of enemy objects, iterated once per Heartbeat. Enemy "classes" are ModuleScripts defining behavior, not running scripts.

### Anti-Pattern 2: Trusting Client Currency/Damage Values

**What people do:** Client calculates damage or currency and sends the final value to server: `DealDamage:FireServer(enemyId, 500)`.
**Why it's wrong:** Exploiters can send arbitrary values. In a monetized game with Robux purchases, this is catastrophic -- players can give themselves infinite premium currency.
**Do this instead:** Client sends intent only (`FireWeapon:FireServer(aimDirection)`). Server looks up weapon damage from config, validates the hit, and applies damage. Client never reports numbers.

### Anti-Pattern 3: Direct DataStore Calls from Multiple Modules

**What people do:** EconomyManager calls `SetAsync` when currency changes, PetManager calls `SetAsync` when pets change, WeaponManager calls `SetAsync` on upgrade.
**Why it's wrong:** DataStoreService has rate limits (60 + 10*players requests/minute for SetAsync). Multiple modules saving independently will quickly throttle, causing data loss. Also creates race conditions where partial data is saved.
**Do this instead:** Single DataManager owns all DataStore interaction. Other modules modify the in-memory session cache via `DataManager.GetData(player).dollars += amount`. DataManager saves the entire player table periodically and on leave.

### Anti-Pattern 4: Placing Server Logic in ReplicatedStorage

**What people do:** Put ModuleScripts with server-side game logic (damage formulas, loot tables, admin commands) in ReplicatedStorage because "it's convenient."
**Why it's wrong:** Everything in ReplicatedStorage is visible to clients. Exploiters can decompile and read the code, learning exact damage formulas, drop rates, and potentially finding vulnerabilities.
**Do this instead:** Server-only logic goes in ServerScriptService or ServerStorage. Only config tables that the client legitimately needs (for UI display) go in ReplicatedStorage.

### Anti-Pattern 5: Using RemoteFunction Server-to-Client

**What people do:** Server calls `RemoteFunction:InvokeClient(player)` to request data from the client.
**Why it's wrong:** Per official Roblox docs, if the client disconnects mid-invocation the server throws an error. If the client never returns a value, the server thread yields forever. An exploiter can intentionally hang the server.
**Do this instead:** Use RemoteEvents for server-to-client communication (fire-and-forget). If you need a response from the client, use a RemoteEvent pair (server fires one, client fires another back) with a timeout.

## Integration Points

### Roblox Platform Services

| Service | Integration Pattern | Notes |
|---------|---------------------|-------|
| **DataStoreService** | Wrapped by DataManager. `GetAsync` on join, `SetAsync` on leave/autosave. Use pcall for all calls. | Rate limits: ~60 + 10*players req/min. Always version your data keys (e.g., `PlayerData_v1`) so schema changes don't corrupt existing data. |
| **MarketplaceService** | `ProcessReceipt` callback in EconomyManager for Robux purchases. `PromptProductPurchase` triggered by client shop UI. | ProcessReceipt must return `Enum.ProductPurchaseDecision.PurchaseGranted` only AFTER successfully granting items and saving to DataStore. Idempotent handling required. |
| **PathfindingService** | Used by EnemyManager for ground-based enemy navigation. Create paths, follow waypoints via `Humanoid:MoveTo()` or CFrame lerp. | Expensive for many simultaneous paths. Cache paths where possible. For simple "move toward player" behavior, direct CFrame interpolation is cheaper than pathfinding. |
| **CollectionService** | Tag enemies, weapons, interactables for batch operations. Client-side controllers use tags to find relevant instances for VFX/audio. | Tags replicate server to client automatically. Use for the Binder pattern: tag applied --> component object created. |
| **Players** | `PlayerAdded`, `PlayerRemoving` events drive data loading/saving and session lifecycle. | Always handle `PlayerRemoving` AND `game:BindToClose` -- server shutdown does not fire PlayerRemoving for remaining players. |
| **RunService** | `Heartbeat` for server-side enemy update loop. `RenderStepped` on client for smooth visual interpolation. | Never do heavy computation in RenderStepped -- it blocks rendering. Use Heartbeat for logic, RenderStepped only for visual smoothing. |
| **TweenService** | Client-side UI animations, smooth visual transitions. | Server can use it for non-critical visual interpolation but prefer CFrame math for authoritative movement. |

### Internal Boundaries

| Boundary | Communication | Direction | Notes |
|----------|---------------|-----------|-------|
| GameManager <-> WaveManager | Direct function calls | Bidirectional | Same server process. GameManager calls `WaveManager.StartNextWave()`, WaveManager calls `GameManager.TransitionTo()` on wave complete. |
| GameManager <-> LobbyManager | Direct function calls | Bidirectional | LobbyManager signals when all players ready, GameManager transitions to Countdown. |
| EnemyManager <-> WeaponManager | Direct function calls | WeaponManager --> EnemyManager | `WeaponManager` calls `EnemyManager.ApplyDamage(enemyId, damage)` after successful raycast. |
| EnemyManager <-> EconomyManager | Direct function calls | EnemyManager --> EconomyManager | On enemy death: `EconomyManager.AwardKill(player, reward)`. |
| All Managers <-> DataManager | Direct read/write to session cache | Bidirectional | Managers call `DataManager.GetData(player)` to read/modify the session cache table. DataManager handles persistence. |
| Client Controllers <-> Server Handlers | RemoteEvents / RemoteFunctions | Client --> Server (requests), Server --> Client (updates) | All cross-boundary communication uses Remotes in ReplicatedStorage. Never direct function calls across the boundary. |
| Client Controllers <-> Client Controllers | Shared client-side event bus or direct requires | Bidirectional (client only) | E.g., InputController fires a local BindableEvent that WeaponViewController and SoundController listen to for weapon fire feedback. |

## Build Order (Dependencies)

The architecture creates a clear dependency chain that dictates build order:

```
Phase 1: Foundation (no game dependencies)
    DataManager          -- Must exist first; all systems depend on persistence
    GameManager (shell)  -- State machine skeleton (Lobby/Wave states)
    Project structure    -- Folders, Remotes, Config tables

Phase 2: Core Loop (depends on Phase 1)
    WaveManager          -- Depends on GameManager for state transitions
    EnemyManager         -- Depends on WaveManager for spawn triggers
    Basic enemy type     -- At least 1 enemy to test the loop

Phase 3: Combat (depends on Phase 2)
    WeaponManager        -- Depends on EnemyManager for damage targets
    InputController      -- Depends on WeaponManager remotes existing
    Hit detection        -- Raycasting, damage application

Phase 4: Economy (depends on Phase 3)
    EconomyManager       -- Depends on EnemyManager for kill rewards
    ShopManager          -- Depends on EconomyManager for purchase validation

Phase 5: Meta Systems (depends on Phase 4)
    PetManager           -- Depends on EconomyManager (Stars currency)
    Robux shop           -- Depends on EconomyManager + MarketplaceService

Phase 6: Polish (depends on all above)
    Full HUD             -- Depends on all managers for data display
    All 6 enemy types    -- Depends on EnemyManager framework
    All 7 weapons        -- Depends on WeaponManager framework
    VFX, Sound, Camera   -- Client-side polish layer
    Tutorial system      -- Depends on complete game loop
```

This order ensures each phase produces a testable, playable increment: after Phase 3, you can shoot enemies in waves. After Phase 4, you can earn currency and buy weapons. After Phase 5, you have the full gameplay loop.

## Sources

- [Roblox Client-Server Runtime (Official Documentation)](https://create.roblox.com/docs/projects/client-server) -- HIGH confidence, official source
- [Roblox Remote Events and Functions (Official Documentation)](https://create.roblox.com/docs/scripting/events/remote) -- HIGH confidence, official source
- [Roblox ReplicatedStorage (Official API Reference)](https://create.roblox.com/docs/reference/engine/classes/ReplicatedStorage) -- HIGH confidence, official source
- [Roblox Save Player Data Tutorial (Official)](https://create.roblox.com/docs/tutorials/use-case-tutorials/data-storage/save-player-data) -- HIGH confidence, official source
- [Roblox Developer Products (Official)](https://create.roblox.com/docs/production/monetization/developer-products) -- HIGH confidence, official source
- [Roblox Luau Documentation (Official)](https://create.roblox.com/docs/luau) -- HIGH confidence, official source
- [Cross-Framework Comparison: Knit, Nevermore, Matter, and World Engine Spec](https://gist.github.com/sloont/f7e58b931fc19fdec16c9aee94050ce2) -- MEDIUM confidence, community analysis
- [How to Organize Your Project Correctly (DevForum Tutorial)](https://devforum.roblox.com/t/how-to-organize-your-project-correctly/3419400) -- MEDIUM confidence, community best practice
- [Open Source Wave Based Game (DevForum)](https://devforum.roblox.com/t/open-source-wave-based-game/2661050) -- MEDIUM confidence, reference implementation
- [NPC System V2 (DevForum)](https://devforum.roblox.com/t/npc-system-v2-your-comprehensive-npc-system-for-your-roblox-game/4003818) -- MEDIUM confidence, community resource
- [Optimizing 1500 NPCs (DevForum)](https://devforum.roblox.com/t/optimization-tips-on-npcs-managed-to-get-1500-npcs-300-500-ping-about-3-5-script-activity-but-rate-is-over-20-30k/2511448) -- MEDIUM confidence, community experience
- [SecureCast Server-Authoritative Projectiles (DevForum)](https://devforum.roblox.com/t/archived-securecast-server-authoritative-projectiles-with-lag-compensation-multi-threading-and-more/2546164) -- MEDIUM confidence, community resource
- [The Binder Pattern (Ozzy's Blog)](https://ozzypig.com/2021/11/15/binder-pattern) -- MEDIUM confidence, established community pattern
- [How to Secure RemoteEvents (DevForum)](https://devforum.roblox.com/t/how-to-secure-your-remoteevent-and-remotefunction/3345363) -- MEDIUM confidence, community security guide

---
*Architecture research for: Galactic Defenders -- Roblox 3D co-op wave shooter*
*Researched: 2026-02-19*
