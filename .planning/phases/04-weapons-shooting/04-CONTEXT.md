# Phase 4: Weapons & Shooting - Context

**Gathered:** 2026-02-23
**Status:** Ready for planning

<domain>
## Phase Boundary

7 distinct weapons with unique stats and special effects, manual 3D aiming, server-authoritative raycasting and hit detection, 3-slot loadout system with magazine/reload mechanics. Weapon upgrades and shop purchases belong to Phase 7 (Economy & Progression).

</domain>

<decisions>
## Implementation Decisions

### Waffen-Feeling / Weapon Feel
- **Fire mode: Hybrid** -- Fast weapons (Gatling Laser, Frost Ray, Plasma Rifle) fire on hold (auto-fire). Slow weapons (Railgun, Rocket Launcher) require individual clicks per shot.
- **Recoil: Moderate and weapon-dependent** -- Laser Pistol = minimal kick, Gatling = slight wobble, Rocket/Railgun = noticeable kick. Each weapon should feel distinct through recoil.
- **Ammo: Magazine + Reload** -- Each weapon has a magazine size and reload time. Tactical depth: reloading at the wrong moment = danger. No infinite ammo.
- **Sound: Unique per weapon, no hit markers** -- Each weapon has its own firing sound. Hits are indicated visually only (no audio "pling" on hit). Sounds fit the retro-neon aesthetic.

### Spezialeffekte / Special Effects
- **Rocket Launcher AoE: Claude's Discretion** -- Claude balances explosion radius, visual effect size, and damage falloff appropriate to 80 damage base and weapon price.
- **Frost Ray Slow: Stackable** -- Each hit adds 15% slow, stacking up to 75% max. Rewards continuous fire on a single target. Slow effect decays over time when not refreshed.
- **Railgun Penetration: Max 3 enemies, damage decay** -- Penetrates up to 3 enemies in a line: 100% -> 70% -> 40% damage. Rewards good positioning and line-of-sight alignment.
- **EMP Blaster: Field Effect** -- On hit, emits a small EMP pulse (~8 studs radius) that disables shields of ALL enemies in the pulse area. Low direct damage. Primary purpose is anti-shield utility for team support.

### Waffenwechsel / Weapon Switching
- **Loadout: 3 slots** -- Player selects 3 weapons from their purchased arsenal. Strategic loadout decisions required.
- **Loadout changes: Intermission only** -- Weapons can only be swapped between waves in the spawn/shop area. Forces forward planning.
- **Switching input: Number keys 1-2-3** -- Keys 1, 2, 3 for slots. Scroll wheel to cycle. Mobile: 3 weapon buttons on screen.
- **Switch speed: Instant** -- No weapon switch animation or delay. Maximum arcade responsiveness.
- **Starter loadout:** Player starts with Laser Pistol in slot 1. Slots 2 and 3 are empty until more weapons are purchased.

### Visuelle Identitaet / Visual Identity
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

</decisions>

<specifics>
## Specific Ideas

- Weapon switching is instant with no delay -- pure arcade feel, no "realistic" weapon swap animations
- Loadout decisions happen during intermission only, creating a strategic meta-game ("Do I bring Frost Ray for crowd control or Railgun for formations this wave?")
- EMP Blaster is explicitly a team-support weapon -- low damage but invaluable against Shield Drones (Phase 6)
- Frost Ray stackable slow creates a unique "freeze and burst" combo playstyle with teammates
- Railgun penetration rewards players who line up shots through enemy formations

</specifics>

<deferred>
## Deferred Ideas

- Weapon upgrades (damage +20%, fire rate +20%, range +30%) -- Phase 7 (Economy & Progression)
- Weapon Shop NPC purchases -- Phase 7 (Economy & Progression)
- Weapon-specific HUD elements (ammo display, cooldown) -- Phase 5 (HUD & Player Interface)

</deferred>

---

*Phase: 04-weapons-shooting*
*Context gathered: 2026-02-23*
