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
	AMBIENT_HUM = "rbxassetid://0", -- Mechanical station hum
	AMBIENT_BEEP = "rbxassetid://0", -- Distant electronic beeps
	JINGLE_WAVE_START = "rbxassetid://0", -- Arcade-style wave start fanfare
	JINGLE_WAVE_END = "rbxassetid://0", -- Arcade-style wave end fanfare
	VOLUME_MUSIC = 0.5,
	VOLUME_AMBIENT = 0.3,
	VOLUME_SFX = 0.7,
}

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
