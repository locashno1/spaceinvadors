--!strict
--[[
	PlayerSystemsService.luau
	Central hub for Phase 10 player systems in Galactic Defenders.

	Manages:
	- Daily Rewards (PLYR-05): 7-day non-punitive reward cycle with server-side UTC date validation
	- Promo Codes (PLYR-06): Normalized code redemption with expiry and duplicate checks
	- Achievements (PLYR-07): Automatic stat-threshold unlocks with Roblox badge integration
	- Wave Checkpoints (PLYR-02): Boss wave completion checkpoints (every 10 waves)
	- Settings Persistence: Fire-and-forget client setting saves

	All currency awards go through EconomyService (sole gateway).
	All data mutations go through DataService:UpdateData.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: PLYR-02, PLYR-04, PLYR-05, PLYR-06, PLYR-07
]]

local Players = game:GetService("Players")
local BadgeService = game:GetService("BadgeService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- Forward-declare service references (resolved in OnStart via pcall)
local RemoteService: any = nil
local DataService: any = nil
local EconomyService: any = nil
local WaveService: any = nil
local LeaderboardService: any = nil
local LobbyService: any = nil

----------------------------------------------------------------------
-- Module
----------------------------------------------------------------------

local PlayerSystemsService = {}

----------------------------------------------------------------------
-- Achievement Badge IDs (placeholder 0 -- replace with real Roblox badge IDs)
----------------------------------------------------------------------

local BADGE_IDS: { [string]: number } = {
	FIRST_KILL = 0,
	KILL_100 = 0,
	KILL_1000 = 0,
	WAVE_5 = 0,
	WAVE_10 = 0,
	WAVE_20 = 0,
	FIRST_BOSS = 0,
	BUY_FIRST_WEAPON = 0,
	MAX_UPGRADE = 0,
	EARN_1000_DOLLARS = 0,
	EARN_100_STARS = 0,
	PLAY_10_GAMES = 0,
}

----------------------------------------------------------------------
-- Achievement Stat Mapping
----------------------------------------------------------------------

-- Maps achievement ID to { statField, threshold } for automatic checking
local ACHIEVEMENT_STAT_MAP: { [string]: { field: string, threshold: number } } = {
	FIRST_KILL = { field = "totalKills", threshold = 1 },
	KILL_100 = { field = "totalKills", threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.KILL_100 },
	KILL_1000 = { field = "totalKills", threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.KILL_1000 },
	WAVE_5 = { field = "highestWave", threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.WAVE_5 },
	WAVE_10 = { field = "highestWave", threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.WAVE_10 },
	WAVE_20 = { field = "highestWave", threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.WAVE_20 },
	FIRST_BOSS = { field = "bossesDefeated", threshold = 1 },
	EARN_1000_DOLLARS = { field = "totalDollarsEarned", threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.EARN_1000_DOLLARS },
	EARN_100_STARS = { field = "totalStarsEarned", threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.EARN_100_STARS },
	PLAY_10_GAMES = { field = "gamesPlayed", threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.PLAY_10_GAMES },
}

-- Settings key to config range mapping
local SETTINGS_RANGES: { [string]: { min: number, max: number } } = {
	graphicsQuality = { min = GameConfig.SETTINGS.GRAPHICS_MIN, max = GameConfig.SETTINGS.GRAPHICS_MAX },
	audioVolume = { min = GameConfig.SETTINGS.AUDIO_MIN, max = GameConfig.SETTINGS.AUDIO_MAX },
	musicVolume = { min = GameConfig.SETTINGS.MUSIC_MIN, max = GameConfig.SETTINGS.MUSIC_MAX },
	sfxVolume = { min = GameConfig.SETTINGS.SFX_MIN, max = GameConfig.SETTINGS.SFX_MAX },
	controlSensitivity = { min = GameConfig.SETTINGS.SENSITIVITY_MIN, max = GameConfig.SETTINGS.SENSITIVITY_MAX },
}

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization during bootstrap.
	No yielding allowed.
]]
function PlayerSystemsService:OnInit()
	-- No state to initialize
end

--[[
	OnStart: Async startup after all services initialized.
	Resolves service references, registers remote handlers, connects signals.
]]
function PlayerSystemsService:OnStart()
	-- Resolve service references via pcall (lazy resolution pattern)
	local ServerServices = script.Parent
	local ok

	ok, DataService = pcall(function()
		return require(ServerServices:FindFirstChild("DataService"))
	end)
	if not ok then
		warn("[PlayerSystemsService] DataService not found -- persistence disabled")
		DataService = nil
	end

	ok, RemoteService = pcall(function()
		return require(ServerServices:FindFirstChild("RemoteService"))
	end)
	if not ok then
		warn("[PlayerSystemsService] RemoteService not found -- client notifications disabled")
		RemoteService = nil
	end

	ok, EconomyService = pcall(function()
		return require(ServerServices:FindFirstChild("EconomyService"))
	end)
	if not ok then
		warn("[PlayerSystemsService] EconomyService not found -- currency awards disabled")
		EconomyService = nil
	end

	ok, WaveService = pcall(function()
		return require(ServerServices:FindFirstChild("WaveService"))
	end)
	if not ok then
		WaveService = nil
	end

	ok, LeaderboardService = pcall(function()
		return require(ServerServices:FindFirstChild("LeaderboardService"))
	end)
	if not ok then
		LeaderboardService = nil
	end

	ok, LobbyService = pcall(function()
		return require(ServerServices:FindFirstChild("LobbyService"))
	end)
	if not ok then
		LobbyService = nil
	end

	-- Register remote handlers
	if RemoteService then
		RemoteService:RegisterHandler("ClaimDailyReward", function(player: Player)
			self:ClaimDailyReward(player)
		end)

		RemoteService:RegisterHandler("RedeemCode", function(player: Player, code: string)
			self:RedeemCode(player, code)
		end)

		RemoteService:RegisterHandler("UpdateSettings", function(player: Player, key: string, value: number)
			self:HandleUpdateSettings(player, key, value)
		end)

		RemoteService:RegisterHandler("RequestRestart", function(player: Player)
			self:HandleRequestRestart(player)
		end)

		RemoteService:RegisterHandler("RequestReturnToLobby", function(player: Player)
			self:HandleRequestReturnToLobby(player)
		end)
	end

	-- Connect to WaveService signals for checkpoints and achievements
	if WaveService then
		if WaveService.OnWaveEnded then
			WaveService.OnWaveEnded:Connect(function(waveNumber: number)
				self:_onWaveEnded(waveNumber)
			end)
		end

		if WaveService.OnGameOver then
			WaveService.OnGameOver:Connect(function(reason: string)
				self:_onGameOver(reason)
			end)
		end
	end

	-- On PlayerAdded: send daily reward status and sync badge ownership
	if DataService then
		DataService.OnPlayerDataLoaded:Connect(function(player: Player, data: any)
			self:_onPlayerDataLoaded(player, data)
		end)
	end
end

----------------------------------------------------------------------
-- Daily Rewards (PLYR-05)
----------------------------------------------------------------------

--[[
	ClaimDailyReward: Server-side UTC date check for daily reward claim.
	Uses os.date("!%Y-%m-%d") to get UTC date string -- client cannot manipulate.
	7-day non-punitive cycle using modulo wrap: (day % 7) + 1.

	@param player Player
]]
function PlayerSystemsService:ClaimDailyReward(player: Player)
	if not DataService then return end

	local data = DataService:GetData(player)
	if not data then return end

	local todayUTC = os.date("!%Y-%m-%d", os.time()) :: string

	-- Check if already claimed today
	if data.lastClaimDate == todayUTC then
		if RemoteService then
			RemoteService:FireClient("DailyRewardResult", player, {
				success = false,
				reason = "Already claimed today",
			})
		end
		return
	end

	-- Advance daily reward day (modulo wrap for 7-day cycle)
	local currentDay = data.dailyRewardDay or 0
	local nextDay = (currentDay % GameConfig.DAILY_REWARD_CYCLE) + 1

	-- Look up reward for this day
	local reward = GameConfig.DAILY_REWARDS[nextDay]
	if not reward then
		warn("[PlayerSystemsService] Invalid daily reward day: " .. tostring(nextDay))
		return
	end

	-- Award currency via EconomyService (sole gateway)
	if EconomyService then
		if reward.dollars > 0 then
			EconomyService:AwardDollars(player, reward.dollars, "DailyReward")
		end
		if reward.stars > 0 then
			EconomyService:AwardStars(player, reward.stars, "DailyReward")
		end
	end

	-- Update data via DataService:UpdateData
	DataService:UpdateData(player, function(d)
		d.dailyRewardDay = nextDay
		d.lastClaimDate = todayUTC
	end)

	-- Fire result to client
	if RemoteService then
		RemoteService:FireClient("DailyRewardResult", player, {
			success = true,
			day = nextDay,
			reward = { dollars = reward.dollars, stars = reward.stars },
		})
	end
end

----------------------------------------------------------------------
-- Promo Codes (PLYR-06)
----------------------------------------------------------------------

--[[
	RedeemCode: Server-side promo code validation and redemption.
	Normalizes input (uppercase, strip whitespace), checks existence,
	expiry, and duplicate redemption.

	@param player Player
	@param rawCode string
]]
function PlayerSystemsService:RedeemCode(player: Player, rawCode: string)
	if not DataService then return end

	local data = DataService:GetData(player)
	if not data then return end

	-- Normalize: uppercase, strip whitespace
	local code = string.upper(string.gsub(rawCode, "%s+", ""))

	-- Look up in GameConfig.PROMO_CODES
	local promo = GameConfig.PROMO_CODES[code]
	if not promo then
		if RemoteService then
			RemoteService:FireClient("RedeemCodeResult", player, {
				success = false,
				reason = "Invalid code",
			})
		end
		return
	end

	-- Check expiry using UTC date comparison
	local todayUTC = os.date("!%Y-%m-%d", os.time()) :: string
	if todayUTC > promo.expires then
		if RemoteService then
			RemoteService:FireClient("RedeemCodeResult", player, {
				success = false,
				reason = "Code has expired",
			})
		end
		return
	end

	-- Check if already redeemed (duplicate check)
	for _, redeemed in data.redeemedCodes do
		if redeemed == code then
			if RemoteService then
				RemoteService:FireClient("RedeemCodeResult", player, {
					success = false,
					reason = "Code already redeemed",
				})
			end
			return
		end
	end

	-- Award currency via EconomyService (sole gateway)
	if EconomyService then
		if promo.dollars > 0 then
			EconomyService:AwardDollars(player, promo.dollars, "PromoCode")
		end
		if promo.stars > 0 then
			EconomyService:AwardStars(player, promo.stars, "PromoCode")
		end
	end

	-- Add code to redeemedCodes via DataService:UpdateData
	DataService:UpdateData(player, function(d)
		table.insert(d.redeemedCodes, code)
	end)

	-- Fire result to client
	if RemoteService then
		RemoteService:FireClient("RedeemCodeResult", player, {
			success = true,
			reward = { dollars = promo.dollars, stars = promo.stars },
		})
	end
end

----------------------------------------------------------------------
-- Achievements (PLYR-07)
----------------------------------------------------------------------

--[[
	CheckAchievements: Iterate all achievements and check if stat thresholds are met.
	For each newly unlocked achievement, awards Roblox badge and fires client notification.
	Badge awarding is wrapped in task.spawn + pcall to prevent blocking.

	@param player Player
	@param data PlayerData (optional -- fetched from DataService if nil)
]]
function PlayerSystemsService:CheckAchievements(player: Player, data: any?)
	if not DataService then return end

	local playerData = data or DataService:GetData(player)
	if not playerData then return end

	for achievementId, mapping in ACHIEVEMENT_STAT_MAP do
		local achievement = playerData.achievements[achievementId]
		if not achievement then continue end

		-- Skip already unlocked
		if achievement.unlocked then continue end

		-- Read current stat value
		local statValue = (playerData.stats :: any)[mapping.field] or 0

		-- Update progress
		achievement.progress = statValue

		-- Check threshold
		if statValue >= mapping.threshold then
			-- Unlock!
			achievement.unlocked = true
			achievement.unlockedAt = os.time()

			-- Award Roblox badge (non-blocking)
			local badgeId = BADGE_IDS[achievementId]
			if badgeId and badgeId ~= 0 then
				task.spawn(function()
					pcall(BadgeService.AwardBadge, BadgeService, player.UserId, badgeId)
				end)
			end

			-- Fire achievement unlocked notification to client
			if RemoteService then
				RemoteService:FireClient("AchievementUnlocked", player, {
					achievementId = achievementId,
					name = achievementId, -- UI can map to display name
				})
			end
		end
	end

	-- Handle BUY_FIRST_WEAPON and MAX_UPGRADE (non-stat-based)
	-- BUY_FIRST_WEAPON: check if player has more than 1 weapon
	local buyFirstWeapon = playerData.achievements.BUY_FIRST_WEAPON
	if buyFirstWeapon and not buyFirstWeapon.unlocked then
		if #playerData.weapons > 1 then
			buyFirstWeapon.unlocked = true
			buyFirstWeapon.unlockedAt = os.time()
			buyFirstWeapon.progress = 1

			local badgeId = BADGE_IDS.BUY_FIRST_WEAPON
			if badgeId and badgeId ~= 0 then
				task.spawn(function()
					pcall(BadgeService.AwardBadge, BadgeService, player.UserId, badgeId)
				end)
			end

			if RemoteService then
				RemoteService:FireClient("AchievementUnlocked", player, {
					achievementId = "BUY_FIRST_WEAPON",
					name = "BUY_FIRST_WEAPON",
				})
			end
		end
	end

	-- MAX_UPGRADE: check if any weapon has all 3 stats at max tier
	local maxUpgrade = playerData.achievements.MAX_UPGRADE
	if maxUpgrade and not maxUpgrade.unlocked then
		local maxTier = GameConfig.ECONOMY.MAX_UPGRADE_TIER
		for _, weapon in playerData.weapons do
			if weapon.damageUpgrade >= maxTier
				and weapon.fireRateUpgrade >= maxTier
				and weapon.rangeUpgrade >= maxTier then
				maxUpgrade.unlocked = true
				maxUpgrade.unlockedAt = os.time()
				maxUpgrade.progress = 1

				local badgeId = BADGE_IDS.MAX_UPGRADE
				if badgeId and badgeId ~= 0 then
					task.spawn(function()
						pcall(BadgeService.AwardBadge, BadgeService, player.UserId, badgeId)
					end)
				end

				if RemoteService then
					RemoteService:FireClient("AchievementUnlocked", player, {
						achievementId = "MAX_UPGRADE",
						name = "MAX_UPGRADE",
					})
				end
				break
			end
		end
	end
end

--[[
	_syncBadgeOwnership: On player join, batch-check badge ownership to sync
	in-game achievement state with Roblox badges.
	Uses pcall to prevent errors from blocking.

	@param player Player
	@param data PlayerData
]]
function PlayerSystemsService:_syncBadgeOwnership(player: Player, data: any)
	-- Collect non-zero badge IDs
	local badgeIds: { number } = {}
	local badgeToAchievement: { [number]: string } = {}

	for achievementId, badgeId in BADGE_IDS do
		if badgeId ~= 0 then
			table.insert(badgeIds, badgeId)
			badgeToAchievement[badgeId] = achievementId
		end
	end

	if #badgeIds == 0 then return end

	-- Batch check (up to 10 at a time per API limit)
	task.spawn(function()
		local batchSize = 10
		for i = 1, #badgeIds, batchSize do
			local batch: { number } = {}
			for j = i, math.min(i + batchSize - 1, #badgeIds) do
				table.insert(batch, badgeIds[j])
			end

			local okCheck, owned = pcall(function()
				return BadgeService:CheckUserBadgesAsync(player.UserId, batch)
			end)

			if okCheck and owned then
				for _, ownedBadgeId in owned do
					local achId = badgeToAchievement[ownedBadgeId]
					if achId and data.achievements[achId] then
						if not data.achievements[achId].unlocked then
							data.achievements[achId].unlocked = true
							data.achievements[achId].unlockedAt = os.time()
						end
					end
				end
			end
		end
	end)
end

----------------------------------------------------------------------
-- Wave Checkpoints (PLYR-02)
----------------------------------------------------------------------

--[[
	_onWaveEnded: Called when a wave ends. Checks if it's a checkpoint wave
	(every CHECKPOINT_INTERVAL waves = boss wave completion).
	Updates highestCheckpointWave for all surviving players.

	@param waveNumber number
]]
function PlayerSystemsService:_onWaveEnded(waveNumber: number)
	if not DataService then return end

	-- Check if this is a checkpoint wave (boss wave completion)
	if waveNumber % GameConfig.CHECKPOINT_INTERVAL ~= 0 then
		return
	end

	-- Update checkpoint for all surviving players
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			local data = DataService:GetData(player)
			if data and waveNumber > (data.highestCheckpointWave or 0) then
				DataService:UpdateData(player, function(d)
					d.highestCheckpointWave = waveNumber
				end)

				-- Fire checkpoint notification to client
				if RemoteService then
					RemoteService:FireClient("CheckpointUpdate", player, {
						wave = waveNumber,
					})
				end
			end
		end
	end

	-- Check achievements for all players after checkpoint
	for _, player in Players:GetPlayers() do
		local data = DataService:GetData(player)
		if data then
			self:CheckAchievements(player, data)
		end
	end
end

----------------------------------------------------------------------
-- Game Over Handler
----------------------------------------------------------------------

--[[
	_onGameOver: Called when game ends. Fires GameOverData to all clients,
	updates leaderboard scores, checks achievements.

	@param reason string
]]
function PlayerSystemsService:_onGameOver(reason: string)
	if not DataService then return end

	local waveReached = 0
	if WaveService then
		waveReached = WaveService:GetCurrentWave()
	end

	for _, player in Players:GetPlayers() do
		local data = DataService:GetData(player)
		if not data then continue end

		-- Increment gamesPlayed
		DataService:UpdateData(player, function(d)
			d.stats.gamesPlayed = (d.stats.gamesPlayed or 0) + 1
			-- Update highestWave stat if this session was a personal best
			if waveReached > (d.stats.highestWave or 0) then
				d.stats.highestWave = waveReached
			end
		end)

		-- Re-read data after update
		data = DataService:GetData(player)
		if not data then continue end

		-- Calculate round score
		local roundScore = 0
		if LeaderboardService and LeaderboardService.CalculateRoundScore then
			roundScore = LeaderboardService:CalculateRoundScore(
				waveReached,
				data.stats.totalKills or 0,
				data.stats.bossesDefeated or 0
			)
		end

		-- Check for new personal highscore
		local isNewHighscore = false
		local existingBest = data.stats.highestWave or 0
		if waveReached > existingBest then
			isNewHighscore = true
		end

		-- Fire GameOverData to this client
		if RemoteService then
			RemoteService:FireClient("GameOverData", player, {
				stats = {
					wavesReached = waveReached,
					totalKills = data.stats.totalKills or 0,
					bossesDefeated = data.stats.bossesDefeated or 0,
					roundScore = roundScore,
				},
				isNewHighscore = isNewHighscore,
				highscore = data.stats.highestWave or 0,
			})
		end

		-- Update leaderboard scores
		if LeaderboardService and LeaderboardService.UpdatePlayerScores then
			LeaderboardService:UpdatePlayerScores(player, data)
		end

		-- Check achievements
		self:CheckAchievements(player, data)
	end
end

----------------------------------------------------------------------
-- Settings Persistence
----------------------------------------------------------------------

--[[
	HandleUpdateSettings: Persists a client setting change.
	Validates key and value range per GameConfig.SETTINGS.
	Fire-and-forget -- no return needed (client applies immediately).

	@param player Player
	@param key string -- Settings key (graphicsQuality, audioVolume, etc.)
	@param value number -- New value
]]
function PlayerSystemsService:HandleUpdateSettings(player: Player, key: string, value: number)
	if not DataService then return end

	-- Per-key range validation
	local range = SETTINGS_RANGES[key]
	if not range then
		warn("[PlayerSystemsService] Unknown settings key: " .. tostring(key))
		return
	end

	-- Clamp value to valid range
	local clampedValue = math.clamp(value, range.min, range.max)

	-- Persist via DataService:UpdateData
	DataService:UpdateData(player, function(d)
		(d.settings :: any)[key] = clampedValue
	end)
end

----------------------------------------------------------------------
-- Restart / Return to Lobby Handlers
----------------------------------------------------------------------

--[[
	HandleRequestRestart: Restart game from GameOver state.
	Delegates to WaveService:RestartGame() if available.

	@param player Player
]]
function PlayerSystemsService:HandleRequestRestart(player: Player)
	if not WaveService then return end

	-- Only allow restart from GameOver state
	if WaveService:GetState() ~= "GameOver" then
		return
	end

	if WaveService.RestartGame then
		WaveService:RestartGame()
	end
end

--[[
	HandleRequestReturnToLobby: Return to lobby from GameOver state.
	Delegates to LobbyService:HandleReturnToLobby for proper teleport
	with profile release.

	@param player Player
]]
function PlayerSystemsService:HandleRequestReturnToLobby(player: Player)
	if not WaveService then return end

	-- Only allow from GameOver state
	if WaveService:GetState() ~= "GameOver" then
		return
	end

	-- Delegate to LobbyService for proper teleport with profile release
	if LobbyService and LobbyService.HandleReturnToLobby then
		LobbyService:HandleReturnToLobby(player)
	else
		-- Fallback: kick to rejoin lobby
		player:Kick("Returning to lobby...")
	end
end

----------------------------------------------------------------------
-- Player Data Loaded Handler
----------------------------------------------------------------------

--[[
	_onPlayerDataLoaded: Called when a player's data finishes loading.
	Sends daily reward status and syncs badge ownership.

	@param player Player
	@param data PlayerData
]]
function PlayerSystemsService:_onPlayerDataLoaded(player: Player, data: any)
	-- Send daily reward status
	local todayUTC = os.date("!%Y-%m-%d", os.time()) :: string
	local canClaim = (data.lastClaimDate ~= todayUTC)
	local currentDay = data.dailyRewardDay or 0
	local nextDay = (currentDay % GameConfig.DAILY_REWARD_CYCLE) + 1

	if RemoteService then
		RemoteService:FireClient("DailyRewardStatus", player, {
			canClaim = canClaim,
			currentDay = currentDay,
			nextDay = nextDay,
		})
	end

	-- Sync badge ownership with achievement state
	self:_syncBadgeOwnership(player, data)

	-- Initial achievement check (catches any progress that was missed)
	self:CheckAchievements(player, data)
end

return PlayerSystemsService
