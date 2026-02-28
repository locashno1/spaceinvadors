--!strict
--[[
	WaveService.luau
	Central game loop state machine for Galactic Defenders.

	Manages wave progression through 5 states:
	Idle -> Countdown -> Active -> Intermission -> Countdown -> Active (loop)
	with GameOver reachable from Active.

	Drives the entire wave-based game loop: wave scaling, dynamic intermissions,
	direction unlock, audio integration, and client state notifications.

	Other services (EnemyService, CombatService) integrate via signals and
	public API methods. Clients receive state updates via RemoteService.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: CMBT-01 (wave progression), CMBT-14 (wave composition),
	              CMBT-15 (intermission), CMBT-09 (multi-direction spawns)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Packages.Signal)
local Trove = require(ReplicatedStorage.Packages.Trove)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- Type definitions
export type GameState = "Idle" | "Countdown" | "Active" | "Intermission" | "GameOver"

type StateHandler = {
	enter: (self: typeof(WaveService)) -> (),
	tick: (self: typeof(WaveService), dt: number) -> (),
}

-- Forward-declare service references (resolved in OnStart via require)
local AudioService: any = nil
local RemoteService: any = nil
local EnemyService: any = nil
local CombatService: any = nil
local BossService: any = nil
local EconomyService: any = nil
local ScalingService: any = nil
local GameModeService: any = nil
local PlayerSystemsService: any = nil
local LeaderboardService: any = nil

local WaveService = {}

-- Internal state
WaveService._state = "Idle" :: GameState
WaveService._currentWave = 0 :: number
WaveService._stateTimer = 0 :: number
WaveService._waveEnemiesRemaining = 0 :: number
WaveService._waveEnemiesTotal = 0 :: number
WaveService._allEnemiesSpawned = false :: boolean
WaveService._waveTrove = nil :: any -- Trove for per-wave cleanup
WaveService._heartbeatConnection = nil :: any
WaveService._isBossWave = false :: boolean -- Phase 6: boss wave flag (every 10th wave)

-- Signals (initialized in OnInit)
WaveService.OnWaveStarted = nil :: any -- Signal<number> fires with wave number
WaveService.OnWaveEnded = nil :: any -- Signal<number> fires with wave number
WaveService.OnGameOver = nil :: any -- Signal<string> fires with reason

--[[
	_calculateIntermissionTime: Determine intermission duration based on current wave.
	Scales from short breaks (early waves) to longer breaks (late waves) to give
	players time to use the shop and prepare.

	- Waves 1-5:  15s (EARLY_DURATION)
	- Waves 6-9:  25s (MID_DURATION)
	- Waves 10+:  35s (LATE_DURATION)

	@param wave number -- Current wave number
	@return number -- Intermission duration in seconds
]]
local function _calculateIntermissionTime(wave: number): number
	if wave <= 5 then
		return GameConfig.INTERMISSION.EARLY_DURATION
	elseif wave <= 9 then
		return GameConfig.INTERMISSION.MID_DURATION
	else
		return GameConfig.INTERMISSION.LATE_DURATION
	end
end

--[[
	_calculateEnemyCount: Determine how many enemies to spawn for a given wave.
	Linear scaling: starts at INITIAL_ENEMY_COUNT, increases by ENEMY_COUNT_INCREMENT per wave.

	@param wave number -- Wave number (1-based)
	@return number -- Total enemies to spawn this wave
]]
local function _calculateEnemyCount(wave: number): number
	return GameConfig.WAVE.INITIAL_ENEMY_COUNT + (wave - 1) * GameConfig.WAVE.ENEMY_COUNT_INCREMENT
end

--[[
	_calculateHPMultiplier: Determine HP scaling multiplier for a given wave.
	Exponential scaling: HP_SCALING ^ (wave - 1).

	@param wave number -- Wave number (1-based)
	@return number -- HP multiplier (1.0 for wave 1)
]]
local function _calculateHPMultiplier(wave: number): number
	return GameConfig.WAVE.ENEMY_HP_SCALING ^ (wave - 1)
end

--[[
	_calculateSpeedMultiplier: Determine speed scaling multiplier for a given wave.
	Exponential scaling: SPEED_SCALING ^ (wave - 1).

	@param wave number -- Wave number (1-based)
	@return number -- Speed multiplier (1.0 for wave 1)
]]
local function _calculateSpeedMultiplier(wave: number): number
	return GameConfig.WAVE.ENEMY_SPEED_SCALING ^ (wave - 1)
end

--[[
	_calculateSpawnInterval: Determine time between spawn groups for a given wave.
	Decreases linearly but never below SPAWN_INTERVAL_MIN.

	@param wave number -- Wave number (1-based)
	@return number -- Seconds between spawn groups
]]
local function _calculateSpawnInterval(wave: number): number
	return math.max(
		GameConfig.WAVE.SPAWN_INTERVAL_MIN,
		GameConfig.WAVE.SPAWN_INTERVAL_BASE - (wave - 1) * 0.1
	)
end

----------------------------------------------------------------------
-- Phase 6: Composition-Based Enemy Type Selection
----------------------------------------------------------------------

--[[
	_getCompositionWeights: Get the weight table for a given wave number.
	Iterates WAVE_COMPOSITION entries and returns the first match where wave <= maxWave.

	@param wave number -- Current wave number
	@return { [string]: number } -- Weights table (e.g. { Scout=5, Hunter=3, Bomber=1 })
]]
local function _getCompositionWeights(wave: number): { [string]: number }
	for _, entry in GameConfig.WAVE_COMPOSITION do
		if wave <= entry.maxWave then
			return entry.weights
		end
	end
	-- Fallback to last entry (math.huge case handles this, but safety net)
	return { Scout = 1 }
end

--[[
	_rollEnemyType: Roll a random enemy type from a weighted distribution.
	Sums all weights, generates random number, accumulates through entries.

	@param weights { [string]: number } -- Enemy type weight table
	@return string -- Rolled enemy type (e.g. "Scout", "Bomber")
]]
local function _rollEnemyType(weights: { [string]: number }): string
	local totalWeight = 0
	for _, weight in weights do
		totalWeight += weight
	end

	if totalWeight <= 0 then
		return "Scout" -- Fallback
	end

	local roll = math.random() * totalWeight
	local accumulated = 0
	for enemyType, weight in weights do
		accumulated += weight
		if roll <= accumulated then
			return enemyType
		end
	end

	return "Scout" -- Fallback (should not reach here)
end

-- State handlers table (populated after WaveService methods are defined)
local stateHandlers: { [GameState]: StateHandler }

--[[
	State: Idle
	Waiting for the game to begin. No active gameplay.
	Transition: -> Countdown (via StartGame())
]]
local IdleState: StateHandler = {
	enter = function(self)
		-- No-op: waiting for StartGame() call
	end,
	tick = function(self, dt)
		-- No-op: idle
	end,
}

--[[
	State: Countdown
	3-second countdown before wave starts. Plays jingle, notifies clients.
	Transition: -> Active (when timer expires)
]]
local CountdownState: StateHandler = {
	enter = function(self)
		-- Increment wave number
		self._currentWave += 1
		self._stateTimer = GameConfig.INTERMISSION.COUNTDOWN_DURATION

		-- Play wave start jingle (smooth atmospheric announcement, no alarms)
		if AudioService then
			AudioService:PlayWaveStartJingle()
		end

		-- Notify clients of countdown state
		if RemoteService then
			RemoteService:FireAllClients("GameStateUpdate", "Countdown", GameConfig.INTERMISSION.COUNTDOWN_DURATION)
			RemoteService:FireAllClients("WaveUpdate", self._currentWave, _calculateEnemyCount(self._currentWave))
		end
	end,
	tick = function(self, dt)
		self._stateTimer -= dt
		if self._stateTimer <= 0 then
			self:_transitionTo("Active")
		end
	end,
}

--[[
	State: Active
	Enemies are spawning and attacking. Combat is live.
	Transition: -> Intermission (all enemies dead) or -> GameOver (base/players destroyed)
]]
local ActiveState: StateHandler = {
	enter = function(self)
		-- Create per-wave trove for cleanup
		self._waveTrove = Trove.new()

		-- Phase 6: Boss wave detection (every Nth wave based on BOSS.SPAWN_WAVE_INTERVAL)
		local bossInterval = GameConfig.BOSS and GameConfig.BOSS.SPAWN_WAVE_INTERVAL or 10
		self._isBossWave = (self._currentWave % bossInterval == 0)

		-- Calculate wave parameters (Phase 8: now includes player scaling + mode multipliers)
		local params = self:GetWaveParameters(self._currentWave)
		local enemyCount = params.enemyCount

		-- Phase 6: During boss waves, spawn 50% regular enemies (boss IS the main challenge)
		if self._isBossWave then
			enemyCount = math.max(2, math.floor(enemyCount * 0.5))

			-- Spawn boss via BossService (Plan 02)
			if BossService and BossService.SpawnBoss then
				BossService:SpawnBoss(self._currentWave)
			end
		end

		self._waveEnemiesRemaining = enemyCount
		self._waveEnemiesTotal = enemyCount
		self._allEnemiesSpawned = false

		-- Phase 8: Roll wave modifier for Hard mode
		if GameModeService and GameModeService.HasWaveModifiers and GameModeService:HasWaveModifiers() then
			GameModeService:RollWaveModifier()
		end

		-- Switch to combat music
		if AudioService then
			AudioService:SetMusicState("combat")
		end

		-- Notify clients that wave is active
		if RemoteService then
			RemoteService:FireAllClients("GameStateUpdate", "Active")
			RemoteService:FireAllClients("WaveUpdate", self._currentWave, enemyCount)
		end

		-- Tell EnemyService to begin spawning (if available)
		if EnemyService and EnemyService.SpawnWave then
			EnemyService:SpawnWave(self._currentWave)
		end

		-- Fire wave started signal
		self.OnWaveStarted:Fire(self._currentWave)
	end,
	tick = function(self, dt)
		-- Check game-over conditions
		if CombatService then
			-- Base destroyed
			if CombatService.GetBaseHP and CombatService:GetBaseHP() <= 0 then
				self:_transitionTo("GameOver")
				return
			end

			-- All players dead simultaneously
			if CombatService.AreAllPlayersDead and CombatService:AreAllPlayersDead() then
				self:_transitionTo("GameOver")
				return
			end
		end

		-- Check if wave is complete: all enemies spawned AND all enemies dead
		-- Phase 6: Boss waves also require boss to be defeated
		if EnemyService and EnemyService.GetAliveCount then
			local allSpawned = if EnemyService.AreAllSpawned then EnemyService:AreAllSpawned() else self._allEnemiesSpawned
			local allEnemiesDead = allSpawned and EnemyService:GetAliveCount() == 0

			if self._isBossWave then
				-- Boss wave: requires boss defeated + all regular enemies dead
				local bossDefeated = true
				if BossService and BossService.IsBossActive then
					bossDefeated = not BossService:IsBossActive()
				end

				if allEnemiesDead and bossDefeated then
					-- Phase 8: Check max waves before transitioning
					local maxWaves = 20
					if GameModeService and GameModeService.GetMaxWaves then
						maxWaves = GameModeService:GetMaxWaves()
					end

					-- Endlos mode never ends from wave completion
					local isEndless = GameModeService and GameModeService.IsEndless and GameModeService:IsEndless()
					if not isEndless and self._currentWave >= maxWaves then
						self:_transitionTo("GameOver")
					else
						self:_transitionTo("Intermission")
					end
					return
				end
			else
				-- Normal wave: all enemies spawned and dead
				if allEnemiesDead then
					-- Phase 8: Check max waves before transitioning
					local maxWaves = 20
					if GameModeService and GameModeService.GetMaxWaves then
						maxWaves = GameModeService:GetMaxWaves()
					end

					local isEndless = GameModeService and GameModeService.IsEndless and GameModeService:IsEndless()
					if not isEndless and self._currentWave >= maxWaves then
						self:_transitionTo("GameOver")
					else
						self:_transitionTo("Intermission")
					end
					return
				end
			end
		elseif self._allEnemiesSpawned and self._waveEnemiesRemaining <= 0 then
			-- Fallback: use internal counter if EnemyService not yet available
			self:_transitionTo("Intermission")
			return
		end
	end,
}

--[[
	State: Intermission
	Break between waves. Dynamic duration based on current wave.
	Transition: -> Countdown (when timer expires)
]]
local IntermissionState: StateHandler = {
	enter = function(self)
		-- Clean up per-wave connections
		if self._waveTrove then
			self._waveTrove:Clean()
			self._waveTrove = nil
		end

		-- Phase 8: Clear active wave modifier at intermission
		if GameModeService and GameModeService.ClearWaveModifier then
			GameModeService:ClearWaveModifier()
		end

		-- Phase 8: Award Endlos milestone bonus if applicable
		if GameModeService and GameModeService.AwardEndlosMilestone then
			GameModeService:AwardEndlosMilestone(self._currentWave)
		end

		-- Phase 7: Award wave completion bonus to all surviving players
		if EconomyService then
			for _, player in Players:GetPlayers() do
				local character = player.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				if humanoid and humanoid.Health > 0 then
					EconomyService:AwardDollars(player, GameConfig.ECONOMY.WAVE_BONUS_PER_SURVIVOR, "WaveBonus")
				end
			end
		end

		-- Switch to calm music
		if AudioService then
			AudioService:SetMusicState("calm")
			AudioService:PlayWaveEndJingle()
		end

		-- Calculate dynamic intermission duration
		local duration = _calculateIntermissionTime(self._currentWave)

		-- Phase 8: Apply game mode intermission multiplier (with 10s floor)
		if GameModeService then
			duration = math.max(10, duration * GameModeService:GetIntermissionMultiplier())
		end

		self._stateTimer = duration

		-- Notify clients
		if RemoteService then
			RemoteService:FireAllClients("GameStateUpdate", "Intermission", duration)
		end

		-- Fire wave ended signal
		self.OnWaveEnded:Fire(self._currentWave)
	end,
	tick = function(self, dt)
		self._stateTimer -= dt
		if self._stateTimer <= 0 then
			self:_transitionTo("Countdown")
		end
	end,
}

--[[
	State: GameOver
	Game has ended (base destroyed or all players dead). No restart -- Phase 10 handles that.
	Transition: none (terminal state)
]]
local GameOverState: StateHandler = {
	enter = function(self)
		-- Clean up per-wave connections
		if self._waveTrove then
			self._waveTrove:Clean()
			self._waveTrove = nil
		end

		-- Switch to calm music
		if AudioService then
			AudioService:SetMusicState("calm")
		end

		-- Clear remaining enemies
		if EnemyService and EnemyService.ClearAllEnemies then
			EnemyService:ClearAllEnemies()
		end

		-- Determine game over reason
		local reason = "base_destroyed"
		if CombatService and CombatService.GetBaseHP and CombatService:GetBaseHP() > 0 then
			reason = "all_players_dead"
		end

		-- Notify clients of game state change
		if RemoteService then
			RemoteService:FireAllClients("GameStateUpdate", "GameOver")
		end

		-- Phase 10: Fire GameOverData to all clients with session stats
		-- (PlayerSystemsService handles individual player stats, leaderboard, and achievements
		-- via the OnGameOver signal below)

		-- Fire game over signal (PlayerSystemsService listens for achievements/leaderboard/GameOverData)
		self.OnGameOver:Fire(reason)
	end,
	tick = function(_self, _dt)
		-- No-op: game over is terminal
	end,
}

-- Assemble state handler lookup
stateHandlers = {
	Idle = IdleState,
	Countdown = CountdownState,
	Active = ActiveState,
	Intermission = IntermissionState,
	GameOver = GameOverState,
}

--[[
	_transitionTo: Internal state transition with enter callback.

	@param newState GameState -- Target state
]]
function WaveService:_transitionTo(newState: GameState)
	self._state = newState
	local handler = stateHandlers[newState]
	if handler and handler.enter then
		handler.enter(self)
	end
end

--[[
	OnInit: Synchronous initialization during bootstrap.
	Creates signals, initializes internal state. No yielding allowed.
]]
function WaveService:OnInit()
	-- Create signals for inter-service communication
	self.OnWaveStarted = Signal.new()
	self.OnWaveEnded = Signal.new()
	self.OnGameOver = Signal.new()

	-- Initialize state
	self._state = "Idle" :: GameState
	self._currentWave = 0
	self._stateTimer = 0
	self._waveEnemiesRemaining = 0
	self._waveEnemiesTotal = 0
	self._allEnemiesSpawned = false
	self._waveTrove = nil
end

--[[
	OnStart: Async startup after all services initialized.
	Resolves service references, connects Heartbeat, handles late-joining players.
]]
function WaveService:OnStart()
	-- Resolve service references via require (all services are initialized by now)
	local ServerServices = script.Parent
	local ok

	ok, AudioService = pcall(function()
		return require(ServerServices:FindFirstChild("AudioService"))
	end)
	if not ok then
		warn("[WaveService] AudioService not found -- audio integration disabled")
		AudioService = nil
	end

	ok, RemoteService = pcall(function()
		return require(ServerServices:FindFirstChild("RemoteService"))
	end)
	if not ok then
		warn("[WaveService] RemoteService not found -- client notifications disabled")
		RemoteService = nil
	end

	-- EnemyService and CombatService will be created in Plans 02/03
	-- Attempt to resolve them but expect nil during Plan 01 execution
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

	-- Phase 6: Resolve BossService for boss wave lifecycle
	ok, BossService = pcall(function()
		return require(ServerServices:FindFirstChild("BossService"))
	end)
	if not ok then
		BossService = nil
	end

	-- Phase 7: Resolve EconomyService for wave completion bonus
	ok, EconomyService = pcall(function()
		return require(ServerServices:FindFirstChild("EconomyService"))
	end)
	if not ok then
		EconomyService = nil
	end

	-- Phase 8: Resolve ScalingService for player-count difficulty scaling
	ok, ScalingService = pcall(function()
		return require(ServerServices:FindFirstChild("ScalingService"))
	end)
	if not ok then
		ScalingService = nil
	end

	-- Phase 8: Resolve GameModeService for mode-specific multipliers
	ok, GameModeService = pcall(function()
		return require(ServerServices:FindFirstChild("GameModeService"))
	end)
	if not ok then
		GameModeService = nil
	end

	-- Phase 10: Resolve PlayerSystemsService for game over integration
	ok, PlayerSystemsService = pcall(function()
		return require(ServerServices:FindFirstChild("PlayerSystemsService"))
	end)
	if not ok then
		PlayerSystemsService = nil
	end

	-- Phase 10: Resolve LeaderboardService for score updates on game over
	ok, LeaderboardService = pcall(function()
		return require(ServerServices:FindFirstChild("LeaderboardService"))
	end)
	if not ok then
		LeaderboardService = nil
	end

	-- Connect Heartbeat for state machine ticking
	self._heartbeatConnection = RunService.Heartbeat:Connect(function(dt: number)
		local handler = stateHandlers[self._state]
		if handler and handler.tick then
			handler.tick(self, dt)
		end
	end)

	-- Handle late-joining players: send enemy snapshot if game is in progress
	Players.PlayerAdded:Connect(function(player: Player)
		if self._state == "Active" or self._state == "Intermission" then
			-- Send current game state
			if RemoteService then
				RemoteService:FireClient("GameStateUpdate", player, self._state)
				RemoteService:FireClient("WaveUpdate", player, self._currentWave, self._waveEnemiesRemaining)
			end

			-- Send enemy snapshot for late joiners
			if EnemyService and EnemyService.GetSnapshot then
				local snapshot = EnemyService:GetSnapshot()
				if RemoteService and snapshot then
					RemoteService:FireClient("EnemySnapshot", player, snapshot)
				end
			end

			-- Phase 6: Send boss state snapshot for late joiners
			if BossService and BossService.IsBossActive and BossService:IsBossActive() then
				local bossState = BossService:GetBossState()
				if RemoteService and bossState then
					-- Serialize and send current boss state
					local wpData = {}
					for _, wp in bossState.weakPoints do
						table.insert(wpData, {
							id = wp.id,
							hp = wp.hp,
							maxHp = wp.maxHp,
							isActive = wp.isActive,
							offset = wp.offset,
						})
					end
					RemoteService:FireClient("BossStateUpdate", player, {
						position = bossState.position,
						phase = bossState.phase,
						weakPoints = wpData,
						totalHP = bossState.totalHP,
						maxTotalHP = bossState.maxTotalHP,
						waveNumber = bossState.waveNumber,
					})
				end
			end
		end
	end)
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

--[[
	StartGame: Begin the game loop. Transitions from Idle to Countdown.
	Called when the first player is ready or lobby countdown expires.

	@param startWave number? -- Optional start wave for checkpoint resume (default 1).
	  If startWave > 1, sets _currentWave to startWave - 1 so that Countdown:enter
	  increments to the correct wave number.
]]
function WaveService:StartGame(startWave: number?)
	if self._state ~= "Idle" then
		warn("[WaveService] StartGame called but state is " .. self._state .. " (expected Idle)")
		return
	end

	-- Support checkpoint resume: if startWave > 1, skip to that wave
	-- Countdown:enter increments _currentWave by 1, so set to startWave - 1
	local resolvedStart = startWave or 1
	if resolvedStart > 1 then
		self._currentWave = resolvedStart - 1
	else
		self._currentWave = 0
	end

	self:_transitionTo("Countdown")
end

--[[
	GetCurrentWave: Returns the current wave number.

	@return number -- Current wave (0 if game hasn't started)
]]
function WaveService:GetCurrentWave(): number
	return self._currentWave
end

--[[
	GetState: Returns the current game state.

	@return GameState -- Current state string
]]
function WaveService:GetState(): GameState
	return self._state
end

--[[
	NotifyEnemyDied: Called by EnemyService when an enemy is killed.
	Decrements the remaining enemy count for the current wave.
]]
function WaveService:NotifyEnemyDied()
	self._waveEnemiesRemaining = math.max(0, self._waveEnemiesRemaining - 1)
end

--[[
	NotifyAllEnemiesSpawned: Called by EnemyService when all enemies for the
	current wave have been spawned (they may still be alive).
]]
function WaveService:NotifyAllEnemiesSpawned()
	self._allEnemiesSpawned = true
end

--[[
	CheckGameOver: Called by CombatService when base or player HP changes.
	Forces an immediate game-over check outside the normal tick cycle.
]]
function WaveService:CheckGameOver()
	if self._state ~= "Active" then
		return
	end

	-- Base destroyed
	if CombatService and CombatService.GetBaseHP and CombatService:GetBaseHP() <= 0 then
		self:_transitionTo("GameOver")
		return
	end

	-- All players dead
	if CombatService and CombatService.AreAllPlayersDead and CombatService:AreAllPlayersDead() then
		self:_transitionTo("GameOver")
		return
	end
end

----------------------------------------------------------------------
-- Wave Scaling API (used by EnemyService to determine wave parameters)
----------------------------------------------------------------------

--[[
	GetWaveParameters: Returns scaling parameters for the given wave.
	EnemyService calls this to know how many enemies to spawn, their stats, etc.

	@param wave number -- Wave number
	@return table -- { enemyCount, hpMultiplier, speedMultiplier, spawnInterval }
]]
function WaveService:GetWaveParameters(wave: number): {
	enemyCount: number,
	hpMultiplier: number,
	speedMultiplier: number,
	spawnInterval: number,
	damageMultiplier: number,
}
	local baseEnemyCount = _calculateEnemyCount(wave)
	local baseHP = _calculateHPMultiplier(wave)
	local baseSpeed = _calculateSpeedMultiplier(wave)
	local baseSpawnInterval = _calculateSpawnInterval(wave)

	-- Phase 8: Apply player-count scaling (ScalingService)
	local enemyCountMult = 1.0
	local hpScaleMult = 1.0
	if ScalingService then
		enemyCountMult = ScalingService:GetEnemyCountMultiplier()
		hpScaleMult = ScalingService:GetEnemyHPMultiplier()
	end

	-- Phase 8: Apply game mode multipliers (GameModeService)
	local modeHPMult = 1.0
	local modeDamageMult = 1.0
	if GameModeService then
		modeHPMult = GameModeService:GetHPMultiplier()
		modeDamageMult = GameModeService:GetDamageMultiplier()
	end

	return {
		enemyCount = math.max(1, math.floor(baseEnemyCount * enemyCountMult)),
		hpMultiplier = baseHP * hpScaleMult * modeHPMult,
		speedMultiplier = baseSpeed,
		spawnInterval = baseSpawnInterval,
		damageMultiplier = modeDamageMult,
	}
end

--[[
	GetActiveSpawnDirections: Returns which spawn directions are unlocked for the given wave.
	Direction escalation follows user decision:
	- Waves 1-3: FRONT only
	- Waves 4-7: FRONT + SIDES
	- Waves 8+: FRONT + SIDES + ABOVE

	@param wave number -- Wave number
	@return { string } -- Array of direction keys ("FRONT", "SIDES", "ABOVE")
]]
function WaveService:GetActiveSpawnDirections(wave: number): { string }
	local directions = { "FRONT" }

	if wave >= GameConfig.WAVE.DIRECTION_UNLOCK.SIDES then
		table.insert(directions, "SIDES")
	end

	if wave >= GameConfig.WAVE.DIRECTION_UNLOCK.ABOVE then
		table.insert(directions, "ABOVE")
	end

	return directions
end

----------------------------------------------------------------------
-- Phase 6: Composition & Boss API
----------------------------------------------------------------------

--[[
	RollEnemyTypeForWave: Roll a random enemy type using composition weights
	for the given wave. Called by EnemyService during spawn group creation.

	@param wave number -- Wave number for composition lookup
	@return string -- Enemy type string (e.g. "Scout", "Bomber", "Sprinter")
]]
function WaveService:RollEnemyTypeForWave(wave: number): string
	local weights = _getCompositionWeights(wave)
	return _rollEnemyType(weights)
end

--[[
	IsBossWave: Returns whether the current wave is a boss wave.
	Plan 02 will use this to trigger BossService:SpawnBoss().

	@return boolean
]]
function WaveService:IsBossWave(): boolean
	return self._isBossWave
end

----------------------------------------------------------------------
-- Phase 10: Game Restart
----------------------------------------------------------------------

--[[
	RestartGame: Reset game state and restart from Wave 1.
	Resets wave counter, clears enemies, resets base HP, respawns all players,
	then transitions to Countdown for Wave 1.

	Only callable from GameOver state.
]]
function WaveService:RestartGame()
	if self._state ~= "GameOver" then
		warn("[WaveService] RestartGame called but state is " .. self._state .. " (expected GameOver)")
		return
	end

	-- Clean up any leftover wave state
	if self._waveTrove then
		self._waveTrove:Clean()
		self._waveTrove = nil
	end

	-- Reset internal state
	self._currentWave = 0
	self._stateTimer = 0
	self._waveEnemiesRemaining = 0
	self._waveEnemiesTotal = 0
	self._allEnemiesSpawned = false
	self._isBossWave = false

	-- Clear all remaining enemies
	if EnemyService and EnemyService.ClearAllEnemies then
		EnemyService:ClearAllEnemies()
	end

	-- Reset base HP
	if CombatService and CombatService.ResetBase then
		CombatService:ResetBase()
	end

	-- Respawn all players
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			pcall(function()
				player:LoadCharacter()
			end)
		end
	end

	-- Notify clients of restart
	if RemoteService then
		RemoteService:FireAllClients("GameStateUpdate", "Idle")
	end

	-- Transition to Countdown to start Wave 1
	self:_transitionTo("Countdown")
end

return WaveService
