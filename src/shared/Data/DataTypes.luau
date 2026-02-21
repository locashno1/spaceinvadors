--!strict
--[[
	DataTypes.luau
	Re-exports all types from PlayerTemplate for convenient importing.
	Other modules can import types here without depending on the full
	PlayerTemplate module and its DEFAULT_DATA table.
]]

local PlayerTemplate = require(script.Parent.PlayerTemplate)

-- Re-export PlayerTemplate types
export type WeaponEntry = PlayerTemplate.WeaponEntry
export type AchievementEntry = PlayerTemplate.AchievementEntry
export type PurchaseEntry = PlayerTemplate.PurchaseEntry
export type PlayerData = PlayerTemplate.PlayerData

-- Additional shared types not in PlayerTemplate
export type CurrencyType = "dollars" | "stars" | "xp"

-- Weapon IDs used across the game (all 7 weapons from the roadmap)
export type WeaponId =
	"LaserPistol"
	| "PlasmaRifle"
	| "IonShotgun"
	| "NeutronSniper"
	| "RocketLauncher"
	| "TeslaCannon"
	| "GravityGun"

-- Achievement IDs used in the achievements table
export type AchievementId =
	"FIRST_KILL"
	| "KILL_100"
	| "KILL_1000"
	| "WAVE_5"
	| "WAVE_10"
	| "WAVE_20"
	| "FIRST_BOSS"
	| "BUY_FIRST_WEAPON"
	| "MAX_UPGRADE"
	| "EARN_1000_DOLLARS"
	| "EARN_100_STARS"
	| "PLAY_10_GAMES"

return {}
