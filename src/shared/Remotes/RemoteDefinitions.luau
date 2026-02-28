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
-- Phase 4: Weapon Remotes
----------------------------------------------------------------------

-- Server notifies all clients of a weapon fire (for visuals)
Remotes.WeaponFired = {
	name = "WeaponFired",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Client switches active weapon slot (1-3)
Remotes.SwitchWeaponSlot = {
	name = "SwitchWeaponSlot",
	type = "Event",
	direction = "ClientToServer",
	validate = t.tuple(t.integer),
	cooldown = 0.1,
}

-- Client requests reload for current weapon
Remotes.RequestReload = {
	name = "RequestReload",
	type = "Event",
	direction = "ClientToServer",
	validate = nil,
	cooldown = 0.2,
}

-- Server confirms reload has started
Remotes.ReloadStarted = {
	name = "ReloadStarted",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server confirms reload completed
Remotes.ReloadCompleted = {
	name = "ReloadCompleted",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server sends authoritative ammo count to client
Remotes.AmmoUpdate = {
	name = "AmmoUpdate",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server confirms weapon equipped (after slot switch)
Remotes.WeaponEquipped = {
	name = "WeaponEquipped",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Client updates loadout slots (intermission only)
Remotes.UpdateLoadout = {
	name = "UpdateLoadout",
	type = "Event",
	direction = "ClientToServer",
	validate = t.tuple(t.table),
	cooldown = 0.5,
}

----------------------------------------------------------------------
-- Phase 5: HUD Remotes
----------------------------------------------------------------------

-- Server broadcasts kill credit to all clients for killfeed display
Remotes.KillFeedEntry = {
	name = "KillFeedEntry",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server broadcasts base damage event for killfeed display
Remotes.BaseDamageEntry = {
	name = "BaseDamageEntry",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server sends per-player scoreboard data to requesting client
Remotes.ScoreboardData = {
	name = "ScoreboardData",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Client requests current scoreboard data (on Tab press)
Remotes.RequestScoreboard = {
	name = "RequestScoreboard",
	type = "Event",
	direction = "ClientToServer",
	validate = nil,
	cooldown = 1.0, -- prevent spam, scoreboard data is expensive
}

----------------------------------------------------------------------
-- Phase 6: Enemy Variety & Boss Remotes
----------------------------------------------------------------------

-- Server notifies clients that a Bomber has entered charge state
Remotes.BomberCharging = {
	name = "BomberCharging",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server notifies clients of a Bomber detonation (position + radius for VFX)
Remotes.BomberDetonated = {
	name = "BomberDetonated",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server sends periodic Shield Drone aura state for client visual ring
Remotes.ShieldAuraUpdate = {
	name = "ShieldAuraUpdate",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Boss state sync (placeholder for Plan 02)
Remotes.BossStateUpdate = {
	name = "BossStateUpdate",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Boss attack telegraph (placeholder for Plan 02)
Remotes.BossAttack = {
	name = "BossAttack",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Boss weak point feedback (placeholder for Plan 02)
Remotes.BossWeakPointHit = {
	name = "BossWeakPointHit",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Boss defeat notification (placeholder for Plan 02)
Remotes.BossDefeated = {
	name = "BossDefeated",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

----------------------------------------------------------------------
-- Phase 7: Economy Remotes
----------------------------------------------------------------------

-- Server sends currency balance update to a player
Remotes.CurrencyUpdate = {
	name = "CurrencyUpdate",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server sends shop data to a player (opens shop UI)
Remotes.OpenShop = {
	name = "OpenShop",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Client requests to purchase a weapon
Remotes.PurchaseWeapon = {
	name = "PurchaseWeapon",
	type = "Event",
	direction = "ClientToServer",
	validate = t.tuple(Validators.isWeaponId),
	cooldown = 0.5,
}

-- Client requests to purchase an upgrade for a weapon stat
Remotes.PurchaseUpgrade = {
	name = "PurchaseUpgrade",
	type = "Event",
	direction = "ClientToServer",
	validate = t.tuple(Validators.isWeaponId, t.string),
	cooldown = 0.5,
}

-- Server sends purchase result feedback to a player
Remotes.PurchaseResult = {
	name = "PurchaseResult",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server notifies a player of star collection
Remotes.StarCollected = {
	name = "StarCollected",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

----------------------------------------------------------------------
-- Phase 8: Multiplayer & Lobby Remotes
----------------------------------------------------------------------

-- Lobby remotes

-- Server notifies all clients of a player's ready state change
Remotes.LobbyReadyUpdate = {
	name = "LobbyReadyUpdate",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server sends countdown timer to all clients
Remotes.LobbyCountdown = {
	name = "LobbyCountdown",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server sends full player list to all clients
Remotes.LobbyPlayerList = {
	name = "LobbyPlayerList",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Client signals ready to the server
Remotes.RequestReady = {
	name = "RequestReady",
	type = "Event",
	direction = "ClientToServer",
	validate = nil, -- no payload
	cooldown = 0.5,
}

-- Client signals unready to the server
Remotes.RequestUnready = {
	name = "RequestUnready",
	type = "Event",
	direction = "ClientToServer",
	validate = nil, -- no payload
	cooldown = 0.5,
}

-- Client selects a game mode (Normal/Hard/Endlos)
Remotes.SelectGameMode = {
	name = "SelectGameMode",
	type = "Event",
	direction = "ClientToServer",
	validate = t.tuple(t.union(t.literal("Normal"), t.literal("Hard"), t.literal("Endlos"))),
	cooldown = 0.5,
}

-- Server broadcasts selected game mode to all clients
Remotes.GameModeSelected = {
	name = "GameModeSelected",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Multiplayer remotes

-- Server notifies all clients that a player joined
Remotes.PlayerJoinedNotice = {
	name = "PlayerJoinedNotice",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server notifies all clients that a player left
Remotes.PlayerLeftNotice = {
	name = "PlayerLeftNotice",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server notifies all clients of Endlos milestone bonus
Remotes.EndlosMilestone = {
	name = "EndlosMilestone",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server notifies all clients of active wave modifier (Hard mode)
Remotes.WaveModifierActive = {
	name = "WaveModifierActive",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server sends matchmaking status to requesting client
Remotes.MatchmakingStatus = {
	name = "MatchmakingStatus",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Client requests to cancel matchmaking
Remotes.RequestCancelMatch = {
	name = "RequestCancelMatch",
	type = "Event",
	direction = "ClientToServer",
	validate = nil, -- no payload
	cooldown = 1.0,
}

----------------------------------------------------------------------
-- Phase 9: Monetization Remotes
----------------------------------------------------------------------

-- Client requests to open the Robux shop (from HUD button or NPC proximity)
Remotes.OpenRobuxShop = {
	name = "OpenRobuxShop",
	type = "Event",
	direction = "ClientToServer",
	validate = nil,
	cooldown = 1.0,
}

-- Server sends Robux shop data (pack definitions, owned passes) to client
Remotes.RobuxShopData = {
	name = "RobuxShopData",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Client requests to purchase a Developer Product (currency pack)
Remotes.PromptRobuxPurchase = {
	name = "PromptRobuxPurchase",
	type = "Event",
	direction = "ClientToServer",
	validate = t.tuple(t.string), -- productType: "dollars" or "stars"
	cooldown = 0.5,
}

-- Server notifies client of Robux purchase result (success/failure with details)
Remotes.RobuxPurchaseResult = {
	name = "RobuxPurchaseResult",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server notifies client of Game Pass ownership status (for UI updates)
Remotes.GamePassStatus = {
	name = "GamePassStatus",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Client requests to prompt a Game Pass purchase
Remotes.PromptGamePassPurchase = {
	name = "PromptGamePassPurchase",
	type = "Event",
	direction = "ClientToServer",
	validate = t.tuple(t.string), -- passType: "vip" or "2x_currency"
	cooldown = 1.0,
}

----------------------------------------------------------------------
-- Phase 10: Player Systems & Polish Remotes
----------------------------------------------------------------------

-- Client claims daily reward (no args)
Remotes.ClaimDailyReward = {
	name = "ClaimDailyReward",
	type = "Event",
	direction = "ClientToServer",
	validate = nil, -- no arguments
	cooldown = 1.0,
}

-- Server sends daily reward result to client
Remotes.DailyRewardResult = {
	name = "DailyRewardResult",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server sends daily reward status on join
Remotes.DailyRewardStatus = {
	name = "DailyRewardStatus",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Client submits promo code for redemption
Remotes.RedeemCode = {
	name = "RedeemCode",
	type = "Event",
	direction = "ClientToServer",
	validate = t.tuple(t.string),
	cooldown = 1.0,
}

-- Server sends promo code result to client
Remotes.RedeemCodeResult = {
	name = "RedeemCodeResult",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server notifies client of achievement unlock (for popup)
Remotes.AchievementUnlocked = {
	name = "AchievementUnlocked",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Client requests leaderboard data for a category
Remotes.RequestLeaderboard = {
	name = "RequestLeaderboard",
	type = "Event",
	direction = "ClientToServer",
	validate = t.tuple(Validators.isLeaderboardCategory),
	cooldown = 1.0,
}

-- Server sends leaderboard data to client
Remotes.LeaderboardData = {
	name = "LeaderboardData",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Client updates a setting (fire-and-forget persistence)
Remotes.UpdateSettings = {
	name = "UpdateSettings",
	type = "Event",
	direction = "ClientToServer",
	validate = t.tuple(Validators.isSettingsKey, Validators.isSettingsValue),
	cooldown = 0.5,
}

-- Client requests to start the tutorial
Remotes.RequestTutorial = {
	name = "RequestTutorial",
	type = "Event",
	direction = "ClientToServer",
	validate = nil, -- no arguments
	cooldown = 1.0,
}

-- Server sends tutorial state updates to client
Remotes.TutorialState = {
	name = "TutorialState",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server sends NPC dialogue messages to client
Remotes.TutorialDialogue = {
	name = "TutorialDialogue",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server signals tutorial completed to client
Remotes.TutorialComplete = {
	name = "TutorialComplete",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server notifies client of tutorial-specific enemy spawn
Remotes.TutorialEnemySpawned = {
	name = "TutorialEnemySpawned",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Server sends game over data to all clients
Remotes.GameOverData = {
	name = "GameOverData",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Client requests game restart from GameOver state
Remotes.RequestRestart = {
	name = "RequestRestart",
	type = "Event",
	direction = "ClientToServer",
	validate = nil, -- no arguments
	cooldown = 2.0,
}

-- Client requests return to lobby from GameOver state
Remotes.RequestReturnToLobby = {
	name = "RequestReturnToLobby",
	type = "Event",
	direction = "ClientToServer",
	validate = nil, -- no arguments
	cooldown = 2.0,
}

-- Server notifies client of checkpoint saved
Remotes.CheckpointUpdate = {
	name = "CheckpointUpdate",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

-- Client selects start wave for checkpoint resume (lobby only)
Remotes.SelectStartWave = {
	name = "SelectStartWave",
	type = "Event",
	direction = "ClientToServer",
	validate = t.tuple(Validators.isStartWave),
	cooldown = 0.5,
}

-- Server sends available checkpoint waves to client on lobby join
Remotes.LobbyCheckpointInfo = {
	name = "LobbyCheckpointInfo",
	type = "Event",
	direction = "ServerToClient",
	validate = nil,
	cooldown = nil,
}

return Remotes
