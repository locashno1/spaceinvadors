--!strict
--[[
	RemoteDefinitions.luau
	Central registry of all remote events with their validation schemas.
	Every remote in the game is defined here with its type, direction,
	validation function, and optional cooldown override.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local t = require(ReplicatedStorage.Packages.t)
local Validators = require(ReplicatedStorage.Shared.Validation.Validators)

export type RemoteDefinition = {
	name: string,
	type: "Event" | "Function" | "UnreliableEvent",
	direction: "ClientToServer" | "ServerToClient" | "Bidirectional",
	validate: ((...any) -> (boolean, string?))?,
	cooldown: number?,
}

local Remotes: { [string]: RemoteDefinition } = {}

----------------------------------------------------------------------
-- Phase 1: Infrastructure Remotes
----------------------------------------------------------------------

-- Server sends loaded player data to the client
Remotes.PlayerDataLoaded = {
	name = "PlayerDataLoaded",
	type = "Event",
	direction = "ServerToClient",
	validate = nil, -- server-originated, no client validation needed
	cooldown = nil,
}

-- Client requests its initial data from the server
Remotes.RequestData = {
	name = "RequestData",
	type = "Event",
	direction = "ClientToServer",
	validate = nil, -- no arguments
	cooldown = 1.0, -- prevent spam
}

----------------------------------------------------------------------
-- Phase 3: Combat Remotes
----------------------------------------------------------------------

Remotes.FireWeapon = {
	name = "FireWeapon",
	type = "Event",
	direction = "ClientToServer",
	validate = t.tuple(Validators.isVector3),
	cooldown = 0.05,
}

Remotes.PlayerDamaged = {
	name = "PlayerDamaged",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

Remotes.EnemyPositions = {
	name = "EnemyPositions",
	type = "UnreliableEvent",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

Remotes.EnemySpawned = {
	name = "EnemySpawned",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

Remotes.EnemyDied = {
	name = "EnemyDied",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

Remotes.WaveUpdate = {
	name = "WaveUpdate",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

Remotes.BaseHPUpdate = {
	name = "BaseHPUpdate",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

Remotes.GameStateUpdate = {
	name = "GameStateUpdate",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

Remotes.EnemySnapshot = {
	name = "EnemySnapshot",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

Remotes.EnemyHit = {
	name = "EnemyHit",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

Remotes.HunterProjectile = {
	name = "HunterProjectile",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

Remotes.LaserFired = {
	name = "LaserFired",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

Remotes.TurretFired = {
	name = "TurretFired",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

----------------------------------------------------------------------
-- Future Phase Placeholders (uncomment when implementing)
----------------------------------------------------------------------

-- Phase 4: Weapon Remotes
-- Remotes.PurchaseWeapon = {
-- 	name = "PurchaseWeapon",
-- 	type = "Function",
-- 	direction = "ClientToServer",
-- 	validate = t.tuple(Validators.isWeaponId),
-- 	cooldown = 0.5,
-- }

-- Remotes.UpgradeWeapon = {
-- 	name = "UpgradeWeapon",
-- 	type = "Function",
-- 	direction = "ClientToServer",
-- 	validate = t.tuple(Validators.isWeaponId, Validators.isNonEmptyString),
-- 	cooldown = 0.5,
-- }

-- Remotes.EquipWeapon = {
-- 	name = "EquipWeapon",
-- 	type = "Event",
-- 	direction = "ClientToServer",
-- 	validate = t.tuple(Validators.isWeaponId),
-- 	cooldown = 0.2,
-- }

-- Phase 5: HUD Remotes
-- Remotes.UpdateHUD = {
-- 	name = "UpdateHUD",
-- 	type = "Event",
-- 	direction = "ServerToClient",
-- 	validate = nil,
-- 	cooldown = nil,
-- }

-- Phase 7: Economy Remotes
-- Remotes.CurrencyUpdate = {
-- 	name = "CurrencyUpdate",
-- 	type = "Event",
-- 	direction = "ServerToClient",
-- 	validate = nil,
-- 	cooldown = nil,
-- }

-- Phase 10: Settings Remotes
-- Remotes.UpdateSettings = {
-- 	name = "UpdateSettings",
-- 	type = "Event",
-- 	direction = "ClientToServer",
-- 	validate = t.tuple(t.string, t.number), -- settingKey, value
-- 	cooldown = 0.5,
-- }

return Remotes
