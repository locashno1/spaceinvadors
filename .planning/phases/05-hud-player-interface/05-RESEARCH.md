# Phase 5: HUD & Player Interface - Research

**Researched:** 2026-02-24
**Domain:** Roblox ScreenGui / UI system, Camera API, responsive layout, Luau
**Confidence:** HIGH

## Summary

Phase 5 is purely client-side UI and camera work. The project already has all the server-side data sources needed: WaveService broadcasts GameStateUpdate/WaveUpdate/BaseHPUpdate, CombatService sends PlayerDamaged, WeaponService sends AmmoUpdate/WeaponEquipped/ReloadStarted/ReloadCompleted, and EnemyService sends EnemyDied. The HUD controller(s) need to listen to these existing remotes and render the information visually. WeaponController already exposes `GetCurrentAmmo()`, `GetEquippedWeaponId()`, and `IsReloading()` public API methods explicitly documented as "Used by HUD in Phase 5".

The camera system uses Roblox's built-in `CameraType.Custom` mode with `Player.CameraMinZoomDistance` and `Player.CameraMaxZoomDistance` to control the zoom range. First-person is achieved when zoom distance reaches minimum (0.5 studs). Wall collision is handled automatically by `StarterPlayer.DevCameraOcclusionMode = Zoom`. No custom camera script is needed -- the built-in Roblox camera handles scroll-zoom, wall collision, and first/third person transition natively.

The project already uses `Enum.Font.Code` throughout all existing UI (CombatController crosshair, death overlay, WeaponController mobile buttons), and the synthwave neon color palette is defined in `GameConfig.COLORS`. The retro-arcade style with hard edges and neon glow accents matches the existing aesthetic. New HUD elements must use these same conventions.

**Primary recommendation:** Use Roblox's built-in camera with `CameraMinZoomDistance`/`CameraMaxZoomDistance` for FP/TP zoom. Build HUD as a single HUDController with modular UI sections, using Scale-based UDim2 sizing for responsive layout and UIListLayout/UIPadding for consistent spacing.

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- **Retro-Arcade visual style**: Pixel-artige Schrift, dicke Balken mit harten Kanten, klassischer Arcade-Look -- passend zum Retro-Futuristic-Neon-Thema des Spiels
- Player-HP-Balken reagiert auf Schaden mit **Smooth Tween** (gleitet sanft zum neuen Wert uber ~0.3s)
- Basis-HP-Balken (oben Mitte) hat **gleiche Grosse wie Player-HP** -- konsistenter Stil, nur andere Position und Label
- Wahrungen (Dollar + Stars) mit **animierten Icons + Odometer-Effekt** -- Zahlen zahlen hoch/runter bei Anderungen
- **3-Slot-Leiste sichtbar** (unten Mitte): Alle 3 Loadout-Slots permanent sichtbar, aktiver Slot hervorgehoben, Ammo-Details nur fur aktive Waffe
- Nachladen: **Ammo-Balken fullt sich** sichtbar von links nach rechts wahrend Reload
- Waffen-Wechsel: **Slot-Highlight-Animation** -- aktiver Slot blinkt kurz auf bei Wechsel
- Wenig Ammo: **Farbwechsel unter 25%** -- Zahl wird rot, kein Blinken
- Killfeed zeigt **Spielername + Waffe + Gegnertyp** (z.B. "xPlayer42 [Railgun] > Drone Scout")
- **Boss-Kills farblich hervorgehoben** in Gold/Gelb, normale Kills in Weiss
- Killfeed zeigt auch **Basis-Schaden** als eigener Eintrag (z.B. "Drone Scout > BASE [-15 HP]" in Rot)
- Scoreboard (Tab): **Kills, Dollars, Schaden** pro Spieler
- Scoreboard mit **dunklem Hintergrund-Overlay** -- Bildschirm abgedunkelt, Scoreboard klar lesbar
- FP/TP-Wechsel via **stufenlosen Scroll-Zoom** -- Mausrad zoomt nahtlos rein/raus, nah genug = First-Person
- **Kein Screen Shake** bei Schaden -- Kamera bleibt stabil, nur rote Vignette zeigt Treffer
- Mobile: **Rechte Bildschirmhalfte** fur Kamera-Drehen (Touch-Drag), linke fur Bewegung
- **Min/Max-Zoom-Grenzen** -- Zoom nur zwischen Minimum (First-Person) und Maximum begrenzt
- **Automatische Wand-Kollision** -- Kamera springt naher ran bei Hindernissen, geht zuruck wenn frei
- **Spectate nach Tod** -- Nach Tod auf einen Mitspieler wechseln und dessen Sicht sehen

### Claude's Discretion
- Third-Person Kamera-Stil (Over-the-Shoulder vs Center-Cam)
- Standard-Kamera-Abstand in Third-Person
- Killfeed-Eintragszahl (5 vs 8 gleichzeitig sichtbar)
- Killfeed Ein-/Ausblende-Animation
- Scoreboard-Sortierung (klickbare Header vs fest)
- Exakte Retro-Arcade Farbpalette und Schriftgrosse

### Deferred Ideas (OUT OF SCOPE)
None -- discussion stayed within phase scope
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|-----------------|
| HUD-01 | Player HP bar displayed top-left | Existing PlayerDamaged remote + Humanoid.Health listener on client. TweenService for smooth bar animation (~0.3s). Retro-arcade thick bar with hard edges, neon glow accent. |
| HUD-02 | Base HP bar displayed top-center (large, prominent) | BaseHPUpdate remote already fires from CombatService. Same visual style as player HP bar but centered. GameConfig.BASE.MAX_HP = 1000 for ratio calculation. |
| HUD-03 | Dollar counter displayed top-right | PlayerDataLoaded remote sends initial data (dollars field in PlayerTemplate). Odometer counter-animation via TweenService on NumberValue or interpolated render loop. Note: economy not implemented until Phase 7 -- display 0 or placeholder value, wire to data when available. |
| HUD-04 | Star counter displayed next to Dollar counter | Same approach as HUD-03. Stars field exists in PlayerTemplate. Display next to dollars with animated icon. |
| HUD-05 | Active weapon + ammo/cooldown displayed bottom-center | WeaponController already exposes GetCurrentAmmo(), GetEquippedWeaponId(), IsReloading(). Poll in RenderStepped or listen to AmmoUpdate/WeaponEquipped/ReloadStarted/ReloadCompleted remotes. 3-slot bar with all slots visible, active slot highlighted. Reload bar animation fills left-to-right. Ammo text turns red below 25%. |
| HUD-06 | Wave info displayed: "WAVE 12 / ENEMIES: 23 REMAINING" under base HP | WaveUpdate remote already fires (waveNumber, enemyCount). Track enemy count via EnemyDied remote decrements. Display under base HP bar during Active state. |
| HUD-07 | Killfeed on right side showing who destroyed which enemy | Requires new server-side remote (KillFeedEntry) to broadcast killer name + weapon + enemy type. EnemyDied currently only sends enemyId. WeaponService/EnemyService need to fire kill credit data. Display as stacked TextLabels with UIListLayout, auto-fade after ~5s. |
| HUD-08 | Scoreboard on Tab key showing kills, dollars, and wave per player | Requires new server-side remote (ScoreboardUpdate) or periodic broadcast. Per-player stats (kills, dollars, damage) tracked server-side. Tab key toggle via UserInputService. Dark overlay + table layout. |
| HUD-09 | Wave countdown between waves: "WAVE 7 STARTS IN 15..." | GameStateUpdate remote already sends ("Intermission", duration) and ("Countdown", duration). Client tracks timer locally with RenderStepped or task.wait countdown. Display replaces wave info text during intermission/countdown states. |
| HUD-10 | Mobile-compatible UI with touch-friendly buttons (min 44px), responsive layouts | Use Scale-based UDim2 sizing. UIAspectRatioConstraint for fixed-ratio elements. Minimum touch target ~44px via UDim2.new(0, 44, 0, 44) with math.max guard. Test with GuiInset awareness. |
| HUD-11 | Switchable First-Person / Third-Person camera | Use Player.CameraMinZoomDistance (0.5) and CameraMaxZoomDistance (e.g. 20) with CameraType.Custom. Roblox's built-in scroll-zoom handles the transition. StarterPlayer.DevCameraOcclusionMode = Zoom for wall collision. Spectate mode on death: set CameraSubject to alive player's Humanoid, cycle with keybind. |
</phase_requirements>

## Standard Stack

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| Roblox ScreenGui | Built-in | All HUD rendering | Native UI system, no alternative |
| TweenService | Built-in | HP bar smooth transitions, fade animations, odometer effect | Already used extensively in project (CombatController, EnemyController, WeaponController) |
| UserInputService | Built-in | Tab key for scoreboard, keybinds | Already used in WeaponController for fire/switch/reload input |
| RunService.RenderStepped | Built-in | Per-frame UI updates (ammo counter, reload bar progress, countdown timers) | Standard for frame-dependent client rendering |
| Net (sleitnick/net) | 0.2.0 | Remote event connections | Already used across all controllers |
| Signal (sleitnick/signal) | 2.0.3 | Intra-controller communication if needed | Already in project dependencies |

### Supporting
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| Trove (sleitnick/trove) | 1.8.0 | Connection cleanup for per-player spectate connections | Already used in EnemyController for per-enemy cleanup |
| GameConfig | Project module | All constants: MAX_HP, BASE.MAX_HP, WEAPONS table, COLORS palette | Central config pattern established in Phase 1 |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Built-in Camera zoom | Custom Scriptable camera | User decision mandates seamless scroll-zoom which built-in Custom camera does perfectly; Scriptable would require reimplementing all camera movement |
| Direct ScreenGui | Roact/React-Lua | Massive dependency for a straightforward HUD; this project doesn't use component frameworks |
| NumberValue for odometer | Manual interpolation in RenderStepped | NumberValue can be tweened with TweenService directly; simpler but less controllable. Recommendation: manual interpolation for more control |

**No additional packages needed** -- everything uses built-in Roblox services and existing Wally dependencies.

## Architecture Patterns

### Recommended Project Structure
```
src/client/Controllers/
  HUDController.luau       -- Main HUD lifecycle, creates/updates all UI elements
  CameraController.luau    -- Camera zoom limits, spectate mode, wall collision config
  CombatController.luau    -- (existing) Death camera, damage flash, crosshair
  WeaponController.luau    -- (existing) Weapon fire, ammo, mobile switch buttons
  EnemyController.luau     -- (existing) Enemy visual rendering
  LoadingController.luau   -- (existing) Loading screen bridge

src/shared/Config/
  GameConfig.luau           -- (existing) Add HUD config section

src/shared/Remotes/
  RemoteDefinitions.luau    -- (existing) Add KillFeedEntry, ScoreboardData remotes
```

### Pattern 1: Single HUDController with Modular Sections
**What:** One HUDController module that creates a single ScreenGui with child Frames for each HUD section (HP, Base, Currency, Weapons, Wave, Killfeed). Each section is a private method that builds and returns its UI tree.
**When to use:** Always -- this matches the project's Controller pattern (LoadingController, CombatController, WeaponController all follow this pattern).
**Example:**
```lua
-- Source: project convention (CombatController, WeaponController pattern)
local HUDController = {}

-- UI references
HUDController._hudGui = nil :: ScreenGui?
HUDController._playerHPBar = nil :: Frame?
HUDController._baseHPBar = nil :: Frame?
-- ... etc

function HUDController:OnInit()
    self:_createHUDGui()
    self:_createPlayerHPSection()
    self:_createBaseHPSection()
    self:_createCurrencySection()
    self:_createWeaponSection()
    self:_createWaveInfoSection()
    self:_createKillfeedSection()
    self:_createScoreboardSection()
end

function HUDController:OnStart()
    -- Connect remotes and render loop
    self:_connectRemotes()
    self:_startRenderLoop()
end
```

### Pattern 2: Roblox Built-in Camera with Zoom Limits
**What:** Use `Player.CameraMinZoomDistance` and `Player.CameraMaxZoomDistance` to control zoom range. The built-in `CameraType.Custom` handles scroll-zoom, orbit, and touch controls natively. First-person is reached when zoom = min (0.5). Wall collision via `DevCameraOcclusionMode.Zoom`.
**When to use:** For the FP/TP seamless zoom requirement. This is the standard Roblox approach.
**Example:**
```lua
-- Source: Roblox Camera API documentation
-- CameraController.luau
local CameraController = {}

function CameraController:OnStart()
    local player = Players.LocalPlayer
    -- Enable seamless zoom between FP and TP
    player.CameraMinZoomDistance = 0.5   -- First-person when zoomed all the way in
    player.CameraMaxZoomDistance = 20    -- Maximum third-person distance

    -- Wall collision handling (automatic)
    -- StarterPlayer.DevCameraOcclusionMode = Enum.DevCameraOcclusionMode.Zoom
    -- Note: This property is set in StarterPlayer, not at runtime.
    -- It can also be set via StarterPlayer properties in default.project.json
end
```

### Pattern 3: Spectate Mode via CameraSubject Switch
**What:** On death, switch camera to `Scriptable`, then let user cycle through alive players. Set `Camera.CameraSubject` to the target player's Humanoid and `CameraType` back to `Custom` for native orbit controls.
**When to use:** When player dies and spectate mode activates.
**Example:**
```lua
-- Source: Roblox Camera API + DevForum patterns
function CameraController:_startSpectate()
    local alivePlayers = self:_getAlivePlayers()
    if #alivePlayers == 0 then return end

    self._spectateIndex = 1
    local target = alivePlayers[self._spectateIndex]
    local humanoid = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
    if humanoid then
        Camera.CameraSubject = humanoid
        Camera.CameraType = Enum.CameraType.Custom
    end
end

function CameraController:_cycleSpectate(direction)
    local alivePlayers = self:_getAlivePlayers()
    if #alivePlayers == 0 then return end
    self._spectateIndex = ((self._spectateIndex - 1 + direction) % #alivePlayers) + 1
    local target = alivePlayers[self._spectateIndex]
    local humanoid = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
    if humanoid then
        Camera.CameraSubject = humanoid
    end
end
```

### Pattern 4: Smooth HP Bar with TweenService
**What:** HP bar uses a fill Frame inside a background Frame. On damage, tween the fill Frame's Size.X.Scale to the new ratio over 0.3s with EasingStyle.Quad. A "damage trail" (ghost bar) can show the amount lost by tweening a second Frame slightly slower.
**When to use:** For both player HP (HUD-01) and base HP (HUD-02).
**Example:**
```lua
-- Source: project convention (TweenService pattern used in CombatController, EnemyController)
function HUDController:_updateHPBar(fillFrame: Frame, ratio: number)
    local tweenInfo = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    TweenService:Create(fillFrame, tweenInfo, {
        Size = UDim2.new(ratio, 0, 1, 0),
    }):Play()
end
```

### Pattern 5: Odometer/Counter Animation
**What:** Currency display interpolates between old and new values over ~0.5s using a per-frame counter in RenderStepped. Each frame, move the displayed value toward the target value by a fraction.
**When to use:** For Dollar and Star counters (HUD-03, HUD-04).
**Example:**
```lua
-- Odometer effect: displayed value approaches target over time
function HUDController:_updateCurrency(label: TextLabel, current: number, target: number, dt: number)
    if current == target then return current end
    local diff = target - current
    local step = math.ceil(math.abs(diff) * dt * 5) -- 5x speed factor
    if math.abs(diff) <= step then
        label.Text = tostring(target)
        return target
    end
    local newValue = current + (if diff > 0 then step else -step)
    label.Text = tostring(newValue)
    return newValue
end
```

### Pattern 6: Killfeed Stack with Auto-Fade
**What:** Killfeed uses a Frame with UIListLayout (VerticalAlignment = Top, SortOrder = LayoutOrder). New entries get LayoutOrder = -tick() (newest on top). Each entry auto-fades after ~5 seconds via task.delay + TweenService transparency tween, then Destroy(). Limit visible entries to 6.
**When to use:** For HUD-07 killfeed.

### Anti-Patterns to Avoid
- **Offset-only sizing:** Using UDim2.new(0, 200, 0, 30) creates fixed-pixel elements that break on mobile. Always use Scale (0.15, 0, 0.04, 0) for responsive elements. Use Offset only for minimum-size guards.
- **Polling WeaponController every frame:** Instead of calling GetCurrentAmmo() 60 times/second, listen to AmmoUpdate/WeaponEquipped remotes and only update on change. Use RenderStepped only for things that need per-frame updates (reload bar progress, countdown timers, odometer interpolation).
- **Multiple ScreenGuis per HUD section:** Creating separate ScreenGuis for each HUD element wastes resources and makes z-ordering complex. Use one ScreenGui with child Frames. Exception: scoreboard overlay (separate ScreenGui with higher DisplayOrder for overlay effect).
- **Custom camera script replacing built-in:** The user wants seamless scroll-zoom. The built-in Custom camera already does this perfectly. Writing a custom Scriptable camera to replicate this would be hundreds of lines of code for worse results.
- **Forgetting IgnoreGuiInset:** HUD elements positioned at screen edges must account for the 36-pixel top bar inset. Use `IgnoreGuiInset = true` for full-screen overlays (scoreboard), `false` for gameplay HUD below the top bar.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Camera scroll-zoom FP/TP | Custom Scriptable camera with RenderStepped | Player.CameraMinZoomDistance + CameraMaxZoomDistance + CameraType.Custom | Built-in handles scroll, touch pinch, orbit, and all edge cases |
| Wall collision | Custom raycast camera collision system | StarterPlayer.DevCameraOcclusionMode = Zoom | Built-in handles all geometry occlusion automatically |
| Responsive scaling | Manual math per screen size | UDim2 Scale values + UIAspectRatioConstraint + UISizeConstraint | Roblox UI system handles screen adaptation |
| Text auto-sizing | Manual font size calculation | TextScaled = true + UITextSizeConstraint(MaxTextSize) | Built-in auto-scaling with upper bound |
| Spectate camera orbit | Custom orbit camera math | Camera.CameraSubject = targetHumanoid + CameraType.Custom | Built-in camera orbit works when CameraSubject is set |

**Key insight:** Roblox's built-in camera system is highly capable. The user's requirements (scroll-zoom, wall collision, FP/TP transition) are exactly what the default `Custom` camera mode provides. A custom camera would be worse and take 10x the effort.

## Common Pitfalls

### Pitfall 1: IgnoreGuiInset Mismatch
**What goes wrong:** HUD elements are 36 pixels off from expected position, or overlap the Roblox top bar.
**Why it happens:** ScreenGui.IgnoreGuiInset defaults to false, meaning Y=0 starts below the top bar. Some elements (scoreboard overlay) need true, gameplay HUD needs false.
**How to avoid:** Use `IgnoreGuiInset = false` for the main HUD ScreenGui (consistent with existing CrosshairGui pattern in CombatController which uses `true` because crosshair must be dead center). Use `IgnoreGuiInset = true` only for full-screen overlays (scoreboard dimming, death overlay -- already done in CombatController).
**Warning signs:** UI elements appear to "jump" or overlap system UI.

### Pitfall 2: ResetOnSpawn Destroying HUD
**What goes wrong:** HUD disappears when player respawns.
**Why it happens:** ScreenGui.ResetOnSpawn defaults to true, destroying the GUI when character resets.
**How to avoid:** Set `ResetOnSpawn = false` on all HUD ScreenGuis. The existing project already does this consistently (CombatController, WeaponController).
**Warning signs:** HUD vanishes after first death/respawn.

### Pitfall 3: DisplayOrder Conflicts
**What goes wrong:** HUD elements render behind or in front of existing UIs incorrectly.
**Why it happens:** Multiple ScreenGuis compete for display priority.
**How to avoid:** Establish clear DisplayOrder hierarchy:
- CrosshairGui: 5 (existing)
- WeaponSwitchGui: 10 (existing)
- **HUDGui: 15** (new -- main HUD)
- DamageFlashGui: 90 (existing)
- **ScoreboardGui: 95** (new -- above damage flash, below death)
- DeathOverlay: 100 (existing)
**Warning signs:** Scoreboard renders behind damage flash, or HUD renders in front of death overlay.

### Pitfall 4: Killfeed Remote Data Missing
**What goes wrong:** Killfeed shows incomplete information (no player name, no weapon type).
**Why it happens:** The existing EnemyDied remote only sends `enemyId`. It doesn't include who killed the enemy or with what weapon.
**How to avoid:** Add a new `KillFeedEntry` remote that WeaponService fires when an enemy dies from player damage. Include: playerName, weaponDisplayName, enemyType, isBoss (future Phase 6). For base damage, CombatService/EnemyService fires a base-damage killfeed entry when enemy collides with base.
**Warning signs:** Killfeed entries say "Unknown" or are missing data.

### Pitfall 5: Currency Values Not Available Yet
**What goes wrong:** Dollar and Star counters always show 0 because economy is Phase 7.
**Why it happens:** No economy system exists yet. PlayerTemplate has `dollars = 0` and `stars = 0` as defaults.
**How to avoid:** Build the UI elements and wire them to PlayerDataLoaded remote data. Display whatever value is in the player's profile (0 for new players). When Phase 7 implements economy, it will fire CurrencyUpdate remotes that the HUD can listen to. For now, the HUD reads initial values and is "ready" for future updates.
**Warning signs:** Currency counter throws errors because data field doesn't exist (it does exist in PlayerTemplate -- this is safe).

### Pitfall 6: Spectate Target Leaves or Dies
**What goes wrong:** Camera freezes or errors when spectated player disconnects or dies.
**Why it happens:** CameraSubject references a Humanoid that no longer exists.
**How to avoid:** Listen to PlayerRemoving and CharacterRemoving events. When the spectated target dies or leaves, automatically cycle to next alive player. If no alive players remain, fall back to static camera on base position.
**Warning signs:** Camera snaps to origin (0,0,0) or produces "attempt to index nil" errors.

### Pitfall 7: Mobile Touch Conflicts
**What goes wrong:** Mobile weapon switch buttons overlap with HUD elements, or touch input fires both UI and gameplay actions.
**Why it happens:** Existing WeaponController mobile buttons at bottom-left may conflict with new HUD weapon bar at bottom-center.
**How to avoid:** Phase 5 weapon bar at bottom-center replaces the Phase 4 mobile switch buttons. HUDController should either hide WeaponController._mobileGui or WeaponController should check if HUD weapon bar exists. Coordinate via a flag or by HUDController disabling the old mobile GUI.
**Warning signs:** Two overlapping weapon switch UIs on mobile.

### Pitfall 8: Scoreboard Data Source
**What goes wrong:** Scoreboard shows stale or missing per-player stats.
**Why it happens:** No server-side kill/damage tracking per player exists yet (economy/stats are Phase 7).
**How to avoid:** Add lightweight per-session kill tracking in WeaponService or a new ScoreService. Track kills (increment when DamageEnemy returns true -- enemy killed), total damage dealt, dollars earned (0 until Phase 7). Broadcast ScoreboardData periodically or on request.
**Warning signs:** Scoreboard shows all zeros or errors on data access.

### Pitfall 9: Scroll-Zoom Conflict with WeaponController Scroll
**What goes wrong:** Mouse scroll both zooms camera and cycles weapons simultaneously.
**Why it happens:** WeaponController.OnStart connects InputChanged for scroll wheel to cycle weapon slots. Camera also uses scroll for zoom.
**How to avoid:** Two options: (A) Remove scroll-weapon-cycle from WeaponController since the 3-slot HUD bar provides click/tap switching (and 1-2-3 keys still work), or (B) Let scroll only zoom camera and use only 1-2-3 keys + HUD clicks for weapon switching. The user decided scroll = camera zoom, so WeaponController scroll cycling should be removed or conditioned.
**Warning signs:** Scrolling zooms and switches weapon at the same time.

## Code Examples

Verified patterns from the existing codebase and Roblox API:

### Retro-Arcade HP Bar (Project Style)
```lua
-- Source: project convention (CombatController._createDeathOverlay, EnemyController._createHPBar)
local function createHPBar(parent: Frame, name: string, position: UDim2, size: UDim2, label: string): (Frame, Frame, TextLabel)
    local container = Instance.new("Frame")
    container.Name = name
    container.Position = position
    container.Size = size
    container.BackgroundColor3 = Color3.fromRGB(20, 18, 30) -- Dark background
    container.BorderSizePixel = 0
    container.Parent = parent

    -- Hard-edge border (retro arcade style)
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(0, 220, 255) -- Cyan neon accent
    stroke.Thickness = 2
    stroke.Parent = container

    -- HP fill bar
    local fill = Instance.new("Frame")
    fill.Name = "Fill"
    fill.Size = UDim2.new(1, 0, 1, 0) -- Start full
    fill.BackgroundColor3 = Color3.fromRGB(0, 220, 255) -- Cyan
    fill.BorderSizePixel = 0
    fill.Parent = container

    -- Label
    local textLabel = Instance.new("TextLabel")
    textLabel.Name = "Label"
    textLabel.Size = UDim2.new(1, 0, 1, 0)
    textLabel.BackgroundTransparency = 1
    textLabel.Text = label
    textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
    textLabel.Font = Enum.Font.Code -- Matches project convention
    textLabel.TextScaled = true
    textLabel.Parent = container

    -- TextSizeConstraint for readability
    local constraint = Instance.new("UITextSizeConstraint")
    constraint.MaxTextSize = 18
    constraint.Parent = textLabel

    return container, fill, textLabel
end
```

### Responsive Weapon Bar (3-Slot Bottom Center)
```lua
-- Source: project convention (WeaponController._createMobileButtons pattern)
local function createWeaponBar(parent: Frame): Frame
    local bar = Instance.new("Frame")
    bar.Name = "WeaponBar"
    bar.Size = UDim2.new(0.3, 0, 0.08, 0) -- 30% width, responsive
    bar.Position = UDim2.new(0.35, 0, 0.9, 0) -- Bottom center
    bar.BackgroundTransparency = 1
    bar.Parent = parent

    local layout = Instance.new("UIListLayout")
    layout.FillDirection = Enum.FillDirection.Horizontal
    layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
    layout.Padding = UDim.new(0.02, 0) -- 2% gap between slots
    layout.Parent = bar

    for i = 1, 3 do
        local slot = Instance.new("Frame")
        slot.Name = "Slot" .. i
        slot.Size = UDim2.new(0.3, 0, 1, 0) -- Each slot = 30% of bar width
        slot.BackgroundColor3 = Color3.fromRGB(30, 25, 45)
        slot.BorderSizePixel = 0
        slot.Parent = bar

        local slotStroke = Instance.new("UIStroke")
        slotStroke.Color = Color3.fromRGB(80, 70, 100)
        slotStroke.Thickness = 2
        slotStroke.Parent = slot

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 6)
        corner.Parent = slot
    end

    return bar
end
```

### Spectate Mode Camera Switch
```lua
-- Source: Roblox Camera API (Camera.CameraSubject, CameraType)
function CameraController:_enterSpectateMode()
    self._isSpectating = true
    self._spectateIndex = 1

    local alivePlayers = {}
    for _, player in Players:GetPlayers() do
        if player ~= LocalPlayer and player.Character then
            local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
            if humanoid and humanoid.Health > 0 then
                table.insert(alivePlayers, player)
            end
        end
    end

    if #alivePlayers > 0 then
        local target = alivePlayers[1]
        local humanoid = target.Character:FindFirstChildOfClass("Humanoid")
        Camera.CameraType = Enum.CameraType.Custom
        Camera.CameraSubject = humanoid
    end
end
```

### Killfeed Entry with Auto-Fade
```lua
-- Source: project convention (Debris:AddItem, TweenService fade patterns)
function HUDController:_addKillfeedEntry(text: string, color: Color3)
    local entry = Instance.new("TextLabel")
    entry.Size = UDim2.new(1, 0, 0, 22)
    entry.BackgroundTransparency = 1
    entry.Text = text
    entry.TextColor3 = color
    entry.Font = Enum.Font.Code
    entry.TextSize = 14
    entry.TextXAlignment = Enum.TextXAlignment.Right
    entry.LayoutOrder = -os.clock() * 1000 -- Newest on top
    entry.Parent = self._killfeedContainer

    -- Fade out after 5 seconds
    task.delay(5, function()
        if entry and entry.Parent then
            TweenService:Create(entry, TweenInfo.new(0.5, Enum.EasingStyle.Linear), {
                TextTransparency = 1,
            }):Play()
            task.delay(0.6, function()
                if entry and entry.Parent then
                    entry:Destroy()
                end
            end)
        end
    end)

    -- Limit visible entries (remove oldest if > 6)
    local children = self._killfeedContainer:GetChildren()
    local entries = {}
    for _, child in children do
        if child:IsA("TextLabel") then
            table.insert(entries, child)
        end
    end
    if #entries > 6 then
        table.sort(entries, function(a, b)
            return a.LayoutOrder > b.LayoutOrder -- Oldest has highest LayoutOrder
        end)
        entries[#entries]:Destroy()
    end
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Enum.Font.Gotham / GothamBold | Enum.Font.BuilderSans (Montserrat replacement) | 2024 | Gotham was deprecated and replaced. This project uses Enum.Font.Code which is still supported and fits the retro aesthetic. |
| Manual font size per screen | TextScaled + UITextSizeConstraint | Always available | Preferred approach for responsive text. MaxTextSize prevents giant text on large screens. |
| Custom camera scripts for FP/TP | Player.CameraMinZoomDistance/CameraMaxZoomDistance | Always available | Built-in camera handles scroll-zoom, wall collision, mobile pinch natively |
| Per-element ScreenGui | Single ScreenGui with Frame hierarchy | Best practice | Reduces overhead, simplifies DisplayOrder management |

**Deprecated/outdated:**
- `Enum.Font.Gotham*`: Removed from Roblox, replaced by Montserrat/BuilderSans. Not relevant to this project (using Code).
- `StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)`: Still valid for hiding the default leaderboard when using custom scoreboard.

## Discretion Recommendations

Based on research, here are recommendations for areas marked as Claude's Discretion:

### Third-Person Camera Style
**Recommendation: Center-Cam (standard Roblox default)**
The Roblox `Custom` camera mode provides center-cam by default. Over-the-shoulder would require a custom Scriptable camera, which contradicts the user's scroll-zoom requirement. Center-cam works best with the built-in system.
**Default camera distance: 12 studs** -- good for combat visibility while showing the character and weapon model.

### Killfeed Entry Count
**Recommendation: 6 entries visible simultaneously**
5 is too few for 8-player co-op (kills happen fast). 8 takes too much screen space on the right side. 6 is a good middle ground.

### Killfeed Animation
**Recommendation: Slide-in from right (0.2s) + fade-out after 5s (0.5s)**
New entries slide in with a quick TweenService position tween from off-screen right to final position. After 5 seconds, TextTransparency tweens to 1 over 0.5s, then entry is destroyed.

### Scoreboard Sorting
**Recommendation: Fixed sort by kills (descending), no clickable headers**
For a wave shooter, kills are the primary metric. Clickable headers add UI complexity for minimal value. Fixed sort keeps it simple and readable during Tab-hold.

### Retro-Arcade Color Palette
**Recommendation: Use existing GameConfig.COLORS palette:**
- Primary text: White (255, 255, 255)
- HP bars: Cyan (0, 220, 255) -- matches COLORS.CYAN
- Low HP warning: Red (255, 50, 50)
- Boss kill highlight: Gold (255, 200, 0) -- matches GatlingLaser projectile color
- Base damage killfeed: Red (255, 50, 50)
- Background panels: Dark purple-grey (30, 25, 45) -- matches COLORS.HULL
- Border strokes: Cyan (0, 220, 255) with 2px thickness
- Font: Enum.Font.Code at TextSize 14-18 (retro monospace feel)

## New Remotes Required

Phase 5 needs to add these remotes to RemoteDefinitions.luau:

| Remote Name | Type | Direction | Purpose |
|-------------|------|-----------|---------|
| KillFeedEntry | Event | ServerToClient | Broadcasts kill credit: playerName, weaponDisplayName, enemyType, isBoss |
| BaseDamageEntry | Event | ServerToClient | Broadcasts base damage: enemyType, damageAmount |
| ScoreboardData | Event | ServerToClient | Broadcasts per-player stats: {playerName, kills, dollars, damage}[] |
| RequestScoreboard | Event | ClientToServer | Client requests current scoreboard data (on Tab press) |

**Important:** The existing EnemyDied remote is insufficient for killfeed because it only carries `enemyId`. The kill credit (which player, which weapon) must be sent from WeaponService where the kill actually happens.

## Server-Side Changes Required

While Phase 5 is primarily client-side, some server changes are needed:

1. **WeaponService**: When `EnemyService:DamageEnemy()` returns `true` (enemy killed), fire `KillFeedEntry` remote with player name, weapon display name, and enemy type.
2. **EnemyService/CombatService**: When enemy reaches base (collision death), fire `BaseDamageEntry` remote with enemy type and damage amount.
3. **New per-session kill tracking**: WeaponService or a lightweight tracking table to count kills and damage per player per session for scoreboard data.
4. **ScoreboardData response**: Server sends current stats when client requests via `RequestScoreboard`.

## Integration with Existing Code

### WeaponController Scroll-Zoom Conflict
The existing WeaponController connects `UserInputService.InputChanged` for `MouseWheel` to `_cycleSlot()`. The user decided scroll = camera zoom. Two approaches:
- **Option A (recommended):** Remove the scroll-weapon-cycle from WeaponController. Players use 1-2-3 keys, HUD click, or mobile buttons to switch weapons. This is the cleanest solution.
- **Option B:** Add a modifier (e.g., hold Shift + scroll = weapon switch). Adds complexity for little benefit.

### WeaponController Mobile Buttons Replacement
The existing `WeaponSwitchGui` (50x50 buttons at bottom-left) will be superseded by the HUD weapon bar (bottom-center, 3 slots). HUDController should hide/destroy `WeaponSwitchGui` if it exists, and provide its own mobile-friendly touch targets on the weapon bar slots.

### CombatController Death Camera Integration
The existing `CombatController._startDeathCamera()` sets camera to Scriptable with fixed position above death point. Phase 5 adds spectate mode that should activate AFTER the death camera sequence. Flow: Death -> 5s death camera (existing) -> Respawn OR Spectate (if still dead after timer). CameraController should listen for when death overlay ends and transition to spectate.

### Existing Crosshair
CombatController already creates a crosshair ScreenGui (DisplayOrder 5). This stays. HUDGui at DisplayOrder 15 renders above it, which is correct since HUD elements should be more prominent than the subtle crosshair.

## Open Questions

1. **Kill credit tracking location**
   - What we know: WeaponService handles fire and calls `EnemyService:DamageEnemy()` which returns boolean for kill
   - What's unclear: Should kill credit go in WeaponService directly, or should there be a new ScoreService that WeaponService and turrets both report to?
   - Recommendation: Keep it simple -- add kill tracking directly in WeaponService since it already has the player + weapon context. Turret kills don't need player credit.

2. **Scoreboard update frequency**
   - What we know: Scoreboard is only visible when Tab is held
   - What's unclear: Should data be pushed periodically (every 5s), or only on request (Tab press)?
   - Recommendation: On-request via RequestScoreboard remote. Reduces unnecessary network traffic since scoreboard is rarely viewed.

3. **Wave enemy count tracking on client**
   - What we know: WaveUpdate remote sends initial enemy count. EnemyDied fires per enemy.
   - What's unclear: Should client track remaining count locally (decrement on EnemyDied), or should server send updated remaining count?
   - Recommendation: Client-side decrement from initial count. Simple, responsive, and slightly off counts are acceptable for a display-only HUD element.

## Sources

### Primary (HIGH confidence)
- Existing codebase: All 19 .luau files in src/ directory -- full architecture review
- GameConfig.luau -- all constants, color palette, weapon stats
- RemoteDefinitions.luau -- all existing remotes and data flow
- WeaponController.luau -- public API (GetCurrentAmmo, GetEquippedWeaponId, IsReloading) explicitly designed for Phase 5
- CombatController.luau -- existing UI patterns (crosshair, death overlay, damage flash)
- WaveService.luau -- GameStateUpdate, WaveUpdate, BaseHPUpdate remote broadcasts
- [Roblox Camera API docs](https://github.com/Roblox/creator-docs/blob/main/content/en-us/workspace/camera.md) -- CameraMinZoomDistance, CameraMaxZoomDistance, DevCameraOcclusionMode, CameraSubject

### Secondary (MEDIUM confidence)
- [Roblox DevForum: Designing UI Tips](https://devforum.roblox.com/t/designing-ui-tips-and-best-practices/3074034) -- responsive design with Scale-based UDim2
- [Roblox DevForum: GUI scaling for all devices](https://devforum.roblox.com/t/simplest-way-to-make-your-gui-fit-to-all-devices/1413727) -- UIAspectRatioConstraint, Scale vs Offset guidance
- [Roblox DevForum: First/Third person toggle](https://devforum.roblox.com/t/first-person-third-person-toggle-camera-from-button/2926051) -- CameraMinZoomDistance pattern
- [Roblox DevForum: Spectate after death](https://devforum.roblox.com/t/changing-camera-subject-after-a-player-dies-for-spectate/1931143) -- CameraSubject spectate pattern
- [Roblox Font Enum](https://create.roblox.com/docs/reference/engine/enums/Font) -- Enum.Font.Code is stable, Gotham deprecated

### Tertiary (LOW confidence)
- None -- all findings verified against codebase or official docs

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH -- all built-in Roblox APIs, no external dependencies needed
- Architecture: HIGH -- follows exact same Controller pattern used in 4 prior phases
- Pitfalls: HIGH -- identified through codebase analysis (scroll conflict, mobile button overlap, remote data gaps) and Roblox DevForum patterns
- Camera system: HIGH -- verified against official Roblox camera documentation
- Killfeed/Scoreboard data: MEDIUM -- requires new server-side remotes and tracking, well-understood pattern but involves cross-service changes

**Research date:** 2026-02-24
**Valid until:** 2026-03-24 (stable domain -- Roblox UI and Camera APIs change slowly)
