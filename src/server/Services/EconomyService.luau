--!strict
--[[
	EconomyService.luau
	Sole currency mutation gateway for Galactic Defenders.

	ALL Dollar and Star balance changes MUST go through this service.
	No other service directly writes data.dollars or data.stars.

	Provides:
	- AwardDollars/AwardStars: Add currency with source tracking
	- SpendDollars/SpendStars: Deduct currency with balance validation
	- GetBalance: Read current balances
	- HandlePurchaseWeapon: Full weapon purchase flow (validation, deduction, grant)
	- HandlePurchaseUpgrade: Full upgrade purchase flow (validation, deduction, apply)

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: ECON-01, ECON-02, ECON-03, ECON-07, ECON-09, WEAP-10
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- Forward-declare service references (resolved in OnStart via pcall)
local RemoteService: any = nil
local DataService: any = nil
local WaveService: any = nil

----------------------------------------------------------------------
-- Module
----------------------------------------------------------------------

local EconomyService = {}

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization during bootstrap.
	No yielding allowed.
]]
function EconomyService:OnInit()
	-- No state needed at init; service refs resolved in OnStart
end

--[[
	OnStart: Async startup after all services initialized.
	Resolves service references, registers remote handlers for purchases.
]]
function EconomyService:OnStart()
	-- Resolve service references via pcall (lazy resolution pattern)
	local ServerServices = script.Parent
	local ok

	ok, DataService = pcall(function()
		return require(ServerServices:FindFirstChild("DataService"))
	end)
	if not ok then
		warn("[EconomyService] DataService not found -- currency persistence disabled")
		DataService = nil
	end

	ok, RemoteService = pcall(function()
		return require(ServerServices:FindFirstChild("RemoteService"))
	end)
	if not ok then
		warn("[EconomyService] RemoteService not found -- client notifications disabled")
		RemoteService = nil
	end

	ok, WaveService = pcall(function()
		return require(ServerServices:FindFirstChild("WaveService"))
	end)
	if not ok then
		WaveService = nil
	end

	-- Register purchase remote handlers
	if RemoteService then
		RemoteService:RegisterHandler("PurchaseWeapon", function(player: Player, weaponId: string)
			self:HandlePurchaseWeapon(player, weaponId)
		end)

		RemoteService:RegisterHandler("PurchaseUpgrade", function(player: Player, weaponId: string, statName: string)
			self:HandlePurchaseUpgrade(player, weaponId, statName)
		end)
	end
end

----------------------------------------------------------------------
-- Currency Mutation API (sole gateway)
----------------------------------------------------------------------

--[[
	AwardDollars: Add dollars to a player's balance.
	Fires CurrencyUpdate remote to client. Tracks totalDollarsEarned.

	@param player Player
	@param amount number -- positive dollar amount
	@param source string -- earning source for analytics ("Kill", "BossKill", "WaveBonus", "BossLoot")
]]
function EconomyService:AwardDollars(player: Player, amount: number, source: string)
	if amount <= 0 then return end
	if not DataService then return end

	local newBalance = 0
	DataService:UpdateData(player, function(data)
		data.dollars = (data.dollars or 0) + amount
		data.stats.totalDollarsEarned = (data.stats.totalDollarsEarned or 0) + amount
		newBalance = data.dollars
	end)

	-- Notify client of updated balance
	if RemoteService then
		RemoteService:FireClient("CurrencyUpdate", player, "dollars", newBalance, amount)
	end
end

--[[
	AwardStars: Add stars to a player's balance.
	Fires CurrencyUpdate remote to client. Tracks totalStarsEarned.

	@param player Player
	@param amount number -- positive star amount
	@param source string -- earning source for analytics
]]
function EconomyService:AwardStars(player: Player, amount: number, source: string)
	if amount <= 0 then return end
	if not DataService then return end

	local newBalance = 0
	DataService:UpdateData(player, function(data)
		data.stars = (data.stars or 0) + amount
		data.stats.totalStarsEarned = (data.stats.totalStarsEarned or 0) + amount
		newBalance = data.stars
	end)

	-- Notify client of updated balance
	if RemoteService then
		RemoteService:FireClient("CurrencyUpdate", player, "stars", newBalance, amount)
	end
end

--[[
	SpendDollars: Deduct dollars from a player's balance.
	Returns false if insufficient funds. Fires CurrencyUpdate on success.

	@param player Player
	@param amount number -- positive dollar amount to deduct
	@return boolean -- true if successful, false if insufficient
]]
function EconomyService:SpendDollars(player: Player, amount: number): boolean
	if amount <= 0 then return true end
	if not DataService then return false end

	local success = false
	local newBalance = 0

	DataService:UpdateData(player, function(data)
		if (data.dollars or 0) >= amount then
			data.dollars = data.dollars - amount
			newBalance = data.dollars
			success = true
		end
	end)

	if success and RemoteService then
		RemoteService:FireClient("CurrencyUpdate", player, "dollars", newBalance, -amount)
	end

	return success
end

--[[
	SpendStars: Deduct stars from a player's balance.
	Returns false if insufficient funds. Fires CurrencyUpdate on success.

	@param player Player
	@param amount number -- positive star amount to deduct
	@return boolean -- true if successful, false if insufficient
]]
function EconomyService:SpendStars(player: Player, amount: number): boolean
	if amount <= 0 then return true end
	if not DataService then return false end

	local success = false
	local newBalance = 0

	DataService:UpdateData(player, function(data)
		if (data.stars or 0) >= amount then
			data.stars = data.stars - amount
			newBalance = data.stars
			success = true
		end
	end)

	if success and RemoteService then
		RemoteService:FireClient("CurrencyUpdate", player, "stars", newBalance, -amount)
	end

	return success
end

--[[
	GetBalance: Returns the current dollar and star balances for a player.

	@param player Player
	@return { dollars: number, stars: number }
]]
function EconomyService:GetBalance(player: Player): { dollars: number, stars: number }
	if not DataService then
		return { dollars = 0, stars = 0 }
	end

	local data = DataService:GetData(player)
	if not data then
		return { dollars = 0, stars = 0 }
	end

	return { dollars = data.dollars or 0, stars = data.stars or 0 }
end

----------------------------------------------------------------------
-- Purchase Handlers
----------------------------------------------------------------------

--[[
	HandlePurchaseWeapon: Full weapon purchase flow.
	Validates: game state (Intermission/Idle only), weapon exists and has price,
	player doesn't already own weapon, sufficient balance.

	@param player Player
	@param weaponId string
]]
function EconomyService:HandlePurchaseWeapon(player: Player, weaponId: string)
	-- 1. Check game state is Intermission or Idle (shop only during intermission)
	if WaveService and WaveService.GetState then
		local gameState = WaveService:GetState()
		if gameState ~= "Intermission" and gameState ~= "Idle" then
			if RemoteService then
				RemoteService:FireClient("PurchaseResult", player, "weapon", weaponId, false, "Shop only available during intermission")
			end
			return
		end
	end

	-- 2. Check weapon price exists and is > 0 (free weapons can't be "purchased")
	local price = GameConfig.ECONOMY.WEAPON_PRICES[weaponId]
	if price == nil then
		if RemoteService then
			RemoteService:FireClient("PurchaseResult", player, "weapon", weaponId, false, "Unknown weapon")
		end
		return
	end
	if price <= 0 then
		if RemoteService then
			RemoteService:FireClient("PurchaseResult", player, "weapon", weaponId, false, "Weapon is free")
		end
		return
	end

	-- 3. Check player doesn't already own the weapon
	if not DataService then return end
	local data = DataService:GetData(player)
	if not data then return end

	for _, entry in data.weapons do
		if entry.weaponId == weaponId then
			if RemoteService then
				RemoteService:FireClient("PurchaseResult", player, "weapon", weaponId, false, "Already owned")
			end
			return
		end
	end

	-- 4. Attempt to spend dollars
	local spent = self:SpendDollars(player, price)
	if not spent then
		if RemoteService then
			RemoteService:FireClient("PurchaseResult", player, "weapon", weaponId, false, "Insufficient dollars")
		end
		return
	end

	-- 5. Add weapon entry to data.weapons (same WeaponEntry shape as PlayerTemplate)
	DataService:UpdateData(player, function(d)
		table.insert(d.weapons, {
			weaponId = weaponId,
			upgradeTier = 0,
			damageUpgrade = 0,
			fireRateUpgrade = 0,
			rangeUpgrade = 0,
			skin = nil,
			attachments = {},
		})
	end)

	-- 6. Fire success result
	if RemoteService then
		RemoteService:FireClient("PurchaseResult", player, "weapon", weaponId, true, "Weapon purchased!")
	end
end

--[[
	HandlePurchaseUpgrade: Full upgrade purchase flow.
	Validates: game state (Intermission/Idle only), stat name valid,
	player owns the weapon, tier < MAX_UPGRADE_TIER, sufficient balance.

	@param player Player
	@param weaponId string
	@param statName string -- "damage", "fireRate", or "range"
]]
function EconomyService:HandlePurchaseUpgrade(player: Player, weaponId: string, statName: string)
	-- 1. Check game state is Intermission or Idle
	if WaveService and WaveService.GetState then
		local gameState = WaveService:GetState()
		if gameState ~= "Intermission" and gameState ~= "Idle" then
			if RemoteService then
				RemoteService:FireClient("PurchaseResult", player, "upgrade", weaponId, false, "Shop only available during intermission")
			end
			return
		end
	end

	-- 2. Validate statName
	if statName ~= "damage" and statName ~= "fireRate" and statName ~= "range" then
		if RemoteService then
			RemoteService:FireClient("PurchaseResult", player, "upgrade", weaponId, false, "Invalid stat name")
		end
		return
	end

	-- 3. Check player owns the weapon
	if not DataService then return end
	local data = DataService:GetData(player)
	if not data then return end

	local weaponEntry = nil
	local weaponIndex = nil
	for i, entry in data.weapons do
		if entry.weaponId == weaponId then
			weaponEntry = entry
			weaponIndex = i
			break
		end
	end

	if not weaponEntry then
		if RemoteService then
			RemoteService:FireClient("PurchaseResult", player, "upgrade", weaponId, false, "Weapon not owned")
		end
		return
	end

	-- 4. Read current upgrade tier for that stat
	local upgradeField = statName .. "Upgrade" -- "damageUpgrade", "fireRateUpgrade", "rangeUpgrade"
	local currentTier = (weaponEntry :: any)[upgradeField] or 0

	-- 5. Check tier < MAX_UPGRADE_TIER
	local maxTier = GameConfig.ECONOMY.MAX_UPGRADE_TIER
	if currentTier >= maxTier then
		if RemoteService then
			RemoteService:FireClient("PurchaseResult", player, "upgrade", weaponId, false, "Already at max tier")
		end
		return
	end

	-- 6. Calculate cost from UPGRADE_COSTS for next tier
	local nextTier = currentTier + 1
	local tierKey = "TIER_" .. tostring(nextTier)
	local cost = GameConfig.ECONOMY.UPGRADE_COSTS[tierKey]
	if not cost then
		warn("[EconomyService] Unknown upgrade tier cost: " .. tierKey)
		return
	end

	-- 7. Attempt to spend dollars
	local spent = self:SpendDollars(player, cost)
	if not spent then
		if RemoteService then
			RemoteService:FireClient("PurchaseResult", player, "upgrade", weaponId, false, "Insufficient dollars")
		end
		return
	end

	-- 8. Increment the upgrade field in DataService
	DataService:UpdateData(player, function(d)
		for _, entry in d.weapons do
			if entry.weaponId == weaponId then
				(entry :: any)[upgradeField] = currentTier + 1
				break
			end
		end
	end)

	-- 9. Fire success result with new tier
	if RemoteService then
		RemoteService:FireClient("PurchaseResult", player, "upgrade", weaponId, true,
			statName .. " upgraded to tier " .. tostring(nextTier))
	end
end

return EconomyService
