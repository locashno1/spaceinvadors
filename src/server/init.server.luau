--!strict
--[[
	init.server.luau
	Single server Script entry point for Galactic Defenders.
	Uses Loader to bootstrap all *Service modules with two-phase
	lifecycle: OnInit (synchronous setup) then OnStart (async startup).
]]

local Loader = require(game:GetService("ReplicatedStorage").Packages.Loader)

-- Load all server services matching the "Service$" naming convention
local services = Loader.LoadChildren(script.Services, Loader.MatchesName("Service$"))

-- Phase 1: Synchronous initialization (wire up events, create state)
for _, service in services do
	if service.OnInit then
		service:OnInit()
	end
end

-- Phase 2: Async startup via task.spawn (yielding operations)
Loader.SpawnAll(services, "OnStart")

print("[Server] All services initialized and started")
