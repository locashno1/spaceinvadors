--!strict
--[[
	LeaderboardService.luau
	Global leaderboard management for Galactic Defenders using OrderedDataStore.

	Manages 3 leaderboard categories:
	- HighestWave: Highest wave reached in any session
	- TotalKills: Lifetime total enemy kills
	- BestRoundScore: Highest single-round score (wave * POINTS_PER_WAVE + kills * POINTS_PER_KILL + bossKills * POINTS_PER_BOSS_KILL)

	Features:
	- Server-side cache refreshed every CACHE_INTERVAL seconds (60s default)
	- Cached reads for efficient client requests (no DataStore call per request)
	- Player name resolution with pcall and local name cache
	- All DataStore calls wrapped in pcall for error resilience

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: PLYR-08
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- Forward-declare service references (resolved in OnStart via pcall)
local RemoteService: any = nil
local DataService: any = nil

----------------------------------------------------------------------
-- Module
----------------------------------------------------------------------

local LeaderboardService = {}

----------------------------------------------------------------------
-- Internal State
----------------------------------------------------------------------

-- OrderedDataStore references (one per category)
local _stores: { [string]: OrderedDataStore } = {}

-- Cached leaderboard data keyed by category name
-- Each entry is an array of { userId: number, displayName: string, score: number }
local _cache: { [string]: { { userId: number, displayName: string, score: number } } } = {}

-- Player name cache to avoid repeated GetNameFromUserIdAsync calls
local _nameCache: { [number]: string } = {}

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization during bootstrap.
	Creates OrderedDataStore references. No yielding allowed.
]]
function LeaderboardService:OnInit()
	-- Create OrderedDataStore references for each category
	for _, category in GameConfig.LEADERBOARD.CATEGORIES do
		local okStore, store = pcall(function()
			return DataStoreService:GetOrderedDataStore("LB_" .. category)
		end)
		if okStore and store then
			_stores[category] = store
		else
			warn("[LeaderboardService] Failed to create OrderedDataStore for " .. category)
		end

		-- Initialize empty cache
		_cache[category] = {}
	end
end

--[[
	OnStart: Async startup after all services initialized.
	Resolves service references, registers remote handlers, starts refresh loop.
]]
function LeaderboardService:OnStart()
	-- Resolve service references via pcall
	local ServerServices = script.Parent
	local ok

	ok, RemoteService = pcall(function()
		return require(ServerServices:FindFirstChild("RemoteService"))
	end)
	if not ok then
		warn("[LeaderboardService] RemoteService not found -- client notifications disabled")
		RemoteService = nil
	end

	ok, DataService = pcall(function()
		return require(ServerServices:FindFirstChild("DataService"))
	end)
	if not ok then
		warn("[LeaderboardService] DataService not found -- score updates disabled")
		DataService = nil
	end

	-- Register RequestLeaderboard handler
	if RemoteService then
		RemoteService:RegisterHandler("RequestLeaderboard", function(player: Player, category: string)
			self:_handleRequestLeaderboard(player, category)
		end)
	end

	-- Initial refresh
	self:RefreshAll()

	-- Start periodic refresh loop
	task.spawn(function()
		while true do
			task.wait(GameConfig.LEADERBOARD.CACHE_INTERVAL)
			self:RefreshAll()
		end
	end)
end

----------------------------------------------------------------------
-- Cache Management
----------------------------------------------------------------------

--[[
	RefreshAll: Refresh cached leaderboard data for all categories.
	Calls GetSortedAsync on each OrderedDataStore and parses first page.
	All DataStore calls wrapped in pcall for resilience.
]]
function LeaderboardService:RefreshAll()
	for category, store in _stores do
		local okPages, pages = pcall(function()
			return store:GetSortedAsync(false, GameConfig.LEADERBOARD.TOP_COUNT)
		end)

		if not okPages or not pages then
			warn("[LeaderboardService] Failed to refresh " .. category)
			continue
		end

		local entries: { { userId: number, displayName: string, score: number } } = {}

		-- Parse first page of results
		local okPage, pageData = pcall(function()
			return pages:GetCurrentPage()
		end)

		if okPage and pageData then
			for _, entry in pageData do
				local userId = tonumber(entry.key) or 0
				local score = entry.value or 0

				-- Resolve player name (with cache)
				local displayName = self:_resolvePlayerName(userId)

				table.insert(entries, {
					userId = userId,
					displayName = displayName,
					score = score,
				})
			end
		end

		_cache[category] = entries
	end
end

--[[
	_resolvePlayerName: Get display name for a UserId, using cache.
	Falls back to "Player_" .. userId if lookup fails.

	@param userId number
	@return string
]]
function LeaderboardService:_resolvePlayerName(userId: number): string
	-- Check local cache
	if _nameCache[userId] then
		return _nameCache[userId]
	end

	-- Check if player is in game
	local player = Players:GetPlayerByUserId(userId)
	if player then
		_nameCache[userId] = player.DisplayName
		return player.DisplayName
	end

	-- Fetch from API with pcall
	local okName, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)

	if okName and name then
		_nameCache[userId] = name
		return name
	end

	-- Fallback
	local fallback = "Player_" .. tostring(userId)
	_nameCache[userId] = fallback
	return fallback
end

----------------------------------------------------------------------
-- Client Request Handler
----------------------------------------------------------------------

--[[
	_handleRequestLeaderboard: Returns cached leaderboard data to requesting client.

	@param player Player
	@param category string -- "HighestWave", "TotalKills", or "BestRoundScore"
]]
function LeaderboardService:_handleRequestLeaderboard(player: Player, category: string)
	local cached = _cache[category]
	if not cached then
		warn("[LeaderboardService] Unknown category: " .. tostring(category))
		return
	end

	if RemoteService then
		RemoteService:FireClient("LeaderboardData", player, {
			category = category,
			entries = cached,
		})
	end
end

----------------------------------------------------------------------
-- Score Updates
----------------------------------------------------------------------

--[[
	UpdatePlayerScores: Called on game over. Reads player stats and updates
	all 3 OrderedDataStore categories. Uses SetAsync for simplicity.

	@param player Player
	@param data PlayerData (pre-fetched)
]]
function LeaderboardService:UpdatePlayerScores(player: Player, data: any?)
	if not DataService then return end

	local playerData = data or DataService:GetData(player)
	if not playerData then return end

	local userId = tostring(player.UserId)

	-- HighestWave
	local highestWave = playerData.stats.highestWave or 0
	if highestWave > 0 then
		local store = _stores.HighestWave
		if store then
			pcall(function()
				store:SetAsync(userId, highestWave)
			end)
		end
	end

	-- TotalKills
	local totalKills = playerData.stats.totalKills or 0
	if totalKills > 0 then
		local store = _stores.TotalKills
		if store then
			pcall(function()
				store:SetAsync(userId, totalKills)
			end)
		end
	end

	-- BestRoundScore (calculated)
	local wavesReached = playerData.stats.highestWave or 0
	local kills = playerData.stats.totalKills or 0
	local bossKills = playerData.stats.bossesDefeated or 0
	local roundScore = self:CalculateRoundScore(wavesReached, kills, bossKills)

	if roundScore > 0 then
		local store = _stores.BestRoundScore
		if store then
			pcall(function()
				store:SetAsync(userId, roundScore)
			end)
		end
	end
end

----------------------------------------------------------------------
-- Highscore Calculation
----------------------------------------------------------------------

--[[
	CalculateRoundScore: Apply GameConfig.HIGHSCORE formula.

	@param wavesReached number
	@param kills number
	@param bossKills number
	@return number -- Calculated score
]]
function LeaderboardService:CalculateRoundScore(wavesReached: number, kills: number, bossKills: number): number
	local cfg = GameConfig.HIGHSCORE
	return (wavesReached * cfg.POINTS_PER_WAVE)
		+ (kills * cfg.POINTS_PER_KILL)
		+ (bossKills * cfg.POINTS_PER_BOSS_KILL)
end

return LeaderboardService
