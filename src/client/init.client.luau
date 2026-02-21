--!strict
--[[
	init.client.luau
	Single client LocalScript bootstrap for Galactic Defenders.
	Uses the Loader module to require all *Controller modules and call
	lifecycle methods (OnInit synchronously, OnStart asynchronously).

	Mapped to: StarterPlayerScripts.Client via default.project.json
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Loader = require(ReplicatedStorage.Packages.Loader)

-- Load all controller modules matching the "Controller$" naming convention
local controllers = Loader.LoadChildren(script.Controllers, Loader.MatchesName("Controller$"))

-- Phase 1: Synchronous initialization (wire up events, create state)
for _, controller in controllers do
	if controller.OnInit then
		controller:OnInit()
	end
end

-- Phase 2: Asynchronous startup (yielding operations like data loading)
Loader.SpawnAll(controllers, "OnStart")

print("[Client] All controllers initialized and started")
