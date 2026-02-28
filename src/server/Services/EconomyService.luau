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
	- SpawnStarPickup: Physical Star pickup spawning with magnet, despawn, and collection

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: ECON-01, ECON-02, ECON-03, ECON-04, ECON-05, ECON-06, ECON-07, ECON-09, WEAP-10
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- Forward-declare service references (resolved in OnStart via pcall)
local RemoteService: any = nil
local DataService: any = nil
local WaveService: any = nil
local WeaponService: any = nil
local MonetizationService: any = nil

----------------------------------------------------------------------
-- Module
----------------------------------------------------------------------

local EconomyService = {}

----------------------------------------------------------------------
-- Star Pickup State
----------------------------------------------------------------------

-- Active star Part tracking for cap enforcement and shared Heartbeat iteration
local _activeStars: { Part } = {}
local _activeStarCount: number = 0

-- Per-star metadata keyed by Part reference (claimed guard, connections, value)
local _starMeta: { [Part]: {
	claimed: boolean,
	value: number,
	touchedConn: RBXScriptConnection?,
} } = {}

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization during bootstrap.
	No yielding allowed.
]]
function EconomyService:OnInit()
	-- Initialize Star pickup state
	_activeStars = {}
	_activeStarCount = 0
	_starMeta = {}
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

	ok, WeaponService = pcall(function()
		return require(ServerServices:FindFirstChild("WeaponService"))
	end)
	if not ok then
		WeaponService = nil
	end

	ok, MonetizationService = pcall(function()
		return require(ServerServices:FindFirstChild("MonetizationService"))
	end)
	if not ok then
		MonetizationService = nil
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

	-- Shared Heartbeat for Star magnet movement and pulsing visual
	local MAGNET_RADIUS = GameConfig.ECONOMY.STAR_MAGNET_RADIUS
	local MAGNET_SPEED = GameConfig.ECONOMY.STAR_MAGNET_SPEED

	RunService.Heartbeat:Connect(function(dt: number)
		if _activeStarCount == 0 then
			return
		end

		-- Collect alive player positions once per frame
		local playerPositions: { Vector3 } = {}
		for _, player in Players:GetPlayers() do
			local character = player.Character
			if character then
				local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local humanoid = character:FindFirstChildOfClass("Humanoid")
				if rootPart and humanoid and humanoid.Health > 0 then
					table.insert(playerPositions, rootPart.Position)
				end
			end
		end

		-- Iterate active stars for magnet movement and pulsing
		local clockNow = os.clock()
		for _, star in _activeStars do
			if not star.Parent then
				continue
			end

			local meta = _starMeta[star]
			if meta and meta.claimed then
				continue
			end

			-- Pulsing visual effect: modulate size between 1.3 and 1.7
			local pulse = 1.5 + 0.2 * math.sin(clockNow * 4)
			star.Size = Vector3.new(pulse, pulse, pulse)

			-- Magnet movement: find nearest player within radius
			local starPos = star.Position
			local nearestDist = MAGNET_RADIUS
			local nearestPlayerPos: Vector3? = nil

			for _, pPos in playerPositions do
				local dist = (pPos - starPos).Magnitude
				if dist < nearestDist then
					nearestDist = dist
					nearestPlayerPos = pPos
				end
			end

			if nearestPlayerPos then
				local direction = (nearestPlayerPos :: Vector3) - starPos
				local dist = direction.Magnitude
				if dist > 0.1 then
					local moveAmount = math.min(MAGNET_SPEED * dt, dist)
					star.Position = starPos + direction.Unit * moveAmount
				end
			end
		end
	end)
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

	-- Apply 2x Currency multiplier for gameplay sources (NOT Robux purchases)
	local actualAmount = amount
	if source ~= "RobuxPurchase" then
		if MonetizationService and MonetizationService.Has2xCurrency then
			local has2xOk, has2x = pcall(function()
				return MonetizationService:Has2xCurrency(player)
			end)
			if has2xOk and has2x then
				actualAmount = amount * 2
			end
		end
	end

	local newBalance = 0
	DataService:UpdateData(player, function(data)
		data.dollars = (data.dollars or 0) + actualAmount
		data.stats.totalDollarsEarned = (data.stats.totalDollarsEarned or 0) + actualAmount
		newBalance = data.dollars
	end)

	-- Notify client of updated balance (actualAmount so client shows correct delta)
	if RemoteService then
		RemoteService:FireClient("CurrencyUpdate", player, "dollars", newBalance, actualAmount)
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

	-- Apply 2x Currency multiplier for gameplay sources (NOT Robux purchases)
	local actualAmount = amount
	if source ~= "RobuxPurchase" then
		if MonetizationService and MonetizationService.Has2xCurrency then
			local has2xOk, has2x = pcall(function()
				return MonetizationService:Has2xCurrency(player)
			end)
			if has2xOk and has2x then
				actualAmount = amount * 2
			end
		end
	end

	local newBalance = 0
	DataService:UpdateData(player, function(data)
		data.stars = (data.stars or 0) + actualAmount
		data.stats.totalStarsEarned = (data.stats.totalStarsEarned or 0) + actualAmount
		newBalance = data.stars
	end)

	-- Notify client of updated balance (actualAmount so client shows correct delta)
	if RemoteService then
		RemoteService:FireClient("CurrencyUpdate", player, "stars", newBalance, actualAmount)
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
-- Star Pickup System
----------------------------------------------------------------------

--[[
	_cleanupStar: Remove a Star Part from tracking and destroy it.
	Safe to call multiple times (idempotent).

	@param star Part -- the Star Part to clean up
]]
local function _cleanupStar(star: Part)
	-- Disconnect Touched connection
	local meta = _starMeta[star]
	if meta then
		if meta.touchedConn then
			meta.touchedConn:Disconnect()
			meta.touchedConn = nil
		end
		_starMeta[star] = nil
	end

	-- Remove from _activeStars array
	for i = #_activeStars, 1, -1 do
		if _activeStars[i] == star then
			table.remove(_activeStars, i)
			_activeStarCount = math.max(0, _activeStarCount - 1)
			break
		end
	end

	-- Destroy the Part
	if star.Parent then
		star:Destroy()
	end
end

--[[
	SpawnStarPickup: Create a physical Star pickup Part at a position.
	Server-owned neon Ball with PointLight, first-come-first-serve Touched
	collection, server-side magnet movement, despawn timer, and active cap.

	@param position Vector3 -- base position for the Star (scattered +/- 3 studs)
	@param value number -- Star currency amount awarded on collection
]]
function EconomyService:SpawnStarPickup(position: Vector3, value: number)
	-- Cap enforcement: skip spawn silently if at maximum
	if _activeStarCount >= GameConfig.ECONOMY.MAX_ACTIVE_STARS then
		return
	end

	-- Create the Star Part
	local star = Instance.new("Part")
	star.Name = "StarPickup"
	star.Shape = Enum.PartType.Ball
	star.Size = Vector3.new(1.5, 1.5, 1.5)
	-- Scatter position (+/- 3 studs lateral, float 2 studs above)
	star.Position = position + Vector3.new(
		(math.random() - 0.5) * 6,
		2,
		(math.random() - 0.5) * 6
	)
	star.Anchored = true
	star.CanCollide = false
	star.Material = Enum.Material.Neon
	star.Color = Color3.fromRGB(0, 220, 255) -- Cyan neon (retro-neon art style)
	star.CastShadow = false

	-- PointLight child for glow
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(0, 220, 255)
	light.Brightness = 1.2
	light.Range = 8
	light.Shadows = false
	light.Parent = star

	-- Store value as NumberValue child (for potential future use)
	local valueObj = Instance.new("NumberValue")
	valueObj.Name = "StarValue"
	valueObj.Value = value
	valueObj.Parent = star

	-- Parent to workspace
	star.Parent = workspace

	-- Track in active stars
	table.insert(_activeStars, star)
	_activeStarCount += 1

	-- Create metadata entry with claimed guard
	local meta = {
		claimed = false,
		value = value,
		touchedConn = nil :: RBXScriptConnection?,
	}
	_starMeta[star] = meta

	-- Touched collection: first-come-first-serve with claimed boolean guard
	local self_ref = self
	meta.touchedConn = star.Touched:Connect(function(hitPart: BasePart)
		-- Fast check: already claimed?
		if meta.claimed then
			return
		end

		-- Get player from the touching part's character
		local character = hitPart.Parent
		if not character then return end
		local player = Players:GetPlayerFromCharacter(character)
		if not player then return end

		-- Claim immediately to prevent double-award (Pitfall 2 from research)
		meta.claimed = true

		-- Award Stars via sole gateway
		self_ref:AwardStars(player, value, "FieldPickup")

		-- Get new balance for remote
		local balance = self_ref:GetBalance(player)

		-- Fire StarCollected remote to the collecting player
		if RemoteService then
			RemoteService:FireClient("StarCollected", player, value, balance.stars)
		end

		-- Clean up the Star Part
		_cleanupStar(star)
	end)

	-- Despawn timer: remove after STAR_DESPAWN_TIME seconds if uncollected
	local DESPAWN_TIME = GameConfig.ECONOMY.STAR_DESPAWN_TIME
	task.delay(DESPAWN_TIME, function()
		if not meta.claimed and star.Parent then
			_cleanupStar(star)
		end
	end)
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

	-- 9. Refresh weapon model visual if the upgraded weapon is currently equipped
	if WeaponService and WeaponService.GetEquippedWeaponId then
		local equippedId = WeaponService:GetEquippedWeaponId(player)
		if equippedId == weaponId then
			-- Re-attach weapon model to apply updated tier visuals (visible to all players)
			if WeaponService._attachWeaponModel then
				WeaponService:_attachWeaponModel(player, weaponId)
			end
		end
	end

	-- 10. Fire success result with new tier
	if RemoteService then
		RemoteService:FireClient("PurchaseResult", player, "upgrade", weaponId, true,
			statName .. " upgraded to tier " .. tostring(nextTier))
	end
end

return EconomyService
