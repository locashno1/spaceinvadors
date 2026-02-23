# Phase 3: Core Combat Loop - Context

**Gathered:** 2026-02-23
**Status:** Ready for planning

<domain>
## Phase Boundary

Deliver the fundamental wave-based combat loop: aliens spawn via neon portals, approach the station from multiple directions in formations, damage the base, players take damage and respawn. Waves escalate in difficulty with dynamic intermissions. Two enemy types (Scout, Hunter) use a custom NPC system. Temporary combat (simple laser + auto-turrets) stands in until Phase 4 weapons.

Requirements: CMBT-01, CMBT-02, CMBT-03, CMBT-08, CMBT-09, CMBT-10, CMBT-11, CMBT-12, CMBT-13, CMBT-15, CMBT-16

</domain>

<decisions>
## Implementation Decisions

### Wave Pacing & Flow
- Gentle ramp-in for early waves (1-5): few slow enemies, Welle 1 starts with ~3-5 Scouts only
- Difficulty curve is linear -- each wave slightly harder, predictable and fair progression
- Dynamic intermission length: shorter breaks early (15s for waves 1-5), longer breaks later (30-45s for wave 10+) as players need to visit the shop
- Wave start announcement: subtle countdown timer with a short jingle, text fades in smoothly -- not dramatic alarms, fits the retro-neon aesthetic
- No jarring sirens or red flashing -- keep it smooth and atmospheric

### Enemy Behavior & Feel
- **Scout movement:** Flies toward base with slight lateral drift -- not a perfectly straight line, but still easy to predict and hit. Organic feel without being erratic.
- **Hunter aggression:** Fires laser projectiles at players every 1.5-2 seconds. Creates real pressure -- players must move and use cover. Noticeable threat.
- **Hit feedback:** Neon-flash + knockback on hit. Enemy briefly flashes a bright neon color and gets pushed back slightly. Satisfying impact feel.
- **Enemy HP display:** HP bar appears above enemy only when hit, visible for 2-3 seconds, then fades. Clean look when no combat, informative during fights.

### Spawn Patterns & Pressure
- **Direction escalation:** Gradual unlock -- waves 1-3 front only, waves 4-5 add sides, wave 8+ adds above. Players learn one direction at a time.
- **Spawn formations:** Enemies arrive in recognizable formations (V-shape, lines, clusters) -- classic Space Invaders homage. Makes spawn waves readable.
- **Spawn warning:** Neon portal/rift effect opens 2-3 seconds before enemies emerge. Players see where the next attack is coming from and can reposition.
- **Pressure scaling at high waves:** Both factors increase -- more enemies active simultaneously AND shorter intervals between spawn groups. Double pressure at high waves (15+).

### Temporary Combat System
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

</decisions>

<specifics>
## Specific Ideas

- Early waves should feel like a tutorial-lite: give players time to look around and understand the station before chaos hits
- Formations are a deliberate Space Invaders homage -- the classic game had recognizable grid patterns, we want that same "readable wave" feel in 3D
- Neon portals as spawn warnings tie into the retro-futuristic art style established in Phase 2
- The combination of player laser + base turrets means the game is playable and fun even before Phase 4 weapons arrive
- Using real Laser Pistol values ensures the difficulty curve built here transfers correctly when weapons are properly implemented

</specifics>

<deferred>
## Deferred Ideas

None -- discussion stayed within phase scope

</deferred>

---

*Phase: 03-core-combat-loop*
*Context gathered: 2026-02-23*
