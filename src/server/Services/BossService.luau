--!strict
--[[
	BossService.luau
	Server-authoritative Mothership boss fight system for Galactic Defenders.

	Manages the complete boss lifecycle: warp-in entrance, 3-phase state machine
	with escalating attacks (turrets, missiles, minion spawns), 4 independently
	targetable weak points with ray-sphere hit detection, boss minion healing,
	loot distribution on defeat, and HP scaling per boss cycle.

	Boss spawns every 10th wave (10, 20, 30...) with 1.5x HP per cycle.
	No enrage timer -- boss mechanics are the sole challenge.

	All boss state is communicated to clients via reliable RemoteEvents:
	BossStateUpdate, BossAttack, BossWeakPointHit, BossDefeated.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: CMBT-07 (boss encounter)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Packages.Signal)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- Forward-declare service references (resolved in OnStart via pcall)
local RemoteService: any = nil
local EnemyService: any = nil
local CombatService: any = nil
local DataService: any = nil
local EconomyService: any = nil

----------------------------------------------------------------------
-- Type Definitions
----------------------------------------------------------------------

export type BossPhase = "Idle" | "Entrance" | "Phase1" | "Phase2" | "Phase3" | "Defeated"

export type WeakPoint = {
	id: number,
	offset: Vector3,
	hp: number,
	maxHp: number,
	hitRadius: number,
	isActive: boolean,
}

export type BossData = {
	position: Vector3,
	phase: BossPhase,
	weakPoints: { WeakPoint },
	totalHP: number,
	maxTotalHP: number,
	phaseTimer: number,
	lastTurretTime: number,
	lastMissileTime: number,
	lastMinionSpawnTime: number,
	lastStateUpdateTime: number,
	waveNumber: number,
	hpMultiplier: number,
}

----------------------------------------------------------------------
-- Module
----------------------------------------------------------------------

local BossService = {}

-- Internal state
BossService.activeBoss = nil :: BossData?

-- Signals (initialized in OnInit)
BossService.OnBossDefeated = nil :: any -- Signal<> fires when boss is defeated
BossService.OnBossPhaseChanged = nil :: any -- Signal<BossPhase> fires on phase transition

----------------------------------------------------------------------
-- Internal Helpers
----------------------------------------------------------------------

--[[
	_getActiveWeakPointIds: Get the active weak point IDs for a given phase.

	@param phase BossPhase
	@return { number } -- list of active weak point IDs
]]
local function _getActiveWeakPointIds(phase: BossPhase): { number }
	local BOSS = GameConfig.BOSS
	if phase == "Phase1" then
		return BOSS.PHASE1_ACTIVE_WEAK_POINTS
	elseif phase == "Phase2" then
		return BOSS.PHASE2_ACTIVE_WEAK_POINTS
	elseif phase == "Phase3" then
		return BOSS.PHASE3_ACTIVE_WEAK_POINTS
	end
	return {}
end

--[[
	_isWeakPointIdInList: Check if a weak point ID is in the active list.

	@param id number
	@param activeIds { number }
	@return boolean
]]
local function _isWeakPointIdInList(id: number, activeIds: { number }): boolean
	for _, activeId in activeIds do
		if activeId == id then
			return true
		end
	end
	return false
end

--[[
	_calculateTotalHP: Sum all weak point HP.

	@param weakPoints { WeakPoint }
	@return number
]]
local function _calculateTotalHP(weakPoints: { WeakPoint }): number
	local total = 0
	for _, wp in weakPoints do
		total += wp.hp
	end
	return total
end

--[[
	_calculateMaxTotalHP: Sum all weak point max HP.

	@param weakPoints { WeakPoint }
	@return number
]]
local function _calculateMaxTotalHP(weakPoints: { WeakPoint }): number
	local total = 0
	for _, wp in weakPoints do
		total += wp.maxHp
	end
	return total
end

--[[
	_getRandomAlivePlayer: Pick a random alive player.

	@return Player?, Vector3? -- player and their root position, or nil
]]
local function _getRandomAlivePlayer(): (Player?, Vector3?)
	local alivePlayers: { { player: Player, position: Vector3 } } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if rootPart and humanoid and humanoid.Health > 0 then
				table.insert(alivePlayers, { player = player, position = rootPart.Position })
			end
		end
	end

	if #alivePlayers == 0 then
		return nil, nil
	end

	local pick = alivePlayers[math.random(1, #alivePlayers)]
	return pick.player, pick.position
end

--[[
	_getPlayersInRadius: Get all alive players within a radius of a position.

	@param center Vector3
	@param radius number
	@return { Player }
]]
local function _getPlayersInRadius(center: Vector3, radius: number): { Player }
	local result: { Player } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if rootPart and humanoid and humanoid.Health > 0 then
				if (rootPart.Position - center).Magnitude <= radius then
					table.insert(result, player)
				end
			end
		end
	end
	return result
end

--[[
	_serializeBossState: Create a serializable snapshot of boss state for remotes.

	@param boss BossData
	@return table
]]
local function _serializeBossState(boss: BossData): any
	local wpData = {}
	for _, wp in boss.weakPoints do
		table.insert(wpData, {
			id = wp.id,
			hp = wp.hp,
			maxHp = wp.maxHp,
			isActive = wp.isActive,
			offset = wp.offset,
		})
	end

	return {
		position = boss.position,
		phase = boss.phase,
		weakPoints = wpData,
		totalHP = boss.totalHP,
		maxTotalHP = boss.maxTotalHP,
		waveNumber = boss.waveNumber,
	}
end

----------------------------------------------------------------------
-- Phase-Specific Attack Ticks
----------------------------------------------------------------------

--[[
	_tickPhase1Attacks: Phase 1 turret attacks targeting random players.

	@param boss BossData
	@param dt number
	@param now number
]]
local function _tickPhase1Attacks(boss: BossData, dt: number, now: number)
	local BOSS = GameConfig.BOSS

	-- Turret attacks
	if (now - boss.lastTurretTime) >= BOSS.PHASE1_TURRET_INTERVAL then
		boss.lastTurretTime = now

		for _ = 1, BOSS.PHASE1_TURRET_COUNT do
			local targetPlayer, targetPos = _getRandomAlivePlayer()
			if targetPlayer and targetPos then
				-- Fire telegraph to clients
				if RemoteService then
					RemoteService:FireAllClients("BossAttack", "turret", boss.position, targetPos, BOSS.PHASE1_TURRET_DAMAGE)
				end

				-- Delayed damage (0.5s telegraph window)
				local capturedPlayer = targetPlayer
				local capturedDamage = BOSS.PHASE1_TURRET_DAMAGE
				task.delay(0.5, function()
					if CombatService and CombatService.DamagePlayer then
						-- Verify player is still alive
						local char = capturedPlayer.Character
						if char then
							local hum = char:FindFirstChildOfClass("Humanoid")
							if hum and hum.Health > 0 then
								CombatService:DamagePlayer(capturedPlayer, capturedDamage, "BossTurret")
							end
						end
					end
				end)
			end
		end
	end
end

--[[
	_tickPhase2Attacks: Phase 2 turrets + missiles + minion spawning.

	@param boss BossData
	@param dt number
	@param now number
]]
local function _tickPhase2Attacks(boss: BossData, dt: number, now: number)
	local BOSS = GameConfig.BOSS

	-- Turret attacks (faster than Phase 1)
	if (now - boss.lastTurretTime) >= BOSS.PHASE2_TURRET_INTERVAL then
		boss.lastTurretTime = now

		for _ = 1, BOSS.PHASE2_TURRET_COUNT do
			local targetPlayer, targetPos = _getRandomAlivePlayer()
			if targetPlayer and targetPos then
				if RemoteService then
					RemoteService:FireAllClients("BossAttack", "turret", boss.position, targetPos, BOSS.PHASE1_TURRET_DAMAGE)
				end

				local capturedPlayer = targetPlayer
				local capturedDamage = BOSS.PHASE1_TURRET_DAMAGE
				task.delay(0.5, function()
					if CombatService and CombatService.DamagePlayer then
						local char = capturedPlayer.Character
						if char then
							local hum = char:FindFirstChildOfClass("Humanoid")
							if hum and hum.Health > 0 then
								CombatService:DamagePlayer(capturedPlayer, capturedDamage, "BossTurret")
							end
						end
					end
				end)
			end
		end
	end

	-- Missile attacks (AoE targeting area near players)
	if (now - boss.lastMissileTime) >= BOSS.PHASE2_MISSILE_INTERVAL then
		boss.lastMissileTime = now

		local _targetPlayer, targetPos = _getRandomAlivePlayer()
		if targetPos then
			-- Add random offset (up to 8 studs) for area denial
			local offsetX = (math.random() - 0.5) * 16
			local offsetZ = (math.random() - 0.5) * 16
			local missileTarget = Vector3.new(targetPos.X + offsetX, 0, targetPos.Z + offsetZ)

			if RemoteService then
				RemoteService:FireAllClients("BossAttack", "missile", boss.position, missileTarget, BOSS.PHASE2_MISSILE_DAMAGE)
			end

			-- Delayed AoE damage after 1.5s telegraph
			local capturedTarget = missileTarget
			local capturedDamage = BOSS.PHASE2_MISSILE_DAMAGE
			task.delay(1.5, function()
				local playersHit = _getPlayersInRadius(capturedTarget, 12)
				for _, hitPlayer in playersHit do
					if CombatService and CombatService.DamagePlayer then
						CombatService:DamagePlayer(hitPlayer, capturedDamage, "BossMissile")
					end
				end
			end)
		end
	end

	-- Minion spawning
	if (now - boss.lastMinionSpawnTime) >= BOSS.PHASE2_MINION_SPAWN_INTERVAL then
		boss.lastMinionSpawnTime = now

		if EnemyService and EnemyService.SpawnBossMinion then
			for _ = 1, BOSS.PHASE2_MINION_COUNT do
				-- Spawn near boss position with random lateral offset
				local spawnOffset = Vector3.new(
					(math.random() - 0.5) * 30,
					(math.random() - 0.5) * 10,
					(math.random() - 0.5) * 20
				)
				local spawnPos = boss.position + spawnOffset
				EnemyService:SpawnBossMinion(spawnPos)
			end
		end
	end
end

--[[
	_tickPhase3Attacks: Phase 3 desperate final stand -- all Phase 2 attacks at faster rates.

	@param boss BossData
	@param dt number
	@param now number
]]
local function _tickPhase3Attacks(boss: BossData, dt: number, now: number)
	local BOSS = GameConfig.BOSS

	-- Turret attacks (fastest)
	if (now - boss.lastTurretTime) >= BOSS.PHASE3_TURRET_INTERVAL then
		boss.lastTurretTime = now

		for _ = 1, BOSS.PHASE3_TURRET_COUNT do
			local targetPlayer, targetPos = _getRandomAlivePlayer()
			if targetPlayer and targetPos then
				if RemoteService then
					RemoteService:FireAllClients("BossAttack", "turret", boss.position, targetPos, BOSS.PHASE1_TURRET_DAMAGE)
				end

				local capturedPlayer = targetPlayer
				local capturedDamage = BOSS.PHASE1_TURRET_DAMAGE
				task.delay(0.5, function()
					if CombatService and CombatService.DamagePlayer then
						local char = capturedPlayer.Character
						if char then
							local hum = char:FindFirstChildOfClass("Humanoid")
							if hum and hum.Health > 0 then
								CombatService:DamagePlayer(capturedPlayer, capturedDamage, "BossTurret")
							end
						end
					end
				end)
			end
		end
	end

	-- Missile attacks (faster)
	if (now - boss.lastMissileTime) >= BOSS.PHASE3_MISSILE_INTERVAL then
		boss.lastMissileTime = now

		local _targetPlayer, targetPos = _getRandomAlivePlayer()
		if targetPos then
			local offsetX = (math.random() - 0.5) * 16
			local offsetZ = (math.random() - 0.5) * 16
			local missileTarget = Vector3.new(targetPos.X + offsetX, 0, targetPos.Z + offsetZ)

			if RemoteService then
				RemoteService:FireAllClients("BossAttack", "missile", boss.position, missileTarget, BOSS.PHASE2_MISSILE_DAMAGE)
			end

			local capturedTarget = missileTarget
			local capturedDamage = BOSS.PHASE2_MISSILE_DAMAGE
			task.delay(1.5, function()
				local playersHit = _getPlayersInRadius(capturedTarget, 12)
				for _, hitPlayer in playersHit do
					if CombatService and CombatService.DamagePlayer then
						CombatService:DamagePlayer(hitPlayer, capturedDamage, "BossMissile")
					end
				end
			end)
		end
	end

	-- Minion spawning (more minions, faster)
	if (now - boss.lastMinionSpawnTime) >= BOSS.PHASE3_MINION_SPAWN_INTERVAL then
		boss.lastMinionSpawnTime = now

		if EnemyService and EnemyService.SpawnBossMinion then
			for _ = 1, BOSS.PHASE3_MINION_COUNT do
				local spawnOffset = Vector3.new(
					(math.random() - 0.5) * 30,
					(math.random() - 0.5) * 10,
					(math.random() - 0.5) * 20
				)
				local spawnPos = boss.position + spawnOffset
				EnemyService:SpawnBossMinion(spawnPos)
			end
		end
	end
end

----------------------------------------------------------------------
-- Phase Transitions
----------------------------------------------------------------------

--[[
	_transitionToPhase: Transition the boss to a new phase.
	Resets attack timers, updates active weak points, fires remotes.

	@param newPhase BossPhase
]]
function BossService:_transitionToPhase(newPhase: BossPhase)
	local boss = self.activeBoss
	if not boss then return end

	boss.phase = newPhase
	boss.phaseTimer = 0
	boss.lastTurretTime = 0
	boss.lastMissileTime = 0
	boss.lastMinionSpawnTime = 0

	-- Update active weak points based on new phase
	local activeIds = _getActiveWeakPointIds(newPhase)
	for _, wp in boss.weakPoints do
		wp.isActive = _isWeakPointIdInList(wp.id, activeIds)
	end

	-- Fire immediate state update to all clients
	if RemoteService then
		RemoteService:FireAllClients("BossStateUpdate", _serializeBossState(boss))
	end

	-- Fire phase changed signal
	if self.OnBossPhaseChanged then
		self.OnBossPhaseChanged:Fire(newPhase)
	end
end

--[[
	_checkPhaseTransition: Check HP ratio and transition phases if needed.
]]
function BossService:_checkPhaseTransition()
	local boss = self.activeBoss
	if not boss then return end

	local hpRatio = boss.totalHP / math.max(boss.maxTotalHP, 1)

	if boss.totalHP <= 0 then
		self:_defeatBoss()
		return
	end

	if boss.phase == "Phase1" and hpRatio <= GameConfig.BOSS.PHASE2_THRESHOLD then
		self:_transitionToPhase("Phase2")
	elseif boss.phase == "Phase2" and hpRatio <= GameConfig.BOSS.PHASE3_THRESHOLD then
		self:_transitionToPhase("Phase3")
	end
end

----------------------------------------------------------------------
-- Boss Defeat
----------------------------------------------------------------------

--[[
	_defeatBoss: Handle boss defeat -- distribute loot, kill minions, fire remotes.
]]
function BossService:_defeatBoss()
	local boss = self.activeBoss
	if not boss then return end
	if boss.phase == "Defeated" then return end

	boss.phase = "Defeated"
	local BOSS = GameConfig.BOSS

	-- Kill all alive BossMinion enemies
	if EnemyService and EnemyService.KillAllBossMinions then
		EnemyService:KillAllBossMinions()
	end

	-- Phase 7: Distribute loot via EconomyService (sole currency gateway)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 then
				if EconomyService then
					EconomyService:AwardDollars(player, BOSS.LOOT_DOLLARS, "BossLoot")
					EconomyService:AwardStars(player, BOSS.LOOT_STARS, "BossLoot")
				end
			end
		end
	end

	-- Phase 7: Spawn guaranteed Star pickups around boss position
	if EconomyService and EconomyService.SpawnStarPickup then
		local starCount = math.random(
			GameConfig.ECONOMY.BOSS_STAR_DROP_MIN,
			GameConfig.ECONOMY.BOSS_STAR_DROP_MAX
		)
		local bossPos = boss.position
		for _ = 1, starCount do
			EconomyService:SpawnStarPickup(bossPos, GameConfig.ECONOMY.STAR_DROP_VALUE)
		end
	end

	-- Fire defeat remote to all clients
	if RemoteService then
		RemoteService:FireAllClients("BossDefeated", boss.position, BOSS.LOOT_DOLLARS, BOSS.LOOT_STARS)
	end

	-- Fire defeat signal (WaveService listens for wave completion)
	if self.OnBossDefeated then
		self.OnBossDefeated:Fire()
	end

	-- Clean up after a delay (allow client defeat sequence to play)
	task.delay(4.0, function()
		if self.activeBoss and self.activeBoss.phase == "Defeated" then
			self.activeBoss = nil
		end
	end)
end

----------------------------------------------------------------------
-- Boss Tick
----------------------------------------------------------------------

--[[
	_tickBoss: Main boss update called every Heartbeat.
	Handles entrance timer, phase-specific attacks, minion healing,
	and periodic state sync to clients.

	@param dt number -- delta time
]]
function BossService:_tickBoss(dt: number)
	local boss = self.activeBoss
	if not boss then return end
	if boss.phase == "Idle" or boss.phase == "Defeated" then return end

	local now = os.clock()

	-- Entrance phase: wait for entrance duration then transition to Phase 1
	if boss.phase == "Entrance" then
		boss.phaseTimer += dt
		if boss.phaseTimer >= GameConfig.BOSS.ENTRANCE_DURATION then
			self:_transitionToPhase("Phase1")
		end
		return
	end

	-- Phase-specific attack ticks
	if boss.phase == "Phase1" then
		_tickPhase1Attacks(boss, dt, now)
	elseif boss.phase == "Phase2" then
		_tickPhase2Attacks(boss, dt, now)
	elseif boss.phase == "Phase3" then
		_tickPhase3Attacks(boss, dt, now)
	end

	-- Check phase transitions after attack tick
	self:_checkPhaseTransition()

	-- Tick boss minion healing: if any BossMinion enemies are alive and
	-- within healRange of boss, heal a random active weak point
	if EnemyService and EnemyService.GetAllAliveEnemies then
		local BOSS = GameConfig.BOSS
		local healRange = BOSS.MINION.healRange
		local healRate = BOSS.MINION.healRate

		-- Iterate alive enemies, find BossMinions within heal range
		-- (GetAllAliveEnemies returns {id, position} but we need type -- use GetEnemyById)
		local aliveEnemies = EnemyService:GetAllAliveEnemies()
		for _, enemyRef in aliveEnemies do
			local enemyData = EnemyService:GetEnemyById(enemyRef.id)
			if enemyData and enemyData.enemyType == "BossMinion" then
				local dist = (enemyData.position - boss.position).Magnitude
				if dist <= healRange then
					-- Heal a random active weak point with hp > 0
					self:HealWeakPoint(healRate * dt)
				end
			end
		end
	end

	-- Periodic state update to clients (every 0.5s)
	if (now - boss.lastStateUpdateTime) >= 0.5 then
		boss.lastStateUpdateTime = now
		if RemoteService then
			RemoteService:FireAllClients("BossStateUpdate", _serializeBossState(boss))
		end
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization during bootstrap.
	Creates signals. No yielding allowed.
]]
function BossService:OnInit()
	self.activeBoss = nil
	self.OnBossDefeated = Signal.new()
	self.OnBossPhaseChanged = Signal.new()
end

--[[
	OnStart: Async startup after all services initialized.
	Resolves service references, connects Heartbeat for boss tick.
]]
function BossService:OnStart()
	-- Resolve service references via pcall (lazy resolution pattern)
	local ServerServices = script.Parent
	local ok

	ok, RemoteService = pcall(function()
		return require(ServerServices:FindFirstChild("RemoteService"))
	end)
	if not ok then
		warn("[BossService] RemoteService not found -- remote notifications disabled")
		RemoteService = nil
	end

	ok, EnemyService = pcall(function()
		return require(ServerServices:FindFirstChild("EnemyService"))
	end)
	if not ok then
		EnemyService = nil
	end

	ok, CombatService = pcall(function()
		return require(ServerServices:FindFirstChild("CombatService"))
	end)
	if not ok then
		CombatService = nil
	end

	ok, DataService = pcall(function()
		return require(ServerServices:FindFirstChild("DataService"))
	end)
	if not ok then
		DataService = nil
	end

	-- Phase 7: Resolve EconomyService for loot distribution
	ok, EconomyService = pcall(function()
		return require(ServerServices:FindFirstChild("EconomyService"))
	end)
	if not ok then
		EconomyService = nil
	end

	-- Connect Heartbeat for boss tick
	RunService.Heartbeat:Connect(function(dt: number)
		self:_tickBoss(dt)
	end)
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

--[[
	SpawnBoss: Begin a boss encounter for the given wave.
	Called by WaveService when a boss wave (every 10th) is entered.

	@param waveNumber number -- current wave number (10, 20, 30...)
]]
function BossService:SpawnBoss(waveNumber: number)
	if self.activeBoss then
		warn("[BossService] SpawnBoss called but a boss is already active")
		return
	end

	local BOSS = GameConfig.BOSS

	-- Calculate HP multiplier: scales by HP_SCALING_PER_CYCLE per boss cycle
	-- Wave 10 = cycle 0 (1x), wave 20 = cycle 1 (1.5x), wave 30 = cycle 2 (2.25x)
	local cycle = math.floor((waveNumber - 1) / BOSS.SPAWN_WAVE_INTERVAL)
	local hpMultiplier = BOSS.HP_SCALING_PER_CYCLE ^ cycle

	-- Initialize weak points from config
	local weakPoints: { WeakPoint } = {}
	local activePhase1Ids = BOSS.PHASE1_ACTIVE_WEAK_POINTS

	for _, wpConfig in BOSS.WEAK_POINTS do
		local wpHp = math.floor(BOSS.BASE_TOTAL_HP * wpConfig.hpFraction * hpMultiplier)
		table.insert(weakPoints, {
			id = wpConfig.id,
			offset = wpConfig.offset,
			hp = wpHp,
			maxHp = wpHp,
			hitRadius = wpConfig.hitRadius,
			isActive = _isWeakPointIdInList(wpConfig.id, activePhase1Ids),
		})
	end

	local totalHP = _calculateTotalHP(weakPoints)
	local maxTotalHP = _calculateMaxTotalHP(weakPoints)

	local bossData: BossData = {
		position = BOSS.POSITION,
		phase = "Entrance" :: BossPhase,
		weakPoints = weakPoints,
		totalHP = totalHP,
		maxTotalHP = maxTotalHP,
		phaseTimer = 0,
		lastTurretTime = 0,
		lastMissileTime = 0,
		lastMinionSpawnTime = 0,
		lastStateUpdateTime = os.clock(),
		waveNumber = waveNumber,
		hpMultiplier = hpMultiplier,
	}

	self.activeBoss = bossData

	-- Fire initial state to all clients
	if RemoteService then
		RemoteService:FireAllClients("BossStateUpdate", _serializeBossState(bossData))
	end
end

--[[
	CheckWeakPointHit: Test a ray against all active weak points.
	Uses ray-sphere intersection (same math as CombatService/EnemyService).

	@param origin Vector3 -- ray origin (player position)
	@param aimDir Vector3 -- ray direction (unit vector)
	@param maxRange number -- maximum ray distance
	@return number?, Vector3? -- (weakPointId, hitPosition) or (nil, nil)
]]
function BossService:CheckWeakPointHit(origin: Vector3, aimDir: Vector3, maxRange: number): (number?, Vector3?)
	local boss = self.activeBoss
	if not boss then return nil, nil end
	if boss.phase == "Idle" or boss.phase == "Entrance" or boss.phase == "Defeated" then
		return nil, nil
	end

	local nearestDist = maxRange
	local nearestWpId: number? = nil
	local nearestHitPos: Vector3? = nil

	for _, wp in boss.weakPoints do
		if not wp.isActive or wp.hp <= 0 then
			continue
		end

		-- Calculate world position of weak point
		local wpWorldPos = boss.position + wp.offset

		-- Ray-sphere intersection: project wp onto ray, check perpendicular distance
		local toWp = wpWorldPos - origin
		local projection = toWp:Dot(aimDir)

		if projection > 0 and projection < nearestDist then
			local projectedPoint = origin + aimDir * projection
			local distToRay = (wpWorldPos - projectedPoint).Magnitude

			if distToRay < wp.hitRadius then
				nearestDist = projection
				nearestWpId = wp.id
				nearestHitPos = wpWorldPos
			end
		end
	end

	return nearestWpId, nearestHitPos
end

--[[
	CheckWeakPointsInRadius: Check all active weak points within a radius of a point.
	Used by AoE weapons (Rocket Launcher).

	@param center Vector3 -- explosion center
	@param radius number -- AoE radius
	@return { { id: number, position: Vector3 } }
]]
function BossService:CheckWeakPointsInRadius(center: Vector3, radius: number): { { id: number, position: Vector3 } }
	local boss = self.activeBoss
	if not boss then return {} end
	if boss.phase == "Idle" or boss.phase == "Entrance" or boss.phase == "Defeated" then
		return {}
	end

	local hits: { { id: number, position: Vector3 } } = {}

	for _, wp in boss.weakPoints do
		if not wp.isActive or wp.hp <= 0 then
			continue
		end

		local wpWorldPos = boss.position + wp.offset
		local dist = (wpWorldPos - center).Magnitude
		if dist <= radius then
			table.insert(hits, { id = wp.id, position = wpWorldPos })
		end
	end

	return hits
end

--[[
	CheckWeakPointsAlongRay: Check all active weak points along a ray.
	Used by penetration weapons (Railgun) that can hit multiple targets.

	@param origin Vector3 -- ray origin
	@param aimDir Vector3 -- ray direction (unit)
	@param maxRange number -- maximum ray distance
	@return { { id: number, position: Vector3, dist: number } }
]]
function BossService:CheckWeakPointsAlongRay(origin: Vector3, aimDir: Vector3, maxRange: number): { { id: number, position: Vector3, dist: number } }
	local boss = self.activeBoss
	if not boss then return {} end
	if boss.phase == "Idle" or boss.phase == "Entrance" or boss.phase == "Defeated" then
		return {}
	end

	local hits: { { id: number, position: Vector3, dist: number } } = {}

	for _, wp in boss.weakPoints do
		if not wp.isActive or wp.hp <= 0 then
			continue
		end

		local wpWorldPos = boss.position + wp.offset
		local toWp = wpWorldPos - origin
		local projection = toWp:Dot(aimDir)

		if projection > 0 and projection < maxRange then
			local projectedPoint = origin + aimDir * projection
			local distToRay = (wpWorldPos - projectedPoint).Magnitude

			if distToRay < wp.hitRadius then
				table.insert(hits, { id = wp.id, position = wpWorldPos, dist = projection })
			end
		end
	end

	return hits
end

--[[
	DamageWeakPoint: Apply damage to a specific weak point.
	Recalculates totalHP, checks phase transitions, fires remotes.

	@param weakPointId number -- target weak point ID
	@param damage number -- damage amount
	@param player Player -- the player who dealt the damage
]]
function BossService:DamageWeakPoint(weakPointId: number, damage: number, player: Player)
	local boss = self.activeBoss
	if not boss then return end

	for _, wp in boss.weakPoints do
		if wp.id == weakPointId then
			if not wp.isActive or wp.hp <= 0 then
				return
			end

			wp.hp = math.max(0, wp.hp - damage)

			-- Recalculate total HP
			boss.totalHP = _calculateTotalHP(boss.weakPoints)

			-- Determine if weak point was destroyed
			local destroyed = (wp.hp <= 0)

			-- Fire weak point hit remote to all clients
			if RemoteService then
				RemoteService:FireAllClients("BossWeakPointHit", weakPointId, damage, wp.hp, wp.maxHp, destroyed)
			end

			-- Check phase transition (may defeat boss)
			self:_checkPhaseTransition()

			return
		end
	end
end

--[[
	HealWeakPoint: Heal a random active weak point.
	Called by BossMinion tick logic when minions are within heal range.

	@param amount number -- HP to heal
]]
function BossService:HealWeakPoint(amount: number)
	local boss = self.activeBoss
	if not boss then return end

	-- Collect active weak points that have taken damage (hp < maxHp and hp > 0)
	local healable: { WeakPoint } = {}
	for _, wp in boss.weakPoints do
		if wp.isActive and wp.hp > 0 and wp.hp < wp.maxHp then
			table.insert(healable, wp)
		end
	end

	if #healable == 0 then return end

	-- Heal a random healable weak point
	local target = healable[math.random(1, #healable)]
	target.hp = math.min(target.maxHp, target.hp + amount)

	-- Recalculate total HP
	boss.totalHP = _calculateTotalHP(boss.weakPoints)
end

--[[
	IsBossActive: Returns whether a boss fight is currently in progress.

	@return boolean
]]
function BossService:IsBossActive(): boolean
	local boss = self.activeBoss
	if not boss then return false end
	return boss.phase ~= "Idle" and boss.phase ~= "Defeated"
end

--[[
	GetBossState: Returns the current boss data for late-join snapshot.

	@return BossData?
]]
function BossService:GetBossState(): BossData?
	return self.activeBoss
end

return BossService
