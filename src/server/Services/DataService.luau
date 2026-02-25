--!strict
--[[
	DataService.luau
	The SOLE gateway to player data in Galactic Defenders.
	No other module directly accesses ProfileStore.

	Manages the full ProfileStore lifecycle:
	- Loads profiles on PlayerAdded with session locking
	- Reconciles new schema fields for existing players
	- Fires signals when data loads or releases
	- Releases profiles on PlayerRemoving
	- Explicitly ends all sessions on BindToClose (safety net)
	- Handles Studio race condition (players already in game)

	Requirements: INFRA-02 (bootstrap), INFRA-03 (persistence),
	INFRA-04 (BindToClose), INFRA-06 (server-authoritative)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local ProfileStore = require(ServerStorage.Packages.ProfileStore)
local Signal = require(ReplicatedStorage.Packages.Signal)
local Net = require(ReplicatedStorage.Packages.Net)
local PlayerTemplate = require(ReplicatedStorage.Shared.Data.PlayerTemplate)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- Types
type PlayerData = PlayerTemplate.PlayerData
type Profile = ProfileStore.Profile<PlayerData>

local DataService = {}

-- ProfileStore instance -- sole DataStore gateway
local PlayerProfileStore = ProfileStore.New(GameConfig.DATA_STORE_KEY, PlayerTemplate.DEFAULT_DATA)

-- Active profiles keyed by UserId
local Profiles: { [number]: Profile } = {}

-- Signals for other services to listen to
DataService.OnPlayerDataLoaded = Signal.new() -- fires (player: Player, data: PlayerData)
DataService.OnPlayerDataReleasing = Signal.new() -- fires (player: Player)

--[[
	OnInit: Wire up player lifecycle events.
	Runs synchronously during bootstrap Phase 1.
]]
function DataService:OnInit()
	-- Connect PlayerAdded to load profile
	Players.PlayerAdded:Connect(function(player: Player)
		self:_loadProfile(player)
	end)

	-- Connect PlayerRemoving to release profile
	Players.PlayerRemoving:Connect(function(player: Player)
		self:_releaseProfile(player)
	end)

	-- Safety net: explicitly end all sessions on server shutdown.
	-- ProfileStore handles BindToClose internally, but this ensures
	-- we clean up our Profiles table and fire signals properly.
	-- Supports parallel saves for up to 8 players (INFRA-04).
	game:BindToClose(function()
		for userId, profile in Profiles do
			if profile:IsActive() then
				profile:EndSession()
			end
		end
	end)

	-- Handle players already in game when script starts (Pitfall 4: Studio race condition).
	-- In Studio, players can connect before PlayerAdded is wired.
	for _, player in Players:GetPlayers() do
		task.spawn(function()
			self:_loadProfile(player)
		end)
	end
end

--[[
	_loadProfile: Load a player's profile with session locking.
	Reconciles schema, sets timestamps, fires signals, notifies client.
]]
function DataService:_loadProfile(player: Player)
	local profile = PlayerProfileStore:StartSessionAsync(
		"Player_" .. player.UserId,
		{
			Cancel = function()
				return player.Parent ~= Players
			end,
		}
	)

	-- Failed to load (player left during load or session conflict)
	if profile == nil then
		player:Kick("Failed to load data. Please rejoin.")
		return
	end

	-- Fill in any new fields from template updates (Pitfall 1)
	profile:Reconcile()

	-- GDPR compliance: associate UserId with profile
	profile:AddUserId(player.UserId)

	-- Handle session end (e.g., stolen by another server)
	profile.OnSessionEnd:Connect(function()
		Profiles[player.UserId] = nil
		self.OnPlayerDataReleasing:Fire(player)
		if player.Parent == Players then
			player:Kick("Session ended. Please rejoin.")
		end
	end)

	-- Verify player is still in game after async load
	if player.Parent ~= Players then
		profile:EndSession()
		return
	end

	-- Store active profile
	Profiles[player.UserId] = profile

	-- Update timestamps
	profile.Data.lastJoinTime = os.time()
	if profile.Data.firstJoinTime == 0 then
		profile.Data.firstJoinTime = os.time()
	end

	-- Notify other server services
	self.OnPlayerDataLoaded:Fire(player, profile.Data)

	-- Notify client that data is ready (loading screen advances)
	Net:RemoteEvent("PlayerDataLoaded"):FireClient(player)
end

--[[
	_releaseProfile: Release a player's profile on leave.
	Fires signal, ends session, removes from Profiles table.
]]
function DataService:_releaseProfile(player: Player)
	local profile = Profiles[player.UserId]
	if profile then
		self.OnPlayerDataReleasing:Fire(player)
		profile:EndSession()
		Profiles[player.UserId] = nil
	end
end

--[[
	GetData: Returns the player's data table if their profile is active.
	Other services use this to read player data.
]]
function DataService:GetData(player: Player): PlayerData?
	local profile = Profiles[player.UserId]
	if profile and profile:IsActive() then
		return profile.Data
	end
	return nil
end

--[[
	GetProfile: Returns the raw ProfileStore profile for advanced operations.
	Use sparingly -- prefer GetData/UpdateData for normal reads/writes.
]]
function DataService:GetProfile(player: Player): Profile?
	return Profiles[player.UserId]
end

--[[
	IsDataLoaded: Returns whether a player's profile is loaded and active.
]]
function DataService:IsDataLoaded(player: Player): boolean
	return Profiles[player.UserId] ~= nil
end

--[[
	UpdateData: Safe mutation of player data.
	Ensures all writes go through a known path.
	Calls the callback with the player's data table for modification.
]]
function DataService:UpdateData(player: Player, callback: (PlayerData) -> ())
	local data = self:GetData(player)
	if data then
		callback(data)
	end
end

--[[
	ReleaseProfileForTeleport: Release a player's ProfileStore session
	before teleporting them to another server. Unlike _releaseProfile,
	this does NOT kick the player (since they're about to be teleported).

	This ensures the destination server can load the profile without
	session lock conflicts (Pitfall 1 from Phase 8 research).

	@param player Player -- The player about to be teleported
]]
function DataService:ReleaseProfileForTeleport(player: Player)
	local profile = Profiles[player.UserId]
	if not profile then
		return -- Already released or never loaded; silently return
	end

	-- Fire releasing signal so other services can save state
	self.OnPlayerDataReleasing:Fire(player)

	-- End the ProfileStore session (releases the lock)
	if profile:IsActive() then
		profile:EndSession()
	end

	-- Remove from active profiles table
	Profiles[player.UserId] = nil
end

--[[
	OnStart: No async startup needed; all wiring done in OnInit.
]]
function DataService:OnStart()
	-- Intentionally empty
end

return DataService
