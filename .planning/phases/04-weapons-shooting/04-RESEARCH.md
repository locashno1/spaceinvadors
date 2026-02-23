# Phase 4: Weapons & Shooting - Research

**Researched:** 2026-02-23
**Domain:** Multi-weapon combat system (7 weapons), server-authoritative hit detection, weapon switching/loadout, special effects (AoE, penetration, slow, EMP), magazine/reload mechanics, weapon visual models, recoil feedback
**Confidence:** HIGH

## Summary

Phase 4 replaces the temporary single-laser weapon from Phase 3 with a full 7-weapon system. Each weapon has unique stats (damage, fire rate, range, magazine size, reload time) and a distinct special effect (AoE explosion, penetration, slow, shield disable). The architecture extends the existing server-authoritative CombatService by routing all fire requests through a WeaponService that resolves the player's equipped weapon, validates fire rate and ammo state, and dispatches to weapon-type-specific hit detection logic. The client-side CombatController is extended with a WeaponController that handles hybrid fire modes (hold-to-fire for fast weapons, click-per-shot for slow weapons), manages client-predicted ammo/reload state, renders weapon-specific projectile visuals, and drives 3D weapon model attachment/switching.

The existing codebase provides strong foundations. CombatService already has the `_handleFireWeapon` pattern with ray-sphere intersection against data-only enemies. The `FireWeapon` remote is already defined and validated. GameConfig has a commented `WEAPONS` placeholder ready for real weapon stats. PlayerTemplate already defines `WeaponEntry`, `weapons` array, and `equippedWeaponId` in the data schema. DataService provides `GetData`/`UpdateData` for reading weapon ownership. RemoteDefinitions has placeholder entries for `EquipWeapon`. The key challenge is extending the single-weapon fire handler into a multi-weapon system with weapon-specific hit detection (raycasting for most, sphere intersection for AoE, multi-hit raycasting for penetration, area disable for EMP).

Critical technical decisions: (1) Weapon models are Part-based Models attached to the character's RightHand via Motor6D, visible to all players through server-side parenting. (2) Magazine ammo state is tracked server-side per player per weapon to prevent ammo exploits, with client maintaining a predicted copy for responsive HUD. (3) The `FireWeapon` remote is extended to include a weapon slot index so the server knows which weapon the player claims to be firing, then validates against their actual equipped weapon. (4) AoE for Rocket Launcher uses pure distance checks against the data-table enemy positions (no `GetPartBoundsInRadius` needed since enemies have no server Parts). (5) Railgun penetration iterates all enemies along the ray and hits up to 3 with damage decay.

**Primary recommendation:** Create a new WeaponService (server) and WeaponController (client). WeaponService owns weapon stats lookup, fire validation, weapon-specific hit detection dispatch, magazine/reload state, and loadout management. WeaponController owns fire input (hybrid auto/semi), client ammo prediction, reload input, weapon switching input (1-2-3 keys, scroll), projectile visuals, weapon model attachment, muzzle flash, and recoil camera offset. Refactor CombatService's `_handleFireWeapon` to delegate to WeaponService. Update GameConfig with full weapon stat tables. Update RemoteDefinitions with weapon-specific remotes. Update Validators with correct weapon IDs.

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- **Fire mode: Hybrid** -- Fast weapons (Gatling Laser, Frost Ray, Plasma Rifle) fire on hold (auto-fire). Slow weapons (Railgun, Rocket Launcher) require individual clicks per shot.
- **Recoil: Moderate and weapon-dependent** -- Laser Pistol = minimal kick, Gatling = slight wobble, Rocket/Railgun = noticeable kick. Each weapon should feel distinct through recoil.
- **Ammo: Magazine + Reload** -- Each weapon has a magazine size and reload time. Tactical depth: reloading at the wrong moment = danger. No infinite ammo.
- **Sound: Unique per weapon, no hit markers** -- Each weapon has its own firing sound. Hits are indicated visually only (no audio "pling" on hit). Sounds fit the retro-neon aesthetic.
- **Rocket Launcher AoE: Claude's Discretion** -- Claude balances explosion radius, visual effect size, and damage falloff appropriate to 80 damage base and weapon price.
- **Frost Ray Slow: Stackable** -- Each hit adds 15% slow, stacking up to 75% max. Rewards continuous fire on a single target. Slow effect decays over time when not refreshed.
- **Railgun Penetration: Max 3 enemies, damage decay** -- Penetrates up to 3 enemies in a line: 100% -> 70% -> 40% damage. Rewards good positioning and line-of-sight alignment.
- **EMP Blaster: Field Effect** -- On hit, emits a small EMP pulse (~8 studs radius) that disables shields of ALL enemies in the pulse area. Low direct damage. Primary purpose is anti-shield utility for team support.
- **Loadout: 3 slots** -- Player selects 3 weapons from their purchased arsenal. Strategic loadout decisions required.
- **Loadout changes: Intermission only** -- Weapons can only be swapped between waves in the spawn/shop area. Forces forward planning.
- **Switching input: Number keys 1-2-3** -- Keys 1, 2, 3 for slots. Scroll wheel to cycle. Mobile: 3 weapon buttons on screen.
- **Switch speed: Instant** -- No weapon switch animation or delay. Maximum arcade responsiveness.
- **Starter loadout:** Player starts with Laser Pistol in slot 1. Slots 2 and 3 are empty until more weapons are purchased.
- **Weapon colors: Subtle neon accents** -- Main weapon body similar across weapons (dark metallic). Unique identification through neon glow strips/accents in different colors per weapon. Not full-body color coding.
- **Projectiles: Unique per weapon** -- Each weapon fires a visually distinct projectile: Pistol = thin laser beam, Plasma = glowing orb, Gatling = rapid short bursts, Rocket = flying rocket with trail, Railgun = thick lightning beam, EMP = pulse ring, Frost = ice crystal beam.
- **3D weapon models: Visible in hand** -- Each weapon is a visible Part-based model held by the character. Other players can see what weapon someone is carrying.
- **Reload effect: Energy cell swap** -- Visible energy cell ejection and insertion with glow effect during reload. Immersive but fits arcade pace.

### Claude's Discretion
- Exact magazine sizes and reload times per weapon
- Rocket Launcher explosion radius and visual effect
- Frost slow decay rate when not refreshed
- EMP pulse exact radius and disable duration
- Exact weapon model dimensions and proportions
- Neon accent color assignments per weapon
- Muzzle flash effects
- Mobile touch button sizing and placement

### Deferred Ideas (OUT OF SCOPE)
- Weapon upgrades (damage +20%, fire rate +20%, range +30%) -- Phase 7 (Economy & Progression)
- Weapon Shop NPC purchases -- Phase 7 (Economy & Progression)
- Weapon-specific HUD elements (ammo display, cooldown) -- Phase 5 (HUD & Player Interface)
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|-----------------|
| WEAP-01 | Laser Pistol -- free starter weapon, 10 damage, medium fire rate | WeaponService stat table; already in PlayerTemplate DEFAULT_DATA; matches Phase 3 TEMP_WEAPON stats |
| WEAP-02 | Plasma Rifle -- 25$, 20 damage, medium fire rate, higher damage | WeaponService stat table; semi-auto fire mode; glowing orb projectile visual |
| WEAP-03 | Gatling Laser -- 50$, 8 damage, very high fire rate, rapid fire | WeaponService stat table; auto-fire (hold) mode; rapid short burst visuals; slight wobble recoil |
| WEAP-04 | Rocket Launcher -- 75$, 80 damage, slow fire rate, AoE explosion | WeaponService stat table with AoE radius; distance-check all enemies within radius of impact point; explosion visual; noticeable kick recoil |
| WEAP-05 | Railgun -- 100$, 150 damage, very slow fire rate, penetrates multiple enemies | WeaponService stat table; multi-hit ray-sphere iteration (up to 3 enemies, 100%/70%/40% decay); thick beam visual; noticeable kick recoil |
| WEAP-06 | EMP Blaster -- 60$, 5 damage, medium fire rate, disables shields | WeaponService stat table; on-hit area pulse disabling shields within 8-stud radius; pulse ring visual; shield disable state on EnemyService |
| WEAP-07 | Frost Ray -- 40$, 12 damage, high fire rate, slows enemies | WeaponService stat table; stackable 15% slow up to 75% max with decay; auto-fire mode; ice crystal beam visual |
| WEAP-08 | Player aims and shoots manually in 3D with equipped weapon | CombatController fire input (already built), extended with WeaponController for weapon-specific fire modes and visuals |
| WEAP-09 | Hit detection via server-authoritative raycasting (client sends aim direction, server validates) | Existing ray-sphere intersection pattern in CombatService extended per weapon type; server validates equipped weapon and fire rate |
</phase_requirements>

## Standard Stack

### Core (Phase 4 specific -- no new Wally packages needed)

| Library | Already Installed | Purpose in Phase 4 | Why |
|---------|-------------------|---------------------|-----|
| Signal | Yes (sleitnick/signal@2.0.3) | Weapon events (OnWeaponFired, OnReloadStart, OnReloadComplete, OnWeaponSwitched) | Inter-module communication without coupling |
| Net | Yes (sleitnick/net@0.2.0) | Remote creation/connection for weapon remotes (FireWeapon, EquipWeapon, SwitchSlot, ReloadWeapon) | Already used by RemoteService |
| t | Yes (osyrisrblx/t@3.1.1) | Validation for weapon remotes (weapon ID, slot index, aim direction) | Already used by RemoteService |
| Trove | Yes (sleitnick/trove@1.8.0) | Cleanup per-weapon visual connections, per-reload timer cleanup | Prevents leaks on weapon switch/reload cancel |

### Roblox Built-in APIs Used Heavily

| API | Purpose | Key Methods |
|-----|---------|-------------|
| Motor6D | Attach weapon models to character RightHand | `new("Motor6D")`, `.Part0`, `.Part1`, `.C0`, `.C1` |
| TweenService | Muzzle flash fade, reload glow effect, recoil recovery, projectile travel | `:Create()` |
| Debris | Auto-cleanup for projectile visuals, muzzle flash Parts, explosion effects | `:AddItem()` |
| UserInputService | Hybrid fire input (InputBegan/InputEnded for hold-to-fire), number key detection, scroll wheel | `.InputBegan`, `.InputEnded` |
| RunService | Client-side fire loop for auto weapons, recoil recovery interpolation | `.RenderStepped:Connect()` |
| workspace | Server-side Raycast for wall/geometry hits combined with ray-sphere for data-only enemies | `:Raycast()` |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Motor6D for weapon attachment | WeldConstraint | Motor6D allows C0/C1 offset for grip positioning and is animatable. WeldConstraint is simpler but rigid. Motor6D is standard for held items. |
| Part-based weapon models | Tool instance | Tools have built-in equip/unequip but add unwanted UI (backpack), have grip offset quirks, and conflict with the custom loadout system. Part-based models with Motor6D give full control. |
| Server-side ammo tracking | Client-only ammo | Client-only is exploitable (infinite ammo). Server tracking with client prediction gives both security and responsiveness. |
| Camera CFrame multiplication for recoil | CameraShaker library | CameraShaker (sleitnick/RbxCameraShaker) adds a dependency. Simple `CFrame.Angles` multiplication with Lerp recovery is sufficient for arcade-style recoil. No new package needed. |
| Distance-check AoE (data-table enemies) | GetPartBoundsInRadius | Enemies have NO server-side Parts -- `GetPartBoundsInRadius` cannot find them. Must iterate enemy data table and check distance from explosion center. |

## Architecture Patterns

### Recommended Module Structure

```
src/
  server/
    Services/
      CombatService.luau        # (modify) Delegate _handleFireWeapon to WeaponService
      WeaponService.luau         # NEW: weapon stats, fire validation, hit dispatch, ammo, loadout
      EnemyService.luau          # (modify) Add slow effect field, shield disable state
  client/
    Controllers/
      CombatController.luau      # (modify) Delegate fire input to WeaponController
      WeaponController.luau      # NEW: fire modes, ammo prediction, visuals, models, recoil
  shared/
    Config/
      GameConfig.luau            # (modify) Add WEAPONS table with all 7 weapon stats
    Remotes/
      RemoteDefinitions.luau     # (modify) Activate weapon remotes
    Validation/
      Validators.luau            # (modify) Update weapon ID validator to match real weapon names
    Data/
      PlayerTemplate.luau        # (no change needed -- schema already supports weapons)
```

### Pattern 1: Server-Authoritative Weapon Fire Dispatch

**What:** When the server receives a FireWeapon request, it looks up the player's currently equipped weapon from their loadout state, validates ammo availability, enforces the weapon-specific fire rate, then dispatches to a weapon-type-specific hit detection function. This replaces the single-weapon `_handleFireWeapon` in CombatService.

**When to use:** Every weapon fire event.

**Why:** Different weapons have fundamentally different hit detection: Laser/Plasma/Gatling use single-target ray-sphere, Railgun uses multi-target ray-sphere with penetration, Rocket uses point-of-impact + AoE radius, EMP uses point-of-impact + area pulse, Frost uses single-target with slow effect application.

**Example:**
```luau
-- WeaponService: fire dispatch pattern
function WeaponService:HandleFire(player: Player, aimDirection: Vector3)
    local playerState = self._playerStates[player.UserId]
    if not playerState then return end

    local weaponId = playerState.equippedWeapon
    local stats = GameConfig.WEAPONS[weaponId]
    if not stats then return end

    -- Validate fire rate
    local now = os.clock()
    if (now - playerState.lastFireTime) < stats.fireRate then return end
    playerState.lastFireTime = now

    -- Validate ammo
    if playerState.currentAmmo <= 0 then return end
    playerState.currentAmmo -= 1

    -- Get origin
    local character = player.Character
    local rootPart = character and character:FindFirstChild("HumanoidRootPart")
    if not rootPart then return end
    local origin = rootPart.Position

    -- Dispatch to weapon-specific handler
    local handler = self._weaponHandlers[stats.hitType]
    if handler then
        handler(self, player, origin, aimDirection.Unit, stats)
    end

    -- Notify clients for visual
    RemoteService:FireAllClients("WeaponFired", player, weaponId, origin, aimDirection)
end
```

### Pattern 2: Hybrid Fire Mode (Client)

**What:** The client tracks whether the mouse/touch is held down. For auto-fire weapons (Gatling, Frost Ray, Plasma Rifle), a RenderStepped loop fires at the weapon's fire rate while input is held. For semi-auto weapons (Railgun, Rocket), only one shot fires per InputBegan. The fire mode is determined by the weapon's `fireMode` stat ("auto" or "semi").

**When to use:** All client fire input handling.

**Why:** User decision locks hybrid fire modes. Fast weapons must fire on hold. Slow weapons must require individual clicks.

**Example:**
```luau
-- WeaponController: hybrid fire input
local isFireHeld = false

UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        isFireHeld = true
        self:_tryFire() -- Always fire once immediately on press
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        isFireHeld = false
    end
end)

-- Auto-fire loop on RenderStepped (only fires for "auto" weapons)
RunService.RenderStepped:Connect(function(dt)
    if isFireHeld and self:_getCurrentFireMode() == "auto" then
        self:_tryFire()
    end
    self:_updateRecoilRecovery(dt)
end)
```

### Pattern 3: Weapon Model Attachment via Motor6D

**What:** Each weapon is a Part-based Model created server-side and parented to the character. A Motor6D connects the weapon's Handle part to the character's RightHand. The C0/C1 offsets position the weapon correctly in the character's grip. On weapon switch, the old model is destroyed and the new model is attached. Because the model is server-parented, all clients see the weapon via automatic replication.

**When to use:** Weapon equip and switch.

**Why:** Server-side parenting means all players automatically see each other's weapons without extra remotes. Motor6D integrates with Roblox's animation system (the weapon follows hand movement during walk/idle animations). No Tool instance overhead or unwanted backpack UI.

**Example:**
```luau
-- WeaponService: attach weapon model to character
function WeaponService:_attachWeaponModel(player: Player, weaponId: string)
    local character = player.Character
    if not character then return end

    local rightHand = character:FindFirstChild("RightHand")
    if not rightHand then return end

    -- Remove existing weapon model
    local existing = character:FindFirstChild("WeaponModel")
    if existing then existing:Destroy() end

    -- Create weapon model from template
    local model = self:_createWeaponModel(weaponId)
    model.Name = "WeaponModel"
    model.Parent = character

    -- Create Motor6D to attach handle to right hand
    local motor = Instance.new("Motor6D")
    motor.Name = "WeaponGrip"
    motor.Part0 = rightHand
    motor.Part1 = model.PrimaryPart -- Handle part
    motor.C0 = GameConfig.WEAPONS[weaponId].gripOffset or CFrame.new(0, -0.5, -0.3)
    motor.Parent = rightHand
end
```

### Pattern 4: Server-Side Ammo with Client Prediction

**What:** The server maintains authoritative ammo state per player per weapon (current magazine count). The client maintains a predicted copy for instant HUD feedback. When the client fires, it decrements its predicted ammo immediately (responsive feel). The server validates and either confirms (by processing the shot) or rejects (client ammo is corrected on next sync). Reload is initiated by client request and confirmed by server after reload time elapses.

**When to use:** All ammo and reload operations.

**Why:** Server-authoritative prevents infinite ammo exploits. Client prediction prevents input lag on every shot. Correction on mismatch prevents desync accumulation.

**Example:**
```luau
-- Server: reload flow
function WeaponService:HandleReload(player: Player)
    local state = self._playerStates[player.UserId]
    if not state then return end
    if state.isReloading then return end

    local stats = GameConfig.WEAPONS[state.equippedWeapon]
    if state.currentAmmo >= stats.magazineSize then return end -- Already full

    state.isReloading = true
    RemoteService:FireClient("ReloadStarted", player, stats.reloadTime)

    task.delay(stats.reloadTime, function()
        if state.isReloading then
            state.currentAmmo = stats.magazineSize
            state.isReloading = false
            RemoteService:FireClient("ReloadCompleted", player, stats.magazineSize)
        end
    end)
end
```

### Pattern 5: Weapon-Specific Hit Detection

**What:** Each weapon type has a specialized hit detection function called by the fire dispatch. All operate on the data-table enemies from EnemyService (no server-side Parts).

**When to use:** Server processes each weapon fire.

**Weapon hit types:**
- **Single-target ray-sphere** (Laser Pistol, Plasma Rifle, Gatling, Frost Ray): Same as current Phase 3 implementation -- project ray, find nearest enemy within hit radius.
- **Penetration ray-sphere** (Railgun): Iterate ALL enemies along the ray (not just nearest). Collect up to 3 hits sorted by distance. Apply 100%/70%/40% damage.
- **AoE point-impact** (Rocket Launcher): First find the single-target hit point (ray-sphere or geometry), then iterate all enemies and check distance from that impact point against explosion radius. Apply damage with distance falloff.
- **Area pulse** (EMP Blaster): Find single-target hit point, then iterate all enemies within pulse radius and apply shield disable + low damage.

**Example (Railgun penetration):**
```luau
function WeaponService:_handleRailgun(player, origin, aimDir, stats)
    local enemies = EnemyService:GetAllAliveEnemies()
    local hitRadius = 3
    local maxRange = stats.range
    local hits = {} -- { {id, distance, position} }

    for _, enemy in enemies do
        local toEnemy = enemy.position - origin
        local projection = toEnemy:Dot(aimDir)
        if projection > 0 and projection < maxRange then
            local projectedPoint = origin + aimDir * projection
            local distToRay = (enemy.position - projectedPoint).Magnitude
            if distToRay < hitRadius then
                table.insert(hits, {id = enemy.id, dist = projection, pos = enemy.position})
            end
        end
    end

    -- Sort by distance, take first 3
    table.sort(hits, function(a, b) return a.dist < b.dist end)
    local damageMultipliers = {1.0, 0.7, 0.4}
    local hitPoint = origin + aimDir * maxRange

    for i = 1, math.min(3, #hits) do
        EnemyService:DamageEnemy(hits[i].id, stats.damage * damageMultipliers[i])
        if i == #hits or i == 3 then
            hitPoint = hits[i].pos
        end
    end

    return hitPoint
end
```

### Pattern 6: Frost Slow Effect on Enemy Data

**What:** When a Frost Ray hit lands, the server applies a `slowFactor` field to the enemy's data table. Each hit stacks 15% slow up to 75% max. The slow decays at a configurable rate when not refreshed. The enemy movement tick reads `slowFactor` and multiplies speed by `(1 - slowFactor)`.

**When to use:** Frost Ray hits and enemy movement ticks.

**Why:** Enemies are data-only tables. Adding a `slowFactor` field is trivial. The movement tick already reads `enemy.speed`. Multiplying by the slow factor requires one line change.

**Example:**
```luau
-- In EnemyService movement tick:
local effectiveSpeed = enemy.speed * (1 - (enemy.slowFactor or 0))
local moveVector = baseDir * effectiveSpeed * dt

-- In WeaponService frost hit:
enemy.slowFactor = math.min(0.75, (enemy.slowFactor or 0) + 0.15)
enemy.slowRefreshTime = os.clock()

-- In EnemyService tick (slow decay):
if enemy.slowFactor and enemy.slowFactor > 0 then
    local timeSinceRefresh = os.clock() - (enemy.slowRefreshTime or 0)
    if timeSinceRefresh > 0.5 then -- Start decaying after 0.5s without refresh
        enemy.slowFactor = math.max(0, enemy.slowFactor - 0.10 * dt)
    end
end
```

### Anti-Patterns to Avoid

- **Separate RemoteEvent per weapon type:** Do NOT create 7 different fire remotes. Use one `FireWeapon` remote and resolve the weapon from the player's equipped state on the server. The server is authoritative about which weapon the player has.
- **Client-authoritative weapon selection during combat:** Do NOT let the client freely switch weapons mid-wave if the design says intermission-only loadout changes. The server must validate loadout changes only during intermission state.
- **Client-side ammo as source of truth:** The server MUST track ammo. Client tracks a predicted copy only. Never trust the client's ammo count.
- **Tool instance for weapons:** Do NOT use Roblox Tool. It adds unwanted backpack UI, has grip offset quirks, and conflicts with the custom 3-slot loadout system. Use Part-based Models with Motor6D.
- **Instantiating weapon models on every fire:** Weapon models stay attached to the character. Only muzzle flash and projectile visuals are instantiated per shot (with Debris cleanup).
- **GetPartBoundsInRadius for AoE against data-only enemies:** Enemies have NO server-side Instances. Spatial query APIs cannot find them. Must iterate the enemy data table and check distances manually.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Weapon model attachment | Custom CFrame tracking per frame | Motor6D (Part0=RightHand, Part1=Handle) | Motor6D automatically follows hand animations. Zero per-frame cost. |
| Fire rate enforcement | Client-only timing | Server-side os.clock per-player per-weapon tracking | Prevents fire rate exploits. Pattern already exists in CombatService. |
| Ammo tracking | Client-only counter | Server-authoritative with client prediction | Prevents infinite ammo exploits. |
| Weapon stat lookup | Hardcoded if/else chains | Data-driven GameConfig.WEAPONS table | Single source of truth. Easy to balance. Extensible. |
| Projectile beam visuals | Complex particle emitter setup | Neon Part + TweenService fade + Debris | Pattern already proven in Phase 3 (CombatController._createLaserBeam). Extend with color/size per weapon. |
| Audio playback | Manual Sound instance lifecycle | AudioService:RegisterSFX/PlaySFX | Pattern established in Phase 2. Register weapon sounds, play on fire. |
| Connection cleanup | Manual Disconnect tracking | Trove | Per-weapon visual connections in a trove. Clean on switch. |

**Key insight:** Phase 4 heavily extends Phase 3 patterns rather than introducing new architectural concepts. The ray-sphere intersection, neon beam visuals, fire rate enforcement, and server-authoritative damage flow all carry forward. The main new complexity is the multi-weapon dispatch and weapon-specific special effects.

## Common Pitfalls

### Pitfall 1: Weapon State Desync on Character Respawn
**What goes wrong:** Player dies, respawns, but their weapon model is gone and their equipped weapon state is reset because the character was destroyed.
**Why it happens:** Character destruction removes all children including the Motor6D-attached weapon model. Server-side weapon state may not be re-applied on CharacterAdded.
**How to avoid:** On CharacterAdded, WeaponService must re-attach the weapon model for the player's currently equipped weapon. Listen to CharacterAdded for every player and call `_attachWeaponModel`. Store equipped weapon state per UserId, not per Character.
**Warning signs:** Player respawns with empty hands, or wrong weapon equipped.

### Pitfall 2: Auto-Fire Continuing After Death or UI Focus
**What goes wrong:** Player dies while holding fire button, respawns, and weapon immediately starts firing. Or player opens a GUI, and firing continues behind it.
**Why it happens:** The `isFireHeld` flag is not cleared on death or when `gameProcessedEvent` becomes true for UI interaction.
**How to avoid:** Clear `isFireHeld` on death (when CombatController triggers death camera), on CharacterRemoving, and check `gameProcessedEvent` in the auto-fire loop. Also validate alive state in `_tryFire`.
**Warning signs:** Weapons firing during death screen, or firing behind open menus.

### Pitfall 3: Reload Cancellation on Weapon Switch
**What goes wrong:** Player starts reloading weapon in slot 1, quickly switches to slot 2, then back to slot 1, and the reload completes even though the weapon was switched away.
**Why it happens:** `task.delay` for reload timer fires regardless of whether the player is still on that weapon.
**How to avoid:** Track a reload token/nonce. When the player switches weapons, increment the nonce. The reload completion callback checks if the nonce still matches before applying the refill.
**Warning signs:** Weapons magically reload while not equipped, or ammo appears after switching back.

### Pitfall 4: Validator Mismatch with Actual Weapon IDs
**What goes wrong:** The existing `Validators.isWeaponId` in Validators.luau uses old placeholder names (IonShotgun, NeutronSniper, TeslaCannon, GravityGun) that don't match the actual 7 weapons from the requirements (GatlingLaser, RocketLauncher, Railgun, EMPBlaster, FrostRay).
**Why it happens:** Validators.luau was created in Phase 1 with preliminary weapon names from early design. The actual weapon list was finalized in requirements and CONTEXT.md.
**How to avoid:** Update `Validators.isWeaponId` to match the actual weapon IDs: LaserPistol, PlasmaRifle, GatlingLaser, RocketLauncher, Railgun, EMPBlaster, FrostRay.
**Warning signs:** Server rejects valid weapon equip/fire requests because validation fails on correct weapon names.

### Pitfall 5: EnemyService Data Table Schema Extension
**What goes wrong:** Adding `slowFactor`, `slowRefreshTime`, `shieldDisabled`, `shieldDisableTime` to enemy data without updating the EnemyData type definition causes type errors or silent nil field access.
**Why it happens:** EnemyData type is explicitly defined with strict fields. New fields from weapon effects need to be added to the type.
**How to avoid:** Add optional fields to the EnemyData type definition: `slowFactor: number?`, `slowRefreshTime: number?`, `shieldDisabled: boolean?`, `shieldDisableTime: number?`. Initialize them in spawn function.
**Warning signs:** Luau type checker warnings, or `nil` reads on enemy effect fields.

### Pitfall 6: Rocket AoE Damaging Same Enemy Multiple Times
**What goes wrong:** A single rocket explosion damages the same enemy both from the direct hit and the AoE scan.
**Why it happens:** The direct hit applies damage, then the AoE scan finds the same enemy within the blast radius and applies damage again.
**How to avoid:** Track the directly-hit enemy ID. In the AoE scan, skip enemies already damaged by the direct hit. Or apply only AoE damage (not direct + AoE).
**Warning signs:** Enemies at the impact point taking double damage from rockets.

### Pitfall 7: Motor6D Nil Reference When Character Loads Slowly
**What goes wrong:** Attempting to create Motor6D with Part0 = RightHand before the character's body parts have loaded causes nil reference errors.
**Why it happens:** On CharacterAdded, the Model is parented but body parts may not have replicated yet (especially on slow connections).
**How to avoid:** Use `character:WaitForChild("RightHand", 5)` with timeout before attaching weapon model. Pattern already established in CombatService for HumanoidRootPart.
**Warning signs:** "attempt to index nil with 'RightHand'" errors on player spawn.

### Pitfall 8: Loadout Slot Validation Edge Cases
**What goes wrong:** Player tries to fire from an empty loadout slot, or equips a weapon they don't own.
**Why it happens:** Loadout slots 2 and 3 start empty. Player might press 2 or 3 before purchasing additional weapons.
**How to avoid:** Server validates: (1) slot is not empty, (2) weapon in slot is owned by player (check DataService weapon list), (3) slot index is 1-3. Client should also grey out empty slots to prevent the request.
**Warning signs:** Nil weapon fire attempt, or players using weapons they haven't purchased.

## Code Examples

### GameConfig.WEAPONS Table

```luau
-- Phase 4: Full weapon stats table
GameConfig.WEAPONS = {
    LaserPistol = {
        displayName = "Laser Pistol",
        damage = 10,
        fireRate = 0.3,       -- seconds between shots
        range = 150,
        magazineSize = 20,
        reloadTime = 1.5,     -- seconds
        fireMode = "semi",    -- "semi" or "auto"
        hitType = "single",   -- "single", "penetrate", "aoe", "emp", "frost"
        price = 0,            -- free starter
        recoilIntensity = 0.3, -- camera kick multiplier (0 = none, 1 = heavy)
        projectileColor = Color3.fromRGB(0, 220, 255),   -- Cyan
        accentColor = Color3.fromRGB(0, 220, 255),
        projectileSize = 0.15,
        soundId = "rbxassetid://0", -- placeholder
    },
    PlasmaRifle = {
        displayName = "Plasma Rifle",
        damage = 20,
        fireRate = 0.25,
        range = 120,
        magazineSize = 15,
        reloadTime = 2.0,
        fireMode = "auto",
        hitType = "single",
        price = 25,
        recoilIntensity = 0.5,
        projectileColor = Color3.fromRGB(160, 50, 255),  -- Purple
        accentColor = Color3.fromRGB(160, 50, 255),
        projectileSize = 0.4,
        soundId = "rbxassetid://0",
    },
    GatlingLaser = {
        displayName = "Gatling Laser",
        damage = 8,
        fireRate = 0.08,      -- very fast
        range = 100,
        magazineSize = 60,
        reloadTime = 3.0,
        fireMode = "auto",
        hitType = "single",
        price = 50,
        recoilIntensity = 0.2,  -- slight wobble
        projectileColor = Color3.fromRGB(255, 200, 0),   -- Gold/Yellow
        accentColor = Color3.fromRGB(255, 200, 0),
        projectileSize = 0.1,
        soundId = "rbxassetid://0",
    },
    RocketLauncher = {
        displayName = "Rocket Launcher",
        damage = 80,
        fireRate = 2.0,       -- slow
        range = 200,
        magazineSize = 4,
        reloadTime = 3.5,
        fireMode = "semi",
        hitType = "aoe",
        aoeRadius = 12,       -- studs
        aoeFalloff = 0.5,     -- damage at edge = base * falloff
        price = 75,
        recoilIntensity = 1.0, -- heavy kick
        projectileColor = Color3.fromRGB(255, 80, 0),    -- Orange-red
        accentColor = Color3.fromRGB(255, 80, 0),
        projectileSize = 0.6,
        projectileSpeed = 120, -- studs/sec (visible travel)
        soundId = "rbxassetid://0",
    },
    Railgun = {
        displayName = "Railgun",
        damage = 150,
        fireRate = 2.5,       -- very slow
        range = 300,
        magazineSize = 3,
        reloadTime = 4.0,
        fireMode = "semi",
        hitType = "penetrate",
        maxPenetration = 3,
        penetrationDecay = {1.0, 0.7, 0.4},
        price = 100,
        recoilIntensity = 1.0, -- heavy kick
        projectileColor = Color3.fromRGB(100, 180, 255),  -- Electric blue
        accentColor = Color3.fromRGB(100, 180, 255),
        projectileSize = 0.5,
        soundId = "rbxassetid://0",
    },
    EMPBlaster = {
        displayName = "EMP Blaster",
        damage = 5,
        fireRate = 0.4,
        range = 100,
        magazineSize = 12,
        reloadTime = 2.0,
        fireMode = "semi",
        hitType = "emp",
        empRadius = 8,        -- studs
        empDuration = 4.0,    -- seconds shield disable lasts
        price = 60,
        recoilIntensity = 0.4,
        projectileColor = Color3.fromRGB(0, 255, 150),    -- Electric green
        accentColor = Color3.fromRGB(0, 255, 150),
        projectileSize = 0.3,
        soundId = "rbxassetid://0",
    },
    FrostRay = {
        displayName = "Frost Ray",
        damage = 12,
        fireRate = 0.12,      -- high fire rate
        range = 80,
        magazineSize = 40,
        reloadTime = 2.5,
        fireMode = "auto",
        hitType = "frost",
        slowPerHit = 0.15,    -- 15% slow per hit
        maxSlow = 0.75,       -- 75% max
        slowDecayRate = 0.10, -- per second after 0.5s without refresh
        slowDecayDelay = 0.5, -- seconds before decay starts
        price = 40,
        recoilIntensity = 0.15,
        projectileColor = Color3.fromRGB(150, 220, 255),  -- Ice blue
        accentColor = Color3.fromRGB(150, 220, 255),
        projectileSize = 0.2,
        soundId = "rbxassetid://0",
    },
}
```

### RemoteDefinitions Updates

```luau
-- Phase 4: Weapon Remotes (activate these)
Remotes.WeaponFired = {
    name = "WeaponFired",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

Remotes.SwitchWeaponSlot = {
    name = "SwitchWeaponSlot",
    type = "Event",
    direction = "ClientToServer",
    validate = t.tuple(t.integer), -- slot index 1-3
    cooldown = 0.1,
}

Remotes.RequestReload = {
    name = "RequestReload",
    type = "Event",
    direction = "ClientToServer",
    validate = nil,
    cooldown = 0.2,
}

Remotes.ReloadStarted = {
    name = "ReloadStarted",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

Remotes.ReloadCompleted = {
    name = "ReloadCompleted",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

Remotes.AmmoUpdate = {
    name = "AmmoUpdate",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

Remotes.WeaponEquipped = {
    name = "WeaponEquipped",
    type = "Event",
    direction = "ServerToClient",
    validate = nil,
    cooldown = nil,
}

Remotes.UpdateLoadout = {
    name = "UpdateLoadout",
    type = "Event",
    direction = "ClientToServer",
    validate = t.tuple(t.table), -- {[1] = weaponId?, [2] = weaponId?, [3] = weaponId?}
    cooldown = 0.5,
}
```

### Validators.isWeaponId Update

```luau
-- Updated to match actual weapon IDs from requirements
Validators.isWeaponId = t.union(
    t.literal("LaserPistol"),
    t.literal("PlasmaRifle"),
    t.literal("GatlingLaser"),
    t.literal("RocketLauncher"),
    t.literal("Railgun"),
    t.literal("EMPBlaster"),
    t.literal("FrostRay")
)
```

### Weapon Model Creation Pattern

```luau
-- WeaponService: create Part-based weapon model (server-side)
function WeaponService:_createWeaponModel(weaponId: string): Model
    local stats = GameConfig.WEAPONS[weaponId]
    local model = Instance.new("Model")
    model.Name = "WeaponModel"

    -- Handle (primary part, grip point)
    local handle = Instance.new("Part")
    handle.Name = "Handle"
    handle.Anchored = false
    handle.CanCollide = false
    handle.Material = Enum.Material.SmoothPlastic
    handle.Color = Color3.fromRGB(45, 40, 55) -- Dark metallic base
    handle.Size = Vector3.new(0.4, 0.4, 1.2)
    handle.Parent = model
    model.PrimaryPart = handle

    -- Barrel
    local barrel = Instance.new("Part")
    barrel.Name = "Barrel"
    barrel.Anchored = false
    barrel.CanCollide = false
    barrel.Material = Enum.Material.SmoothPlastic
    barrel.Color = Color3.fromRGB(55, 50, 65)
    barrel.Size = Vector3.new(0.3, 0.3, 1.6)
    barrel.Parent = model

    -- Weld barrel to handle
    local barrelWeld = Instance.new("WeldConstraint")
    barrelWeld.Part0 = handle
    barrelWeld.Part1 = barrel
    barrelWeld.Parent = barrel
    barrel.CFrame = handle.CFrame * CFrame.new(0, 0.1, -1.2)

    -- Neon accent strip (weapon-specific color)
    local accent = Instance.new("Part")
    accent.Name = "Accent"
    accent.Anchored = false
    accent.CanCollide = false
    accent.Material = Enum.Material.Neon
    accent.Color = stats.accentColor
    accent.Size = Vector3.new(0.35, 0.1, 1.0)
    accent.Parent = model

    local accentWeld = Instance.new("WeldConstraint")
    accentWeld.Part0 = handle
    accentWeld.Part1 = accent
    accentWeld.Parent = accent
    accent.CFrame = handle.CFrame * CFrame.new(0, 0.25, -0.4)

    -- PointLight for neon glow (Shadows=false for performance)
    local light = Instance.new("PointLight")
    light.Color = stats.accentColor
    light.Brightness = 0.6
    light.Range = 4
    light.Shadows = false
    light.Parent = accent

    -- Muzzle attachment point (empty Part at barrel tip for muzzle flash origin)
    local muzzle = Instance.new("Part")
    muzzle.Name = "Muzzle"
    muzzle.Anchored = false
    muzzle.CanCollide = false
    muzzle.Transparency = 1
    muzzle.Size = Vector3.new(0.1, 0.1, 0.1)
    muzzle.Parent = model

    local muzzleWeld = Instance.new("WeldConstraint")
    muzzleWeld.Part0 = barrel
    muzzleWeld.Part1 = muzzle
    muzzleWeld.Parent = muzzle
    muzzle.CFrame = barrel.CFrame * CFrame.new(0, 0, -0.8)

    return model
end
```

### Recoil Camera Pattern

```luau
-- WeaponController: recoil via CFrame.Angles with Lerp recovery
local recoilOffset = CFrame.identity
local RECOIL_RECOVERY_SPEED = 8 -- per second

function WeaponController:_applyRecoil(intensity: number)
    -- Random horizontal wobble + upward kick
    local pitchKick = math.rad(intensity * 2.5) -- upward
    local yawWobble = math.rad((math.random() - 0.5) * intensity * 1.5)
    recoilOffset = recoilOffset * CFrame.Angles(-pitchKick, yawWobble, 0)
end

-- In RenderStepped:
function WeaponController:_updateRecoilRecovery(dt: number)
    -- Lerp recoil back to identity
    recoilOffset = recoilOffset:Lerp(CFrame.identity, math.min(1, RECOIL_RECOVERY_SPEED * dt))

    -- Apply to camera
    if Camera then
        Camera.CFrame = Camera.CFrame * recoilOffset
    end
end
```

### AoE Explosion Hit Detection (Rocket Launcher)

```luau
function WeaponService:_handleAoE(player, origin, aimDir, stats)
    -- First: find impact point via ray-sphere (same as single target)
    local impactPoint = origin + aimDir * stats.range
    local directHitId = nil

    -- Check geometry hit
    local rayResult = workspace:Raycast(origin, aimDir * stats.range, self._raycastParams)
    local maxDist = stats.range
    if rayResult then
        impactPoint = rayResult.Position
        maxDist = (rayResult.Position - origin).Magnitude
    end

    -- Check direct enemy hit
    local enemies = EnemyService:GetAllAliveEnemies()
    local nearestDist = maxDist
    for _, enemy in enemies do
        local toEnemy = enemy.position - origin
        local projection = toEnemy:Dot(aimDir)
        if projection > 0 and projection < nearestDist then
            local projPoint = origin + aimDir * projection
            if (enemy.position - projPoint).Magnitude < 3 then
                nearestDist = projection
                impactPoint = enemy.position
                directHitId = enemy.id
            end
        end
    end

    -- Apply direct hit damage
    if directHitId then
        EnemyService:DamageEnemy(directHitId, stats.damage)
    end

    -- AoE: damage all enemies within explosion radius (except direct hit)
    for _, enemy in enemies do
        if enemy.id ~= directHitId then
            local dist = (enemy.position - impactPoint).Magnitude
            if dist <= stats.aoeRadius then
                -- Distance-based falloff: full at center, aoeFalloff at edge
                local falloff = 1 - (dist / stats.aoeRadius) * (1 - stats.aoeFalloff)
                local aoeDamage = math.floor(stats.damage * falloff)
                EnemyService:DamageEnemy(enemy.id, aoeDamage)
            end
        end
    end

    return impactPoint
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Tool-based weapons | Part-based Models with Motor6D | 2023+ | Tools add unwanted backpack UI and grip quirks. Motor6D gives full control over positioning and animation integration. |
| Client-authoritative weapon fire | Server validates equipped weapon + ammo + fire rate | Always for competitive/co-op | Prevents all common weapon exploits (fire rate hacking, infinite ammo, weapon ID spoofing). |
| Humanoid NPC hitboxes | Data-table ray-sphere intersection | Phase 3 decision | Enemies have no server-side Instances. Cannot use workspace:Raycast against them. Must use mathematical intersection against data tables. |
| GetPartBoundsInRadius for AoE | Manual distance iteration over data tables | Phase 3 architecture | No server Parts for enemies means spatial query APIs are useless. Distance checks against data tables are the only option. |
| Explosion Instance for AoE | Manual AoE via distance check | This phase | Roblox Explosion Instance creates physics forces and doesn't work against data-only enemies. Manual distance check gives full control over damage falloff. |

**Deprecated/outdated:**
- **Roblox Tool instance for custom weapons:** Adds unwanted backpack GUI, has grip positioning quirks, and doesn't support custom loadout systems. Motor6D + Part Model is the modern approach for custom weapon systems.
- **Explosion Instance for damage:** Only works against physical Parts with Humanoids. Useless against data-table enemies. Also applies physics forces that disrupt gameplay.

## Open Questions

1. **Weapon model dimensions per weapon type**
   - What we know: User wants dark metallic base with neon accent strips, visually distinct per weapon.
   - What's unclear: Exact Part dimensions, number of Parts, barrel length, body shape for each of the 7 weapons. Should Gatling have a spinning barrel? Should Rocket Launcher have a wider barrel?
   - Recommendation: Keep models simple (4-6 Parts each): handle, barrel, accent strip, and 1-2 distinctive parts per weapon type. Prioritize silhouette distinction over detail. Use Claude's discretion as granted.

2. **EMP shield disable interaction with Phase 6 Shield Drone**
   - What we know: EMP Blaster disables shields. Shield Drone (CMBT-05) is in Phase 6 and generates protective shields.
   - What's unclear: Shield Drone doesn't exist yet. How will the shield disable state interact with a future shield system?
   - Recommendation: Add `shieldDisabled: boolean?` and `shieldDisableTime: number?` fields to EnemyData now. Apply the disable state when EMP hits. Phase 6 will read this field when implementing Shield Drone behavior. Design the field generically so it works for any future shield mechanic.

3. **Rocket projectile travel time vs instant hit**
   - What we know: User wants "flying rocket with trail" visual. Server hit detection is server-authoritative raycast (instant).
   - What's unclear: Should the server damage be instant (ray-sphere on fire) or delayed (simulate projectile travel)?
   - Recommendation: Server applies damage instantly via ray-sphere (same security model as all other weapons). Client shows a visible rocket projectile traveling to the impact point at `projectileSpeed`. Slight visual desync is acceptable for arcade feel. The alternative (server simulating projectile travel) adds complexity and lets players dodge server-confirmed hits.

4. **Loadout persistence vs session state**
   - What we know: PlayerTemplate has `weapons` array and `equippedWeaponId`. CONTEXT.md says loadout changes happen during intermission only.
   - What's unclear: Should the 3-slot loadout be persisted to the player's data (survive across sessions), or is it session-only (reset each game)?
   - Recommendation: Persist the loadout to player data via DataService. Players will want their loadout saved. The `weapons` array already exists. Add a `loadout: {string?, string?, string?}` field to PlayerTemplate for the 3-slot configuration. The `equippedWeaponId` field tracks which slot is active within a session.

## Sources

### Primary (HIGH confidence)
- Existing codebase analysis: CombatService.luau, CombatController.luau, GameConfig.luau, RemoteDefinitions.luau, EnemyService.luau, PlayerTemplate.luau, DataService.luau, Validators.luau, RemoteService.luau -- all read and analyzed for integration points
- Phase 3 Research (03-RESEARCH.md) -- ray-sphere intersection pattern, data-table enemy architecture, server-authoritative damage flow, neon beam visual pattern
- Phase 3 Summary (03-03-SUMMARY.md) -- CombatService API surface, established patterns, next-phase readiness notes
- [Roblox Motor6D API](https://create.roblox.com/docs/reference/engine/classes/Motor6D) -- Part0/Part1, C0/C1 offset properties for weapon grip attachment
- [Roblox UserInputService API](https://create.roblox.com/docs/reference/engine/classes/UserInputService) -- InputBegan, InputEnded, IsMouseButtonPressed for hybrid fire modes
- [Roblox OverlapParams API](https://robloxapi.github.io/ref/type/OverlapParams.html) -- Confirmed not applicable for data-only enemies

### Secondary (MEDIUM confidence)
- [DevForum: How should I handle firing automatic weapons](https://devforum.roblox.com/t/how-should-i-handle-firing-automatic-weapons/3234994) -- Hold-to-fire pattern with InputBegan/InputEnded and repeat loop
- [DevForum: Welding custom tool to character using Motor6D](https://devforum.roblox.com/t/welding-custom-tool-to-character-using-motor6d-not-working/3078815) -- Motor6D attachment to RightHand pattern
- [DevForum: How would I add visual kick/recoil](https://devforum.roblox.com/t/how-would-i-add-visual-kickrecoil/3015445) -- CFrame.Angles multiplication for camera recoil
- [GitHub: RbxCameraShaker](https://github.com/Sleitnick/RbxCameraShaker) -- Camera shake approach (not using, but confirmed CFrame multiplication is the standard pattern)
- [DevForum: AoE attacks with GetPartBoundsInRadius](https://devforum.roblox.com/t/how-would-i-go-about-making-aoe-attacks/253414) -- Confirmed GetPartBoundsInRadius requires Parts, not applicable to data-only enemies

### Tertiary (LOW confidence)
- Exact Motor6D C0/C1 offset values for weapon grip positioning -- will need in-engine tuning per weapon model
- Optimal recoil intensity values per weapon -- will need playtesting to feel right
- Magazine size / reload time balance per weapon -- initial values in GameConfig.WEAPONS are educated guesses, need playtesting

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH -- No new packages needed. All libraries already installed from Phase 1. Motor6D, UserInputService, TweenService are built-in Roblox APIs.
- Architecture (weapon dispatch): HIGH -- Direct extension of Phase 3's CombatService pattern. Data-driven dispatch is standard software pattern.
- Architecture (hit detection types): HIGH -- Ray-sphere intersection proven in Phase 3. Penetration and AoE are mathematical extensions of the same pattern against the same data tables.
- Architecture (weapon models): MEDIUM -- Motor6D attachment is well-documented, but exact grip offset values need in-engine tuning.
- Pitfalls: HIGH -- All identified from analysis of existing codebase integration points and common Roblox weapon system issues.
- Weapon balance: LOW -- Magazine sizes, reload times, recoil values are initial estimates. Playtesting required.

**Research date:** 2026-02-23
**Valid until:** ~2026-04-23 (60 days -- APIs are stable, architecture patterns are proven)
