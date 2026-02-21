--!strict
--[[
	LoadingController.luau
	Bridges server data confirmation with the branded loading screen.

	Flow:
	1. OnInit creates the ClientDataReady BindableEvent in ReplicatedStorage
	2. OnStart waits for the server's PlayerDataLoaded RemoteEvent
	3. Once received, fires ClientDataReady to signal the loading screen to fade out
	4. Safety timeout (35s) fires ClientDataReady even if the server never responds

	The loading screen (ReplicatedFirst) waits for ClientDataReady with its own
	30s timeout, so the player is never stuck on the loading screen indefinitely.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Net = require(ReplicatedStorage.Packages.Net)

local LoadingController = {}

local LocalPlayer = Players.LocalPlayer

function LoadingController:OnInit()
	-- Create the BindableEvent that the loading screen waits for
	local dataReadyEvent = Instance.new("BindableEvent")
	dataReadyEvent.Name = "ClientDataReady"
	dataReadyEvent.Parent = ReplicatedStorage

	self._dataReadyEvent = dataReadyEvent
	self._hasFired = false
end

function LoadingController:OnStart()
	-- Safety timeout: fire ClientDataReady after 35 seconds no matter what
	-- This ensures the loading screen never hangs if the server fails to respond.
	-- The loading screen has its own 30s timeout, but this is an extra safety net
	-- in case the BindableEvent was created after the loading screen's WaitForChild.
	task.delay(35, function()
		if not self._hasFired then
			warn("[LoadingController] Safety timeout reached (35s) -- firing ClientDataReady without server confirmation")
			self._hasFired = true
			self._dataReadyEvent:Fire()
		end
	end)

	-- Wait for the server to confirm player data is loaded
	-- The server fires PlayerDataLoaded after ProfileStore session starts successfully
	local playerDataLoaded = Net:RemoteEvent("PlayerDataLoaded")
	playerDataLoaded.OnClientEvent:Wait()

	-- Server confirmed data is loaded -- signal the loading screen
	if not self._hasFired then
		self._hasFired = true
		self._dataReadyEvent:Fire()
	end
end

return LoadingController
