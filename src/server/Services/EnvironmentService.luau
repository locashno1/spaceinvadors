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

-- Forward-declare LobbyService (resolved lazily in OnInit)
local LobbyService: any = nil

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

	-- Resolve LobbyService lazily (may not exist yet during bootstrap)
	local ok, lobbyServiceRef = pcall(function()
		return require(script.Parent:FindFirstChild("LobbyService"))
	end)
	if ok and lobbyServiceRef then
		LobbyService = lobbyServiceRef
	end

	-- Build station geometry
	self:_buildStationBase()
	self:_buildExterior()

	-- Build functional zones
	self:_buildSpawnZone()
	self:_buildShopZone()
	self:_buildCombatZone()
	self:_buildBlastDoor()

	-- Build lobby zone only on lobby servers (not game servers)
	local isLobby = true
	if LobbyService and typeof(LobbyService.IsLobbyServer) == "function" then
		isLobby = LobbyService:IsLobbyServer()
	end
	if isLobby then
		self:_buildLobbyZone()
	end

	print("[EnvironmentService] Station environment built" .. (if isLobby then " (with lobby)" else ""))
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

	-- Robux Shop NPC (positioned near existing Weapon Shop NPC, offset by ~10 studs)
	-- MNTZ-01: Robux shop accessible via NPC ProximityPrompt
	local robuxNpcPart = self:_createPart({
		Name = "RobuxShopNPC",
		Size = Vector3.new(2, 5, 2),
		Position = Vector3.new(shopCenterX - 6, floorTop + 2.5, shopCenterZ + 8), -- Offset from weapon shop NPC
		Color = Color3.fromRGB(255, 0, 170), -- NEON_MAGENTA to differentiate from cyan weapon NPC
		Material = Enum.Material.Neon,
		Parent = shopFolder,
	})

	-- BillboardGui above the NPC
	local robuxBillboard = Instance.new("BillboardGui")
	robuxBillboard.Name = "Label"
	robuxBillboard.Size = UDim2.new(5, 0, 1, 0)
	robuxBillboard.StudsOffset = Vector3.new(0, 4, 0)
	robuxBillboard.AlwaysOnTop = false
	robuxBillboard.Parent = robuxNpcPart

	local robuxLabel = Instance.new("TextLabel")
	robuxLabel.Name = "Text"
	robuxLabel.Size = UDim2.new(1, 0, 1, 0)
	robuxLabel.BackgroundTransparency = 1
	robuxLabel.Text = "ROBUX SHOP"
	robuxLabel.TextColor3 = Color3.fromRGB(255, 0, 170) -- NEON_MAGENTA
	robuxLabel.TextScaled = true
	robuxLabel.Font = Enum.Font.Code
	robuxLabel.Parent = robuxBillboard

	-- ProximityPrompt for Robux Shop interaction
	local robuxPrompt = Instance.new("ProximityPrompt")
	robuxPrompt.Name = "ProximityPrompt"
	robuxPrompt.ActionText = "Open Robux Shop"
	robuxPrompt.ObjectText = "Robux Shop"
	robuxPrompt.MaxActivationDistance = 10
	robuxPrompt.HoldDuration = 0
	robuxPrompt.RequiresLineOfSight = false
	robuxPrompt.Parent = robuxNpcPart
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

----------------------------------------------------------------------
-- Lobby Zone
----------------------------------------------------------------------

-- Layout reference for lobby:
-- Placed behind spawn zone at Z +180 to Z +340 (160 studs deep)
-- Full hangar width: 160 studs (matching station width)
-- Contains: hangar shell, countdown display, mode selector panels,
-- 8 ready pads, practice shooting range, shop doorway connection

--[[
	_buildLobbyZone: Creates the hangar lobby room behind the spawn zone.
	Includes neon arcade atmosphere, countdown display wall, mode selector
	panels, 8 player ready pads, practice shooting range with target
	dummies, and doorway connecting to the existing shop zone.
	Only called on lobby servers (not game servers).
]]
function EnvironmentService:_buildLobbyZone()
	local S = GameConfig.STATION
	local C = GameConfig.COLORS
	local T = GameConfig.NEON_STRIP.THICKNESS

	local lobbyFolder = Instance.new("Folder")
	lobbyFolder.Name = "LobbyZone"
	lobbyFolder.Parent = _mapFolder

	local floorTop = S.FLOOR_THICKNESS / 2
	local wallY = S.WALL_HEIGHT / 2 + floorTop

	-- Hangar dimensions
	local hangarWidth = 160
	local hangarDepth = 160 -- Z range: +180 to +340
	local hangarHeight = 40 -- Taller than normal station (20 studs) for grand lobby feel
	local hangarStartZ = 180
	local hangarCenterZ = hangarStartZ + hangarDepth / 2 -- Z = 260
	local hangarWallY = hangarHeight / 2 + floorTop

	-- ======================================
	-- 1. Hangar Shell (floor, walls, ceiling)
	-- ======================================

	-- Hangar floor
	self:_createPart({
		Name = "LobbyFloor",
		Size = Vector3.new(hangarWidth, S.FLOOR_THICKNESS, hangarDepth),
		Position = Vector3.new(0, 0, hangarCenterZ),
		Color = Color3.fromRGB(25, 25, 35), -- Slightly darker than station floor
		Parent = lobbyFolder,
	})

	-- Left wall
	self:_createPart({
		Name = "LobbyWallLeft",
		Size = Vector3.new(S.WALL_THICKNESS, hangarHeight, hangarDepth),
		Position = Vector3.new(-(hangarWidth / 2 + S.WALL_THICKNESS / 2), hangarWallY, hangarCenterZ),
		Color = C.WALL,
		Parent = lobbyFolder,
	})

	-- Right wall
	self:_createPart({
		Name = "LobbyWallRight",
		Size = Vector3.new(S.WALL_THICKNESS, hangarHeight, hangarDepth),
		Position = Vector3.new(hangarWidth / 2 + S.WALL_THICKNESS / 2, hangarWallY, hangarCenterZ),
		Color = C.WALL,
		Parent = lobbyFolder,
	})

	-- Back wall (+Z end)
	self:_createPart({
		Name = "LobbyWallBack",
		Size = Vector3.new(hangarWidth + S.WALL_THICKNESS * 2, hangarHeight, S.WALL_THICKNESS),
		Position = Vector3.new(0, hangarWallY, hangarStartZ + hangarDepth + S.WALL_THICKNESS / 2),
		Color = C.WALL,
		Parent = lobbyFolder,
	})

	-- Front wall (at Z = hangarStartZ, with large opening for passage from spawn)
	-- Split into two sections with a wide central opening (30 studs wide)
	local lobbyDoorWidth = 30
	local sideWallWidth = (hangarWidth - lobbyDoorWidth) / 2

	-- Front wall left section
	self:_createPart({
		Name = "LobbyWallFrontLeft",
		Size = Vector3.new(sideWallWidth, hangarHeight, S.WALL_THICKNESS),
		Position = Vector3.new(-(lobbyDoorWidth / 2 + sideWallWidth / 2), hangarWallY, hangarStartZ),
		Color = C.WALL,
		Parent = lobbyFolder,
	})

	-- Front wall right section
	self:_createPart({
		Name = "LobbyWallFrontRight",
		Size = Vector3.new(sideWallWidth, hangarHeight, S.WALL_THICKNESS),
		Position = Vector3.new(lobbyDoorWidth / 2 + sideWallWidth / 2, hangarWallY, hangarStartZ),
		Color = C.WALL,
		Parent = lobbyFolder,
	})

	-- Ceiling
	self:_createPart({
		Name = "LobbyCeiling",
		Size = Vector3.new(hangarWidth, S.WALL_THICKNESS, hangarDepth),
		Position = Vector3.new(0, floorTop + hangarHeight + S.WALL_THICKNESS / 2, hangarCenterZ),
		Color = Color3.fromRGB(20, 18, 28),
		Parent = lobbyFolder,
	})

	-- ======================================
	-- 2. Neon accent strips (arcade atmosphere)
	-- ======================================

	-- Wall-floor junction strips
	-- Left wall (cyan)
	self:_createNeonStrip({
		position = Vector3.new(-(hangarWidth / 2) + T / 2, floorTop + T / 2, hangarCenterZ),
		size = Vector3.new(T, T, hangarDepth),
		color = C.CYAN,
		parent = lobbyFolder,
	})

	-- Right wall (magenta)
	self:_createNeonStrip({
		position = Vector3.new(hangarWidth / 2 - T / 2, floorTop + T / 2, hangarCenterZ),
		size = Vector3.new(T, T, hangarDepth),
		color = C.MAGENTA,
		parent = lobbyFolder,
	})

	-- Back wall bottom (cyan)
	self:_createNeonStrip({
		position = Vector3.new(0, floorTop + T / 2, hangarStartZ + hangarDepth - T / 2),
		size = Vector3.new(hangarWidth, T, T),
		color = C.CYAN,
		parent = lobbyFolder,
	})

	-- Mid-height wall accents (horizontal neon lines at Y = wallY)
	-- Left wall mid-strip (purple)
	self:_createNeonStrip({
		position = Vector3.new(-(hangarWidth / 2) + T / 2, hangarWallY, hangarCenterZ),
		size = Vector3.new(T, T, hangarDepth),
		color = C.PURPLE,
		parent = lobbyFolder,
	})

	-- Right wall mid-strip (purple)
	self:_createNeonStrip({
		position = Vector3.new(hangarWidth / 2 - T / 2, hangarWallY, hangarCenterZ),
		size = Vector3.new(T, T, hangarDepth),
		color = C.PURPLE,
		parent = lobbyFolder,
	})

	-- Ceiling-wall junction strips (magenta)
	local ceilY = floorTop + hangarHeight - T / 2
	self:_createNeonStrip({
		position = Vector3.new(-(hangarWidth / 2) + T / 2, ceilY, hangarCenterZ),
		size = Vector3.new(T, T, hangarDepth),
		color = C.MAGENTA,
		parent = lobbyFolder,
	})

	self:_createNeonStrip({
		position = Vector3.new(hangarWidth / 2 - T / 2, ceilY, hangarCenterZ),
		size = Vector3.new(T, T, hangarDepth),
		color = C.MAGENTA,
		parent = lobbyFolder,
	})

	-- Floor guide strips (neon lines leading from entrance to countdown display)
	for _, xOffset in { -8, 8 } do
		self:_createNeonStrip({
			position = Vector3.new(xOffset, floorTop + T / 2, hangarCenterZ),
			size = Vector3.new(T, T, hangarDepth - 40),
			color = C.CYAN,
			parent = lobbyFolder,
			brightness = 0.6,
			range = 5,
		})
	end

	-- Support pillars with neon accents (4 pillars inside the hangar)
	local pillarPositions = {
		Vector3.new(-50, 0, hangarStartZ + 40),
		Vector3.new(50, 0, hangarStartZ + 40),
		Vector3.new(-50, 0, hangarStartZ + 120),
		Vector3.new(50, 0, hangarStartZ + 120),
	}

	for i, pillarPos in pillarPositions do
		local pillar = self:_createPart({
			Name = "LobbyPillar" .. i,
			Size = Vector3.new(4, hangarHeight, 4),
			Position = Vector3.new(pillarPos.X, hangarWallY, pillarPos.Z),
			Color = C.WALL,
			Parent = lobbyFolder,
		})

		-- Neon strip on each pillar face
		self:_createNeonStrip({
			position = Vector3.new(pillarPos.X, hangarWallY, pillarPos.Z + 2 + T / 2),
			size = Vector3.new(4, hangarHeight, T),
			color = if i % 2 == 0 then C.CYAN else C.MAGENTA,
			parent = lobbyFolder,
			brightness = 1.2,
			range = 10,
		})
	end

	-- ======================================
	-- 3. Countdown display wall
	-- ======================================

	local countdownZ = hangarStartZ + hangarDepth - 10 -- Near back wall

	-- Display panel (large dark Part with SurfaceGui)
	local countdownPanel = self:_createPart({
		Name = "CountdownPanel",
		Size = Vector3.new(20, 10, 1),
		Position = Vector3.new(0, floorTop + 18, countdownZ),
		Color = Color3.fromRGB(10, 8, 15),
		Parent = lobbyFolder,
	})

	-- Neon border around the countdown display
	-- Top border
	self:_createNeonStrip({
		position = Vector3.new(0, floorTop + 18 + 5 + T / 2, countdownZ + 0.5 + T / 2),
		size = Vector3.new(20 + T * 2, T, T),
		color = C.CYAN,
		parent = lobbyFolder,
		brightness = 2,
		range = 15,
	})
	-- Bottom border
	self:_createNeonStrip({
		position = Vector3.new(0, floorTop + 18 - 5 - T / 2, countdownZ + 0.5 + T / 2),
		size = Vector3.new(20 + T * 2, T, T),
		color = C.CYAN,
		parent = lobbyFolder,
		brightness = 2,
		range = 15,
	})
	-- Left border
	self:_createNeonStrip({
		position = Vector3.new(-10 - T / 2, floorTop + 18, countdownZ + 0.5 + T / 2),
		size = Vector3.new(T, 10, T),
		color = C.CYAN,
		parent = lobbyFolder,
		brightness = 2,
		range = 15,
	})
	-- Right border
	self:_createNeonStrip({
		position = Vector3.new(10 + T / 2, floorTop + 18, countdownZ + 0.5 + T / 2),
		size = Vector3.new(T, 10, T),
		color = C.CYAN,
		parent = lobbyFolder,
		brightness = 2,
		range = 15,
	})

	-- SurfaceGui on countdown panel
	local countdownGui = Instance.new("SurfaceGui")
	countdownGui.Name = "CountdownDisplay"
	countdownGui.Face = Enum.NormalId.Front
	countdownGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	countdownGui.PixelsPerStud = 50
	countdownGui.Parent = countdownPanel

	local countdownLabel = Instance.new("TextLabel")
	countdownLabel.Name = "CountdownText"
	countdownLabel.Size = UDim2.new(1, 0, 1, 0)
	countdownLabel.BackgroundTransparency = 1
	countdownLabel.Text = "READY UP"
	countdownLabel.TextColor3 = C.CYAN
	countdownLabel.Font = Enum.Font.Code
	countdownLabel.TextScaled = true
	countdownLabel.Parent = countdownGui

	-- ======================================
	-- 4. Mode selector display panels
	-- ======================================

	local modeZ = hangarStartZ + 30 -- Near entrance
	local modeY = floorTop + 12
	local modes = {
		{ name = "NORMAL", color = Color3.fromRGB(0, 200, 100), x = -20 },
		{ name = "HARD", color = Color3.fromRGB(255, 50, 50), x = 0 },
		{ name = "ENDLOS", color = Color3.fromRGB(160, 50, 255), x = 20 },
	}

	for _, mode in modes do
		local panel = self:_createPart({
			Name = "ModePanel_" .. mode.name,
			Size = Vector3.new(12, 8, 1),
			Position = Vector3.new(mode.x, modeY, modeZ),
			Color = Color3.fromRGB(15, 12, 22),
			Parent = lobbyFolder,
		})

		-- PointLight per mode panel
		local modeLight = Instance.new("PointLight")
		modeLight.Color = mode.color
		modeLight.Brightness = 1.5
		modeLight.Range = 12
		modeLight.Shadows = false
		modeLight.Parent = panel

		-- Neon border around mode panel
		self:_createNeonStrip({
			position = Vector3.new(mode.x, modeY + 4 + T / 2, modeZ),
			size = Vector3.new(12, T, 1),
			color = mode.color,
			parent = lobbyFolder,
		})
		self:_createNeonStrip({
			position = Vector3.new(mode.x, modeY - 4 - T / 2, modeZ),
			size = Vector3.new(12, T, 1),
			color = mode.color,
			parent = lobbyFolder,
		})

		-- SurfaceGui with mode label
		local modeGui = Instance.new("SurfaceGui")
		modeGui.Name = "ModeLabel"
		modeGui.Face = Enum.NormalId.Front
		modeGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		modeGui.PixelsPerStud = 40
		modeGui.Parent = panel

		local modeLabel = Instance.new("TextLabel")
		modeLabel.Name = "Text"
		modeLabel.Size = UDim2.new(1, 0, 1, 0)
		modeLabel.BackgroundTransparency = 1
		modeLabel.Text = mode.name
		modeLabel.TextColor3 = mode.color
		modeLabel.Font = Enum.Font.Code
		modeLabel.TextScaled = true
		modeLabel.Parent = modeGui
	end

	-- ======================================
	-- 5. Player ready stations (8 circular floor pads)
	-- ======================================

	local padsZ = hangarCenterZ + 10 -- Slightly behind center, facing countdown
	local padRadius = 30 -- Semicircle radius
	local maxPads = GameConfig.MAX_PLAYERS -- 8

	for i = 1, maxPads do
		-- Arrange in semicircle facing the back wall (countdown display)
		local angle = math.pi * (i - 1) / (maxPads - 1) -- 0 to pi
		local padX = -padRadius * math.cos(angle) -- Left to right
		local padZ = padsZ - padRadius * math.sin(angle) * 0.5 -- Slight depth offset

		local pad = Instance.new("Part")
		pad.Name = "ReadyPad_" .. i
		pad.Shape = Enum.PartType.Cylinder
		pad.Anchored = true
		pad.Material = Enum.Material.Neon
		pad.Color = Color3.fromRGB(40, 35, 55) -- Dim by default
		pad.Size = Vector3.new(1, 5, 5) -- Cylinder: height=1, diameter=5
		pad.CFrame = CFrame.new(padX, floorTop + 0.5, padZ) * CFrame.Angles(0, 0, math.rad(90))
		pad.Transparency = 0.3
		pad.CanCollide = false -- Walkable floor beneath
		pad.Parent = lobbyFolder

		-- Dim PointLight per pad
		local padLight = Instance.new("PointLight")
		padLight.Color = C.CYAN
		padLight.Brightness = 0.3
		padLight.Range = 6
		padLight.Shadows = false
		padLight.Parent = pad
	end

	-- ======================================
	-- 6. Practice shooting range
	-- ======================================

	-- Shooting range on -X side (left) of the hangar
	local rangeFolder = Instance.new("Folder")
	rangeFolder.Name = "ShootingRange"
	rangeFolder.Parent = lobbyFolder

	local rangeStartX = -hangarWidth / 2 + 5
	local rangeWidth = 40
	local rangeDepth = 30
	local rangeCenterX = rangeStartX + rangeWidth / 2
	local rangeCenterZ = hangarStartZ + hangarDepth - 40 -- Near back of hangar

	-- Range floor (slightly different color for visual distinction)
	self:_createPart({
		Name = "RangeFloor",
		Size = Vector3.new(rangeWidth, 0.2, rangeDepth),
		Position = Vector3.new(rangeCenterX, floorTop + 0.1, rangeCenterZ),
		Color = Color3.fromRGB(30, 25, 40),
		Parent = rangeFolder,
	})

	-- Barrier wall separating range from main lobby
	self:_createPart({
		Name = "RangeBarrier",
		Size = Vector3.new(S.WALL_THICKNESS, 6, rangeDepth),
		Position = Vector3.new(rangeCenterX + rangeWidth / 2, floorTop + 3, rangeCenterZ),
		Color = C.WALL,
		Parent = rangeFolder,
	})

	-- Neon border around range perimeter
	self:_createNeonStrip({
		position = Vector3.new(rangeCenterX, floorTop + T / 2, rangeCenterZ + rangeDepth / 2 - T / 2),
		size = Vector3.new(rangeWidth, T, T),
		color = C.MAGENTA,
		parent = rangeFolder,
	})
	self:_createNeonStrip({
		position = Vector3.new(rangeCenterX, floorTop + T / 2, rangeCenterZ - rangeDepth / 2 + T / 2),
		size = Vector3.new(rangeWidth, T, T),
		color = C.MAGENTA,
		parent = rangeFolder,
	})

	-- Range sign
	local rangeSign = self:_createPart({
		Name = "RangeSign",
		Size = Vector3.new(10, 3, 0.5),
		Position = Vector3.new(rangeCenterX, floorTop + 8, rangeCenterZ - rangeDepth / 2 + 1),
		Color = Color3.fromRGB(15, 12, 22),
		Parent = rangeFolder,
	})

	local rangeSignGui = Instance.new("SurfaceGui")
	rangeSignGui.Name = "SignLabel"
	rangeSignGui.Face = Enum.NormalId.Front
	rangeSignGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	rangeSignGui.PixelsPerStud = 40
	rangeSignGui.Parent = rangeSign

	local rangeSignLabel = Instance.new("TextLabel")
	rangeSignLabel.Name = "Text"
	rangeSignLabel.Size = UDim2.new(1, 0, 1, 0)
	rangeSignLabel.BackgroundTransparency = 1
	rangeSignLabel.Text = "SHOOTING RANGE"
	rangeSignLabel.TextColor3 = C.MAGENTA
	rangeSignLabel.Font = Enum.Font.Code
	rangeSignLabel.TextScaled = true
	rangeSignLabel.Parent = rangeSignGui

	-- Target dummies (5 targets at varying distances)
	local targetPositions = {
		{ x = rangeCenterX - 12, z = rangeCenterZ + 5, dist = "close" },
		{ x = rangeCenterX - 5, z = rangeCenterZ + 8, dist = "mid" },
		{ x = rangeCenterX + 3, z = rangeCenterZ + 12, dist = "far" },
		{ x = rangeCenterX + 10, z = rangeCenterZ + 6, dist = "mid" },
		{ x = rangeCenterX - 8, z = rangeCenterZ + 14, dist = "far" },
	}

	for tIdx, tPos in targetPositions do
		-- Target body (tall cylinder representing humanoid silhouette)
		local targetBody = self:_createPart({
			Name = "Target_" .. tIdx,
			Size = Vector3.new(2, 5, 1),
			Position = Vector3.new(tPos.x, floorTop + 2.5, tPos.z),
			Color = Color3.fromRGB(180, 50, 50),
			Parent = rangeFolder,
		})

		-- Target head (small sphere on top)
		local targetHead = Instance.new("Part")
		targetHead.Name = "TargetHead_" .. tIdx
		targetHead.Shape = Enum.PartType.Ball
		targetHead.Anchored = true
		targetHead.Material = Enum.Material.SmoothPlastic
		targetHead.Color = Color3.fromRGB(220, 80, 80)
		targetHead.Size = Vector3.new(1.5, 1.5, 1.5)
		targetHead.Position = Vector3.new(tPos.x, floorTop + 5.75, tPos.z)
		targetHead.CanCollide = true
		targetHead.Parent = rangeFolder

		-- Neon ring at base of target
		self:_createNeonStrip({
			position = Vector3.new(tPos.x, floorTop + T / 2, tPos.z),
			size = Vector3.new(3, T, 3),
			color = C.MAGENTA,
			parent = rangeFolder,
			brightness = 0.8,
			range = 4,
		})
	end

	-- ======================================
	-- 7. Shop access doorway
	-- ======================================

	-- Create a doorway on the +X side of the hangar connecting to the shop zone
	-- Shop is at X ~55 (center), Z ~100. Hangar starts at Z = 180.
	-- Add a passage from the hangar to the shop: a corridor at Z ~180 (hangar entrance)
	-- leading back toward the spawn area which already connects to the shop.
	-- Simplest: place a second shop NPC/prompt inside the hangar lobby.

	local shopNpcLobby = self:_createPart({
		Name = "LobbyShopNPC",
		Size = Vector3.new(2, 5, 2),
		Position = Vector3.new(50, floorTop + 2.5, hangarStartZ + 40),
		Color = Color3.fromRGB(100, 100, 100),
		Parent = lobbyFolder,
	})

	-- ProximityPrompt for shop interaction
	local shopPrompt = Instance.new("ProximityPrompt")
	shopPrompt.Name = "ShopPrompt"
	shopPrompt.ActionText = "Open Shop"
	shopPrompt.ObjectText = "Weapon Shop"
	shopPrompt.MaxActivationDistance = GameConfig.ECONOMY.SHOP_PROXIMITY_DISTANCE
	shopPrompt.HoldDuration = 0
	shopPrompt.Parent = shopNpcLobby

	-- BillboardGui label for shop NPC
	local shopBillboard = Instance.new("BillboardGui")
	shopBillboard.Name = "Label"
	shopBillboard.Size = UDim2.new(4, 0, 1, 0)
	shopBillboard.StudsOffset = Vector3.new(0, 3, 0)
	shopBillboard.AlwaysOnTop = true
	shopBillboard.Parent = shopNpcLobby

	local shopLabel = Instance.new("TextLabel")
	shopLabel.Name = "Text"
	shopLabel.Size = UDim2.new(1, 0, 1, 0)
	shopLabel.BackgroundTransparency = 1
	shopLabel.Text = "Weapon Shop"
	shopLabel.TextColor3 = C.CYAN
	shopLabel.TextScaled = true
	shopLabel.Font = Enum.Font.SciFi
	shopLabel.Parent = shopBillboard

	-- ======================================
	-- 8. Kommandant NPC (Tutorial guide)
	-- ======================================

	local kommandantFolder = Instance.new("Folder")
	kommandantFolder.Name = "KommandantNPC"
	kommandantFolder.Parent = lobbyFolder

	-- Position near the shooting range entrance, visible from main lobby
	local kommandantX = -25
	local kommandantZ = hangarStartZ + 60

	-- Body (block torso)
	local npcBody = self:_createPart({
		Name = "KommandantBody",
		Size = Vector3.new(2.5, 3, 1.5),
		Position = Vector3.new(kommandantX, floorTop + 3.5, kommandantZ),
		Color = Color3.fromRGB(30, 50, 80), -- Dark blue uniform
		Parent = kommandantFolder,
	})

	-- Head (sphere)
	local npcHead = Instance.new("Part")
	npcHead.Name = "KommandantHead"
	npcHead.Shape = Enum.PartType.Ball
	npcHead.Anchored = true
	npcHead.Material = Enum.Material.SmoothPlastic
	npcHead.Color = Color3.fromRGB(200, 170, 140) -- Skin tone
	npcHead.Size = Vector3.new(1.8, 1.8, 1.8)
	npcHead.Position = Vector3.new(kommandantX, floorTop + 5.9, kommandantZ)
	npcHead.Parent = kommandantFolder

	-- Left leg
	self:_createPart({
		Name = "KommandantLegL",
		Size = Vector3.new(0.8, 2, 0.8),
		Position = Vector3.new(kommandantX - 0.5, floorTop + 1, kommandantZ),
		Color = Color3.fromRGB(25, 25, 35), -- Dark pants
		Parent = kommandantFolder,
	})

	-- Right leg
	self:_createPart({
		Name = "KommandantLegR",
		Size = Vector3.new(0.8, 2, 0.8),
		Position = Vector3.new(kommandantX + 0.5, floorTop + 1, kommandantZ),
		Color = Color3.fromRGB(25, 25, 35),
		Parent = kommandantFolder,
	})

	-- Neon cyan accents on body (shoulder stripes matching station aesthetic)
	self:_createNeonStrip({
		position = Vector3.new(kommandantX, floorTop + 4.8, kommandantZ),
		size = Vector3.new(2.5, T, 1.5),
		color = C.CYAN,
		parent = kommandantFolder,
		brightness = 1.2,
		range = 6,
	})

	-- Belt neon accent (cyan)
	self:_createNeonStrip({
		position = Vector3.new(kommandantX, floorTop + 2.1, kommandantZ),
		size = Vector3.new(2.5, T, 1.5),
		color = C.CYAN,
		parent = kommandantFolder,
		brightness = 0.8,
		range = 4,
	})

	-- BillboardGui overhead showing "Kommandant" name label
	local kommandantBillboard = Instance.new("BillboardGui")
	kommandantBillboard.Name = "KommandantLabel"
	kommandantBillboard.Size = UDim2.new(5, 0, 1, 0)
	kommandantBillboard.StudsOffset = Vector3.new(0, 4, 0)
	kommandantBillboard.AlwaysOnTop = false
	kommandantBillboard.Parent = npcHead

	local kommandantLabel = Instance.new("TextLabel")
	kommandantLabel.Name = "Text"
	kommandantLabel.Size = UDim2.new(1, 0, 1, 0)
	kommandantLabel.BackgroundTransparency = 1
	kommandantLabel.Text = "Kommandant"
	kommandantLabel.TextColor3 = Color3.fromRGB(255, 200, 50) -- Gold name
	kommandantLabel.TextScaled = true
	kommandantLabel.Font = Enum.Font.Code
	kommandantLabel.Parent = kommandantBillboard

	-- ProximityPrompt: "Tutorial starten"
	local tutorialPrompt = Instance.new("ProximityPrompt")
	tutorialPrompt.Name = "TutorialPrompt"
	tutorialPrompt.ActionText = "Tutorial starten"
	tutorialPrompt.ObjectText = "Kommandant"
	tutorialPrompt.MaxActivationDistance = 10
	tutorialPrompt.HoldDuration = 0
	tutorialPrompt.RequiresLineOfSight = false
	tutorialPrompt.Parent = npcBody

	-- ======================================
	-- 9. Atmosphere lighting
	-- ======================================

	-- Main hangar ceiling lights (bright PointLights on ceiling)
	local ceilingLightPositions = {
		Vector3.new(-30, floorTop + hangarHeight - 1, hangarCenterZ - 30),
		Vector3.new(30, floorTop + hangarHeight - 1, hangarCenterZ - 30),
		Vector3.new(-30, floorTop + hangarHeight - 1, hangarCenterZ + 30),
		Vector3.new(30, floorTop + hangarHeight - 1, hangarCenterZ + 30),
		Vector3.new(0, floorTop + hangarHeight - 1, hangarCenterZ),
	}

	for lIdx, lightPos in ceilingLightPositions do
		local lightAnchor = self:_createPart({
			Name = "CeilingLight_" .. lIdx,
			Size = Vector3.new(2, 0.5, 2),
			Position = lightPos,
			Color = C.CYAN,
			Material = Enum.Material.Neon,
			Transparency = 0.5,
			Parent = lobbyFolder,
		})

		local ceilingLight = Instance.new("PointLight")
		ceilingLight.Color = if lIdx % 2 == 0 then C.CYAN else C.MAGENTA
		ceilingLight.Brightness = 1.5
		ceilingLight.Range = 40
		ceilingLight.Shadows = false
		ceilingLight.Parent = lightAnchor
	end

	-- Entrance doorframe neon strips
	self:_createNeonStrip({
		position = Vector3.new(-lobbyDoorWidth / 2 - T / 2, hangarWallY, hangarStartZ),
		size = Vector3.new(T, hangarHeight, S.WALL_THICKNESS + 1),
		color = C.CYAN,
		parent = lobbyFolder,
		brightness = 2,
		range = 12,
	})

	self:_createNeonStrip({
		position = Vector3.new(lobbyDoorWidth / 2 + T / 2, hangarWallY, hangarStartZ),
		size = Vector3.new(T, hangarHeight, S.WALL_THICKNESS + 1),
		color = C.CYAN,
		parent = lobbyFolder,
		brightness = 2,
		range = 12,
	})

	-- Top of entrance doorframe
	self:_createNeonStrip({
		position = Vector3.new(0, floorTop + hangarHeight + T / 2, hangarStartZ),
		size = Vector3.new(lobbyDoorWidth, T, S.WALL_THICKNESS + 1),
		color = C.CYAN,
		parent = lobbyFolder,
		brightness = 2,
		range = 12,
	})
end

return EnvironmentService
