--!strict
--[[
	RobuxShopController.luau
	Client-side Robux Shop UI for Galactic Defenders.

	Creates and manages the 3-tab shop interface (DOLLARS / STARS / PASSES)
	for purchasing currency packs via Developer Products and Game Passes.
	Triggered by OpenRobuxShop remote or ProximityPrompt on NPC.

	Available at ALL times (not intermission-locked like weapon shop).

	Purchase flow: client fires PromptRobuxPurchase/PromptGamePassPurchase
	to server, server calls MarketplaceService:PromptProductPurchase/
	PromptGamePassPurchase which opens the native Roblox dialog.
	No custom confirm popup (per user decision).

	Success: large neon particle explosion + sound + scale-bounce popup.
	Failure: red panel with error text and RETRY button.

	UI uses retro-futuristic neon art style matching ShopController:
	Enum.Font.Code, dark panels, neon accents, 44px minimum touch targets.

	Remote connections: RobuxShopData, RobuxPurchaseResult, GamePassStatus.
	Outgoing remotes: OpenRobuxShop, PromptRobuxPurchase, PromptGamePassPurchase.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: MNTZ-01, MNTZ-02, MNTZ-03, MNTZ-06
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")

local Net = require(ReplicatedStorage.Packages.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local RobuxShopController = {}

local LocalPlayer = Players.LocalPlayer

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------

local NEON_CYAN = Color3.fromRGB(0, 220, 255)
local NEON_GOLD = Color3.fromRGB(255, 200, 0)
local NEON_MAGENTA = Color3.fromRGB(255, 0, 170)
local PANEL_BG = Color3.fromRGB(10, 10, 25)
local PANEL_DARK = Color3.fromRGB(20, 18, 30)
local BUTTON_GREEN = Color3.fromRGB(30, 180, 80)
local BUTTON_DISABLED = Color3.fromRGB(60, 55, 70)
local BUTTON_RED = Color3.fromRGB(200, 40, 40)
local TEXT_WHITE = Color3.fromRGB(255, 255, 255)
local TEXT_DIM = Color3.fromRGB(140, 135, 150)
local ROBUX_GREEN = Color3.fromRGB(0, 180, 60)

----------------------------------------------------------------------
-- Internal State
----------------------------------------------------------------------

RobuxShopController._shopGui = nil :: ScreenGui?
RobuxShopController._isOpen = false :: boolean
RobuxShopController._ownedPasses = {} :: { [string]: boolean }
RobuxShopController._shopData = nil :: any
RobuxShopController._activeTab = "DOLLARS" :: string
RobuxShopController._tabButtons = {} :: { [string]: TextButton }
RobuxShopController._tabFrames = {} :: { [string]: Frame }
RobuxShopController._connections = {} :: { RBXScriptConnection }
RobuxShopController._lastPurchaseInfo = nil :: any

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization.
]]
function RobuxShopController:OnInit()
	self._isOpen = false
	self._ownedPasses = {}
	self._shopData = nil
	self._activeTab = "DOLLARS"
	self._tabButtons = {}
	self._tabFrames = {}
	self._connections = {}
	self._lastPurchaseInfo = nil
end

--[[
	OnStart: Async startup after all controllers initialized.
	Connects remote listeners and ESC key handler.
]]
function RobuxShopController:OnStart()
	-- 1. RobuxShopData: receive shop data from server and build UI
	local robuxShopDataRemote = Net:RemoteEvent("RobuxShopData")
	table.insert(self._connections, robuxShopDataRemote.OnClientEvent:Connect(function(data: any)
		if data and data.passes then
			self._ownedPasses = {
				vip = if data.passes.vip then data.passes.vip.owned else false,
				["2x_currency"] = if data.passes.currency_2x then data.passes.currency_2x.owned else false,
			}
		end
		self._shopData = data
		self:_buildShopUI(data)
	end))

	-- 2. RobuxPurchaseResult: handle success/failure feedback
	local robuxPurchaseResultRemote = Net:RemoteEvent("RobuxPurchaseResult")
	table.insert(self._connections, robuxPurchaseResultRemote.OnClientEvent:Connect(function(success: boolean, info: string)
		if success then
			self:_showPurchaseSuccess(info)
		else
			self:_showPurchaseError(info)
		end
	end))

	-- 3. GamePassStatus: update owned passes and refresh UI if open
	local gamePassStatusRemote = Net:RemoteEvent("GamePassStatus")
	table.insert(self._connections, gamePassStatusRemote.OnClientEvent:Connect(function(statusMap: any)
		if statusMap then
			self._ownedPasses.vip = statusMap.vip or false
			self._ownedPasses["2x_currency"] = statusMap.currency_2x or false
		end
		-- Refresh passes tab if shop is open
		if self._isOpen and self._tabFrames["PASSES"] then
			local passesFrame = self._tabFrames["PASSES"]
			for _, child in passesFrame:GetChildren() do
				if not child:IsA("UIListLayout") then
					child:Destroy()
				end
			end
			self:_populatePassesTab(passesFrame)
		end
	end))

	-- 4. ESC key to close shop
	table.insert(self._connections, UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then return end
		if input.KeyCode == Enum.KeyCode.Escape and self._isOpen then
			self:Close()
		end
	end))

	-- 5. MarketplaceService.PromptGamePassPurchaseFinished: update UI on pass purchase
	table.insert(self._connections, MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(_player: Player, passId: number, wasPurchased: boolean)
		if wasPurchased then
			local monetConfig = GameConfig.MONETIZATION
			if passId == monetConfig.VIP_PASS_ID then
				self._ownedPasses.vip = true
			elseif passId == monetConfig.CURRENCY_2X_PASS_ID then
				self._ownedPasses["2x_currency"] = true
			end
			-- Refresh passes tab if open
			if self._isOpen and self._tabFrames["PASSES"] then
				local passesFrame = self._tabFrames["PASSES"]
				for _, child in passesFrame:GetChildren() do
					if not child:IsA("UIListLayout") then
						child:Destroy()
					end
				end
				self:_populatePassesTab(passesFrame)
			end
		end
	end))

	-- 6. Connect to ProximityPrompt on RobuxShopNPC (created by EnvironmentService)
	task.spawn(function()
		local mapFolder = workspace:WaitForChild("Map", 10)
		if not mapFolder then return end
		local shopZone = mapFolder:WaitForChild("ShopZone", 10)
		if not shopZone then return end
		local robuxNPC = shopZone:WaitForChild("RobuxShopNPC", 10)
		if not robuxNPC then return end
		local prompt = robuxNPC:WaitForChild("ProximityPrompt", 5)
		if prompt then
			(prompt :: ProximityPrompt).Triggered:Connect(function()
				self:Open()
			end)
		end
	end)
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

--[[
	Open: Fire OpenRobuxShop remote to server to request shop data.
	Available at ALL times (not intermission-locked).
]]
function RobuxShopController:Open()
	if self._isOpen then return end
	local openRemote = Net:RemoteEvent("OpenRobuxShop")
	openRemote:FireServer()
end

--[[
	Close: Destroy shop UI and set state to closed.
]]
function RobuxShopController:Close()
	if not self._isOpen then return end
	self._isOpen = false
	if self._shopGui then
		self._shopGui:Destroy()
		self._shopGui = nil
	end
	self._tabButtons = {}
	self._tabFrames = {}
end

--[[
	IsOpen: Returns whether the Robux shop is currently open.
]]
function RobuxShopController:IsOpen(): boolean
	return self._isOpen
end

----------------------------------------------------------------------
-- UI Construction
----------------------------------------------------------------------

--[[
	_buildShopUI: Create/destroy pattern. Builds the entire shop UI
	from scratch each time the shop opens (clean slate).
]]
function RobuxShopController:_buildShopUI(data: any)
	-- Destroy existing shop GUI (clean slate)
	if self._shopGui then
		self._shopGui:Destroy()
		self._shopGui = nil
	end
	self._tabButtons = {}
	self._tabFrames = {}

	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if not playerGui then return end

	self._isOpen = true
	self._activeTab = "DOLLARS"

	local gui = Instance.new("ScreenGui")
	gui.Name = "RobuxShopGui"
	gui.DisplayOrder = GameConfig.MONETIZATION.SHOP_DISPLAY_ORDER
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

	-- Click overlay to close
	local overlayButton = Instance.new("TextButton")
	overlayButton.Name = "OverlayClose"
	overlayButton.Size = UDim2.new(1, 0, 1, 0)
	overlayButton.BackgroundTransparency = 1
	overlayButton.Text = ""
	overlayButton.ZIndex = 1
	overlayButton.Parent = overlay
	overlayButton.MouseButton1Click:Connect(function()
		self:Close()
	end)

	-- Main frame (centered, ~50% width, ~60% height)
	local mainFrame = Instance.new("Frame")
	mainFrame.Name = "MainFrame"
	mainFrame.Size = UDim2.new(0.5, 0, 0.6, 0)
	mainFrame.Position = UDim2.new(0.25, 0, 0.2, 0)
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

	-- Header bar
	self:_buildHeader(mainFrame)

	-- Tab bar (below header)
	self:_buildTabBar(mainFrame)

	-- Tab content frames
	local tabNames = { "DOLLARS", "STARS", "PASSES" }
	for _, tabName in tabNames do
		local tabFrame = Instance.new("ScrollingFrame")
		tabFrame.Name = tabName .. "Tab"
		tabFrame.Size = UDim2.new(1, -16, 0.72, 0)
		tabFrame.Position = UDim2.new(0, 8, 0.2, 0)
		tabFrame.BackgroundTransparency = 1
		tabFrame.BorderSizePixel = 0
		tabFrame.ScrollBarThickness = 6
		tabFrame.ScrollBarImageColor3 = NEON_CYAN
		tabFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
		tabFrame.Visible = (tabName == "DOLLARS")
		tabFrame.ZIndex = 3
		tabFrame.Parent = mainFrame

		local listLayout = Instance.new("UIListLayout")
		listLayout.FillDirection = Enum.FillDirection.Vertical
		listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		listLayout.Padding = UDim.new(0, 8)
		listLayout.SortOrder = Enum.SortOrder.LayoutOrder
		listLayout.Parent = tabFrame

		self._tabFrames[tabName] = tabFrame :: any
	end

	-- Populate tabs
	self:_populateDollarsTab(self._tabFrames["DOLLARS"] :: any)
	self:_populateStarsTab(self._tabFrames["STARS"] :: any)
	self:_populatePassesTab(self._tabFrames["PASSES"] :: any)

	-- Footer: MNTZ-06 compliance
	local footer = Instance.new("TextLabel")
	footer.Name = "Footer"
	footer.Size = UDim2.new(1, -16, 0.06, 0)
	footer.Position = UDim2.new(0, 8, 0.93, 0)
	footer.BackgroundTransparency = 1
	footer.Text = "All items earnable through gameplay"
	footer.TextColor3 = TEXT_DIM
	footer.Font = Enum.Font.Code
	footer.TextScaled = true
	footer.ZIndex = 3
	footer.Parent = mainFrame

	local footerConstraint = Instance.new("UITextSizeConstraint")
	footerConstraint.MaxTextSize = 12
	footerConstraint.Parent = footer

	-- Set initial active tab
	self:_setActiveTab("DOLLARS")
end

--[[
	_buildHeader: Title "ROBUX SHOP" + Close button.
]]
function RobuxShopController:_buildHeader(parent: Frame)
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
	title.Size = UDim2.new(0.5, 0, 1, 0)
	title.Position = UDim2.new(0.02, 0, 0, 0)
	title.BackgroundTransparency = 1
	title.Text = "ROBUX SHOP"
	title.TextColor3 = NEON_CYAN
	title.Font = Enum.Font.Code
	title.TextScaled = true
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = 4
	title.Parent = header

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MaxTextSize = 28
	titleConstraint.Parent = title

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
		self:Close()
	end)
end

--[[
	_buildTabBar: 3 tabs - DOLLARS | STARS | PASSES
]]
function RobuxShopController:_buildTabBar(parent: Frame)
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TabBar"
	tabBar.Size = UDim2.new(1, -16, 0.08, 0)
	tabBar.Position = UDim2.new(0, 8, 0.09, 0)
	tabBar.BackgroundTransparency = 1
	tabBar.ZIndex = 3
	tabBar.Parent = parent

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	tabLayout.Padding = UDim.new(0, 8)
	tabLayout.Parent = tabBar

	local tabNames = { "DOLLARS", "STARS", "PASSES" }
	local tabColors = { NEON_GOLD, NEON_CYAN, NEON_MAGENTA }

	for idx, tabName in tabNames do
		local btn = Instance.new("TextButton")
		btn.Name = tabName .. "TabBtn"
		btn.Size = UDim2.new(0.3, 0, 1, 0)
		btn.BackgroundColor3 = PANEL_DARK
		btn.Text = tabName
		btn.TextColor3 = if idx == 1 then tabColors[idx] else TEXT_DIM
		btn.Font = Enum.Font.Code
		btn.TextScaled = true
		btn.LayoutOrder = idx
		btn.ZIndex = 4
		btn.Parent = tabBar

		local btnCorner = Instance.new("UICorner")
		btnCorner.CornerRadius = UDim.new(0, 6)
		btnCorner.Parent = btn

		local btnStroke = Instance.new("UIStroke")
		btnStroke.Name = "TabStroke"
		btnStroke.Color = if idx == 1 then tabColors[idx] else Color3.fromRGB(80, 70, 100)
		btnStroke.Thickness = if idx == 1 then 2 else 1
		btnStroke.Parent = btn

		local btnConstraint = Instance.new("UITextSizeConstraint")
		btnConstraint.MaxTextSize = 16
		btnConstraint.Parent = btn

		local btnSize = Instance.new("UISizeConstraint")
		btnSize.MinSize = Vector2.new(44, 44)
		btnSize.Parent = btn

		self._tabButtons[tabName] = btn

		local capturedTab = tabName
		btn.MouseButton1Click:Connect(function()
			self:_setActiveTab(capturedTab)
		end)
	end
end

--[[
	_setActiveTab: Switch between DOLLARS, STARS, and PASSES tabs.
]]
function RobuxShopController:_setActiveTab(tabName: string)
	self._activeTab = tabName

	local tabColors = {
		DOLLARS = NEON_GOLD,
		STARS = NEON_CYAN,
		PASSES = NEON_MAGENTA,
	}

	-- Show/hide tab frames
	for name, frame in self._tabFrames do
		(frame :: any).Visible = (name == tabName)
	end

	-- Update tab button visuals
	for name, btn in self._tabButtons do
		local stroke = btn:FindFirstChild("TabStroke") :: UIStroke?
		if name == tabName then
			btn.TextColor3 = tabColors[name] or NEON_CYAN
			if stroke then
				stroke.Color = tabColors[name] or NEON_CYAN
				stroke.Thickness = 2
			end
		else
			btn.TextColor3 = TEXT_DIM
			if stroke then
				stroke.Color = Color3.fromRGB(80, 70, 100)
				stroke.Thickness = 1
			end
		end
	end
end

----------------------------------------------------------------------
-- Tab Population: DOLLARS
----------------------------------------------------------------------

--[[
	_populateDollarsTab: Display dollar currency packs with R$ price buttons.
]]
function RobuxShopController:_populateDollarsTab(tabFrame: ScrollingFrame)
	local dollarPacks = if self._shopData then self._shopData.dollarPacks else GameConfig.MONETIZATION.DOLLAR_PACKS

	for idx, pack in dollarPacks do
		self:_createCurrencyPackCard(tabFrame, pack, idx, "dollars", NEON_GOLD)
	end
end

----------------------------------------------------------------------
-- Tab Population: STARS
----------------------------------------------------------------------

--[[
	_populateStarsTab: Display star currency packs with R$ price buttons.
]]
function RobuxShopController:_populateStarsTab(tabFrame: ScrollingFrame)
	local starPacks = if self._shopData then self._shopData.starPacks else GameConfig.MONETIZATION.STAR_PACKS

	for idx, pack in starPacks do
		self:_createCurrencyPackCard(tabFrame, pack, idx, "stars", NEON_CYAN)
	end
end

--[[
	_createCurrencyPackCard: Shared card creation for dollar/star packs.
]]
function RobuxShopController:_createCurrencyPackCard(parent: ScrollingFrame, pack: any, idx: number, productType: string, accentColor: Color3)
	local isPlaceholder = (pack.productId == 0)

	local card = Instance.new("Frame")
	card.Name = "Pack_" .. idx
	card.Size = UDim2.new(0.9, 0, 0, 70)
	card.BackgroundColor3 = PANEL_DARK
	card.BorderSizePixel = 0
	card.LayoutOrder = idx
	card.ZIndex = 5
	card.Parent = parent

	local cardCorner = Instance.new("UICorner")
	cardCorner.CornerRadius = UDim.new(0, 6)
	cardCorner.Parent = card

	local cardStroke = Instance.new("UIStroke")
	cardStroke.Color = if isPlaceholder then Color3.fromRGB(60, 55, 70) else accentColor
	cardStroke.Thickness = 1
	cardStroke.Parent = card

	-- Pack label (e.g. "300 Dollars (+20%)")
	local labelText = Instance.new("TextLabel")
	labelText.Name = "PackLabel"
	labelText.Size = UDim2.new(0.6, -8, 1, 0)
	labelText.Position = UDim2.new(0, 12, 0, 0)
	labelText.BackgroundTransparency = 1
	labelText.Text = pack.label or (tostring(pack.amount) .. " " .. productType)
	labelText.TextColor3 = if isPlaceholder then TEXT_DIM else accentColor
	labelText.Font = Enum.Font.Code
	labelText.TextScaled = true
	labelText.TextXAlignment = Enum.TextXAlignment.Left
	labelText.ZIndex = 6
	labelText.Parent = card

	local labelConstraint = Instance.new("UITextSizeConstraint")
	labelConstraint.MaxTextSize = 18
	labelConstraint.Parent = labelText

	-- Robux price button
	local priceBtn = Instance.new("TextButton")
	priceBtn.Name = "PriceButton"
	priceBtn.Size = UDim2.new(0.35, -12, 0, 44)
	priceBtn.Position = UDim2.new(0.63, 0, 0.5, -22)
	priceBtn.Font = Enum.Font.Code
	priceBtn.TextScaled = true
	priceBtn.ZIndex = 7
	priceBtn.Parent = card

	local priceCorner = Instance.new("UICorner")
	priceCorner.CornerRadius = UDim.new(0, 6)
	priceCorner.Parent = priceBtn

	local priceSizeConstraint = Instance.new("UISizeConstraint")
	priceSizeConstraint.MinSize = Vector2.new(44, 44)
	priceSizeConstraint.Parent = priceBtn

	local priceTextConstraint = Instance.new("UITextSizeConstraint")
	priceTextConstraint.MaxTextSize = 16
	priceTextConstraint.Parent = priceBtn

	if isPlaceholder then
		priceBtn.Text = "COMING SOON"
		priceBtn.TextColor3 = TEXT_DIM
		priceBtn.BackgroundColor3 = BUTTON_DISABLED
		priceBtn.Active = false
		priceBtn.AutoButtonColor = false
	else
		priceBtn.Text = "R$ " .. tostring(pack.robux)
		priceBtn.TextColor3 = TEXT_WHITE
		priceBtn.BackgroundColor3 = ROBUX_GREEN
		priceBtn.AutoButtonColor = true

		local capturedType = productType
		local capturedIdx = idx
		priceBtn.MouseButton1Click:Connect(function()
			-- Fire PromptRobuxPurchase to server with productType and packIndex
			-- No custom confirm popup: native Roblox dialog handles confirmation
			self._lastPurchaseInfo = {
				productType = capturedType,
				packIndex = capturedIdx,
				packLabel = pack.label,
			}
			local promptRemote = Net:RemoteEvent("PromptRobuxPurchase")
			promptRemote:FireServer(capturedType)
		end)
	end
end

----------------------------------------------------------------------
-- Tab Population: PASSES
----------------------------------------------------------------------

--[[
	_populatePassesTab: Display VIP and 2x Currency Game Pass cards.
]]
function RobuxShopController:_populatePassesTab(tabFrame: ScrollingFrame)
	-- VIP Game Pass card
	self:_createGamePassCard(tabFrame, {
		passType = "vip",
		title = "VIP PASS",
		titleColor = NEON_GOLD,
		perks = {
			"Faster Respawn (3s)",
			"Extra Loadout Slot",
			"VIP Glow + Nametag",
		},
		owned = self._ownedPasses.vip or false,
		layoutOrder = 1,
	})

	-- 2x Currency Game Pass card
	self:_createGamePassCard(tabFrame, {
		passType = "2x_currency",
		title = "2x CURRENCY",
		titleColor = NEON_MAGENTA,
		perks = {
			"Double Dollars from kills",
			"Double Stars from pickups",
			"Applies to all gameplay earnings",
		},
		owned = self._ownedPasses["2x_currency"] or false,
		layoutOrder = 2,
	})
end

--[[
	_createGamePassCard: Create a large pass card with title, perks list, and buy/owned status.
]]
function RobuxShopController:_createGamePassCard(parent: ScrollingFrame, config: any)
	local card = Instance.new("Frame")
	card.Name = "Pass_" .. config.passType
	card.Size = UDim2.new(0.9, 0, 0, 160)
	card.BackgroundColor3 = PANEL_DARK
	card.BorderSizePixel = 0
	card.LayoutOrder = config.layoutOrder
	card.ZIndex = 5
	card.Parent = parent

	local cardCorner = Instance.new("UICorner")
	cardCorner.CornerRadius = UDim.new(0, 8)
	cardCorner.Parent = card

	local cardStroke = Instance.new("UIStroke")
	cardStroke.Color = config.titleColor
	cardStroke.Thickness = 2
	cardStroke.Parent = card

	-- Title
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, -16, 0, 28)
	title.Position = UDim2.new(0, 8, 0, 8)
	title.BackgroundTransparency = 1
	title.Text = config.title
	title.TextColor3 = config.titleColor
	title.Font = Enum.Font.Code
	title.TextScaled = true
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = 6
	title.Parent = card

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MaxTextSize = 22
	titleConstraint.Parent = title

	-- Perks list
	for perkIdx, perkText in config.perks do
		local perkLabel = Instance.new("TextLabel")
		perkLabel.Name = "Perk_" .. perkIdx
		perkLabel.Size = UDim2.new(0.6, -16, 0, 20)
		perkLabel.Position = UDim2.new(0, 16, 0, 38 + (perkIdx - 1) * 24)
		perkLabel.BackgroundTransparency = 1
		perkLabel.Text = "- " .. perkText
		perkLabel.TextColor3 = TEXT_WHITE
		perkLabel.Font = Enum.Font.Code
		perkLabel.TextScaled = true
		perkLabel.TextXAlignment = Enum.TextXAlignment.Left
		perkLabel.ZIndex = 6
		perkLabel.Parent = card

		local perkConstraint = Instance.new("UITextSizeConstraint")
		perkConstraint.MaxTextSize = 14
		perkConstraint.Parent = perkLabel
	end

	-- Buy/Owned button (right side)
	local actionBtn = Instance.new("TextButton")
	actionBtn.Name = "ActionButton"
	actionBtn.Size = UDim2.new(0.3, -12, 0, 50)
	actionBtn.Position = UDim2.new(0.68, 0, 0.5, -25)
	actionBtn.Font = Enum.Font.Code
	actionBtn.TextScaled = true
	actionBtn.ZIndex = 7
	actionBtn.Parent = card

	local actionCorner = Instance.new("UICorner")
	actionCorner.CornerRadius = UDim.new(0, 6)
	actionCorner.Parent = actionBtn

	local actionSizeConstraint = Instance.new("UISizeConstraint")
	actionSizeConstraint.MinSize = Vector2.new(44, 44)
	actionSizeConstraint.Parent = actionBtn

	local actionTextConstraint = Instance.new("UITextSizeConstraint")
	actionTextConstraint.MaxTextSize = 18
	actionTextConstraint.Parent = actionBtn

	if config.owned then
		actionBtn.Text = "OWNED"
		actionBtn.TextColor3 = BUTTON_GREEN
		actionBtn.BackgroundColor3 = BUTTON_DISABLED
		actionBtn.Active = false
		actionBtn.AutoButtonColor = false

		-- Green "OWNED" badge overlay
		local badge = Instance.new("Frame")
		badge.Name = "OwnedBadge"
		badge.Size = UDim2.new(0.3, -12, 0, 20)
		badge.Position = UDim2.new(0.68, 0, 0, 8)
		badge.BackgroundColor3 = BUTTON_GREEN
		badge.BackgroundTransparency = 0.5
		badge.ZIndex = 7
		badge.Parent = card

		local badgeCorner = Instance.new("UICorner")
		badgeCorner.CornerRadius = UDim.new(0, 4)
		badgeCorner.Parent = badge

		local badgeLabel = Instance.new("TextLabel")
		badgeLabel.Name = "BadgeText"
		badgeLabel.Size = UDim2.new(1, 0, 1, 0)
		badgeLabel.BackgroundTransparency = 1
		badgeLabel.Text = "OWNED"
		badgeLabel.TextColor3 = TEXT_WHITE
		badgeLabel.Font = Enum.Font.Code
		badgeLabel.TextScaled = true
		badgeLabel.ZIndex = 8
		badgeLabel.Parent = badge

		local badgeTextConstraint = Instance.new("UITextSizeConstraint")
		badgeTextConstraint.MaxTextSize = 12
		badgeTextConstraint.Parent = badgeLabel
	else
		actionBtn.Text = "BUY"
		actionBtn.TextColor3 = TEXT_WHITE
		actionBtn.BackgroundColor3 = ROBUX_GREEN
		actionBtn.AutoButtonColor = true

		local capturedPassType = config.passType
		actionBtn.MouseButton1Click:Connect(function()
			self._lastPurchaseInfo = {
				productType = "pass",
				passType = capturedPassType,
				passTitle = config.title,
			}
			local promptRemote = Net:RemoteEvent("PromptGamePassPurchase")
			promptRemote:FireServer(capturedPassType)
		end)
	end
end

----------------------------------------------------------------------
-- Purchase Success Effect
----------------------------------------------------------------------

--[[
	_showPurchaseSuccess: Large neon particle explosion + sound + confirmation popup.
	Per user decision: "Grosser Erfolgseffekt bei Kauf"
]]
function RobuxShopController:_showPurchaseSuccess(productInfo: string)
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if not playerGui then return end

	-- Create temporary ScreenGui for effects
	local effectGui = Instance.new("ScreenGui")
	effectGui.Name = "PurchaseSuccessEffect"
	effectGui.DisplayOrder = 200
	effectGui.ResetOnSpawn = false
	effectGui.IgnoreGuiInset = true
	effectGui.Parent = playerGui

	-- 1. Neon particle burst: 20 small colored squares flying outward from center
	local particleColors = { NEON_CYAN, NEON_GOLD, NEON_MAGENTA }

	for i = 1, 20 do
		local particle = Instance.new("Frame")
		particle.Name = "Particle_" .. i
		particle.Size = UDim2.new(0, math.random(6, 14), 0, math.random(6, 14))
		particle.Position = UDim2.new(0.5, -5, 0.5, -5) -- Center of screen
		particle.BackgroundColor3 = particleColors[math.random(1, #particleColors)]
		particle.BorderSizePixel = 0
		particle.ZIndex = 10
		particle.Parent = effectGui

		local particleCorner = Instance.new("UICorner")
		particleCorner.CornerRadius = UDim.new(0, 2)
		particleCorner.Parent = particle

		-- Random direction and distance
		local angle = math.rad(math.random(0, 360))
		local distance = math.random(150, 400)
		local targetX = 0.5 + math.cos(angle) * 0.3
		local targetY = 0.5 + math.sin(angle) * 0.3
		local targetOffsetX = math.cos(angle) * distance
		local targetOffsetY = math.sin(angle) * distance

		-- Fly outward and fade
		TweenService:Create(particle, TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(targetX, targetOffsetX, targetY, targetOffsetY),
			BackgroundTransparency = 1,
			Rotation = math.random(-360, 360),
		}):Play()
	end

	-- 2. Success sound (placeholder-guarded client-side sound)
	local sound = Instance.new("Sound")
	sound.Name = "PurchaseSuccessSFX"
	sound.SoundId = "rbxassetid://0" -- Placeholder
	sound.Volume = 0.7
	sound.Parent = playerGui

	if sound.SoundId ~= "rbxassetid://0" and sound.SoundId ~= "" then
		sound:Play()
	end
	task.delay(2, function()
		if sound and sound.Parent then
			sound:Destroy()
		end
	end)

	-- 3. Confirmation popup with scale-bounce tween
	local popupLabel = Instance.new("TextLabel")
	popupLabel.Name = "SuccessPopup"
	popupLabel.Size = UDim2.new(0.4, 0, 0, 50)
	popupLabel.Position = UDim2.new(0.3, 0, 0.4, 0)
	popupLabel.AnchorPoint = Vector2.new(0, 0)
	popupLabel.BackgroundTransparency = 1
	popupLabel.Text = "PURCHASE COMPLETE!"
	popupLabel.TextColor3 = NEON_GOLD
	popupLabel.Font = Enum.Font.Code
	popupLabel.TextScaled = true
	popupLabel.TextStrokeTransparency = 0.5
	popupLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	popupLabel.ZIndex = 15
	popupLabel.Parent = effectGui

	local popupConstraint = Instance.new("UITextSizeConstraint")
	popupConstraint.MaxTextSize = 36
	popupConstraint.Parent = popupLabel

	-- Use UIScale for bounce effect
	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 0.5
	uiScale.Parent = popupLabel

	-- Bounce: 0.5 -> 1.1 -> 1.0
	local bounceUp = TweenService:Create(uiScale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Scale = 1.1,
	})
	bounceUp:Play()

	bounceUp.Completed:Connect(function()
		TweenService:Create(uiScale, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), {
			Scale = 1.0,
		}):Play()
	end)

	-- Subtext with purchase info
	local purchaseLabel = self._lastPurchaseInfo and self._lastPurchaseInfo.packLabel
	if purchaseLabel then
		local subLabel = Instance.new("TextLabel")
		subLabel.Name = "SubText"
		subLabel.Size = UDim2.new(0.3, 0, 0, 30)
		subLabel.Position = UDim2.new(0.35, 0, 0.47, 0)
		subLabel.BackgroundTransparency = 1
		subLabel.Text = "+" .. purchaseLabel
		subLabel.TextColor3 = TEXT_WHITE
		subLabel.Font = Enum.Font.Code
		subLabel.TextScaled = true
		subLabel.TextStrokeTransparency = 0.7
		subLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
		subLabel.ZIndex = 15
		subLabel.Parent = effectGui

		local subConstraint = Instance.new("UITextSizeConstraint")
		subConstraint.MaxTextSize = 22
		subConstraint.Parent = subLabel
	end

	-- Fade out after 3 seconds
	task.delay(3, function()
		if effectGui and effectGui.Parent then
			-- Fade all text
			for _, child in effectGui:GetChildren() do
				if child:IsA("TextLabel") then
					TweenService:Create(child, TweenInfo.new(0.5, Enum.EasingStyle.Linear), {
						TextTransparency = 1,
						TextStrokeTransparency = 1,
					}):Play()
				end
			end
			-- Destroy after fade
			task.delay(0.6, function()
				if effectGui and effectGui.Parent then
					effectGui:Destroy()
				end
			end)
		end
	end)
end

----------------------------------------------------------------------
-- Purchase Error Feedback
----------------------------------------------------------------------

--[[
	_showPurchaseError: Red panel with error message and RETRY button.
	Per user decision: "klare Fehlermeldung mit Option zum Erneut-Versuchen"
]]
function RobuxShopController:_showPurchaseError(reason: string)
	-- Show error popup inside the shop if it's open
	local shopGui = self._shopGui
	if not shopGui then return end

	-- Remove any existing error popup
	local existing = shopGui:FindFirstChild("ErrorPopup")
	if existing then
		existing:Destroy()
	end

	local errorPanel = Instance.new("Frame")
	errorPanel.Name = "ErrorPopup"
	errorPanel.Size = UDim2.new(0.4, 0, 0.15, 0)
	errorPanel.Position = UDim2.new(0.3, 0, 0.75, 0)
	errorPanel.BackgroundColor3 = Color3.fromRGB(40, 10, 10)
	errorPanel.BorderSizePixel = 0
	errorPanel.ZIndex = 20
	errorPanel.Parent = shopGui

	local errorCorner = Instance.new("UICorner")
	errorCorner.CornerRadius = UDim.new(0, 8)
	errorCorner.Parent = errorPanel

	local errorStroke = Instance.new("UIStroke")
	errorStroke.Color = BUTTON_RED
	errorStroke.Thickness = 2
	errorStroke.Parent = errorPanel

	-- Error message
	local errorLabel = Instance.new("TextLabel")
	errorLabel.Name = "ErrorText"
	errorLabel.Size = UDim2.new(0.6, -8, 0.6, 0)
	errorLabel.Position = UDim2.new(0.02, 0, 0.1, 0)
	errorLabel.BackgroundTransparency = 1
	errorLabel.Text = reason or "Purchase failed. Please try again."
	errorLabel.TextColor3 = BUTTON_RED
	errorLabel.Font = Enum.Font.Code
	errorLabel.TextScaled = true
	errorLabel.TextXAlignment = Enum.TextXAlignment.Left
	errorLabel.TextWrapped = true
	errorLabel.ZIndex = 21
	errorLabel.Parent = errorPanel

	local errorTextConstraint = Instance.new("UITextSizeConstraint")
	errorTextConstraint.MaxTextSize = 14
	errorTextConstraint.Parent = errorLabel

	-- RETRY button
	local retryBtn = Instance.new("TextButton")
	retryBtn.Name = "RetryButton"
	retryBtn.Size = UDim2.new(0.3, -8, 0.5, 0)
	retryBtn.Position = UDim2.new(0.65, 0, 0.25, 0)
	retryBtn.BackgroundColor3 = ROBUX_GREEN
	retryBtn.Text = "RETRY"
	retryBtn.TextColor3 = TEXT_WHITE
	retryBtn.Font = Enum.Font.Code
	retryBtn.TextScaled = true
	retryBtn.ZIndex = 22
	retryBtn.Parent = errorPanel

	local retryCorner = Instance.new("UICorner")
	retryCorner.CornerRadius = UDim.new(0, 6)
	retryCorner.Parent = retryBtn

	local retrySizeConstraint = Instance.new("UISizeConstraint")
	retrySizeConstraint.MinSize = Vector2.new(44, 44)
	retrySizeConstraint.Parent = retryBtn

	local retryTextConstraint = Instance.new("UITextSizeConstraint")
	retryTextConstraint.MaxTextSize = 16
	retryTextConstraint.Parent = retryBtn

	retryBtn.MouseButton1Click:Connect(function()
		-- Re-fire the same purchase request
		if self._lastPurchaseInfo then
			local info = self._lastPurchaseInfo
			if info.productType == "pass" then
				local promptRemote = Net:RemoteEvent("PromptGamePassPurchase")
				promptRemote:FireServer(info.passType)
			else
				local promptRemote = Net:RemoteEvent("PromptRobuxPurchase")
				promptRemote:FireServer(info.productType)
			end
		end
		-- Remove error popup
		if errorPanel and errorPanel.Parent then
			errorPanel:Destroy()
		end
	end)

	-- Auto-remove error after 8 seconds
	task.delay(8, function()
		if errorPanel and errorPanel.Parent then
			TweenService:Create(errorPanel, TweenInfo.new(0.5, Enum.EasingStyle.Linear), {
				BackgroundTransparency = 1,
			}):Play()
			task.delay(0.6, function()
				if errorPanel and errorPanel.Parent then
					errorPanel:Destroy()
				end
			end)
		end
	end)
end

return RobuxShopController
