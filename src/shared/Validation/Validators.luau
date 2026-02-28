--!strict
--[[
	Validators.luau
	Reusable validation schemas using the t library.
	Used by RemoteDefinitions and future services for runtime type checking.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local t = require(ReplicatedStorage.Packages.t)

local Validators = {}

-- Number validators
Validators.isPositiveInteger = t.intersection(t.integer, t.numberMin(0))
Validators.isPositiveNumber = t.numberMin(0)

-- Weapon ID validator (all 7 weapons -- updated Phase 4)
Validators.isWeaponId = t.union(
	t.literal("LaserPistol"),
	t.literal("PlasmaRifle"),
	t.literal("GatlingLaser"),
	t.literal("RocketLauncher"),
	t.literal("Railgun"),
	t.literal("EMPBlaster"),
	t.literal("FrostRay")
)

-- Loadout slot validator (1-3)
Validators.isLoadoutSlot = t.numberConstrained(1, 3)

-- Upgrade stat name validator (damage, fireRate, range)
Validators.isUpgradeStatName = t.union(
	t.literal("damage"),
	t.literal("fireRate"),
	t.literal("range")
)

-- Currency type validator
Validators.isCurrencyType = t.union(t.literal("dollars"), t.literal("stars"), t.literal("xp"))

-- Spatial validators
Validators.isVector3 = t.Vector3
Validators.isCFrame = t.CFrame

-- Upgrade tier validator (0-3)
Validators.isUpgradeTier = t.intersection(t.integer, t.numberConstrained(0, 3))

-- Settings validators
Validators.isGraphicsQuality = t.intersection(t.integer, t.numberConstrained(1, 10))
Validators.isAudioVolume = t.intersection(t.integer, t.numberConstrained(0, 100))
Validators.isControlSensitivity = t.intersection(t.integer, t.numberConstrained(1, 10))

-- String validators
Validators.isNonEmptyString = t.intersection(t.string, function(value)
	if #value == 0 then
		return false, "string must not be empty"
	end
	return true
end)

-- Phase 9: Monetization validators
Validators.isProductType = t.union(t.literal("dollars"), t.literal("stars"))
Validators.isPassType = t.union(t.literal("vip"), t.literal("2x_currency"))

-- Phase 10: Player Systems validators

-- Leaderboard category validator (matches GameConfig.LEADERBOARD.CATEGORIES)
Validators.isLeaderboardCategory = t.union(
	t.literal("HighestWave"),
	t.literal("TotalKills"),
	t.literal("BestRoundScore")
)

-- Settings key validator (matches PlayerTemplate.settings fields)
Validators.isSettingsKey = t.union(
	t.literal("graphicsQuality"),
	t.literal("audioVolume"),
	t.literal("musicVolume"),
	t.literal("sfxVolume"),
	t.literal("controlSensitivity")
)

-- Settings value validator (broad range; service validates per-key)
Validators.isSettingsValue = t.numberConstrained(0, 100)

-- Promo code validator (basic type check; actual validation is server-side)
Validators.isPromoCode = t.string

-- Start wave validator (1 or multiples of CHECKPOINT_INTERVAL; service validates per-player)
Validators.isStartWave = t.intersection(t.integer, t.numberMin(1))

return Validators
