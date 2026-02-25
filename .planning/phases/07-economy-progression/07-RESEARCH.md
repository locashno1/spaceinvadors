# Phase 7: Economy & Progression - Research

**Researched:** 2026-02-25
**Domain:** Server-authoritative game economy, currency systems, physical pickups, shop UI, weapon upgrades
**Confidence:** HIGH

## Summary

Phase 7 implements the full economy loop for Galactic Defenders: players earn Dollars from kills/waves and Stars from physical field pickups, spend them at a Weapon Shop NPC during intermission, and upgrade weapons through 3 tiers of 3 stats. The codebase is already well-prepared for this phase: PlayerTemplate has `dollars`, `stars`, `weapons[].damageUpgrade/fireRateUpgrade/rangeUpgrade` fields; GameConfig has commented-out economy placeholders; HUDController has currency odometer displays ready to receive data; BossService already awards loot via DataService:UpdateData; and WeaponService tracks session kills/dollars for the scoreboard. The phase requires a new `EconomyService` (server), a new `ShopController` (client), modifications to WeaponService/EnemyService/WaveService for kill rewards and Star drops, and GameConfig economy constants.

The core architectural challenge is keeping everything server-authoritative (INFRA-06) while making pickups feel responsive. Star pickups will be physical Parts in workspace that clients can see and collect via Touched events, but the server must validate and award Stars to prevent duplication exploits. The anti-inflation strategy uses escalating weapon/upgrade prices as natural currency sinks combined with bounded per-wave earning rates (finite enemies per wave means finite Dollars per wave).

**Primary recommendation:** Build EconomyService as the sole gateway for all currency mutations (mirroring DataService's pattern), use server-owned Parts for Star pickups with debounced Touched events, and implement the shop as a ProximityPrompt on the existing NPC placeholder that opens a client-side ShopGui during Intermission only.

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- Proximity-Prompt am NPC zum Oeffnen der Shop-UI (E-Taste / Tap)
- Shop nur waehrend der Intermission-Phase nutzbar -- zwingt zu strategischen Entscheidungen zwischen den Wellen
- Auffaelliges Kauf-Feedback: Kauf-Animation, Partikel-Burst, Waffe leuchtet kurz auf, satisfying Sound-Effekt
- Waffen-Preise und aktuelle Spieler-Saldi gut sichtbar in der UI
- Leuchtende Stern-Formen mit Neon-Glow, pulsierend -- passend zum Retro-Neon-Artstyle
- Magnet-Effekt: Stars fliegen zum Spieler wenn er nah genug ist (ca. 10-15 Studs Radius)
- Stars verschwinden nach einer gewissen Zeit (Despawn-Timer) -- erzeugt Dringlichkeit und haelt das Feld performant sauber
- Stars sind first-come-first-serve: jeder Spieler kann sie aufsammeln
- Boss-Kills garantieren 3-5 Star-Drops, normale Aliens 10% Chance
- Einzelne Stats separat upgradebar: Damage, Fire Rate, Range -- jeweils 3 Tiers = 9 Kaeufe pro Waffe
- Eskalierende Preise pro Tier (Tier 1 guenstig, Tier 2 teurer, Tier 3 sehr teuer)
- Sichtbare Veraenderung der Waffe pro Tier (z.B. Glow-Effekt oder Farbwechsel -- Tier 1/2/3 visuell unterscheidbar)
- Vorher/Nachher Stat-Vorschau vor dem Kauf (z.B. "Damage: 25 -> 30")
- Erster zusaetzlicher Waffenkauf nach ca. 3-5 Wellen moeglich -- schnelles erstes Erfolgserlebnis
- Neuer Spieler startet mit nur dem Blaster und 0 Dollars / 0 Stars -- alles muss verdient werden
- Bei Game Over: Spieler behaelt alle Dollars, Stars, gekaufte Waffen und Upgrades permanent
- Permanenter Fortschritt ueber Sessions hinweg (ProfileStore-Persistenz)

### Claude's Discretion
- Shop-UI Layout (Grid vs. Tabs vs. Liste)
- Star-Sammel-Feedback (Sound, Pop-up-Stil, evtl. Kombo-Zaehler)
- Exakte Despawn-Zeit fuer Stars
- Anti-Inflations-Strategie (gedeckelte Einnahmen, Preis-Skalierung, oder Kombination)
- Exakte Waffenpreise und Upgrade-Kosten (passend zu "erste Waffe nach 3-5 Wellen")
- Visuelles Tier-System fuer Waffen (Farbschema, Glow-Intensitaet)

### Deferred Ideas (OUT OF SCOPE)
None -- discussion stayed within phase scope
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|-----------------|
| ECON-01 | Player earns 1 Dollar per alien kill (last-hit credit) | WeaponService already tracks kills per player in `_sessionStats`; add Dollar award in each kill handler block |
| ECON-02 | Boss kills award 10 Dollars to the killing player | BossService._defeatBoss already distributes loot (50 Dollars fixed); adjust to also credit 10 Dollars to last-hit player via kill tracking |
| ECON-03 | Wave completion bonus: 5 Dollars per surviving player | WaveService.OnWaveEnded signal provides the hook; iterate alive players and award in EconomyService |
| ECON-04 | Stars drop from destroyed aliens (10% chance) as glowing collectibles on field | EnemyService:DamageEnemy death handler provides position; spawn Part at death location with 10% roll |
| ECON-05 | Boss aliens guarantee 3-5 Star drops | BossService._defeatBoss provides boss position; spawn 3-5 Star Parts spread around boss location |
| ECON-06 | Stars are first-come-first-serve pickups -- any player can collect them | Server-owned Parts with Touched event; first valid touch claims the Star, server destroys Part |
| ECON-07 | Dollar and Star balances persist across sessions | PlayerTemplate already has `dollars`/`stars` fields; DataService:UpdateData mutations auto-persist via ProfileStore |
| ECON-08 | Weapon Shop NPC sells weapons and upgrades for Dollars | ProximityPrompt on existing NPC placeholder (EnvironmentService ShopZone); client ShopGui; server validates purchases |
| ECON-09 | Economy model with currency sinks to prevent hyperinflation | Escalating upgrade prices (9 tiers per weapon x 7 weapons = 63 total sinks) + bounded per-wave income |
| WEAP-10 | Each weapon upgradeable: damage +20%, fire rate +20%, range +30% -- max 3 tiers each | PlayerTemplate.WeaponEntry already has damageUpgrade/fireRateUpgrade/rangeUpgrade (0-3); WeaponService fire handlers read from GameConfig -- apply multiplier |
| WEAP-11 | Weapon upgrades purchased with Dollars at Weapon Shop | Shop purchase flow: client -> PurchaseUpgrade remote -> EconomyService validates Dollars + tier -> DataService:UpdateData |
</phase_requirements>

## Standard Stack

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| ProfileStore | ^1.0.0 | Player data persistence (Dollars, Stars, weapon upgrades) | Already in use; sole DataStore gateway via DataService |
| Signal | 2.0.3 | Inter-service event communication (OnCurrencyChanged, OnStarCollected) | Already used by all services; consistent pattern |
| Net | 0.2.0 | RemoteEvent access for client-server communication | Already used throughout; RemoteDefinitions registry |
| t | 3.1.1 | Runtime type validation for purchase/shop remotes | Already used by RemoteDefinitions/Validators |
| Trove | 1.8.0 | Cleanup for Star pickup Parts and shop connections | Already used in WaveService per-wave cleanup |

### Supporting
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| TweenService | Roblox built-in | Star magnet movement, purchase feedback glow, shop UI animations | Star pickup magnet, weapon tier visual changes, shop UX |
| ProximityPromptService | Roblox built-in | NPC shop interaction trigger | Shop NPC interaction |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Server-owned Star Parts | Client-predicted pickups | Server Parts are authoritative and prevent duplication; client prediction would need rollback |
| ProximityPrompt on NPC | ClickDetector | ProximityPrompt has better mobile support (tap) and built-in UI prompt; ClickDetector requires custom UI |
| Per-kill Dollar award in WeaponService | Separate kill event signal | Inline in WeaponService is simpler since kill tracking already exists there; signal adds indirection |

**No new Wally dependencies needed.** All required libraries already installed.

## Architecture Patterns

### Recommended Project Structure
```
src/
├── server/Services/
│   ├── EconomyService.luau     # NEW: sole currency mutation gateway
│   ├── WeaponService.luau      # MODIFY: add dollar awards on kills, apply upgrade multipliers
│   ├── EnemyService.luau       # MODIFY: spawn star pickups on enemy death
│   ├── WaveService.luau        # MODIFY: wave completion bonus hook
│   ├── BossService.luau        # MODIFY: spawn star pickups on boss defeat
│   └── DataService.luau        # EXISTING: no changes needed
├── client/Controllers/
│   ├── ShopController.luau     # NEW: shop UI, purchase flow, feedback
│   ├── HUDController.luau      # MODIFY: connect CurrencyUpdate remote
│   └── WeaponController.luau   # MODIFY: upgrade visual tier changes
├── shared/Config/
│   └── GameConfig.luau         # MODIFY: add ECONOMY section with prices/rates
└── shared/Remotes/
    └── RemoteDefinitions.luau  # MODIFY: add economy remotes
```

### Pattern 1: EconomyService as Sole Currency Gateway
**What:** All currency mutations (Dollar awards, Star pickups, weapon purchases, upgrade purchases) flow through EconomyService. No other service directly modifies `data.dollars` or `data.stars`.
**When to use:** Every time currency changes -- kills, wave bonuses, purchases, star pickups.
**Why:** Same pattern as DataService being the sole ProfileStore gateway. Centralizes validation, prevents double-spend, enables easy audit logging.
**Example:**
```luau
-- EconomyService (server-side)
function EconomyService:AwardDollars(player: Player, amount: number, source: string)
    DataService:UpdateData(player, function(data)
        data.dollars += amount
        data.stats.totalDollarsEarned += amount
    end)
    -- Notify client HUD
    RemoteService:FireClient("CurrencyUpdate", player, "dollars", amount)
end

function EconomyService:SpendDollars(player: Player, amount: number): boolean
    local data = DataService:GetData(player)
    if not data or data.dollars < amount then
        return false
    end
    DataService:UpdateData(player, function(d)
        d.dollars -= amount
    end)
    RemoteService:FireClient("CurrencyUpdate", player, "dollars", -amount)
    return true
end
```

### Pattern 2: Server-Owned Physical Star Pickups
**What:** When an enemy dies (10% roll) or boss is defeated, the server creates a Part in workspace. The Part has a Touched event that awards Stars to the first player who touches it. Parts despawn after a timer.
**When to use:** Star field drops from enemies and bosses.
**Why:** Physical pickups are first-come-first-serve (ECON-06), server-authoritative (INFRA-06), and create field tension.
**Example:**
```luau
-- EconomyService (server-side)
function EconomyService:SpawnStarPickup(position: Vector3, value: number)
    local star = Instance.new("Part")
    star.Name = "StarPickup"
    star.Shape = Enum.PartType.Ball
    star.Size = Vector3.new(2, 2, 2)
    star.Position = position + Vector3.new(0, 3, 0) -- Float above ground
    star.Anchored = true
    star.CanCollide = false
    star.Material = Enum.Material.Neon
    star.Color = Color3.fromRGB(0, 220, 255) -- Cyan neon
    star.Parent = workspace

    local claimed = false
    local touchConn: RBXScriptConnection

    touchConn = star.Touched:Connect(function(hitPart: BasePart)
        if claimed then return end
        local player = Players:GetPlayerFromCharacter(hitPart.Parent)
        if not player then return end
        claimed = true
        self:AwardStars(player, value, "FieldPickup")
        star:Destroy()
    end)

    -- Despawn timer
    task.delay(STAR_DESPAWN_TIME, function()
        if not claimed and star.Parent then
            star:Destroy()
        end
    end)
end
```

### Pattern 3: ProximityPrompt Shop Interaction
**What:** Attach ProximityPrompt to the existing NPC placeholder in ShopZone. Triggered event fires a remote that opens ShopGui on client, but only during Intermission state.
**When to use:** Shop access.
**Why:** ProximityPrompt handles mobile (tap), PC (E key), and gamepad natively. Intermission-only gating is server-enforced.
**Example:**
```luau
-- Server: Add ProximityPrompt to NPC
local npc = workspace.Map.ShopZone:FindFirstChild("NPCPlaceholder")
local prompt = Instance.new("ProximityPrompt")
prompt.ObjectText = "Weapon Shop"
prompt.ActionText = "Browse"
prompt.MaxActivationDistance = 10
prompt.HoldDuration = 0
prompt.Parent = npc

prompt.Triggered:Connect(function(player: Player)
    -- Only allow during Intermission
    if WaveService:GetState() ~= "Intermission" and WaveService:GetState() ~= "Idle" then
        return
    end
    RemoteService:FireClient("OpenShop", player, self:_getShopData(player))
end)
```

### Pattern 4: Upgrade Multiplier Application in Weapon Stats
**What:** When WeaponService resolves weapon stats for fire handling, it reads the player's upgrade tiers from DataService and applies multipliers to base stats.
**When to use:** Every weapon fire, reload, and stat display.
**Why:** Keeps GameConfig as base stats while upgrades are per-player modifiers.
**Example:**
```luau
-- WeaponService helper
function WeaponService:_getEffectiveStats(player: Player, weaponId: string): any
    local baseStats = GameConfig.WEAPONS[weaponId]
    if not baseStats then return nil end

    local data = DataService:GetData(player)
    if not data then return baseStats end

    -- Find weapon entry in player data
    local entry = nil
    for _, w in data.weapons do
        if w.weaponId == weaponId then
            entry = w
            break
        end
    end
    if not entry then return baseStats end

    -- Apply upgrade multipliers
    local UPGRADES = GameConfig.ECONOMY.UPGRADE_MULTIPLIERS
    local effective = table.clone(baseStats)
    effective.damage = baseStats.damage * (1 + entry.damageUpgrade * UPGRADES.DAMAGE_PER_TIER)
    effective.fireRate = baseStats.fireRate * (1 - entry.fireRateUpgrade * UPGRADES.FIRE_RATE_PER_TIER)
    effective.range = baseStats.range * (1 + entry.rangeUpgrade * UPGRADES.RANGE_PER_TIER)

    return effective
end
```

### Anti-Patterns to Avoid
- **Client-trusted currency mutations:** NEVER let the client tell the server how many Dollars/Stars to award. Server calculates all amounts.
- **Direct DataService mutations outside EconomyService:** All Dollar/Star changes MUST go through EconomyService for consistency.
- **Unvalidated purchases:** ALWAYS check: (1) player has enough currency, (2) weapon exists, (3) player owns the weapon (for upgrades), (4) tier is not already maxed, (5) game is in Intermission state.
- **Star pickups without debounce:** Touched fires multiple times. The `claimed` boolean pattern prevents double-award.
- **Floating point currency:** Always use integer Dollars and Stars. Never use decimals for currency values.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| NPC interaction prompt | Custom ClickDetector + BillboardGui | ProximityPrompt (Roblox built-in) | Built-in mobile/gamepad support, customizable UI, MaxActivationDistance, no custom trigger code |
| Physical pickup magnet attraction | Custom Heartbeat loop moving Parts | Anchored Part with proximity check in Touched + TweenService to fly toward player | Simpler, fewer moving parts, server can just detect touch within magnet radius |
| Currency display formatting | Custom number formatter | String.format with math.floor | Integer currencies don't need complex formatting |
| Session-safe purchases | Manual lock/unlock | DataService:UpdateData callback pattern | Already provides atomic read-modify-write; no race conditions within single server |

**Key insight:** The codebase already has all the infrastructure needed. ProfileStore handles persistence, DataService:UpdateData provides atomic mutations, RemoteService provides validated communication, and the existing Service/Controller pattern provides clear separation of concerns. The economy layer is mostly wiring existing systems together with a new EconomyService coordinator.

## Common Pitfalls

### Pitfall 1: Double-Spend Race Condition
**What goes wrong:** Player sends two purchase requests rapidly. Both read sufficient balance, both deduct, player gets two items for the price of one.
**Why it happens:** Roblox RemoteEvents can arrive near-simultaneously; if purchase logic reads balance, then deducts in separate steps, a TOCTOU (time-of-check-time-of-use) race occurs.
**How to avoid:** Use DataService:UpdateData with an atomic callback pattern. Check balance AND deduct within the same callback. Add a per-player purchase cooldown (0.5s via RemoteDefinitions cooldown).
**Warning signs:** Players accumulating weapons faster than currency allows.

### Pitfall 2: Star Pickup Duplication
**What goes wrong:** Two players touch a Star Part simultaneously. Touched fires for both, both get Stars.
**Why it happens:** Touched event fires per-contact, not per-Part. Multiple characters can touch a Part on the same physics step.
**How to avoid:** Use a `claimed` boolean flag. First touch sets `claimed = true` before awaiting anything. All subsequent touches early-return. Then award Stars and destroy Part.
**Warning signs:** Star balance growing faster than drop rates predict.

### Pitfall 3: Star Parts Accumulating and Causing Lag
**What goes wrong:** At high waves with many enemies dying, hundreds of Star Parts accumulate in workspace. Performance degrades.
**Why it happens:** 10% drop chance * 30+ enemies per wave = 3+ Stars per wave. Over many waves without collection, Parts pile up.
**How to avoid:** Implement despawn timer (30-45 seconds). Use Trove or simple task.delay for cleanup. Cap max active Star Parts (e.g., 50). Use small simple Parts (ball, no mesh) for minimal render cost.
**Warning signs:** FPS drops in late waves, workspace.StarPickup count growing unbounded.

### Pitfall 4: Upgrade Stats Not Applied During Combat
**What goes wrong:** Player buys a damage upgrade but their weapon still deals base damage because WeaponService reads stats directly from GameConfig.WEAPONS without applying upgrades.
**Why it happens:** WeaponService currently uses `GameConfig.WEAPONS[weaponId]` directly in all 5 hit handlers and in reload logic. No upgrade multiplier is applied.
**How to avoid:** Create `_getEffectiveStats(player, weaponId)` helper that reads player's upgrade tiers and returns modified stats. Replace all direct GameConfig.WEAPONS reads in fire/reload handlers with this helper.
**Warning signs:** Players report "upgrades don't work" -- damage numbers unchanged after purchase.

### Pitfall 5: Shop Available During Combat
**What goes wrong:** Player walks to shop NPC during active wave and buys weapons/upgrades mid-combat.
**Why it happens:** ProximityPrompt is always visible and triggerable unless explicitly disabled.
**How to avoid:** In the Triggered handler, check `WaveService:GetState() == "Intermission" or "Idle"`. Additionally, toggle `prompt.Enabled` based on game state changes via GameStateUpdate.
**Warning signs:** Players buying upgrades during boss fights.

### Pitfall 6: Currency Desync Between Server and Client HUD
**What goes wrong:** Player's HUD shows wrong Dollar/Star count because not all currency changes fire CurrencyUpdate remote.
**Why it happens:** Multiple code paths award currency (kills, wave bonus, star pickups, boss loot) but one or more forgets to fire the remote.
**How to avoid:** Route ALL currency mutations through EconomyService:AwardDollars / AwardStars / SpendDollars / SpendStars. Each method fires CurrencyUpdate. No other code directly modifies data.dollars/data.stars.
**Warning signs:** HUD counter not updating, or jumping unexpectedly when data syncs.

### Pitfall 7: BossService Loot Bypass
**What goes wrong:** BossService._defeatBoss already directly modifies data.dollars and data.stars via DataService:UpdateData. This bypasses EconomyService, so HUD does not update and stats are not tracked.
**Why it happens:** BossService was implemented in Phase 6 before EconomyService existed.
**How to avoid:** Refactor BossService._defeatBoss to call EconomyService:AwardDollars / AwardStars instead of direct DataService:UpdateData for currency.
**Warning signs:** Boss kill awards not showing in HUD, totalDollarsEarned stat not incrementing on boss kills.

## Code Examples

### Economy Constants for GameConfig
```luau
GameConfig.ECONOMY = {
    -- Dollar earnings
    DOLLARS_PER_KILL = 1,         -- 1 Dollar per alien kill
    DOLLARS_PER_BOSS_KILL = 10,   -- 10 Dollars to killing player
    WAVE_BONUS_PER_SURVIVOR = 5,  -- 5 Dollars per alive player on wave end

    -- Star drops
    STAR_DROP_CHANCE = 0.10,      -- 10% chance per alien death
    STAR_DROP_VALUE = 1,          -- 1 Star per pickup
    BOSS_STAR_DROP_MIN = 3,       -- Minimum Stars from boss
    BOSS_STAR_DROP_MAX = 5,       -- Maximum Stars from boss

    -- Star pickup behavior
    STAR_DESPAWN_TIME = 35,       -- Seconds before uncollected Stars vanish
    STAR_MAGNET_RADIUS = 12,      -- Studs: Stars fly to player within this range
    STAR_MAGNET_SPEED = 40,       -- Studs/sec movement toward player
    MAX_ACTIVE_STARS = 50,        -- Cap to prevent performance issues

    -- Weapon prices (Dollars) -- aligns with "first weapon at wave 3-5"
    WEAPON_PRICES = {
        LaserPistol = 0,          -- Free starter
        PlasmaRifle = 25,
        FrostRay = 40,
        GatlingLaser = 50,
        EMPBlaster = 60,
        RocketLauncher = 75,
        Railgun = 100,
    },

    -- Upgrade costs per tier (Dollars) -- escalating
    UPGRADE_COSTS = {
        TIER_1 = 30,   -- Affordable early
        TIER_2 = 80,   -- Mid-game investment
        TIER_3 = 200,  -- Late-game commitment
    },

    -- Upgrade multipliers per tier
    UPGRADE_MULTIPLIERS = {
        DAMAGE_PER_TIER = 0.20,      -- +20% per tier
        FIRE_RATE_PER_TIER = 0.20,   -- -20% fire rate (faster) per tier
        RANGE_PER_TIER = 0.30,       -- +30% per tier
    },
}
```

### Economy Earning Rate Analysis
```
Solo player earnings per wave (assuming all enemies killed, no Stars):
  Wave 1:  4 kills * $1 + $5 bonus =  $9   (cumul:  $9)
  Wave 2:  6 kills * $1 + $5 bonus = $11   (cumul: $20)
  Wave 3:  8 kills * $1 + $5 bonus = $13   (cumul: $33)  <- can buy PlasmaRifle ($25)
  Wave 4: 10 kills * $1 + $5 bonus = $15   (cumul: $48)  <- can buy FrostRay ($40)
  Wave 5: 12 kills * $1 + $5 bonus = $17   (cumul: $65)  <- can buy GatlingLaser ($50)
  Wave 10: 22 kills * $1 + $5 + boss $50 = $77 (cumul: ~$200) <- Tier 1 upgrades affordable

First weapon purchase at wave 3 = 3 waves. Matches user constraint "3-5 waves".

Upgrade sink depth per weapon: $30 + $80 + $200 = $310 per stat * 3 stats = $930 per weapon.
Full maxout for all 7 weapons: $930 * 7 = $6,510 + weapon costs $350 = $6,860 total.
At ~$15/wave average income, that is ~457 waves of content. Hyperinflation impossible.

Star earning rate: ~10% of kills = ~1-3 Stars per wave from drops + boss Stars.
Stars are reserved for Phase 9 (Robux shop) and v2 (pet eggs). No Star sinks in Phase 7.
```

### Remote Definitions for Economy
```luau
-- Phase 7: Economy Remotes
Remotes.CurrencyUpdate = {
    name = "CurrencyUpdate",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

Remotes.OpenShop = {
    name = "OpenShop",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

Remotes.PurchaseWeapon = {
    name = "PurchaseWeapon",
    type = "Event",
    direction = "ClientToServer",
    validate = t.tuple(Validators.isWeaponId),
    cooldown = 0.5,
}

Remotes.PurchaseUpgrade = {
    name = "PurchaseUpgrade",
    type = "Event",
    direction = "ClientToServer",
    validate = t.tuple(Validators.isWeaponId, t.string), -- weaponId, statName
    cooldown = 0.5,
}

Remotes.PurchaseResult = {
    name = "PurchaseResult",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

Remotes.StarCollected = {
    name = "StarCollected",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}
```

### Star Pickup Visual (Pulsing Neon Ball)
```luau
-- Server creates the Part; client sees neon glow automatically
local star = Instance.new("Part")
star.Name = "StarPickup"
star.Shape = Enum.PartType.Ball
star.Size = Vector3.new(1.5, 1.5, 1.5)
star.Position = deathPosition + Vector3.new(
    (math.random() - 0.5) * 6,  -- Scatter within 3 studs
    2,                            -- Float above ground
    (math.random() - 0.5) * 6
)
star.Anchored = true
star.CanCollide = false
star.Material = Enum.Material.Neon
star.Color = Color3.fromRGB(0, 220, 255)  -- Cyan neon matching art style
star.CastShadow = false

-- PointLight for glow effect
local light = Instance.new("PointLight")
light.Color = Color3.fromRGB(0, 220, 255)
light.Brightness = 1.2
light.Range = 8
light.Shadows = false
light.Parent = star

star.Parent = workspace
```

### Shop Purchase Validation (Server)
```luau
function EconomyService:HandlePurchaseWeapon(player: Player, weaponId: string)
    -- 1. Validate game state
    if WaveService:GetState() ~= "Intermission" and WaveService:GetState() ~= "Idle" then
        return
    end

    -- 2. Validate weapon exists
    local price = GameConfig.ECONOMY.WEAPON_PRICES[weaponId]
    if not price or price == 0 then return end  -- Free weapons can't be "bought"

    -- 3. Validate player doesn't already own it
    local data = DataService:GetData(player)
    if not data then return end

    for _, w in data.weapons do
        if w.weaponId == weaponId then
            return -- Already owned
        end
    end

    -- 4. Validate sufficient funds and deduct atomically
    if not self:SpendDollars(player, price) then
        return -- Insufficient funds
    end

    -- 5. Add weapon to inventory
    DataService:UpdateData(player, function(d)
        table.insert(d.weapons, {
            weaponId = weaponId,
            upgradeTier = 0,
            damageUpgrade = 0,
            fireRateUpgrade = 0,
            rangeUpgrade = 0,
            skin = nil,
            attachments = {},
        })
    end)

    -- 6. Notify client of success
    RemoteService:FireClient("PurchaseResult", player, "weapon", weaponId, true)
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| DataStoreService raw | ProfileStore with session locking | 2023+ | Already using ProfileStore; economy builds on it |
| Client-trusted purchases | Server-authoritative economy | Standard practice | All purchase validation server-side |
| ClickDetector for NPC | ProximityPrompt | 2021+ (ProximityPrompt added) | Better mobile/gamepad support, built-in UI |
| Humanoid-based pickup collision | Part.Touched with debounce | Standard pattern | Simple, reliable, performant |

**Deprecated/outdated:**
- `ClickDetector` for shop interaction: ProximityPrompt is the modern replacement with superior mobile/gamepad support.
- `MarketplaceService:PlayerOwnsAsset` for purchases: This is for Roblox catalog items. In-game currency purchases use server-side data validation only.

## Open Questions

1. **Star Magnet Implementation: Client vs. Server Movement**
   - What we know: Stars should fly to the player when within 10-15 studs. Server owns the Parts (Anchored=true).
   - What's unclear: Should the magnet movement be server-side (TweenService on server moves Part, all clients see it) or client-predicted (client visually moves, server Touched still validates)?
   - Recommendation: Use server-side TweenService for magnet. Since Stars are Anchored Parts, the server can tween them toward the nearest player's position. When the tween brings the Star within touch range, the Touched event fires. This keeps it fully authoritative. Performance is acceptable with MAX_ACTIVE_STARS=50 cap.

2. **Weapon Tier Visual Changes: Server or Client?**
   - What we know: Each upgrade tier should change weapon appearance (glow intensity, color).
   - What's unclear: Whether WeaponService._createWeaponModel reads upgrade tiers or if visual changes are client-only.
   - Recommendation: WeaponService._createWeaponModel already runs server-side and creates the visual model. Modify it to accept tier data and adjust Neon accent brightness/color per tier. This way all players see upgraded weapon visuals (replicated via Model parenting). Tier 1 = base color brighter, Tier 2 = color shift, Tier 3 = max glow + secondary accent.

3. **Shop UI Complexity**
   - What we know: Need weapon purchase + per-stat upgrades with stat preview.
   - What's unclear: Exact layout (Grid vs. Tabs).
   - Recommendation: Use a **tabbed layout**: "WEAPONS" tab (grid of 7 weapons with prices and owned status) and "UPGRADES" tab (selected weapon with 3 stat upgrade buttons showing current tier, cost, and before/after preview). This separates the two purchase flows cleanly and keeps each screen uncluttered.

## Sources

### Primary (HIGH confidence)
- Existing codebase analysis: PlayerTemplate.luau, GameConfig.luau, DataService.luau, WeaponService.luau, WaveService.luau, EnemyService.luau, BossService.luau, CombatService.luau, HUDController.luau, RemoteDefinitions.luau, Validators.luau, EnvironmentService.luau
- Roblox ProximityPrompt API: Standard Roblox API, well-documented and stable

### Secondary (MEDIUM confidence)
- [Roblox Economy Balance Guide](https://create.roblox.com/docs/production/game-design/balance-virtual-economies) - Official Roblox documentation on virtual economy design
- [Roblox Developer Forum: Currency Balancing](https://devforum.roblox.com/t/currency-balancing-game-economy/1902321) - Community patterns for currency sinks
- [Roblox Developer Forum: Magnetizing Collectables](https://devforum.roblox.com/t/magnetizing-a-collectable-towards-the-player/1340671) - Magnet pickup patterns

### Tertiary (LOW confidence)
- Economy earning rate analysis: Based on manually calculated kill rates from GameConfig.WAVE constants. Actual rates may vary with player skill and multi-player scaling (Phase 8).

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - All libraries already in use; no new dependencies needed
- Architecture: HIGH - Follows established Service/Controller patterns in the codebase; EconomyService mirrors DataService gateway pattern
- Economy math: HIGH - Calculations derived from actual GameConfig constants (INITIAL_ENEMY_COUNT=4, INCREMENT=2)
- Pitfalls: HIGH - Identified from real code analysis (BossService direct mutation, WeaponService stat reads, Touched event behavior)
- Star pickup implementation: MEDIUM - Physical Parts pattern is standard but magnet behavior needs testing for feel

**Research date:** 2026-02-25
**Valid until:** 2026-03-25 (stable domain, no fast-moving dependencies)
