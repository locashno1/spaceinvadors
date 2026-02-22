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

	-- Zone methods added in Task 2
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
-- Zone Builders (Task 2 placeholders -- implemented in Task 2)
----------------------------------------------------------------------

--[[
	_buildSpawnZone: Creates the safe spawn area at the back of the station.
	Includes SpawnLocation with ForceField, enclosing walls, neon accents.
]]
function EnvironmentService:_buildSpawnZone()
	-- Implemented in Task 2
end

--[[
	_buildShopZone: Creates the enclosed shop room off to the side.
	Includes door frame, counter, NPC placeholder with BillboardGui label.
]]
function EnvironmentService:_buildShopZone()
	-- Implemented in Task 2
end

--[[
	_buildCombatZone: Creates the main combat area at the front of the station.
	Includes elevated walkways, ramps, cover walls, and neon accents.
]]
function EnvironmentService:_buildCombatZone()
	-- Implemented in Task 2
end

--[[
	_buildBlastDoor: Creates the blast door/airlock between spawn and combat zones.
	Includes frame pillars, crossbeam, energy barrier, and neon warning strips.
]]
function EnvironmentService:_buildBlastDoor()
	-- Implemented in Task 2
end

return EnvironmentService
