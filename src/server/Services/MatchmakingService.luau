--!strict
--[[
	MatchmakingService.luau
	Cross-server lobby discovery and merge orchestration for Galactic Defenders.

	Uses MemoryStoreSortedMap (one per game mode) to register lobbies,
	discover half-full lobbies for merging, and refresh entries to prevent
	stale data. All MemoryStoreService calls are pcall-wrapped.

	Studio bypass: MemoryStoreService does not work in Studio. All calls
	are skipped with a warning when RunService:IsStudio() is true.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: MULT-07 (MemoryStoreService matchmaking)
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local MatchmakingService = {}

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------

local MATCHMAKING = GameConfig.MULTIPLAYER.MATCHMAKING
local LOBBY = GameConfig.MULTIPLAYER.LOBBY

----------------------------------------------------------------------
-- Internal State
----------------------------------------------------------------------

-- MemoryStoreSortedMap references per game mode (lazy-initialized)
MatchmakingService._lobbyMaps = {} :: { [string]: any }

-- Current lobby metadata
MatchmakingService._lobbyId = "" :: string
MatchmakingService._isLobbyServer = false :: boolean
MatchmakingService._gameMode = "Normal" :: string
MatchmakingService._accessCode = nil :: string?

-- Polling state
MatchmakingService._isPolling = false :: boolean
MatchmakingService._pollThread = nil :: thread?

-- Refresh loop state
MatchmakingService._refreshThread = nil :: thread?

-- Studio bypass flag
MatchmakingService._isStudio = false :: boolean

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Get MemoryStoreService references and set up lobby maps.
	Creates three SortedMaps: Matchmaking_Normal, Matchmaking_Hard, Matchmaking_Endlos.
]]
function MatchmakingService:OnInit()
	self._lobbyId = game.JobId
	self._isLobbyServer = false
	self._gameMode = "Normal"
	self._accessCode = nil
	self._isPolling = false
	self._isStudio = RunService:IsStudio()

	if self._isStudio then
		warn("[MatchmakingService] Studio mode -- MemoryStore disabled")
		return
	end

	-- Get MemoryStoreService and create sorted maps per game mode
	local ok, MSS = pcall(function()
		return game:GetService("MemoryStoreService")
	end)

	if ok and MSS then
		for _, mode in GameConfig.MULTIPLAYER.MODES do
			-- Modes table is keyed by mode name, iterate keys
		end
		-- Create maps for each known mode
		self._lobbyMaps["Normal"] = MSS:GetSortedMap("Matchmaking_Normal")
		self._lobbyMaps["Hard"] = MSS:GetSortedMap("Matchmaking_Hard")
		self._lobbyMaps["Endlos"] = MSS:GetSortedMap("Matchmaking_Endlos")
	else
		warn("[MatchmakingService] Failed to get MemoryStoreService")
	end
end

--[[
	OnStart: No async startup needed. MatchmakingService is activated by
	LobbyService when needed.
]]
function MatchmakingService:OnStart()
	-- Intentionally empty -- activated by LobbyService
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

--[[
	RegisterLobby: Register this server as an active lobby in MemoryStore.
	Stores lobby metadata (player count, max players, access code, server ID)
	with an expiration to prevent stale entries.

	@param mode string -- Game mode ("Normal", "Hard", "Endlos")
	@param playerCount number -- Current player count in this lobby
	@param accessCode string? -- Reserved server access code (nil for lobby servers)
]]
function MatchmakingService:RegisterLobby(mode: string, playerCount: number, accessCode: string?)
	if self._isStudio then
		return
	end

	local map = self._lobbyMaps[mode]
	if not map then
		warn("[MatchmakingService] No map for mode: " .. tostring(mode))
		return
	end

	local success, err = pcall(function()
		map:SetAsync(game.JobId, {
			playerCount = playerCount,
			maxPlayers = LOBBY.MAX_PLAYERS,
			accessCode = accessCode,
			createdAt = os.time(),
			serverId = game.JobId,
		}, MATCHMAKING.ENTRY_EXPIRATION)
	end)

	if success then
		self._accessCode = accessCode
		self._gameMode = mode
		self._isLobbyServer = true
		self:_startRefreshLoop()
	else
		warn("[MatchmakingService] Failed to register lobby: " .. tostring(err))
	end
end

--[[
	UpdateLobbyCount: Update the player count for this server's lobby entry.
	Also refreshes the expiration.

	@param playerCount number -- Updated player count
]]
function MatchmakingService:UpdateLobbyCount(playerCount: number)
	if self._isStudio or not self._isLobbyServer then
		return
	end

	local map = self._lobbyMaps[self._gameMode]
	if not map then
		return
	end

	local success, err = pcall(function()
		map:SetAsync(game.JobId, {
			playerCount = playerCount,
			maxPlayers = LOBBY.MAX_PLAYERS,
			accessCode = self._accessCode,
			createdAt = os.time(),
			serverId = game.JobId,
		}, MATCHMAKING.ENTRY_EXPIRATION)
	end)

	if not success then
		warn("[MatchmakingService] Failed to update lobby count: " .. tostring(err))
	end
end

--[[
	UnregisterLobby: Remove this server's lobby entry from MemoryStore.
	Called before teleport or when lobby closes.
]]
function MatchmakingService:UnregisterLobby()
	if self._isStudio or not self._isLobbyServer then
		return
	end

	self:_stopRefreshLoop()
	self:StopMergePolling()

	local map = self._lobbyMaps[self._gameMode]
	if not map then
		return
	end

	local success, err = pcall(function()
		map:RemoveAsync(game.JobId)
	end)

	if not success then
		warn("[MatchmakingService] Failed to unregister lobby: " .. tostring(err))
	end

	self._isLobbyServer = false
end

--[[
	FindMergeCandidate: Search MemoryStore for a lobby with enough room
	to merge the current lobby's players into.

	@param mode string -- Game mode to search
	@param neededSlots number -- How many slots are needed
	@return (string?, string?) -- (accessCode, serverId) or (nil, nil)
]]
function MatchmakingService:FindMergeCandidate(mode: string, neededSlots: number): (string?, string?)
	if self._isStudio then
		return nil, nil
	end

	local map = self._lobbyMaps[mode]
	if not map then
		return nil, nil
	end

	local success, items = pcall(function()
		return map:GetRangeAsync(Enum.SortDirection.Descending, 20)
	end)

	if not success or not items then
		return nil, nil
	end

	for _, item in items do
		local data = item.value
		-- Skip our own server
		if data.serverId == game.JobId then
			continue
		end
		-- Check if lobby has enough room
		if data.playerCount + neededSlots <= data.maxPlayers then
			return data.accessCode, data.serverId
		end
	end

	return nil, nil
end

--[[
	StartMergePolling: Start a background polling loop that periodically
	checks for merge candidates. When a merge candidate is found, calls
	the onMergeFound callback and stops polling.

	@param mode string -- Game mode to search
	@param onMergeFound (accessCode: string, serverId: string) -> () -- Callback on match
]]
function MatchmakingService:StartMergePolling(mode: string, onMergeFound: (string, string) -> ())
	if self._isStudio then
		return
	end

	self:StopMergePolling()
	self._isPolling = true

	self._pollThread = task.spawn(function()
		while self._isPolling do
			task.wait(MATCHMAKING.POLL_INTERVAL)

			if not self._isPolling then
				break
			end

			local Players = game:GetService("Players")
			local neededSlots = #Players:GetPlayers()
			local accessCode, serverId = self:FindMergeCandidate(mode, neededSlots)

			if accessCode and serverId then
				self._isPolling = false
				onMergeFound(accessCode, serverId)
				return
			end
		end
	end)
end

--[[
	StopMergePolling: Stop the background merge polling loop.
]]
function MatchmakingService:StopMergePolling()
	self._isPolling = false
	if self._pollThread then
		task.cancel(self._pollThread)
		self._pollThread = nil
	end
end

----------------------------------------------------------------------
-- Internal
----------------------------------------------------------------------

--[[
	_startRefreshLoop: Start a background loop that refreshes the lobby
	entry in MemoryStore to prevent stale expiration.
]]
function MatchmakingService:_startRefreshLoop()
	self:_stopRefreshLoop()

	self._refreshThread = task.spawn(function()
		while self._isLobbyServer do
			task.wait(MATCHMAKING.REFRESH_INTERVAL)

			if not self._isLobbyServer then
				break
			end

			local Players = game:GetService("Players")
			self:UpdateLobbyCount(#Players:GetPlayers())
		end
	end)
end

--[[
	_stopRefreshLoop: Stop the background refresh loop.
]]
function MatchmakingService:_stopRefreshLoop()
	if self._refreshThread then
		task.cancel(self._refreshThread)
		self._refreshThread = nil
	end
end

return MatchmakingService
