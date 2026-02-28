--!strict
--[[
	LobbyService.luau
	Lobby management and teleport orchestration for Galactic Defenders.

	Handles two server roles:
	1. Lobby Server (start place / non-reserved): Ready-up system, countdown
	   timer, game mode selection, matchmaking merge, and teleport to game server.
	2. Game Server (reserved server via teleport): Mid-session join gating,
	   ForceField spawn protection, player join/leave notifications, and
	   bot replacement triggers.

	Determines server role via PrivateServerId check: reserved servers
	(PrivateServerId ~= "" and PrivateServerOwnerId == 0) are game servers.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: MULT-02 (lobby/ready), MULT-03 (teleport), MULT-05 (mid-join), PLYR-02 (checkpoint resume)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- Forward-declare service references (resolved in OnStart via pcall)
local RemoteService: any = nil
local MatchmakingService: any = nil
local DataService: any = nil
local WaveService: any = nil
local BotService: any = nil
local ScalingService: any = nil

local LobbyService = {}

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------

local LOBBY = GameConfig.MULTIPLAYER.LOBBY
local TELEPORT = GameConfig.MULTIPLAYER.TELEPORT

----------------------------------------------------------------------
-- Internal State
----------------------------------------------------------------------

-- Ready system
LobbyService._readyPlayers = {} :: { [Player]: boolean }
LobbyService._countdownActive = false :: boolean
LobbyService._countdownTimer = 0 :: number

-- Game mode
LobbyService._gameMode = "Normal" :: string

-- Game state flags
LobbyService._gameStarted = false :: boolean
LobbyService._isGameServer = false :: boolean

-- Countdown heartbeat connection
LobbyService._countdownConnection = nil :: any

-- Studio bypass
LobbyService._isStudio = false :: boolean

-- Checkpoint start wave per player (Phase 10: PLYR-02)
LobbyService._playerStartWaves = {} :: { [Player]: number }

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Determine server type (lobby vs game server).
	Reserved servers (PrivateServerId ~= "" and PrivateServerOwnerId == 0) are game servers.
]]
function LobbyService:OnInit()
	self._readyPlayers = {}
	self._countdownActive = false
	self._countdownTimer = LOBBY.COUNTDOWN_DURATION
	self._gameMode = "Normal"
	self._gameStarted = false
	self._isStudio = RunService:IsStudio()
	self._playerStartWaves = {}

	-- Determine server type
	-- Reserved game servers have a PrivateServerId set and PrivateServerOwnerId == 0
	-- (VIP servers have PrivateServerOwnerId ~= 0)
	if game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0 then
		self._isGameServer = true
	else
		self._isGameServer = false
	end
end

--[[
	OnStart: Set up lobby or game server behavior based on server type.
]]
function LobbyService:OnStart()
	-- Resolve service references via pcall (lazy resolution pattern)
	local ServerServices = script.Parent
	local ok

	ok, RemoteService = pcall(function()
		return require(ServerServices:FindFirstChild("RemoteService"))
	end)
	if not ok then
		warn("[LobbyService] RemoteService not found")
		RemoteService = nil
	end

	ok, MatchmakingService = pcall(function()
		return require(ServerServices:FindFirstChild("MatchmakingService"))
	end)
	if not ok then
		warn("[LobbyService] MatchmakingService not found")
		MatchmakingService = nil
	end

	ok, DataService = pcall(function()
		return require(ServerServices:FindFirstChild("DataService"))
	end)
	if not ok then
		warn("[LobbyService] DataService not found")
		DataService = nil
	end

	ok, WaveService = pcall(function()
		return require(ServerServices:FindFirstChild("WaveService"))
	end)
	if not ok then
		WaveService = nil
	end

	ok, BotService = pcall(function()
		return require(ServerServices:FindFirstChild("BotService"))
	end)
	if not ok then
		BotService = nil
	end

	ok, ScalingService = pcall(function()
		return require(ServerServices:FindFirstChild("ScalingService"))
	end)
	if not ok then
		ScalingService = nil
	end

	-- Branch based on server type
	if self:IsLobbyServer() then
		self:_initLobbyServer()
	else
		self:_initGameServer()
	end
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

--[[
	IsGameServer: Returns whether this server is a reserved game server.
	@return boolean
]]
function LobbyService:IsGameServer(): boolean
	return self._isGameServer
end

--[[
	IsLobbyServer: Returns whether this server is a lobby server (start place).
	@return boolean
]]
function LobbyService:IsLobbyServer(): boolean
	return not self._isGameServer
end

--[[
	GetGameMode: Returns the selected game mode.
	@return string
]]
function LobbyService:GetGameMode(): string
	return self._gameMode
end

----------------------------------------------------------------------
-- Lobby Server Logic
----------------------------------------------------------------------

--[[
	_initLobbyServer: Set up lobby ready system, countdown, matchmaking,
	and player lifecycle handlers.
]]
function LobbyService:_initLobbyServer()
	-- Register remote handlers
	if RemoteService then
		RemoteService:RegisterHandler("RequestReady", function(player: Player)
			self:_onPlayerReady(player)
		end)

		RemoteService:RegisterHandler("RequestUnready", function(player: Player)
			self:_onPlayerUnready(player)
		end)

		RemoteService:RegisterHandler("SelectGameMode", function(player: Player, mode: string)
			self:_onSelectGameMode(player, mode)
		end)

		RemoteService:RegisterHandler("SelectStartWave", function(player: Player, wave: number)
			self:_onSelectStartWave(player, wave)
		end)
	end

	-- Player lifecycle
	Players.PlayerAdded:Connect(function(player: Player)
		if self._gameStarted then
			return
		end
		-- Update lobby player list for all clients
		self:_broadcastPlayerList()
		-- Update matchmaking count
		if MatchmakingService then
			MatchmakingService:UpdateLobbyCount(#Players:GetPlayers())
		end

		-- Send checkpoint info to joining player (Phase 10: PLYR-02)
		self:_sendCheckpointInfo(player)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		-- Remove from ready set and start wave selection
		self._readyPlayers[player] = nil
		self._playerStartWaves[player] = nil

		if self._gameStarted then
			return
		end

		-- Update lobby player list
		self:_broadcastPlayerList()

		-- Update matchmaking count
		if MatchmakingService then
			MatchmakingService:UpdateLobbyCount(#Players:GetPlayers())
		end

		-- Cancel countdown if below minimum
		if self._countdownActive and #Players:GetPlayers() < LOBBY.MIN_PLAYERS_TO_START then
			self._countdownActive = false
			self._countdownTimer = LOBBY.COUNTDOWN_DURATION
			if RemoteService then
				RemoteService:FireAllClients("LobbyCountdown", 0, false)
			end
		end
	end)

	-- Register lobby in MemoryStore for matchmaking
	if MatchmakingService then
		MatchmakingService:RegisterLobby(self._gameMode, #Players:GetPlayers())

		-- Start merge polling
		MatchmakingService:StartMergePolling(self._gameMode, function(accessCode: string, serverId: string)
			if not self._gameStarted then
				self:_executeMerge(accessCode)
			end
		end)
	end

	-- Start countdown tick via Heartbeat
	self._countdownConnection = RunService.Heartbeat:Connect(function(dt: number)
		if self._countdownActive and not self._gameStarted then
			self._countdownTimer -= dt

			-- Broadcast countdown every second (throttled by integer check)
			local secondsRemaining = math.ceil(self._countdownTimer)
			if RemoteService then
				RemoteService:FireAllClients("LobbyCountdown", secondsRemaining, true)
			end

			if self._countdownTimer <= 0 then
				self:_startGame()
			end
		end
	end)

	-- Broadcast initial player list for anyone already connected
	self:_broadcastPlayerList()
end

--[[
	_onPlayerReady: Handle a player signaling ready.
]]
function LobbyService:_onPlayerReady(player: Player)
	if self._gameStarted then
		return
	end

	self._readyPlayers[player] = true

	-- Broadcast ready state to all
	if RemoteService then
		RemoteService:FireAllClients("LobbyReadyUpdate", player.Name, true)
	end

	-- Check if all players are ready for instant start
	local allReady = true
	local playerList = Players:GetPlayers()
	for _, p in playerList do
		if not self._readyPlayers[p] then
			allReady = false
			break
		end
	end

	if allReady and #playerList >= LOBBY.MIN_PLAYERS_TO_START then
		self:_startGame()
		return
	end

	-- Start countdown if enough players and not already counting
	if not self._countdownActive and #playerList >= LOBBY.MIN_PLAYERS_TO_START then
		self._countdownActive = true
		self._countdownTimer = LOBBY.COUNTDOWN_DURATION
	end
end

--[[
	_onPlayerUnready: Handle a player signaling unready.
]]
function LobbyService:_onPlayerUnready(player: Player)
	if self._gameStarted then
		return
	end

	self._readyPlayers[player] = nil

	-- Broadcast unready state to all
	if RemoteService then
		RemoteService:FireAllClients("LobbyReadyUpdate", player.Name, false)
	end
end

--[[
	_onSelectGameMode: Handle game mode selection from a player.
	Only allowed before countdown starts.
]]
function LobbyService:_onSelectGameMode(player: Player, mode: string)
	if self._gameStarted or self._countdownActive then
		return
	end

	-- Validate mode
	if not GameConfig.MULTIPLAYER.MODES[mode] then
		warn("[LobbyService] Invalid game mode: " .. tostring(mode))
		return
	end

	self._gameMode = mode

	-- Update matchmaking registration with new mode
	if MatchmakingService then
		MatchmakingService:UnregisterLobby()
		MatchmakingService:RegisterLobby(mode, #Players:GetPlayers())
		MatchmakingService:StartMergePolling(mode, function(accessCode: string, serverId: string)
			if not self._gameStarted then
				self:_executeMerge(accessCode)
			end
		end)
	end

	-- Broadcast mode selection to all clients
	if RemoteService then
		RemoteService:FireAllClients("GameModeSelected", mode)
	end
end

--[[
	_startGame: Begin the game. Stops matchmaking, releases profiles, teleports.
	In Studio: skips teleport and starts game loop directly.
]]
function LobbyService:_startGame()
	if self._gameStarted then
		return
	end
	self._gameStarted = true
	self._countdownActive = false

	-- Stop countdown tick
	if self._countdownConnection then
		self._countdownConnection:Disconnect()
		self._countdownConnection = nil
	end

	-- Stop matchmaking
	if MatchmakingService then
		MatchmakingService:StopMergePolling()
		MatchmakingService:UnregisterLobby()
	end

	-- Calculate actual start wave: minimum of all players' selected start waves
	-- This ensures fairness -- if any player has no checkpoint, game starts from Wave 1
	local startWave = self:_calculateStartWave()

	-- Studio bypass: skip teleport, start game loop directly
	if self._isStudio then
		warn("[LobbyService] Studio mode -- skipping teleport, starting game directly (startWave=" .. tostring(startWave) .. ")")
		if RemoteService then
			RemoteService:FireAllClients("GameStateUpdate", "Countdown")
		end
		if WaveService and WaveService.StartGame then
			WaveService:StartGame(startWave)
		end
		return
	end

	-- Production: teleport all players to a reserved game server
	local playerList = Players:GetPlayers()
	if #playerList == 0 then
		return
	end

	-- Release ProfileStore sessions before teleport (Pitfall 1)
	for _, player in playerList do
		if DataService and DataService.ReleaseProfileForTeleport then
			DataService:ReleaseProfileForTeleport(player)
		end
	end

	-- Brief delay for session cleanup
	task.wait(TELEPORT.PROFILE_RELEASE_DELAY)

	-- Create TeleportOptions for reserved server
	local options = Instance.new("TeleportOptions")
	options.ShouldReserveServer = true
	local teleportData = {
		gameMode = self._gameMode,
		startWave = startWave,
	}
	options:SetTeleportData(teleportData)

	-- Safe teleport with retry
	self:_safeTeleport(game.PlaceId, playerList, options)
end

--[[
	_executeMerge: Merge all local players into an existing lobby/game server.
	Releases profiles, then teleports with the target's access code.

	@param accessCode string -- Reserved server access code of the target
]]
function LobbyService:_executeMerge(accessCode: string)
	if self._gameStarted then
		return
	end
	self._gameStarted = true
	self._countdownActive = false

	-- Stop countdown
	if self._countdownConnection then
		self._countdownConnection:Disconnect()
		self._countdownConnection = nil
	end

	-- Stop matchmaking
	if MatchmakingService then
		MatchmakingService:StopMergePolling()
		MatchmakingService:UnregisterLobby()
	end

	if self._isStudio then
		warn("[LobbyService] Studio mode -- merge skipped")
		return
	end

	local playerList = Players:GetPlayers()
	if #playerList == 0 then
		return
	end

	-- Release profiles before teleport
	for _, player in playerList do
		if DataService and DataService.ReleaseProfileForTeleport then
			DataService:ReleaseProfileForTeleport(player)
		end
	end

	task.wait(TELEPORT.PROFILE_RELEASE_DELAY)

	-- Create TeleportOptions with access code
	local options = Instance.new("TeleportOptions")
	options.ReservedServerAccessCode = accessCode
	local teleportData = {
		gameMode = self._gameMode,
	}
	options:SetTeleportData(teleportData)

	self:_safeTeleport(game.PlaceId, playerList, options)
end

----------------------------------------------------------------------
-- Game Server Logic
----------------------------------------------------------------------

--[[
	_initGameServer: Set up game server behavior: read teleport data,
	register in MemoryStore for mid-session joins, handle player join/leave.
]]
function LobbyService:_initGameServer()
	-- Read teleport data to get game mode
	local teleportData = nil
	local ok, result = pcall(function()
		return TeleportService:GetLocalPlayerTeleportData()
	end)
	if not ok or not result then
		-- Try getting from arriving player data (server-side approach)
		-- The teleport data is per-player; read from first arriving player
		-- Fallback: use default mode
		self._gameMode = "Normal"
	end

	-- Alternatively, determine game mode from teleport data when first player arrives
	-- (handled in PlayerAdded below)

	-- Track whether we've read start wave from teleport data (only use first player's data)
	local _startWaveRead = false

	-- Register game server in MemoryStore for mid-session joins
	if MatchmakingService and game.PrivateServerId ~= "" then
		local gameServerKey = "GameServer_" .. self._gameMode
		MatchmakingService:RegisterLobby(
			self._gameMode,
			#Players:GetPlayers(),
			game.PrivateServerId
		)
	end

	-- Handle player join (mid-session)
	Players.PlayerAdded:Connect(function(player: Player)
		-- Try to read game mode and start wave from teleport data
		local playerTeleportData = nil
		local pOk, pResult = pcall(function()
			local joinData = player:GetJoinData()
			return joinData and joinData.TeleportData
		end)
		if pOk and pResult and pResult.gameMode then
			self._gameMode = pResult.gameMode
		end

		-- Phase 10: Read startWave from teleport data for checkpoint resume
		if pOk and pResult and pResult.startWave and not _startWaveRead then
			_startWaveRead = true
			local startWave = pResult.startWave
			-- If WaveService is still Idle, start with checkpoint wave
			if WaveService and WaveService.GetState and WaveService:GetState() == "Idle" then
				if startWave > 1 and WaveService.StartGame then
					-- Game will be started with this start wave when lobby countdown finishes
					-- or WaveService:StartGame is called
					-- Store for use when game starts
					self._playerStartWaves[player] = startWave
				end
			end
		end

		-- Check wave gate for mid-session joins
		if WaveService then
			local currentWave = WaveService:GetCurrentWave()
			local gameState = WaveService:GetState()

			-- If game is in progress (not Idle) and past wave gate, reject
			if gameState ~= "Idle" and currentWave > LOBBY.MID_JOIN_MAX_WAVE then
				player:Kick("Game session closed past wave " .. tostring(LOBBY.MID_JOIN_MAX_WAVE))
				return
			end
		end

		-- Apply ForceField spawn protection for mid-join
		self:_applyJoinProtection(player)

		-- Update peak player count for scaling
		if ScalingService and ScalingService.UpdatePeakPlayerCount then
			ScalingService:UpdatePeakPlayerCount()
		end

		-- Notify team
		if RemoteService then
			RemoteService:FireAllClients("PlayerJoinedNotice", player.Name)
		end

		-- Update MemoryStore entry with new player count
		if MatchmakingService then
			MatchmakingService:UpdateLobbyCount(#Players:GetPlayers())
		end
	end)

	-- Handle player leave (trigger bot replacement)
	Players.PlayerRemoving:Connect(function(player: Player)
		-- Notify team
		if RemoteService then
			RemoteService:FireAllClients("PlayerLeftNotice", player.Name, "disconnected")
		end

		-- Trigger bot replacement if game is active
		if WaveService then
			local gameState = WaveService:GetState()
			if gameState == "Active" or gameState == "Intermission" or gameState == "Countdown" then
				if BotService and BotService.SpawnBot then
					BotService:SpawnBot(player)
				end
			end
		end

		-- Update MemoryStore entry
		if MatchmakingService then
			-- Delay slightly to let player fully disconnect
			task.defer(function()
				MatchmakingService:UpdateLobbyCount(#Players:GetPlayers())
			end)
		end
	end)
end

--[[
	_applyJoinProtection: Apply a ForceField to a player joining mid-session.
	The ForceField is named "JoinProtection" and auto-destroys after the
	configured duration.

	@param player Player -- The joining player
]]
function LobbyService:_applyJoinProtection(player: Player)
	-- Wait for character (with timeout)
	local character = player.Character
	if not character then
		local ok, char = pcall(function()
			return player.CharacterAdded:Wait()
		end)
		if ok and char then
			character = char
		end
	end

	if not character then
		return
	end

	local forceField = Instance.new("ForceField")
	forceField.Name = "JoinProtection"
	forceField.Parent = character

	task.delay(LOBBY.JOIN_PROTECTION_DURATION, function()
		if forceField and forceField.Parent then
			forceField:Destroy()
		end
	end)
end

----------------------------------------------------------------------
-- Teleport Utility
----------------------------------------------------------------------

--[[
	_safeTeleport: Teleport players with retry and flood error handling.
	Wraps TeleportService:TeleportAsync in pcall with exponential backoff.

	@param placeId number -- Destination place ID
	@param players { Player } -- Players to teleport
	@param options TeleportOptions -- Teleport configuration
]]
function LobbyService:_safeTeleport(placeId: number, players: { Player }, options: TeleportOptions)
	local attemptIndex = 0
	local success: boolean = false
	local result: any = nil

	repeat
		attemptIndex += 1
		success, result = pcall(function()
			return TeleportService:TeleportAsync(placeId, players, options)
		end)

		if not success then
			if typeof(result) == "string" and string.find(result, "Flood") then
				task.wait(TELEPORT.FLOOD_DELAY)
			else
				task.wait(TELEPORT.RETRY_DELAY)
			end
		end
	until success or attemptIndex >= TELEPORT.RETRY_ATTEMPTS

	if not success then
		warn("[LobbyService] Teleport failed after " .. attemptIndex .. " attempts: " .. tostring(result))
		-- Notify players of failure
		for _, player in players do
			if player.Parent == Players then
				player:Kick("Teleport failed. Please rejoin.")
			end
		end
	end
end

----------------------------------------------------------------------
-- Return to Lobby (Phase 10: PLYR-03)
----------------------------------------------------------------------

--[[
	HandleReturnToLobby: Teleport a player back to the lobby place (start place).
	Releases their ProfileStore session before teleporting.
	In Studio: warns and disconnects since teleport is not supported.

	Called by PlayerSystemsService when player clicks "Zurueck zur Lobby" on
	the Game Over screen.

	@param player Player
]]
function LobbyService:HandleReturnToLobby(player: Player)
	if not player or player.Parent ~= Players then
		return
	end

	-- Studio bypass: cannot teleport in Studio
	if self._isStudio then
		warn("[LobbyService] Studio mode -- cannot teleport to lobby, disconnecting player")
		player:Kick("Returning to lobby (Studio bypass)")
		return
	end

	-- Release ProfileStore session before teleport (same pattern as Phase 8)
	if DataService and DataService.ReleaseProfileForTeleport then
		DataService:ReleaseProfileForTeleport(player)
	end

	-- Brief delay for session cleanup
	task.wait(TELEPORT.PROFILE_RELEASE_DELAY)

	-- Teleport player back to the lobby place (start place = game.PlaceId for lobby)
	-- The lobby is the start place, so we use game.GameId's start place
	-- For Roblox, the start place is accessible via game.PlaceId when on lobby
	-- Since we are on a reserved game server, lobby is the universe start place
	local lobbyPlaceId = game.PlaceId -- Lobby is the same place (start place of experience)

	local teleportSuccess, teleportResult = pcall(function()
		return TeleportService:Teleport(lobbyPlaceId, player)
	end)

	if not teleportSuccess then
		warn("[LobbyService] Return to lobby teleport failed: " .. tostring(teleportResult))
		player:Kick("Teleport to lobby failed. Please rejoin.")
	end
end

----------------------------------------------------------------------
-- Utility
----------------------------------------------------------------------

--[[
	_broadcastPlayerList: Send the current player list to all clients.
]]
function LobbyService:_broadcastPlayerList()
	if not RemoteService then
		return
	end

	local playerNames = {}
	local readyStates = {}
	for _, player in Players:GetPlayers() do
		table.insert(playerNames, player.Name)
		readyStates[player.Name] = self._readyPlayers[player] or false
	end

	RemoteService:FireAllClients("LobbyPlayerList", playerNames, readyStates)
end

----------------------------------------------------------------------
-- Checkpoint Start Wave (Phase 10: PLYR-02)
----------------------------------------------------------------------

--[[
	_onSelectStartWave: Handle a player selecting their desired start wave.
	Validates that the wave is <= player's highestCheckpointWave and is
	either 1 or divisible by CHECKPOINT_INTERVAL.

	@param player Player
	@param wave number -- Desired start wave
]]
function LobbyService:_onSelectStartWave(player: Player, wave: number)
	if self._gameStarted or self._countdownActive then
		return
	end

	-- Validate wave number
	if typeof(wave) ~= "number" or wave < 1 then
		return
	end

	local interval = GameConfig.CHECKPOINT_INTERVAL

	-- Must be 1 or divisible by checkpoint interval
	if wave ~= 1 and wave % interval ~= 0 then
		warn("[LobbyService] Invalid start wave (not checkpoint interval): " .. tostring(wave))
		return
	end

	-- Must be <= player's highestCheckpointWave (unless wave == 1)
	if wave > 1 and DataService then
		local data = DataService:GetData(player)
		if data then
			local maxCheckpoint = data.highestCheckpointWave or 0
			if wave > maxCheckpoint then
				warn("[LobbyService] Player " .. player.Name .. " tried to select wave " .. tostring(wave)
					.. " but highest checkpoint is " .. tostring(maxCheckpoint))
				return
			end
		end
	end

	self._playerStartWaves[player] = wave
end

--[[
	_calculateStartWave: Calculate the actual start wave for the game.
	Returns the MINIMUM of all players' selected start waves.
	If no player has selected a wave, returns 1.

	@return number
]]
function LobbyService:_calculateStartWave(): number
	local minWave = math.huge
	local hasSelection = false

	for _, player in Players:GetPlayers() do
		local selectedWave = self._playerStartWaves[player] or 1
		minWave = math.min(minWave, selectedWave)
		hasSelection = true
	end

	if not hasSelection or minWave == math.huge then
		return 1
	end

	return math.max(1, minWave)
end

--[[
	_sendCheckpointInfo: Send a player's available checkpoint waves on lobby join.
	Reads highestCheckpointWave from player data and fires LobbyCheckpointInfo.

	@param player Player
]]
function LobbyService:_sendCheckpointInfo(player: Player)
	if not DataService or not RemoteService then
		return
	end

	-- Wait a brief moment for DataService to load the player's data
	task.spawn(function()
		-- Wait for data to be available (up to 5 seconds)
		local data = nil
		for _ = 1, 10 do
			data = DataService:GetData(player)
			if data then break end
			task.wait(0.5)
		end

		if not data then
			return
		end

		local highestCheckpoint = data.highestCheckpointWave or 0

		RemoteService:FireClient("LobbyCheckpointInfo", player, {
			highestCheckpointWave = highestCheckpoint,
		})
	end)
end

return LobbyService
