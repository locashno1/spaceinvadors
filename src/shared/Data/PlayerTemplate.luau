--!strict
--[[
	PlayerTemplate.luau
	Forward-looking data schema for all 10 phases of Galactic Defenders.
	ProfileStore uses this as the template for new players and Reconcile() fills
	missing fields for existing players on schema updates.
]]

local PlayerTemplate = {}

-- Type definitions for structured data entries

export type WeaponEntry = {
	weaponId: string,
	upgradeTier: number, -- 0-3
	damageUpgrade: number, -- 0-3
	fireRateUpgrade: number, -- 0-3
	rangeUpgrade: number, -- 0-3
	skin: string?, -- nil = default skin
	attachments: { string },
}

export type AchievementEntry = {
	unlocked: boolean,
	progress: number, -- current progress toward goal
	unlockedAt: number?, -- os.time() when unlocked, nil if not
}

export type PurchaseEntry = {
	productId: string,
	timestamp: number, -- os.time()
	amount: number, -- Robux spent
}

export type PlayerData = {
	-- Currencies (Phase 1 schema, Phase 7 implementation)
	dollars: number,
	stars: number,
	xp: number, -- reserved for future leveling

	-- Weapons (Phase 1 schema, Phase 4 implementation)
	weapons: { WeaponEntry },
	equippedWeaponId: string?,
	loadout: { string? }, -- 3-slot weapon loadout (weaponId or nil per slot)

	-- Lifetime Stats (Phase 1 schema, tracked from Phase 3+)
	stats: {
		totalKills: number,
		highestWave: number,
		totalDollarsEarned: number,
		totalStarsEarned: number,
		gamesPlayed: number,
		bossesDefeated: number,
		totalDamageDealt: number,
		totalDeaths: number,
		totalPlayTime: number, -- seconds
	},

	-- Settings (Phase 1 schema, Phase 10 implementation)
	settings: {
		graphicsQuality: number, -- 1-10
		audioVolume: number, -- 0-100
		musicVolume: number, -- 0-100
		sfxVolume: number, -- 0-100
		controlSensitivity: number, -- 1-10
	},

	-- Achievements (Phase 1 schema, Phase 10 implementation)
	achievements: { [string]: AchievementEntry },

	-- Daily Rewards (Phase 1 schema, Phase 10 implementation)
	dailyRewardDay: number, -- 1-7 cycle
	lastClaimDate: string?, -- "YYYY-MM-DD" format

	-- Promo Codes (Phase 1 schema, Phase 10 implementation)
	redeemedCodes: { string },

	-- Wave Checkpoints (Phase 1 schema, Phase 10 implementation)
	highestCheckpointWave: number, -- 0, 10, 20, etc.

	-- Purchase Log (Phase 1 schema, Phase 9 implementation)
	purchaseLog: { PurchaseEntry },
	purchaseIdCache: { string }, -- for ProcessReceipt idempotency

	-- Timestamps
	firstJoinTime: number, -- os.time()
	lastJoinTime: number, -- os.time()

	-- Schema version for future migrations
	schemaVersion: number,
}

-- Default values for new players
PlayerTemplate.DEFAULT_DATA: PlayerData = {
	dollars = 0,
	stars = 0,
	xp = 0,

	weapons = {
		{
			weaponId = "LaserPistol",
			upgradeTier = 0,
			damageUpgrade = 0,
			fireRateUpgrade = 0,
			rangeUpgrade = 0,
			skin = nil,
			attachments = {},
		},
	},
	equippedWeaponId = "LaserPistol",
	loadout = {"LaserPistol", nil, nil},

	stats = {
		totalKills = 0,
		highestWave = 0,
		totalDollarsEarned = 0,
		totalStarsEarned = 0,
		gamesPlayed = 0,
		bossesDefeated = 0,
		totalDamageDealt = 0,
		totalDeaths = 0,
		totalPlayTime = 0,
	},

	settings = {
		graphicsQuality = 7,
		audioVolume = 80,
		musicVolume = 60,
		sfxVolume = 90,
		controlSensitivity = 5,
	},

	-- Pre-define all achievement IDs with default state
	achievements = {
		FIRST_KILL = { unlocked = false, progress = 0, unlockedAt = nil },
		KILL_100 = { unlocked = false, progress = 0, unlockedAt = nil },
		KILL_1000 = { unlocked = false, progress = 0, unlockedAt = nil },
		WAVE_5 = { unlocked = false, progress = 0, unlockedAt = nil },
		WAVE_10 = { unlocked = false, progress = 0, unlockedAt = nil },
		WAVE_20 = { unlocked = false, progress = 0, unlockedAt = nil },
		FIRST_BOSS = { unlocked = false, progress = 0, unlockedAt = nil },
		BUY_FIRST_WEAPON = { unlocked = false, progress = 0, unlockedAt = nil },
		MAX_UPGRADE = { unlocked = false, progress = 0, unlockedAt = nil },
		EARN_1000_DOLLARS = { unlocked = false, progress = 0, unlockedAt = nil },
		EARN_100_STARS = { unlocked = false, progress = 0, unlockedAt = nil },
		PLAY_10_GAMES = { unlocked = false, progress = 0, unlockedAt = nil },
	},

	dailyRewardDay = 0,
	lastClaimDate = nil,

	redeemedCodes = {},

	highestCheckpointWave = 0,

	purchaseLog = {},
	purchaseIdCache = {},

	firstJoinTime = 0, -- set on first load
	lastJoinTime = 0, -- updated each session

	schemaVersion = 1,
}

return PlayerTemplate
