--!strict
--[[
	TutorialService.luau
	Optional tutorial system with NPC guide "Kommandant" for Galactic Defenders.

	Runs two isolated tutorial waves in the lobby server, completely separate
	from the main game loop. Tutorial enemies are flagged with _isTutorialEnemy
	so economy, achievements, and checkpoint systems skip them.

	Wave 1: Movement + shooting tutorial (5 easy enemies)
	Wave 2: Shop tutorial (3 atmosphere enemies, waits for shop open or timeout)

	All dialogue is in German per game localization pattern.
	NPC "Kommandant" is placed in the lobby by EnvironmentService.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: PLYR-01 (tutorial)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- Forward-declare service references (resolved in OnStart via require)
local RemoteService: any = nil
local EnemyService: any = nil
local DataService: any = nil

----------------------------------------------------------------------
-- Type Definitions
----------------------------------------------------------------------

type TutorialState = {
	phase: string,
	step: number,
	enemiesAlive: number,
	tutorialEnemyIds: { number },
	shopOpenedOrTimedOut: boolean,
	startTime: number,
}

----------------------------------------------------------------------
-- Module
----------------------------------------------------------------------

local TutorialService = {}

-- Active tutorials per player
local _activeTutorials: { [number]: TutorialState } = {}

-- Tutorial-specific enemy tracking
local _tutorialEnemies: { [number]: number } = {} -- enemyId -> player UserId

-- Tutorial spawn position (in front of player in lobby practice area)
local TUTORIAL_SPAWN_OFFSET = Vector3.new(0, 15, -30) -- Relative to lobby center
local TUTORIAL_SPAWN_BASE = Vector3.new(0, 15, 230)    -- Lobby area Z

-- Phase constants
local PHASE_IDLE = "IDLE"
local PHASE_WAVE_1 = "WAVE_1"
local PHASE_WAVE_1_COMBAT = "WAVE_1_COMBAT"
local PHASE_WAVE_2 = "WAVE_2"
local PHASE_WAVE_2_SHOP = "WAVE_2_SHOP"
local PHASE_COMPLETE = "COMPLETE"

-- Dialogue delay from config
local NPC_DIALOGUE_DELAY = GameConfig.TUTORIAL.NPC_DIALOGUE_DELAY

----------------------------------------------------------------------
-- Internal: Enemy Spawning (Tutorial-specific)
----------------------------------------------------------------------

--[[
	_spawnTutorialEnemy: Spawn a single tutorial enemy via EnemyService.
	Marks the enemy with _isTutorialEnemy flag so other services skip it.
	Uses reduced HP per GameConfig.TUTORIAL.ENEMY_HP_MULTIPLIER.

	@param player Player -- tutorial owner
	@param position Vector3 -- spawn position
]]
local function _spawnTutorialEnemy(player: Player, position: Vector3)
	if not EnemyService then
		warn("[TutorialService] EnemyService not available for tutorial enemy spawn")
		return
	end

	-- Get template for Scout (tutorial uses Scouts only)
	local template = GameConfig.ENEMIES.Scout
	if not template then
		warn("[TutorialService] Scout enemy template not found")
		return
	end

	-- Use EnemyService's internal ID counter by spawning directly
	-- We access SpawnEnemy or create a tutorial-specific spawn method
	-- Since we need the _isTutorialEnemy flag, we use a direct approach
	local tutorialHP = math.floor(template.hp * GameConfig.TUTORIAL.ENEMY_HP_MULTIPLIER)

	-- Fire TutorialEnemySpawned to the specific player
	if RemoteService then
		-- Generate a tutorial-specific ID (negative range to avoid collision)
		local tutId = -(os.clock() * 1000 + math.random(1, 999))
		tutId = math.floor(tutId)

		-- Track this enemy
		_tutorialEnemies[tutId] = player.UserId

		-- Update tutorial state
		local state = _activeTutorials[player.UserId]
		if state then
			state.enemiesAlive += 1
			table.insert(state.tutorialEnemyIds, tutId)
		end

		-- Fire to the specific player only
		RemoteService:FireClient(player, "TutorialEnemySpawned", {
			id = tutId,
			type = "Scout",
			position = position,
			hp = tutorialHP,
			maxHp = tutorialHP,
			_isTutorialEnemy = true,
		})
	end
end

--[[
	_clearTutorialEnemies: Remove all tutorial enemies for a player.

	@param userId number -- player's UserId
]]
local function _clearTutorialEnemies(userId: number)
	local state = _activeTutorials[userId]
	if not state then
		return
	end

	-- Clear tracked tutorial enemies
	for _, enemyId in state.tutorialEnemyIds do
		_tutorialEnemies[enemyId] = nil
	end

	state.tutorialEnemyIds = {}
	state.enemiesAlive = 0

	-- Notify client to clear tutorial enemies
	local player = Players:GetPlayerByUserId(userId)
	if player and RemoteService then
		RemoteService:FireClient(player, "TutorialState", {
			phase = state.phase,
			message = "enemies_cleared",
		})
	end
end

----------------------------------------------------------------------
-- Tutorial Flow
----------------------------------------------------------------------

--[[
	_sendDialogue: Send NPC dialogue to a player.

	@param player Player
	@param message string -- dialogue text
	@param duration number -- display duration in seconds
]]
local function _sendDialogue(player: Player, message: string, duration: number)
	if RemoteService then
		RemoteService:FireClient(player, "TutorialDialogue", {
			speakerName = "Kommandant",
			message = message,
			duration = duration,
		})
	end
end

--[[
	_sendState: Send tutorial state update to a player.

	@param player Player
	@param phase string
	@param message string
]]
local function _sendState(player: Player, phase: string, message: string)
	if RemoteService then
		RemoteService:FireClient(player, "TutorialState", {
			phase = phase,
			message = message,
		})
	end
end

--[[
	StartTutorial: Begin the tutorial sequence for a player.
	Can be replayed even if previously completed.

	@param player Player
]]
function TutorialService:StartTutorial(player: Player)
	local userId = player.UserId

	-- Prevent double-start
	if _activeTutorials[userId] then
		warn("[TutorialService] Player " .. player.Name .. " already in tutorial")
		return
	end

	-- Initialize tutorial state
	_activeTutorials[userId] = {
		phase = PHASE_WAVE_1,
		step = 1,
		enemiesAlive = 0,
		tutorialEnemyIds = {},
		shopOpenedOrTimedOut = false,
		startTime = os.clock(),
	}

	print("[TutorialService] Starting tutorial for " .. player.Name)

	-- Send initial state
	_sendState(player, PHASE_WAVE_1, "Bewege dich und schaue dich um")

	-- Dialogue 1: Movement intro
	_sendDialogue(player, "Willkommen, Verteidiger! Bewege dich mit WASD und schaue dich mit der Maus um.", 5)

	-- After NPC_DIALOGUE_DELAY: combat intro dialogue
	task.delay(NPC_DIALOGUE_DELAY, function()
		local state = _activeTutorials[userId]
		if not state or state.phase ~= PHASE_WAVE_1 then
			return
		end

		-- Dialogue 2: Shooting intro
		_sendDialogue(player, "Feinde naehern sich! Ziele und schiesse mit der linken Maustaste.", 4)

		-- Advance to combat phase
		state.phase = PHASE_WAVE_1_COMBAT
		_sendState(player, PHASE_WAVE_1_COMBAT, "Schiesse auf die Feinde!")

		-- Spawn tutorial Wave 1 enemies
		local enemyCount = GameConfig.TUTORIAL.WAVE_1_ENEMY_COUNT
		local spawnBase = TUTORIAL_SPAWN_BASE

		for i = 1, enemyCount do
			-- Spread enemies in a line in front of the player
			local offsetX = (i - math.ceil(enemyCount / 2)) * 8
			local spawnPos = spawnBase + Vector3.new(offsetX, 0, -20 - i * 5)
			_spawnTutorialEnemy(player, spawnPos)
		end
	end)
end

--[[
	OnTutorialEnemyKilled: Called when a tutorial enemy is destroyed.
	Checks if all Wave 1 enemies are dead to advance to Wave 2.

	@param enemyId number -- tutorial enemy ID
]]
function TutorialService:OnTutorialEnemyKilled(enemyId: number)
	local userId = _tutorialEnemies[enemyId]
	if not userId then
		return
	end

	-- Clean up this enemy
	_tutorialEnemies[enemyId] = nil

	local state = _activeTutorials[userId]
	if not state then
		return
	end

	state.enemiesAlive = math.max(0, state.enemiesAlive - 1)

	-- Remove from tracked list
	for i, id in state.tutorialEnemyIds do
		if id == enemyId then
			table.remove(state.tutorialEnemyIds, i)
			break
		end
	end

	-- Check if all Wave 1 enemies are dead
	if state.phase == PHASE_WAVE_1_COMBAT and state.enemiesAlive <= 0 then
		local player = Players:GetPlayerByUserId(userId)
		if not player then
			return
		end

		-- Congratulations dialogue
		_sendDialogue(player, "Ausgezeichnet! Du bist ein Naturtalent.", 4)

		-- Advance to Wave 2 after a brief pause
		task.delay(NPC_DIALOGUE_DELAY, function()
			self:_startWave2(player)
		end)
	end
end

--[[
	_startWave2: Begin the shop tutorial wave.

	@param player Player
]]
function TutorialService:_startWave2(player: Player)
	local userId = player.UserId
	local state = _activeTutorials[userId]
	if not state then
		return
	end

	state.phase = PHASE_WAVE_2
	state.step = 2

	_sendState(player, PHASE_WAVE_2, "Oeffne den Shop")

	-- Dialogue: Shop introduction
	_sendDialogue(player, "Besuche den Waffen-Shop! Oeffne das Shop-Menue und kaufe deine erste Waffe.", 5)

	-- Spawn a few atmosphere enemies
	local enemyCount = GameConfig.TUTORIAL.WAVE_2_ENEMY_COUNT
	local spawnBase = TUTORIAL_SPAWN_BASE

	for i = 1, enemyCount do
		local offsetX = (i - math.ceil(enemyCount / 2)) * 10
		local spawnPos = spawnBase + Vector3.new(offsetX, 0, -30 - i * 5)
		_spawnTutorialEnemy(player, spawnPos)
	end

	-- Advance to shop-waiting phase
	state.phase = PHASE_WAVE_2_SHOP

	-- Set 30-second timeout
	task.delay(30, function()
		local currentState = _activeTutorials[userId]
		if currentState and currentState.phase == PHASE_WAVE_2_SHOP and not currentState.shopOpenedOrTimedOut then
			currentState.shopOpenedOrTimedOut = true
			self:_completeTutorial(player)
		end
	end)
end

--[[
	OnPlayerOpenedShop: Called when a tutorial player opens the shop.
	Advances Wave 2 to completion.

	@param player Player
]]
function TutorialService:OnPlayerOpenedShop(player: Player)
	local userId = player.UserId
	local state = _activeTutorials[userId]
	if not state or state.phase ~= PHASE_WAVE_2_SHOP then
		return
	end

	if state.shopOpenedOrTimedOut then
		return
	end

	state.shopOpenedOrTimedOut = true
	self:_completeTutorial(player)
end

--[[
	_completeTutorial: Finish the tutorial, save completion, clean up.

	@param player Player
]]
function TutorialService:_completeTutorial(player: Player)
	local userId = player.UserId
	local state = _activeTutorials[userId]
	if not state then
		return
	end

	state.phase = PHASE_COMPLETE

	-- Final dialogue
	_sendDialogue(player, "Perfekt! Du bist bereit fuer den Kampf. Viel Glueck, Verteidiger!", 5)

	-- Mark tutorial complete in player data
	if DataService and DataService.UpdateData then
		task.spawn(function()
			pcall(function()
				DataService:UpdateData(player, function(data: any)
					data.tutorialCompleted = true
				end)
			end)
		end)
	end

	-- Clear tutorial enemies
	_clearTutorialEnemies(userId)

	-- Fire TutorialComplete to player
	if RemoteService then
		RemoteService:FireClient(player, "TutorialComplete", {})
	end

	-- Send final state
	_sendState(player, PHASE_COMPLETE, "Tutorial abgeschlossen!")

	-- Clean up after a brief delay (let client show completion message)
	task.delay(3, function()
		_activeTutorials[userId] = nil
	end)

	print("[TutorialService] Tutorial completed for " .. player.Name)
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

--[[
	IsPlayerInTutorial: Check if a player is currently in tutorial.

	@param player Player
	@return boolean
]]
function TutorialService:IsPlayerInTutorial(player: Player): boolean
	return _activeTutorials[player.UserId] ~= nil
end

--[[
	IsTutorialEnemy: Check if an enemy ID belongs to the tutorial system.
	Used by other services (EconomyService, AchievementService, etc.)
	to skip processing for tutorial enemies.

	@param enemyId number
	@return boolean
]]
function TutorialService:IsTutorialEnemy(enemyId: number): boolean
	return _tutorialEnemies[enemyId] ~= nil
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization during bootstrap.
	No yielding allowed.
]]
function TutorialService:OnInit()
	_activeTutorials = {}
	_tutorialEnemies = {}
end

--[[
	OnStart: Async startup after all services initialized.
	Resolves service references, registers remote handlers.
]]
function TutorialService:OnStart()
	local ServerServices = script.Parent
	local ok

	-- Resolve RemoteService
	ok, RemoteService = pcall(function()
		return require(ServerServices:FindFirstChild("RemoteService"))
	end)
	if not ok then
		warn("[TutorialService] RemoteService not found -- tutorial networking disabled")
		RemoteService = nil
	end

	-- Resolve EnemyService
	ok, EnemyService = pcall(function()
		return require(ServerServices:FindFirstChild("EnemyService"))
	end)
	if not ok then
		warn("[TutorialService] EnemyService not found")
		EnemyService = nil
	end

	-- Resolve DataService
	ok, DataService = pcall(function()
		return require(ServerServices:FindFirstChild("DataService"))
	end)
	if not ok then
		warn("[TutorialService] DataService not found -- tutorial completion won't persist")
		DataService = nil
	end

	-- Register RequestTutorial handler
	if RemoteService then
		RemoteService:RegisterHandler("RequestTutorial", function(player: Player)
			if not GameConfig.TUTORIAL.ENABLED then
				return
			end
			self:StartTutorial(player)
		end)
	end

	-- Listen for OpenShop remote to detect when tutorial player opens shop
	-- This hooks into the existing shop system to detect the event
	if RemoteService then
		-- We listen on OpenRobuxShop and PurchaseWeapon as proxy for shop interaction
		-- The simplest approach: hook into the shop open flow
		local shopRemote = ReplicatedStorage:FindFirstChild("OpenShop")
		if shopRemote and shopRemote:IsA("RemoteEvent") then
			shopRemote.OnServerEvent:Connect(function(player: Player)
				self:OnPlayerOpenedShop(player)
			end)
		end

		-- Also listen for PurchaseWeapon as shop interaction
		local purchaseRemote = ReplicatedStorage:FindFirstChild("PurchaseWeapon")
		if purchaseRemote and purchaseRemote:IsA("RemoteEvent") then
			purchaseRemote.OnServerEvent:Connect(function(player: Player)
				self:OnPlayerOpenedShop(player)
			end)
		end

		-- Also listen for OpenRobuxShop as shop interaction
		local robuxShopRemote = ReplicatedStorage:FindFirstChild("OpenRobuxShop")
		if robuxShopRemote and robuxShopRemote:IsA("RemoteEvent") then
			robuxShopRemote.OnServerEvent:Connect(function(player: Player)
				self:OnPlayerOpenedShop(player)
			end)
		end
	end

	-- Cleanup on player leaving
	Players.PlayerRemoving:Connect(function(player: Player)
		local userId = player.UserId
		if _activeTutorials[userId] then
			_clearTutorialEnemies(userId)
			_activeTutorials[userId] = nil
		end
	end)

	print("[TutorialService] Initialized")
end

return TutorialService
