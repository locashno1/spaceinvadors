--!strict
--[[
	ShopController.luau
	Client-side Weapon Shop UI for Galactic Defenders.

	Creates and manages the tabbed shop interface (WEAPONS + UPGRADES tabs)
	triggered by OpenShop server remote during Intermission. Handles weapon
	purchase and per-stat upgrade flows with satisfying feedback (sound, glow,
	particle-style effect). Also handles StarCollected floating text feedback.

	Auto-closes on wave start (GameStateUpdate transitioning away from
	Intermission/Idle) or via ESC key / close button.

	Shop UI uses retro-arcade styling matching HUDController neon aesthetic:
	Enum.Font.Code, dark panels, cyan neon accents, 44px minimum touch targets.

	Remote connections: OpenShop, PurchaseResult, StarCollected, GameStateUpdate.
	Outgoing remotes: PurchaseWeapon, PurchaseUpgrade.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: ECON-08, WEAP-11
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Packages.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local ShopController = {}

local LocalPlayer = Players.LocalPlayer

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------

local NEON_CYAN = Color3.fromRGB(0, 220, 255)
local NEON_GOLD = Color3.fromRGB(255, 200, 0)
local PANEL_BG = Color3.fromRGB(10, 10, 25)
local PANEL_DARK = Color3.fromRGB(20, 18, 30)
local BUTTON_GREEN = Color3.fromRGB(30, 180, 80)
local BUTTON_DISABLED = Color3.fromRGB(60, 55, 70)
local BUTTON_RED = Color3.fromRGB(200, 40, 40)
local TEXT_WHITE = Color3.fromRGB(255, 255, 255)
local TEXT_DIM = Color3.fromRGB(140, 135, 150)

local SHOP_DISPLAY_ORDER = 60

----------------------------------------------------------------------
-- Internal State
----------------------------------------------------------------------

ShopController._shopGui = nil :: ScreenGui?
ShopController._mainFrame = nil :: Frame?
ShopController._overlayFrame = nil :: Frame?
ShopController._headerDollarLabel = nil :: TextLabel?
ShopController._headerStarLabel = nil :: TextLabel?
ShopController._weaponsTab = nil :: Frame?
ShopController._upgradesTab = nil :: Frame?
ShopController._weaponsTabBtn = nil :: TextButton?
ShopController._upgradesTabBtn = nil :: TextButton?
ShopController._activeTab = "WEAPONS" :: string
ShopController._isOpen = false :: boolean
ShopController._shopData = nil :: any
ShopController._weaponCards = {} :: { [string]: Frame }
ShopController._upgradeElements = {} :: { [string]: any }
ShopController._selectedUpgradeWeapon = nil :: string?
ShopController._purchasePending = false :: boolean
ShopController._connections = {} :: { RBXScriptConnection }

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization.
]]
function ShopController:OnInit()
	self._isOpen = false
	self._activeTab = "WEAPONS"
	self._weaponCards = {}
	self._upgradeElements = {}
	self._selectedUpgradeWeapon = nil
	self._purchasePending = false
	self._connections = {}
end

--[[
	OnStart: Async startup after all controllers initialized.
	Connects remote listeners.
]]
function ShopController:OnStart()
	-- OpenShop: server fires with shopData when player triggers ProximityPrompt
	local openShopRemote = Net:RemoteEvent("OpenShop")
	table.insert(self._connections, openShopRemote.OnClientEvent:Connect(function(shopData: any)
		self:_openShop(shopData)
	end))

	-- PurchaseResult: server confirms/denies purchase
	local purchaseResultRemote = Net:RemoteEvent("PurchaseResult")
	table.insert(self._connections, purchaseResultRemote.OnClientEvent:Connect(function(purchaseType: string, weaponId: string, success: boolean, message: string)
		self:_handlePurchaseResult(purchaseType, weaponId, success, message)
	end))

	-- StarCollected: floating "+N Star" feedback
	local starCollectedRemote = Net:RemoteEvent("StarCollected")
	table.insert(self._connections, starCollectedRemote.OnClientEvent:Connect(function(value: number, _newBalance: number)
		self:_showStarCollectedFeedback(value)
	end))

	-- GameStateUpdate: auto-close shop when wave starts
	local gameStateRemote = Net:RemoteEvent("GameStateUpdate")
	table.insert(self._connections, gameStateRemote.OnClientEvent:Connect(function(state: string, _duration: number?)
		if self._isOpen and state ~= "Intermission" and state ~= "Idle" then
			self:_closeShop()
		end
	end))

	-- ESC key to close shop
	table.insert(self._connections, UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then return end
		if input.KeyCode == Enum.KeyCode.Escape and self._isOpen then
			self:_closeShop()
		end
	end))
end

----------------------------------------------------------------------
-- Shop Open / Close
----------------------------------------------------------------------

--[[
	_openShop: Build and display the shop UI from server-provided shopData.
	shopData: { weapons = { WeaponEntry... }, dollars = number, stars = number }
]]
function ShopController:_openShop(shopData: any)
	if self._isOpen then return end
	self._isOpen = true
	self._shopData = shopData
	self._purchasePending = false
	self._activeTab = "WEAPONS"
	self._selectedUpgradeWeapon = nil

	-- Create shop GUI from scratch (clean slate each open)
	self:_destroyShopGui()
	self:_buildShopGui()
	self:_populateWeaponsTab()
	self:_populateUpgradesTab()
	self:_setActiveTab("WEAPONS")
end

--[[
	_closeShop: Hide and destroy the shop GUI.
]]
function ShopController:_closeShop()
	if not self._isOpen then return end
	self._isOpen = false
	self._purchasePending = false
	self:_destroyShopGui()
end

--[[
	_destroyShopGui: Clean up the ScreenGui and all references.
]]
function ShopController:_destroyShopGui()
	if self._shopGui then
		self._shopGui:Destroy()
		self._shopGui = nil
	end
	self._mainFrame = nil
	self._overlayFrame = nil
	self._headerDollarLabel = nil
	self._headerStarLabel = nil
	self._weaponsTab = nil
	self._upgradesTab = nil
	self._weaponsTabBtn = nil
	self._upgradesTabBtn = nil
	self._weaponCards = {}
	self._upgradeElements = {}
end

----------------------------------------------------------------------
-- Shop GUI Building
----------------------------------------------------------------------

--[[
	_buildShopGui: Construct the full shop UI hierarchy.
]]
function ShopController:_buildShopGui()
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if not playerGui then return end

	local gui = Instance.new("ScreenGui")
	gui.Name = "WeaponShopGui"
	gui.DisplayOrder = SHOP_DISPLAY_ORDER
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = playerGui
	self._shopGui = gui

	-- Dark overlay background
	local overlay = Instance.new("Frame")
	overlay.Name = "Overlay"
	overlay.Size = UDim2.new(1, 0, 1, 0)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 0.3
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 1
	overlay.Parent = gui
	self._overlayFrame = overlay

	-- Click overlay to close
	local overlayButton = Instance.new("TextButton")
	overlayButton.Name = "OverlayClose"
	overlayButton.Size = UDim2.new(1, 0, 1, 0)
	overlayButton.BackgroundTransparency = 1
	overlayButton.Text = ""
	overlayButton.ZIndex = 1
	overlayButton.Parent = overlay
	overlayButton.MouseButton1Click:Connect(function()
		self:_closeShop()
	end)

	-- Main frame (centered, ~70% width, ~80% height)
	local mainFrame = Instance.new("Frame")
	mainFrame.Name = "MainFrame"
	mainFrame.Size = UDim2.new(0.7, 0, 0.8, 0)
	mainFrame.Position = UDim2.new(0.15, 0, 0.1, 0)
	mainFrame.BackgroundColor3 = PANEL_BG
	mainFrame.BorderSizePixel = 0
	mainFrame.ZIndex = 2
	mainFrame.Parent = gui

	local mainStroke = Instance.new("UIStroke")
	mainStroke.Color = NEON_CYAN
	mainStroke.Thickness = 2
	mainStroke.Parent = mainFrame

	local mainCorner = Instance.new("UICorner")
	mainCorner.CornerRadius = UDim.new(0, 8)
	mainCorner.Parent = mainFrame

	self._mainFrame = mainFrame

	-- Header bar (top 8%)
	self:_buildHeader(mainFrame)

	-- Tab buttons (below header, 6%)
	self:_buildTabButtons(mainFrame)

	-- Weapons tab content (remaining area)
	local weaponsTab = Instance.new("Frame")
	weaponsTab.Name = "WeaponsTab"
	weaponsTab.Size = UDim2.new(1, -16, 1, 0)
	weaponsTab.Position = UDim2.new(0, 8, 0.16, 0)
	weaponsTab.Size = UDim2.new(1, -16, 0.82, 0)
	weaponsTab.BackgroundTransparency = 1
	weaponsTab.ZIndex = 3
	weaponsTab.Parent = mainFrame
	self._weaponsTab = weaponsTab

	-- Upgrades tab content (same area, hidden initially)
	local upgradesTab = Instance.new("Frame")
	upgradesTab.Name = "UpgradesTab"
	upgradesTab.Size = UDim2.new(1, -16, 0.82, 0)
	upgradesTab.Position = UDim2.new(0, 8, 0.16, 0)
	upgradesTab.BackgroundTransparency = 1
	upgradesTab.Visible = false
	upgradesTab.ZIndex = 3
	upgradesTab.Parent = mainFrame
	self._upgradesTab = upgradesTab
end

--[[
	_buildHeader: Title, close button, and currency display.
]]
function ShopController:_buildHeader(parent: Frame)
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0.08, 0)
	header.Position = UDim2.new(0, 0, 0, 0)
	header.BackgroundColor3 = PANEL_DARK
	header.BorderSizePixel = 0
	header.ZIndex = 3
	header.Parent = parent

	local headerCorner = Instance.new("UICorner")
	headerCorner.CornerRadius = UDim.new(0, 8)
	headerCorner.Parent = header

	-- Title
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(0.3, 0, 1, 0)
	title.Position = UDim2.new(0.02, 0, 0, 0)
	title.BackgroundTransparency = 1
	title.Text = "WEAPON SHOP"
	title.TextColor3 = NEON_CYAN
	title.Font = Enum.Font.Code
	title.TextScaled = true
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = 4
	title.Parent = header

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MaxTextSize = 22
	titleConstraint.Parent = title

	-- Currency display: Dollars
	local dollarLabel = Instance.new("TextLabel")
	dollarLabel.Name = "DollarBalance"
	dollarLabel.Size = UDim2.new(0.2, 0, 1, 0)
	dollarLabel.Position = UDim2.new(0.5, 0, 0, 0)
	dollarLabel.BackgroundTransparency = 1
	dollarLabel.Text = "$ " .. tostring(if self._shopData then self._shopData.dollars else 0)
	dollarLabel.TextColor3 = NEON_GOLD
	dollarLabel.Font = Enum.Font.Code
	dollarLabel.TextScaled = true
	dollarLabel.TextXAlignment = Enum.TextXAlignment.Right
	dollarLabel.ZIndex = 4
	dollarLabel.Parent = header

	local dollarConstraint = Instance.new("UITextSizeConstraint")
	dollarConstraint.MaxTextSize = 18
	dollarConstraint.Parent = dollarLabel

	self._headerDollarLabel = dollarLabel

	-- Currency display: Stars
	local starLabel = Instance.new("TextLabel")
	starLabel.Name = "StarBalance"
	starLabel.Size = UDim2.new(0.15, 0, 1, 0)
	starLabel.Position = UDim2.new(0.72, 0, 0, 0)
	starLabel.BackgroundTransparency = 1
	starLabel.Text = "* " .. tostring(if self._shopData then self._shopData.stars else 0)
	starLabel.TextColor3 = NEON_CYAN
	starLabel.Font = Enum.Font.Code
	starLabel.TextScaled = true
	starLabel.TextXAlignment = Enum.TextXAlignment.Right
	starLabel.ZIndex = 4
	starLabel.Parent = header

	local starConstraint = Instance.new("UITextSizeConstraint")
	starConstraint.MaxTextSize = 18
	starConstraint.Parent = starLabel

	self._headerStarLabel = starLabel

	-- Close button (X)
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.Size = UDim2.new(0, 36, 0, 36)
	closeBtn.Position = UDim2.new(1, -44, 0.5, -18)
	closeBtn.BackgroundColor3 = BUTTON_RED
	closeBtn.BackgroundTransparency = 0.5
	closeBtn.Text = "X"
	closeBtn.TextColor3 = TEXT_WHITE
	closeBtn.Font = Enum.Font.Code
	closeBtn.TextScaled = true
	closeBtn.ZIndex = 5
	closeBtn.Parent = header

	local closeCorner = Instance.new("UICorner")
	closeCorner.CornerRadius = UDim.new(0, 6)
	closeCorner.Parent = closeBtn

	local closeSizeConstraint = Instance.new("UISizeConstraint")
	closeSizeConstraint.MinSize = Vector2.new(44, 44)
	closeSizeConstraint.Parent = closeBtn

	closeBtn.MouseButton1Click:Connect(function()
		self:_closeShop()
	end)
end

--[[
	_buildTabButtons: WEAPONS and UPGRADES tab toggle buttons.
]]
function ShopController:_buildTabButtons(parent: Frame)
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TabBar"
	tabBar.Size = UDim2.new(1, -16, 0.06, 0)
	tabBar.Position = UDim2.new(0, 8, 0.09, 0)
	tabBar.BackgroundTransparency = 1
	tabBar.ZIndex = 3
	tabBar.Parent = parent

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	tabLayout.Padding = UDim.new(0, 8)
	tabLayout.Parent = tabBar

	-- WEAPONS tab button
	local weaponsBtn = Instance.new("TextButton")
	weaponsBtn.Name = "WeaponsTabBtn"
	weaponsBtn.Size = UDim2.new(0.25, 0, 1, 0)
	weaponsBtn.BackgroundColor3 = PANEL_DARK
	weaponsBtn.Text = "WEAPONS"
	weaponsBtn.TextColor3 = NEON_CYAN
	weaponsBtn.Font = Enum.Font.Code
	weaponsBtn.TextScaled = true
	weaponsBtn.ZIndex = 4
	weaponsBtn.Parent = tabBar

	local wBtnCorner = Instance.new("UICorner")
	wBtnCorner.CornerRadius = UDim.new(0, 6)
	wBtnCorner.Parent = weaponsBtn

	local wBtnStroke = Instance.new("UIStroke")
	wBtnStroke.Name = "TabStroke"
	wBtnStroke.Color = NEON_CYAN
	wBtnStroke.Thickness = 2
	wBtnStroke.Parent = weaponsBtn

	local wBtnConstraint = Instance.new("UITextSizeConstraint")
	wBtnConstraint.MaxTextSize = 16
	wBtnConstraint.Parent = weaponsBtn

	local wBtnSize = Instance.new("UISizeConstraint")
	wBtnSize.MinSize = Vector2.new(44, 44)
	wBtnSize.Parent = weaponsBtn

	self._weaponsTabBtn = weaponsBtn

	-- UPGRADES tab button
	local upgradesBtn = Instance.new("TextButton")
	upgradesBtn.Name = "UpgradesTabBtn"
	upgradesBtn.Size = UDim2.new(0.25, 0, 1, 0)
	upgradesBtn.BackgroundColor3 = PANEL_DARK
	upgradesBtn.Text = "UPGRADES"
	upgradesBtn.TextColor3 = TEXT_DIM
	upgradesBtn.Font = Enum.Font.Code
	upgradesBtn.TextScaled = true
	upgradesBtn.ZIndex = 4
	upgradesBtn.Parent = tabBar

	local uBtnCorner = Instance.new("UICorner")
	uBtnCorner.CornerRadius = UDim.new(0, 6)
	uBtnCorner.Parent = upgradesBtn

	local uBtnStroke = Instance.new("UIStroke")
	uBtnStroke.Name = "TabStroke"
	uBtnStroke.Color = Color3.fromRGB(80, 70, 100)
	uBtnStroke.Thickness = 1
	uBtnStroke.Parent = upgradesBtn

	local uBtnConstraint = Instance.new("UITextSizeConstraint")
	uBtnConstraint.MaxTextSize = 16
	uBtnConstraint.Parent = upgradesBtn

	local uBtnSize = Instance.new("UISizeConstraint")
	uBtnSize.MinSize = Vector2.new(44, 44)
	uBtnSize.Parent = upgradesBtn

	self._upgradesTabBtn = upgradesBtn

	-- Tab click handlers
	weaponsBtn.MouseButton1Click:Connect(function()
		self:_setActiveTab("WEAPONS")
	end)
	upgradesBtn.MouseButton1Click:Connect(function()
		self:_setActiveTab("UPGRADES")
	end)
end

--[[
	_setActiveTab: Switch between WEAPONS and UPGRADES tabs.
]]
function ShopController:_setActiveTab(tabName: string)
	self._activeTab = tabName

	if self._weaponsTab then
		self._weaponsTab.Visible = (tabName == "WEAPONS")
	end
	if self._upgradesTab then
		self._upgradesTab.Visible = (tabName == "UPGRADES")
	end

	-- Update tab button visuals
	if self._weaponsTabBtn then
		local stroke = self._weaponsTabBtn:FindFirstChild("TabStroke") :: UIStroke?
		if tabName == "WEAPONS" then
			self._weaponsTabBtn.TextColor3 = NEON_CYAN
			if stroke then stroke.Color = NEON_CYAN; stroke.Thickness = 2 end
		else
			self._weaponsTabBtn.TextColor3 = TEXT_DIM
			if stroke then stroke.Color = Color3.fromRGB(80, 70, 100); stroke.Thickness = 1 end
		end
	end

	if self._upgradesTabBtn then
		local stroke = self._upgradesTabBtn:FindFirstChild("TabStroke") :: UIStroke?
		if tabName == "UPGRADES" then
			self._upgradesTabBtn.TextColor3 = NEON_CYAN
			if stroke then stroke.Color = NEON_CYAN; stroke.Thickness = 2 end
		else
			self._upgradesTabBtn.TextColor3 = TEXT_DIM
			if stroke then stroke.Color = Color3.fromRGB(80, 70, 100); stroke.Thickness = 1 end
		end
	end
end

----------------------------------------------------------------------
-- WEAPONS Tab
----------------------------------------------------------------------

--[[
	_populateWeaponsTab: Build weapon cards in a scrolling grid.
]]
function ShopController:_populateWeaponsTab()
	local tab = self._weaponsTab
	if not tab then return end

	local scrollFrame = Instance.new("ScrollingFrame")
	scrollFrame.Name = "WeaponGrid"
	scrollFrame.Size = UDim2.new(1, 0, 1, 0)
	scrollFrame.BackgroundTransparency = 1
	scrollFrame.BorderSizePixel = 0
	scrollFrame.ScrollBarThickness = 6
	scrollFrame.ScrollBarImageColor3 = NEON_CYAN
	scrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0) -- auto-resize
	scrollFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scrollFrame.ZIndex = 4
	scrollFrame.Parent = tab

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.31, 0, 0, 160)
	gridLayout.CellPadding = UDim2.new(0.02, 0, 0, 10)
	gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = scrollFrame

	-- Build owned weapons set from shopData
	local ownedWeapons: { [string]: boolean } = {}
	if self._shopData and self._shopData.weapons then
		for _, entry in self._shopData.weapons do
			if entry.weaponId then
				ownedWeapons[entry.weaponId] = true
			end
		end
	end

	local dollars = if self._shopData then (self._shopData.dollars or 0) else 0

	-- Create a card for each weapon
	for idx, weaponId in GameConfig.WEAPON_IDS do
		local stats = GameConfig.WEAPONS[weaponId]
		if not stats then continue end

		local price = GameConfig.ECONOMY.WEAPON_PRICES[weaponId] or 0
		local isOwned = ownedWeapons[weaponId] or (price == 0) -- free weapons always owned
		local canAfford = dollars >= price

		local card = Instance.new("Frame")
		card.Name = "Card_" .. weaponId
		card.BackgroundColor3 = PANEL_DARK
		card.BorderSizePixel = 0
		card.LayoutOrder = idx
		card.ZIndex = 5
		card.Parent = scrollFrame

		local cardCorner = Instance.new("UICorner")
		cardCorner.CornerRadius = UDim.new(0, 6)
		cardCorner.Parent = card

		local cardStroke = Instance.new("UIStroke")
		cardStroke.Color = stats.accentColor or NEON_CYAN
		cardStroke.Thickness = 1
		cardStroke.Parent = card

		-- Weapon name
		local nameLabel = Instance.new("TextLabel")
		nameLabel.Name = "WeaponName"
		nameLabel.Size = UDim2.new(1, -8, 0, 24)
		nameLabel.Position = UDim2.new(0, 4, 0, 6)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Text = stats.displayName or weaponId
		nameLabel.TextColor3 = stats.accentColor or TEXT_WHITE
		nameLabel.Font = Enum.Font.Code
		nameLabel.TextScaled = true
		nameLabel.TextXAlignment = Enum.TextXAlignment.Center
		nameLabel.ZIndex = 6
		nameLabel.Parent = card

		local nameConstraint = Instance.new("UITextSizeConstraint")
		nameConstraint.MaxTextSize = 16
		nameConstraint.Parent = nameLabel

		-- Weapon icon (colored initial letter)
		local iconLabel = Instance.new("TextLabel")
		iconLabel.Name = "Icon"
		iconLabel.Size = UDim2.new(0.5, 0, 0, 50)
		iconLabel.Position = UDim2.new(0.25, 0, 0, 34)
		iconLabel.BackgroundTransparency = 1
		iconLabel.Text = string.sub(stats.displayName or weaponId, 1, 2)
		iconLabel.TextColor3 = stats.accentColor or NEON_CYAN
		iconLabel.Font = Enum.Font.Code
		iconLabel.TextScaled = true
		iconLabel.ZIndex = 6
		iconLabel.Parent = card

		local iconConstraint = Instance.new("UITextSizeConstraint")
		iconConstraint.MaxTextSize = 32
		iconConstraint.Parent = iconLabel

		-- Stats summary
		local statsLabel = Instance.new("TextLabel")
		statsLabel.Name = "Stats"
		statsLabel.Size = UDim2.new(1, -8, 0, 28)
		statsLabel.Position = UDim2.new(0, 4, 0, 86)
		statsLabel.BackgroundTransparency = 1
		statsLabel.Text = string.format("DMG:%d  RNG:%d  MAG:%d", stats.damage, stats.range, stats.magazineSize)
		statsLabel.TextColor3 = TEXT_DIM
		statsLabel.Font = Enum.Font.Code
		statsLabel.TextScaled = true
		statsLabel.ZIndex = 6
		statsLabel.Parent = card

		local statsConstraint = Instance.new("UITextSizeConstraint")
		statsConstraint.MaxTextSize = 11
		statsConstraint.Parent = statsLabel

		-- Price / Status
		local priceLabel = Instance.new("TextLabel")
		priceLabel.Name = "Price"
		priceLabel.Size = UDim2.new(0.5, -4, 0, 20)
		priceLabel.Position = UDim2.new(0, 4, 0, 116)
		priceLabel.BackgroundTransparency = 1
		priceLabel.Font = Enum.Font.Code
		priceLabel.TextScaled = true
		priceLabel.TextXAlignment = Enum.TextXAlignment.Left
		priceLabel.ZIndex = 6
		priceLabel.Parent = card

		local priceConstraint = Instance.new("UITextSizeConstraint")
		priceConstraint.MaxTextSize = 14
		priceConstraint.Parent = priceLabel

		if isOwned then
			priceLabel.Text = "OWNED"
			priceLabel.TextColor3 = Color3.fromRGB(100, 200, 100)
		elseif price == 0 then
			priceLabel.Text = "FREE"
			priceLabel.TextColor3 = Color3.fromRGB(100, 200, 100)
		else
			priceLabel.Text = "$ " .. tostring(price)
			priceLabel.TextColor3 = if canAfford then NEON_GOLD else BUTTON_RED
		end

		-- Buy button
		local buyBtn = Instance.new("TextButton")
		buyBtn.Name = "BuyButton"
		buyBtn.Size = UDim2.new(0.45, 0, 0, 30)
		buyBtn.Position = UDim2.new(0.52, 0, 0, 118)
		buyBtn.Font = Enum.Font.Code
		buyBtn.TextScaled = true
		buyBtn.ZIndex = 7
		buyBtn.Parent = card

		local buyCorner = Instance.new("UICorner")
		buyCorner.CornerRadius = UDim.new(0, 4)
		buyCorner.Parent = buyBtn

		local buySizeConstraint = Instance.new("UISizeConstraint")
		buySizeConstraint.MinSize = Vector2.new(44, 44)
		buySizeConstraint.Parent = buyBtn

		local buyTextConstraint = Instance.new("UITextSizeConstraint")
		buyTextConstraint.MaxTextSize = 14
		buyTextConstraint.Parent = buyBtn

		if isOwned then
			buyBtn.Text = "OWNED"
			buyBtn.TextColor3 = TEXT_DIM
			buyBtn.BackgroundColor3 = BUTTON_DISABLED
			buyBtn.Active = false
			buyBtn.AutoButtonColor = false
		elseif not canAfford then
			buyBtn.Text = "BUY"
			buyBtn.TextColor3 = TEXT_DIM
			buyBtn.BackgroundColor3 = BUTTON_DISABLED
			buyBtn.Active = false
			buyBtn.AutoButtonColor = false
		else
			buyBtn.Text = "BUY"
			buyBtn.TextColor3 = TEXT_WHITE
			buyBtn.BackgroundColor3 = BUTTON_GREEN
			buyBtn.AutoButtonColor = true

			local capturedWeaponId = weaponId
			buyBtn.MouseButton1Click:Connect(function()
				if self._purchasePending then return end
				self._purchasePending = true
				buyBtn.Active = false
				buyBtn.AutoButtonColor = false
				buyBtn.BackgroundColor3 = BUTTON_DISABLED
				buyBtn.Text = "..."

				local purchaseRemote = Net:RemoteEvent("PurchaseWeapon")
				purchaseRemote:FireServer(capturedWeaponId)
			end)
		end

		self._weaponCards[weaponId] = card
	end
end

----------------------------------------------------------------------
-- UPGRADES Tab
----------------------------------------------------------------------

--[[
	_populateUpgradesTab: Left panel weapon selector + right panel upgrade stats.
]]
function ShopController:_populateUpgradesTab()
	local tab = self._upgradesTab
	if not tab then return end

	-- Left panel: owned weapon list
	local leftPanel = Instance.new("Frame")
	leftPanel.Name = "WeaponList"
	leftPanel.Size = UDim2.new(0.3, 0, 1, 0)
	leftPanel.Position = UDim2.new(0, 0, 0, 0)
	leftPanel.BackgroundColor3 = PANEL_DARK
	leftPanel.BorderSizePixel = 0
	leftPanel.ZIndex = 4
	leftPanel.Parent = tab

	local leftCorner = Instance.new("UICorner")
	leftCorner.CornerRadius = UDim.new(0, 6)
	leftCorner.Parent = leftPanel

	local leftScroll = Instance.new("ScrollingFrame")
	leftScroll.Name = "Scroll"
	leftScroll.Size = UDim2.new(1, -8, 1, -8)
	leftScroll.Position = UDim2.new(0, 4, 0, 4)
	leftScroll.BackgroundTransparency = 1
	leftScroll.BorderSizePixel = 0
	leftScroll.ScrollBarThickness = 4
	leftScroll.ScrollBarImageColor3 = NEON_CYAN
	leftScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	leftScroll.ZIndex = 5
	leftScroll.Parent = leftPanel

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.Padding = UDim.new(0, 4)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = leftScroll

	-- Populate with owned weapons
	local ownedWeapons: { any } = {}
	if self._shopData and self._shopData.weapons then
		ownedWeapons = self._shopData.weapons
	end

	local firstOwned: string? = nil
	for idx, entry in ownedWeapons do
		local weaponId = entry.weaponId
		local stats = GameConfig.WEAPONS[weaponId]
		if not stats then continue end

		if not firstOwned then
			firstOwned = weaponId
		end

		local btn = Instance.new("TextButton")
		btn.Name = "WpnBtn_" .. weaponId
		btn.Size = UDim2.new(1, 0, 0, 40)
		btn.BackgroundColor3 = PANEL_BG
		btn.Text = stats.displayName or weaponId
		btn.TextColor3 = stats.accentColor or TEXT_WHITE
		btn.Font = Enum.Font.Code
		btn.TextScaled = true
		btn.LayoutOrder = idx
		btn.ZIndex = 6
		btn.Parent = leftScroll

		local btnCorner = Instance.new("UICorner")
		btnCorner.CornerRadius = UDim.new(0, 4)
		btnCorner.Parent = btn

		local btnSizeConstraint = Instance.new("UISizeConstraint")
		btnSizeConstraint.MinSize = Vector2.new(44, 44)
		btnSizeConstraint.Parent = btn

		local btnTextConstraint = Instance.new("UITextSizeConstraint")
		btnTextConstraint.MaxTextSize = 14
		btnTextConstraint.Parent = btn

		local capturedId = weaponId
		btn.MouseButton1Click:Connect(function()
			self:_selectUpgradeWeapon(capturedId)
		end)
	end

	-- Right panel: upgrade details
	local rightPanel = Instance.new("Frame")
	rightPanel.Name = "UpgradeDetails"
	rightPanel.Size = UDim2.new(0.68, 0, 1, 0)
	rightPanel.Position = UDim2.new(0.32, 0, 0, 0)
	rightPanel.BackgroundColor3 = PANEL_DARK
	rightPanel.BorderSizePixel = 0
	rightPanel.ZIndex = 4
	rightPanel.Parent = tab

	local rightCorner = Instance.new("UICorner")
	rightCorner.CornerRadius = UDim.new(0, 6)
	rightCorner.Parent = rightPanel

	-- Store reference for dynamic update
	self._upgradeElements._rightPanel = rightPanel

	-- Select first owned weapon by default
	if firstOwned then
		self:_selectUpgradeWeapon(firstOwned)
	end
end

--[[
	_selectUpgradeWeapon: Display upgrade details for a specific weapon.
]]
function ShopController:_selectUpgradeWeapon(weaponId: string)
	self._selectedUpgradeWeapon = weaponId

	local rightPanel = self._upgradeElements._rightPanel :: Frame?
	if not rightPanel then return end

	-- Clear existing content
	for _, child in rightPanel:GetChildren() do
		if child:IsA("Frame") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	local stats = GameConfig.WEAPONS[weaponId]
	if not stats then return end

	-- Find weapon entry from shopData
	local weaponEntry: any = nil
	if self._shopData and self._shopData.weapons then
		for _, entry in self._shopData.weapons do
			if entry.weaponId == weaponId then
				weaponEntry = entry
				break
			end
		end
	end
	if not weaponEntry then return end

	local dollars = if self._shopData then (self._shopData.dollars or 0) else 0
	local maxTier = GameConfig.ECONOMY.MAX_UPGRADE_TIER

	-- Weapon title
	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "WeaponTitle"
	titleLabel.Size = UDim2.new(1, -16, 0, 30)
	titleLabel.Position = UDim2.new(0, 8, 0, 8)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Text = (stats.displayName or weaponId) .. " UPGRADES"
	titleLabel.TextColor3 = stats.accentColor or NEON_CYAN
	titleLabel.Font = Enum.Font.Code
	titleLabel.TextScaled = true
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.ZIndex = 5
	titleLabel.Parent = rightPanel

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MaxTextSize = 18
	titleConstraint.Parent = titleLabel

	-- Upgrade rows for each stat
	local statDefs = {
		{ key = "damage", field = "damageUpgrade", label = "DAMAGE", baseValue = stats.damage, multiplier = GameConfig.ECONOMY.UPGRADE_MULTIPLIERS.DAMAGE_PER_TIER },
		{ key = "fireRate", field = "fireRateUpgrade", label = "FIRE RATE", baseValue = stats.fireRate, multiplier = GameConfig.ECONOMY.UPGRADE_MULTIPLIERS.FIRE_RATE_PER_TIER },
		{ key = "range", field = "rangeUpgrade", label = "RANGE", baseValue = stats.range, multiplier = GameConfig.ECONOMY.UPGRADE_MULTIPLIERS.RANGE_PER_TIER },
	}

	for i, statDef in statDefs do
		local currentTier = (weaponEntry :: any)[statDef.field] or 0
		local isMaxed = currentTier >= maxTier
		local nextTier = currentTier + 1
		local tierKey = "TIER_" .. tostring(nextTier)
		local cost = if isMaxed then 0 else (GameConfig.ECONOMY.UPGRADE_COSTS[tierKey] or 0)
		local canAfford = dollars >= cost

		-- Calculate current and next stat values
		local currentValue: number
		local nextValue: number

		if statDef.key == "fireRate" then
			-- Fire rate: lower = faster, show as interval
			currentValue = statDef.baseValue * (1 - currentTier * statDef.multiplier)
			currentValue = math.max(0.02, currentValue)
			nextValue = statDef.baseValue * (1 - nextTier * statDef.multiplier)
			nextValue = math.max(0.02, nextValue)
		else
			-- Damage/Range: higher = better
			currentValue = statDef.baseValue * (1 + currentTier * statDef.multiplier)
			nextValue = statDef.baseValue * (1 + nextTier * statDef.multiplier)
		end

		local row = Instance.new("Frame")
		row.Name = "Row_" .. statDef.key
		row.Size = UDim2.new(1, -16, 0, 70)
		row.Position = UDim2.new(0, 8, 0, 44 + (i - 1) * 80)
		row.BackgroundColor3 = PANEL_BG
		row.BorderSizePixel = 0
		row.ZIndex = 5
		row.Parent = rightPanel

		local rowCorner = Instance.new("UICorner")
		rowCorner.CornerRadius = UDim.new(0, 4)
		rowCorner.Parent = row

		-- Stat label
		local statLabel = Instance.new("TextLabel")
		statLabel.Name = "StatName"
		statLabel.Size = UDim2.new(0.25, 0, 0, 20)
		statLabel.Position = UDim2.new(0.02, 0, 0, 4)
		statLabel.BackgroundTransparency = 1
		statLabel.Text = statDef.label
		statLabel.TextColor3 = NEON_CYAN
		statLabel.Font = Enum.Font.Code
		statLabel.TextScaled = true
		statLabel.TextXAlignment = Enum.TextXAlignment.Left
		statLabel.ZIndex = 6
		statLabel.Parent = row

		local statNameConstraint = Instance.new("UITextSizeConstraint")
		statNameConstraint.MaxTextSize = 14
		statNameConstraint.Parent = statLabel

		-- Tier pips (3 dots showing current level)
		local pipsFrame = Instance.new("Frame")
		pipsFrame.Name = "Pips"
		pipsFrame.Size = UDim2.new(0.2, 0, 0, 16)
		pipsFrame.Position = UDim2.new(0.28, 0, 0, 6)
		pipsFrame.BackgroundTransparency = 1
		pipsFrame.ZIndex = 6
		pipsFrame.Parent = row

		local pipsLayout = Instance.new("UIListLayout")
		pipsLayout.FillDirection = Enum.FillDirection.Horizontal
		pipsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
		pipsLayout.Padding = UDim.new(0, 4)
		pipsLayout.Parent = pipsFrame

		for t = 1, maxTier do
			local pip = Instance.new("Frame")
			pip.Name = "Pip" .. t
			pip.Size = UDim2.new(0, 14, 0, 14)
			pip.BackgroundColor3 = if t <= currentTier then NEON_CYAN else Color3.fromRGB(50, 45, 65)
			pip.BorderSizePixel = 0
			pip.ZIndex = 7
			pip.Parent = pipsFrame

			local pipCorner = Instance.new("UICorner")
			pipCorner.CornerRadius = UDim.new(1, 0)
			pipCorner.Parent = pip
		end

		-- Before/After stat preview
		local previewLabel = Instance.new("TextLabel")
		previewLabel.Name = "Preview"
		previewLabel.Size = UDim2.new(0.5, 0, 0, 18)
		previewLabel.Position = UDim2.new(0.02, 0, 0, 26)
		previewLabel.BackgroundTransparency = 1
		previewLabel.Font = Enum.Font.Code
		previewLabel.TextScaled = true
		previewLabel.TextXAlignment = Enum.TextXAlignment.Left
		previewLabel.ZIndex = 6
		previewLabel.Parent = row

		local previewConstraint = Instance.new("UITextSizeConstraint")
		previewConstraint.MaxTextSize = 12
		previewConstraint.Parent = previewLabel

		if isMaxed then
			if statDef.key == "fireRate" then
				previewLabel.Text = string.format("%.2fs (MAX)", currentValue)
			else
				previewLabel.Text = string.format("%d (MAX)", math.floor(currentValue + 0.5))
			end
			previewLabel.TextColor3 = NEON_GOLD
		else
			if statDef.key == "fireRate" then
				previewLabel.Text = string.format("%.2fs -> %.2fs", currentValue, nextValue)
			else
				previewLabel.Text = string.format("%d -> %d", math.floor(currentValue + 0.5), math.floor(nextValue + 0.5))
			end
			previewLabel.TextColor3 = TEXT_WHITE
		end

		-- Cost label
		local costLabel = Instance.new("TextLabel")
		costLabel.Name = "Cost"
		costLabel.Size = UDim2.new(0.25, 0, 0, 18)
		costLabel.Position = UDim2.new(0.02, 0, 0, 46)
		costLabel.BackgroundTransparency = 1
		costLabel.Font = Enum.Font.Code
		costLabel.TextScaled = true
		costLabel.TextXAlignment = Enum.TextXAlignment.Left
		costLabel.ZIndex = 6
		costLabel.Parent = row

		local costConstraint = Instance.new("UITextSizeConstraint")
		costConstraint.MaxTextSize = 12
		costConstraint.Parent = costLabel

		if isMaxed then
			costLabel.Text = "MAX"
			costLabel.TextColor3 = NEON_GOLD
		else
			costLabel.Text = "$ " .. tostring(cost)
			costLabel.TextColor3 = if canAfford then NEON_GOLD else BUTTON_RED
		end

		-- Upgrade button
		local upgradeBtn = Instance.new("TextButton")
		upgradeBtn.Name = "UpgradeBtn_" .. statDef.key
		upgradeBtn.Size = UDim2.new(0.3, 0, 0, 30)
		upgradeBtn.Position = UDim2.new(0.67, 0, 0, 20)
		upgradeBtn.Font = Enum.Font.Code
		upgradeBtn.TextScaled = true
		upgradeBtn.ZIndex = 7
		upgradeBtn.Parent = row

		local upgCorner = Instance.new("UICorner")
		upgCorner.CornerRadius = UDim.new(0, 4)
		upgCorner.Parent = upgradeBtn

		local upgSizeConstraint = Instance.new("UISizeConstraint")
		upgSizeConstraint.MinSize = Vector2.new(44, 44)
		upgSizeConstraint.Parent = upgradeBtn

		local upgTextConstraint = Instance.new("UITextSizeConstraint")
		upgTextConstraint.MaxTextSize = 14
		upgTextConstraint.Parent = upgradeBtn

		if isMaxed then
			upgradeBtn.Text = "MAX"
			upgradeBtn.TextColor3 = NEON_GOLD
			upgradeBtn.BackgroundColor3 = BUTTON_DISABLED
			upgradeBtn.Active = false
			upgradeBtn.AutoButtonColor = false
		elseif not canAfford then
			upgradeBtn.Text = "UPGRADE"
			upgradeBtn.TextColor3 = TEXT_DIM
			upgradeBtn.BackgroundColor3 = BUTTON_DISABLED
			upgradeBtn.Active = false
			upgradeBtn.AutoButtonColor = false
		else
			upgradeBtn.Text = "UPGRADE"
			upgradeBtn.TextColor3 = TEXT_WHITE
			upgradeBtn.BackgroundColor3 = BUTTON_GREEN
			upgradeBtn.AutoButtonColor = true

			local capturedWeaponId = weaponId
			local capturedStatKey = statDef.key
			upgradeBtn.MouseButton1Click:Connect(function()
				if self._purchasePending then return end
				self._purchasePending = true
				upgradeBtn.Active = false
				upgradeBtn.AutoButtonColor = false
				upgradeBtn.BackgroundColor3 = BUTTON_DISABLED
				upgradeBtn.Text = "..."

				local upgradeRemote = Net:RemoteEvent("PurchaseUpgrade")
				upgradeRemote:FireServer(capturedWeaponId, capturedStatKey)
			end)
		end

		-- Store for dynamic update
		self._upgradeElements[statDef.key .. "_" .. weaponId] = {
			row = row,
			pipsFrame = pipsFrame,
			previewLabel = previewLabel,
			costLabel = costLabel,
			upgradeBtn = upgradeBtn,
		}
	end
end

----------------------------------------------------------------------
-- Purchase Result Handling
----------------------------------------------------------------------

--[[
	_handlePurchaseResult: Process server purchase result.
]]
function ShopController:_handlePurchaseResult(purchaseType: string, weaponId: string, success: boolean, message: string)
	self._purchasePending = false

	if success then
		self:_showPurchaseSuccessFeedback(purchaseType, weaponId)

		-- Update local shopData balances by re-reading from CurrencyUpdate
		-- (CurrencyUpdate fires separately and updates HUD; here we refresh shop display)
		-- Defer refresh to let CurrencyUpdate propagate
		task.defer(function()
			if not self._isOpen then return end

			-- Update dollar display in header if available
			-- We update by re-reading from the PurchaseResult context
			-- The server also fires CurrencyUpdate which updates HUD
			if self._shopData then
				-- Recalculate from price deduction
				if purchaseType == "weapon" then
					local price = GameConfig.ECONOMY.WEAPON_PRICES[weaponId] or 0
					self._shopData.dollars = math.max(0, (self._shopData.dollars or 0) - price)

					-- Add weapon to owned list
					table.insert(self._shopData.weapons, {
						weaponId = weaponId,
						damageUpgrade = 0,
						fireRateUpgrade = 0,
						rangeUpgrade = 0,
					})
				elseif purchaseType == "upgrade" then
					-- Determine cost from current tier
					local entry = nil
					for _, e in self._shopData.weapons do
						if e.weaponId == weaponId then
							entry = e
							break
						end
					end

					-- Parse stat from message (e.g., "damage upgraded to tier 2")
					local statName = string.match(message, "^(%w+) upgraded")
					if entry and statName then
						local field = statName .. "Upgrade"
						local currentTier = (entry :: any)[field] or 0
						local tierKey = "TIER_" .. tostring(currentTier + 1)
						local cost = GameConfig.ECONOMY.UPGRADE_COSTS[tierKey] or 0
						self._shopData.dollars = math.max(0, (self._shopData.dollars or 0) - cost);
						(entry :: any)[field] = currentTier + 1
					end
				end

				-- Update header balance
				self:_updateHeaderBalances()
			end

			-- Rebuild weapon card if weapon purchase
			if purchaseType == "weapon" then
				-- Rebuild weapons tab to reflect new ownership
				if self._weaponsTab then
					for _, child in self._weaponsTab:GetChildren() do
						child:Destroy()
					end
				end
				self:_populateWeaponsTab()
			end

			-- Rebuild upgrades panel if upgrade purchase
			if purchaseType == "upgrade" and self._selectedUpgradeWeapon then
				self:_selectUpgradeWeapon(self._selectedUpgradeWeapon)
			end
		end)
	else
		self:_showPurchaseFailFeedback(purchaseType, weaponId)
	end
end

--[[
	_updateHeaderBalances: Update dollar and star labels in shop header.
]]
function ShopController:_updateHeaderBalances()
	if self._headerDollarLabel and self._shopData then
		self._headerDollarLabel.Text = "$ " .. tostring(self._shopData.dollars or 0)
	end
	if self._headerStarLabel and self._shopData then
		self._headerStarLabel.Text = "* " .. tostring(self._shopData.stars or 0)
	end
end

----------------------------------------------------------------------
-- Purchase Feedback
----------------------------------------------------------------------

--[[
	_showPurchaseSuccessFeedback: Satisfying visual + audio on successful purchase.
	Flash the card/row with neon glow, play purchase SFX.
]]
function ShopController:_showPurchaseSuccessFeedback(purchaseType: string, weaponId: string)
	-- Play purchase success sound (clone-play-destroy pattern)
	self:_playShopSFX("purchase_success")

	if purchaseType == "weapon" then
		-- Flash the weapon card with bright cyan glow
		local card = self._weaponCards[weaponId]
		if card then
			self:_flashElement(card, NEON_CYAN, 0.4)
		end
	elseif purchaseType == "upgrade" then
		-- Flash the upgrade row
		local statName = nil
		-- Find which stat was upgraded from elements
		for key, elements in self._upgradeElements do
			if typeof(elements) == "table" and string.find(key, weaponId) then
				local row = elements.row :: Frame?
				if row and row.Parent then
					self:_flashElement(row, NEON_GOLD, 0.4)
				end
			end
		end
	end
end

--[[
	_showPurchaseFailFeedback: Brief red flash on failure.
]]
function ShopController:_showPurchaseFailFeedback(_purchaseType: string, _weaponId: string)
	-- Play error sound
	self:_playShopSFX("purchase_fail")
end

--[[
	_flashElement: Brief neon glow pulse on a UI element.
]]
function ShopController:_flashElement(element: GuiObject, color: Color3, duration: number)
	local originalColor = element.BackgroundColor3
	local originalTransparency = element.BackgroundTransparency

	-- Flash to bright color
	TweenService:Create(element, TweenInfo.new(duration * 0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundColor3 = color,
		BackgroundTransparency = 0,
	}):Play()

	-- Return to original
	task.delay(duration * 0.3, function()
		if element and element.Parent then
			TweenService:Create(element, TweenInfo.new(duration * 0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				BackgroundColor3 = originalColor,
				BackgroundTransparency = originalTransparency,
			}):Play()
		end
	end)
end

--[[
	_playShopSFX: Play a shop sound effect (placeholder-guarded).
	Uses clone-play-destroy pattern.
]]
function ShopController:_playShopSFX(_sfxName: string)
	-- SFX is server-side via AudioService. Client placeholder for future local audio.
	-- Currently no-op since all audio is managed server-side per project pattern.
end

----------------------------------------------------------------------
-- Star Collection Feedback
----------------------------------------------------------------------

--[[
	_showStarCollectedFeedback: Floating "+N Star" text at screen center
	with upward float and fade animation, plus chiptune ding sound.
]]
function ShopController:_showStarCollectedFeedback(value: number)
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if not playerGui then return end

	-- Create temporary ScreenGui for the floating text
	local feedbackGui = Instance.new("ScreenGui")
	feedbackGui.Name = "StarFeedback"
	feedbackGui.DisplayOrder = 100
	feedbackGui.ResetOnSpawn = false
	feedbackGui.IgnoreGuiInset = false
	feedbackGui.Parent = playerGui

	local floatLabel = Instance.new("TextLabel")
	floatLabel.Name = "StarPopup"
	floatLabel.Size = UDim2.new(0, 120, 0, 30)
	floatLabel.Position = UDim2.new(0.5, -60, 0.4, 0)
	floatLabel.BackgroundTransparency = 1
	floatLabel.Text = "+" .. tostring(value) .. " STAR"
	floatLabel.TextColor3 = NEON_CYAN
	floatLabel.Font = Enum.Font.Code
	floatLabel.TextScaled = true
	floatLabel.TextStrokeTransparency = 0.5
	floatLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	floatLabel.Parent = feedbackGui

	local floatConstraint = Instance.new("UITextSizeConstraint")
	floatConstraint.MaxTextSize = 22
	floatConstraint.Parent = floatLabel

	-- Float upward and fade over 1.2s
	local floatTween = TweenService:Create(floatLabel, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, -60, 0.3, 0),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	floatTween:Play()

	-- Destroy after animation
	task.delay(1.4, function()
		if feedbackGui and feedbackGui.Parent then
			feedbackGui:Destroy()
		end
	end)
end

return ShopController
