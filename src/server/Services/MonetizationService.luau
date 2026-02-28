--!strict
--[[
	MonetizationService.luau
	Server-side monetization infrastructure for Galactic Defenders.

	Manages Robux transactions via ProcessReceipt with idempotent purchaseIdCache,
	Game Pass ownership caching (VIP, 2x Currency), VIP perk application (cosmetic
	Highlight + nametag, faster respawn via CombatService), and remote handlers for
	the Robux shop client UI.

	ProcessReceipt is assigned exactly ONCE in OnStart after all services are resolved.
	Product handlers dispatch to EconomyService (sole currency gateway) with source
	"RobuxPurchase" to distinguish from gameplay-earned currency.

	Public API:
	- HasGamePass(player, passId) -> boolean
	- Has2xCurrency(player) -> boolean
	- IsVIP(player) -> boolean

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: MNTZ-01 (Robux shop), MNTZ-02 (currency packs), MNTZ-03 (Game Passes),
	MNTZ-04 (2x currency), MNTZ-05 (VIP perks), MNTZ-06 (no pay-to-win)
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- Forward-declare service references (resolved lazily in OnStart via pcall)
local DataService: any = nil
local EconomyService: any = nil
local RemoteService: any = nil

-- Enum constants for ProcessReceipt return values
local PurchaseGranted = Enum.ProductPurchaseDecision.PurchaseGranted
local NotProcessedYet = Enum.ProductPurchaseDecision.NotProcessedYet

----------------------------------------------------------------------
-- Module
----------------------------------------------------------------------

local MonetizationService = {}

----------------------------------------------------------------------
-- Internal State
----------------------------------------------------------------------

-- Game Pass ownership cache: passId -> { userId -> owned }
MonetizationService._gamePassCache = {} :: { [number]: { [number]: boolean } }

-- Product handler functions: productId -> handler(player, data)
MonetizationService._productHandlers = {} :: { [number]: (Player, any) -> () }

-- VIP CharacterAdded connections for cleanup: userId -> RBXScriptConnection
MonetizationService._vipConnections = {} :: { [number]: RBXScriptConnection }

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization during bootstrap.
	No yielding allowed.
]]
function MonetizationService:OnInit()
	self._gamePassCache = {}
	self._productHandlers = {}
	self._vipConnections = {}
end

--[[
	OnStart: Async startup after all services initialized.
	Resolves service references, registers product handlers, sets ProcessReceipt callback,
	wires PlayerAdded for Game Pass checks, and registers remote handlers.
]]
function MonetizationService:OnStart()
	-- 1. Resolve service references via pcall (lazy resolution pattern)
	local ServerServices = script.Parent
	local ok

	ok, DataService = pcall(function()
		return require(ServerServices:FindFirstChild("DataService"))
	end)
	if not ok then
		warn("[MonetizationService] DataService not found -- persistence disabled")
		DataService = nil
	end

	ok, EconomyService = pcall(function()
		return require(ServerServices:FindFirstChild("EconomyService"))
	end)
	if not ok then
		warn("[MonetizationService] EconomyService not found -- currency grants disabled")
		EconomyService = nil
	end

	ok, RemoteService = pcall(function()
		return require(ServerServices:FindFirstChild("RemoteService"))
	end)
	if not ok then
		warn("[MonetizationService] RemoteService not found -- client notifications disabled")
		RemoteService = nil
	end

	-- 2. Register product handlers for each currency pack
	local monetConfig = GameConfig.MONETIZATION

	for _, pack in monetConfig.DOLLAR_PACKS do
		if pack.productId ~= 0 then
			self._productHandlers[pack.productId] = function(player: Player, _data: any)
				if EconomyService then
					EconomyService:AwardDollars(player, pack.amount, "RobuxPurchase")
				end
			end
		end
	end

	for _, pack in monetConfig.STAR_PACKS do
		if pack.productId ~= 0 then
			self._productHandlers[pack.productId] = function(player: Player, _data: any)
				if EconomyService then
					EconomyService:AwardStars(player, pack.amount, "RobuxPurchase")
				end
			end
		end
	end

	-- 3. Set ProcessReceipt callback (exactly ONCE, in OnStart after all services ready)
	MarketplaceService.ProcessReceipt = function(receiptInfo: any)
		return self:_processReceipt(receiptInfo)
	end

	-- 4. Wire PlayerAdded for Game Pass checks
	Players.PlayerAdded:Connect(function(player: Player)
		self:_checkGamePasses(player)
	end)

	-- Process existing players (late-start safety)
	for _, player in Players:GetPlayers() do
		task.spawn(function()
			self:_checkGamePasses(player)
		end)
	end

	-- 5. Wire PromptGamePassPurchaseFinished for mid-session purchases
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, wasPurchased: boolean)
		if wasPurchased then
			-- Update cache
			if not self._gamePassCache[passId] then
				self._gamePassCache[passId] = {}
			end
			self._gamePassCache[passId][player.UserId] = true

			-- Apply perks
			self:_applyGamePassPerks(player, passId)

			-- Notify client of updated pass status
			if RemoteService then
				RemoteService:FireClient("GamePassStatus", player, self:_getPassStatusMap(player))
			end
		end
	end)

	-- 6. Clean up VIP connections on player leave
	Players.PlayerRemoving:Connect(function(player: Player)
		local conn = self._vipConnections[player.UserId]
		if conn then
			conn:Disconnect()
			self._vipConnections[player.UserId] = nil
		end

		-- Clear from Game Pass cache
		for passId, userMap in self._gamePassCache do
			userMap[player.UserId] = nil
		end
	end)

	-- 7. Register remote handlers
	if RemoteService then
		-- OpenRobuxShop: send shop data back to client
		RemoteService:RegisterHandler("OpenRobuxShop", function(player: Player)
			self:_sendShopData(player)
		end)

		-- PromptRobuxPurchase: look up productId and prompt via MarketplaceService
		RemoteService:RegisterHandler("PromptRobuxPurchase", function(player: Player, productType: string)
			self:_handlePromptRobuxPurchase(player, productType)
		end)

		-- PromptGamePassPurchase: look up passId and prompt via MarketplaceService
		RemoteService:RegisterHandler("PromptGamePassPurchase", function(player: Player, passType: string)
			self:_handlePromptGamePassPurchase(player, passType)
		end)
	end
end

----------------------------------------------------------------------
-- ProcessReceipt (Idempotent)
----------------------------------------------------------------------

--[[
	_processReceipt: ProcessReceipt callback implementation.
	Follows Pattern 1 from research: check player -> wait for data -> idempotency check
	-> find handler -> grant product -> record PurchaseId -> return PurchaseGranted.
]]
function MonetizationService:_processReceipt(receiptInfo: any): Enum.ProductPurchaseDecision
	-- Get player from UserId
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then
		return NotProcessedYet
	end

	-- Wait for player data (up to 30s with 0.5s intervals)
	if not DataService then
		return NotProcessedYet
	end

	local data, attempts = nil :: any, 0
	while not data and attempts < 60 do
		data = DataService:GetData(player)
		if not data then
			task.wait(0.5)
			attempts += 1
		end
	end
	if not data then
		return NotProcessedYet
	end

	-- Idempotency: check purchaseIdCache for duplicate receipt
	local purchaseIdStr = tostring(receiptInfo.PurchaseId)
	for _, cachedId in data.purchaseIdCache do
		if cachedId == purchaseIdStr then
			return PurchaseGranted -- Already processed, safe to acknowledge
		end
	end

	-- Find product handler
	local handler = self._productHandlers[receiptInfo.ProductId]
	if not handler then
		warn("[MonetizationService] Unknown product: " .. tostring(receiptInfo.ProductId))
		return NotProcessedYet
	end

	-- Grant product via handler (delegates to EconomyService)
	local grantOk, grantErr = pcall(handler, player, data)
	if not grantOk then
		warn("[MonetizationService] Handler error: " .. tostring(grantErr))
		return NotProcessedYet
	end

	-- Record PurchaseId in cache (FIFO bounded to PURCHASE_ID_CACHE_SIZE)
	DataService:UpdateData(player, function(d: any)
		table.insert(d.purchaseIdCache, purchaseIdStr)
		while #d.purchaseIdCache > GameConfig.MONETIZATION.PURCHASE_ID_CACHE_SIZE do
			table.remove(d.purchaseIdCache, 1)
		end
		-- Log in purchaseLog
		table.insert(d.purchaseLog, {
			productId = tostring(receiptInfo.ProductId),
			timestamp = os.time(),
			amount = receiptInfo.CurrencySpent or 0,
		})
	end)

	-- Notify client of purchase success
	if RemoteService then
		RemoteService:FireClient("RobuxPurchaseResult", player, true, tostring(receiptInfo.ProductId))
	end

	return PurchaseGranted
end

----------------------------------------------------------------------
-- Game Pass API (Public)
----------------------------------------------------------------------

--[[
	HasGamePass: Check if a player owns a Game Pass.
	First checks cache, then falls back to UserOwnsGamePassAsync with pcall.

	@param player Player
	@param passId number -- Game Pass asset ID
	@return boolean -- true if player owns the pass
]]
function MonetizationService:HasGamePass(player: Player, passId: number): boolean
	-- Skip placeholder IDs
	if passId == 0 then
		return false
	end

	-- Check cache first
	local userMap = self._gamePassCache[passId]
	if userMap and userMap[player.UserId] ~= nil then
		return userMap[player.UserId]
	end

	-- Fallback: query MarketplaceService (with pcall for error safety)
	local ok, result = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
	end)
	if ok then
		-- Cache the result
		if not self._gamePassCache[passId] then
			self._gamePassCache[passId] = {}
		end
		self._gamePassCache[passId][player.UserId] = result
		return result
	end

	return false
end

--[[
	Has2xCurrency: Check if a player owns the 2x Currency Game Pass.
	Delegates to HasGamePass with CURRENCY_2X_PASS_ID.

	@param player Player
	@return boolean
]]
function MonetizationService:Has2xCurrency(player: Player): boolean
	return self:HasGamePass(player, GameConfig.MONETIZATION.CURRENCY_2X_PASS_ID)
end

--[[
	IsVIP: Check if a player owns the VIP Game Pass.
	Delegates to HasGamePass with VIP_PASS_ID.

	@param player Player
	@return boolean
]]
function MonetizationService:IsVIP(player: Player): boolean
	return self:HasGamePass(player, GameConfig.MONETIZATION.VIP_PASS_ID)
end

----------------------------------------------------------------------
-- Game Pass Internal
----------------------------------------------------------------------

--[[
	_checkGamePasses: Check and cache Game Pass ownership for a player on join.
	Fires GamePassStatus remote to client with ownership map.
	Applies perks for owned passes.
]]
function MonetizationService:_checkGamePasses(player: Player)
	local monetConfig = GameConfig.MONETIZATION

	-- Check VIP pass
	if monetConfig.VIP_PASS_ID ~= 0 then
		local vipOk, vipOwned = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, monetConfig.VIP_PASS_ID)
		end)
		if vipOk then
			if not self._gamePassCache[monetConfig.VIP_PASS_ID] then
				self._gamePassCache[monetConfig.VIP_PASS_ID] = {}
			end
			self._gamePassCache[monetConfig.VIP_PASS_ID][player.UserId] = vipOwned

			if vipOwned then
				self:_applyGamePassPerks(player, monetConfig.VIP_PASS_ID)
			end
		end
	end

	-- Check 2x Currency pass
	if monetConfig.CURRENCY_2X_PASS_ID ~= 0 then
		local currOk, currOwned = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, monetConfig.CURRENCY_2X_PASS_ID)
		end)
		if currOk then
			if not self._gamePassCache[monetConfig.CURRENCY_2X_PASS_ID] then
				self._gamePassCache[monetConfig.CURRENCY_2X_PASS_ID] = {}
			end
			self._gamePassCache[monetConfig.CURRENCY_2X_PASS_ID][player.UserId] = currOwned
		end
	end

	-- Fire GamePassStatus remote to client with ownership map
	if RemoteService then
		RemoteService:FireClient("GamePassStatus", player, self:_getPassStatusMap(player))
	end
end

--[[
	_getPassStatusMap: Build a map of pass ownership for the client UI.

	@param player Player
	@return { vip: boolean, currency_2x: boolean }
]]
function MonetizationService:_getPassStatusMap(player: Player): { [string]: boolean }
	return {
		vip = self:IsVIP(player),
		currency_2x = self:Has2xCurrency(player),
	}
end

--[[
	_applyGamePassPerks: Apply cosmetic/convenience perks for a Game Pass.
	Currently handles VIP: gold Highlight glow + [VIP] nametag BillboardGui.
	Listens for CharacterAdded to re-apply on respawn.
]]
function MonetizationService:_applyGamePassPerks(player: Player, passId: number)
	local monetConfig = GameConfig.MONETIZATION

	if passId == monetConfig.VIP_PASS_ID then
		-- Apply VIP cosmetics to current character
		if player.Character then
			self:_applyVIPCosmetics(player.Character)
		end

		-- Disconnect any previous VIP connection for this player
		local existingConn = self._vipConnections[player.UserId]
		if existingConn then
			existingConn:Disconnect()
		end

		-- Listen for CharacterAdded to re-apply on respawn
		self._vipConnections[player.UserId] = player.CharacterAdded:Connect(function(character: Model)
			-- Brief delay to let character fully load
			task.wait(0.1)
			self:_applyVIPCosmetics(character)
		end)
	end
end

--[[
	_applyVIPCosmetics: Apply VIP Highlight glow and [VIP] nametag to a character.

	@param character Model -- The player's character model
]]
function MonetizationService:_applyVIPCosmetics(character: Model)
	-- VIP Highlight (gold/magenta glow)
	if not character:FindFirstChild("VIPHighlight") then
		local highlight = Instance.new("Highlight")
		highlight.Name = "VIPHighlight"
		highlight.FillColor = Color3.fromRGB(255, 200, 0) -- Gold fill
		highlight.OutlineColor = Color3.fromRGB(255, 0, 180) -- Magenta outline
		highlight.FillTransparency = 0.7
		highlight.OutlineTransparency = 0.3
		highlight.Adornee = character
		highlight.Parent = character
	end

	-- VIP Nametag BillboardGui
	local head = character:FindFirstChild("Head")
	if head and not head:FindFirstChild("VIPNametag") then
		local billboard = Instance.new("BillboardGui")
		billboard.Name = "VIPNametag"
		billboard.Adornee = head
		billboard.Size = UDim2.new(0, 100, 0, 30)
		billboard.StudsOffset = Vector3.new(0, 2.5, 0)
		billboard.AlwaysOnTop = false
		billboard.Parent = head

		local label = Instance.new("TextLabel")
		label.Name = "VIPLabel"
		label.Size = UDim2.new(1, 0, 1, 0)
		label.BackgroundTransparency = 1
		label.Text = "[VIP]"
		label.TextColor3 = Color3.fromRGB(255, 200, 0) -- Gold
		label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
		label.TextStrokeTransparency = 0.5
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.Parent = billboard
	end
end

----------------------------------------------------------------------
-- Remote Handlers
----------------------------------------------------------------------

--[[
	_sendShopData: Send Robux shop data to a player (pack definitions, owned passes).
]]
function MonetizationService:_sendShopData(player: Player)
	local monetConfig = GameConfig.MONETIZATION

	local shopData = {
		dollarPacks = monetConfig.DOLLAR_PACKS,
		starPacks = monetConfig.STAR_PACKS,
		passes = {
			vip = {
				passId = monetConfig.VIP_PASS_ID,
				owned = self:IsVIP(player),
			},
			currency_2x = {
				passId = monetConfig.CURRENCY_2X_PASS_ID,
				owned = self:Has2xCurrency(player),
			},
		},
	}

	if RemoteService then
		RemoteService:FireClient("RobuxShopData", player, shopData)
	end
end

--[[
	_handlePromptRobuxPurchase: Look up productId from pack type/index
	and prompt the native Roblox purchase dialog.

	@param player Player
	@param productType string -- "dollars" or "stars"
]]
function MonetizationService:_handlePromptRobuxPurchase(player: Player, productType: string)
	local monetConfig = GameConfig.MONETIZATION
	local packs

	if productType == "dollars" then
		packs = monetConfig.DOLLAR_PACKS
	elseif productType == "stars" then
		packs = monetConfig.STAR_PACKS
	else
		warn("[MonetizationService] Unknown product type: " .. tostring(productType))
		return
	end

	-- Find the first pack with a valid productId (non-zero)
	-- Note: In Plan 02, the client will send a specific pack index.
	-- For now, prompt the first available pack as a fallback.
	for _, pack in packs do
		if pack.productId ~= 0 then
			local promptOk, promptErr = pcall(function()
				MarketplaceService:PromptProductPurchase(player, pack.productId)
			end)
			if not promptOk then
				warn("[MonetizationService] PromptProductPurchase error: " .. tostring(promptErr))
			end
			return
		end
	end

	warn("[MonetizationService] No valid productId found for type: " .. productType)
end

--[[
	_handlePromptGamePassPurchase: Look up passId from pass type
	and prompt the native Roblox Game Pass purchase dialog.

	@param player Player
	@param passType string -- "vip" or "2x_currency"
]]
function MonetizationService:_handlePromptGamePassPurchase(player: Player, passType: string)
	local monetConfig = GameConfig.MONETIZATION
	local passId

	if passType == "vip" then
		passId = monetConfig.VIP_PASS_ID
	elseif passType == "2x_currency" then
		passId = monetConfig.CURRENCY_2X_PASS_ID
	else
		warn("[MonetizationService] Unknown pass type: " .. tostring(passType))
		return
	end

	-- Skip placeholder IDs
	if passId == 0 then
		warn("[MonetizationService] Pass ID is placeholder (0) for type: " .. passType)
		return
	end

	-- Check if player already owns the pass
	if self:HasGamePass(player, passId) then
		if RemoteService then
			RemoteService:FireClient("RobuxPurchaseResult", player, false, "Already owned")
		end
		return
	end

	local promptOk, promptErr = pcall(function()
		MarketplaceService:PromptGamePassPurchase(player, passId)
	end)
	if not promptOk then
		warn("[MonetizationService] PromptGamePassPurchase error: " .. tostring(promptErr))
	end
end

return MonetizationService
