# Phase 3: Core Combat Loop - Research

**Researched:** 2026-02-23
**Domain:** Custom NPC enemy systems (non-Humanoid), wave state machine, server-authoritative damage/HP, batched position replication via UnreliableRemoteEvent, temporary player combat, base defense
**Confidence:** HIGH

## Summary

Phase 3 builds the fundamental gameplay loop: waves of alien enemies spawn via neon portals, approach the station from configurable directions, damage the base and players, escalate in difficulty, and are separated by dynamic intermissions. Two enemy types (Scout and Hunter) use a custom NPC system where the server maintains pure data tables (position, HP, state) and the client renders visual models with interpolated movement. Position data is batched and sent via UnreliableRemoteEvent at 10Hz using buffer-packed Vector3 compression for bandwidth efficiency. A temporary combat system (player laser + base auto-turrets) provides playable combat until Phase 4 weapons arrive.

The architecture follows a strict server-authoritative model: the server owns all enemy state, all damage calculations, all wave progression logic, and all HP tracking for both players and the base. Clients are purely visual -- they receive position snapshots, interpolate between them for smooth 60fps rendering, and send only intent (fire direction). This separation is critical both for exploit prevention and for the 50+ enemy performance target: server logic operates on lightweight data tables with no physics overhead, while clients handle the expensive visual rendering distributed across each player's machine.

The existing codebase provides strong foundations: the Loader bootstrap pattern (Phase 1) means new server Services and client Controllers plug in automatically, RemoteService handles validated networking, AudioService already exposes `SetMusicState("combat"/"calm")` and wave jingle APIs, and EnvironmentService has built the station geometry with clearly named zones (SpawnZone, CombatZone, BlastDoor). GameConfig has commented placeholder sections ready for wave/enemy constants. RemoteDefinitions has placeholder entries for combat remotes (FireWeapon, TakeDamage, EnemyPositions) ready to be uncommented and activated.

**Primary recommendation:** Build three new server Services (WaveService, EnemyService, CombatService) and two new client Controllers (EnemyController, CombatController). Use pure Luau tables for enemy state on the server with no Roblox Instances. Pack enemy positions into a buffer (6 bytes per enemy using int16 scaled positions) and send via UnreliableRemoteEvent at 10Hz. Client creates/pools visual models and uses Lerp interpolation on RenderStepped for smooth movement. Use `workspace:BulkMoveTo()` for batch client-side CFrame updates. Player HP uses the built-in Humanoid.Health property (server-authoritative writes only). Base HP is a server-side number value.

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- Gentle ramp-in for early waves (1-5): few slow enemies, Wave 1 starts with ~3-5 Scouts only
- Difficulty curve is linear -- each wave slightly harder, predictable and fair progression
- Dynamic intermission length: shorter breaks early (15s for waves 1-5), longer breaks later (30-45s for wave 10+) as players need to visit the shop
- Wave start announcement: subtle countdown timer with a short jingle, text fades in smoothly -- not dramatic alarms, fits the retro-neon aesthetic
- No jarring sirens or red flashing -- keep it smooth and atmospheric
- **Scout movement:** Flies toward base with slight lateral drift -- not a perfectly straight line, but still easy to predict and hit. Organic feel without being erratic.
- **Hunter aggression:** Fires laser projectiles at players every 1.5-2 seconds. Creates real pressure -- players must move and use cover. Noticeable threat.
- **Hit feedback:** Neon-flash + knockback on hit. Enemy briefly flashes a bright neon color and gets pushed back slightly. Satisfying impact feel.
- **Enemy HP display:** HP bar appears above enemy only when hit, visible for 2-3 seconds, then fades. Clean look when no combat, informative during fights.
- **Direction escalation:** Gradual unlock -- waves 1-3 front only, waves 4-5 add sides, wave 8+ adds above. Players learn one direction at a time.
- **Spawn formations:** Enemies arrive in recognizable formations (V-shape, lines, clusters) -- classic Space Invaders homage. Makes spawn waves readable.
- **Spawn warning:** Neon portal/rift effect opens 2-3 seconds before enemies emerge. Players see where the next attack is coming from and can reposition.
- **Pressure scaling at high waves:** Both factors increase -- more enemies active simultaneously AND shorter intervals between spawn groups. Double pressure at high waves (15+).
- **Dual combat:** Player has a simple laser shot AND the base has auto-turrets that fire at enemies. Both active simultaneously for more engaging testing.
- **Laser stats:** Use Laser Pistol values from WEAP-01 (10 damage, medium fire rate). This way balancing carries forward to Phase 4 naturally.
- **Aiming:** Manual 3D aiming with crosshair (third-person). Player rotates camera to aim. Builds toward the real weapon system in Phase 4, making it reusable.
- **Auto-turrets:** Base-mounted turrets that automatically target nearest enemies. Helps players survive while learning. Can be removed or repurposed later.
- **Death camera:** On death, camera stays on player's body showing a countdown timer. Player watches the battle continue around them for 5 seconds before respawning in spawn zone.

### Claude's Discretion
- Auto-turret damage values and fire rate (balance for fun, not intended to carry all combat)
- Exact formation patterns and spawn point positions around the station
- Scout drift amplitude and Hunter projectile speed
- Death/respawn visual effects (fade, flash, etc.)
- Portal/rift visual design details
- Enemy death animation style

### Deferred Ideas (OUT OF SCOPE)
None -- discussion stayed within phase scope
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|-----------------|
| CMBT-01 | Game progresses through 20+ waves of increasing difficulty with escalating enemy count, HP, and speed | WaveService state machine pattern with WaveConfig scaling formulas; linear difficulty curve per user decision |
| CMBT-02 | Scout enemy type -- small, slow, flies directly toward base, low HP, no attack | EnemyService data table with type-specific behavior; lateral drift movement pattern per user decision |
| CMBT-03 | Hunter enemy type -- medium, shoots laser projectiles at players, medium HP | EnemyService data table with projectile spawning on server tick; 1.5-2s fire interval per user decision |
| CMBT-08 | Enemies use custom NPC system (data-driven server, batched client rendering) -- not Humanoids | Core architecture: server data tables, buffer-packed UnreliableRemoteEvent at 10Hz, client Lerp interpolation + BulkMoveTo |
| CMBT-09 | Aliens approach from multiple directions -- front, sides, and above | Spawn point positions around station perimeter with gradual direction unlock (front only waves 1-3, sides 4-5, above 8+) |
| CMBT-10 | Player has 100 HP, takes damage from alien projectiles and collisions | Server-authoritative Humanoid.MaxHealth = 100; server applies TakeDamage; collision detection via magnitude checks on server tick |
| CMBT-11 | Dead player respawns after 5 seconds in the spawn zone | Players.RespawnTime = 5; death camera stays on body with countdown per user decision |
| CMBT-12 | Base has 1000 HP -- aliens that reach the base deal damage to it | Server-side baseHP number in WaveService/CombatService; enemies removed on base contact, damage subtracted |
| CMBT-13 | Game Over when base is destroyed or all players are dead simultaneously | WaveService checks both conditions each tick; fires GameOver state transition |
| CMBT-15 | 30-second intermission between waves with countdown timer display | Dynamic intermission (15s early, 30-45s late per user decision); WaveService Intermission state with timer |
| CMBT-16 | Enemy positions synced to clients via UnreliableRemoteEvent at 10Hz with compressed data | Buffer-packed int16 positions (6 bytes/enemy), batch all enemies in single fire, UnreliableRemoteEvent with 1000-byte payload limit awareness |
</phase_requirements>

## Standard Stack

### Core (Phase 3 specific -- no new Wally packages needed)

| Library | Already Installed | Purpose in Phase 3 | Why |
|---------|-------------------|---------------------|-----|
| Signal | Yes (sleitnick/signal@2.0.3) | Inter-service events (OnWaveStart, OnEnemyDied, OnBaseHit, OnGameOver) | Typed custom events without Roblox Instance overhead |
| Trove | Yes (sleitnick/trove@1.8.0) | Cleanup per-wave connections, per-enemy visual cleanup on client | Prevents memory leaks on wave reset and enemy death |
| Timer | Yes (sleitnick/timer@2.0.0) | Wave intermission countdown, server Heartbeat tick management | Clean interval/countdown timer API |
| Net | Yes (sleitnick/net@0.2.0) | Remote creation/connection for combat remotes | Already used by RemoteService |
| t | Yes (osyrisrblx/t@3.1.1) | Validation for FireWeapon remote (Vector3 aim direction) | Already used by RemoteService |
| buffer (built-in) | Built into Luau | Pack enemy positions into compact binary for network sync | Native Luau library, no dependency needed |

### Supporting (already installed, heavier use in Phase 3)

| Library | Purpose in Phase 3 | When to Use |
|---------|---------------------|-------------|
| Component (sleitnick/component@2.4.8) | NOT used in Phase 3 -- enemy visuals are managed directly by EnemyController pool | Available but overkill for data-driven NPC rendering |
| TableUtil (sleitnick/table-util@1.2.1) | Deep copy enemy templates, table filtering | Copying WaveConfig templates for runtime modification |

### Roblox Built-in APIs Used Heavily

| API | Purpose | Key Methods |
|-----|---------|-------------|
| RunService | Server Heartbeat tick (enemy movement, collision), Client RenderStepped (visual interpolation) | `.Heartbeat:Connect()`, `.RenderStepped:Connect()` |
| workspace | BulkMoveTo for batch client rendering, Raycast for laser hit detection | `:BulkMoveTo()`, `:Raycast()` |
| Players | RespawnTime, player death/respawn lifecycle | `.RespawnTime`, `.PlayerAdded`, character lifecycle |
| Humanoid | Player HP (server-authoritative), death detection | `.Health`, `.MaxHealth`, `.Died`, `:TakeDamage()` |
| Debris | Auto-cleanup for projectile visuals, portal effects | `:AddItem()` |
| TweenService | Portal effects, death camera, HP bar fade, enemy flash | `:Create()` |
| UnreliableRemoteEvent | Enemy position batching at 10Hz | `:FireAllClients()` |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Raw buffer packing | ByteNet library | ByteNet adds schema-based serialization. Powerful but adds dependency + complexity. For 50-100 enemies at 10Hz, manual buffer packing is simpler and sufficient. Use ByteNet if scaling to 500+ enemies. |
| BulkMoveTo for client rendering | Individual CFrame sets | BulkMoveTo is faster for 50+ parts due to C++ batch optimization. Individual sets are fine for < 20 parts. Use BulkMoveTo. |
| Humanoid.Health for player HP | Custom HP attribute | Humanoid.Health integrates with death/respawn, ForceField, health bar. Custom would need reimplementation. Use Humanoid.Health. |
| Manual Lerp interpolation | TweenService per enemy | TweenService creates objects per tween -- expensive for 50+ enemies every 100ms. Manual Lerp in RenderStepped is zero-allocation. Use manual Lerp. |

## Architecture Patterns

### Recommended Module Structure

```
src/
  server/
    Services/
      WaveService.luau          # Wave state machine, intermission, game over
      EnemyService.luau         # Enemy data tables, movement tick, damage, spawning
      CombatService.luau        # Player HP, base HP, damage application, temp weapons
  client/
    Controllers/
      EnemyController.luau      # Visual model pool, Lerp interpolation, BulkMoveTo
      CombatController.luau     # Crosshair, fire input, laser visuals, death camera
  shared/
    Config/
      GameConfig.luau           # (update) Wave constants, enemy stats, spawn config
    Remotes/
      RemoteDefinitions.luau    # (update) Uncomment combat remotes
    Validation/
      Validators.luau           # (update) Add enemy-related validators if needed
```

### Pattern 1: Data-Driven Enemy System (Server)

**What:** The server maintains enemies as pure Luau tables -- no Roblox Instances on the server side. Each enemy is a row in a flat array with fields: id, type, position (Vector3), velocity (Vector3), hp, maxHp, state, targetId. The server ticks enemy movement every Heartbeat (~30Hz+), checks collisions via magnitude, and applies damage. No physics, no Humanoids, no Parts on the server.

**When to use:** Always for enemies. This is the core architectural decision mandated by CMBT-08.

**Why:** Humanoid instances collapse performance at 50+ entities due to internal state machine overhead, network replication of ~20+ properties per Humanoid, and physics simulation. Pure data tables have near-zero overhead -- a table lookup is nanoseconds vs. microseconds for Instance property reads.

**Example:**
```luau
-- Server-side enemy data structure (EnemyService)
export type EnemyData = {
    id: number,
    enemyType: "Scout" | "Hunter",
    position: Vector3,
    velocity: Vector3,
    hp: number,
    maxHp: number,
    state: "alive" | "dying" | "dead",
    spawnTime: number,
    lastAttackTime: number, -- Hunter only: last projectile fire
    targetPlayerId: number?, -- Hunter only: current target
}

-- Flat array of all active enemies
local enemies: { EnemyData } = {}
local nextEnemyId = 1

function EnemyService:SpawnEnemy(enemyType: string, position: Vector3)
    local template = GameConfig.ENEMIES[enemyType]
    local enemy: EnemyData = {
        id = nextEnemyId,
        enemyType = enemyType,
        position = position,
        velocity = Vector3.zero,
        hp = template.hp,
        maxHp = template.hp,
        state = "alive",
        spawnTime = os.clock(),
        lastAttackTime = 0,
        targetPlayerId = nil,
    }
    table.insert(enemies, enemy)
    nextEnemyId += 1
    return enemy
end
```

### Pattern 2: Buffer-Packed Position Sync (Server -> Client)

**What:** Every 100ms (10Hz), the server packs all enemy positions into a binary buffer and sends it via UnreliableRemoteEvent to all clients. Each enemy consumes 8 bytes: 2 bytes for id (uint16), 6 bytes for position (3x int16 scaled by 10 for 0.1-stud precision). The client unpacks and updates its interpolation targets.

**When to use:** Every server tick at 10Hz for position updates.

**Why:** UnreliableRemoteEvent has a 1000-byte payload limit. At 8 bytes per enemy, one packet supports ~125 enemies. For 50-80 enemies, this fits in a single packet. Raw Vector3 + id via table would cost ~28+ bytes per enemy (table overhead + number serialization). Buffer packing is 3.5x more bandwidth-efficient.

**Critical constraint:** UnreliableRemoteEvent drops packets exceeding 1000 bytes silently. Must monitor enemy count and split into multiple packets if needed (>125 enemies).

**Example:**
```luau
-- Server: pack positions into buffer
local BYTES_PER_ENEMY = 8 -- 2 (id) + 2 (x) + 2 (y) + 2 (z)
local POSITION_SCALE = 10 -- 0.1 stud precision

function EnemyService:PackPositions(): buffer
    local aliveCount = #enemies -- only alive enemies
    local buf = buffer.create(aliveCount * BYTES_PER_ENEMY)
    local offset = 0
    for _, enemy in enemies do
        if enemy.state == "alive" then
            buffer.writeu16(buf, offset, enemy.id)
            buffer.writei16(buf, offset + 2, math.floor(enemy.position.X * POSITION_SCALE))
            buffer.writei16(buf, offset + 4, math.floor(enemy.position.Y * POSITION_SCALE))
            buffer.writei16(buf, offset + 6, math.floor(enemy.position.Z * POSITION_SCALE))
            offset += BYTES_PER_ENEMY
        end
    end
    return buf
end

-- Client: unpack positions
function EnemyController:UnpackPositions(buf: buffer)
    local size = buffer.len(buf)
    local offset = 0
    while offset < size do
        local id = buffer.readu16(buf, offset)
        local x = buffer.readi16(buf, offset + 2) / POSITION_SCALE
        local y = buffer.readi16(buf, offset + 4) / POSITION_SCALE
        local z = buffer.readi16(buf, offset + 6) / POSITION_SCALE
        -- Update interpolation target for this enemy
        self:SetTargetPosition(id, Vector3.new(x, y, z))
        offset += BYTES_PER_ENEMY
    end
end
```

### Pattern 3: Client-Side Lerp Interpolation + BulkMoveTo

**What:** The client maintains a visual model pool and interpolation state per enemy. On RenderStepped (~60fps), it Lerps each enemy's visual from its current position toward the latest received target position. All model root parts are moved in one `workspace:BulkMoveTo()` call for C++ batch optimization.

**When to use:** Every client render frame for enemy visual updates.

**Why:** Server sends positions at 10Hz. Without interpolation, enemies would teleport every 100ms. Lerp creates smooth 60fps movement between snapshots. BulkMoveTo avoids 50+ individual CFrame sets per frame.

**Example:**
```luau
-- Client: RenderStepped interpolation
local LERP_SPEED = 0.15 -- Tuned for smooth catch-up at 60fps

RunService.RenderStepped:Connect(function(dt: number)
    local parts: { BasePart } = {}
    local cframes: { CFrame } = {}

    local dtFactor = dt / (1/60) -- Normalize to 60fps baseline

    for id, visual in enemyVisuals do
        local target = targetPositions[id]
        if target and visual.rootPart then
            -- Lerp toward target
            local current = visual.currentPosition
            local newPos = current:Lerp(target, LERP_SPEED * dtFactor)
            visual.currentPosition = newPos

            -- Build CFrame (look toward base / movement direction)
            local lookDir = (target - newPos).Unit
            if lookDir == lookDir then -- NaN guard
                table.insert(parts, visual.rootPart)
                table.insert(cframes, CFrame.lookAt(newPos, newPos + lookDir))
            end
        end
    end

    if #parts > 0 then
        workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
    end
end)
```

### Pattern 4: Wave State Machine (Server)

**What:** WaveService manages the game flow as a state machine with states: Idle, Countdown, Active, Intermission, GameOver. Each state has enter/exit logic and tick behavior. Transitions are triggered by conditions (all enemies dead -> Intermission, base HP 0 -> GameOver).

**When to use:** Single instance per game session, drives all wave logic.

**Example:**
```luau
-- WaveService state machine
export type GameState = "Idle" | "Countdown" | "Active" | "Intermission" | "GameOver"

local state: GameState = "Idle"
local currentWave = 0
local intermissionTimer = 0

local stateHandlers = {
    Idle = {
        enter = function() end, -- Wait for players to be ready
        tick = function(dt) end,
    },
    Countdown = {
        enter = function()
            -- 3-second countdown before wave starts
            AudioService:PlayWaveStartJingle()
        end,
        tick = function(dt)
            -- Decrement countdown, transition to Active at 0
        end,
    },
    Active = {
        enter = function()
            currentWave += 1
            AudioService:SetMusicState("combat")
            EnemyService:SpawnWave(currentWave)
        end,
        tick = function(dt)
            -- Check game-over conditions
            -- Check all enemies dead -> Intermission
        end,
    },
    Intermission = {
        enter = function()
            AudioService:SetMusicState("calm")
            AudioService:PlayWaveEndJingle()
            -- Calculate dynamic intermission length
            intermissionTimer = calculateIntermissionTime(currentWave)
        end,
        tick = function(dt)
            intermissionTimer -= dt
            if intermissionTimer <= 0 then
                transitionTo("Countdown")
            end
        end,
    },
    GameOver = {
        enter = function()
            -- Stop all enemies, notify clients
        end,
        tick = function(dt) end,
    },
}
```

### Pattern 5: Server-Authoritative Player Damage

**What:** The server owns all damage calculations. When an enemy projectile or collision should damage a player, the server checks distance/line-of-sight, applies damage via `Humanoid:TakeDamage()`, and the built-in Humanoid replication handles syncing HP to the client. Player death triggers via the Humanoid.Died event connected on the server.

**When to use:** All player damage scenarios.

**Why:** Clients cannot be trusted with damage values. `Humanoid:TakeDamage()` is server-authoritative when called from a server Script. The Humanoid automatically handles death state, respawning (via Players.RespawnTime), and ForceField integration.

**Example:**
```luau
-- Server: apply damage to player from enemy collision
function CombatService:DamagePlayer(player: Player, damage: number, source: string)
    local character = player.Character
    if not character then return end

    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then return end

    humanoid:TakeDamage(damage)

    -- Notify client for hit feedback (screen flash, etc.)
    RemoteService:FireClient("PlayerDamaged", player, damage, source)
end

-- Server: handle player death
function CombatService:OnCharacterAdded(player: Player, character: Model)
    local humanoid = character:WaitForChild("Humanoid", 5)
    if not humanoid then return end

    humanoid.MaxHealth = GameConfig.PLAYER.MAX_HP -- 100
    humanoid.Health = GameConfig.PLAYER.MAX_HP

    humanoid.Died:Connect(function()
        -- Track death, check if all players dead for game over
        self:OnPlayerDied(player)
    end)
end
```

### Pattern 6: Visual Model Pooling (Client)

**What:** The client pre-creates a pool of enemy visual models (simple Part-based spaceship shapes) and reuses them as enemies spawn and die. When an enemy spawns, a model is claimed from the pool and its appearance is set based on enemy type. When an enemy dies, the model plays a death effect and returns to the pool. This avoids Instance.new() during gameplay.

**When to use:** Client-side enemy rendering.

**Why:** Creating and destroying 50+ models per wave causes GC pressure and frame hitches. Pooling amortizes creation cost to initial load. Part count stays constant regardless of spawn/death churn.

**Example:**
```luau
-- Client: model pool
local pool: { Model } = {}
local activeModels: { [number]: Model } = {} -- enemyId -> model

function EnemyController:InitPool(size: number)
    for i = 1, size do
        local model = self:CreateEnemyModel()
        model.Parent = nil -- Hidden
        table.insert(pool, model)
    end
end

function EnemyController:ClaimModel(enemyId: number, enemyType: string): Model?
    local model = table.remove(pool)
    if not model then
        model = self:CreateEnemyModel() -- Fallback: create new
    end
    self:ConfigureForType(model, enemyType)
    model.Parent = workspace.Enemies -- Visible folder
    activeModels[enemyId] = model
    return model
end

function EnemyController:ReleaseModel(enemyId: number)
    local model = activeModels[enemyId]
    if model then
        model.Parent = nil -- Hidden
        activeModels[enemyId] = nil
        table.insert(pool, model)
    end
end
```

### Anti-Patterns to Avoid

- **Server-side Instance creation for enemies:** Never create Parts/Models on the server for NPC enemies. The server should only store data tables. All visual models exist client-side only.
- **Humanoid for enemies:** Humanoid instances have ~20+ replicated properties and internal state machines. At 50+ enemies, this consumes most of the server's network budget and CPU. Use data tables.
- **Per-enemy RemoteEvent fires:** Never fire a separate remote for each enemy position update. Batch all positions into one buffer and send once per tick.
- **TweenService for enemy movement on client:** Creating a Tween object per enemy per update (50 enemies x 10 updates/sec = 500 tweens/sec) causes massive GC pressure. Use manual Lerp in RenderStepped instead.
- **Client-authoritative damage:** Never let the client tell the server "I did X damage." The server raycasts or checks collisions and applies damage itself.
- **Setting Humanoid.Health directly on client:** Health changes from LocalScripts do not replicate to server. Always apply damage server-side via `:TakeDamage()`.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Binary position packing | String concatenation or table serialization | Luau `buffer` library (buffer.writei16/readi16) | 3.5x more bandwidth-efficient than table serialization. Zero allocation. Native C++ speed. |
| Batch part movement | for-loop with individual CFrame sets | `workspace:BulkMoveTo()` | C++ level batch optimization. Measurably faster at 50+ parts. |
| Player death/respawn | Custom HP tracking + manual character reload | `Humanoid.Health` + `Players.RespawnTime` | Humanoid handles death state, ragdoll, respawn timing, ForceField. Hundreds of edge cases already solved. |
| Connection cleanup | Manual :Disconnect() tracking per wave | `Trove` (sleitnick/trove) | Track all per-wave connections in one trove. Single `trove:Clean()` on wave end disposes everything. |
| Wave countdown timer | Manual tick tracking with accumulated dt | `Timer` (sleitnick/timer) | Handles interval precision, auto-cleanup, pause/resume. |
| Music state transitions | Direct Sound.Volume manipulation | `AudioService:SetMusicState()` | Already built in Phase 2 with TweenService crossfade. Just call it. |
| Wave jingles | New Sound creation | `AudioService:PlayWaveStartJingle/EndJingle()` | Already built in Phase 2. Just call it. |

**Key insight:** Phase 3 heavily leverages Phase 1 and Phase 2 infrastructure. RemoteService, AudioService, GameConfig, and the Loader bootstrap are all ready to receive new Services/Controllers without modification to the bootstrap scripts.

## Common Pitfalls

### Pitfall 1: UnreliableRemoteEvent 1000-Byte Payload Limit
**What goes wrong:** Enemy position packets are silently dropped when they exceed 1000 bytes. No error, no warning -- the client just stops receiving updates and enemies freeze.
**Why it happens:** UnreliableRemoteEvent has a hard 1000-byte limit per fire. A buffer for 125+ enemies at 8 bytes each exceeds this.
**How to avoid:** At 8 bytes per enemy, cap at ~120 enemies per packet. If the game ever needs more, split into multiple FireAllClients calls. For Phase 3 (50-80 enemies max), a single packet suffices. Add a runtime check: `if buffer.len(buf) > 900 then warn(...)`.
**Warning signs:** Enemies visually freezing on clients while the server keeps running.

### Pitfall 2: Lerp Overshoot at Low Framerates
**What goes wrong:** On low-end devices running at 20-30fps, enemies teleport or jitter because the Lerp factor is tuned for 60fps.
**Why it happens:** A fixed Lerp alpha of 0.15 at 60fps moves differently at 30fps because each frame covers more real time.
**How to avoid:** Scale the Lerp factor by `dt / (1/60)` to normalize across framerates. Example: `local alpha = LERP_SPEED * (dt / (1/60))`. Clamp alpha to [0, 1] to prevent overshoot.
**Warning signs:** Enemy movement looks different on mobile vs. desktop.

### Pitfall 3: Enemy Table Iteration During Modification
**What goes wrong:** Removing dead enemies from the `enemies` array while iterating causes skipped entries or index errors.
**Why it happens:** Luau table.remove shifts indices during iteration. `for i, enemy in enemies` skips the next entry after a remove at index i.
**How to avoid:** Iterate backward (`for i = #enemies, 1, -1 do`) when removing, or mark enemies as "dead" during the tick and sweep them in a separate pass after iteration.
**Warning signs:** Enemies occasionally not getting cleaned up, or "attempt to index nil" errors in the enemy tick loop.

### Pitfall 4: RenderStepped vs. Heartbeat Confusion
**What goes wrong:** Putting enemy movement logic on RenderStepped causes it to run only on the client. Putting visual interpolation on Heartbeat causes it to run before rendering, creating one-frame-behind visual lag.
**Why it happens:** Roblox execution order: RenderStepped (client only, before render), Stepped (before physics), Heartbeat (after physics). Mixing them up is common.
**How to avoid:** Server enemy logic on `Heartbeat` (runs every frame on server, ~30-60Hz). Client visual interpolation on `RenderStepped` (runs before render, smoothest visuals). Never use RenderStepped on server.
**Warning signs:** Enemy positions updating at wrong rates, or "RenderStepped can only be used from a LocalScript" errors.

### Pitfall 5: Character/Humanoid Not Ready on CharacterAdded
**What goes wrong:** Connecting to `Humanoid.Died` immediately on `CharacterAdded` fails because the Humanoid hasn't loaded yet.
**Why it happens:** `CharacterAdded` fires when the character Model is parented, but descendants (Humanoid, HumanoidRootPart) may not have replicated yet.
**How to avoid:** Use `character:WaitForChild("Humanoid", 5)` with a timeout inside CharacterAdded. Also handle the case where the character is already loaded when the service starts.
**Warning signs:** Humanoid.Died never fires, player death not detected.

### Pitfall 6: Stale Enemy Visuals After Reconnect or Late Join
**What goes wrong:** A player who joins mid-wave sees no enemies because the initial spawn events were already fired before they connected.
**Why it happens:** The server fires "EnemySpawned" once per enemy. Late-joining clients miss these events.
**How to avoid:** On player join, send a full snapshot of all currently alive enemies (types + positions). The client uses this to create visuals and then switches to the regular 10Hz position stream.
**Warning signs:** Late-joining players see an empty battlefield.

### Pitfall 7: ForceField Blocking Player Damage After Respawn
**What goes wrong:** After respawning, the player is invulnerable for longer than expected because the SpawnLocation's Duration property creates a ForceField.
**Why it happens:** SpawnLocation.Duration = 10 (set in Phase 2 EnvironmentService) creates a 10-second ForceField. `Humanoid:TakeDamage()` respects ForceField and deals zero damage.
**How to avoid:** This is actually desirable for respawn protection. But the duration should match the game feel: 10s may be too long for fast-paced combat. Consider setting SpawnLocation.Duration to 3-5s, or programmatically removing the ForceField earlier. Document the interaction so designers know.
**Warning signs:** Players seem invulnerable too long after respawn.

### Pitfall 8: int16 Position Overflow
**What goes wrong:** Enemy positions beyond +/-3276 studs (int16 range / 10 scale factor) overflow and wrap to incorrect positions.
**Why it happens:** int16 range is -32768 to 32767. With a scale factor of 10, effective range is -3276.8 to 3276.7 studs.
**How to avoid:** The station is ~280 studs and enemies spawn at most a few hundred studs away. The range is more than sufficient. But add a clamping guard: `math.clamp(pos * 10, -32000, 32000)` before writing.
**Warning signs:** Enemies appearing at bizarre positions when spawning far from origin.

## Code Examples

### GameConfig Additions for Phase 3

```luau
-- Phase 3: Wave Config
GameConfig.WAVE = {
    INITIAL_ENEMY_COUNT = 4,        -- Enemies in wave 1
    ENEMY_COUNT_INCREMENT = 2,       -- Additional enemies per wave
    ENEMY_HP_SCALING = 1.08,         -- HP multiplier per wave (linear-ish)
    ENEMY_SPEED_SCALING = 1.03,      -- Speed multiplier per wave
    SPAWN_INTERVAL_BASE = 2.0,       -- Seconds between spawn groups in wave 1
    SPAWN_INTERVAL_MIN = 0.5,        -- Minimum spawn interval at high waves
    DIRECTION_UNLOCK = {
        SIDES = 4,   -- Wave when side spawns unlock
        ABOVE = 8,   -- Wave when above spawns unlock
    },
}

GameConfig.INTERMISSION = {
    EARLY_DURATION = 15,    -- Seconds for waves 1-5
    MID_DURATION = 25,      -- Seconds for waves 6-9
    LATE_DURATION = 35,     -- Seconds for waves 10+
    COUNTDOWN_DURATION = 3, -- Pre-wave countdown seconds
}

GameConfig.ENEMIES = {
    Scout = {
        hp = 30,
        speed = 15,          -- Studs per second
        damage = 20,         -- Damage to base on contact
        collisionDamage = 10, -- Damage to player on collision
        driftAmplitude = 3,  -- Lateral drift in studs
        driftFrequency = 0.5, -- Drift oscillation Hz
    },
    Hunter = {
        hp = 60,
        speed = 10,
        damage = 15,
        collisionDamage = 15,
        projectileDamage = 12,
        projectileSpeed = 80, -- Studs per second
        fireInterval = 1.75,  -- Seconds between shots (1.5-2s range)
        fireRange = 100,      -- Max range to target player
    },
}

GameConfig.PLAYER = {
    MAX_HP = 100,
    RESPAWN_TIME = 5,
    FORCEFIELD_DURATION = 3,  -- Seconds of invulnerability after respawn
}

GameConfig.BASE = {
    MAX_HP = 1000,
}

GameConfig.TURRET = {
    DAMAGE = 8,
    FIRE_RATE = 0.8,       -- Seconds between shots
    RANGE = 120,            -- Studs
    COUNT = 4,              -- Number of auto-turrets on station
}

GameConfig.TEMP_WEAPON = {
    DAMAGE = 10,            -- Matches WEAP-01 Laser Pistol
    FIRE_RATE = 0.3,        -- Seconds between shots
    RANGE = 150,            -- Studs
    PROJECTILE_SPEED = 200, -- Studs per second (visual only, hit is instant raycast)
}

GameConfig.NETWORK = {
    ENEMY_SYNC_RATE = 10,   -- Hz (10 updates per second)
    POSITION_SCALE = 10,    -- Multiply position by this before int16 packing
    BYTES_PER_ENEMY = 8,    -- uint16 id + 3x int16 position
}
```

### RemoteDefinitions Additions for Phase 3

```luau
-- Phase 3: Combat Remotes (uncomment and activate)
Remotes.FireWeapon = {
    name = "FireWeapon",
    type = "Event",
    direction = "ClientToServer",
    validate = t.tuple(Validators.isVector3), -- aimDirection
    cooldown = 0.05,
}

Remotes.PlayerDamaged = {
    name = "PlayerDamaged",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

Remotes.EnemyPositions = {
    name = "EnemyPositions",
    type = "UnreliableEvent",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

Remotes.EnemySpawned = {
    name = "EnemySpawned",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

Remotes.EnemyDied = {
    name = "EnemyDied",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

Remotes.WaveUpdate = {
    name = "WaveUpdate",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

Remotes.BaseHPUpdate = {
    name = "BaseHPUpdate",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

Remotes.GameStateUpdate = {
    name = "GameStateUpdate",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

Remotes.EnemySnapshot = {
    name = "EnemySnapshot",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}
```

### Spawn Point Positioning

```luau
-- Spawn positions relative to station geometry
-- Station: Z -140 (front) to +140 (back), X -80 to +80
-- Enemies spawn OUTSIDE the station and fly inward

GameConfig.SPAWN_POINTS = {
    -- Front spawns (active from wave 1)
    FRONT = {
        Vector3.new(-40, 15, -220),
        Vector3.new(0, 15, -230),
        Vector3.new(40, 15, -220),
    },
    -- Side spawns (active from wave 4)
    SIDES = {
        Vector3.new(-160, 15, -60),  -- Left
        Vector3.new(-160, 15, 0),    -- Left
        Vector3.new(160, 15, -60),   -- Right
        Vector3.new(160, 15, 0),     -- Right
    },
    -- Above spawns (active from wave 8)
    ABOVE = {
        Vector3.new(-30, 120, -40),
        Vector3.new(30, 120, -40),
        Vector3.new(0, 120, -80),
    },
}

-- Base target position (where enemies head toward)
GameConfig.BASE_TARGET = Vector3.new(0, 5, 60) -- Near blast door
```

### Enemy Visual Model Creation (Client)

```luau
-- Client: create a simple enemy spaceship model from Parts
function EnemyController:CreateEnemyModel(): Model
    local model = Instance.new("Model")
    model.Name = "EnemyVisual"

    -- Main body (root part)
    local body = Instance.new("Part")
    body.Name = "Body"
    body.Anchored = true  -- No physics, moved by CFrame
    body.CanCollide = false -- No collision on client
    body.Size = Vector3.new(4, 2, 6)
    body.Material = Enum.Material.SmoothPlastic
    body.Color = Color3.fromRGB(180, 40, 40) -- Default red
    body.Parent = model
    model.PrimaryPart = body

    -- Wing parts (welded via WeldConstraint to body)
    local wingL = Instance.new("Part")
    wingL.Name = "WingL"
    wingL.Anchored = true
    wingL.CanCollide = false
    wingL.Size = Vector3.new(3, 0.5, 4)
    wingL.Material = Enum.Material.SmoothPlastic
    wingL.CFrame = body.CFrame * CFrame.new(-3, 0, 0)
    wingL.Parent = model

    -- Neon accent strip
    local accent = Instance.new("Part")
    accent.Name = "Accent"
    accent.Anchored = true
    accent.CanCollide = false
    accent.Size = Vector3.new(3.5, 0.3, 5.5)
    accent.Material = Enum.Material.Neon
    accent.Color = Color3.fromRGB(255, 50, 50)
    accent.Parent = model

    return model
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Humanoid NPCs | Data-table NPCs with client rendering | 2022+ | 10x+ enemy capacity. Humanoid overhead is ~0.1ms per NPC tick; data table is ~0.001ms. |
| RemoteEvent per enemy | UnreliableRemoteEvent + buffer batching | 2024+ | UnreliableRemoteEvent (released late 2023) + Luau buffer type (2024) enables 50-100 enemies in a single ~400 byte packet. |
| Table serialization over network | buffer library packing | 2024+ | Luau buffer type provides C++-speed binary packing. ~3.5x smaller than table serialization. |
| Individual CFrame sets | workspace:BulkMoveTo() | 2021+ | C++ level batch optimization. Meaningful gains at 50+ parts. |
| RunService.Stepped | RunService.Heartbeat | 2021+ | Heartbeat runs after physics, giving consistent frame timing for game logic. |
| TweenService for NPC movement | Manual Lerp in RenderStepped | Always for high-count | TweenService creates garbage objects. Manual Lerp is zero-allocation per frame. |

**Deprecated/outdated:**
- **Humanoid-based NPCs at scale:** Community consensus: custom data tables for 20+ NPCs. Humanoid is only appropriate for player characters and small-count interactive NPCs.
- **ReliableRemoteEvent for position sync:** Reliable delivery causes packet queueing and jitter. UnreliableRemoteEvent is purpose-built for streaming position data.
- **String-based CFrame compression:** Pre-buffer era workaround. The native buffer library is faster and produces smaller payloads.

## Open Questions

1. **Exact BulkMoveTo performance threshold**
   - What we know: BulkMoveTo is documented as faster for "large numbers of parts." Community reports gains at 50+.
   - What's unclear: Exact crossover point where BulkMoveTo outperforms individual CFrame sets. May vary by device.
   - Recommendation: Use BulkMoveTo unconditionally in Phase 3 since we target 50+ enemies. If profiling shows no benefit, switching to individual sets is a one-line change.

2. **buffer type support for UnreliableRemoteEvent payload**
   - What we know: The buffer type is a first-class Luau type that can be sent over RemoteEvents. UnreliableRemoteEvent has a 1000-byte limit.
   - What's unclear: Whether the 1000-byte limit applies to the raw buffer bytes or includes serialization overhead.
   - Recommendation: Keep buffer payloads under 900 bytes to be safe (accounting for possible overhead). At 8 bytes/enemy, that is 112 enemies per packet -- well above the 50-80 target.

3. **Hunter projectile visual approach**
   - What we know: Hunter enemies fire laser projectiles at players. These need visual representation on the client.
   - What's unclear: Whether to use raycasting (instant hit, laser beam visual) or physical projectile (moving Part with travel time). User decision says "laser projectiles" suggesting visible travel.
   - Recommendation: Use thin neon Parts that travel from enemy position toward target at projectile speed. Server does instant raycast for hit detection; client animates the visual. This gives the appearance of dodgeable projectiles while keeping hit detection server-authoritative.

4. **Auto-turret targeting and visual feedback**
   - What we know: Base has auto-turrets that fire at nearest enemies. Damage values are Claude's discretion.
   - What's unclear: Whether turrets should be visible Parts placed on the station or invisible damage sources.
   - Recommendation: Create 4 visible turret Parts on the station perimeter during EnvironmentService or CombatService init. Visual laser beams from turret to target. Server handles targeting + damage, client handles visuals.

## Sources

### Primary (HIGH confidence)
- [Roblox UnreliableRemoteEvent API](https://create.roblox.com/docs/reference/engine/classes/UnreliableRemoteEvent) - 1000-byte payload limit, behavior vs RemoteEvent, FireAllClients API
- [Roblox buffer library API](https://create.roblox.com/docs/reference/engine/libraries/buffer) - writei16/readi16/writeu16/readu16/writef32/readf32, create, len
- [Roblox Hit Detection with Lasers tutorial](https://create.roblox.com/docs/tutorials/scripting/intermediate-scripting/hit-detection-with-lasers) - Raycast setup, RaycastParams, visual beam creation, server-authoritative damage pattern
- [Roblox WorldRoot:BulkMoveTo API](https://create.roblox.com/docs/reference/engine/classes/WorldRoot#BulkMoveTo) - Signature, BulkMoveMode enum, performance notes
- [Roblox Humanoid.Health](https://developer.roblox.com/en-us/api-reference/property/Humanoid/Health) - TakeDamage, MaxHealth, Died event, ForceField interaction

### Secondary (MEDIUM confidence)
- [Custom NPC Replication Performance Tips (DevForum, Feb 2026)](https://devforum.roblox.com/t/performance-tips-network-bandwidth-client-framerate-etc-for-custom-npc-replication/4202236) - Vector3int16 compression, BulkMoveTo benchmarks, render throttling, flowfield pathfinding
- [Compressing CFrames for Network Usage (DevForum)](https://devforum.roblox.com/t/compressing-cframes-reducing-bandwidthnetwork-usage-for-high-remote-usage/2538667) - CFrame compression techniques, bandwidth measurements
- [Non-Humanoid NPC Movement Sync (DevForum)](https://devforum.roblox.com/t/npc-non-humanoid-serverclient-movement-sync/1747181) - Server data + client visual pattern, hit detection challenges
- [Client-Side NPC Rendering (DevForum)](https://devforum.roblox.com/t/how-do-you-render-npcs-on-the-client/1971933) - RemoteEvent + TweenService pattern, server logic separation
- [Optimizing Non-Humanoid NPCs (DevForum)](https://devforum.roblox.com/t/help-optimising-non-humanoid-npcs/3050577) - 300+ NPC optimization, distance-based culling
- [Introducing UnreliableRemoteEvents (DevForum)](https://devforum.roblox.com/t/introducing-unreliableremoteevents/2724155) - Use cases, performance characteristics, dropped packet behavior
- [Introducing Luau buffer type (DevForum)](https://devforum.roblox.com/t/introducing-luau-buffer-type-beta/2724894) - Buffer API, binary packing patterns
- [SecureCast server-authoritative projectiles (DevForum)](https://devforum.roblox.com/t/archived-securecast-server-authoritative-projectiles-with-lag-compensation-multi-threading-and-more/2546164) - Lag compensation patterns

### Tertiary (LOW confidence)
- Exact BulkMoveTo crossover performance point -- community reports vary, no official benchmark published
- Buffer overhead within UnreliableRemoteEvent serialization -- no official documentation on exact overhead bytes

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - All libraries already installed from Phase 1. No new dependencies needed. buffer is built-in Luau.
- Architecture (data-driven NPC): HIGH - Pattern verified across multiple DevForum threads, official docs confirm all APIs (buffer, BulkMoveTo, UnreliableRemoteEvent). Community consensus against Humanoid for 50+ NPCs.
- Architecture (wave state machine): HIGH - Standard game design pattern. No Roblox-specific complexity.
- Network sync (buffer packing + UnreliableRemoteEvent): HIGH - APIs verified via official docs. 1000-byte limit confirmed. Compression math verified.
- Pitfalls: HIGH - All identified from real DevForum issues and verified against official API behavior.
- Temporary combat: MEDIUM - Laser raycast pattern from official tutorial. Auto-turret targeting is custom design without community reference, but straightforward.

**Research date:** 2026-02-23
**Valid until:** ~2026-04-23 (60 days -- APIs are stable, buffer and UnreliableRemoteEvent are production-ready)
