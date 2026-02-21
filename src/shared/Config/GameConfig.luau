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
-- Future Phase Placeholders (uncomment and fill when implementing)
----------------------------------------------------------------------

-- Phase 3: Wave Config
-- GameConfig.WAVE_INTERMISSION = 30          -- Seconds between waves
-- GameConfig.BASE_ENEMY_COUNT = 5            -- Enemies in wave 1
-- GameConfig.ENEMY_SCALING_FACTOR = 1.2      -- Multiplier per wave
-- GameConfig.BOSS_WAVE_INTERVAL = 10         -- Boss every N waves

-- Phase 4: Weapon Stats
-- GameConfig.WEAPONS = {
--     LaserPistol = { damage = 10, fireRate = 0.3, range = 100, price = 0 },
--     PlasmaRifle = { damage = 15, fireRate = 0.2, range = 120, price = 500 },
--     IonShotgun = { damage = 25, fireRate = 0.8, range = 40, price = 750 },
--     NeutronSniper = { damage = 50, fireRate = 1.5, range = 300, price = 1000 },
--     RocketLauncher = { damage = 80, fireRate = 2.0, range = 150, price = 1500 },
--     TeslaCannon = { damage = 20, fireRate = 0.1, range = 80, price = 2000 },
--     GravityGun = { damage = 5, fireRate = 0.5, range = 60, price = 2500 },
-- }

-- Phase 7: Economy Rates
-- GameConfig.DOLLARS_PER_KILL = 10           -- Base dollars per enemy kill
-- GameConfig.STARS_DROP_CHANCE = 0.05         -- 5% chance per kill
-- GameConfig.UPGRADE_COSTS = { 100, 300, 600 } -- Cost per tier (1, 2, 3)

-- Phase 8: Multiplayer Scaling
-- GameConfig.ENEMY_PLAYER_SCALING = 0.3      -- +30% enemies per additional player
-- GameConfig.LOBBY_MIN_PLAYERS = 1           -- Minimum to start
-- GameConfig.LOBBY_COUNTDOWN = 30            -- Seconds after min reached

return GameConfig
