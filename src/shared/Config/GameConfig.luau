--!strict
--[[
	GameConfig.luau
	Centralized game constants for Galactic Defenders.
	All balance values, thresholds, and configuration live here so designers
	can find and tweak everything in one place.
]]

local GameConfig = {}

-- Debug & Development
GameConfig.DEBUG_MODE = false -- Toggle for verbose logging in Studio

-- Data Persistence
GameConfig.DATA_STORE_KEY = "PlayerData_v1" -- ProfileStore store name
GameConfig.AUTO_SAVE_INTERVAL = 300 -- Seconds between auto-saves (matches ProfileStore default)

-- Server
GameConfig.MAX_PLAYERS = 8 -- Maximum players per server

-- Networking
GameConfig.REMOTE_DEFAULT_COOLDOWN = 0.1 -- 100ms minimum between remote fires
GameConfig.LOADING_TIMEOUT = 30 -- Seconds for WaitForChild in loading screen

-- Achievement thresholds (used by achievement tracking in Phase 10)
GameConfig.ACHIEVEMENT_THRESHOLDS = {
	KILL_100 = 100,
	KILL_1000 = 1000,
	WAVE_5 = 5,
	WAVE_10 = 10,
	WAVE_20 = 20,
	EARN_1000_DOLLARS = 1000,
	EARN_100_STARS = 100,
	PLAY_10_GAMES = 10,
}

-- Daily Rewards
GameConfig.DAILY_REWARD_CYCLE = 7 -- Days in the reward cycle

-- Wave Checkpoints
GameConfig.CHECKPOINT_INTERVAL = 10 -- Checkpoint every N waves (10, 20, 30...)

----------------------------------------------------------------------
-- Phase 2: Environment
----------------------------------------------------------------------

GameConfig.STATION = {
	LENGTH = 280, -- Studs (Z-axis, front-to-back)
	WIDTH = 160, -- Studs (X-axis, side-to-side)
	FLOOR_THICKNESS = 4, -- Studs
	WALL_HEIGHT = 20, -- Studs
	WALL_THICKNESS = 3, -- Studs
}

GameConfig.COLORS = {
	-- Main surfaces (dark, clean)
	FLOOR = Color3.fromRGB(30, 30, 40),
	WALL = Color3.fromRGB(35, 30, 45),
	HULL = Color3.fromRGB(25, 20, 35),
	-- Neon accents (synthwave palette)
	CYAN = Color3.fromRGB(0, 220, 255),
	MAGENTA = Color3.fromRGB(255, 0, 180),
	PURPLE = Color3.fromRGB(160, 50, 255),
	-- Decorative
	PLATFORM = Color3.fromRGB(40, 35, 55),
	COVER = Color3.fromRGB(45, 40, 55),
}

GameConfig.NEON_STRIP = {
	THICKNESS = 0.4, -- Studs (thin accent strips)
	LIGHT_BRIGHTNESS = 1,
	LIGHT_RANGE = 8,
}

GameConfig.SKYBOX = {
	STAR_COUNT = 5000,
	-- Placeholder IDs -- replace with verified assets or fallback to StarCount-only
	TEXTURE_BK = "rbxassetid://0",
	TEXTURE_DN = "rbxassetid://0",
	TEXTURE_FT = "rbxassetid://0",
	TEXTURE_LF = "rbxassetid://0",
	TEXTURE_RT = "rbxassetid://0",
	TEXTURE_UP = "rbxassetid://0",
}

-- Phase 2: Audio Asset IDs (placeholder -- replace with verified Roblox audio IDs)
GameConfig.AUDIO = {
	MUSIC_CALM = "rbxassetid://0", -- Chiptune ambient/calm track
	MUSIC_COMBAT = "rbxassetid://0", -- Chiptune combat/intense track
	MUSIC_LOBBY = "rbxassetid://0", -- Pulsing electronic lobby music
	AMBIENT_HUM = "rbxassetid://0", -- Mechanical station hum
	AMBIENT_BEEP = "rbxassetid://0", -- Distant electronic beeps
	JINGLE_WAVE_START = "rbxassetid://0", -- Arcade-style wave start fanfare
	JINGLE_WAVE_END = "rbxassetid://0", -- Arcade-style wave end fanfare
	VOLUME_MUSIC = 0.5,
	VOLUME_AMBIENT = 0.3,
	VOLUME_SFX = 0.7,
}

----------------------------------------------------------------------
-- Phase 3: Core Combat Loop
----------------------------------------------------------------------

GameConfig.WAVE = {
	INITIAL_ENEMY_COUNT = 4,
	ENEMY_COUNT_INCREMENT = 2,
	ENEMY_HP_SCALING = 1.08,
	ENEMY_SPEED_SCALING = 1.03,
	SPAWN_INTERVAL_BASE = 2.0,
	SPAWN_INTERVAL_MIN = 0.5,
	DIRECTION_UNLOCK = {
		SIDES = 4,
		ABOVE = 8,
	},
}

GameConfig.INTERMISSION = {
	EARLY_DURATION = 15,
	MID_DURATION = 25,
	LATE_DURATION = 35,
	COUNTDOWN_DURATION = 3,
}

GameConfig.ENEMIES = {
	Scout = {
		hp = 30, speed = 15, damage = 20, collisionDamage = 10,
		driftAmplitude = 3, driftFrequency = 0.5,
		hitRadius = 3.0,
	},
	Hunter = {
		hp = 60, speed = 10, damage = 15, collisionDamage = 15,
		projectileDamage = 12, projectileSpeed = 80,
		fireInterval = 1.75, fireRange = 100,
		hitRadius = 3.0,
	},
	Bomber = {
		hp = 120, speed = 8, damage = 50, collisionDamage = 15,
		detonationDamage = 40, detonationRadius = 15,
		chargeDistance = 25, chargeSpeedMultiplier = 2.5,
		hitRadius = 3.5,
	},
	ShieldDrone = {
		hp = 45, speed = 12, damage = 10, collisionDamage = 5,
		auraRadius = 20, auraReduction = 0.75,
		hitRadius = 2.5,
	},
	Sprinter = {
		hp = 20, speed = 28, damage = 15, collisionDamage = 8,
		jukeIntervalMin = 0.8, jukeIntervalMax = 2.0,
		jukeDistanceMin = 3, jukeDistanceMax = 8,
		jukeSpeed = 40,
		hitRadius = 2.5,
	},
}

----------------------------------------------------------------------
-- Phase 6: Wave Composition & Scoring
----------------------------------------------------------------------

GameConfig.WAVE_COMPOSITION = {
	{ maxWave = 3,  weights = { Scout = 10, Hunter = 0, Bomber = 0, ShieldDrone = 0, Sprinter = 0 } },
	{ maxWave = 5,  weights = { Scout = 7, Hunter = 3, Bomber = 0, ShieldDrone = 0, Sprinter = 0 } },
	{ maxWave = 9,  weights = { Scout = 5, Hunter = 3, Bomber = 1, ShieldDrone = 0, Sprinter = 2 } },
	{ maxWave = 14, weights = { Scout = 4, Hunter = 3, Bomber = 2, ShieldDrone = 1, Sprinter = 3 } },
	{ maxWave = 19, weights = { Scout = 3, Hunter = 3, Bomber = 2, ShieldDrone = 2, Sprinter = 3 } },
	{ maxWave = math.huge, weights = { Scout = 2, Hunter = 3, Bomber = 3, ShieldDrone = 3, Sprinter = 4 } },
}

GameConfig.HIGHSCORE = {
	POINTS_PER_WAVE = 100,
	POINTS_PER_KILL = 10,
	POINTS_PER_BOSS_KILL = 500,
	WAVE_MULTIPLIER_RATE = 0.05,
}

GameConfig.BOSS = {
	SPAWN_WAVE_INTERVAL = 10, -- Boss spawns every 10th wave (10, 20, 30...)
	ENTRANCE_DURATION = 4.0,        -- seconds for warp-in entrance
	POSITION = Vector3.new(0, 40, -180), -- boss hovers above battlefield

	-- Base stats (scaled by wave/cycle)
	BASE_TOTAL_HP = 3000,
	HP_SCALING_PER_CYCLE = 1.5,     -- HP multiplier per boss cycle (10, 20, 30...)

	-- Weak points (4 targetable locations)
	WEAK_POINTS = {
		{ id = 1, offset = Vector3.new(-20, 0, 0), hitRadius = 5, hpFraction = 0.25 },  -- Left engine
		{ id = 2, offset = Vector3.new(20, 0, 0), hitRadius = 5, hpFraction = 0.25 },   -- Right engine
		{ id = 3, offset = Vector3.new(0, 5, 5), hitRadius = 6, hpFraction = 0.30 },    -- Bridge
		{ id = 4, offset = Vector3.new(0, -5, -5), hitRadius = 4, hpFraction = 0.20 },  -- Core (exposed Phase 3 only)
	},

	-- Phase thresholds (fraction of total HP remaining)
	PHASE2_THRESHOLD = 0.66,
	PHASE3_THRESHOLD = 0.33,

	-- Phase 1: Turret attacks targeting random players
	PHASE1_TURRET_DAMAGE = 15,
	PHASE1_TURRET_INTERVAL = 2.0,
	PHASE1_TURRET_COUNT = 2,
	PHASE1_ACTIVE_WEAK_POINTS = {1, 2, 3},  -- Core NOT active yet

	-- Phase 2: Adds spawning + missile attacks
	PHASE2_MINION_SPAWN_INTERVAL = 8.0,
	PHASE2_MINION_COUNT = 3,
	PHASE2_MISSILE_DAMAGE = 25,
	PHASE2_MISSILE_INTERVAL = 4.0,
	PHASE2_TURRET_INTERVAL = 1.5,
	PHASE2_TURRET_COUNT = 3,
	PHASE2_ACTIVE_WEAK_POINTS = {1, 2, 3},

	-- Phase 3: Desperate final stand -- all weak points including Core
	PHASE3_TURRET_INTERVAL = 1.0,
	PHASE3_TURRET_COUNT = 4,
	PHASE3_MINION_SPAWN_INTERVAL = 5.0,
	PHASE3_MINION_COUNT = 5,
	PHASE3_MISSILE_INTERVAL = 3.0,
	PHASE3_ACTIVE_WEAK_POINTS = {1, 2, 3, 4},  -- Core NOW active

	-- Loot (per player, fixed regardless of team size)
	LOOT_DOLLARS = 50,
	LOOT_STARS = 5,

	-- Boss Minion (unique boss-only enemy with heal mechanic)
	MINION = {
		hp = 40,
		speed = 18,
		damage = 10,
		collisionDamage = 10,
		healRate = 2,               -- HP/sec healed to a random active weak point
		healRange = 30,             -- must be within this distance of boss to heal
		hitRadius = 2.5,
	},
}

GameConfig.PLAYER = {
	MAX_HP = 100,
	RESPAWN_TIME = 5,
	FORCEFIELD_DURATION = 3,
}

GameConfig.BASE = {
	MAX_HP = 1000,
}

GameConfig.TURRET = {
	DAMAGE = 8, FIRE_RATE = 0.8, RANGE = 120, COUNT = 4,
}

-- Phase 3 temporary weapon (superseded by WEAPONS table below; kept for turret reference)
-- GameConfig.TEMP_WEAPON = {
-- 	DAMAGE = 10, FIRE_RATE = 0.3, RANGE = 150, PROJECTILE_SPEED = 200,
-- }

----------------------------------------------------------------------
-- Phase 4: Weapons & Shooting
----------------------------------------------------------------------

GameConfig.WEAPONS = {
	LaserPistol = {
		displayName = "Laser Pistol",
		damage = 10,
		fireRate = 0.3,
		range = 150,
		magazineSize = 20,
		reloadTime = 1.5,
		fireMode = "semi",
		hitType = "single",
		price = 0,
		recoilIntensity = 0.3,
		projectileColor = Color3.fromRGB(0, 220, 255),
		accentColor = Color3.fromRGB(0, 220, 255),
		projectileSize = 0.15,
		soundId = "rbxassetid://0",
	},
	PlasmaRifle = {
		displayName = "Plasma Rifle",
		damage = 20,
		fireRate = 0.25,
		range = 120,
		magazineSize = 15,
		reloadTime = 2.0,
		fireMode = "auto",
		hitType = "single",
		price = 25,
		recoilIntensity = 0.5,
		projectileColor = Color3.fromRGB(160, 50, 255),
		accentColor = Color3.fromRGB(160, 50, 255),
		projectileSize = 0.4,
		soundId = "rbxassetid://0",
	},
	GatlingLaser = {
		displayName = "Gatling Laser",
		damage = 8,
		fireRate = 0.08,
		range = 100,
		magazineSize = 60,
		reloadTime = 3.0,
		fireMode = "auto",
		hitType = "single",
		price = 50,
		recoilIntensity = 0.2,
		projectileColor = Color3.fromRGB(255, 200, 0),
		accentColor = Color3.fromRGB(255, 200, 0),
		projectileSize = 0.1,
		soundId = "rbxassetid://0",
	},
	RocketLauncher = {
		displayName = "Rocket Launcher",
		damage = 80,
		fireRate = 2.0,
		range = 200,
		magazineSize = 4,
		reloadTime = 3.5,
		fireMode = "semi",
		hitType = "aoe",
		aoeRadius = 12,
		aoeFalloff = 0.5,
		projectileSpeed = 120,
		price = 75,
		recoilIntensity = 1.0,
		projectileColor = Color3.fromRGB(255, 80, 0),
		accentColor = Color3.fromRGB(255, 80, 0),
		projectileSize = 0.6,
		soundId = "rbxassetid://0",
	},
	Railgun = {
		displayName = "Railgun",
		damage = 150,
		fireRate = 2.5,
		range = 300,
		magazineSize = 3,
		reloadTime = 4.0,
		fireMode = "semi",
		hitType = "penetrate",
		maxPenetration = 3,
		penetrationDecay = {1.0, 0.7, 0.4},
		price = 100,
		recoilIntensity = 1.0,
		projectileColor = Color3.fromRGB(100, 180, 255),
		accentColor = Color3.fromRGB(100, 180, 255),
		projectileSize = 0.5,
		soundId = "rbxassetid://0",
	},
	EMPBlaster = {
		displayName = "EMP Blaster",
		damage = 5,
		fireRate = 0.4,
		range = 100,
		magazineSize = 12,
		reloadTime = 2.0,
		fireMode = "semi",
		hitType = "emp",
		empRadius = 8,
		empDuration = 4.0,
		price = 60,
		recoilIntensity = 0.4,
		projectileColor = Color3.fromRGB(0, 255, 150),
		accentColor = Color3.fromRGB(0, 255, 150),
		projectileSize = 0.3,
		soundId = "rbxassetid://0",
	},
	FrostRay = {
		displayName = "Frost Ray",
		damage = 12,
		fireRate = 0.12,
		range = 80,
		magazineSize = 40,
		reloadTime = 2.5,
		fireMode = "auto",
		hitType = "frost",
		slowPerHit = 0.15,
		maxSlow = 0.75,
		slowDecayRate = 0.10,
		slowDecayDelay = 0.5,
		price = 40,
		recoilIntensity = 0.15,
		projectileColor = Color3.fromRGB(150, 220, 255),
		accentColor = Color3.fromRGB(150, 220, 255),
		projectileSize = 0.2,
		soundId = "rbxassetid://0",
	},
}

-- Ordered list of all weapon IDs for iteration
GameConfig.WEAPON_IDS = {
	"LaserPistol", "PlasmaRifle", "GatlingLaser", "RocketLauncher",
	"Railgun", "EMPBlaster", "FrostRay",
}

-- Loadout settings
GameConfig.LOADOUT = {
	MAX_SLOTS = 3,
	DEFAULT_SLOT_1 = "LaserPistol",
}

-- Per-weapon grip offset for Motor6D C0 positioning
GameConfig.WEAPON_MODELS = {
	LaserPistol   = { gripOffset = CFrame.new(0, -0.5, -0.3) },
	PlasmaRifle   = { gripOffset = CFrame.new(0, -0.5, -0.4) },
	GatlingLaser  = { gripOffset = CFrame.new(0, -0.6, -0.5) },
	RocketLauncher = { gripOffset = CFrame.new(0.1, -0.5, -0.6) },
	Railgun       = { gripOffset = CFrame.new(0, -0.5, -0.5) },
	EMPBlaster    = { gripOffset = CFrame.new(0, -0.5, -0.3) },
	FrostRay      = { gripOffset = CFrame.new(0, -0.5, -0.4) },
}

GameConfig.NETWORK = {
	ENEMY_SYNC_RATE = 10,
	POSITION_SCALE = 10,
	BYTES_PER_ENEMY = 8,
}

GameConfig.SPAWN_POINTS = {
	FRONT = {
		Vector3.new(-40, 15, -220),
		Vector3.new(0, 15, -230),
		Vector3.new(40, 15, -220),
	},
	SIDES = {
		Vector3.new(-160, 15, -60),
		Vector3.new(-160, 15, 0),
		Vector3.new(160, 15, -60),
		Vector3.new(160, 15, 0),
	},
	ABOVE = {
		Vector3.new(-30, 120, -40),
		Vector3.new(30, 120, -40),
		Vector3.new(0, 120, -80),
	},
}

GameConfig.BASE_TARGET = Vector3.new(0, 5, 60)

----------------------------------------------------------------------
-- Phase 5: HUD & Player Interface
----------------------------------------------------------------------

GameConfig.HUD = {
	-- HP Bars
	HP_TWEEN_DURATION = 0.3,             -- Smooth bar animation (seconds)
	HP_BAR_COLOR = Color3.fromRGB(0, 220, 255),  -- Cyan neon
	HP_LOW_COLOR = Color3.fromRGB(255, 50, 50),   -- Red when low
	HP_LOW_THRESHOLD = 0.25,             -- Below 25% = low HP warning

	-- Currency
	ODOMETER_SPEED = 5,                  -- Speed multiplier for counter animation
	ODOMETER_DURATION = 0.5,             -- Max animation time (seconds)

	-- Killfeed
	KILLFEED_MAX_ENTRIES = 6,            -- Maximum visible killfeed entries
	KILLFEED_DISPLAY_TIME = 5.0,         -- Seconds before entry fades
	KILLFEED_FADE_TIME = 0.5,            -- Fade-out animation duration
	KILLFEED_SLIDE_TIME = 0.2,           -- Slide-in animation duration
	KILLFEED_BOSS_COLOR = Color3.fromRGB(255, 200, 0),   -- Gold for boss kills
	KILLFEED_NORMAL_COLOR = Color3.fromRGB(255, 255, 255), -- White for normal kills
	KILLFEED_BASE_DAMAGE_COLOR = Color3.fromRGB(255, 50, 50), -- Red for base damage

	-- Scoreboard
	SCOREBOARD_OVERLAY_TRANSPARENCY = 0.5, -- Background dimming alpha
	SCOREBOARD_UPDATE_COOLDOWN = 1.0,    -- Min seconds between requests

	-- Weapon Bar
	WEAPON_BAR_SLOTS = 3,               -- Loadout slots visible
	AMMO_LOW_THRESHOLD = 0.25,          -- Below 25% ammo = red text
	RELOAD_BAR_DURATION_FALLBACK = 2.0, -- Fallback if reload time unknown
	SLOT_HIGHLIGHT_DURATION = 0.3,      -- Slot blink on switch (seconds)

	-- Wave Info
	COUNTDOWN_FORMAT = "WAVE %d STARTS IN %d...",
	WAVE_FORMAT = "WAVE %d / ENEMIES: %d REMAINING",

	-- Display Order (stacking priority)
	DISPLAY_ORDER_HUD = 15,
	DISPLAY_ORDER_SCOREBOARD = 95,

	-- UI Colors
	PANEL_BG = Color3.fromRGB(20, 18, 30),      -- Dark background
	PANEL_BORDER = Color3.fromRGB(0, 220, 255),  -- Cyan neon border
	BORDER_THICKNESS = 2,
	SLOT_BG = Color3.fromRGB(30, 25, 45),        -- Weapon slot background
	SLOT_BORDER_INACTIVE = Color3.fromRGB(80, 70, 100),
	SLOT_BORDER_ACTIVE = Color3.fromRGB(0, 220, 255),
}

----------------------------------------------------------------------
-- Phase 7: Economy & Progression
----------------------------------------------------------------------

GameConfig.ECONOMY = {
	-- Dollar earnings
	DOLLARS_PER_KILL = 1,
	DOLLARS_PER_BOSS_KILL = 10,
	WAVE_BONUS_PER_SURVIVOR = 5,

	-- Star drops
	STAR_DROP_CHANCE = 0.10,
	STAR_DROP_VALUE = 1,
	BOSS_STAR_DROP_MIN = 3,
	BOSS_STAR_DROP_MAX = 5,

	-- Star pickup behavior
	STAR_DESPAWN_TIME = 35,
	STAR_MAGNET_RADIUS = 12,
	STAR_MAGNET_SPEED = 40,
	MAX_ACTIVE_STARS = 50,

	-- Weapon prices (Dollars) -- first weapon affordable at wave 3
	WEAPON_PRICES = {
		LaserPistol = 0,
		PlasmaRifle = 25,
		FrostRay = 40,
		GatlingLaser = 50,
		EMPBlaster = 60,
		RocketLauncher = 75,
		Railgun = 100,
	},

	-- Upgrade costs per tier (Dollars) -- escalating per user decision
	UPGRADE_COSTS = {
		TIER_1 = 30,
		TIER_2 = 80,
		TIER_3 = 200,
	},

	-- Upgrade multipliers per tier
	UPGRADE_MULTIPLIERS = {
		DAMAGE_PER_TIER = 0.20,
		FIRE_RATE_PER_TIER = 0.20,
		RANGE_PER_TIER = 0.30,
	},

	-- Upgrade limits
	MAX_UPGRADE_TIER = 3,

	-- Shop
	SHOP_PROXIMITY_DISTANCE = 10,
}

----------------------------------------------------------------------
-- Phase 8: Multiplayer & Lobby
----------------------------------------------------------------------

GameConfig.MULTIPLAYER = {
	-- 1. Player-count difficulty scaling multipliers
	SCALING = {
		ENEMY_COUNT_PER_PLAYER = 0.25, -- +25% enemies per additional player beyond 1
		ENEMY_HP_PER_PLAYER = 0.20,    -- +20% HP per additional player beyond 1
		ENEMY_DAMAGE_PER_PLAYER = 0.10, -- +10% damage per additional player beyond 1
		ENEMY_SPEED_PER_PLAYER = 0.0,  -- no speed scaling (frustrating per research)
		SOLO_ENEMY_MULTIPLIER = 0.7,   -- solo players face 70% of base enemy count
	},

	-- 2. Game mode definitions
	MODES = {
		Normal = {
			hpMultiplier = 1.0,
			damageMultiplier = 1.0,
			intermissionMultiplier = 1.0,
			maxWaves = 20,
			waveModifiers = false,
		},
		Hard = {
			hpMultiplier = 1.5,
			damageMultiplier = 1.5,
			intermissionMultiplier = 0.7,
			maxWaves = 20,
			waveModifiers = true, -- +50% HP/damage, shorter pauses, random wave modifiers
		},
		Endlos = {
			hpMultiplier = 1.0,
			damageMultiplier = 1.0,
			intermissionMultiplier = 1.0,
			maxWaves = math.huge,
			waveModifiers = false,
			milestoneRewardsEvery = 10,
		},
	},

	-- 3. Hard mode per-wave random modifiers
	WAVE_MODIFIERS = {
		{ name = "ShieldedEnemies", effect = "all_shielded" },   -- all enemies get shield aura
		{ name = "DoubleSpeed", effect = "speed_x2" },           -- enemies move 2x faster
		{ name = "ArmoredBombers", effect = "bomber_hp_x2" },    -- Bombers have +100% HP
		{ name = "SwarmRush", effect = "swarm" },                 -- +50% enemy count, -30% HP
		{ name = "EliteHunters", effect = "hunter_fire_x2" },    -- Hunters fire twice as fast
	},

	-- 4. Lobby constants
	LOBBY = {
		COUNTDOWN_DURATION = 60,       -- seconds
		MIN_PLAYERS_TO_START = 2,
		MAX_PLAYERS = 8,
		MID_JOIN_MAX_WAVE = 10,        -- join gate: only before first boss wave
		JOIN_PROTECTION_DURATION = 4,  -- seconds of ForceField
		BOT_DURATION = 30,             -- seconds bot replacement lives
	},

	-- 5. Endlos mode bonus rewards
	ENDLOS = {
		MILESTONE_INTERVAL = 10,       -- bonus every 10 waves
		BASE_BONUS_DOLLARS = 20,
		DOLLARS_PER_MILESTONE = 10,    -- increments per milestone: 30, 40, 50...
		BASE_BONUS_STARS = 2,
		STARS_PER_MILESTONE = 1,       -- increments: 3, 4, 5...
	},

	-- 6. MemoryStore matchmaking constants
	MATCHMAKING = {
		POLL_INTERVAL = 5,             -- seconds between merge polls
		ENTRY_EXPIRATION = 120,        -- seconds before stale entries auto-clean
		REFRESH_INTERVAL = 30,         -- seconds between heartbeat entry refresh
	},

	-- 7. Teleport retry constants
	TELEPORT = {
		RETRY_ATTEMPTS = 5,
		RETRY_DELAY = 1,               -- seconds between retries
		FLOOD_DELAY = 15,              -- seconds for flood errors
		PROFILE_RELEASE_DELAY = 0.5,   -- seconds after EndSession before teleport
	},

	-- 8. Bot combat constants
	BOT = {
		FIRE_INTERVAL = 0.3,           -- seconds between bot shots
		DAMAGE = 10,                   -- damage per bot shot (Laser Pistol equivalent)
	},
}

----------------------------------------------------------------------
-- Phase 9: Monetization
----------------------------------------------------------------------

GameConfig.MONETIZATION = {
	-- Developer Product IDs (placeholder 0 -- replace with real IDs from Roblox Creator Dashboard)
	DOLLAR_PACKS = {
		{ productId = 0, amount = 100, robux = 49, label = "100 Dollars" },
		{ productId = 0, amount = 300, robux = 99, label = "300 Dollars (+20%)" },
		{ productId = 0, amount = 750, robux = 199, label = "750 Dollars (+25%)" },
		{ productId = 0, amount = 2000, robux = 399, label = "2000 Dollars (+33%)" },
	},
	STAR_PACKS = {
		{ productId = 0, amount = 10, robux = 49, label = "10 Stars" },
		{ productId = 0, amount = 30, robux = 99, label = "30 Stars (+20%)" },
		{ productId = 0, amount = 80, robux = 199, label = "80 Stars (+33%)" },
		{ productId = 0, amount = 200, robux = 399, label = "200 Stars (+33%)" },
	},

	-- Game Pass IDs (placeholder 0 -- replace with real IDs from Roblox Creator Dashboard)
	VIP_PASS_ID = 0,
	CURRENCY_2X_PASS_ID = 0,

	-- VIP Perks (convenience only, NO combat advantage)
	VIP_RESPAWN_TIME = 3, -- seconds (vs. default 5s in GameConfig.PLAYER.RESPAWN_TIME)
	VIP_LOADOUT_SLOTS = 4, -- extra loadout slot (vs. default 3)

	-- ProcessReceipt settings
	PURCHASE_ID_CACHE_SIZE = 100, -- FIFO cap for purchaseIdCache

	-- Shop UI config (used by RobuxShopController in Plan 02)
	SHOP_DISPLAY_ORDER = 65, -- Above weapon shop (60) and HUD (10)
}

----------------------------------------------------------------------
-- Phase 10: Player Systems & Polish
----------------------------------------------------------------------

GameConfig.DAILY_REWARDS = {
	{ dollars = 25, stars = 0 },   -- Day 1
	{ dollars = 50, stars = 0 },   -- Day 2
	{ dollars = 0, stars = 5 },    -- Day 3
	{ dollars = 75, stars = 0 },   -- Day 4
	{ dollars = 0, stars = 10 },   -- Day 5
	{ dollars = 100, stars = 5 },  -- Day 6
	{ dollars = 150, stars = 15 }, -- Day 7 (jackpot day)
}

GameConfig.PROMO_CODES = {
	LAUNCH2026 = { dollars = 100, stars = 10, expires = "2026-06-01" },
	GALACTIC = { dollars = 50, stars = 5, expires = "2026-12-31" },
	DEFENDER = { dollars = 200, stars = 0, expires = "2027-01-01" },
}

GameConfig.TUTORIAL = {
	ENABLED = true,
	WAVE_1_ENEMY_COUNT = 5,
	WAVE_2_ENEMY_COUNT = 3,
	ENEMY_HP_MULTIPLIER = 0.5,
	NPC_DIALOGUE_DELAY = 3,
}

GameConfig.LEADERBOARD = {
	TOP_COUNT = 50,
	CACHE_INTERVAL = 60,
	CATEGORIES = { "HighestWave", "TotalKills", "BestRoundScore" },
}

GameConfig.SETTINGS = {
	GRAPHICS_MIN = 1, GRAPHICS_MAX = 10, GRAPHICS_DEFAULT = 5,
	AUDIO_MIN = 0, AUDIO_MAX = 100, AUDIO_DEFAULT = 80,
	MUSIC_MIN = 0, MUSIC_MAX = 100, MUSIC_DEFAULT = 70,
	SFX_MIN = 0, SFX_MAX = 100, SFX_DEFAULT = 90,
	SENSITIVITY_MIN = 1, SENSITIVITY_MAX = 10, SENSITIVITY_DEFAULT = 5,
}

return GameConfig
