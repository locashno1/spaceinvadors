--!strict
--[[
	CombatService.luau
	Server-authoritative combat system for Galactic Defenders.

	Manages all damage calculations, player HP lifecycle (damage, death, respawn),
	base HP tracking, temporary laser weapon with server-side ray-sphere intersection,
	auto-turret targeting loops, and game over condition checking.

	ALL damage flows through this service -- clients never tell the server damage amounts.
	Humanoid:TakeDamage is used for player HP (respects ForceField automatically).

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: CMBT-10 (player HP), CMBT-11 (respawn), CMBT-12 (base HP),
	CMBT-13 (game over), temp weapon and auto-turrets for playable combat.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Packages.Signal)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- Forward-declare service references (resolved in OnStart via pcall)
local RemoteService: any = nil
local WaveService: any = nil
local EnemyService: any = nil

local CombatService = {}

----------------------------------------------------------------------
-- Internal State
----------------------------------------------------------------------

-- Dead players tracking: set of players currently dead
CombatService._deadPlayers = {} :: { [Player]: boolean }

-- Base HP
CombatService._baseHP = 0 :: number

-- Per-player fire rate tracking: [userId] = lastFireTime (os.clock)
CombatService._lastFireTime = {} :: { [number]: number }

-- Per-player collision cooldown to prevent rapid collision damage
CombatService._lastCollisionTime = {} :: { [number]: { [number]: number } }

-- Turret data
CombatService._turrets = {} :: {
	{
		position: Vector3,
		model: Part?,
		lastFireTime: number,
	}
}

-- Heartbeat connection for turret targeting
CombatService._turretConnection = nil :: any

-- Character connections for cleanup
CombatService._playerConnections = {} :: { [number]: { any } }

----------------------------------------------------------------------
-- Signals
----------------------------------------------------------------------

CombatService.OnPlayerDied = nil :: any -- Signal<Player>
CombatService.OnPlayerRespawned = nil :: any -- Signal<Player>
CombatService.OnBaseDamaged = nil :: any -- Signal<number> (remaining HP)

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization during bootstrap.
	Sets up signals, base HP, respawn time, and SpawnLocation ForceField duration.
]]
function CombatService:OnInit()
	-- Create signals for inter-service communication
	self.OnPlayerDied = Signal.new()
	self.OnPlayerRespawned = Signal.new()
	self.OnBaseDamaged = Signal.new()

	-- Initialize base HP
	self._baseHP = GameConfig.BASE.MAX_HP

	-- Initialize tracking tables
	self._deadPlayers = {}
	self._lastFireTime = {}
	self._lastCollisionTime = {}
	self._playerConnections = {}
	self._turrets = {}

	-- Set respawn time globally
	Players.RespawnTime = GameConfig.PLAYER.RESPAWN_TIME
end

--[[
	OnStart: Async startup after all services initialized.
	Resolves service references, connects player events, sets up weapon handler,
	creates turrets, and starts turret targeting loop.
]]
function CombatService:OnStart()
	-- Resolve service references via pcall (lazy resolution pattern)
	local ServerServices = script.Parent
	local ok

	ok, RemoteService = pcall(function()
		return require(ServerServices:FindFirstChild("RemoteService"))
	end)
	if not ok then
		warn("[CombatService] RemoteService not found -- remote notifications disabled")
		RemoteService = nil
	end

	ok, WaveService = pcall(function()
		return require(ServerServices:FindFirstChild("WaveService"))
	end)
	if not ok then
		warn("[CombatService] WaveService not found -- game over checking disabled")
		WaveService = nil
	end

	ok, EnemyService = pcall(function()
		return require(ServerServices:FindFirstChild("EnemyService"))
	end)
	if not ok then
		EnemyService = nil
	end

	-- Adjust SpawnLocation ForceField duration to configured value
	self:_configureSpawnLocations()

	-- Connect player lifecycle events
	Players.PlayerAdded:Connect(function(player: Player)
		self:_setupPlayer(player)
	end)

	-- Handle existing players (late-start safety)
	for _, player in Players:GetPlayers() do
		self:_setupPlayer(player)
	end

	-- Clean up on player leave
	Players.PlayerRemoving:Connect(function(player: Player)
		self:_cleanupPlayer(player)
	end)

	-- Register FireWeapon handler via RemoteService
	if RemoteService then
		RemoteService:RegisterHandler("FireWeapon", function(player: Player, aimDirection: Vector3)
			self:_handleFireWeapon(player, aimDirection)
		end)
	end

	-- Create auto-turrets
	self:_createTurrets()

	-- Start turret targeting loop on Heartbeat
	self._turretConnection = RunService.Heartbeat:Connect(function(dt: number)
		self:_turretTick(dt)
	end)
end

----------------------------------------------------------------------
-- Player Setup & Lifecycle
----------------------------------------------------------------------

--[[
	_configureSpawnLocations: Find all SpawnLocations and set their ForceField
	Duration to the configured value (3 seconds instead of default 10).
]]
function CombatService:_configureSpawnLocations()
	-- Search in workspace.Map.SpawnZone for SpawnLocations
	local map = workspace:FindFirstChild("Map")
	if map then
		for _, descendant in map:GetDescendants() do
			if descendant:IsA("SpawnLocation") then
				descendant.Duration = GameConfig.PLAYER.FORCEFIELD_DURATION
			end
		end
	end

	-- Also check workspace root for any SpawnLocations
	for _, child in workspace:GetChildren() do
		if child:IsA("SpawnLocation") then
			child.Duration = GameConfig.PLAYER.FORCEFIELD_DURATION
		end
	end
end

--[[
	_setupPlayer: Connect CharacterAdded/Died events for a player.
	Handles both initial spawn and subsequent respawns.
]]
function CombatService:_setupPlayer(player: Player)
	local connections = {}

	-- Handle existing character (player may already have spawned)
	if player.Character then
		self:_onCharacterAdded(player, player.Character)
	end

	-- Connect CharacterAdded for future spawns
	local charAddedConn = player.CharacterAdded:Connect(function(character: Model)
		self:_onCharacterAdded(player, character)
	end)
	table.insert(connections, charAddedConn)

	self._playerConnections[player.UserId] = connections
end

--[[
	_onCharacterAdded: Called when a player's character spawns or respawns.
	Sets up HP, connects death event, clears dead status.
]]
function CombatService:_onCharacterAdded(player: Player, character: Model)
	-- Wait for Humanoid with timeout (Pitfall 5: no infinite waits)
	local humanoid = character:WaitForChild("Humanoid", 5) :: Humanoid?
	if not humanoid then
		warn("[CombatService] Humanoid not found for " .. player.Name .. " after 5s timeout")
		return
	end

	-- Set player HP to configured max
	humanoid.MaxHealth = GameConfig.PLAYER.MAX_HP
	humanoid.Health = GameConfig.PLAYER.MAX_HP

	-- Clear dead status on respawn
	local wasDead = self._deadPlayers[player] ~= nil
	self._deadPlayers[player] = nil

	if wasDead then
		self.OnPlayerRespawned:Fire(player)
	end

	-- Connect Humanoid.Died for death tracking
	humanoid.Died:Connect(function()
		self:_onPlayerDied(player)
	end)
end

--[[
	_onPlayerDied: Called when a player's Humanoid dies.
	Tracks dead status, notifies client, checks game over.
]]
function CombatService:_onPlayerDied(player: Player)
	-- Add to dead players set
	self._deadPlayers[player] = true

	-- Fire signal for other services
	self.OnPlayerDied:Fire(player)

	-- Notify the specific player of death (for death camera)
	if RemoteService then
		RemoteService:FireClient("PlayerDamaged", player, 0, "Death")
	end

	-- Check if ALL connected players are dead
	if self:AreAllPlayersDead() then
		if WaveService and WaveService.CheckGameOver then
			WaveService:CheckGameOver()
		end
	end
end

--[[
	_cleanupPlayer: Remove player data on disconnect.
]]
function CombatService:_cleanupPlayer(player: Player)
	-- Disconnect all connections for this player
	local connections = self._playerConnections[player.UserId]
	if connections then
		for _, conn in connections do
			if typeof(conn) == "RBXScriptConnection" then
				conn:Disconnect()
			end
		end
	end
	self._playerConnections[player.UserId] = nil

	-- Remove from dead players and fire rate tracking
	self._deadPlayers[player] = nil
	self._lastFireTime[player.UserId] = nil
	self._lastCollisionTime[player.UserId] = nil
end

----------------------------------------------------------------------
-- Damage API (Server-Authoritative)
----------------------------------------------------------------------

--[[
	DamagePlayer: Apply damage to a player. Server-authoritative only.
	Uses Humanoid:TakeDamage which respects ForceField automatically.

	@param player Player -- Target player
	@param damage number -- Amount of damage to apply
	@param source string -- Damage source description for client feedback
]]
function CombatService:DamagePlayer(player: Player, damage: number, source: string)
	local character = player.Character
	if not character then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	-- TakeDamage respects ForceField automatically (Pitfall 7)
	humanoid:TakeDamage(damage)

	-- Fire damage notification to the specific player for client-side hit feedback
	if RemoteService then
		RemoteService:FireClient("PlayerDamaged", player, damage, source)
	end
end

--[[
	DamageBase: Apply damage to the station base. Server-authoritative.

	@param damage number -- Amount of damage to apply
]]
function CombatService:DamageBase(damage: number)
	self._baseHP = math.max(0, self._baseHP - damage)

	-- Fire signal for other services
	self.OnBaseDamaged:Fire(self._baseHP)

	-- Notify all clients of base HP change
	if RemoteService then
		RemoteService:FireAllClients("BaseHPUpdate", self._baseHP)
	end

	-- Check game over: base destroyed
	if self._baseHP <= 0 then
		if WaveService and WaveService.CheckGameOver then
			WaveService:CheckGameOver()
		end
	end
end

--[[
	GetBaseHP: Returns the current base HP.

	@return number -- Current base HP (0 to MAX_HP)
]]
function CombatService:GetBaseHP(): number
	return self._baseHP
end

--[[
	ResetBase: Reset base HP to maximum. Called on game reset.
]]
function CombatService:ResetBase()
	self._baseHP = GameConfig.BASE.MAX_HP

	-- Notify clients
	if RemoteService then
		RemoteService:FireAllClients("BaseHPUpdate", self._baseHP)
	end
end

--[[
	AreAllPlayersDead: Check if all connected players are currently dead.

	@return boolean -- true if all connected players are in the dead set
]]
function CombatService:AreAllPlayersDead(): boolean
	local players = Players:GetPlayers()
	if #players == 0 then
		return false -- No players means no game over
	end

	for _, player in players do
		if not self._deadPlayers[player] then
			return false -- At least one player is alive
		end
	end

	return true
end

----------------------------------------------------------------------
-- Temporary Laser Weapon (FireWeapon Handler)
----------------------------------------------------------------------

--[[
	_handleFireWeapon: Server-authoritative weapon fire handler.
	Validates fire rate, performs ray-sphere intersection against data-table enemies,
	applies damage, and sends visual feedback to all clients.

	@param player Player -- Firing player
	@param aimDirection Vector3 -- Aim direction from client camera
]]
function CombatService:_handleFireWeapon(player: Player, aimDirection: Vector3)
	-- Validate player is alive
	local character = player.Character
	if not character then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then
		return
	end

	-- Enforce fire rate beyond RemoteService cooldown
	local now = os.clock()
	local lastFire = self._lastFireTime[player.UserId]
	if lastFire and (now - lastFire) < GameConfig.TEMP_WEAPON.FIRE_RATE then
		return -- Too fast, silently reject
	end
	self._lastFireTime[player.UserId] = now

	-- Server-authoritative raycast
	local origin = rootPart.Position
	local aimDir = aimDirection.Unit
	local maxRange = GameConfig.TEMP_WEAPON.RANGE

	-- Calculate hit point (default to max range if no hit)
	local hitPoint = origin + aimDir * maxRange
	local hitEnemyId: number? = nil

	-- First: check workspace geometry (can hit walls, cover, etc.)
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.FilterDescendantsInstances = { character }

	local rayResult = workspace:Raycast(origin, aimDir * maxRange, raycastParams)
	local maxCheckDistance = maxRange
	if rayResult then
		hitPoint = rayResult.Position
		maxCheckDistance = (rayResult.Position - origin).Magnitude
	end

	-- Second: check data-table enemies via ray-sphere intersection
	-- Enemies have NO server-side Instances, so workspace:Raycast won't hit them
	if EnemyService and EnemyService.GetAllAliveEnemies then
		local enemies = EnemyService:GetAllAliveEnemies()
		local hitRadius = 3 -- studs, sphere intersection radius
		local nearestDist = maxCheckDistance
		local nearestEnemyId: number? = nil
		local nearestHitPos: Vector3? = nil

		for _, enemy in enemies do
			-- Ray-sphere intersection test
			local toEnemy = enemy.position - origin
			local projection = toEnemy:Dot(aimDir)

			-- Enemy must be in front of the player (dot product > 0)
			if projection > 0 and projection < nearestDist then
				-- Calculate perpendicular distance from ray to enemy center
				local projectedPoint = origin + aimDir * projection
				local distanceToRay = (enemy.position - projectedPoint).Magnitude

				if distanceToRay < hitRadius then
					nearestDist = projection
					nearestEnemyId = enemy.id
					nearestHitPos = enemy.position
				end
			end
		end

		if nearestEnemyId and nearestHitPos then
			hitEnemyId = nearestEnemyId
			hitPoint = nearestHitPos

			-- Apply damage to enemy
			EnemyService:DamageEnemy(nearestEnemyId, GameConfig.TEMP_WEAPON.DAMAGE)
		end
	end

	-- Fire laser visual to all clients
	if RemoteService then
		RemoteService:FireAllClients("LaserFired", player, origin, hitPoint)
	end
end

----------------------------------------------------------------------
-- Auto-Turret System
----------------------------------------------------------------------

--[[
	_createTurrets: Create 4 auto-turret models at station perimeter positions.
	Turrets are visible Part models in workspace.Map.CombatZone.Turrets folder.
]]
function CombatService:_createTurrets()
	local turretPositions = {
		Vector3.new(-50, 12, -60), -- left front
		Vector3.new(50, 12, -60), -- right front
		Vector3.new(-30, 12, -100), -- left mid
		Vector3.new(30, 12, -100), -- right mid
	}

	-- Create Turrets folder under CombatZone
	local map = workspace:FindFirstChild("Map")
	local combatZone = if map then map:FindFirstChild("CombatZone") else nil
	local turretsFolder: Folder

	if combatZone then
		local existing = combatZone:FindFirstChild("Turrets")
		if existing and existing:IsA("Folder") then
			turretsFolder = existing
		else
			turretsFolder = Instance.new("Folder")
			turretsFolder.Name = "Turrets"
			turretsFolder.Parent = combatZone
		end
	else
		-- Fallback: create under workspace if CombatZone not found yet
		turretsFolder = Instance.new("Folder")
		turretsFolder.Name = "Turrets"
		turretsFolder.Parent = workspace
	end

	for i, pos in turretPositions do
		-- Create turret base
		local base = Instance.new("Part")
		base.Name = "Turret" .. i
		base.Anchored = true
		base.CanCollide = true
		base.Material = Enum.Material.SmoothPlastic
		base.Color = Color3.fromRGB(45, 40, 55)
		base.Size = Vector3.new(4, 2, 4)
		base.Position = pos
		base.TopSurface = Enum.SurfaceType.Smooth
		base.BottomSurface = Enum.SurfaceType.Smooth
		base.Parent = turretsFolder

		-- Create turret barrel
		local barrel = Instance.new("Part")
		barrel.Name = "Barrel"
		barrel.Anchored = true
		barrel.CanCollide = false
		barrel.Material = Enum.Material.SmoothPlastic
		barrel.Color = Color3.fromRGB(60, 55, 70)
		barrel.Size = Vector3.new(1, 1, 4)
		barrel.CFrame = CFrame.new(pos + Vector3.new(0, 1.5, -2))
		barrel.TopSurface = Enum.SurfaceType.Smooth
		barrel.BottomSurface = Enum.SurfaceType.Smooth
		barrel.Parent = turretsFolder

		-- Neon accent ring on turret base
		local accent = Instance.new("Part")
		accent.Name = "TurretAccent" .. i
		accent.Anchored = true
		accent.CanCollide = false
		accent.Material = Enum.Material.Neon
		accent.Color = Color3.fromRGB(255, 0, 180) -- Magenta to match station style
		accent.Size = Vector3.new(4.2, 0.3, 4.2)
		accent.Position = pos + Vector3.new(0, 1.15, 0)
		accent.TopSurface = Enum.SurfaceType.Smooth
		accent.BottomSurface = Enum.SurfaceType.Smooth
		accent.Parent = turretsFolder

		-- PointLight for neon glow
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 0, 180)
		light.Brightness = 0.8
		light.Range = 10
		light.Shadows = false
		light.Parent = accent

		-- Store turret data
		table.insert(self._turrets, {
			position = pos,
			model = base,
			lastFireTime = 0,
		})
	end
end

--[[
	_turretTick: Called every Heartbeat. Each turret finds the nearest alive enemy
	within range and fires if its cooldown has elapsed.
]]
function CombatService:_turretTick(dt: number)
	if not EnemyService or not EnemyService.GetAllAliveEnemies then
		return
	end

	local now = os.clock()
	local enemies = EnemyService:GetAllAliveEnemies()
	if #enemies == 0 then
		return
	end

	for turretIndex, turret in self._turrets do
		-- Check fire rate cooldown
		if (now - turret.lastFireTime) < GameConfig.TURRET.FIRE_RATE then
			continue
		end

		-- Find nearest alive enemy within range
		local nearestEnemy: any = nil
		local nearestDist = GameConfig.TURRET.RANGE + 1

		for _, enemy in enemies do
			local dist = (enemy.position - turret.position).Magnitude
			if dist < nearestDist and dist <= GameConfig.TURRET.RANGE then
				nearestDist = dist
				nearestEnemy = enemy
			end
		end

		if nearestEnemy then
			-- Fire at nearest enemy
			turret.lastFireTime = now

			-- Apply damage to enemy
			EnemyService:DamageEnemy(nearestEnemy.id, GameConfig.TURRET.DAMAGE)

			-- Send turret fire visual to all clients
			if RemoteService then
				RemoteService:FireAllClients("TurretFired", turretIndex, turret.position, nearestEnemy.position)
			end
		end
	end
end

----------------------------------------------------------------------
-- Utility
----------------------------------------------------------------------

--[[
	IsAllPlayersDead: Alias for AreAllPlayersDead for WaveService compatibility.

	@return boolean
]]
function CombatService:IsAllPlayersDead(): boolean
	return self:AreAllPlayersDead()
end

return CombatService
