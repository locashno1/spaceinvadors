--!strict
--[[
	GameModeService.luau
	Game mode management for Galactic Defenders multiplayer.

	Manages three game modes (Normal, Hard, Endlos) with distinct rule modifiers:
	- Normal: standard 20-wave game
	- Hard: +50% HP/damage, shorter intermissions, random wave modifiers
	- Endlos: infinite waves, milestone bonus rewards every 10 waves

	Handles wave modifier rolling for Hard mode and Endlos milestone reward
	distribution. Integrates with RemoteService for client notifications.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: MULT-01 (game modes), MULT-04 (difficulty modifiers)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- Forward-declare service references (resolved in OnStart via require)
local RemoteService: any = nil
local EconomyService: any = nil

local GameModeService = {}

-- Internal state
GameModeService._currentMode = "Normal" :: string
GameModeService._currentWaveModifier = nil :: { name: string, effect: string }?

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

--[[
	SetGameMode: Set the active game mode.
	Validates that mode is one of Normal/Hard/Endlos.

	@param mode string -- "Normal", "Hard", or "Endlos"
]]
function GameModeService:SetGameMode(mode: string)
	local modes = GameConfig.MULTIPLAYER.MODES
	if not modes[mode] then
		warn("[GameModeService] Invalid game mode: " .. tostring(mode) .. " -- defaulting to Normal")
		mode = "Normal"
	end

	self._currentMode = mode
end

--[[
	GetGameMode: Returns the current game mode string.

	@return string -- "Normal", "Hard", or "Endlos"
]]
function GameModeService:GetGameMode(): string
	return self._currentMode
end

--[[
	GetModifiers: Returns the modifier table for the current game mode.

	@return table -- { hpMultiplier, damageMultiplier, intermissionMultiplier, maxWaves, waveModifiers }
]]
function GameModeService:GetModifiers(): {
	hpMultiplier: number,
	damageMultiplier: number,
	intermissionMultiplier: number,
	maxWaves: number,
	waveModifiers: boolean,
}
	local modes = GameConfig.MULTIPLAYER.MODES
	return modes[self._currentMode] or modes.Normal
end

--[[
	GetHPMultiplier: Shortcut for mode HP multiplier.

	@return number
]]
function GameModeService:GetHPMultiplier(): number
	return self:GetModifiers().hpMultiplier
end

--[[
	GetDamageMultiplier: Shortcut for mode damage multiplier.

	@return number
]]
function GameModeService:GetDamageMultiplier(): number
	return self:GetModifiers().damageMultiplier
end

--[[
	GetIntermissionMultiplier: Shortcut for mode intermission multiplier.

	@return number
]]
function GameModeService:GetIntermissionMultiplier(): number
	return self:GetModifiers().intermissionMultiplier
end

--[[
	GetMaxWaves: Returns max waves for current mode.

	@return number -- 20 for Normal/Hard, math.huge for Endlos
]]
function GameModeService:GetMaxWaves(): number
	return self:GetModifiers().maxWaves
end

--[[
	IsEndless: Returns whether the current mode is Endlos (infinite waves).

	@return boolean
]]
function GameModeService:IsEndless(): boolean
	return self._currentMode == "Endlos"
end

--[[
	HasWaveModifiers: Returns whether the current mode rolls wave modifiers.

	@return boolean
]]
function GameModeService:HasWaveModifiers(): boolean
	return self:GetModifiers().waveModifiers
end

--[[
	RollWaveModifier: If mode has wave modifiers, pick a random one from
	WAVE_MODIFIERS table and fire WaveModifierActive to all clients.

	@return table? -- { name, effect } or nil if mode has no modifiers
]]
function GameModeService:RollWaveModifier(): { name: string, effect: string }?
	if not self:HasWaveModifiers() then
		self._currentWaveModifier = nil
		return nil
	end

	local modifiers = GameConfig.MULTIPLAYER.WAVE_MODIFIERS
	if #modifiers == 0 then
		self._currentWaveModifier = nil
		return nil
	end

	local modifier = modifiers[math.random(1, #modifiers)]
	self._currentWaveModifier = modifier

	-- Notify all clients of active modifier
	if RemoteService then
		RemoteService:FireAllClients("WaveModifierActive", modifier.name, modifier.effect)
	end

	return modifier
end

--[[
	GetActiveWaveModifier: Returns the currently active wave modifier, or nil.

	@return table? -- { name, effect } or nil
]]
function GameModeService:GetActiveWaveModifier(): { name: string, effect: string }?
	return self._currentWaveModifier
end

--[[
	ClearWaveModifier: Clears the active wave modifier.
	Called at intermission enter.
]]
function GameModeService:ClearWaveModifier()
	self._currentWaveModifier = nil
end

--[[
	AwardEndlosMilestone: If Endlos mode and wave is a milestone, calculate
	bonus rewards and award to all alive players via EconomyService.

	@param waveNumber number -- current wave number
]]
function GameModeService:AwardEndlosMilestone(waveNumber: number)
	if not self:IsEndless() then
		return
	end

	local endlosConfig = GameConfig.MULTIPLAYER.ENDLOS
	local interval = endlosConfig.MILESTONE_INTERVAL

	if waveNumber % interval ~= 0 then
		return
	end

	-- Calculate milestone index (1st milestone at wave 10, 2nd at 20, etc.)
	local milestoneIndex = waveNumber / interval

	-- Calculate bonus rewards (increments per milestone)
	local bonusDollars = endlosConfig.BASE_BONUS_DOLLARS + (milestoneIndex - 1) * endlosConfig.DOLLARS_PER_MILESTONE
	local bonusStars = endlosConfig.BASE_BONUS_STARS + (milestoneIndex - 1) * endlosConfig.STARS_PER_MILESTONE

	-- Award to all alive players
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			-- Award via EconomyService (lazily resolved)
			if EconomyService then
				local okD, errD = pcall(function()
					EconomyService:AwardDollars(player, bonusDollars, "EndlosMilestone")
				end)
				if not okD then
					warn("[GameModeService] Failed to award milestone dollars: " .. tostring(errD))
				end

				local okS, errS = pcall(function()
					EconomyService:AwardStars(player, bonusStars, "EndlosMilestone")
				end)
				if not okS then
					warn("[GameModeService] Failed to award milestone stars: " .. tostring(errS))
				end
			end
		end
	end

	-- Fire EndlosMilestone remote to all clients
	if RemoteService then
		RemoteService:FireAllClients("EndlosMilestone", waveNumber, bonusDollars, bonusStars)
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization during bootstrap.
	No yielding allowed. Sets up internal state.
]]
function GameModeService:OnInit()
	self._currentMode = "Normal"
	self._currentWaveModifier = nil
end

--[[
	OnStart: Async startup after all services initialized.
	Resolves service references, registers SelectGameMode remote handler.
]]
function GameModeService:OnStart()
	local ServerServices = script.Parent
	local ok

	-- Resolve RemoteService
	ok, RemoteService = pcall(function()
		return require(ServerServices:FindFirstChild("RemoteService"))
	end)
	if not ok then
		warn("[GameModeService] RemoteService not found -- client notifications disabled")
		RemoteService = nil
	end

	-- Resolve EconomyService lazily
	ok, EconomyService = pcall(function()
		return require(ServerServices:FindFirstChild("EconomyService"))
	end)
	if not ok then
		EconomyService = nil
	end

	-- Register SelectGameMode handler
	if RemoteService and RemoteService.OnServerEvent then
		RemoteService:OnServerEvent("SelectGameMode", function(player: Player, mode: string)
			-- Validate mode string
			local modes = GameConfig.MULTIPLAYER.MODES
			if not modes[mode] then
				warn("[GameModeService] Player " .. player.Name .. " sent invalid mode: " .. tostring(mode))
				return
			end

			self:SetGameMode(mode)

			-- Broadcast selected mode to all clients
			if RemoteService then
				RemoteService:FireAllClients("GameModeSelected", mode)
			end
		end)
	end
end

return GameModeService
