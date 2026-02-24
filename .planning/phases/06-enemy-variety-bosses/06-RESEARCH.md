# Phase 6: Enemy Variety & Bosses - Research

**Researched:** 2026-02-24
**Domain:** Data-driven enemy type extension (Bomber, Shield Drone, Sprinter), multi-phase boss fight system (Mothership), endless wave composition scaling, proximity aura mechanics, server-authoritative boss state machine
**Confidence:** HIGH

## Summary

Phase 6 extends the existing data-driven enemy system (EnemyService + EnemyController) with three new enemy types (Bomber, Shield Drone, Sprinter), a multi-phase Mothership boss fight, and endless wave scaling after Wave 20. The existing architecture is already well-suited for extension: EnemyService maintains enemies as pure Luau data tables with type-specific tick functions, GameConfig.ENEMIES holds per-type stat templates, and EnemyController's visual model pool with TYPE_CONFIG supports new visual configurations. The primary technical challenge is not adding new enemy types (the pattern is established) but implementing two fundamentally new systems: (1) the Shield Drone's proximity aura that modifies nearby enemy damage intake, and (2) the Mothership boss as a multi-part entity with phase-based state machine, weak points, and boss-specific minion spawning.

The Bomber is architecturally simplest: a new tick function that accelerates toward the nearest player (or base) and detonates on proximity, dealing AoE damage. It follows the same data-driven pattern as Scout/Hunter with a different movement algorithm. The Sprinter adds randomized dodge jukes to the base movement pattern -- straightforward extension of the Scout drift pattern with randomized timing. The Shield Drone introduces a new gameplay mechanic: proximity-based damage reduction for nearby enemies. This requires a per-tick spatial query (which enemies are within aura range) and a damage modifier check in `DamageEnemy`. The existing `shieldDisabled` field on EnemyData (added in Phase 4 for EMP Blaster) already provides the mechanism to disable this aura -- the EMP weapon was designed for exactly this purpose.

The Mothership boss is the most complex addition. It is a single large entity managed as a specialized data table (not a regular enemy) with its own state machine (Phase1 -> Phase2 -> Phase3 -> Defeated). Each phase has different attack patterns, active weak points, and minion spawn behavior. Weak points are sub-entities tracked as an array within the boss data, each with its own HP and hit sphere. The boss does not use the standard position sync buffer (too large, needs more data per weak point); instead it uses dedicated reliable RemoteEvents for state changes, weak point updates, and attack telegraphs. Boss minions are regular enemies spawned through EnemyService with a special "BossMinion" type flag.

For endless mode, WaveService already supports arbitrary wave numbers (no wave cap exists). The key addition is a composition scaling system: a wave composition table that maps wave ranges to enemy type weight distributions. After Wave 20, composition shifts toward more dangerous mixes (higher Bomber/Shield Drone ratios, Shield Drone + Hunter combos). Stats continue scaling via the existing exponential multipliers.

**Primary recommendation:** Extend EnemyService with three new `_tick*` functions and a `_tickAura` pass for Shield Drone proximity effects. Add a new BossService for Mothership lifecycle (phase state machine, weak points, attacks, minion spawning). Extend EnemyController with three new TYPE_CONFIG visual entries plus distinct silhouettes. Add a BossController for client-side boss rendering, phase transition effects, and weak point highlighting. Extend WaveService with composition tables and boss wave detection (every 10th wave). Update GameConfig with enemy stats, boss stats, and composition weights.

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- **Bomber**: Suicide dive attack -- charges toward the base/players and detonates on impact. Must be shot down before it reaches its target. AoE damage on detonation.
- **Shield Drone**: Damage reduction aura -- nearby enemies take reduced damage (e.g. 75% less). Shield Drone must be killed first to deal full damage to protected enemies.
- **Sprinter**: Random dodge jukes -- moves straight then randomly jukes left/right at intervals. Unpredictable movement rewards tracking aim over prediction.
- Each enemy type is distinct in both color AND shape for maximum readability in chaotic fights.
- **3 attack phases** -- Phase 1: turrets. Phase 2: spawns adds + new attacks. Phase 3: desperate final stand. Classic boss arc with escalating intensity.
- **Simultaneous weak points** -- Multiple weak points active at once. Team splits up to attack different spots for coordination gameplay.
- **Unique boss minions** -- Boss spawns special minions only seen during boss fights. Unique mechanics (not regular enemies).
- **No enrage timer** -- Take as long as needed. The boss mechanics are the challenge, not a clock.
- **Big explosion + loot shower on defeat** -- Dramatic destruction sequence, bonus Dollars/Stars rain down for all players.
- **Fixed loot per player** -- Each player gets the same reward regardless of team size. Simple and fair.
- **Boss repeats every 10 waves** -- Wave 10, 20, 30, 40... Mothership returns with scaled-up stats each time. Periodic climax moments in endless mode.
- **Composition scaling** -- Higher waves introduce more dangerous enemy mixes (more Bombers, Shield Drone combos, Sprinter swarms). Tactical pressure increases through composition, not raw stat inflation.
- **Dual game-over condition** -- Run ends if base is destroyed OR all players are dead simultaneously. Both the base and the team must survive.
- **Repeating bosses** -- Mothership returns every 10 waves with scaled stats throughout endless mode.
- **Color + shape coded enemies** -- Each enemy type has a distinct neon color AND unique silhouette. Instant recognition even in chaos.

### Claude's Discretion
- Attack telegraph style (visual tells before enemy attacks)
- Boss phase transition attack patterns and mechanics
- Boss minion specific mechanic (healing, shielding, or swarming)
- Highscore metric formula
- Enemy death effects (pixel explosion vs neon dissolve vs other)
- Mothership entrance sequence (warp-in vs slow descent vs other)
- Bomber suicide dive visual telegraph (glowing trail, beeping, etc.)
- Specific neon colors and shapes per enemy type
- Damage reduction percentage for Shield Drone aura
- Sprinter juke timing and distance parameters
- Bomber detonation AoE radius and damage values

### Deferred Ideas (OUT OF SCOPE)
None -- discussion stayed within phase scope
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|-----------------|
| CMBT-04 | Bomber enemy type -- large, slow, drops explosive AoE charges, high HP | New Bomber entry in GameConfig.ENEMIES with `_tickBomber` function in EnemyService; suicide dive movement toward nearest player/base; AoE detonation via distance check against all players + base; distinct visual silhouette (bulky, orange/yellow neon) |
| CMBT-05 | Shield Drone enemy type -- generates protective shield around nearby aliens, must be destroyed first | New ShieldDrone entry in GameConfig.ENEMIES; `_tickShieldDrone` movement + `_tickAura` proximity pass checking nearby enemies within aura range; damage reduction modifier in `DamageEnemy`; interacts with existing `shieldDisabled` field (EMP Blaster counters it); distinct visual (compact, green neon, visible aura ring) |
| CMBT-06 | Sprinter enemy type -- very fast, zigzag flight pattern, low HP, hard to hit | New Sprinter entry in GameConfig.ENEMIES with `_tickSprinter` function; randomized juke timing and direction (not sinusoidal like Scout); low HP/high speed stats; distinct visual (slim, pink/magenta neon) |
| CMBT-07 | Boss (Mothership) appears every 10 waves with multiple attack phases and weak points | New BossService with phase state machine (Phase1/Phase2/Phase3/Defeated); weak point sub-entities with individual HP; turret attacks (Phase 1), adds spawning (Phase 2), desperation mode (Phase 3); BossController for client rendering + phase transitions; WaveService detects boss waves (wave % 10 == 0) |
| CMBT-14 | Endless waves after Wave 20 with continuously scaling difficulty for highscore chasing | WaveService removes no wave cap (already uncapped); wave composition table with weight distributions per wave range; after Wave 20, composition shifts toward dangerous mixes; existing HP/speed exponential scaling continues; highscore tracking via session stats |
</phase_requirements>

## Standard Stack

### Core (Phase 6 specific -- no new Wally packages needed)

| Library | Already Installed | Purpose in Phase 6 | Why |
|---------|-------------------|---------------------|-----|
| Signal | Yes (sleitnick/signal@2.0.3) | Boss phase change events (OnPhaseChanged, OnBossDefeated, OnWeakPointDestroyed), wave composition events | Inter-service communication for boss lifecycle |
| Trove | Yes (sleitnick/trove@1.8.0) | Per-boss-fight cleanup (attack coroutines, minion connections, visual effects), per-wave composition cleanup | Prevents leaks when boss dies or waves transition |
| Net | Yes (sleitnick/net@0.2.0) | New remotes for boss state sync, weak point updates, boss attacks, loot shower | Already used by RemoteService |
| t | Yes (osyrisrblx/t@3.1.1) | Validation for any new client-to-server boss-related remotes (if any) | Already used by RemoteService |
| buffer (built-in) | Built into Luau | Existing enemy position packing -- new enemy types use the same 8-byte format since they are regular data-table enemies | No changes to sync protocol needed for Bomber/ShieldDrone/Sprinter |

### Roblox Built-in APIs Used Heavily

| API | Purpose | Key Methods |
|-----|---------|-------------|
| RunService.Heartbeat | Server-side boss tick (phase logic, attack timing, weak point tracking), aura proximity checks | `.Heartbeat:Connect()` |
| RunService.RenderStepped | Client-side boss model interpolation, aura visual effects, weak point highlighting | `.RenderStepped:Connect()` |
| TweenService | Boss phase transitions, bomber glow ramp-up, shield aura pulse, boss entrance sequence, loot shower | `:Create()` |
| Debris | Auto-cleanup for boss attack visuals, detonation effects, loot particle effects | `:AddItem()` |
| workspace | Raycast for boss turret attacks, magnitude checks for aura proximity and bomber detonation | `:Raycast()`, magnitude checks |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Per-tick aura proximity check (magnitude loop) | Spatial hash grid | Spatial hashing is faster for hundreds of entities but adds complexity. With 50-80 enemies max, a brute-force magnitude check at 1-2 Shield Drones per wave is negligible cost. Use simple magnitude. |
| Separate BossService module | Boss logic inside EnemyService | Boss has fundamentally different lifecycle (phases, weak points, custom attacks) that would bloat EnemyService. Separate module keeps both clean. |
| Dedicated boss position sync remote | Reuse enemy position buffer | Boss needs more data than position (phase, weak point HP, attack state). Dedicated reliable remotes are clearer and boss only exists occasionally. |
| Weight-based composition table | Hardcoded wave definitions | Weight tables scale to infinite waves without maintenance. Hardcoded tables stop at the last defined wave. |

## Architecture Patterns

### Recommended Module Structure

```
src/
  server/
    Services/
      EnemyService.luau         # (EXTEND) Add _tickBomber, _tickShieldDrone, _tickSprinter, _tickAura, aura damage modifier in DamageEnemy
      WaveService.luau           # (EXTEND) Add boss wave detection, composition tables, endless scaling
      CombatService.luau         # (MINOR) Boss damage forwarding to BossService
      BossService.luau           # (NEW) Mothership lifecycle: phase state machine, weak points, attacks, minion spawning, loot
  client/
    Controllers/
      EnemyController.luau      # (EXTEND) Add 3 new TYPE_CONFIG entries with distinct silhouettes + aura visual ring for ShieldDrone
      BossController.luau        # (NEW) Boss visual rendering, phase transitions, weak point highlighting, attack visuals, entrance/defeat sequences
  shared/
    Config/
      GameConfig.luau           # (EXTEND) New enemy stats, boss stats, composition tables, boss attack parameters
    Remotes/
      RemoteDefinitions.luau    # (EXTEND) Boss-specific remotes
```

### Pattern 1: Enemy Type Extension (Server)

**What:** Each new enemy type is added as a new entry in GameConfig.ENEMIES and a corresponding `_tick*` function in EnemyService. The existing Heartbeat loop dispatches to the correct tick based on `enemy.enemyType`. The EnemyData type union is extended to include the new types.

**When to use:** For Bomber, Shield Drone, and Sprinter -- all three follow the standard data-table enemy pattern.

**Why:** The pattern is already established for Scout and Hunter. Adding new types is purely additive -- no existing code needs restructuring.

**Example:**
```luau
-- Extend EnemyData type union
export type EnemyData = {
    id: number,
    enemyType: "Scout" | "Hunter" | "Bomber" | "ShieldDrone" | "Sprinter",
    -- ... existing fields ...
    -- Bomber-specific fields
    detonationRadius: number?,
    isCharging: boolean?,        -- true when in final dive acceleration
    chargeStartTime: number?,
    -- ShieldDrone-specific fields
    auraRadius: number?,
    auraReduction: number?,      -- damage reduction factor (0.0 to 1.0)
    -- Sprinter-specific fields
    jukeTimer: number?,          -- countdown to next juke
    jukeDirection: number?,      -- -1 or 1 (left/right)
    jukeRemaining: number?,      -- studs remaining in current juke
}

-- New tick function for Bomber (in EnemyService)
local function _tickBomber(enemy: EnemyData, dt: number)
    -- Find nearest player or base
    local nearestPlayer, nearestPos, nearestDist = _getNearestPlayer(enemy.position, 200)
    local baseDistSq = (enemy.position - BASE_TARGET).Magnitude

    -- Target is whichever is closer: nearest player or base
    local targetPos = BASE_TARGET
    if nearestPos and nearestDist < baseDistSq then
        targetPos = nearestPos
    end

    local toTarget = (targetPos - enemy.position)
    if toTarget.Magnitude < 0.1 then return end
    local dir = toTarget.Unit

    -- Apply slow factor
    local effectiveSpeed = enemy.speed * (1 - (enemy.slowFactor or 0))

    -- Charge acceleration when close (final dive)
    local config = GameConfig.ENEMIES.Bomber
    if toTarget.Magnitude < config.chargeDistance then
        effectiveSpeed *= config.chargeSpeedMultiplier
        enemy.isCharging = true
    end

    enemy.position = enemy.position + dir * effectiveSpeed * dt

    -- Detonation check
    if toTarget.Magnitude < config.detonationRadius then
        _detonateBomber(enemy)
    end
end
```

### Pattern 2: Shield Drone Aura System (Server)

**What:** A per-tick aura pass runs after all enemy movement. For each alive ShieldDrone, it iterates all other alive enemies and marks those within `auraRadius` as "shielded." The `DamageEnemy` function checks this shielded status and reduces incoming damage. The existing `shieldDisabled` field (from Phase 4 EMP Blaster) overrides this -- if a ShieldDrone has `shieldDisabled = true`, its aura does not apply.

**When to use:** Every server Heartbeat tick, after enemy movement updates.

**Why:** Proximity-based aura effects are a standard game pattern. The brute-force approach (check all enemies against all ShieldDrones) is O(n*m) where n=enemies and m=shield drones. With m=1-3 and n=50-80, this is 50-240 magnitude checks per tick -- negligible.

**Critical interaction:** The EMP Blaster's `ApplyShieldDisable` already exists on EnemyService. When applied to a Shield Drone, it disables the drone's aura for the EMP duration. This creates the intended "EMP counters Shield Drone" dynamic without any new weapon code.

**Example:**
```luau
-- New field on EnemyData (computed per tick, not stored permanently)
-- shieldedBy: number? -- id of the ShieldDrone providing protection

-- Aura pass (runs after all enemy ticks)
local function _tickAuras()
    -- First, clear all shielded flags
    for _, enemy in enemies do
        if enemy.state == "alive" then
            enemy.shieldedBy = nil
        end
    end

    -- Then, for each alive ShieldDrone whose shield is not disabled, mark nearby enemies
    for _, drone in enemies do
        if drone.state == "alive"
           and drone.enemyType == "ShieldDrone"
           and not drone.shieldDisabled then
            local config = GameConfig.ENEMIES.ShieldDrone
            for _, enemy in enemies do
                if enemy.state == "alive"
                   and enemy.id ~= drone.id
                   and (enemy.position - drone.position).Magnitude <= config.auraRadius then
                    enemy.shieldedBy = drone.id
                end
            end
        end
    end
end

-- Modify DamageEnemy to check shielded status
function EnemyService:DamageEnemy(enemyId, damage, sourcePosition): boolean
    for _, enemy in enemies do
        if enemy.id == enemyId and enemy.state == "alive" then
            local effectiveDamage = damage

            -- Apply Shield Drone damage reduction if shielded
            if enemy.shieldedBy then
                local config = GameConfig.ENEMIES.ShieldDrone
                effectiveDamage = math.floor(damage * (1 - config.auraReduction))
                -- Minimum 1 damage to prevent complete immunity
                effectiveDamage = math.max(1, effectiveDamage)
            end

            enemy.hp -= effectiveDamage
            -- ... rest of existing logic
        end
    end
end
```

### Pattern 3: Sprinter Juke Movement (Server)

**What:** The Sprinter moves toward the base like a Scout but periodically performs random lateral jukes. Instead of the predictable sinusoidal drift of a Scout, the Sprinter has a juke timer that fires at random intervals. When it fires, the Sprinter picks a random direction (left or right) and distance, then moves laterally for a short burst before resuming its base-ward course.

**When to use:** In `_tickSprinter` called from the Heartbeat loop.

**Example:**
```luau
local function _tickSprinter(enemy: EnemyData, dt: number)
    local baseDir = (BASE_TARGET - enemy.position)
    if baseDir.Magnitude < 0.1 then return end
    baseDir = baseDir.Unit

    local config = GameConfig.ENEMIES.Sprinter
    local effectiveSpeed = enemy.speed * (1 - (enemy.slowFactor or 0))

    -- Perpendicular direction for lateral movement
    local perp = baseDir:Cross(Vector3.yAxis)
    if perp.Magnitude < 0.01 then perp = Vector3.xAxis else perp = perp.Unit end

    -- Juke logic
    enemy.jukeTimer = (enemy.jukeTimer or 0) - dt
    local lateralMove = Vector3.zero

    if (enemy.jukeRemaining or 0) > 0 then
        -- Currently juking: move laterally
        local jukeSpeed = config.jukeSpeed
        local jukeDelta = jukeSpeed * dt
        lateralMove = perp * (enemy.jukeDirection or 1) * jukeDelta
        enemy.jukeRemaining = (enemy.jukeRemaining :: number) - jukeDelta
    elseif enemy.jukeTimer <= 0 then
        -- Start new juke
        enemy.jukeTimer = config.jukeIntervalMin + math.random() * (config.jukeIntervalMax - config.jukeIntervalMin)
        enemy.jukeDirection = if math.random() > 0.5 then 1 else -1
        enemy.jukeRemaining = config.jukeDistanceMin + math.random() * (config.jukeDistanceMax - config.jukeDistanceMin)
    end

    -- Combine forward movement + lateral juke
    local moveVector = baseDir * effectiveSpeed * dt + lateralMove
    enemy.position = enemy.position + moveVector
end
```

### Pattern 4: Boss Phase State Machine (Server - BossService)

**What:** The Mothership boss is managed by a dedicated BossService with its own state machine (Idle -> Entrance -> Phase1 -> Phase2 -> Phase3 -> Defeated). The boss data is a specialized table separate from the regular enemies array. Each phase has: an attack pattern table, a set of active weak points, and transition conditions (weak point HP thresholds). Attacks run on timers using the same Heartbeat-driven approach as enemy ticks.

**When to use:** Every 10th wave (wave % 10 == 0), WaveService enters a "BossWave" variant of the Active state that delegates to BossService instead of standard EnemyService spawning.

**Why:** Bosses have fundamentally different gameplay mechanics than regular enemies: multi-phase progression, targetable weak points (not one HP bar), custom attack patterns, and minion spawning. Putting this in EnemyService would create a maintenance nightmare.

**Example:**
```luau
-- BossService data structure
export type BossPhase = "Idle" | "Entrance" | "Phase1" | "Phase2" | "Phase3" | "Defeated"

export type WeakPoint = {
    id: number,
    offset: Vector3,        -- offset from boss center
    hp: number,
    maxHp: number,
    hitRadius: number,       -- sphere radius for hit detection
    isActive: boolean,       -- only active weak points can be damaged
}

export type BossData = {
    position: Vector3,
    phase: BossPhase,
    weakPoints: { WeakPoint },
    totalHP: number,          -- sum of all weak point HP
    maxTotalHP: number,
    phaseTimer: number,       -- time in current phase
    lastAttackTime: number,
    attackCooldown: number,
    waveNumber: number,       -- which wave this boss was spawned for (scaling)
    hpMultiplier: number,     -- stat scaling based on wave number
}

-- Phase transition logic
local function _checkPhaseTransition(boss: BossData)
    local hpRatio = boss.totalHP / boss.maxTotalHP

    if boss.phase == "Phase1" and hpRatio <= 0.66 then
        _transitionToPhase(boss, "Phase2")
    elseif boss.phase == "Phase2" and hpRatio <= 0.33 then
        _transitionToPhase(boss, "Phase3")
    elseif boss.totalHP <= 0 then
        _transitionToPhase(boss, "Defeated")
    end
end
```

### Pattern 5: Wave Composition Table (Server - WaveService)

**What:** Instead of hardcoded wave definitions, a composition weight table maps wave ranges to spawn probability weights per enemy type. When spawning enemies for a wave, the system rolls against these weights to determine each enemy's type. This scales infinitely for endless mode.

**When to use:** WaveService/EnemyService enemy type determination during `_queueSpawnGroup`.

**Why:** The current system uses simple if/else logic (wave >= 4 means Hunter can appear). This does not scale to 6 enemy types across infinite waves. A weight table is declarative, tunable, and naturally extensible.

**Example:**
```luau
-- GameConfig composition weights per wave range
-- Weights are relative (not percentages) -- normalized at runtime
GameConfig.WAVE_COMPOSITION = {
    { maxWave = 3,  weights = { Scout = 10, Hunter = 0, Bomber = 0, ShieldDrone = 0, Sprinter = 0 } },
    { maxWave = 5,  weights = { Scout = 8, Hunter = 2, Bomber = 0, ShieldDrone = 0, Sprinter = 0 } },
    { maxWave = 9,  weights = { Scout = 6, Hunter = 3, Bomber = 1, ShieldDrone = 0, Sprinter = 1 } },
    { maxWave = 14, weights = { Scout = 5, Hunter = 3, Bomber = 2, ShieldDrone = 1, Sprinter = 2 } },
    { maxWave = 19, weights = { Scout = 4, Hunter = 3, Bomber = 2, ShieldDrone = 2, Sprinter = 3 } },
    { maxWave = math.huge, weights = { Scout = 3, Hunter = 3, Bomber = 3, ShieldDrone = 3, Sprinter = 4 } },
}

-- Resolve weights for a given wave
local function _getCompositionWeights(wave: number): { [string]: number }
    for _, entry in GameConfig.WAVE_COMPOSITION do
        if wave <= entry.maxWave then
            return entry.weights
        end
    end
    -- Fallback (should not reach due to math.huge)
    return GameConfig.WAVE_COMPOSITION[#GameConfig.WAVE_COMPOSITION].weights
end

-- Roll enemy type from weights
local function _rollEnemyType(weights: { [string]: number }): string
    local total = 0
    for _, w in weights do
        total += w
    end
    local roll = math.random() * total
    local accumulator = 0
    for enemyType, w in weights do
        accumulator += w
        if roll <= accumulator then
            return enemyType
        end
    end
    return "Scout" -- fallback
end
```

### Pattern 6: Boss Weak Point Hit Detection (Server)

**What:** When a player fires during a boss wave, WeaponService (or BossService) checks the aim ray against each active weak point's sphere (offset from boss center position). This reuses the existing ray-sphere intersection pattern from Phase 3/4 but checks against weak point positions instead of enemy positions.

**When to use:** During weapon fire when a boss is active.

**Example:**
```luau
-- BossService: check if a ray hits any active weak point
function BossService:CheckWeakPointHit(origin: Vector3, aimDir: Vector3, maxRange: number): (number?, Vector3?)
    if not activeBoss then return nil, nil end

    local nearestDist = maxRange
    local hitWeakPointId: number? = nil
    local hitPos: Vector3? = nil

    for _, wp in activeBoss.weakPoints do
        if not wp.isActive or wp.hp <= 0 then continue end

        local wpWorldPos = activeBoss.position + wp.offset
        local toWP = wpWorldPos - origin
        local projection = toWP:Dot(aimDir)

        if projection > 0 and projection < nearestDist then
            local projectedPoint = origin + aimDir * projection
            local distToRay = (wpWorldPos - projectedPoint).Magnitude

            if distToRay < wp.hitRadius then
                nearestDist = projection
                hitWeakPointId = wp.id
                hitPos = wpWorldPos
            end
        end
    end

    return hitWeakPointId, hitPos
end
```

### Anti-Patterns to Avoid

- **Boss as regular enemy in EnemyService:** The boss has fundamentally different data (phases, weak points, custom attacks). Cramming it into EnemyData creates a bloated union type and spaghetti conditionals in every tick function. Use a separate BossService.
- **Aura check in DamageEnemy only (lazy evaluation):** Checking "is this enemy near a Shield Drone?" only when damage occurs misses the case where the Shield Drone dies between checks. Pre-compute shielded status every tick so it is always current.
- **Hardcoded wave compositions:** Defining every wave individually (wave 21 = {5 Scouts, 3 Hunters, 2 Bombers}) is unmaintainable for endless mode. Use weight tables that scale infinitely.
- **Boss using UnreliableRemoteEvent for state:** Boss phase changes, weak point destruction, and attack telegraphs MUST use reliable RemoteEvents. Dropping a phase transition packet means the client is permanently desynced.
- **Shield Drone aura making enemies fully immune:** 100% damage reduction creates frustrating "zero damage" gameplay. Always allow minimum 1 damage so players see progress even against shielded enemies.
- **Bomber detonation damaging players through walls:** Bomber AoE damage should use magnitude-only checks (since enemies are data-only, no geometry exists to occlude). This is acceptable for the game's design but should be documented as intentional.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Boss phase state machine | Ad-hoc if/else chains | Structured state table (like WaveService pattern) | WaveService already establishes the state handler pattern with enter/tick callbacks. Reuse for boss phases. |
| Proximity aura spatial query | Complex spatial partitioning | Simple magnitude loop | With 1-3 Shield Drones and 50-80 enemies, O(n*m) is < 240 checks. Not worth the complexity of spatial hashing. |
| Enemy type visual configuration | Per-type EnemyController branches | TYPE_CONFIG table extension | The existing TYPE_CONFIG pattern in EnemyController handles type-specific visuals declaratively. Just add entries. |
| Wave composition scaling | Per-wave hardcoded enemy lists | Weight-based composition table | Scales infinitely for endless mode with zero maintenance per wave. |
| Boss entrance/defeat VFX | Complex particle systems | TweenService on Part properties (scale, transparency, glow) | Part-based tweens match the existing retro-neon aesthetic and are performant. |
| Weak point hit detection | New hit detection algorithm | Existing ray-sphere intersection pattern from CombatService | Same math, different target positions. Reuse the pattern. |
| Boss attack telegraphs | Custom visual system | RemoteEvent + client-side TweenService | Server fires "attack incoming" event with type + position; client renders telegraph. Same pattern as HunterProjectile. |

**Key insight:** Phase 6 is primarily an *extension* phase, not a new-system phase. The data-driven enemy pattern, position sync protocol, visual model pooling, and hit detection math are all established. The only truly new systems are the boss phase state machine and the Shield Drone aura -- everything else follows existing patterns.

## Common Pitfalls

### Pitfall 1: Shield Drone Aura Not Clearing on Drone Death
**What goes wrong:** After a Shield Drone dies, enemies that were in its aura remain "shielded" forever because the shielded flag was never cleared.
**Why it happens:** If shielded status is stored as a persistent field and only set (never cleared), dead drones leave orphaned flags.
**How to avoid:** Clear ALL `shieldedBy` flags at the START of each aura tick pass, then re-apply based on alive Shield Drones. This ensures status is always current. When a Shield Drone dies, the next tick automatically clears all its aura effects.
**Warning signs:** Enemies continuing to take reduced damage after all Shield Drones are dead.

### Pitfall 2: Bomber Detonation Double-Counting
**What goes wrong:** A Bomber's detonation damages the same player/base multiple times because the detonation runs during the movement tick and the damage tick overlaps.
**Why it happens:** If the Bomber's death and detonation are not atomic, the same Bomber could be processed multiple times before being swept from the array.
**How to avoid:** Mark the Bomber as "dead" immediately upon detonation (before dealing damage). The dead sweep pass removes it. Use a separate `_detonateBomber` function that atomically marks dead + deals AoE damage.
**Warning signs:** Base taking 2x expected damage from a single Bomber, or players dying from a single Bomber impact that should only have done partial HP damage.

### Pitfall 3: Boss Weak Point Desync Between Server and Client
**What goes wrong:** A weak point is destroyed on the server but the client still shows it as targetable, or the boss transitions to Phase 2 on the server but the client is stuck in Phase 1 visuals.
**Why it happens:** Using UnreliableRemoteEvent for boss state (which can drop packets) or sending state changes too infrequently.
**How to avoid:** Use reliable RemoteEvents for ALL boss state changes: phase transitions, weak point destruction, attack start/end. Send a full boss state snapshot on late-join. Client always defers to server state.
**Warning signs:** Players shooting at destroyed weak points, or boss attack visuals not matching server behavior.

### Pitfall 4: Endless Mode Performance Degradation at High Waves
**What goes wrong:** After Wave 40+, so many enemies spawn that the position buffer exceeds 1000 bytes (UnreliableRemoteEvent limit), or server Heartbeat drops below 30fps.
**Why it happens:** Enemy count formula is linear (4 + 2*(wave-1)), so Wave 50 = 102 enemies. At 8 bytes each = 816 bytes, still within limit. But the real issue is server-side magnitude checks scaling quadratically when Shield Drone aura checks are included.
**How to avoid:** Cap maximum alive enemies at ~100 (enemy count from formula is "total to spawn" not "alive simultaneously"). Use spawn pacing so the alive count stays manageable. For aura checks, early-exit if no Shield Drones are alive (skip the entire aura pass).
**Warning signs:** Server framerate dropping, enemies freezing on clients, "Position buffer size approaching limit" warning.

### Pitfall 5: Boss Wave Blocking Regular Wave Progression
**What goes wrong:** A boss wave starts but no regular enemies spawn, so there is nothing to fight while the boss slowly enters. Or the boss dies but the wave does not transition because WaveService still expects regular enemies to be cleared.
**Why it happens:** Boss waves have a different lifecycle than regular waves. The standard "all enemies spawned AND alive count == 0" check does not account for the boss entity.
**How to avoid:** WaveService should detect boss waves (wave % 10 == 0) and enter a "BossActive" sub-state within Active. In this sub-state, wave completion is determined by boss defeat (BossService.OnBossDefeated signal), not by enemy count. Regular enemies can still spawn as boss minions during the fight.
**Warning signs:** Boss wave never ending, or wave ending prematurely when the boss spawns minions that die.

### Pitfall 6: Sprinter Jukes Moving Through Station Geometry
**What goes wrong:** Sprinter lateral jukes move the enemy sideways through walls or outside the playable area.
**Why it happens:** Enemy movement has no collision detection against station geometry (they are data-only with no physics). Lateral jukes can push them into walls.
**How to avoid:** Clamp enemy positions to the playable bounds after movement. The station is ~160 studs wide (X: -80 to 80) and enemies approach from specific directions, so simple axis-aligned bounds clamping is sufficient. The enemy spawn points are already outside the station, so only lateral movement needs clamping.
**Warning signs:** Enemies stuck inside walls on the client, or appearing to phase through geometry.

### Pitfall 7: Bomber Visual Telegraph Not Visible Enough
**What goes wrong:** Players cannot tell a Bomber is about to detonate because the visual warning is too subtle, leading to frustrating "invisible death" moments.
**Why it happens:** The Bomber's charge state accelerates speed but has no distinct visual tell that it is about to explode.
**How to avoid:** When a Bomber enters charge mode (close to target), fire a RemoteEvent to clients that triggers a visible glow ramp-up: the Bomber's neon accent pulsates faster and brighter, and a growing sphere effect appears. Give at least 1-2 seconds of visible warning.
**Warning signs:** Player feedback that Bomber deaths feel "unfair" or "out of nowhere."

## Code Examples

### GameConfig Additions for Phase 6

```luau
-- Phase 6: New Enemy Types
GameConfig.ENEMIES.Bomber = {
    hp = 120,
    speed = 8,                      -- Slow approach
    damage = 50,                    -- Damage to base on contact (non-detonation)
    collisionDamage = 15,           -- Collision with players
    detonationDamage = 40,          -- AoE damage on detonation
    detonationRadius = 15,          -- Studs
    chargeDistance = 25,            -- Distance at which charge begins
    chargeSpeedMultiplier = 2.5,    -- Speed boost during charge
}

GameConfig.ENEMIES.ShieldDrone = {
    hp = 45,
    speed = 12,
    damage = 10,                    -- Low base damage
    collisionDamage = 5,
    auraRadius = 20,                -- Studs radius of shield effect
    auraReduction = 0.75,           -- 75% damage reduction for protected enemies
}

GameConfig.ENEMIES.Sprinter = {
    hp = 20,
    speed = 28,                     -- Very fast
    damage = 15,
    collisionDamage = 8,
    jukeIntervalMin = 0.8,          -- Minimum seconds between jukes
    jukeIntervalMax = 2.0,          -- Maximum seconds between jukes
    jukeDistanceMin = 3,            -- Minimum lateral juke distance (studs)
    jukeDistanceMax = 8,            -- Maximum lateral juke distance (studs)
    jukeSpeed = 40,                 -- Lateral speed during juke (studs/sec)
}

-- Phase 6: Boss Configuration
GameConfig.BOSS = {
    SPAWN_WAVE_INTERVAL = 10,       -- Boss appears every N waves
    ENTRANCE_DURATION = 4.0,        -- Seconds for warp-in entrance
    POSITION = Vector3.new(0, 40, -180), -- Boss hovers above battlefield

    -- Base stats (scaled by wave number)
    BASE_TOTAL_HP = 3000,
    HP_SCALING_PER_CYCLE = 1.5,     -- HP multiplier per boss cycle (10, 20, 30...)

    -- Weak points
    WEAK_POINTS = {
        { id = 1, offset = Vector3.new(-20, 0, 0), hitRadius = 5, hpFraction = 0.25 },  -- Left engine
        { id = 2, offset = Vector3.new(20, 0, 0), hitRadius = 5, hpFraction = 0.25 },   -- Right engine
        { id = 3, offset = Vector3.new(0, 5, 5), hitRadius = 6, hpFraction = 0.30 },    -- Bridge
        { id = 4, offset = Vector3.new(0, -5, -5), hitRadius = 4, hpFraction = 0.20 },  -- Core (exposed in Phase 3)
    },

    -- Phase transitions (based on total HP ratio)
    PHASE2_THRESHOLD = 0.66,        -- Transition at 66% HP
    PHASE3_THRESHOLD = 0.33,        -- Transition at 33% HP

    -- Phase 1: Turret attacks
    PHASE1_TURRET_DAMAGE = 15,
    PHASE1_TURRET_INTERVAL = 2.0,   -- Seconds between turret volleys
    PHASE1_TURRET_COUNT = 2,        -- Number of simultaneous turret shots

    -- Phase 2: Adds + new attacks
    PHASE2_MINION_SPAWN_INTERVAL = 8.0,
    PHASE2_MINION_COUNT = 3,        -- Minions per spawn wave
    PHASE2_MISSILE_DAMAGE = 25,
    PHASE2_MISSILE_INTERVAL = 4.0,

    -- Phase 3: Desperate final stand
    PHASE3_TURRET_INTERVAL = 1.0,   -- Faster turret fire
    PHASE3_TURRET_COUNT = 4,
    PHASE3_MINION_SPAWN_INTERVAL = 5.0,
    PHASE3_MINION_COUNT = 5,

    -- Loot
    LOOT_DOLLARS = 50,              -- Per player
    LOOT_STARS = 5,                 -- Per player

    -- Boss Minion stats
    MINION = {
        hp = 40,
        speed = 18,
        damage = 10,
        collisionDamage = 10,
        -- Minion-specific: heals the boss weak points slowly if left alive
        healRate = 2,               -- HP per second healed to a random weak point
        healRange = 30,             -- Must be within this range of boss to heal
    },
}

-- Phase 6: Wave Composition (weight-based for endless scaling)
GameConfig.WAVE_COMPOSITION = {
    { maxWave = 3,  weights = { Scout = 10, Hunter = 0, Bomber = 0, ShieldDrone = 0, Sprinter = 0 } },
    { maxWave = 5,  weights = { Scout = 7, Hunter = 3, Bomber = 0, ShieldDrone = 0, Sprinter = 0 } },
    { maxWave = 9,  weights = { Scout = 5, Hunter = 3, Bomber = 1, ShieldDrone = 0, Sprinter = 2 } },
    { maxWave = 14, weights = { Scout = 4, Hunter = 3, Bomber = 2, ShieldDrone = 1, Sprinter = 3 } },
    { maxWave = 19, weights = { Scout = 3, Hunter = 3, Bomber = 2, ShieldDrone = 2, Sprinter = 3 } },
    { maxWave = math.huge, weights = { Scout = 2, Hunter = 3, Bomber = 3, ShieldDrone = 3, Sprinter = 4 } },
}

-- Phase 6: Highscore formula
GameConfig.HIGHSCORE = {
    POINTS_PER_WAVE = 100,          -- Base points per wave survived
    POINTS_PER_KILL = 10,           -- Points per enemy killed
    POINTS_PER_BOSS_KILL = 500,     -- Bonus for defeating boss
    WAVE_MULTIPLIER_RATE = 0.05,    -- +5% multiplier per wave (compounds)
}
```

### RemoteDefinitions Additions for Phase 6

```luau
----------------------------------------------------------------------
-- Phase 6: Enemy & Boss Remotes
----------------------------------------------------------------------

-- Server notifies clients of bomber charge state (for visual telegraph)
Remotes.BomberCharging = {
    name = "BomberCharging",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

-- Server notifies clients of bomber detonation (for explosion visual)
Remotes.BomberDetonated = {
    name = "BomberDetonated",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

-- Server notifies clients of Shield Drone aura state (for aura visual ring)
Remotes.ShieldAuraUpdate = {
    name = "ShieldAuraUpdate",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

-- Boss state sync (phase, weak point HP, position)
Remotes.BossStateUpdate = {
    name = "BossStateUpdate",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

-- Boss attack telegraph (clients show visual warning)
Remotes.BossAttack = {
    name = "BossAttack",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

-- Boss weak point hit feedback
Remotes.BossWeakPointHit = {
    name = "BossWeakPointHit",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

-- Boss defeated (triggers loot shower + destruction sequence)
Remotes.BossDefeated = {
    name = "BossDefeated",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}
```

### EnemyController TYPE_CONFIG Extensions

```luau
-- New visual configurations for Phase 6 enemy types
-- Each type has distinct color + shape for readability (user decision)

TYPE_CONFIG.Bomber = {
    -- Orange/yellow neon -- bulky, threatening
    bodyColor = Color3.fromRGB(160, 100, 20),
    accentColor = Color3.fromRGB(255, 160, 0),
    wingColor = Color3.fromRGB(140, 85, 15),
    bodySize = Vector3.new(6, 3, 5),       -- Wider, bulkier than others
    wingSize = Vector3.new(2, 0.8, 3),     -- Stubby wings
    accentSize = Vector3.new(5, 0.4, 4),
}

TYPE_CONFIG.ShieldDrone = {
    -- Green neon -- compact, support role
    bodyColor = Color3.fromRGB(30, 120, 50),
    accentColor = Color3.fromRGB(0, 255, 100),
    wingColor = Color3.fromRGB(25, 100, 40),
    bodySize = Vector3.new(3, 3, 3),       -- Compact sphere-ish
    wingSize = Vector3.new(2, 0.4, 2),     -- Small stabilizer fins
    accentSize = Vector3.new(2.5, 0.3, 2.5),
}

TYPE_CONFIG.Sprinter = {
    -- Pink/magenta neon -- slim, fast
    bodyColor = Color3.fromRGB(150, 30, 120),
    accentColor = Color3.fromRGB(255, 50, 200),
    wingColor = Color3.fromRGB(130, 25, 100),
    bodySize = Vector3.new(3, 1.5, 7),     -- Long, narrow, aerodynamic
    wingSize = Vector3.new(4, 0.3, 3),     -- Swept-back wings
    accentSize = Vector3.new(2.5, 0.25, 6),
}
```

### Boss Visual Model (Client - BossController)

```luau
-- Mothership is a large model built from Parts (same pattern as enemy models)
-- Key difference: much larger, multiple accent sections, visible weak point markers

local BOSS_BODY_SIZE = Vector3.new(60, 15, 40)
local BOSS_BODY_COLOR = Color3.fromRGB(50, 45, 65)
local BOSS_ACCENT_COLOR = Color3.fromRGB(255, 200, 0) -- Gold/yellow neon

-- Weak points are visible as glowing spheres at the offset positions
-- Active weak points pulse; destroyed weak points are dark and cracked
local function _createWeakPointVisual(offset: Vector3, radius: number): Part
    local part = Instance.new("Part")
    part.Shape = Enum.PartType.Ball
    part.Size = Vector3.one * radius * 2
    part.Material = Enum.Material.Neon
    part.Color = Color3.fromRGB(255, 50, 50) -- Red glow = targetable
    part.Anchored = true
    part.CanCollide = false
    return part
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Humanoid NPC bosses with huge health bars | Data-driven boss with weak point sub-entities | 2023+ | Multi-target boss gameplay; performance at scale; server-authoritative |
| Single HP bar for boss | Multiple weak points with independent HP | Standard in action games | Creates coordination gameplay; team splits to cover different targets |
| Linear stat scaling for endless | Composition scaling (enemy mix changes) | Standard in wave shooters | Tactical depth increases; not just "enemies are spongier" |
| Hardcoded wave definitions | Weight-based composition tables | Standard for endless modes | Scales to infinite waves; easily tunable via config |
| Boss attacks as random selection | Phase-based attack patterns with escalation | Standard in boss design | Creates a learnable arc; each phase feels distinct |

**Deprecated/outdated:**
- **Boss as oversized Humanoid:** Performance nightmare at scale. No support for weak points or phase-based mechanics. All modern Roblox boss designs use custom systems.
- **GetPartBoundsInRadius for proximity checks:** Requires physical Parts to exist. Since enemies are data-only, use magnitude checks on position vectors directly.

## Open Questions

1. **Boss visual model complexity and Part count**
   - What we know: The Mothership needs to be visually impressive but must not tank client FPS. The existing enemy models are 4 Parts each.
   - What's unclear: How many Parts can the boss model have before impacting low-end devices. 20-30 Parts for a single large model should be fine.
   - Recommendation: Target 15-25 Parts for the boss model (body, wings, turrets, weak point markers, accent strips). Test on low-end and adjust.

2. **Boss minion healing mechanic balance**
   - What we know: User decided boss minions have a unique mechanic (not regular enemies). Healing fits the "kill them or they undo your progress" dynamic.
   - What's unclear: How fast healing should be relative to player DPS to feel challenging but not frustrating.
   - Recommendation: Start with 2 HP/sec per minion. With 3 minions alive = 6 HP/sec. A single player does ~33 DPS with Laser Pistol (10 damage / 0.3s). Healing rate is ~18% of single-player DPS. Teams of 4+ can easily out-damage it. Test and tune.

3. **Shield Drone aura visual feedback on affected enemies**
   - What we know: Players need to see which enemies are shielded to understand they should kill the drone first.
   - What's unclear: Whether to show a green tint on shielded enemies, a connecting beam from drone to enemy, or a shield bubble effect.
   - Recommendation: Green tint overlay on shielded enemy accent parts (cheapest, most readable). The Shield Drone itself has a visible pulsing green ring around it. Fire a periodic `ShieldAuraUpdate` remote with the drone's id and position so the client can render the aura ring.

4. **Highscore persistence and leaderboard**
   - What we know: CMBT-14 requires highscore chasing. PLYR-08 tracks persistent highscore per player (Phase 10).
   - What's unclear: Whether Phase 6 should add session-only highscore display or wait for Phase 10's persistence.
   - Recommendation: Phase 6 adds session-only highscore calculation (wave reached * multiplier + kills * points). Display on game over screen. Phase 10 persists it via DataService. Use the formula from GameConfig.HIGHSCORE.

## Sources

### Primary (HIGH confidence)
- Existing codebase analysis: EnemyService.luau, WaveService.luau, CombatService.luau, WeaponService.luau, EnemyController.luau, GameConfig.luau -- all read and analyzed in full to determine extension points and patterns
- Phase 3 Research (03-RESEARCH.md) -- data-driven enemy architecture, buffer sync, model pooling, all patterns verified as implemented
- Phase 4 Research (04-RESEARCH.md) -- weapon hit detection patterns, EMP/frost effect fields on EnemyData

### Secondary (MEDIUM confidence)
- [Making Boss Battles Correctly (DevForum)](https://devforum.roblox.com/t/making-boss-battles-correctly/861910) -- Phase-based attack patterns, health-gated transitions, attack array selection
- [Boss Fight System (DevForum)](https://devforum.roblox.com/t/5-attacks-boss-fight-system-control-bosses-from-1-script-easy-customization-free-premade-abilities-and-more/4039013) -- Modular boss attack system design
- [Wave Difficulty Scaling (DevForum)](https://devforum.roblox.com/t/how-do-i-make-my-wave-system-progressively-harder/2796468) -- Composition-based difficulty, weight tables, mathematical scaling formulas
- [Endless Wave Algorithm (DevForum)](https://devforum.roblox.com/t/im-having-trouble-making-a-fair-algorithm-that-figures-out-how-many-enemies-should-spawn-in-an-endless-wave-shooter-game/352769) -- Fair enemy count algorithms for endless modes
- [Endless Mode Design (DevForum)](https://devforum.roblox.com/t/how-would-you-go-about-making-an-endless-mode/2998941) -- Continuous difficulty growth patterns

### Tertiary (LOW confidence)
- Boss visual Part count performance threshold -- no official benchmark for single-model Part count limits; 20-30 Parts is conservative estimate based on community reports
- Exact healing rate balance for boss minions -- requires playtesting; initial values are theory-crafted

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH -- No new dependencies needed. All existing libraries (Signal, Trove, Net, buffer) continue to serve. New code extends established patterns.
- Architecture (enemy type extension): HIGH -- Existing EnemyService pattern is proven for Scout/Hunter. Adding Bomber/ShieldDrone/Sprinter follows the exact same pattern with new tick functions and GameConfig entries.
- Architecture (boss system): HIGH -- Phase state machine pattern established by WaveService. Weak point hit detection reuses ray-sphere pattern. Boss data structure is a clean extension of the data-table approach.
- Architecture (endless scaling): HIGH -- Weight-based composition tables are a standard game design pattern. WaveService already has no wave cap. Extension is purely additive.
- Pitfalls: HIGH -- All identified from direct codebase analysis (Shield Drone aura lifecycle, Bomber detonation atomicity, boss state sync, buffer size limits).
- Balance values: LOW -- All damage, HP, radius, and timing values are initial estimates that require playtesting. Clearly marked in GameConfig as tunable constants.

**Research date:** 2026-02-24
**Valid until:** ~2026-04-24 (60 days -- all patterns are stable; no API changes expected)
