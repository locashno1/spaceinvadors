--!strict
--[[
	EnemyService.luau
	Data-driven enemy system for Galactic Defenders.

	Manages all enemy lifecycle as pure data tables on the server:
	spawning in formations, movement tick (Scout drift, Hunter projectiles,
	Bomber suicide dive, Shield Drone aura, Sprinter jukes),
	collision detection (base + players), damage handling, death cleanup,
	and buffer-packed position sync at 10Hz via UnreliableRemoteEvent.

	NO Roblox Instances are created on the server for enemies.
	All visual rendering is handled client-side by EnemyController.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: CMBT-02 (Scout), CMBT-03 (Hunter), CMBT-04 (Bomber),
	              CMBT-05 (Shield Drone), CMBT-06 (Sprinter), CMBT-08 (custom NPC),
	              CMBT-09 (multi-direction), CMBT-14 (wave composition),
	              CMBT-16 (buffer sync)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- Forward-declare service references (resolved in OnStart via require)
local RemoteService: any = nil
local WaveService: any = nil
local CombatService: any = nil
local BossService: any = nil
local EconomyService: any = nil
local ScalingService: any = nil
local GameModeService: any = nil

----------------------------------------------------------------------
-- Type Definitions
----------------------------------------------------------------------

export type EnemyData = {
	id: number,
	enemyType: "Scout" | "Hunter" | "Bomber" | "ShieldDrone" | "Sprinter" | "BossMinion",
	position: Vector3,
	velocity: Vector3,
	hp: number,
	maxHp: number,
	state: "alive" | "dying" | "dead",
	spawnTime: number,
	lastAttackTime: number,
	targetPlayerId: number?,
	speed: number,
	damage: number,
	collisionDamage: number,
	-- Phase 4: Weapon effect fields
	slowFactor: number?,       -- 0-0.75, applied by Frost Ray
	slowRefreshTime: number?,  -- os.clock when slow was last applied/refreshed
	shieldDisabled: boolean?,  -- true when EMP disables shields
	shieldDisableTime: number?, -- os.clock when shield disable expires
	-- Phase 6: Bomber fields
	isCharging: boolean?,      -- true when bomber enters suicide charge
	chargeStartTime: number?,  -- os.clock when charge began
	chargeFired: boolean?,     -- true after BomberCharging remote sent to clients
	-- Phase 6: Sprinter fields
	jukeTimer: number?,        -- countdown to next juke
	jukeDirection: number?,    -- -1 or 1 lateral direction
	jukeRemaining: number?,    -- studs remaining in current juke
	-- Phase 6: Aura fields (computed per-tick by _tickAuras)
	shieldedBy: number?,       -- id of protecting ShieldDrone, nil if unprotected
}

type FormationType = "V" | "Line" | "Cluster"

----------------------------------------------------------------------
-- Module
----------------------------------------------------------------------

local EnemyService = {}

-- Internal state
local enemies: { EnemyData } = {}
local nextEnemyId: number = 1

-- Wave spawning state
local currentWaveNumber: number = 0
local totalWaveEnemies: number = 0
local spawnedCount: number = 0
local spawnQueue: { { enemyType: string, position: Vector3, spawnDelay: number } } = {}
local spawnTimer: number = 0
local spawnInterval: number = 2.0
local hpMultiplier: number = 1.0
local speedMultiplier: number = 1.0
local isSpawning: boolean = false

-- Sync state
local syncAccumulator: number = 0
local syncInterval: number = 1 / GameConfig.NETWORK.ENEMY_SYNC_RATE

-- Phase 6: Shield aura update throttle
local auraUpdateAccumulator: number = 0
local AURA_UPDATE_INTERVAL: number = 0.5 -- Send aura updates every 0.5s

-- Constants
local POSITION_SCALE = GameConfig.NETWORK.POSITION_SCALE
local BYTES_PER_ENEMY = GameConfig.NETWORK.BYTES_PER_ENEMY
local BASE_TARGET = GameConfig.BASE_TARGET

----------------------------------------------------------------------
-- Formation Patterns
----------------------------------------------------------------------

--[[
	_getFormationOffsets: Generate position offsets for a formation.
	V-shape: center ahead, wings behind at lateral offsets.
	Line: perpendicular to movement with even spacing.
	Cluster: random offsets within a radius.

	@param formationType FormationType
	@param count number -- enemies in the group (2-5)
	@param movementDir Vector3 -- unit direction toward base
	@return { Vector3 } -- offset positions
]]
local function _getFormationOffsets(formationType: FormationType, count: number, movementDir: Vector3): { Vector3 }
	local offsets: { Vector3 } = {}

	-- Get perpendicular direction (cross with up)
	local perp = movementDir:Cross(Vector3.yAxis)
	if perp.Magnitude < 0.01 then
		perp = Vector3.xAxis
	else
		perp = perp.Unit
	end

	if formationType == "V" then
		-- V-shape: center at front, wings behind at lateral offsets
		local wingSpacing = 8
		local depthSpacing = 6
		for i = 1, count do
			if i == 1 then
				-- Lead enemy at center
				table.insert(offsets, Vector3.zero)
			else
				-- Wing enemies: alternate left/right, further back
				local side = if i % 2 == 0 then -1 else 1
				local wingIndex = math.ceil((i - 1) / 2)
				local lateralOffset = perp * (wingSpacing * wingIndex * side)
				local depthOffset = movementDir * (-depthSpacing * wingIndex)
				table.insert(offsets, lateralOffset + depthOffset)
			end
		end
	elseif formationType == "Line" then
		-- Line: perpendicular to movement direction
		local spacing = 6
		local startOffset = -(count - 1) * spacing / 2
		for i = 1, count do
			local lateralOffset = perp * (startOffset + (i - 1) * spacing)
			table.insert(offsets, lateralOffset)
		end
	else -- "Cluster"
		-- Cluster: random offsets within 5-stud radius
		for _ = 1, count do
			local angle = math.random() * math.pi * 2
			local radius = math.random() * 5
			local offset = perp * (math.cos(angle) * radius) + Vector3.yAxis * (math.sin(angle) * radius * 0.3)
			table.insert(offsets, offset)
		end
	end

	return offsets
end

--[[
	_pickFormationType: Randomly select a formation type.
	@return FormationType
]]
local function _pickFormationType(): FormationType
	local roll = math.random(1, 3)
	if roll == 1 then
		return "V"
	elseif roll == 2 then
		return "Line"
	else
		return "Cluster"
	end
end

----------------------------------------------------------------------
-- Spawning
----------------------------------------------------------------------

--[[
	_getSpawnPosition: Pick a random spawn position from active directions.
	@param directions { string } -- active spawn direction keys
	@return Vector3 -- spawn position
]]
local function _getSpawnPosition(directions: { string }): Vector3
	-- Collect all available spawn points from active directions
	local available: { Vector3 } = {}
	for _, dir in directions do
		local points = GameConfig.SPAWN_POINTS[dir]
		if points then
			for _, point in points do
				table.insert(available, point)
			end
		end
	end

	if #available == 0 then
		-- Fallback to front center
		return Vector3.new(0, 15, -230)
	end

	return available[math.random(1, #available)]
end

--[[
	_queueSpawnGroup: Queue a group of enemies for spawning in formation.
	Fires portal warning to clients immediately; enemies appear after delay.
	Enemy type is determined by WaveService composition rolling.

	@param groupSize number -- enemies in this group
	@param directions { string } -- active spawn directions
	@param rollEnemyType function? -- composition roller from WaveService
]]
local function _queueSpawnGroup(groupSize: number, directions: { string }, rollEnemyType: ((number) -> string)?)
	local spawnPos = _getSpawnPosition(directions)
	local movementDir = (BASE_TARGET - spawnPos).Unit
	local formation = _pickFormationType()
	local offsets = _getFormationOffsets(formation, groupSize, movementDir)

	local spawnDelay = 2.0 + math.random() * 1.0 -- 2-3 seconds warning

	for _, offset in offsets do
		-- Determine enemy type via composition roller or fallback
		local enemyType: string
		if rollEnemyType then
			enemyType = rollEnemyType(currentWaveNumber)
		else
			-- Legacy fallback (pre-Phase 6)
			if currentWaveNumber >= 4 then
				local hunterRatio = math.min(0.5, 0.2 + (currentWaveNumber - 4) * 0.03)
				if math.random() < hunterRatio then
					enemyType = "Hunter"
				else
					enemyType = "Scout"
				end
			else
				enemyType = "Scout"
			end
		end

		local finalPos = spawnPos + offset

		table.insert(spawnQueue, {
			enemyType = enemyType,
			position = finalPos,
			spawnDelay = spawnDelay,
		})
	end
end

--[[
	_spawnEnemy: Create a new enemy data entry and notify clients.

	@param enemyType string -- "Scout", "Hunter", "Bomber", "ShieldDrone", or "Sprinter"
	@param position Vector3 -- spawn position
	@param spawnDelay number -- seconds before enemy appears (for portal effect)
]]
local function _spawnEnemy(enemyType: string, position: Vector3, spawnDelay: number)
	local template = GameConfig.ENEMIES[enemyType]
	if not template then
		warn("[EnemyService] Unknown enemy type: " .. enemyType)
		return
	end

	local id = nextEnemyId
	nextEnemyId += 1

	-- Phase 8: Calculate combined HP multiplier (wave scaling * player scaling * mode)
	local combinedHPMult = hpMultiplier
	if ScalingService then
		combinedHPMult = combinedHPMult * ScalingService:GetEnemyHPMultiplier()
	end
	if GameModeService then
		combinedHPMult = combinedHPMult * GameModeService:GetHPMultiplier()
	end

	-- Phase 8: Calculate damage multiplier (mode)
	local damageMult = 1.0
	if GameModeService then
		damageMult = GameModeService:GetDamageMultiplier()
	end

	local enemyHP = math.floor(template.hp * combinedHPMult)
	local enemyDamage = math.floor(template.damage * damageMult)
	local enemyCollisionDamage = math.floor(template.collisionDamage * damageMult)
	local enemySpeed = template.speed * speedMultiplier

	-- Phase 8: Apply wave modifier effects at spawn time
	if GameModeService and GameModeService.GetActiveWaveModifier then
		local modifier = GameModeService:GetActiveWaveModifier()
		if modifier then
			if modifier.effect == "speed_x2" then
				-- All enemies move 2x faster
				enemySpeed = enemySpeed * 2
			elseif modifier.effect == "bomber_hp_x2" and enemyType == "Bomber" then
				-- Bombers have +100% HP
				enemyHP = enemyHP * 2
			elseif modifier.effect == "swarm" then
				-- -30% HP (count increase handled in WaveService/GetWaveParameters)
				enemyHP = math.max(1, math.floor(enemyHP * 0.7))
			elseif modifier.effect == "hunter_fire_x2" then
				-- Hunter fire rate handled in _tickHunter (reads modifier at tick time)
				-- No spawn-time adjustment needed for this modifier
			elseif modifier.effect == "all_shielded" then
				-- Shield aura applied globally -- handled below after spawn
			end
		end
	end

	local enemy: EnemyData = {
		id = id,
		enemyType = enemyType :: "Scout" | "Hunter" | "Bomber" | "ShieldDrone" | "Sprinter",
		position = position,
		velocity = Vector3.zero,
		hp = enemyHP,
		maxHp = enemyHP,
		state = "alive",
		spawnTime = os.clock() + spawnDelay, -- actual activation time
		lastAttackTime = 0,
		targetPlayerId = nil,
		speed = enemySpeed,
		damage = enemyDamage,
		collisionDamage = enemyCollisionDamage,
		-- Phase 4: Weapon effect fields (initialized to neutral)
		slowFactor = 0,
		slowRefreshTime = 0,
		shieldDisabled = false,
		shieldDisableTime = 0,
		-- Phase 6: Bomber fields
		isCharging = false,
		chargeStartTime = 0,
		chargeFired = false,
		-- Phase 6: Sprinter fields (randomize initial juke timer)
		jukeTimer = if enemyType == "Sprinter" then (template.jukeIntervalMin + math.random() * (template.jukeIntervalMax - template.jukeIntervalMin)) else 0,
		jukeDirection = 0,
		jukeRemaining = 0,
		-- Phase 6: Aura fields
		shieldedBy = nil,
	}

	-- Phase 8: "all_shielded" modifier -- mark enemy as shielded by a virtual source
	if GameModeService and GameModeService.GetActiveWaveModifier then
		local modifier = GameModeService:GetActiveWaveModifier()
		if modifier and modifier.effect == "all_shielded" then
			enemy.shieldedBy = -1 -- virtual shield source (not a real drone id)
		end
	end

	table.insert(enemies, enemy)
	spawnedCount += 1

	-- Notify clients (include spawn delay so client shows portal first)
	if RemoteService then
		RemoteService:FireAllClients("EnemySpawned", id, enemyType, position, spawnDelay)
	end

	-- Check if all enemies for this wave have been spawned
	if spawnedCount >= totalWaveEnemies then
		isSpawning = false
		if WaveService and WaveService.NotifyAllEnemiesSpawned then
			WaveService:NotifyAllEnemiesSpawned()
		end
	end
end

----------------------------------------------------------------------
-- Movement & Behavior Tick
----------------------------------------------------------------------

--[[
	_getNearestPlayer: Find the nearest alive player character to a position.

	@param position Vector3 -- reference position
	@param maxRange number -- maximum search range in studs
	@return (Player?, Vector3?, number) -- player, position, distance (or nil)
]]
local function _getNearestPlayer(position: Vector3, maxRange: number): (Player?, Vector3?, number)
	local nearestPlayer: Player? = nil
	local nearestPos: Vector3? = nil
	local nearestDist: number = maxRange

	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if rootPart and humanoid and humanoid.Health > 0 then
				local dist = (rootPart.Position - position).Magnitude
				if dist < nearestDist then
					nearestDist = dist
					nearestPlayer = player
					nearestPos = rootPart.Position
				end
			end
		end
	end

	return nearestPlayer, nearestPos, nearestDist
end

--[[
	_tickScout: Update Scout enemy movement -- fly toward base with lateral drift.

	@param enemy EnemyData
	@param dt number -- delta time
]]
local function _tickScout(enemy: EnemyData, dt: number)
	local baseDir = (BASE_TARGET - enemy.position)
	if baseDir.Magnitude < 0.1 then
		return
	end
	baseDir = baseDir.Unit

	-- Lateral drift using sinusoidal oscillation
	local config = GameConfig.ENEMIES.Scout
	local driftFreq = config.driftFrequency
	local driftAmp = config.driftAmplitude

	-- Calculate perpendicular direction for drift
	local perp = baseDir:Cross(Vector3.yAxis)
	if perp.Magnitude < 0.01 then
		perp = Vector3.xAxis
	else
		perp = perp.Unit
	end

	-- Apply sinusoidal drift offset per enemy (use id for phase offset)
	local driftOffset = math.sin(os.clock() * driftFreq * 2 * math.pi + enemy.id * 1.7) * driftAmp
	local driftVector = perp * driftOffset * dt

	-- Apply slow factor from Frost Ray (Phase 4)
	local effectiveSpeed = enemy.speed * (1 - (enemy.slowFactor or 0))

	-- Move toward base
	local moveVector = baseDir * effectiveSpeed * dt
	enemy.position = enemy.position + moveVector + driftVector
end

--[[
	_tickHunter: Update Hunter enemy movement and projectile firing.

	@param enemy EnemyData
	@param dt number -- delta time
]]
local function _tickHunter(enemy: EnemyData, dt: number)
	-- Move toward base (same as scout but with less drift)
	local baseDir = (BASE_TARGET - enemy.position)
	if baseDir.Magnitude < 0.1 then
		return
	end
	baseDir = baseDir.Unit

	local config = GameConfig.ENEMIES.Hunter

	-- Smaller lateral drift for hunters (half of scout)
	local driftAmp = 1.5
	local driftFreq = 0.3
	local perp = baseDir:Cross(Vector3.yAxis)
	if perp.Magnitude < 0.01 then
		perp = Vector3.xAxis
	else
		perp = perp.Unit
	end

	local driftOffset = math.sin(os.clock() * driftFreq * 2 * math.pi + enemy.id * 2.3) * driftAmp
	local driftVector = perp * driftOffset * dt

	-- Apply slow factor from Frost Ray (Phase 4)
	local effectiveSpeed = enemy.speed * (1 - (enemy.slowFactor or 0))

	local moveVector = baseDir * effectiveSpeed * dt
	enemy.position = enemy.position + moveVector + driftVector

	-- Projectile firing logic
	local now = os.clock()

	-- Phase 8: Apply "hunter_fire_x2" wave modifier (halve fire interval)
	local effectiveFireInterval = config.fireInterval
	if GameModeService and GameModeService.GetActiveWaveModifier then
		local modifier = GameModeService:GetActiveWaveModifier()
		if modifier and modifier.effect == "hunter_fire_x2" then
			effectiveFireInterval = effectiveFireInterval * 0.5
		end
	end

	if (now - enemy.lastAttackTime) >= effectiveFireInterval then
		-- Find nearest player within fire range
		local targetPlayer, targetPos, _targetDist = _getNearestPlayer(enemy.position, config.fireRange)
		if targetPlayer and targetPos then
			enemy.lastAttackTime = now
			enemy.targetPlayerId = targetPlayer.UserId

			-- Server-side instant raycast for hit detection
			local direction = (targetPos - enemy.position).Unit
			local raycastParams = RaycastParams.new()
			raycastParams.FilterType = Enum.RaycastFilterType.Include
			-- Include player characters
			local filterList: { Instance } = {}
			for _, player in Players:GetPlayers() do
				if player.Character then
					table.insert(filterList, player.Character)
				end
			end
			raycastParams.FilterDescendantsInstances = filterList

			-- Phase 8: Apply mode damage multiplier to projectile damage
			local projDamage = config.projectileDamage
			if GameModeService then
				projDamage = math.floor(projDamage * GameModeService:GetDamageMultiplier())
			end

			local result = workspace:Raycast(enemy.position, direction * config.fireRange, raycastParams)
			if result and result.Instance then
				local hitCharacter = result.Instance:FindFirstAncestorOfClass("Model")
				if hitCharacter then
					local hitPlayer = Players:GetPlayerFromCharacter(hitCharacter)
					if hitPlayer and CombatService and CombatService.DamagePlayer then
						CombatService:DamagePlayer(hitPlayer, projDamage, "Hunter")
					end
				end
			end

			-- Fire visual projectile event to clients
			if RemoteService then
				RemoteService:FireAllClients("HunterProjectile", enemy.id, enemy.position, targetPos)
			end
		end
	end
end

----------------------------------------------------------------------
-- Phase 6: New Enemy Tick Functions
----------------------------------------------------------------------

--[[
	_detonateBomber: Handle bomber suicide detonation.
	Marks bomber dead atomically, deals AoE damage to players and base,
	fires client VFX remote.

	@param enemy EnemyData
]]
local function _detonateBomber(enemy: EnemyData)
	-- Mark dead IMMEDIATELY to prevent double-counting
	enemy.state = "dead"

	local config = GameConfig.ENEMIES.Bomber
	local detonationDamage = config.detonationDamage
	local detonationRadius = config.detonationRadius

	-- Phase 8: Apply mode damage multiplier to detonation damage
	if GameModeService then
		detonationDamage = math.floor(detonationDamage * GameModeService:GetDamageMultiplier())
	end

	-- AoE damage to all players within detonation radius
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if rootPart and humanoid and humanoid.Health > 0 then
				local dist = (enemy.position - rootPart.Position).Magnitude
				if dist < detonationRadius then
					if CombatService and CombatService.DamagePlayer then
						CombatService:DamagePlayer(player, detonationDamage, "Bomber")
					end
				end
			end
		end
	end

	-- AoE damage to base if within detonation radius
	local baseDist = (enemy.position - BASE_TARGET).Magnitude
	if baseDist < detonationRadius then
		if CombatService and CombatService.DamageBase then
			CombatService:DamageBase(detonationDamage, "Bomber")
		end
	end

	-- Fire detonation VFX remote to all clients
	if RemoteService then
		RemoteService:FireAllClients("BomberDetonated", enemy.position, detonationRadius)
	end

	-- Fire EnemyDied remote for kill credit (no killer player -- suicide)
	if RemoteService then
		RemoteService:FireAllClients("EnemyDied", enemy.id)
	end

	-- Notify WaveService
	if WaveService and WaveService.NotifyEnemyDied then
		WaveService:NotifyEnemyDied()
	end
end

--[[
	_tickBomber: Update Bomber enemy movement -- fly toward nearest player or base,
	enter charge state within chargeDistance, detonate on proximity.

	@param enemy EnemyData
	@param dt number -- delta time
]]
local function _tickBomber(enemy: EnemyData, dt: number)
	local config = GameConfig.ENEMIES.Bomber

	-- Find nearest player
	local _nearestPlayer, nearestPlayerPos, nearestPlayerDist = _getNearestPlayer(enemy.position, 9999)

	-- Compare player distance vs base distance -- target whichever is closer
	local baseDist = (BASE_TARGET - enemy.position).Magnitude
	local targetPos: Vector3
	local targetDist: number

	if nearestPlayerPos and nearestPlayerDist < baseDist then
		targetPos = nearestPlayerPos
		targetDist = nearestPlayerDist
	else
		targetPos = BASE_TARGET
		targetDist = baseDist
	end

	local moveDir = (targetPos - enemy.position)
	if moveDir.Magnitude < 0.1 then
		return
	end
	moveDir = moveDir.Unit

	-- Apply slow factor from Frost Ray
	local effectiveSpeed = enemy.speed * (1 - (enemy.slowFactor or 0))

	-- Check if should enter charge state
	if targetDist <= config.chargeDistance then
		if not enemy.isCharging then
			enemy.isCharging = true
			enemy.chargeStartTime = os.clock()
		end

		-- Apply charge speed multiplier
		effectiveSpeed = effectiveSpeed * config.chargeSpeedMultiplier

		-- Fire BomberCharging remote once per bomber
		if not enemy.chargeFired and RemoteService then
			enemy.chargeFired = true
			RemoteService:FireAllClients("BomberCharging", enemy.id)
		end
	end

	-- Move toward target
	enemy.position = enemy.position + moveDir * effectiveSpeed * dt

	-- Check detonation proximity
	-- Re-check distances after movement
	local postMoveDist: number
	if nearestPlayerPos and nearestPlayerDist < baseDist then
		-- Re-check against player position
		local closestPlayerDist = 9999
		for _, player in Players:GetPlayers() do
			local character = player.Character
			if character then
				local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local humanoid = character:FindFirstChildOfClass("Humanoid")
				if rootPart and humanoid and humanoid.Health > 0 then
					local dist = (enemy.position - rootPart.Position).Magnitude
					if dist < closestPlayerDist then
						closestPlayerDist = dist
					end
				end
			end
		end
		postMoveDist = math.min(closestPlayerDist, (enemy.position - BASE_TARGET).Magnitude)
	else
		postMoveDist = (enemy.position - BASE_TARGET).Magnitude
	end

	if postMoveDist < config.detonationRadius then
		_detonateBomber(enemy)
	end
end

--[[
	_tickShieldDrone: Update Shield Drone enemy movement -- straight path toward base.
	No lateral drift (support role). Aura logic is handled separately by _tickAuras.

	@param enemy EnemyData
	@param dt number -- delta time
]]
local function _tickShieldDrone(enemy: EnemyData, dt: number)
	local baseDir = (BASE_TARGET - enemy.position)
	if baseDir.Magnitude < 0.1 then
		return
	end
	baseDir = baseDir.Unit

	-- Apply slow factor from Frost Ray
	local effectiveSpeed = enemy.speed * (1 - (enemy.slowFactor or 0))

	-- Move toward base (straight path, no drift)
	local moveVector = baseDir * effectiveSpeed * dt
	enemy.position = enemy.position + moveVector
end

--[[
	_tickSprinter: Update Sprinter enemy movement -- fast approach with random lateral jukes.
	Combines forward movement toward base with periodic lateral jukes.
	Clamps position to playable X bounds to prevent wall clipping.

	@param enemy EnemyData
	@param dt number -- delta time
]]
local function _tickSprinter(enemy: EnemyData, dt: number)
	local config = GameConfig.ENEMIES.Sprinter

	-- Calculate base direction toward target
	local baseDir = (BASE_TARGET - enemy.position)
	if baseDir.Magnitude < 0.1 then
		return
	end
	baseDir = baseDir.Unit

	-- Calculate perpendicular direction for lateral jukes
	local perp = baseDir:Cross(Vector3.yAxis)
	if perp.Magnitude < 0.01 then
		perp = Vector3.xAxis
	else
		perp = perp.Unit
	end

	-- Apply slow factor
	local slowMult = (1 - (enemy.slowFactor or 0))
	local effectiveSpeed = enemy.speed * slowMult

	-- Juke logic
	local jukeMovement = Vector3.zero
	local jukeRemaining = enemy.jukeRemaining or 0

	if jukeRemaining > 0 then
		-- Currently in a juke: apply lateral movement
		local jukeStep = config.jukeSpeed * slowMult * dt
		jukeStep = math.min(jukeStep, jukeRemaining) -- Don't overshoot
		jukeMovement = perp * ((enemy.jukeDirection or 1) * jukeStep)
		enemy.jukeRemaining = jukeRemaining - jukeStep
	else
		-- Not juking: decrement timer
		local timer = (enemy.jukeTimer or 0) - dt
		if timer <= 0 then
			-- Start new juke
			enemy.jukeDirection = if math.random() > 0.5 then 1 else -1
			enemy.jukeRemaining = config.jukeDistanceMin + math.random() * (config.jukeDistanceMax - config.jukeDistanceMin)
			enemy.jukeTimer = config.jukeIntervalMin + math.random() * (config.jukeIntervalMax - config.jukeIntervalMin)
		else
			enemy.jukeTimer = timer
		end
	end

	-- Combine forward movement + lateral juke
	local forwardMove = baseDir * effectiveSpeed * dt
	enemy.position = enemy.position + forwardMove + jukeMovement

	-- IMPORTANT: Clamp position to playable X bounds to prevent wall clipping (pitfall #6)
	local clampedX = math.clamp(enemy.position.X, -80, 80)
	if clampedX ~= enemy.position.X then
		enemy.position = Vector3.new(clampedX, enemy.position.Y, enemy.position.Z)
		-- Reset juke when hitting bounds to prevent stuck-at-wall behavior
		enemy.jukeRemaining = 0
	end
end

----------------------------------------------------------------------
-- Phase 6: Boss Minion Tick Function
----------------------------------------------------------------------

--[[
	_tickBossMinion: Update BossMinion enemy movement and heal logic.
	Moves toward BASE_TARGET like a Scout (with slight drift) at BOSS.MINION.speed.
	While within BOSS.MINION.healRange of the boss position, heals a random
	active weak point via BossService:HealWeakPoint().

	@param enemy EnemyData
	@param dt number -- delta time
]]
local function _tickBossMinion(enemy: EnemyData, dt: number)
	local BOSS = GameConfig.BOSS
	local minionConfig = BOSS.MINION

	-- Movement: toward base target with slight drift (similar to Scout)
	local baseDir = (BASE_TARGET - enemy.position)
	if baseDir.Magnitude < 0.1 then
		return
	end
	baseDir = baseDir.Unit

	local perp = baseDir:Cross(Vector3.yAxis)
	if perp.Magnitude < 0.01 then
		perp = Vector3.xAxis
	else
		perp = perp.Unit
	end

	-- Slight drift (less than Scout)
	local driftOffset = math.sin(os.clock() * 0.4 * 2 * math.pi + enemy.id * 2.1) * 1.5
	local driftVector = perp * driftOffset * dt

	-- Apply slow factor from Frost Ray
	local effectiveSpeed = enemy.speed * (1 - (enemy.slowFactor or 0))

	local moveVector = baseDir * effectiveSpeed * dt
	enemy.position = enemy.position + moveVector + driftVector

	-- Heal mechanic: if within healRange of boss, heal a weak point
	if BossService and BossService.IsBossActive and BossService:IsBossActive() then
		local dist = (enemy.position - BOSS.POSITION).Magnitude
		if dist <= minionConfig.healRange then
			BossService:HealWeakPoint(minionConfig.healRate * dt)
		end
	end
end

--[[
	_tickAuras: Process Shield Drone aura protection for all alive enemies.
	Called AFTER all individual enemy ticks complete.

	First pass: clear shieldedBy on ALL alive enemies.
	Second pass: for each alive ShieldDrone (not shield-disabled), mark all
	nearby alive enemies within auraRadius as shieldedBy = drone.id.

	Performance optimization: skips entirely if no alive ShieldDrones exist.
]]
local function _tickAuras()
	-- Phase 8: Check for "all_shielded" wave modifier
	local allShielded = false
	if GameModeService and GameModeService.GetActiveWaveModifier then
		local modifier = GameModeService:GetActiveWaveModifier()
		if modifier and modifier.effect == "all_shielded" then
			allShielded = true
		end
	end

	-- First: collect alive ShieldDrones that are not shield-disabled
	local activeDrones: { EnemyData } = {}
	for _, enemy in enemies do
		if enemy.state == "alive" and enemy.enemyType == "ShieldDrone" and not enemy.shieldDisabled then
			table.insert(activeDrones, enemy)
		end
	end

	-- Performance optimization: if no active drones and no all_shielded modifier, clear all and skip
	if #activeDrones == 0 and not allShielded then
		for _, enemy in enemies do
			if enemy.state == "alive" then
				enemy.shieldedBy = nil
			end
		end
		return
	end

	local auraRadius = GameConfig.ENEMIES.ShieldDrone.auraRadius

	-- First pass: clear shieldedBy on ALL alive enemies
	for _, enemy in enemies do
		if enemy.state == "alive" then
			enemy.shieldedBy = nil
		end
	end

	-- Phase 8: If "all_shielded" modifier active, mark ALL alive enemies as shielded
	if allShielded then
		for _, enemy in enemies do
			if enemy.state == "alive" then
				enemy.shieldedBy = -1 -- virtual shield source
			end
		end
		return -- Skip drone-based aura check (already fully shielded)
	end

	-- Second pass: for each active drone, mark nearby enemies
	for _, drone in activeDrones do
		for _, enemy in enemies do
			if enemy.state == "alive" and enemy.id ~= drone.id then
				local dist = (enemy.position - drone.position).Magnitude
				if dist <= auraRadius then
					enemy.shieldedBy = drone.id
				end
			end
		end
	end
end

----------------------------------------------------------------------
-- Damage Handling
----------------------------------------------------------------------

--[[
	DamageEnemy: Apply damage to an enemy. Called by CombatService when
	a player hits an enemy. Phase 6: checks shieldedBy for damage reduction.

	@param enemyId number -- target enemy id
	@param damage number -- damage amount
	@param sourcePosition Vector3? -- position of damage source for knockback direction
	@return boolean -- true if the enemy was killed
]]
function EnemyService:DamageEnemy(enemyId: number, damage: number, sourcePosition: Vector3?): boolean
	-- Find the enemy
	for _, enemy in enemies do
		if enemy.id == enemyId and enemy.state == "alive" then
			-- Phase 6: Shield Drone aura damage reduction
			local effectiveDamage = damage
			if enemy.shieldedBy ~= nil then
				local auraReduction = GameConfig.ENEMIES.ShieldDrone.auraReduction
				effectiveDamage = math.max(1, math.floor(damage * (1 - auraReduction)))
			end

			enemy.hp -= effectiveDamage

			-- Apply knockback from damage source (1.5 studs)
			if sourcePosition then
				local knockbackDir = (enemy.position - sourcePosition)
				if knockbackDir.Magnitude > 0.01 then
					knockbackDir = knockbackDir.Unit
					enemy.position = enemy.position + knockbackDir * 1.5
				end
			end

			-- Notify clients of hit for HP bar + flash feedback
			if RemoteService then
				RemoteService:FireAllClients("EnemyHit", enemyId, enemy.hp, enemy.maxHp)
			end

			if enemy.hp <= 0 then
				-- Enemy killed
				enemy.hp = 0
				enemy.state = "dead"

				-- Notify clients
				if RemoteService then
					RemoteService:FireAllClients("EnemyDied", enemyId)
				end

				-- Notify WaveService
				if WaveService and WaveService.NotifyEnemyDied then
					WaveService:NotifyEnemyDied()
				end

				-- Phase 7: Star drop roll (10% chance per alien kill)
				-- Only for regular enemies (not BossMinions, not base-collision deaths)
				if enemy.enemyType ~= "BossMinion" and EconomyService and EconomyService.SpawnStarPickup then
					if math.random() <= GameConfig.ECONOMY.STAR_DROP_CHANCE then
						EconomyService:SpawnStarPickup(
							enemy.position,
							GameConfig.ECONOMY.STAR_DROP_VALUE
						)
					end
				end

				return true
			end

			return false
		end
	end

	return false
end

----------------------------------------------------------------------
-- Buffer-Packed Position Sync
----------------------------------------------------------------------

--[[
	_packPositions: Pack all alive enemy positions into a binary buffer.
	8 bytes per enemy: uint16 id + 3x int16 position (scaled by POSITION_SCALE).
	Clamps positions to prevent int16 overflow.

	@return buffer -- packed position data
]]
local function _packPositions(): buffer
	-- Count alive enemies first
	local aliveCount = 0
	for _, enemy in enemies do
		if enemy.state == "alive" and os.clock() >= enemy.spawnTime then
			aliveCount += 1
		end
	end

	local buf = buffer.create(aliveCount * BYTES_PER_ENEMY)
	local offset = 0

	for _, enemy in enemies do
		if enemy.state == "alive" and os.clock() >= enemy.spawnTime then
			-- Clamp positions before int16 write (Pitfall 8)
			local sx = math.clamp(math.floor(enemy.position.X * POSITION_SCALE), -32000, 32000)
			local sy = math.clamp(math.floor(enemy.position.Y * POSITION_SCALE), -32000, 32000)
			local sz = math.clamp(math.floor(enemy.position.Z * POSITION_SCALE), -32000, 32000)

			buffer.writeu16(buf, offset, enemy.id)
			buffer.writei16(buf, offset + 2, sx)
			buffer.writei16(buf, offset + 4, sy)
			buffer.writei16(buf, offset + 6, sz)
			offset += BYTES_PER_ENEMY
		end
	end

	return buf
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization during bootstrap.
	No yielding allowed. Sets up internal state.
]]
function EnemyService:OnInit()
	enemies = {}
	nextEnemyId = 1
	currentWaveNumber = 0
	totalWaveEnemies = 0
	spawnedCount = 0
	spawnQueue = {}
	spawnTimer = 0
	spawnInterval = 2.0
	hpMultiplier = 1.0
	speedMultiplier = 1.0
	isSpawning = false
	syncAccumulator = 0
	auraUpdateAccumulator = 0
end

--[[
	OnStart: Async startup after all services initialized.
	Resolves service references, connects Heartbeat for movement tick + sync.
]]
function EnemyService:OnStart()
	-- Resolve service references
	local ServerServices = script.Parent
	local ok

	ok, RemoteService = pcall(function()
		return require(ServerServices:FindFirstChild("RemoteService"))
	end)
	if not ok then
		warn("[EnemyService] RemoteService not found -- networking disabled")
		RemoteService = nil
	end

	ok, WaveService = pcall(function()
		return require(ServerServices:FindFirstChild("WaveService"))
	end)
	if not ok then
		warn("[EnemyService] WaveService not found")
		WaveService = nil
	end

	ok, CombatService = pcall(function()
		return require(ServerServices:FindFirstChild("CombatService"))
	end)
	if not ok then
		CombatService = nil
	end

	-- Phase 6: Resolve BossService for boss minion heal logic
	ok, BossService = pcall(function()
		return require(ServerServices:FindFirstChild("BossService"))
	end)
	if not ok then
		BossService = nil
	end

	-- Phase 7: Resolve EconomyService for Star drop spawning on enemy death
	ok, EconomyService = pcall(function()
		return require(ServerServices:FindFirstChild("EconomyService"))
	end)
	if not ok then
		EconomyService = nil
	end

	-- Phase 8: Resolve ScalingService for player-count HP/damage scaling
	ok, ScalingService = pcall(function()
		return require(ServerServices:FindFirstChild("ScalingService"))
	end)
	if not ok then
		ScalingService = nil
	end

	-- Phase 8: Resolve GameModeService for mode-specific multipliers and wave modifiers
	ok, GameModeService = pcall(function()
		return require(ServerServices:FindFirstChild("GameModeService"))
	end)
	if not ok then
		GameModeService = nil
	end

	-- Main Heartbeat loop: movement tick, collision, spawn queue, position sync
	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()

		------------------------------------------------------------
		-- Process spawn queue (staggered spawning with interval)
		------------------------------------------------------------
		if isSpawning and #spawnQueue > 0 then
			spawnTimer += dt
			if spawnTimer >= spawnInterval then
				spawnTimer = 0

				-- Spawn a group (2-4 enemies)
				local groupSize = math.min(math.random(2, 4), #spawnQueue)
				for _ = 1, groupSize do
					local entry = table.remove(spawnQueue, 1)
					if entry then
						_spawnEnemy(entry.enemyType, entry.position, entry.spawnDelay)
					end
				end

				-- If spawn queue empty but haven't spawned all, queue more
				if #spawnQueue == 0 and spawnedCount < totalWaveEnemies then
					local remaining = totalWaveEnemies - spawnedCount
					local nextGroupSize = math.min(math.random(2, 4), remaining)
					if WaveService and WaveService.GetActiveSpawnDirections then
						local directions = WaveService:GetActiveSpawnDirections(currentWaveNumber)
						-- Use composition rolling if available
						local rollFn: ((number) -> string)? = nil
						if WaveService.RollEnemyTypeForWave then
							rollFn = function(wave: number): string
								return WaveService:RollEnemyTypeForWave(wave)
							end
						end
						_queueSpawnGroup(nextGroupSize, directions, rollFn)
					end
				end
			end
		end

		------------------------------------------------------------
		-- Movement tick + collision detection
		------------------------------------------------------------
		for _, enemy in enemies do
			if enemy.state ~= "alive" then
				continue
			end

			-- Skip enemies still in portal phase (not yet activated)
			if now < enemy.spawnTime then
				continue
			end

			-- Movement based on type
			if enemy.enemyType == "Scout" then
				_tickScout(enemy, dt)
			elseif enemy.enemyType == "Hunter" then
				_tickHunter(enemy, dt)
			elseif enemy.enemyType == "Bomber" then
				_tickBomber(enemy, dt)
			elseif enemy.enemyType == "ShieldDrone" then
				_tickShieldDrone(enemy, dt)
			elseif enemy.enemyType == "Sprinter" then
				_tickSprinter(enemy, dt)
			elseif enemy.enemyType == "BossMinion" then
				_tickBossMinion(enemy, dt)
			end

			-- Phase 4: Slow decay -- reduce slowFactor when not refreshed recently
			if (enemy.slowFactor or 0) > 0 then
				local timeSinceRefresh = now - (enemy.slowRefreshTime or 0)
				if timeSinceRefresh > 0.5 then
					enemy.slowFactor = math.max(0, (enemy.slowFactor :: number) - 0.10 * dt)
				end
			end

			-- Phase 4: Shield disable expiry
			if enemy.shieldDisabled and (enemy.shieldDisableTime or 0) > 0 and now >= (enemy.shieldDisableTime :: number) then
				enemy.shieldDisabled = false
				enemy.shieldDisableTime = 0
			end

			-- Skip base collision for Bombers (they have detonation logic in _tickBomber)
			if enemy.enemyType == "Bomber" then
				-- Bomber handles its own proximity/detonation checks
				-- Still check player collision below
			else
				-- Check collision with base
				local baseDist = (enemy.position - BASE_TARGET).Magnitude
				if baseDist < 8 then
					-- Enemy reached the base
					if CombatService and CombatService.DamageBase then
						CombatService:DamageBase(enemy.damage * hpMultiplier, enemy.enemyType)
					end

					enemy.state = "dead"

					if RemoteService then
						RemoteService:FireAllClients("EnemyDied", enemy.id)
					end

					if WaveService and WaveService.NotifyEnemyDied then
						WaveService:NotifyEnemyDied()
					end

					continue
				end
			end

			-- Check collision with players (5 stud radius)
			-- Skip for Bombers (handled by detonation logic)
			if enemy.enemyType ~= "Bomber" then
				for _, player in Players:GetPlayers() do
					local character = player.Character
					if character then
						local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
						local humanoid = character:FindFirstChildOfClass("Humanoid")
						if rootPart and humanoid and humanoid.Health > 0 then
							local dist = (enemy.position - rootPart.Position).Magnitude
							if dist < 5 then
								-- Damage player on collision
								if CombatService and CombatService.DamagePlayer then
									CombatService:DamagePlayer(player, enemy.collisionDamage, "EnemyCollision")
								end

								-- Push enemy back 3 studs
								local pushDir = (enemy.position - rootPart.Position)
								if pushDir.Magnitude > 0.01 then
									pushDir = pushDir.Unit
									enemy.position = enemy.position + pushDir * 3
								end
							end
						end
					end
				end
			end
		end

		------------------------------------------------------------
		-- Phase 6: Shield Drone aura pass (AFTER all movement ticks)
		------------------------------------------------------------
		_tickAuras()

		------------------------------------------------------------
		-- Phase 6: Periodic aura remote updates (throttled to 0.5s)
		------------------------------------------------------------
		auraUpdateAccumulator += dt
		if auraUpdateAccumulator >= AURA_UPDATE_INTERVAL then
			auraUpdateAccumulator = 0
			if RemoteService then
				for _, enemy in enemies do
					if enemy.state == "alive" and enemy.enemyType == "ShieldDrone" and not enemy.shieldDisabled then
						RemoteService:FireAllClients("ShieldAuraUpdate",
							enemy.id, enemy.position,
							GameConfig.ENEMIES.ShieldDrone.auraRadius, true)
					end
				end
			end
		end

		------------------------------------------------------------
		-- Dead enemy sweep (iterate backward, Pitfall 3)
		------------------------------------------------------------
		for i = #enemies, 1, -1 do
			if enemies[i].state == "dead" then
				table.remove(enemies, i)
			end
		end

		------------------------------------------------------------
		-- Buffer-packed position sync at 10Hz
		------------------------------------------------------------
		syncAccumulator += dt
		if syncAccumulator >= syncInterval then
			syncAccumulator = 0

			-- Only send if there are alive enemies
			local hasAlive = false
			for _, enemy in enemies do
				if enemy.state == "alive" and now >= enemy.spawnTime then
					hasAlive = true
					break
				end
			end

			if hasAlive and RemoteService then
				local buf = _packPositions()
				local bufLen = buffer.len(buf)

				-- Warn if approaching UnreliableRemoteEvent limit (Pitfall 1)
				if bufLen > 900 then
					warn("[EnemyService] Position buffer size " .. bufLen .. " bytes -- approaching 1000-byte limit")
				end

				-- Fire via UnreliableRemoteEvent for position data
				-- Use the RemoteEvent directly since RemoteService:FireAllClients uses
				-- Net:RemoteEvent which creates reliable events. For unreliable, access directly.
				local ure = ReplicatedStorage:FindFirstChild("EnemyPositions")
				if ure and ure:IsA("UnreliableRemoteEvent") then
					ure:FireAllClients(buf)
				elseif RemoteService then
					-- Fallback to reliable event if unreliable not available
					RemoteService:FireAllClients("EnemyPositions", buf)
				end
			end
		end
	end)
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

--[[
	SpawnWave: Begin spawning enemies for a wave. Called by WaveService
	when the Active state is entered.

	@param waveNumber number -- current wave number
]]
function EnemyService:SpawnWave(waveNumber: number)
	currentWaveNumber = waveNumber
	spawnedCount = 0
	spawnTimer = 0
	isSpawning = true

	-- Get wave parameters from WaveService (or calculate locally)
	if WaveService and WaveService.GetWaveParameters then
		local params = WaveService:GetWaveParameters(waveNumber)
		totalWaveEnemies = params.enemyCount
		hpMultiplier = params.hpMultiplier
		speedMultiplier = params.speedMultiplier
		spawnInterval = params.spawnInterval
	else
		-- Fallback calculation
		totalWaveEnemies = GameConfig.WAVE.INITIAL_ENEMY_COUNT + (waveNumber - 1) * GameConfig.WAVE.ENEMY_COUNT_INCREMENT
		hpMultiplier = GameConfig.WAVE.ENEMY_HP_SCALING ^ (waveNumber - 1)
		speedMultiplier = GameConfig.WAVE.ENEMY_SPEED_SCALING ^ (waveNumber - 1)
		spawnInterval = math.max(
			GameConfig.WAVE.SPAWN_INTERVAL_MIN,
			GameConfig.WAVE.SPAWN_INTERVAL_BASE - (waveNumber - 1) * 0.1
		)
	end

	-- Get active spawn directions
	local directions: { string } = { "FRONT" }
	if WaveService and WaveService.GetActiveSpawnDirections then
		directions = WaveService:GetActiveSpawnDirections(waveNumber)
	end

	-- Use composition rolling if available from WaveService
	local rollFn: ((number) -> string)? = nil
	if WaveService and WaveService.RollEnemyTypeForWave then
		rollFn = function(wave: number): string
			return WaveService:RollEnemyTypeForWave(wave)
		end
	end

	-- Queue initial spawn group
	local initialGroupSize = math.min(math.random(2, 4), totalWaveEnemies)
	_queueSpawnGroup(initialGroupSize, directions, rollFn)
end

--[[
	GetAliveCount: Returns the number of currently alive enemies.

	@return number
]]
function EnemyService:GetAliveCount(): number
	local count = 0
	for _, enemy in enemies do
		if enemy.state == "alive" then
			count += 1
		end
	end
	return count
end

--[[
	AreAllSpawned: Returns whether all enemies for the current wave have been spawned.

	@return boolean
]]
function EnemyService:AreAllSpawned(): boolean
	return not isSpawning and spawnedCount >= totalWaveEnemies
end

--[[
	GetSnapshot: Returns a simplified table of all alive enemies for late-joining
	players. Called by WaveService on PlayerAdded.

	@return { { id: number, enemyType: string, position: Vector3 } }
]]
function EnemyService:GetSnapshot(): { { id: number, enemyType: string, position: Vector3 } }
	local snapshot: { { id: number, enemyType: string, position: Vector3 } } = {}
	for _, enemy in enemies do
		if enemy.state == "alive" then
			table.insert(snapshot, {
				id = enemy.id,
				enemyType = enemy.enemyType,
				position = enemy.position,
			})
		end
	end
	return snapshot
end

--[[
	ClearAllEnemies: Remove all enemies and notify clients.
	Called by WaveService on GameOver.
]]
function EnemyService:ClearAllEnemies()
	for _, enemy in enemies do
		if enemy.state == "alive" then
			enemy.state = "dead"
			if RemoteService then
				RemoteService:FireAllClients("EnemyDied", enemy.id)
			end
		end
	end

	enemies = {}
	isSpawning = false
	spawnQueue = {}
	spawnedCount = 0
end

--[[
	GetEnemyPosition: Returns the position of an enemy by id.
	Used by CombatService for turret targeting.

	@param enemyId number
	@return Vector3?
]]
function EnemyService:GetEnemyPosition(enemyId: number): Vector3?
	for _, enemy in enemies do
		if enemy.id == enemyId and enemy.state == "alive" then
			return enemy.position
		end
	end
	return nil
end

--[[
	GetAllAliveEnemies: Returns a list of all alive enemy ids and positions.
	Used by CombatService for turret targeting and WeaponService for hit detection.

	@return { { id: number, position: Vector3 } }
]]
function EnemyService:GetAllAliveEnemies(): { { id: number, position: Vector3 } }
	local result: { { id: number, position: Vector3 } } = {}
	for _, enemy in enemies do
		if enemy.state == "alive" and os.clock() >= enemy.spawnTime then
			table.insert(result, {
				id = enemy.id,
				position = enemy.position,
			})
		end
	end
	return result
end

--[[
	GetEnemyById: Returns the raw enemy data entry for direct field manipulation.
	Used by WeaponService to apply slow/shield effects to enemy data.

	@param enemyId number -- target enemy id
	@return EnemyData? -- the enemy data or nil if not found/alive
]]
function EnemyService:GetEnemyById(enemyId: number): EnemyData?
	for _, enemy in enemies do
		if enemy.id == enemyId and enemy.state == "alive" then
			return enemy
		end
	end
	return nil
end

----------------------------------------------------------------------
-- Phase 6: Boss Minion API
----------------------------------------------------------------------

--[[
	SpawnBossMinion: Spawn a BossMinion enemy at the given position.
	BossMinions use stats from GameConfig.BOSS.MINION instead of ENEMIES table.
	Called by BossService during Phase 2/3 minion spawn intervals.

	@param position Vector3 -- spawn position (near boss)
]]
function EnemyService:SpawnBossMinion(position: Vector3)
	local minionConfig = GameConfig.BOSS.MINION
	if not minionConfig then
		warn("[EnemyService] BOSS.MINION config not found")
		return
	end

	local id = nextEnemyId
	nextEnemyId += 1

	local enemy: EnemyData = {
		id = id,
		enemyType = "BossMinion" :: "Scout" | "Hunter" | "Bomber" | "ShieldDrone" | "Sprinter" | "BossMinion",
		position = position,
		velocity = Vector3.zero,
		hp = minionConfig.hp,
		maxHp = minionConfig.hp,
		state = "alive",
		spawnTime = os.clock() + 1.0, -- 1s portal delay for minion spawn
		lastAttackTime = 0,
		targetPlayerId = nil,
		speed = minionConfig.speed,
		damage = minionConfig.damage,
		collisionDamage = minionConfig.collisionDamage,
		slowFactor = 0,
		slowRefreshTime = 0,
		shieldDisabled = false,
		shieldDisableTime = 0,
		isCharging = false,
		chargeStartTime = 0,
		chargeFired = false,
		jukeTimer = 0,
		jukeDirection = 0,
		jukeRemaining = 0,
		shieldedBy = nil,
	}

	table.insert(enemies, enemy)

	-- Notify clients of boss minion spawn
	if RemoteService then
		RemoteService:FireAllClients("EnemySpawned", id, "BossMinion", position, 1.0)
	end
end

--[[
	KillAllBossMinions: Immediately kill all alive BossMinion enemies.
	Called by BossService on boss defeat.
]]
function EnemyService:KillAllBossMinions()
	for _, enemy in enemies do
		if enemy.state == "alive" and enemy.enemyType == "BossMinion" then
			enemy.state = "dead"
			enemy.hp = 0

			if RemoteService then
				RemoteService:FireAllClients("EnemyDied", enemy.id)
			end

			-- Notify WaveService (BossMinions do NOT count toward wave enemies,
			-- but we notify anyway for consistency)
			if WaveService and WaveService.NotifyEnemyDied then
				WaveService:NotifyEnemyDied()
			end
		end
	end
end

--[[
	ApplySlow: Apply slow effect to an enemy (Frost Ray).
	Stacks slowPerHit up to maxSlow, refreshes timestamp.

	@param enemyId number -- target enemy id
	@param slowPerHit number -- slow amount to add (e.g. 0.15)
	@param maxSlow number -- maximum total slow (e.g. 0.75)
]]
function EnemyService:ApplySlow(enemyId: number, slowPerHit: number, maxSlow: number)
	for _, enemy in enemies do
		if enemy.id == enemyId and enemy.state == "alive" then
			enemy.slowFactor = math.min(maxSlow, (enemy.slowFactor or 0) + slowPerHit)
			enemy.slowRefreshTime = os.clock()
			return
		end
	end
end

--[[
	ApplyShieldDisable: Disable shields on an enemy (EMP Blaster).

	@param enemyId number -- target enemy id
	@param duration number -- seconds for shield disable to last
]]
function EnemyService:ApplyShieldDisable(enemyId: number, duration: number)
	for _, enemy in enemies do
		if enemy.id == enemyId and enemy.state == "alive" then
			enemy.shieldDisabled = true
			enemy.shieldDisableTime = os.clock() + duration
			return
		end
	end
end

return EnemyService
