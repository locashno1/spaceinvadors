--!strict
--[[
	EnvironmentService.luau
	Programmatically constructs the entire space station environment.

	Builds the floating rectangular station with three functional zones
	(spawn, shop, combat), blast door, space skybox, neon accents, and
	distant decorative objects. All geometry is code-generated for full
	Git version control via Rojo.

	Requirements: ENV-01 (station), ENV-02 (skybox), ENV-03 (neon art),
	ENV-04 (tactical positions), ENV-05 (shop area), ENV-06 (spawn zone)
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local EnvironmentService = {}

-- References set during OnInit
local _mapFolder: Folder = nil :: any
local _skyboxFolder: Folder = nil :: any

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Build the entire station environment synchronously.
	Called by Loader during server bootstrap (Phase 1 pattern).
]]
function EnvironmentService:OnInit()
	self:_configureLighting()

	-- Create top-level folders
	_mapFolder = Instance.new("Folder")
	_mapFolder.Name = "Map"
	_mapFolder.Parent = workspace

	_skyboxFolder = Instance.new("Folder")
	_skyboxFolder.Name = "Skybox"
	_skyboxFolder.Parent = workspace

	-- Build station geometry
	self:_buildStationBase()
	self:_buildExterior()

	-- Build functional zones
	self:_buildSpawnZone()
	self:_buildShopZone()
	self:_buildCombatZone()
	self:_buildBlastDoor()

	print("[EnvironmentService] Station environment built")
end

--[[
	OnStart: No async startup needed for environment.
]]
function EnvironmentService:OnStart()
	-- Intentionally empty
end

----------------------------------------------------------------------
-- Lighting & Skybox
----------------------------------------------------------------------

--[[
	_configureLighting: Set up space lighting, sky, atmosphere, and post-processing.
	Future technology, zero ambient, midnight, no sun/moon. Subtle bloom for neon glow.
]]
function EnvironmentService:_configureLighting()
	Lighting.Technology = Enum.Technology.Future
	Lighting.Ambient = Color3.fromRGB(0, 0, 0)
	Lighting.OutdoorAmbient = Color3.fromRGB(10, 5, 15) -- Very faint purple
	Lighting.Brightness = 0
	Lighting.ClockTime = 0 -- Midnight (no sun)
	Lighting.GlobalShadows = true
	Lighting.EnvironmentDiffuseScale = 0
	Lighting.EnvironmentSpecularScale = 0

	-- Sky (space skybox with stars)
	local sky = Instance.new("Sky")
	sky.StarCount = GameConfig.SKYBOX.STAR_COUNT
	sky.CelestialBodiesShown = false -- No sun/moon

	-- Apply skybox textures if non-placeholder
	local textures = {
		SkyboxBk = GameConfig.SKYBOX.TEXTURE_BK,
		SkyboxDn = GameConfig.SKYBOX.TEXTURE_DN,
		SkyboxFt = GameConfig.SKYBOX.TEXTURE_FT,
		SkyboxLf = GameConfig.SKYBOX.TEXTURE_LF,
		SkyboxRt = GameConfig.SKYBOX.TEXTURE_RT,
		SkyboxUp = GameConfig.SKYBOX.TEXTURE_UP,
	}
	for prop, id in textures do
		if id ~= "rbxassetid://0" then
			(sky :: any)[prop] = id
		end
	end
	sky.Parent = Lighting

	-- Atmosphere (minimal for space vacuum)
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0
	atmosphere.Offset = 0
	atmosphere.Color = Color3.fromRGB(20, 0, 40) -- Faint purple
	atmosphere.Decay = Color3.fromRGB(10, 0, 20)
	atmosphere.Glare = 0
	atmosphere.Haze = 0
	atmosphere.Parent = Lighting

	-- Bloom (makes Neon material glow -- subtle per user decision)
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.4
	bloom.Size = 24
	bloom.Threshold = 0.8
	bloom.Parent = Lighting

	-- Color correction (synthwave mood)
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Brightness = 0.05
	cc.Contrast = 0.15
	cc.Saturation = 0.2
	cc.TintColor = Color3.fromRGB(230, 200, 255) -- Slight purple tint
	cc.Parent = Lighting
end

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

--[[
	_createPart: Creates an Anchored Part with SmoothPlastic material.
	Applies all provided properties from the table. Smooth top/bottom surfaces.
]]
function EnvironmentService:_createPart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(part :: any)[key] = value
	end
	return part
end

--[[
	_createNeonStrip: Creates a thin Neon material Part with a PointLight.
	Used for all glowing accent lines throughout the station.
]]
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
	strip.TopSurface = Enum.SurfaceType.Smooth
	strip.BottomSurface = Enum.SurfaceType.Smooth
	strip.Parent = config.parent

	local light = Instance.new("PointLight")
	light.Color = config.color
	light.Brightness = config.brightness or GameConfig.NEON_STRIP.LIGHT_BRIGHTNESS
	light.Range = config.range or GameConfig.NEON_STRIP.LIGHT_RANGE
	light.Shadows = false -- Performance: shadows off for accent lights
	light.Parent = strip

	return strip
end

----------------------------------------------------------------------
-- Station Base
----------------------------------------------------------------------

--[[
	_buildStationBase: Creates the main rectangular floor platform,
	side walls, back wall, and neon edge strips along wall-floor junctions.
]]
function EnvironmentService:_buildStationBase()
	local S = GameConfig.STATION
	local C = GameConfig.COLORS
	local T = GameConfig.NEON_STRIP.THICKNESS

	-- Main floor
	self:_createPart({
		Name = "Floor",
		Size = Vector3.new(S.WIDTH, S.FLOOR_THICKNESS, S.LENGTH),
		Position = Vector3.new(0, 0, 0),
		Color = C.FLOOR,
		Parent = _mapFolder,
	})

	-- Left wall (full station length, on -X side)
	local wallY = S.WALL_HEIGHT / 2 + S.FLOOR_THICKNESS / 2
	self:_createPart({
		Name = "WallLeft",
		Size = Vector3.new(S.WALL_THICKNESS, S.WALL_HEIGHT, S.LENGTH),
		Position = Vector3.new(-(S.WIDTH / 2 + S.WALL_THICKNESS / 2), wallY, 0),
		Color = C.WALL,
		Parent = _mapFolder,
	})

	-- Right wall (full station length, on +X side)
	self:_createPart({
		Name = "WallRight",
		Size = Vector3.new(S.WALL_THICKNESS, S.WALL_HEIGHT, S.LENGTH),
		Position = Vector3.new(S.WIDTH / 2 + S.WALL_THICKNESS / 2, wallY, 0),
		Color = C.WALL,
		Parent = _mapFolder,
	})

	-- Back wall (behind spawn zone, at +Z end)
	self:_createPart({
		Name = "WallBack",
		Size = Vector3.new(S.WIDTH + S.WALL_THICKNESS * 2, S.WALL_HEIGHT, S.WALL_THICKNESS),
		Position = Vector3.new(0, wallY, S.LENGTH / 2 + S.WALL_THICKNESS / 2),
		Color = C.WALL,
		Parent = _mapFolder,
	})

	-- Neon edge strips along wall-floor junctions (alternating cyan/magenta)
	local floorTop = S.FLOOR_THICKNESS / 2
	local stripY = floorTop + T / 2

	-- Left wall-floor junction strip (cyan)
	self:_createNeonStrip({
		position = Vector3.new(-(S.WIDTH / 2) + T / 2, stripY, 0),
		size = Vector3.new(T, T, S.LENGTH),
		color = C.CYAN,
		parent = _mapFolder,
	})

	-- Right wall-floor junction strip (magenta)
	self:_createNeonStrip({
		position = Vector3.new(S.WIDTH / 2 - T / 2, stripY, 0),
		size = Vector3.new(T, T, S.LENGTH),
		color = C.MAGENTA,
		parent = _mapFolder,
	})

	-- Back wall-floor junction strip (cyan)
	self:_createNeonStrip({
		position = Vector3.new(0, stripY, S.LENGTH / 2 - T / 2),
		size = Vector3.new(S.WIDTH, T, T),
		color = C.CYAN,
		parent = _mapFolder,
	})
end

----------------------------------------------------------------------
-- Exterior
----------------------------------------------------------------------

--[[
	_buildExterior: Creates hull underside, distant decorative planets,
	and scattered asteroids to fill the space around the station.
]]
function EnvironmentService:_buildExterior()
	local S = GameConfig.STATION
	local C = GameConfig.COLORS

	-- Hull underside (slightly larger than floor, darker)
	self:_createPart({
		Name = "HullUnderside",
		Size = Vector3.new(S.WIDTH + 8, 2, S.LENGTH + 8),
		Position = Vector3.new(0, -(S.FLOOR_THICKNESS / 2 + 1), 0),
		Color = C.HULL,
		Parent = _mapFolder,
	})

	-- Hull side panels (angled visual detail)
	self:_createPart({
		Name = "HullPanelLeft",
		Size = Vector3.new(4, 3, S.LENGTH + 4),
		Position = Vector3.new(-(S.WIDTH / 2 + 4), -(S.FLOOR_THICKNESS / 2 + 1.5), 0),
		Color = C.HULL,
		Parent = _mapFolder,
	})

	self:_createPart({
		Name = "HullPanelRight",
		Size = Vector3.new(4, 3, S.LENGTH + 4),
		Position = Vector3.new(S.WIDTH / 2 + 4, -(S.FLOOR_THICKNESS / 2 + 1.5), 0),
		Color = C.HULL,
		Parent = _mapFolder,
	})

	-- Distant decorative planets
	-- Gas giant (orange/red, far away)
	local gasGiant = Instance.new("Part")
	gasGiant.Name = "PlanetGasGiant"
	gasGiant.Shape = Enum.PartType.Ball
	gasGiant.Anchored = true
	gasGiant.CanCollide = false
	gasGiant.Material = Enum.Material.SmoothPlastic
	gasGiant.Color = Color3.fromRGB(200, 100, 40)
	gasGiant.Size = Vector3.new(400, 400, 400)
	gasGiant.Position = Vector3.new(-2000, 500, -2500)
	gasGiant.Parent = _skyboxFolder

	-- Ice world (blue, medium distance)
	local iceWorld = Instance.new("Part")
	iceWorld.Name = "PlanetIceWorld"
	iceWorld.Shape = Enum.PartType.Ball
	iceWorld.Anchored = true
	iceWorld.CanCollide = false
	iceWorld.Material = Enum.Material.SmoothPlastic
	iceWorld.Color = Color3.fromRGB(80, 140, 220)
	iceWorld.Size = Vector3.new(250, 250, 250)
	iceWorld.Position = Vector3.new(1500, -200, 2000)
	iceWorld.Parent = _skyboxFolder

	-- Small gray moon
	local moon = Instance.new("Part")
	moon.Name = "PlanetMoon"
	moon.Shape = Enum.PartType.Ball
	moon.Anchored = true
	moon.CanCollide = false
	moon.Material = Enum.Material.SmoothPlastic
	moon.Color = Color3.fromRGB(120, 115, 110)
	moon.Size = Vector3.new(80, 80, 80)
	moon.Position = Vector3.new(800, 1000, -1200)
	moon.Parent = _skyboxFolder

	-- Scattered asteroids (5-8 small dark gray rocks at various distances)
	local asteroidPositions = {
		Vector3.new(300, 50, -350),
		Vector3.new(-250, -80, 400),
		Vector3.new(450, 120, 200),
		Vector3.new(-400, -30, -300),
		Vector3.new(200, -120, -450),
		Vector3.new(-350, 90, -200),
	}

	for i, pos in asteroidPositions do
		local size = math.random(8, 20)
		local asteroid = Instance.new("Part")
		asteroid.Name = "Asteroid" .. i
		asteroid.Anchored = true
		asteroid.CanCollide = false
		asteroid.Material = Enum.Material.SmoothPlastic
		asteroid.Color = Color3.fromRGB(60, 55, 50)
		asteroid.Size = Vector3.new(size, size * 0.7, size * 0.9)
		asteroid.Position = pos
		asteroid.CFrame = CFrame.new(pos) * CFrame.Angles(
			math.rad(math.random(0, 360)),
			math.rad(math.random(0, 360)),
			math.rad(math.random(0, 360))
		)
		asteroid.Parent = _skyboxFolder
	end
end

----------------------------------------------------------------------
-- Zone Builders
----------------------------------------------------------------------

-- Layout reference:
-- Station Z: -140 (front/combat) to +140 (back/spawn)
-- Blast door at Z ~ +60 (boundary between spawn and combat)
-- Spawn zone: Z +60 to +140 (back 80 studs)
-- Combat zone: Z -140 to +60 (front ~200 studs, largest zone)
-- Shop zone: Enclosed room branching off +X side of spawn area
-- Floor top surface at Y = FLOOR_THICKNESS / 2 = 2

--[[
	_buildSpawnZone: Creates the safe spawn area at the back of the station.
	Zone: Z +60 to +140, full station width.
	Includes SpawnLocation with ForceField, enclosing walls, neon accents.
]]
function EnvironmentService:_buildSpawnZone()
	local S = GameConfig.STATION
	local C = GameConfig.COLORS
	local T = GameConfig.NEON_STRIP.THICKNESS

	local spawnFolder = Instance.new("Folder")
	spawnFolder.Name = "SpawnZone"
	spawnFolder.Parent = _mapFolder

	local floorTop = S.FLOOR_THICKNESS / 2
	local wallY = S.WALL_HEIGHT / 2 + floorTop

	-- Spawn zone center Z
	local spawnCenterZ = 100 -- Center of the 80-stud spawn zone (+60 to +140)

	-- Left inner wall (partial, leaves gap for shop door on +X side)
	self:_createPart({
		Name = "SpawnWallLeft",
		Size = Vector3.new(S.WALL_THICKNESS, S.WALL_HEIGHT, 80),
		Position = Vector3.new(-40, wallY, spawnCenterZ),
		Color = C.WALL,
		Parent = spawnFolder,
	})

	-- Right inner wall (partial, leaves gap where shop entrance is)
	self:_createPart({
		Name = "SpawnWallRight",
		Size = Vector3.new(S.WALL_THICKNESS, S.WALL_HEIGHT, 80),
		Position = Vector3.new(40, wallY, spawnCenterZ),
		Color = C.WALL,
		Parent = spawnFolder,
	})

	-- SpawnLocation: Anchored, Neon, Cyan, at center of spawn area
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "SpawnPoint"
	spawn.Anchored = true
	spawn.Material = Enum.Material.Neon
	spawn.Color = C.CYAN
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.Position = Vector3.new(0, floorTop + 0.5, spawnCenterZ)
	spawn.Neutral = true -- Any team can spawn
	spawn.Duration = 10 -- 10s ForceField on spawn
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.BottomSurface = Enum.SurfaceType.Smooth
	spawn.Parent = spawnFolder

	-- Neon accent strips along spawn zone walls (cyan and purple)
	-- Left wall strip
	self:_createNeonStrip({
		position = Vector3.new(-40 + S.WALL_THICKNESS / 2 + T / 2, floorTop + T / 2, spawnCenterZ),
		size = Vector3.new(T, T, 80),
		color = C.CYAN,
		parent = spawnFolder,
	})

	-- Right wall strip
	self:_createNeonStrip({
		position = Vector3.new(40 - S.WALL_THICKNESS / 2 - T / 2, floorTop + T / 2, spawnCenterZ),
		size = Vector3.new(T, T, 80),
		color = C.PURPLE,
		parent = spawnFolder,
	})

	-- Back wall top strip (purple)
	self:_createNeonStrip({
		position = Vector3.new(0, wallY + S.WALL_HEIGHT / 2 - T / 2, S.LENGTH / 2),
		size = Vector3.new(80, T, T),
		color = C.PURPLE,
		parent = spawnFolder,
	})

	-- Mid-height wall accent strips (cyan)
	self:_createNeonStrip({
		position = Vector3.new(-40 + S.WALL_THICKNESS / 2 + T / 2, wallY, spawnCenterZ),
		size = Vector3.new(T, T, 80),
		color = C.CYAN,
		parent = spawnFolder,
	})

	self:_createNeonStrip({
		position = Vector3.new(40 - S.WALL_THICKNESS / 2 - T / 2, wallY, spawnCenterZ),
		size = Vector3.new(T, T, 80),
		color = C.CYAN,
		parent = spawnFolder,
	})

	-- PointLights on walls for general illumination
	local lightLeft = Instance.new("PointLight")
	lightLeft.Color = C.CYAN
	lightLeft.Brightness = 0.8
	lightLeft.Range = 30
	lightLeft.Shadows = false
	lightLeft.Parent = spawnFolder:FindFirstChild("SpawnWallLeft")

	local lightRight = Instance.new("PointLight")
	lightRight.Color = C.PURPLE
	lightRight.Brightness = 0.8
	lightRight.Range = 30
	lightRight.Shadows = false
	lightRight.Parent = spawnFolder:FindFirstChild("SpawnWallRight")
end

--[[
	_buildShopZone: Creates the enclosed shop room off to the side.
	Room offset to +X direction from spawn zone, ~30x40 studs.
	Includes door frame, counter, NPC placeholder with BillboardGui label.
]]
function EnvironmentService:_buildShopZone()
	local S = GameConfig.STATION
	local C = GameConfig.COLORS
	local T = GameConfig.NEON_STRIP.THICKNESS

	local shopFolder = Instance.new("Folder")
	shopFolder.Name = "ShopZone"
	shopFolder.Parent = _mapFolder

	local floorTop = S.FLOOR_THICKNESS / 2
	local wallY = S.WALL_HEIGHT / 2 + floorTop

	-- Shop room dimensions
	local shopWidth = 30
	local shopDepth = 40
	-- Position: adjacent to spawn zone's +X wall at Z ~100
	local shopCenterX = 40 + shopWidth / 2 -- Just outside the spawn inner wall
	local shopCenterZ = 100

	-- Shop floor (slightly elevated for visual distinction)
	self:_createPart({
		Name = "ShopFloor",
		Size = Vector3.new(shopWidth, S.FLOOR_THICKNESS, shopDepth),
		Position = Vector3.new(shopCenterX, 0, shopCenterZ),
		Color = Color3.fromRGB(35, 32, 48), -- Slightly different shade
		Parent = shopFolder,
	})

	-- Shop walls (four walls with a door gap in the -X wall)
	-- Back wall (+Z side)
	self:_createPart({
		Name = "ShopWallBack",
		Size = Vector3.new(shopWidth, S.WALL_HEIGHT, S.WALL_THICKNESS),
		Position = Vector3.new(shopCenterX, wallY, shopCenterZ + shopDepth / 2),
		Color = C.WALL,
		Parent = shopFolder,
	})

	-- Front wall (-Z side)
	self:_createPart({
		Name = "ShopWallFront",
		Size = Vector3.new(shopWidth, S.WALL_HEIGHT, S.WALL_THICKNESS),
		Position = Vector3.new(shopCenterX, wallY, shopCenterZ - shopDepth / 2),
		Color = C.WALL,
		Parent = shopFolder,
	})

	-- Right wall (+X side, full)
	self:_createPart({
		Name = "ShopWallRight",
		Size = Vector3.new(S.WALL_THICKNESS, S.WALL_HEIGHT, shopDepth),
		Position = Vector3.new(shopCenterX + shopWidth / 2, wallY, shopCenterZ),
		Color = C.WALL,
		Parent = shopFolder,
	})

	-- Left wall (-X side, split with door gap)
	-- Door is 6 studs wide, 10 studs tall, centered vertically from floor
	local doorWidth = 6
	local doorHeight = 10
	local leftWallX = shopCenterX - shopWidth / 2

	-- Left wall section above door
	self:_createPart({
		Name = "ShopWallLeftAbove",
		Size = Vector3.new(S.WALL_THICKNESS, S.WALL_HEIGHT - doorHeight, shopDepth),
		Position = Vector3.new(leftWallX, floorTop + doorHeight + (S.WALL_HEIGHT - doorHeight) / 2, shopCenterZ),
		Color = C.WALL,
		Parent = shopFolder,
	})

	-- Left wall section below-left of door (Z > door center)
	local doorZ = shopCenterZ
	local sectionLength = (shopDepth - doorWidth) / 2
	self:_createPart({
		Name = "ShopWallLeftBack",
		Size = Vector3.new(S.WALL_THICKNESS, doorHeight, sectionLength),
		Position = Vector3.new(leftWallX, floorTop + doorHeight / 2, doorZ + doorWidth / 2 + sectionLength / 2),
		Color = C.WALL,
		Parent = shopFolder,
	})

	-- Left wall section below-right of door (Z < door center)
	self:_createPart({
		Name = "ShopWallLeftFront",
		Size = Vector3.new(S.WALL_THICKNESS, doorHeight, sectionLength),
		Position = Vector3.new(leftWallX, floorTop + doorHeight / 2, doorZ - doorWidth / 2 - sectionLength / 2),
		Color = C.WALL,
		Parent = shopFolder,
	})

	-- Door frame (Neon magenta, around the opening for visual emphasis)
	-- Top frame
	self:_createNeonStrip({
		position = Vector3.new(leftWallX, floorTop + doorHeight + T / 2, doorZ),
		size = Vector3.new(S.WALL_THICKNESS + 0.5, T, doorWidth + 1),
		color = C.MAGENTA,
		parent = shopFolder,
	})

	-- Left door frame pillar
	self:_createNeonStrip({
		position = Vector3.new(leftWallX, floorTop + doorHeight / 2, doorZ + doorWidth / 2 + T / 2),
		size = Vector3.new(S.WALL_THICKNESS + 0.5, doorHeight, T),
		color = C.MAGENTA,
		parent = shopFolder,
		brightness = 1.5,
		range = 10,
	})

	-- Right door frame pillar
	self:_createNeonStrip({
		position = Vector3.new(leftWallX, floorTop + doorHeight / 2, doorZ - doorWidth / 2 - T / 2),
		size = Vector3.new(S.WALL_THICKNESS + 0.5, doorHeight, T),
		color = C.MAGENTA,
		parent = shopFolder,
		brightness = 1.5,
		range = 10,
	})

	-- Ceiling
	self:_createPart({
		Name = "ShopCeiling",
		Size = Vector3.new(shopWidth, S.WALL_THICKNESS, shopDepth),
		Position = Vector3.new(shopCenterX, floorTop + S.WALL_HEIGHT + S.WALL_THICKNESS / 2, shopCenterZ),
		Color = Color3.fromRGB(28, 25, 35),
		Parent = shopFolder,
	})

	-- Counter (8x3x1 stud block inside shop room)
	local counterY = floorTop + 1.5 -- Half counter height above floor
	self:_createPart({
		Name = "Counter",
		Size = Vector3.new(8, 3, 1),
		Position = Vector3.new(shopCenterX, counterY, shopCenterZ + 5),
		Color = C.PLATFORM,
		Parent = shopFolder,
	})

	-- Counter neon strip along front edge
	self:_createNeonStrip({
		position = Vector3.new(shopCenterX, counterY + 1.5 - T / 2, shopCenterZ + 5 - 0.5 - T / 2),
		size = Vector3.new(8, T, T),
		color = C.CYAN,
		parent = shopFolder,
	})

	-- NPC Placeholder (Part behind counter with BillboardGui label)
	local npcPart = self:_createPart({
		Name = "NPCPlaceholder",
		Size = Vector3.new(2, 5, 2),
		Position = Vector3.new(shopCenterX, floorTop + 2.5, shopCenterZ + 8),
		Color = Color3.fromRGB(100, 100, 100),
		Parent = shopFolder,
	})

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Label"
	billboard.Size = UDim2.new(4, 0, 1, 0)
	billboard.StudsOffset = Vector3.new(0, 3, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = npcPart

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = "Weapon Shop"
	label.TextColor3 = C.CYAN
	label.TextScaled = true
	label.Font = Enum.Font.SciFi
	label.Parent = billboard

	-- Interior neon accents: magenta strips along ceiling edges
	self:_createNeonStrip({
		position = Vector3.new(shopCenterX + shopWidth / 2 - T / 2, floorTop + S.WALL_HEIGHT - T / 2, shopCenterZ),
		size = Vector3.new(T, T, shopDepth),
		color = C.MAGENTA,
		parent = shopFolder,
	})

	self:_createNeonStrip({
		position = Vector3.new(shopCenterX - shopWidth / 2 + T / 2, floorTop + S.WALL_HEIGHT - T / 2, shopCenterZ),
		size = Vector3.new(T, T, shopDepth),
		color = C.MAGENTA,
		parent = shopFolder,
	})

	self:_createNeonStrip({
		position = Vector3.new(shopCenterX, floorTop + S.WALL_HEIGHT - T / 2, shopCenterZ + shopDepth / 2 - T / 2),
		size = Vector3.new(shopWidth, T, T),
		color = C.MAGENTA,
		parent = shopFolder,
	})

	-- Interior PointLight for shop glow
	local shopLight = Instance.new("PointLight")
	shopLight.Color = C.MAGENTA
	shopLight.Brightness = 1
	shopLight.Range = 25
	shopLight.Shadows = false
	shopLight.Parent = shopFolder:FindFirstChild("ShopCeiling")
end

--[[
	_buildCombatZone: Creates the main combat area at the front of the station.
	Zone: Z -140 to +60, full station width (~160x200 studs).
	Includes elevated walkways with ramps, cover walls, railings, and neon accents.
]]
function EnvironmentService:_buildCombatZone()
	local S = GameConfig.STATION
	local C = GameConfig.COLORS
	local T = GameConfig.NEON_STRIP.THICKNESS

	local combatFolder = Instance.new("Folder")
	combatFolder.Name = "CombatZone"
	combatFolder.Parent = _mapFolder

	local floorTop = S.FLOOR_THICKNESS / 2

	-- Combat zone center
	local combatCenterZ = -40 -- Center of the ~200-stud combat zone (-140 to +60)

	-- Side railings (low barriers, ~4 studs tall) along left and right edges
	local railHeight = 4
	local railY = floorTop + railHeight / 2

	self:_createPart({
		Name = "RailingLeft",
		Size = Vector3.new(2, railHeight, 200),
		Position = Vector3.new(-(S.WIDTH / 2 - 1), railY, combatCenterZ),
		Color = C.WALL,
		Parent = combatFolder,
	})

	self:_createPart({
		Name = "RailingRight",
		Size = Vector3.new(2, railHeight, 200),
		Position = Vector3.new(S.WIDTH / 2 - 1, railY, combatCenterZ),
		Color = C.WALL,
		Parent = combatFolder,
	})

	-- Neon strips on top of railings
	self:_createNeonStrip({
		position = Vector3.new(-(S.WIDTH / 2 - 1), floorTop + railHeight + T / 2, combatCenterZ),
		size = Vector3.new(2, T, 200),
		color = C.PURPLE,
		parent = combatFolder,
	})

	self:_createNeonStrip({
		position = Vector3.new(S.WIDTH / 2 - 1, floorTop + railHeight + T / 2, combatCenterZ),
		size = Vector3.new(2, T, 200),
		color = C.CYAN,
		parent = combatFolder,
	})

	-- ======================================
	-- Elevated walkways (2nd level, Y = 10 above floor)
	-- ======================================
	local walkwayHeight = 10 -- 10 studs above ground floor
	local walkwayWidth = 8
	local walkwayLength = 60
	local walkwayY = floorTop + walkwayHeight
	local walkwayZ = 0 -- Center of walkways along Z

	-- Left walkway
	self:_createPart({
		Name = "WalkwayLeft",
		Size = Vector3.new(walkwayWidth, 1, walkwayLength),
		Position = Vector3.new(-(S.WIDTH / 2 - walkwayWidth / 2 - 4), walkwayY, walkwayZ),
		Color = C.PLATFORM,
		Parent = combatFolder,
	})

	-- Right walkway
	self:_createPart({
		Name = "WalkwayRight",
		Size = Vector3.new(walkwayWidth, 1, walkwayLength),
		Position = Vector3.new(S.WIDTH / 2 - walkwayWidth / 2 - 4, walkwayY, walkwayZ),
		Color = C.PLATFORM,
		Parent = combatFolder,
	})

	-- Neon strips along walkway edges (cyan and purple alternating)
	local leftWalkX = -(S.WIDTH / 2 - walkwayWidth / 2 - 4)
	local rightWalkX = S.WIDTH / 2 - walkwayWidth / 2 - 4

	-- Left walkway inner edge strip (cyan)
	self:_createNeonStrip({
		position = Vector3.new(leftWalkX + walkwayWidth / 2 - T / 2, walkwayY + 0.5 + T / 2, walkwayZ),
		size = Vector3.new(T, T, walkwayLength),
		color = C.CYAN,
		parent = combatFolder,
	})

	-- Right walkway inner edge strip (purple)
	self:_createNeonStrip({
		position = Vector3.new(rightWalkX - walkwayWidth / 2 + T / 2, walkwayY + 0.5 + T / 2, walkwayZ),
		size = Vector3.new(T, T, walkwayLength),
		color = C.PURPLE,
		parent = combatFolder,
	})

	-- ======================================
	-- Ramps (WedgePart ramps connecting ground to walkways)
	-- ======================================
	-- Ramps at the back end of each walkway (closest to spawn/blast door)
	local rampLength = 20
	local rampHeight = walkwayHeight -- 10 studs
	local rampWidth = walkwayWidth -- 8 studs
	local rampZ = walkwayZ + walkwayLength / 2 + rampLength / 2 -- Just behind the walkway

	-- Left ramp (slopes up toward -Z direction, i.e., walking from back toward front goes up)
	local leftRamp = Instance.new("Part")
	leftRamp.Name = "RampLeft"
	leftRamp.Shape = Enum.PartType.Wedge
	leftRamp.Anchored = true
	leftRamp.Material = Enum.Material.SmoothPlastic
	leftRamp.Color = C.PLATFORM
	leftRamp.Size = Vector3.new(rampWidth, rampHeight, rampLength)
	leftRamp.TopSurface = Enum.SurfaceType.Smooth
	leftRamp.BottomSurface = Enum.SurfaceType.Smooth
	-- WedgePart slopes: thin edge points in +Z (local), thick edge in -Z (local)
	-- We want the top (thick) at front (low Z) and bottom (thin) at back (high Z)
	-- Rotate 180 degrees around Y so slope goes from high Z (ground) up to low Z (walkway)
	leftRamp.CFrame = CFrame.new(leftWalkX, floorTop + rampHeight / 2, rampZ) * CFrame.Angles(0, math.rad(180), 0)
	leftRamp.Parent = combatFolder

	-- Right ramp
	local rightRamp = Instance.new("Part")
	rightRamp.Name = "RampRight"
	rightRamp.Shape = Enum.PartType.Wedge
	rightRamp.Anchored = true
	rightRamp.Material = Enum.Material.SmoothPlastic
	rightRamp.Color = C.PLATFORM
	rightRamp.Size = Vector3.new(rampWidth, rampHeight, rampLength)
	rightRamp.TopSurface = Enum.SurfaceType.Smooth
	rightRamp.BottomSurface = Enum.SurfaceType.Smooth
	rightRamp.CFrame = CFrame.new(rightWalkX, floorTop + rampHeight / 2, rampZ) * CFrame.Angles(0, math.rad(180), 0)
	rightRamp.Parent = combatFolder

	-- ======================================
	-- Walkway railings (low barriers along outer edges, 2 studs tall)
	-- ======================================
	local walkRailHeight = 2

	-- Left walkway outer railing
	self:_createPart({
		Name = "WalkwayRailLeft",
		Size = Vector3.new(1, walkRailHeight, walkwayLength),
		Position = Vector3.new(leftWalkX - walkwayWidth / 2 + 0.5, walkwayY + 0.5 + walkRailHeight / 2, walkwayZ),
		Color = C.WALL,
		Parent = combatFolder,
	})

	-- Right walkway outer railing
	self:_createPart({
		Name = "WalkwayRailRight",
		Size = Vector3.new(1, walkRailHeight, walkwayLength),
		Position = Vector3.new(rightWalkX + walkwayWidth / 2 - 0.5, walkwayY + 0.5 + walkRailHeight / 2, walkwayZ),
		Color = C.WALL,
		Parent = combatFolder,
	})

	-- Neon strips on walkway railings
	self:_createNeonStrip({
		position = Vector3.new(leftWalkX - walkwayWidth / 2 + 0.5, walkwayY + 0.5 + walkRailHeight + T / 2, walkwayZ),
		size = Vector3.new(1, T, walkwayLength),
		color = C.PURPLE,
		parent = combatFolder,
	})

	self:_createNeonStrip({
		position = Vector3.new(rightWalkX + walkwayWidth / 2 - 0.5, walkwayY + 0.5 + walkRailHeight + T / 2, walkwayZ),
		size = Vector3.new(1, T, walkwayLength),
		color = C.CYAN,
		parent = combatFolder,
	})

	-- ======================================
	-- Cover walls (4-6 low blocks scattered on ground floor)
	-- ======================================
	local coverPositions = {
		{ pos = Vector3.new(-20, floorTop + 2, -30), size = Vector3.new(6, 4, 2), color = C.COVER },
		{ pos = Vector3.new(25, floorTop + 2, -60), size = Vector3.new(6, 4, 2), color = C.COVER },
		{ pos = Vector3.new(-35, floorTop + 2, -80), size = Vector3.new(6, 4, 2), color = C.COVER },
		{ pos = Vector3.new(10, floorTop + 2, -100), size = Vector3.new(6, 4, 2), color = C.COVER },
		{ pos = Vector3.new(40, floorTop + 2, -20), size = Vector3.new(2, 4, 6), color = C.COVER },
		{ pos = Vector3.new(-50, floorTop + 2, -110), size = Vector3.new(6, 4, 2), color = C.COVER },
	}

	for i, cover in coverPositions do
		local coverPart = self:_createPart({
			Name = "Cover" .. i,
			Size = cover.size,
			Position = cover.pos,
			Color = cover.color,
			Parent = combatFolder,
		})

		-- Thin neon strip along top edge of each cover
		self:_createNeonStrip({
			position = cover.pos + Vector3.new(0, 2 + T / 2, 0),
			size = Vector3.new(cover.size.X, T, cover.size.Z),
			color = if i % 2 == 0 then C.CYAN else C.PURPLE,
			parent = combatFolder,
		})
	end
end

--[[
	_buildBlastDoor: Creates the blast door/airlock between spawn and combat zones.
	Positioned at Z ~ +60 (boundary between spawn and combat).
	Includes frame pillars, crossbeam, energy barrier, and neon warning strips.
]]
function EnvironmentService:_buildBlastDoor()
	local S = GameConfig.STATION
	local C = GameConfig.COLORS
	local T = GameConfig.NEON_STRIP.THICKNESS

	local doorFolder = Instance.new("Folder")
	doorFolder.Name = "BlastDoor"
	doorFolder.Parent = _mapFolder

	local floorTop = S.FLOOR_THICKNESS / 2
	local doorZ = 60 -- Boundary between spawn and combat zones

	-- Door opening dimensions
	local doorOpeningWidth = 16
	local doorOpeningHeight = 14
	local pillarWidth = 3
	local pillarHeight = 16
	local pillarDepth = 3

	-- Left pillar
	self:_createPart({
		Name = "PillarLeft",
		Size = Vector3.new(pillarWidth, pillarHeight, pillarDepth),
		Position = Vector3.new(-(doorOpeningWidth / 2 + pillarWidth / 2), floorTop + pillarHeight / 2, doorZ),
		Color = C.WALL,
		Parent = doorFolder,
	})

	-- Right pillar
	self:_createPart({
		Name = "PillarRight",
		Size = Vector3.new(pillarWidth, pillarHeight, pillarDepth),
		Position = Vector3.new(doorOpeningWidth / 2 + pillarWidth / 2, floorTop + pillarHeight / 2, doorZ),
		Color = C.WALL,
		Parent = doorFolder,
	})

	-- Top crossbeam connecting the pillars
	local crossbeamWidth = doorOpeningWidth + pillarWidth * 2
	self:_createPart({
		Name = "Crossbeam",
		Size = Vector3.new(crossbeamWidth, 2, pillarDepth),
		Position = Vector3.new(0, floorTop + pillarHeight + 1, doorZ),
		Color = C.WALL,
		Parent = doorFolder,
	})

	-- Energy barrier/door panel (semi-transparent, Neon, cyan)
	-- Represents the airlock gate. Static open position in Phase 2.
	-- Phase 3 will add TweenService animation.
	local barrier = self:_createPart({
		Name = "EnergyBarrier",
		Size = Vector3.new(doorOpeningWidth, doorOpeningHeight, 1),
		Position = Vector3.new(0, floorTop + doorOpeningHeight / 2, doorZ),
		Color = C.CYAN,
		Material = Enum.Material.Neon,
		Transparency = 0.3,
		CanCollide = false, -- Players can walk through (static open)
		Parent = doorFolder,
	})

	-- Neon warning strips flanking the door frame on the combat-zone side (-Z side)
	-- Left warning strip (magenta)
	self:_createNeonStrip({
		position = Vector3.new(-(doorOpeningWidth / 2 + pillarWidth / 2), floorTop + pillarHeight / 2, doorZ - pillarDepth / 2 - T / 2),
		size = Vector3.new(pillarWidth, pillarHeight, T),
		color = C.MAGENTA,
		parent = doorFolder,
		brightness = 1.5,
		range = 12,
	})

	-- Right warning strip (magenta)
	self:_createNeonStrip({
		position = Vector3.new(doorOpeningWidth / 2 + pillarWidth / 2, floorTop + pillarHeight / 2, doorZ - pillarDepth / 2 - T / 2),
		size = Vector3.new(pillarWidth, pillarHeight, T),
		color = C.MAGENTA,
		parent = doorFolder,
		brightness = 1.5,
		range = 12,
	})

	-- SurfaceLights on the frame pillars facing outward for dramatic lighting
	local surfaceLightLeft = Instance.new("SurfaceLight")
	surfaceLightLeft.Color = C.CYAN
	surfaceLightLeft.Brightness = 1
	surfaceLightLeft.Range = 20
	surfaceLightLeft.Face = Enum.NormalId.Front -- Faces -Z (toward combat zone)
	surfaceLightLeft.Shadows = false
	surfaceLightLeft.Parent = doorFolder:FindFirstChild("PillarLeft")

	local surfaceLightRight = Instance.new("SurfaceLight")
	surfaceLightRight.Color = C.CYAN
	surfaceLightRight.Brightness = 1
	surfaceLightRight.Range = 20
	surfaceLightRight.Face = Enum.NormalId.Front -- Faces -Z (toward combat zone)
	surfaceLightRight.Shadows = false
	surfaceLightRight.Parent = doorFolder:FindFirstChild("PillarRight")
end

return EnvironmentService
