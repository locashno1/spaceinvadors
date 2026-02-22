# Phase 2: Space Station Environment - Research

**Researched:** 2026-02-22
**Domain:** Roblox environment building (Parts, Lighting, Skybox, Sound, zone design) via Luau code in a Rojo workflow
**Confidence:** HIGH

## Summary

Phase 2 builds the entire visual and spatial foundation for Galactic Defenders: a floating rectangular space station with three functional zones (spawn, shop, combat), surrounded by a space skybox with stars, nebulae, and distant planets. The neon retro-futuristic art style is achieved through Roblox's Neon material combined with PointLight/SurfaceLight instances, a BloomEffect for glow amplification, and a cyan/magenta/purple color palette. Sound design includes chiptune ambient music with dynamic intensity plus subtle station ambient sounds.

Since this is a Rojo-based project, the environment must be built entirely through Luau scripts that programmatically create Parts, Models, Lights, and Sound objects. The station geometry uses standard Part instances (Block, Wedge shapes) with Anchored = true, organized under a clear Workspace folder hierarchy. The skybox uses a Sky object in Lighting with six-face space textures, and lighting is configured for "Future" technology with zero ambient light to simulate space. Audio uses SoundGroup objects to separate music, ambient, and SFX channels for independent volume control, with Sound objects parented to BaseParts for spatial audio.

The station is a medium-scale (~200-300 studs) rectangular platform with enemies approaching from the front (classic Space Invaders direction). Two vertical levels provide tactical variety: ground floor plus elevated walkways/platforms in the combat zone. A blast door/airlock gate separates the safe zone from the combat area, and the shop is an enclosed side-room accessible through a door.

**Primary recommendation:** Build the environment via a server-side EnvironmentService (following the established Service pattern from Phase 1) that constructs all geometry, lighting, and audio on server init. Use the Workspace folder hierarchy: Map > SpawnZone, ShopZone, CombatZone, Exterior. Keep the Part count under 500 for the entire station by using large flat surfaces and minimal decoration. Configure Lighting for space (Future technology, zero ambient, black Atmosphere, BloomEffect for neon glow).

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- **Color palette:** Cyan + magenta + purple -- classic synthwave palette with cool blues, hot pink accents, purple shadows
- **Glow intensity:** Subtle accents -- clean surfaces with neon edge-lighting and trim, not heavy bloom everywhere. More modern sci-fi than arcade
- **Surface feel:** Blocky & retro -- chunky pixel-inspired geometry, low-poly on purpose, retro game aesthetic
- **No specific visual reference** -- retro-futuristic neon interpreted freely, combining the blocky geometry with subtle cyan/magenta/purple neon accents
- **Shape:** Long rectangular platform -- enemies approach from the far end, players fall back toward spawn (classic Space Invaders directional defense)
- **Scale:** Medium battlefield (~200-300 studs across) -- room to maneuver, enemies approach over distance
- **Vertical levels:** 2 levels -- ground floor + elevated walkways/platforms for some vertical gameplay
- **Primary threat direction:** Front only -- enemies come from the far end of the rectangle
- **Zone flow:** Spawn at the back, shop branching off to the side, combat area at the front
- **Shop area:** Enclosed room -- walk through a door into a separate shop space
- **Safe/combat boundary:** Physical blast doors/airlock gate between safe zone and combat area
- **Tactical cover:** Raised platforms & ramps in the combat area -- elevated sniper positions with ramps up (2nd level)
- **Music style:** Chiptune / 8-bit -- retro game music with bleeps and bloops, full arcade nostalgia
- **Music dynamics:** Calm ambient between waves, ramps up during combat -- dynamic intensity tied to wave state
- **Ambient sounds:** Yes, subtle background -- quiet mechanical hums, distant beeps to make the station feel alive
- **Wave jingles:** Arcade-style fanfares -- short 8-bit victory/alert jingles for wave transitions

### Claude's Discretion
- Exact station dimensions within the ~200-300 stud range
- Skybox composition (specific nebula placement, planet count, star density)
- Specific neon accent placement and Part materials
- Ramp/platform exact positioning within the combat zone
- Shop interior layout and NPC placeholder placement
- Spawn zone size and decoration
- Specific sound effect choices and audio IDs
- Ambient sound volume levels and spatial falloff

### Deferred Ideas (OUT OF SCOPE)
None -- discussion stayed within phase scope
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|-----------------|
| ENV-01 | Floating space station / asteroid base as the central play area | Part-based geometry construction via EnvironmentService; Anchored Parts organized in Workspace folder hierarchy; station floats in space with no Terrain |
| ENV-02 | Space skybox with stars, nebulae, and distant planets | Sky object in Lighting with 6-face space textures; StarCount property for stars; distant planet meshes as decorative Parts; Atmosphere set to space (zero density/haze) |
| ENV-03 | Retro-futuristic neon art style -- neon colors, pixel-inspired effects | Neon material on accent Parts (HSV Value controls glow); BloomEffect in Lighting for glow amplification; cyan/magenta/purple Color3 palette; SmoothPlastic for main surfaces |
| ENV-04 | Multiple elevated positions and trenches for tactical advantage | Two-level combat zone: ground floor + elevated walkways; WedgePart ramps for access; cover walls at strategic positions; all Anchored with CanCollide true |
| ENV-05 | Clearly marked shop area with Weapon Shop NPC | Enclosed side-room off spawn zone; door Part for entry; NPC placeholder (Part with BillboardGui label); interior with counter/display Parts |
| ENV-06 | Protected spawn zone for player spawning and preparation | SpawnLocation Part with Neutral=true, Duration=10 (ForceField); zone geometry clearly marked; positioned at the back of the station |
| ENV-07 | Sound design -- weapon SFX, enemy death sounds, wave start/end jingles, retro-synth ambient music | SoundGroup hierarchy (Music, Ambient, SFX); Sound objects in SoundService for global music; spatial Sounds parented to station Parts for ambient; placeholder audio IDs for weapon/enemy SFX (implemented in later phases) |
</phase_requirements>

## Standard Stack

### Core (Phase 2 specific)

Phase 2 does not introduce new Wally packages. It uses only Roblox built-in services and the libraries already installed in Phase 1.

| Service/Class | Purpose | Why Standard |
|---------------|---------|--------------|
| `Workspace` | Parent for all station geometry | Standard Roblox container for 3D world objects |
| `Lighting` | Sky, Atmosphere, BloomEffect, ColorCorrectionEffect, post-processing | Standard Roblox service for environment lighting and effects |
| `SoundService` | Global audio management, SoundGroups | Standard Roblox service for audio; spatial audio built-in |
| `Part` (Block, Wedge) | Station geometry (floors, walls, ramps, doors) | Native Part types; no external meshes needed for blocky retro style |
| `SpawnLocation` | Player spawn point in safe zone | Built-in Roblox class for player spawning with ForceField support |
| `Sky` | Space skybox (6-face cube textures) | Native Roblox skybox system in Lighting |
| `Atmosphere` | Space environment (zero density for vacuum) | Native post-processing for atmosphere simulation |
| `BloomEffect` | Neon glow amplification | Native post-processing; enhances Neon material appearance |
| `ColorCorrectionEffect` | Color grading (purple shadows, contrast) | Native post-processing for overall color mood |
| `PointLight` / `SurfaceLight` | Local neon accent lighting | Built-in light objects parented to Parts for localized glow |
| `Sound` | Audio playback (music, ambient, SFX) | Built-in Roblox audio; spatial when parented to BasePart |
| `SoundGroup` | Volume category management | Built-in multiplier-based volume control for grouped sounds |

### Supporting (from Phase 1, used in Phase 2)

| Library | Purpose | How Used |
|---------|---------|----------|
| Loader | Service bootstrapping | EnvironmentService loaded via Loader pattern (OnInit/OnStart lifecycle) |
| Signal | Custom events | AudioService events for music state changes (calm/combat) |
| GameConfig | Centralized constants | Station dimensions, zone boundaries, audio volumes stored here |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Programmatic Parts | Pre-built .rbxm model | .rbxm is faster to iterate visually but harder to version-control; code-built Parts keep everything in Git and are reproducible |
| Individual Parts | MeshParts from Blender | Higher visual fidelity but requires external tooling; blocky retro style is better served by native Part geometry |
| Neon material | ParticleEmitter glow | Particles are more flexible but heavier on performance; Neon material is zero-cost rendering |
| Multiple Sound objects | New Audio API (AudioPlayer/AudioEmitter) | New API is more powerful but still in beta; legacy Sound API is stable and well-documented |

## Architecture Patterns

### Recommended Workspace Structure

```
Workspace/
├── Map/
│   ├── SpawnZone/           # Safe spawn area (back of station)
│   │   ├── Floor            # Main floor Part
│   │   ├── Walls/           # Enclosing walls with neon trim
│   │   ├── SpawnPoint       # SpawnLocation instance
│   │   └── Decorations/     # Neon accent Parts, lights
│   ├── ShopZone/            # Enclosed shop room (side)
│   │   ├── Floor
│   │   ├── Walls/
│   │   ├── Door             # Entry Part (for future open/close)
│   │   ├── Counter          # Shop counter Part
│   │   ├── NPCPlaceholder   # Part with BillboardGui "Weapon Shop"
│   │   └── Decorations/
│   ├── CombatZone/          # Main battlefield (front)
│   │   ├── Floor
│   │   ├── Walls/           # Side walls/railings
│   │   ├── Cover/           # Tactical cover Parts
│   │   ├── Platforms/       # Elevated positions (2nd level)
│   │   │   ├── Walkway1
│   │   │   ├── Walkway2
│   │   │   └── Ramps/       # WedgePart ramps to upper level
│   │   └── Decorations/
│   ├── BlastDoor/           # Airlock gate between safe and combat
│   └── Exterior/            # Station hull, edge details
│       ├── Hull/            # Outer shell Parts
│       └── Decorations/     # External neon accents
├── Skybox/                  # Distant decorative objects
│   ├── Planet1              # Large sphere Parts far away
│   ├── Planet2
│   └── Asteroids/           # Small decorative rock Parts
```

### Pattern 1: EnvironmentService (Server-Side Map Builder)

**What:** A server Service that constructs the entire map programmatically during OnInit.
**When to use:** Rojo-based projects where the map must be version-controlled as code.
**Example:**

```luau
-- Source: Follows Phase 1 Service pattern (Loader lifecycle)
local EnvironmentService = {}

function EnvironmentService:OnInit()
    self._mapFolder = Instance.new("Folder")
    self._mapFolder.Name = "Map"
    self._mapFolder.Parent = workspace

    self:_buildSpawnZone()
    self:_buildShopZone()
    self:_buildCombatZone()
    self:_buildBlastDoor()
    self:_buildExterior()
end

function EnvironmentService:OnStart()
    -- Any async setup (e.g., loading audio)
end

function EnvironmentService:_createPart(props: {[string]: any}): Part
    local part = Instance.new("Part")
    part.Anchored = true
    part.Material = Enum.Material.SmoothPlastic
    for key, value in props do
        (part :: any)[key] = value
    end
    return part
end

return EnvironmentService
```

### Pattern 2: Helper Function for Neon Accent Strips

**What:** A reusable function that creates a thin glowing Part with a PointLight, used for all neon trim lines throughout the station.
**When to use:** Every zone has neon accents -- DRY this up.
**Example:**

```luau
-- Source: Roblox Neon material + PointLight pattern
function EnvironmentService:_createNeonStrip(config: {
    position: Vector3,
    size: Vector3,
    color: Color3,
    parent: Instance,
    brightness: number?,
    range: number?,
}): Part
    local strip = Instance.new("Part")
    strip.Anchored = true
    strip.Material = Enum.Material.Neon
    strip.Color = config.color
    strip.Size = config.size
    strip.Position = config.position
    strip.Parent = config.parent

    local light = Instance.new("PointLight")
    light.Color = config.color
    light.Brightness = config.brightness or 1
    light.Range = config.range or 8
    light.Shadows = false  -- Performance: shadows off for accent lights
    light.Parent = strip

    return strip
end
```

### Pattern 3: Audio Architecture with SoundGroups

**What:** Hierarchical SoundGroup structure for independent volume control of music, ambient, and SFX.
**When to use:** Every Roblox game with audio categories needs this for the settings menu (Phase 10: PLYR-04).
**Example:**

```luau
-- Source: Roblox SoundService + SoundGroup documentation
function AudioService:OnInit()
    -- Create SoundGroups under SoundService
    local masterGroup = Instance.new("SoundGroup")
    masterGroup.Name = "Master"
    masterGroup.Volume = 1
    masterGroup.Parent = game:GetService("SoundService")

    local musicGroup = Instance.new("SoundGroup")
    musicGroup.Name = "Music"
    musicGroup.Volume = 0.5
    musicGroup.SoundGroup = masterGroup  -- Nested under Master
    musicGroup.Parent = masterGroup

    local ambientGroup = Instance.new("SoundGroup")
    ambientGroup.Name = "Ambient"
    ambientGroup.Volume = 0.3
    ambientGroup.SoundGroup = masterGroup
    ambientGroup.Parent = masterGroup

    local sfxGroup = Instance.new("SoundGroup")
    sfxGroup.Name = "SFX"
    sfxGroup.Volume = 0.7
    sfxGroup.SoundGroup = masterGroup
    sfxGroup.Parent = masterGroup

    -- Create ambient music Sound (global, plays everywhere)
    local music = Instance.new("Sound")
    music.Name = "AmbientMusic"
    music.SoundGroup = musicGroup
    music.Looped = true
    music.Volume = 0.5
    music.Parent = game:GetService("SoundService")
end
```

### Pattern 4: Lighting Configuration for Space

**What:** Complete Lighting setup for a space environment with neon glow.
**When to use:** Space-themed Roblox games.
**Example:**

```luau
-- Source: Roblox Lighting + Atmosphere + Sky documentation
function EnvironmentService:_configureLighting()
    local lighting = game:GetService("Lighting")
    lighting.Technology = Enum.Technology.Future
    lighting.Ambient = Color3.fromRGB(0, 0, 0)
    lighting.OutdoorAmbient = Color3.fromRGB(10, 5, 15)  -- Very faint purple
    lighting.Brightness = 0
    lighting.ClockTime = 0  -- Midnight (no sun)
    lighting.GlobalShadows = true
    lighting.EnvironmentDiffuseScale = 0
    lighting.EnvironmentSpecularScale = 0

    -- Sky (space skybox)
    local sky = Instance.new("Sky")
    sky.SkyboxBk = "rbxassetid://SPACE_SKYBOX_BK"
    sky.SkyboxDn = "rbxassetid://SPACE_SKYBOX_DN"
    sky.SkyboxFt = "rbxassetid://SPACE_SKYBOX_FT"
    sky.SkyboxLf = "rbxassetid://SPACE_SKYBOX_LF"
    sky.SkyboxRt = "rbxassetid://SPACE_SKYBOX_RT"
    sky.SkyboxUp = "rbxassetid://SPACE_SKYBOX_UP"
    sky.StarCount = 5000
    sky.CelestialBodiesShown = false  -- No sun/moon
    sky.Parent = lighting

    -- Atmosphere (minimal for space)
    local atmosphere = Instance.new("Atmosphere")
    atmosphere.Density = 0
    atmosphere.Offset = 0
    atmosphere.Color = Color3.fromRGB(20, 0, 40)  -- Faint purple
    atmosphere.Decay = Color3.fromRGB(10, 0, 20)
    atmosphere.Glare = 0
    atmosphere.Haze = 0
    atmosphere.Parent = lighting

    -- Bloom (makes Neon material glow)
    local bloom = Instance.new("BloomEffect")
    bloom.Intensity = 0.4   -- Subtle, not overwhelming
    bloom.Size = 24
    bloom.Threshold = 0.8   -- Only bright things bloom
    bloom.Parent = lighting

    -- Color correction (synthwave mood)
    local cc = Instance.new("ColorCorrectionEffect")
    cc.Brightness = 0.05
    cc.Contrast = 0.15
    cc.Saturation = 0.2
    cc.TintColor = Color3.fromRGB(230, 200, 255)  -- Slight purple tint
    cc.Parent = lighting
end
```

### Anti-Patterns to Avoid

- **Building in Studio, not in code:** In a Rojo workflow, anything built manually in Studio is lost on next `rojo serve` sync. All environment must be code-generated or stored as .rbxm files.
- **Too many small Parts:** Each Part is a draw call. Hundreds of tiny decoration Parts kill frame rate. Use larger surfaces with neon trim, not many small pieces.
- **Shadows on accent lights:** PointLights and SurfaceLights with Shadows=true are expensive. Disable shadows on decorative lights; only use shadows on 1-2 key directional lights if needed.
- **Neon material on large surfaces:** Neon material on large floor/wall Parts creates overwhelming glow. Use Neon only on thin accent strips; use SmoothPlastic or Metal for main surfaces.
- **Hardcoded asset IDs scattered in code:** Keep all asset IDs (skybox textures, audio) centralized in GameConfig or a dedicated AssetIds module. Makes swapping assets easy.
- **Sound objects on client only:** Music and ambient sounds should be created on the server (parented to SoundService or Parts) so they replicate to all clients automatically. Client-side audio creation causes desync.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Skybox | Custom star ParticleEmitters | Sky object with StarCount + 6-face textures | Sky is GPU-optimized, renders thousands of stars at zero CPU cost |
| Glow effects | Custom bloom shader / post-processing | Neon material + BloomEffect | Native rendering pipeline; BloomEffect is the official solution |
| Spatial audio falloff | Custom distance-based volume scripts | Sound.RollOffMode + RollOffMinDistance/MaxDistance | Built-in spatial audio engine handles this natively |
| Volume categories | Manual volume multiplication per Sound | SoundGroup hierarchy with nested Volume multipliers | SoundGroup.Volume automatically multiplies all children |
| Spawn protection | Custom damage immunity scripts | SpawnLocation.Duration (ForceField) + server-side zone check | ForceField is the built-in system; combine with zone check for ongoing safety |
| Zone boundaries | Raycasting zone detection | Parts with CanCollide=false, CanQuery=true + Touched/GetPartsInPart | Standard collision-free trigger volumes |

**Key insight:** Roblox provides built-in systems for almost every environment need in Phase 2. The complexity is in assembly and aesthetic tuning, not in building custom systems.

## Common Pitfalls

### Pitfall 1: Rojo Sync Overwrites Manual Studio Changes
**What goes wrong:** Developer builds/tweaks environment in Studio, then runs `rojo serve` which replaces everything with code-generated content.
**Why it happens:** Rojo's `$path` directive is authoritative -- filesystem wins over Studio state.
**How to avoid:** All environment construction must happen in Luau code files under src/. If visual tweaking is needed, adjust the code values, not Studio properties.
**Warning signs:** Environment "resets" every time you start a Rojo session.

### Pitfall 2: Part Count Explosion
**What goes wrong:** Frame rate drops below 30 FPS, especially on mobile.
**Why it happens:** Each Part is a separate draw call. A station with 1000+ tiny decorative Parts overwhelms the GPU.
**How to avoid:** Target under 500 Parts for the entire station. Use large flat surfaces. Neon accents should be long thin strips, not many small dots. Test on low-end hardware early.
**Warning signs:** MicroProfiler shows high "Render" times; FPS drops when looking at the station.

### Pitfall 3: Neon Glow Too Intense or Too Subtle
**What goes wrong:** Either the station looks like a rave club (too much bloom) or the neon accents are invisible (no bloom).
**Why it happens:** BloomEffect Intensity/Threshold interact with Neon material brightness (HSV Value). Tuning is non-obvious.
**How to avoid:** Start with BloomEffect Intensity=0.4, Threshold=0.8, Size=24. Neon Parts should use colors with HSV Value 0.8-1.0. Use darker base surfaces (SmoothPlastic in dark grays) to make neon stand out by contrast.
**Warning signs:** Neon glow bleeds into non-neon surfaces, or neon Parts look flat/unlit.

### Pitfall 4: Audio Asset Permissions
**What goes wrong:** Sound objects fail to play -- no audio heard in-game.
**Why it happens:** Since 2022, Roblox restricted audio asset usage. Only the asset owner (or assets explicitly shared/made public) can use audio. Using someone else's audio ID silently fails.
**How to avoid:** Use only audio assets uploaded to the game's creator account, or use Roblox's free stock audio library. Verify each audio ID plays in Studio before committing. Keep a centralized asset ID module for easy replacement.
**Warning signs:** Silence where audio should play; no errors in Output (audio failures are often silent).

### Pitfall 5: Spatial Audio Not Working
**What goes wrong:** Sound plays at full volume everywhere instead of fading with distance.
**Why it happens:** Sound objects parented to SoundService (global) don't have spatial behavior. Only Sounds parented to a BasePart or Attachment are spatial.
**How to avoid:** Global music goes in SoundService. Spatial ambient sounds (hums, beeps) go inside the BasePart they should emit from. Set RollOffMode to InverseTapered and tune RollOffMinDistance/MaxDistance.
**Warning signs:** Ambient hums are equally loud everywhere in the station.

### Pitfall 6: SpawnLocation ForceField Duration Mismatch
**What goes wrong:** Players are vulnerable immediately on spawn, or ForceField lasts too long.
**Why it happens:** SpawnLocation.Duration default is 10 seconds. If set to 0, no ForceField is created at all.
**How to avoid:** Set Duration to a reasonable value (10s) for initial spawn protection. For ongoing safe zone protection, implement a server-side zone check in Phase 3 when combat is introduced.
**Warning signs:** Players report being killed before they can react after spawning.

## Code Examples

### Creating a Floor Section

```luau
-- Source: Roblox Part API documentation
local function createFloor(name: string, position: Vector3, size: Vector3, color: Color3, parent: Instance): Part
    local floor = Instance.new("Part")
    floor.Name = name
    floor.Anchored = true
    floor.Material = Enum.Material.SmoothPlastic
    floor.Color = color
    floor.Size = size
    floor.Position = position
    floor.TopSurface = Enum.SurfaceType.Smooth
    floor.BottomSurface = Enum.SurfaceType.Smooth
    floor.Parent = parent
    return floor
end
```

### Creating a Ramp (WedgePart)

```luau
-- Source: Roblox Part.Shape + Enum.PartType.Wedge
local function createRamp(name: string, cframe: CFrame, size: Vector3, color: Color3, parent: Instance): Part
    local ramp = Instance.new("Part")
    ramp.Name = name
    ramp.Shape = Enum.PartType.Wedge
    ramp.Anchored = true
    ramp.Material = Enum.Material.SmoothPlastic
    ramp.Color = color
    ramp.Size = size
    ramp.CFrame = cframe
    ramp.TopSurface = Enum.SurfaceType.Smooth
    ramp.BottomSurface = Enum.SurfaceType.Smooth
    ramp.Parent = parent
    return ramp
end
```

### Creating a SpawnLocation

```luau
-- Source: Roblox SpawnLocation class documentation
local function createSpawnPoint(position: Vector3, parent: Instance): SpawnLocation
    local spawn = Instance.new("SpawnLocation")
    spawn.Name = "SpawnPoint"
    spawn.Anchored = true
    spawn.Material = Enum.Material.Neon
    spawn.Color = Color3.fromRGB(0, 200, 255)  -- Cyan glow
    spawn.Size = Vector3.new(8, 1, 8)
    spawn.Position = position
    spawn.Neutral = true      -- Any team can spawn
    spawn.Duration = 10       -- 10s ForceField on spawn
    spawn.TopSurface = Enum.SurfaceType.Smooth
    spawn.BottomSurface = Enum.SurfaceType.Smooth
    spawn.Parent = parent
    return spawn
end
```

### Distant Planet Decoration

```luau
-- Source: Roblox Part (Ball shape) for distant decorative planets
local function createDistantPlanet(name: string, position: Vector3, size: number, color: Color3): Part
    local planet = Instance.new("Part")
    planet.Name = name
    planet.Shape = Enum.PartType.Ball
    planet.Anchored = true
    planet.CanCollide = false
    planet.Material = Enum.Material.SmoothPlastic
    planet.Color = color
    planet.Size = Vector3.new(size, size, size)
    planet.Position = position
    planet.Parent = workspace
    return planet
end
```

### NPC Placeholder with BillboardGui

```luau
-- Source: Roblox BillboardGui + TextLabel for world-space labels
local function createNPCPlaceholder(name: string, labelText: string, position: Vector3, parent: Instance): Part
    local npc = Instance.new("Part")
    npc.Name = name
    npc.Anchored = true
    npc.CanCollide = true
    npc.Material = Enum.Material.SmoothPlastic
    npc.Color = Color3.fromRGB(100, 100, 100)
    npc.Size = Vector3.new(2, 5, 2)
    npc.Position = position
    npc.Parent = parent

    local billboard = Instance.new("BillboardGui")
    billboard.Name = "Label"
    billboard.Size = UDim2.new(4, 0, 1, 0)
    billboard.StudsOffset = Vector3.new(0, 3, 0)
    billboard.AlwaysOnTop = true
    billboard.Parent = npc

    local label = Instance.new("TextLabel")
    label.Name = "Text"
    label.Size = UDim2.new(1, 0, 1, 0)
    label.BackgroundTransparency = 1
    label.Text = labelText
    label.TextColor3 = Color3.fromRGB(0, 255, 200)
    label.TextScaled = true
    label.Font = Enum.Font.SciFi
    label.Parent = billboard

    return npc
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Voxel/ShadowMap lighting | Future lighting technology | 2022 | More accurate light rendering, better Neon glow, fewer light bleed artifacts |
| WedgePart/CornerWedgePart classes | Part.Shape = Enum.PartType.Wedge | June 2023 | Use standard Part with Shape property instead of separate WedgePart class |
| Sound API only | New Audio API (AudioPlayer/AudioEmitter) in beta | 2024 | New API supports occlusion, reflection, diffraction -- but still beta. Use legacy Sound API for stability |
| Open audio asset usage | Audio asset privacy restrictions | March 2022 | Only owner-uploaded or explicitly shared audio works. Plan asset IDs carefully |
| CSG (Union) operations for complex shapes | Standard Parts for blocky style | N/A | CSG is fragile and slow at runtime. Blocky retro style benefits from raw Parts |

**Deprecated/outdated:**
- **Voxel lighting technology:** Replaced by ShadowMap and Future. Always use Future for new projects.
- **Separate WedgePart class:** Still functional but superseded by Part.Shape = Enum.PartType.Wedge since June 2023.
- **PhysicsService:CreateCollisionGroup():** API still works but the Collision Groups Editor in Studio is the recommended setup path. For Rojo projects, server-side PhysicsService calls are still the correct approach.

## Open Questions

1. **Space skybox asset IDs**
   - What we know: Several free space skybox packs exist on the Creator Store (IDs: 19587080, 1735531889, 1121496997). The Purple Nebula Skybox (230057997) matches the synthwave palette.
   - What's unclear: Whether these assets are still usable under current permissions, and whether the quality matches the retro-futuristic vision.
   - Recommendation: Test multiple skybox IDs in Studio. If none work, create custom 6-face space textures (1024x1024 each) and upload to the game's creator account. As a fallback, use a solid dark purple background with high StarCount.

2. **Chiptune music and 8-bit SFX audio IDs**
   - What we know: Roblox has a stock audio library. Some chiptune/8-bit tracks may be available.
   - What's unclear: Which specific audio IDs are available, free, and match the desired 8-bit arcade style.
   - Recommendation: Search the Creator Store for "chiptune", "8-bit", "retro" music. Upload custom audio if stock library lacks suitable tracks. Use placeholder audio IDs during development and replace later. The AudioService should be designed to make swapping IDs trivial.

3. **Blast door animation (open/close)**
   - What we know: The user wants physical blast doors/airlock gate between safe and combat zones.
   - What's unclear: Whether the doors should animate (open/close via TweenService) in Phase 2, or just be static geometry marking the boundary.
   - Recommendation: Build the blast door as static geometry in Phase 2 (open position). Add TweenService animation in Phase 3 when wave logic triggers door state changes. This keeps Phase 2 focused on environment only.

4. **Performance budget for lights**
   - What we know: Each PointLight/SurfaceLight with Shadows=true is expensive. Neon material itself is cheap.
   - What's unclear: Exact performance budget for light instances on low-end devices.
   - Recommendation: Cap at ~30 light instances for the entire station. Use Shadows=false on all accent lights. Reserve shadow-casting for 0-2 key lights if needed. Test on mobile early.

## Sources

### Primary (HIGH confidence)
- [Roblox Creator Documentation: Skybox](https://create.roblox.com/docs/environment/skybox) - Sky object properties, face textures, StarCount, celestial bodies
- [Roblox Creator Documentation: Atmosphere](https://create.roblox.com/docs/reference/engine/classes/Atmosphere) - Density, Offset, Color, Decay, Glare, Haze properties
- [Roblox Creator Documentation: BloomEffect](https://create.roblox.com/docs/reference/engine/classes/BloomEffect) - Intensity, Size, Threshold properties
- [Roblox Creator Documentation: Part](https://create.roblox.com/docs/reference/engine/classes/Part) - Shape property, Enum.PartType (Block, Wedge, Ball, etc.)
- [Roblox Creator Documentation: SpawnLocation](https://create.roblox.com/docs/reference/engine/classes/SpawnLocation) - Duration, Neutral, TeamColor, AllowTeamChangeOnTouch
- [Roblox Creator Documentation: SoundService](https://create.roblox.com/docs/reference/engine/classes/SoundService) - Global audio management
- [Roblox Creator Documentation: SoundGroup](https://create.roblox.com/docs/reference/engine/classes/SoundGroup#Volume) - Volume multiplier, nesting
- [Rojo Project Format](https://rojo.space/docs/v6/project-format/) - $path, $properties, tree structure

### Secondary (MEDIUM confidence)
- [DevForum: Everything about Neon shader](https://devforum.roblox.com/t/everything-about-neon-shader-in-roblox/4053408) - HSV Value controls glow intensity; BloomEffect amplifies Neon
- [DevForum: Realistic Space Scenes](https://devforum.roblox.com/t/how-to-make-realistic-space-scenes/1650520) - Pitch black skybox, zero ambient, Fabric material for planets
- [DevForum: Workspace Organization](https://devforum.roblox.com/t/gameboys-workspace-organization-guide/2716314) - Folder hierarchy best practices
- [DevForum: New Audio API Features](https://devforum.roblox.com/t/new-audio-api-features-directional-audio-audiolimiter-and-more/3282100) - New API is beta; legacy Sound API remains stable

### Tertiary (LOW confidence)
- Space skybox asset IDs from Creator Store search -- need runtime verification that assets are accessible
- Chiptune audio availability in Roblox stock library -- needs manual search in Creator Store

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - Uses only built-in Roblox services and Phase 1 libraries; all well-documented
- Architecture: HIGH - Service pattern established in Phase 1; environment building is straightforward Part creation
- Pitfalls: HIGH - Part count, audio permissions, Rojo sync behavior are well-documented community knowledge
- Asset IDs: LOW - Specific skybox and audio IDs need verification in Studio

**Research date:** 2026-02-22
**Valid until:** 2026-03-22 (30 days -- stable domain, no fast-moving APIs)
