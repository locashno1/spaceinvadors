--!strict
--[[
	RemoteService.luau
	Centralized RemoteEvent validation middleware for Galactic Defenders.

	Creates all remote instances on init from RemoteDefinitions registry.
	Provides RegisterHandler for other services to add validated, rate-limited handlers.
	Enforces per-player rate limits and t-library type validation.
	Silently rejects bad data with server-side logging (no info to client).
	Cleans up cooldown tables on player leave to prevent memory leaks.

	Other services NEVER directly connect to RemoteEvents -- they go through
	RemoteService:RegisterHandler().

	Requirements: INFRA-05 (RemoteEvent validation), INFRA-06 (server-authoritative)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Packages.Net)
local RemoteDefinitions = require(ReplicatedStorage.Shared.Remotes.RemoteDefinitions)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local RemoteService = {}

-- Registered handler functions by remote name
local handlers: { [string]: (Player, ...any) -> ...any } = {}

-- Per-player, per-event cooldowns: [remoteName][userId] = lastFireTime (os.clock)
local cooldowns: { [string]: { [number]: number } } = {}

--[[
	OnInit: Create all remote instances from RemoteDefinitions.
	Wire up player cleanup for cooldown memory management.
]]
function RemoteService:OnInit()
	-- Create all remote instances upfront from the definitions registry
	for key, def in RemoteDefinitions do
		if type(def) == "table" and def.name then
			if def.type == "Event" then
				Net:RemoteEvent(def.name)
			elseif def.type == "Function" then
				-- Net may not support RemoteFunction directly; create manually if needed
				local success, result = pcall(function()
					return Net:RemoteFunction(def.name)
				end)
				if not success then
					-- Fallback: create RemoteFunction manually
					local rf = Instance.new("RemoteFunction")
					rf.Name = def.name
					rf.Parent = ReplicatedStorage
				end
			elseif def.type == "UnreliableEvent" then
				-- Net may not support UnreliableRemoteEvent; create manually as fallback
				local success, result = pcall(function()
					return (Net :: any):UnreliableRemoteEvent(def.name)
				end)
				if not success then
					local ure = Instance.new("UnreliableRemoteEvent")
					ure.Name = def.name
					ure.Parent = ReplicatedStorage
				end
			end

			-- Initialize cooldown table for this remote
			cooldowns[def.name] = {}
		end
	end

	-- Clean up cooldown entries on player leave (Pitfall 5: memory leak prevention)
	Players.PlayerRemoving:Connect(function(player: Player)
		self:CleanupPlayer(player.UserId)
	end)
end

--[[
	RegisterHandler: Register a validated, rate-limited handler for a remote.
	Other services call this to handle client-to-server remotes.

	The handler is wrapped with:
	1. Direction check (cannot register handler for server-to-client remotes)
	2. Rate limiting (per-player, per-event cooldown using os.clock)
	3. Type validation (t-library check via def.validate)
	4. Silent rejection with server-side warn logging

	@param remoteName string -- Name matching a RemoteDefinition
	@param handler function -- (player: Player, ...any) -> ...any
]]
function RemoteService:RegisterHandler(remoteName: string, handler: (Player, ...any) -> ...any)
	-- Find the matching definition
	local def = nil
	for _, d in RemoteDefinitions do
		if type(d) == "table" and d.name == remoteName then
			def = d
			break
		end
	end

	if not def then
		warn("[RemoteService] Unknown remote: " .. remoteName)
		return
	end

	-- Cannot register handler for server-to-client remotes
	if def.direction == "ServerToClient" then
		warn("[RemoteService] Cannot register handler for server-to-client remote: " .. remoteName)
		return
	end

	-- Store reference to handler
	handlers[remoteName] = handler

	-- Create wrapped handler with validation + rate limiting
	local wrappedHandler = function(player: Player, ...: any)
		-- Rate limit check
		local cd = def.cooldown or GameConfig.REMOTE_DEFAULT_COOLDOWN
		local now = os.clock()
		local playerCooldowns = cooldowns[remoteName]
		if playerCooldowns then
			local lastFire = playerCooldowns[player.UserId]
			if lastFire and (now - lastFire) < cd then
				return nil -- Silent reject: too fast (no warn -- too noisy)
			end
			playerCooldowns[player.UserId] = now
		end

		-- Type validation via t-library
		if def.validate then
			local ok, err = def.validate(...)
			if not ok then
				warn(`[RemoteService] Validation failed for {remoteName} from {player.Name}: {err}`)
				return nil -- Silent reject: bad data
			end
		end

		-- Delegate to actual handler
		return handler(player, ...)
	end

	-- Connect the wrapped handler to the appropriate remote type
	if def.type == "Event" or def.type == "UnreliableEvent" then
		Net:Connect(remoteName, wrappedHandler)
	elseif def.type == "Function" then
		-- For RemoteFunctions, use Net:Handle if available
		local success = pcall(function()
			Net:Handle(remoteName, wrappedHandler)
		end)
		if not success then
			-- Fallback: connect directly to the RemoteFunction instance
			local rf = ReplicatedStorage:FindFirstChild(remoteName)
			if rf and rf:IsA("RemoteFunction") then
				rf.OnServerInvoke = wrappedHandler
			else
				warn("[RemoteService] Could not connect handler for RemoteFunction: " .. remoteName)
			end
		end
	end
end

--[[
	CleanupPlayer: Remove all cooldown entries for a player.
	Called on PlayerRemoving to prevent memory leaks (Pitfall 5).

	@param userId number -- The UserId of the leaving player
]]
function RemoteService:CleanupPlayer(userId: number)
	for remoteName, playerCooldowns in cooldowns do
		playerCooldowns[userId] = nil
	end
end

--[[
	FireClient: Fire a server-to-client remote event to a specific player.
	Utility for other services to send data to clients.

	@param remoteName string -- Name matching a RemoteDefinition
	@param player Player -- Target player
	@param ... any -- Arguments to send
]]
function RemoteService:FireClient(remoteName: string, player: Player, ...: any)
	Net:RemoteEvent(remoteName):FireClient(player, ...)
end

--[[
	FireAllClients: Fire a server-to-client remote event to all players.
	Utility for broadcasting to all connected clients.

	@param remoteName string -- Name matching a RemoteDefinition
	@param ... any -- Arguments to send
]]
function RemoteService:FireAllClients(remoteName: string, ...: any)
	Net:RemoteEvent(remoteName):FireAllClients(...)
end

--[[
	OnStart: No async startup needed.
]]
function RemoteService:OnStart()
	-- Intentionally empty
end

return RemoteService
