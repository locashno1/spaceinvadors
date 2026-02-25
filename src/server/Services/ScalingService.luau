--!strict
--[[
	ScalingService.luau
	Player-count difficulty scaling for Galactic Defenders multiplayer.

	Tracks peak player count and provides multipliers for enemy count, HP,
	and damage that scale with the number of players. Difficulty never
	decreases when players leave (peak tracking per MULT-06).

	Solo players get reduced enemy counts (SOLO_ENEMY_MULTIPLIER) so the
	experience is challenging but doable.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: MULT-01 (co-op scaling), MULT-04 (player count scaling),
	              MULT-06 (difficulty never reduces)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local ScalingService = {}

-- Internal state
ScalingService._peakPlayerCount = 1 :: number

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

--[[
	GetEffectivePlayers: Returns the effective player count for scaling.
	Uses max of current players and peak to satisfy MULT-06 (difficulty never reduces).

	@return number -- effective player count (at least 1)
]]
function ScalingService:GetEffectivePlayers(): number
	local current = #Players:GetPlayers()
	return math.max(1, math.max(current, self._peakPlayerCount))
end

--[[
	UpdatePeakPlayerCount: Updates peak player count to current if higher.
	Called on PlayerAdded and from external services.
]]
function ScalingService:UpdatePeakPlayerCount()
	local current = #Players:GetPlayers()
	self._peakPlayerCount = math.max(self._peakPlayerCount, current)
end

--[[
	GetEnemyCountMultiplier: Returns enemy count multiplier based on effective players.
	Solo players (effective == 1) get SOLO_ENEMY_MULTIPLIER instead of 1.0.

	@return number -- multiplier (e.g. 0.7 for solo, 1.25 for 2 players)
]]
function ScalingService:GetEnemyCountMultiplier(): number
	local effective = self:GetEffectivePlayers()
	local scaling = GameConfig.MULTIPLAYER.SCALING

	if effective == 1 then
		return scaling.SOLO_ENEMY_MULTIPLIER
	end

	return 1 + (effective - 1) * scaling.ENEMY_COUNT_PER_PLAYER
end

--[[
	GetEnemyHPMultiplier: Returns enemy HP multiplier based on effective players.

	@return number -- multiplier (e.g. 1.0 for solo, 1.2 for 2 players)
]]
function ScalingService:GetEnemyHPMultiplier(): number
	local effective = self:GetEffectivePlayers()
	local scaling = GameConfig.MULTIPLAYER.SCALING

	return 1 + (effective - 1) * scaling.ENEMY_HP_PER_PLAYER
end

--[[
	GetEnemyDamageMultiplier: Returns enemy damage multiplier based on effective players.

	@return number -- multiplier (e.g. 1.0 for solo, 1.1 for 2 players)
]]
function ScalingService:GetEnemyDamageMultiplier(): number
	local effective = self:GetEffectivePlayers()
	local scaling = GameConfig.MULTIPLAYER.SCALING

	return 1 + (effective - 1) * scaling.ENEMY_DAMAGE_PER_PLAYER
end

--[[
	ResetPeakPlayerCount: Resets peak to current player count.
	Called on new game session start (NOT between waves).
]]
function ScalingService:ResetPeakPlayerCount()
	self._peakPlayerCount = math.max(1, #Players:GetPlayers())
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization during bootstrap.
	No yielding allowed. Sets up internal state.
]]
function ScalingService:OnInit()
	self._peakPlayerCount = 1
end

--[[
	OnStart: Async startup after all services initialized.
	Connects PlayerAdded/PlayerRemoving for peak tracking.
]]
function ScalingService:OnStart()
	-- Set initial peak to current player count
	self._peakPlayerCount = math.max(1, #Players:GetPlayers())

	-- Update peak when players join
	Players.PlayerAdded:Connect(function(_player: Player)
		self:UpdatePeakPlayerCount()
	end)

	-- Log player leaving (no action needed since we never reduce peak)
	Players.PlayerRemoving:Connect(function(player: Player)
		if GameConfig.DEBUG_MODE then
			warn("[ScalingService] Player leaving: " .. player.Name .. " | Peak: " .. self._peakPlayerCount .. " | Current: " .. #Players:GetPlayers())
		end
	end)
end

return ScalingService
