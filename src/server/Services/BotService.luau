--!strict
--[[
	BotService.luau
	Simple bot replacement system for Galactic Defenders.

	When a player disconnects mid-game, BotService keeps their character
	alive and drives it with simple AI for 30 seconds. The bot stands in
	place, faces the nearest enemy, and deals basic damage at a fixed rate.

	Bot AI is intentionally simple per user decision: "einfach halten"
	(keep it simple). No pathfinding, no movement, no weapon switching.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: MULT-05 (bot replacement on disconnect)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- Forward-declare service references (resolved in OnStart via pcall)
local EnemyService: any = nil
local RemoteService: any = nil
local WaveService: any = nil

local BotService = {}

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------

local LOBBY = GameConfig.MULTIPLAYER.LOBBY
local BOT = GameConfig.MULTIPLAYER.BOT

----------------------------------------------------------------------
-- Types
----------------------------------------------------------------------

type BotData = {
	model: Model,
	connection: RBXScriptConnection,
	playerName: string,
	lastFireTime: number,
}

----------------------------------------------------------------------
-- Internal State
----------------------------------------------------------------------

-- Active bots keyed by departing player name
BotService._activeBots = {} :: { [string]: BotData }

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Lightweight initialization. No special setup needed.
]]
function BotService:OnInit()
	self._activeBots = {}
end

--[[
	OnStart: Resolve service references. Connect to game-over signal
	for cleanup.
]]
function BotService:OnStart()
	local ServerServices = script.Parent
	local ok

	ok, EnemyService = pcall(function()
		return require(ServerServices:FindFirstChild("EnemyService"))
	end)
	if not ok then
		EnemyService = nil
	end

	ok, RemoteService = pcall(function()
		return require(ServerServices:FindFirstChild("RemoteService"))
	end)
	if not ok then
		RemoteService = nil
	end

	ok, WaveService = pcall(function()
		return require(ServerServices:FindFirstChild("WaveService"))
	end)
	if not ok then
		WaveService = nil
	end

	-- Connect to game over signal for cleanup
	if WaveService and WaveService.OnGameOver then
		WaveService.OnGameOver:Connect(function()
			self:CleanupAllBots()
		end)
	end
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

--[[
	SpawnBot: Replace a disconnected player with a simple AI bot.
	Keeps the departing player's character alive and drives it with
	basic targeting AI.

	Called from LobbyService on PlayerRemoving during active game.

	@param departingPlayer Player -- The player who disconnected
]]
function BotService:SpawnBot(departingPlayer: Player)
	local playerName = departingPlayer.Name

	-- Don't spawn duplicate bots
	if self._activeBots[playerName] then
		return
	end

	-- Try to keep the departing player's character alive
	local character = departingPlayer.Character
	if not character then
		warn("[BotService] No character found for " .. playerName .. " -- cannot spawn bot")
		return
	end

	-- Reparent character to workspace to prevent auto-destruction on PlayerRemoving
	-- (Roblox may garbage-collect characters of removed players)
	if character.Parent ~= workspace then
		character.Parent = workspace
	end

	-- Ensure humanoid exists and is alive
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		warn("[BotService] Character dead or no humanoid for " .. playerName)
		return
	end

	-- Add a BillboardGui to show "BOT" above the character
	local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if rootPart then
		local billboard = Instance.new("BillboardGui")
		billboard.Name = "BotLabel"
		billboard.Adornee = rootPart
		billboard.Size = UDim2.new(4, 0, 1, 0)
		billboard.StudsOffset = Vector3.new(0, 3, 0)
		billboard.AlwaysOnTop = true
		billboard.Parent = rootPart

		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.Size = UDim2.new(1, 0, 1, 0)
		label.BackgroundTransparency = 1
		label.Text = "[BOT] " .. playerName
		label.TextColor3 = Color3.fromRGB(255, 200, 0)
		label.TextStrokeTransparency = 0.5
		label.TextScaled = true
		label.Font = Enum.Font.GothamBold
		label.Parent = billboard
	end

	-- Start simple AI loop via Heartbeat connection
	local lastFireTime = os.clock()
	local connection = RunService.Heartbeat:Connect(function(_dt: number)
		-- Safety check: character still exists
		if not character or not character.Parent then
			self:RemoveBot(playerName)
			return
		end

		local botHumanoid = character:FindFirstChildOfClass("Humanoid")
		if not botHumanoid or botHumanoid.Health <= 0 then
			self:RemoveBot(playerName)
			return
		end

		-- Find nearest enemy
		if not EnemyService or not EnemyService.GetAllAliveEnemies then
			return
		end

		local enemies = EnemyService:GetAllAliveEnemies()
		if #enemies == 0 then
			return -- No enemies; stand still (Intermission or wave cleared)
		end

		local botRoot = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not botRoot then
			return
		end

		-- Find nearest enemy
		local nearestEnemy: any = nil
		local nearestDist = math.huge
		for _, enemy in enemies do
			local dist = (enemy.position - botRoot.Position).Magnitude
			if dist < nearestDist then
				nearestDist = dist
				nearestEnemy = enemy
			end
		end

		if not nearestEnemy then
			return
		end

		-- Face the nearest enemy using CFrame.lookAt
		local targetPos = nearestEnemy.position
		local lookCFrame = CFrame.lookAt(botRoot.Position, Vector3.new(targetPos.X, botRoot.Position.Y, targetPos.Z))
		botRoot.CFrame = lookCFrame

		-- Fire at fixed rate (simplified: direct damage to nearest enemy)
		local now = os.clock()
		if (now - lastFireTime) >= BOT.FIRE_INTERVAL then
			lastFireTime = now

			if EnemyService and EnemyService.DamageEnemy then
				EnemyService:DamageEnemy(nearestEnemy.id, BOT.DAMAGE)
			end
		end
	end)

	-- Store bot data
	self._activeBots[playerName] = {
		model = character,
		connection = connection,
		playerName = playerName,
		lastFireTime = lastFireTime,
	}

	-- Notify team
	if RemoteService then
		RemoteService:FireAllClients("PlayerLeftNotice", playerName, "bot_active")
	end

	-- Schedule automatic removal after BOT_DURATION
	task.delay(LOBBY.BOT_DURATION, function()
		self:RemoveBot(playerName)
	end)
end

--[[
	RemoveBot: Remove a bot and destroy its model.

	@param playerName string -- Name of the player the bot replaced
]]
function BotService:RemoveBot(playerName: string)
	local botData = self._activeBots[playerName]
	if not botData then
		return
	end

	-- Disconnect Heartbeat AI loop
	if botData.connection then
		botData.connection:Disconnect()
	end

	-- Destroy the bot model
	if botData.model and botData.model.Parent then
		botData.model:Destroy()
	end

	-- Remove from tracking
	self._activeBots[playerName] = nil

	-- Notify team
	if RemoteService then
		RemoteService:FireAllClients("PlayerLeftNotice", playerName, "bot_removed")
	end
end

--[[
	CleanupAllBots: Remove all active bots. Called on game over or
	wave service cleanup.
]]
function BotService:CleanupAllBots()
	-- Collect names first to avoid modifying table during iteration
	local names = {}
	for name, _ in self._activeBots do
		table.insert(names, name)
	end

	for _, name in names do
		self:RemoveBot(name)
	end
end

return BotService
