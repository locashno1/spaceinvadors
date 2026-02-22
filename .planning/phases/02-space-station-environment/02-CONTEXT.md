# Phase 2: Space Station Environment - Context

**Gathered:** 2026-02-22
**Status:** Ready for planning

<domain>
## Phase Boundary

Build a floating space station arena that players spawn into — the visual and spatial foundation for all gameplay. Includes the station geometry, space skybox, neon art style, three functional zones (spawn, shop, combat), tactical positions, and sound design. No enemies, weapons, or gameplay logic — just the environment ready to host combat.

Requirements: ENV-01 through ENV-07.

</domain>

<decisions>
## Implementation Decisions

### Neon Art Style & Mood
- **Color palette:** Cyan + magenta + purple — classic synthwave palette with cool blues, hot pink accents, purple shadows
- **Glow intensity:** Subtle accents — clean surfaces with neon edge-lighting and trim, not heavy bloom everywhere. More modern sci-fi than arcade
- **Surface feel:** Blocky & retro — chunky pixel-inspired geometry, low-poly on purpose, retro game aesthetic
- **No specific visual reference** — retro-futuristic neon interpreted freely, combining the blocky geometry with subtle cyan/magenta/purple neon accents

### Station Layout & Scale
- **Shape:** Long rectangular platform — enemies approach from the far end, players fall back toward spawn (classic Space Invaders directional defense)
- **Scale:** Medium battlefield (~200-300 studs across) — room to maneuver, enemies approach over distance
- **Vertical levels:** 2 levels — ground floor + elevated walkways/platforms for some vertical gameplay
- **Primary threat direction:** Front only — enemies come from the far end of the rectangle. The environment is designed around forward-facing defense

### Zone Design (spawn, shop, combat)
- **Zone flow:** Spawn at the back, shop branching off to the side, combat area at the front
- **Shop area:** Enclosed room — walk through a door into a separate shop space, feels like entering a store
- **Safe/combat boundary:** Physical blast doors/airlock gate between safe zone and combat area — feels like entering a danger zone
- **Tactical cover:** Raised platforms & ramps in the combat area — elevated sniper positions with ramps up for vertical advantage. This is on the upper (2nd) level

### Sound & Atmosphere
- **Music style:** Chiptune / 8-bit — retro game music with bleeps and bloops, full arcade nostalgia
- **Music dynamics:** Calm ambient between waves, ramps up during combat — dynamic intensity tied to wave state
- **Ambient sounds:** Yes, subtle background — quiet mechanical hums, distant beeps to make the station feel alive
- **Wave jingles:** Arcade-style fanfares — short 8-bit victory/alert jingles for wave transitions, like classic arcade level transitions

### Claude's Discretion
- Exact station dimensions within the ~200-300 stud range
- Skybox composition (specific nebula placement, planet count, star density)
- Specific neon accent placement and Part materials
- Ramp/platform exact positioning within the combat zone
- Shop interior layout and NPC placeholder placement
- Spawn zone size and decoration
- Specific sound effect choices and audio IDs
- Ambient sound volume levels and spatial falloff

</decisions>

<specifics>
## Specific Ideas

- Station is a forward-facing rectangular battlefield — the "Space Invaders" direction is preserved (enemies approach from the front)
- The shop being an enclosed side-room creates a natural "safe haven" feel — like ducking into a store between waves
- Blast doors as the safe/combat boundary reinforce the "entering the danger zone" moment
- Blocky retro geometry + subtle neon accents = a lo-fi aesthetic that runs well on Roblox while looking intentionally stylish
- Chiptune music with dynamic intensity creates a classic arcade feel that matches the retro geometry

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope

</deferred>

---

*Phase: 02-space-station-environment*
*Context gathered: 2026-02-22*
