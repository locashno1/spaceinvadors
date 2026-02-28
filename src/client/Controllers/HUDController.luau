--!strict
--[[
	HUDController.luau
	Complete HUD system for Galactic Defenders.

	Creates and manages all player-facing UI elements: player HP bar,
	base HP bar, dollar/star currency counters, wave info display,
	3-slot weapon bar with ammo/reload, killfeed with auto-fade,
	and Tab scoreboard overlay.

	All UI uses retro-arcade style: Enum.Font.Code, hard edges,
	neon cyan accents (GameConfig.HUD palette). Scale-based sizing
	for responsive mobile-friendly layouts with 44px minimum touch
	targets on weapon slots.

	Remote connections: Humanoid.HealthChanged, BaseHPUpdate,
	WaveUpdate, EnemyDied, GameStateUpdate, KillFeedEntry,
	BaseDamageEntry, AmmoUpdate, ReloadStarted, ReloadCompleted,
	WeaponEquipped, ScoreboardData, PlayerDataLoaded.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: HUD-01 through HUD-10
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Packages.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local HUDController = {}

local LocalPlayer = Players.LocalPlayer

----------------------------------------------------------------------
-- UI element references
----------------------------------------------------------------------

HUDController._hudGui = nil :: ScreenGui?
HUDController._playerHPFill = nil :: Frame?
HUDController._playerHPLabel = nil :: TextLabel?
HUDController._baseHPFill = nil :: Frame?
HUDController._baseHPLabel = nil :: TextLabel?
HUDController._dollarLabel = nil :: TextLabel?
HUDController._starLabel = nil :: TextLabel?
HUDController._waveInfoLabel = nil :: TextLabel?
HUDController._weaponSlots = {} :: { Frame }
HUDController._weaponSlotLabels = {} :: { TextLabel }
HUDController._ammoLabel = nil :: TextLabel?
HUDController._reloadBar = nil :: Frame?
HUDController._killfeedContainer = nil :: Frame?
HUDController._scoreboardGui = nil :: ScreenGui?
HUDController._scoreboardFrame = nil :: Frame?
HUDController._scoreboardContent = nil :: Frame?
HUDController._notificationContainer = nil :: Frame?

----------------------------------------------------------------------
-- State tracking
----------------------------------------------------------------------

HUDController._currentDollars = 0 :: number
HUDController._targetDollars = 0 :: number
HUDController._currentStars = 0 :: number
HUDController._targetStars = 0 :: number
HUDController._currentWave = 0 :: number
HUDController._enemiesRemaining = 0 :: number
HUDController._gameState = "Idle" :: string
HUDController._countdownEndTime = 0 :: number
HUDController._isReloading = false :: boolean
HUDController._reloadStartTime = 0 :: number
HUDController._reloadDuration = 0 :: number
HUDController._activeSlot = 1 :: number
HUDController._lastAmmo = 0 :: number
HUDController._lastMaxAmmo = 0 :: number
HUDController._playerMaxHP = 100 :: number
HUDController._renderConn = nil :: any

-- Lazy controller reference
local WeaponController: any = nil

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization.
	Creates all UI elements in the ScreenGui hierarchy.
]]
function HUDController:OnInit()
	self._currentDollars = 0
	self._targetDollars = 0
	self._currentStars = 0
	self._targetStars = 0
	self._currentWave = 0
	self._enemiesRemaining = 0
	self._gameState = "Idle"
	self._countdownEndTime = 0
	self._isReloading = false
	self._reloadStartTime = 0
	self._reloadDuration = 0
	self._activeSlot = 1
	self._lastAmmo = 0
	self._lastMaxAmmo = 0
	self._playerMaxHP = GameConfig.PLAYER.MAX_HP
	self._weaponSlots = {}
	self._weaponSlotLabels = {}

	-- Build entire UI tree synchronously
	self:_createHUDGui()
	self:_createPlayerHPSection()
	self:_createBaseHPSection()
	self:_createCurrencySection()
	self:_createWaveInfoSection()
	self:_createWeaponBarSection()
	self:_createKillfeedSection()
	self:_createScoreboardSection()
	self:_createNotificationSection()
	self:_createRobuxShopButton()
end

--[[
	OnStart: Async startup after all controllers initialized.
	Resolves references, connects remotes, starts render loop.
]]
function HUDController:OnStart()
	-- Resolve WeaponController reference (lazy pcall, same pattern as other controllers)
	local ok, weaponCtrl = pcall(function()
		return require(script.Parent:FindFirstChild("WeaponController"))
	end)
	if ok and weaponCtrl then
		WeaponController = weaponCtrl
	end

	-- Connect all remotes
	self:_connectRemotes()

	-- Start render loop
	self:_startRenderLoop()

	-- Read initial player HP from Humanoid
	local character = LocalPlayer.Character
	if character then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			self._playerMaxHP = humanoid.MaxHealth
			self:_updateHPBar(self._playerHPFill, humanoid.Health / humanoid.MaxHealth)
			if self._playerHPLabel then
				self._playerHPLabel.Text = string.format("HP: %d/%d", math.ceil(humanoid.Health), math.ceil(humanoid.MaxHealth))
			end
		end
	end

	-- Read initial data from WeaponController if available
	if WeaponController then
		local currentAmmo, maxAmmo = WeaponController:GetCurrentAmmo()
		self._lastAmmo = currentAmmo
		self._lastMaxAmmo = maxAmmo
		if self._ammoLabel then
			self._ammoLabel.Text = string.format("%d/%d", currentAmmo, maxAmmo)
		end
	end

	-- Hide WeaponController's mobile switch GUI if it exists (HUD weapon bar replaces it)
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if playerGui then
		local existingGui = playerGui:FindFirstChild("WeaponSwitchGui")
		if existingGui then
			(existingGui :: ScreenGui).Enabled = false
		end
	end
end

----------------------------------------------------------------------
-- UI Creation Methods (all private)
----------------------------------------------------------------------

--[[
	_createHUDGui: Create main ScreenGui, parent to PlayerGui.
]]
function HUDController:_createHUDGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "HUDGui"
	gui.DisplayOrder = GameConfig.HUD.DISPLAY_ORDER_HUD
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 10)

	self._hudGui = gui
end

--[[
	_createPlayerHPSection: Top-left HP bar with smooth tween animation.
	HUD-01: Player HP bar displayed top-left.
]]
function HUDController:_createPlayerHPSection()
	local gui = self._hudGui
	if not gui then
		return
	end

	local container = Instance.new("Frame")
	container.Name = "PlayerHP"
	container.Position = UDim2.new(0.02, 0, 0.02, 0)
	container.Size = UDim2.new(0.18, 0, 0.035, 0)
	container.BackgroundColor3 = GameConfig.HUD.PANEL_BG
	container.BorderSizePixel = 0
	container.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Color = GameConfig.HUD.PANEL_BORDER
	stroke.Thickness = GameConfig.HUD.BORDER_THICKNESS
	stroke.Parent = container

	-- Aspect ratio to maintain proportions
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 5.14 -- ~18%/3.5% width/height ratio
	aspect.AspectType = Enum.AspectType.ScaleWithParentSize
	aspect.DominantAxis = Enum.DominantAxis.Width
	aspect.Parent = container

	-- Fill frame (HP bar)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.new(1, 0, 1, 0)
	fill.BackgroundColor3 = GameConfig.HUD.HP_BAR_COLOR
	fill.BorderSizePixel = 0
	fill.ZIndex = 2
	fill.Parent = container

	-- Label overlay
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = string.format("HP: %d/%d", GameConfig.PLAYER.MAX_HP, GameConfig.PLAYER.MAX_HP)
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.Font = Enum.Font.Code
	label.TextScaled = true
	label.ZIndex = 3
	label.Parent = container

	local textConstraint = Instance.new("UITextSizeConstraint")
	textConstraint.MaxTextSize = 16
	textConstraint.Parent = label

	self._playerHPFill = fill
	self._playerHPLabel = label
end

--[[
	_createBaseHPSection: Top-center base HP bar with same visual style.
	HUD-02: Base HP bar displayed top-center.
]]
function HUDController:_createBaseHPSection()
	local gui = self._hudGui
	if not gui then
		return
	end

	local container = Instance.new("Frame")
	container.Name = "BaseHP"
	container.Position = UDim2.new(0.35, 0, 0.02, 0)
	container.Size = UDim2.new(0.3, 0, 0.035, 0)
	container.BackgroundColor3 = GameConfig.HUD.PANEL_BG
	container.BorderSizePixel = 0
	container.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Color = GameConfig.HUD.PANEL_BORDER
	stroke.Thickness = GameConfig.HUD.BORDER_THICKNESS
	stroke.Parent = container

	-- Fill frame (base HP bar)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.new(1, 0, 1, 0)
	fill.BackgroundColor3 = GameConfig.HUD.HP_BAR_COLOR
	fill.BorderSizePixel = 0
	fill.ZIndex = 2
	fill.Parent = container

	-- Label overlay
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = string.format("BASE: %d/%d", GameConfig.BASE.MAX_HP, GameConfig.BASE.MAX_HP)
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.Font = Enum.Font.Code
	label.TextScaled = true
	label.ZIndex = 3
	label.Parent = container

	local textConstraint = Instance.new("UITextSizeConstraint")
	textConstraint.MaxTextSize = 16
	textConstraint.Parent = label

	self._baseHPFill = fill
	self._baseHPLabel = label
end

--[[
	_createCurrencySection: Top-right dollar + star counters with odometer animation.
	HUD-03: Dollar counter displayed top-right.
	HUD-04: Star counter displayed next to Dollar counter.
]]
function HUDController:_createCurrencySection()
	local gui = self._hudGui
	if not gui then
		return
	end

	local container = Instance.new("Frame")
	container.Name = "Currency"
	container.Position = UDim2.new(0.78, 0, 0.02, 0)
	container.Size = UDim2.new(0.2, 0, 0.07, 0)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = container

	-- Dollar row
	local dollarRow = Instance.new("Frame")
	dollarRow.Name = "DollarRow"
	dollarRow.Size = UDim2.new(1, 0, 0.45, 0)
	dollarRow.BackgroundTransparency = 1
	dollarRow.LayoutOrder = 1
	dollarRow.Parent = container

	local dollarIcon = Instance.new("TextLabel")
	dollarIcon.Name = "Icon"
	dollarIcon.Size = UDim2.new(0.15, 0, 1, 0)
	dollarIcon.Position = UDim2.new(0, 0, 0, 0)
	dollarIcon.BackgroundTransparency = 1
	dollarIcon.Text = "$"
	dollarIcon.TextColor3 = Color3.fromRGB(255, 200, 0) -- Gold for dollar icon
	dollarIcon.Font = Enum.Font.Code
	dollarIcon.TextScaled = true
	dollarIcon.TextXAlignment = Enum.TextXAlignment.Right
	dollarIcon.Parent = dollarRow

	local dollarIconConstraint = Instance.new("UITextSizeConstraint")
	dollarIconConstraint.MaxTextSize = 18
	dollarIconConstraint.Parent = dollarIcon

	local dollarLabel = Instance.new("TextLabel")
	dollarLabel.Name = "Value"
	dollarLabel.Size = UDim2.new(0.8, 0, 1, 0)
	dollarLabel.Position = UDim2.new(0.2, 0, 0, 0)
	dollarLabel.BackgroundTransparency = 1
	dollarLabel.Text = "0"
	dollarLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	dollarLabel.Font = Enum.Font.Code
	dollarLabel.TextScaled = true
	dollarLabel.TextXAlignment = Enum.TextXAlignment.Left
	dollarLabel.Parent = dollarRow

	local dollarConstraint = Instance.new("UITextSizeConstraint")
	dollarConstraint.MaxTextSize = 18
	dollarConstraint.Parent = dollarLabel

	self._dollarLabel = dollarLabel

	-- Star row
	local starRow = Instance.new("Frame")
	starRow.Name = "StarRow"
	starRow.Size = UDim2.new(1, 0, 0.45, 0)
	starRow.BackgroundTransparency = 1
	starRow.LayoutOrder = 2
	starRow.Parent = container

	local starIcon = Instance.new("TextLabel")
	starIcon.Name = "Icon"
	starIcon.Size = UDim2.new(0.15, 0, 1, 0)
	starIcon.Position = UDim2.new(0, 0, 0, 0)
	starIcon.BackgroundTransparency = 1
	starIcon.Text = "*"
	starIcon.TextColor3 = Color3.fromRGB(0, 220, 255) -- Cyan for star icon
	starIcon.Font = Enum.Font.Code
	starIcon.TextScaled = true
	starIcon.TextXAlignment = Enum.TextXAlignment.Right
	starIcon.Parent = starRow

	local starIconConstraint = Instance.new("UITextSizeConstraint")
	starIconConstraint.MaxTextSize = 18
	starIconConstraint.Parent = starIcon

	local starLabel = Instance.new("TextLabel")
	starLabel.Name = "Value"
	starLabel.Size = UDim2.new(0.8, 0, 1, 0)
	starLabel.Position = UDim2.new(0.2, 0, 0, 0)
	starLabel.BackgroundTransparency = 1
	starLabel.Text = "0"
	starLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	starLabel.Font = Enum.Font.Code
	starLabel.TextScaled = true
	starLabel.TextXAlignment = Enum.TextXAlignment.Left
	starLabel.Parent = starRow

	local starConstraint = Instance.new("UITextSizeConstraint")
	starConstraint.MaxTextSize = 18
	starConstraint.Parent = starLabel

	self._starLabel = starLabel
end

--[[
	_createWaveInfoSection: Below base HP bar, centered wave/enemy count.
	HUD-06: Wave info displayed during combat.
	HUD-09: Wave countdown between waves.
]]
function HUDController:_createWaveInfoSection()
	local gui = self._hudGui
	if not gui then
		return
	end

	local label = Instance.new("TextLabel")
	label.Name = "WaveInfo"
	label.Position = UDim2.new(0.35, 0, 0.065, 0)
	label.Size = UDim2.new(0.3, 0, 0.03, 0)
	label.BackgroundTransparency = 1
	label.Text = ""
	label.TextColor3 = GameConfig.HUD.PANEL_BORDER -- Cyan
	label.Font = Enum.Font.Code
	label.TextScaled = true
	label.Parent = gui

	local textConstraint = Instance.new("UITextSizeConstraint")
	textConstraint.MaxTextSize = 16
	textConstraint.Parent = label

	self._waveInfoLabel = label
end

--[[
	_createWeaponBarSection: Bottom-center 3-slot weapon bar with ammo and reload.
	HUD-05: Active weapon + ammo/cooldown displayed bottom-center.
	HUD-10: Mobile-compatible with 44px minimum touch targets.
]]
function HUDController:_createWeaponBarSection()
	local gui = self._hudGui
	if not gui then
		return
	end

	local container = Instance.new("Frame")
	container.Name = "WeaponBar"
	container.Position = UDim2.new(0.35, 0, 0.88, 0)
	container.Size = UDim2.new(0.3, 0, 0.1, 0)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0.02, 0)
	layout.Parent = container

	-- Create 3 weapon slots
	for i = 1, 3 do
		local slot = Instance.new("Frame")
		slot.Name = "Slot" .. i
		slot.Size = UDim2.new(0.3, 0, 0.9, 0)
		slot.BackgroundColor3 = GameConfig.HUD.SLOT_BG
		slot.BackgroundTransparency = 0.3
		slot.BorderSizePixel = 0
		slot.Parent = container

		-- Mobile touch target minimum size
		local sizeConstraint = Instance.new("UISizeConstraint")
		sizeConstraint.MinSize = Vector2.new(44, 44)
		sizeConstraint.Parent = slot

		local slotStroke = Instance.new("UIStroke")
		slotStroke.Name = "SlotStroke"
		if i == 1 then
			slotStroke.Color = GameConfig.HUD.SLOT_BORDER_ACTIVE
		else
			slotStroke.Color = GameConfig.HUD.SLOT_BORDER_INACTIVE
		end
		slotStroke.Thickness = GameConfig.HUD.BORDER_THICKNESS
		slotStroke.Parent = slot

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = slot

		-- Weapon name label (top half of slot)
		local nameLabel = Instance.new("TextLabel")
		nameLabel.Name = "WeaponName"
		nameLabel.Size = UDim2.new(1, 0, 0.5, 0)
		nameLabel.Position = UDim2.new(0, 0, 0.05, 0)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Text = if i == 1 then "PISTOL" else ""
		nameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
		nameLabel.Font = Enum.Font.Code
		nameLabel.TextScaled = true
		nameLabel.Parent = slot

		local nameConstraint = Instance.new("UITextSizeConstraint")
		nameConstraint.MaxTextSize = 14
		nameConstraint.Parent = nameLabel

		-- Clickable button overlay for mobile weapon switching
		local button = Instance.new("TextButton")
		button.Name = "ClickTarget"
		button.Size = UDim2.new(1, 0, 1, 0)
		button.BackgroundTransparency = 1
		button.Text = ""
		button.ZIndex = 5
		button.Parent = slot

		local slotIndex = i -- Capture for closure
		button.MouseButton1Click:Connect(function()
			-- Fire SwitchWeaponSlot remote on click
			local switchRemote = Net:RemoteEvent("SwitchWeaponSlot")
			switchRemote:FireServer(slotIndex)
		end)

		self._weaponSlots[i] = slot
		self._weaponSlotLabels[i] = nameLabel
	end

	-- Ammo display below weapon bar
	local ammoContainer = Instance.new("Frame")
	ammoContainer.Name = "AmmoDisplay"
	ammoContainer.Position = UDim2.new(0.35, 0, 0.975, 0)
	ammoContainer.Size = UDim2.new(0.3, 0, 0.025, 0)
	ammoContainer.BackgroundTransparency = 1
	ammoContainer.BorderSizePixel = 0
	ammoContainer.Parent = gui

	local ammoLabel = Instance.new("TextLabel")
	ammoLabel.Name = "AmmoLabel"
	ammoLabel.Size = UDim2.new(0.5, 0, 1, 0)
	ammoLabel.Position = UDim2.new(0.25, 0, 0, 0)
	ammoLabel.BackgroundTransparency = 1
	ammoLabel.Text = "0/0"
	ammoLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	ammoLabel.Font = Enum.Font.Code
	ammoLabel.TextScaled = true
	ammoLabel.TextXAlignment = Enum.TextXAlignment.Center
	ammoLabel.Parent = ammoContainer

	local ammoConstraint = Instance.new("UITextSizeConstraint")
	ammoConstraint.MaxTextSize = 14
	ammoConstraint.Parent = ammoLabel

	self._ammoLabel = ammoLabel

	-- Reload bar inside the active weapon slot (bottom strip)
	-- Placed inside slot 1 initially; moved when active slot changes
	local activeSlot = self._weaponSlots[1]
	if activeSlot then
		local reloadBar = Instance.new("Frame")
		reloadBar.Name = "ReloadBar"
		reloadBar.Size = UDim2.new(0, 0, 0.08, 0)
		reloadBar.Position = UDim2.new(0, 0, 0.92, 0)
		reloadBar.BackgroundColor3 = GameConfig.HUD.HP_BAR_COLOR -- Cyan reload bar
		reloadBar.BorderSizePixel = 0
		reloadBar.ZIndex = 4
		reloadBar.Parent = activeSlot

		self._reloadBar = reloadBar
	end
end

--[[
	_createKillfeedSection: Right side killfeed container.
	HUD-07: Killfeed on right side showing who destroyed which enemy.
]]
function HUDController:_createKillfeedSection()
	local gui = self._hudGui
	if not gui then
		return
	end

	local container = Instance.new("Frame")
	container.Name = "Killfeed"
	container.Position = UDim2.new(0.65, 0, 0.15, 0)
	container.Size = UDim2.new(0.33, 0, 0.4, 0)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = container

	self._killfeedContainer = container
end

--[[
	_createScoreboardSection: Separate ScreenGui for scoreboard overlay.
	HUD-08: Scoreboard on Tab key showing kills, dollars, and damage per player.
]]
function HUDController:_createScoreboardSection()
	local scoreboardGui = Instance.new("ScreenGui")
	scoreboardGui.Name = "ScoreboardGui"
	scoreboardGui.DisplayOrder = GameConfig.HUD.DISPLAY_ORDER_SCOREBOARD
	scoreboardGui.ResetOnSpawn = false
	scoreboardGui.IgnoreGuiInset = true
	scoreboardGui.Enabled = false -- Hidden by default
	scoreboardGui.Parent = LocalPlayer:WaitForChild("PlayerGui", 10)

	self._scoreboardGui = scoreboardGui

	-- Full-screen dim overlay
	local dimFrame = Instance.new("Frame")
	dimFrame.Name = "DimOverlay"
	dimFrame.Size = UDim2.new(1, 0, 1, 0)
	dimFrame.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	dimFrame.BackgroundTransparency = GameConfig.HUD.SCOREBOARD_OVERLAY_TRANSPARENCY
	dimFrame.BorderSizePixel = 0
	dimFrame.Parent = scoreboardGui

	-- Centered scoreboard frame
	local scoreFrame = Instance.new("Frame")
	scoreFrame.Name = "ScoreboardFrame"
	scoreFrame.Size = UDim2.new(0.5, 0, 0.6, 0)
	scoreFrame.Position = UDim2.new(0.25, 0, 0.2, 0)
	scoreFrame.BackgroundColor3 = GameConfig.HUD.PANEL_BG
	scoreFrame.BorderSizePixel = 0
	scoreFrame.Parent = scoreboardGui

	local scoreStroke = Instance.new("UIStroke")
	scoreStroke.Color = GameConfig.HUD.PANEL_BORDER
	scoreStroke.Thickness = GameConfig.HUD.BORDER_THICKNESS
	scoreStroke.Parent = scoreFrame

	local scorePadding = Instance.new("UIPadding")
	scorePadding.PaddingTop = UDim.new(0, 8)
	scorePadding.PaddingBottom = UDim.new(0, 8)
	scorePadding.PaddingLeft = UDim.new(0, 12)
	scorePadding.PaddingRight = UDim.new(0, 12)
	scorePadding.Parent = scoreFrame

	self._scoreboardFrame = scoreFrame

	-- Title
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0.1, 0)
	title.Position = UDim2.new(0, 0, 0, 0)
	title.BackgroundTransparency = 1
	title.Text = "SCOREBOARD"
	title.TextColor3 = GameConfig.HUD.PANEL_BORDER -- Cyan
	title.Font = Enum.Font.Code
	title.TextScaled = true
	title.Parent = scoreFrame

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MaxTextSize = 22
	titleConstraint.Parent = title

	-- Header row
	local headerRow = Instance.new("Frame")
	headerRow.Name = "Header"
	headerRow.Size = UDim2.new(1, 0, 0.08, 0)
	headerRow.Position = UDim2.new(0, 0, 0.12, 0)
	headerRow.BackgroundTransparency = 1
	headerRow.Parent = scoreFrame

	local headerColumns = { "PLAYER", "KILLS", "DOLLARS", "DAMAGE" }
	local headerWidths = { 0.4, 0.2, 0.2, 0.2 }
	local xOffset = 0
	for idx, colName in headerColumns do
		local colLabel = Instance.new("TextLabel")
		colLabel.Name = "Header_" .. colName
		colLabel.Size = UDim2.new(headerWidths[idx], 0, 1, 0)
		colLabel.Position = UDim2.new(xOffset, 0, 0, 0)
		colLabel.BackgroundTransparency = 1
		colLabel.Text = colName
		colLabel.TextColor3 = GameConfig.HUD.PANEL_BORDER -- Cyan headers
		colLabel.Font = Enum.Font.Code
		colLabel.TextScaled = true
		colLabel.TextXAlignment = if idx == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
		colLabel.Parent = headerRow

		local colConstraint = Instance.new("UITextSizeConstraint")
		colConstraint.MaxTextSize = 14
		colConstraint.Parent = colLabel

		xOffset += headerWidths[idx]
	end

	-- Divider line below header
	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.Size = UDim2.new(1, 0, 0, 2)
	divider.Position = UDim2.new(0, 0, 0.21, 0)
	divider.BackgroundColor3 = GameConfig.HUD.PANEL_BORDER
	divider.BorderSizePixel = 0
	divider.Parent = scoreFrame

	-- Content area for player rows
	local contentArea = Instance.new("Frame")
	contentArea.Name = "Content"
	contentArea.Size = UDim2.new(1, 0, 0.75, 0)
	contentArea.Position = UDim2.new(0, 0, 0.23, 0)
	contentArea.BackgroundTransparency = 1
	contentArea.Parent = scoreFrame

	local contentLayout = Instance.new("UIListLayout")
	contentLayout.FillDirection = Enum.FillDirection.Vertical
	contentLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contentLayout.Padding = UDim.new(0, 2)
	contentLayout.Parent = contentArea

	self._scoreboardContent = contentArea
end

--[[
	_createNotificationSection: Left-side notification stack for multiplayer events.
	Notifications slide in from the left and auto-fade after 5 seconds.
	Supports: player join/leave, Endlos milestones, wave modifiers.
]]
function HUDController:_createNotificationSection()
	local gui = self._hudGui
	if not gui then
		return
	end

	local container = Instance.new("Frame")
	container.Name = "Notifications"
	container.Position = UDim2.new(0.02, 0, 0.15, 0)
	container.Size = UDim2.new(0.3, 0, 0.4, 0)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = container

	self._notificationContainer = container
end

--[[
	_createRobuxShopButton: Persistent "R$ SHOP" button on top-right HUD.
	Always visible (not hidden during combat -- Robux shop available at all times).
	On click: opens RobuxShopController via lazy require.
	MNTZ-01: Robux shop accessible via HUD button.
]]
function HUDController:_createRobuxShopButton()
	local gui = self._hudGui
	if not gui then
		return
	end

	-- Position below the currency counters (top-right area)
	local btn = Instance.new("TextButton")
	btn.Name = "RobuxShopButton"
	btn.Position = UDim2.new(0.88, 0, 0.10, 0)
	btn.Size = UDim2.new(0.1, 0, 0, 44) -- 44px height for mobile compliance (HUD-10)
	btn.BackgroundColor3 = Color3.fromRGB(20, 18, 30) -- PANEL_BG
	btn.Text = "R$ SHOP"
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.Font = Enum.Font.Code
	btn.TextSize = 16
	btn.ZIndex = 5
	btn.Parent = gui

	local btnCorner = Instance.new("UICorner")
	btnCorner.CornerRadius = UDim.new(0, 6)
	btnCorner.Parent = btn

	local btnStroke = Instance.new("UIStroke")
	btnStroke.Color = Color3.fromRGB(255, 0, 170) -- NEON_MAGENTA border
	btnStroke.Thickness = 2
	btnStroke.Parent = btn

	local btnSizeConstraint = Instance.new("UISizeConstraint")
	btnSizeConstraint.MinSize = Vector2.new(80, 44) -- Mobile touch compliance
	btnSizeConstraint.Parent = btn

	-- Lazy require RobuxShopController on click
	local RobuxShopController: any = nil
	btn.MouseButton1Click:Connect(function()
		if not RobuxShopController then
			local Controllers = script.Parent
			local requireOk
			requireOk, RobuxShopController = pcall(function()
				return require(Controllers:FindFirstChild("RobuxShopController"))
			end)
			if not requireOk then RobuxShopController = nil end
		end
		if RobuxShopController then
			RobuxShopController:Open()
		end
	end)
end

----------------------------------------------------------------------
-- Remote Connections
----------------------------------------------------------------------

--[[
	_connectRemotes: Wire up all server remotes and player events.
]]
function HUDController:_connectRemotes()
	-- 1. Humanoid.HealthChanged -- update player HP bar
	local function connectHealthChanged(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 5) :: Humanoid?
		if humanoid then
			self._playerMaxHP = humanoid.MaxHealth
			self:_updateHPBar(self._playerHPFill, humanoid.Health / humanoid.MaxHealth)
			if self._playerHPLabel then
				self._playerHPLabel.Text = string.format("HP: %d/%d", math.ceil(humanoid.Health), math.ceil(humanoid.MaxHealth))
			end

			humanoid.HealthChanged:Connect(function(health: number)
				local ratio = health / humanoid.MaxHealth
				self:_updateHPBar(self._playerHPFill, ratio)
				if self._playerHPLabel then
					self._playerHPLabel.Text = string.format("HP: %d/%d", math.ceil(health), math.ceil(humanoid.MaxHealth))
				end
			end)
		end
	end

	LocalPlayer.CharacterAdded:Connect(connectHealthChanged)
	if LocalPlayer.Character then
		connectHealthChanged(LocalPlayer.Character)
	end

	-- 2. BaseHPUpdate -- update base HP bar
	local baseHPRemote = Net:RemoteEvent("BaseHPUpdate")
	baseHPRemote.OnClientEvent:Connect(function(currentHP: number, maxHP: number)
		local ratio = if maxHP > 0 then currentHP / maxHP else 0
		self:_updateHPBar(self._baseHPFill, ratio)
		if self._baseHPLabel then
			self._baseHPLabel.Text = string.format("BASE: %d/%d", math.ceil(currentHP), math.ceil(maxHP))
		end
	end)

	-- 3. WaveUpdate -- set wave number and enemy count
	local waveUpdateRemote = Net:RemoteEvent("WaveUpdate")
	waveUpdateRemote.OnClientEvent:Connect(function(waveNumber: number, enemyCount: number)
		self._currentWave = waveNumber
		self._enemiesRemaining = enemyCount
	end)

	-- 4. EnemyDied -- decrement client-side enemy count
	local enemyDiedRemote = Net:RemoteEvent("EnemyDied")
	enemyDiedRemote.OnClientEvent:Connect(function(_enemyId: string)
		self._enemiesRemaining = math.max(0, self._enemiesRemaining - 1)
	end)

	-- 5. GameStateUpdate -- set game state and countdown timer
	local gameStateRemote = Net:RemoteEvent("GameStateUpdate")
	gameStateRemote.OnClientEvent:Connect(function(state: string, duration: number?)
		self._gameState = state
		if (state == "Countdown" or state == "Intermission") and duration then
			self._countdownEndTime = os.clock() + duration
		end
	end)

	-- 6. KillFeedEntry -- add kill entry to killfeed
	local killFeedRemote = Net:RemoteEvent("KillFeedEntry")
	killFeedRemote.OnClientEvent:Connect(function(playerName: string, weaponName: string, enemyType: string, isBoss: boolean)
		local text = playerName .. " [" .. weaponName .. "] > " .. enemyType
		local color = if isBoss then GameConfig.HUD.KILLFEED_BOSS_COLOR else GameConfig.HUD.KILLFEED_NORMAL_COLOR
		self:_addKillfeedEntry(text, color)
	end)

	-- 7. BaseDamageEntry -- add base damage entry to killfeed
	local baseDamageRemote = Net:RemoteEvent("BaseDamageEntry")
	baseDamageRemote.OnClientEvent:Connect(function(enemyType: string, damageAmount: number)
		local text = enemyType .. " > BASE [-" .. tostring(math.ceil(damageAmount)) .. " HP]"
		self:_addKillfeedEntry(text, GameConfig.HUD.KILLFEED_BASE_DAMAGE_COLOR)
	end)

	-- 8. AmmoUpdate -- update ammo display directly
	local ammoUpdateRemote = Net:RemoteEvent("AmmoUpdate")
	ammoUpdateRemote.OnClientEvent:Connect(function(currentAmmo: number, maxAmmo: number)
		self._lastAmmo = currentAmmo
		self._lastMaxAmmo = maxAmmo
		if self._ammoLabel then
			self._ammoLabel.Text = string.format("%d/%d", currentAmmo, maxAmmo)
		end
	end)

	-- 9. ReloadStarted -- start reload bar animation
	local reloadStartedRemote = Net:RemoteEvent("ReloadStarted")
	reloadStartedRemote.OnClientEvent:Connect(function(reloadTime: number, _weaponId: string)
		self._isReloading = true
		self._reloadStartTime = os.clock()
		self._reloadDuration = reloadTime
		-- Reset reload bar width
		if self._reloadBar then
			self._reloadBar.Size = UDim2.new(0, 0, 0.08, 0)
		end
	end)

	-- 10. ReloadCompleted -- stop reload bar
	local reloadCompletedRemote = Net:RemoteEvent("ReloadCompleted")
	reloadCompletedRemote.OnClientEvent:Connect(function(magazineSize: number, _weaponId: string)
		self._isReloading = false
		if self._reloadBar then
			self._reloadBar.Size = UDim2.new(0, 0, 0.08, 0)
		end
		-- Update ammo display to full magazine
		self._lastAmmo = magazineSize
		self._lastMaxAmmo = magazineSize
		if self._ammoLabel then
			self._ammoLabel.Text = string.format("%d/%d", magazineSize, magazineSize)
		end
	end)

	-- 11. WeaponEquipped -- update active slot highlight
	local weaponEquippedRemote = Net:RemoteEvent("WeaponEquipped")
	weaponEquippedRemote.OnClientEvent:Connect(function(weaponId: string, currentAmmo: number, magazineSize: number)
		-- Determine which slot was equipped
		local slotIndex = self._activeSlot
		if WeaponController then
			for i = 1, 3 do
				local loadout = WeaponController._loadout
				if loadout and loadout[i] == weaponId then
					slotIndex = i
					break
				end
			end
		end
		self:_updateActiveSlot(slotIndex)

		-- Update ammo
		self._lastAmmo = currentAmmo
		self._lastMaxAmmo = magazineSize
		if self._ammoLabel then
			self._ammoLabel.Text = string.format("%d/%d", currentAmmo, magazineSize)
		end

		-- Update weapon name in slot
		local stats = GameConfig.WEAPONS[weaponId]
		if stats and self._weaponSlotLabels[slotIndex] then
			-- Use abbreviated display name (first word)
			local displayName = stats.displayName or weaponId
			local shortName = string.match(displayName, "^(%S+)") or displayName
			self._weaponSlotLabels[slotIndex].Text = string.upper(shortName)
		end
	end)

	-- 12. ScoreboardData -- populate scoreboard rows
	local scoreboardDataRemote = Net:RemoteEvent("ScoreboardData")
	scoreboardDataRemote.OnClientEvent:Connect(function(data: any)
		self:_populateScoreboard(data)
	end)

	-- 13. PlayerDataLoaded -- read initial currency values
	local dataLoadedRemote = Net:RemoteEvent("PlayerDataLoaded")
	dataLoadedRemote.OnClientEvent:Connect(function(data: any)
		if data then
			self._targetDollars = if data.dollars then data.dollars else 0
			self._targetStars = if data.stars then data.stars else 0
		end
	end)

	-- 14b. CurrencyUpdate -- real-time currency balance updates from EconomyService
	local currencyUpdateRemote = Net:RemoteEvent("CurrencyUpdate")
	currencyUpdateRemote.OnClientEvent:Connect(function(currencyType: string, newBalance: number, delta: number)
		if currencyType == "dollars" then
			self:_updateDollarDisplay(newBalance)
			-- Brief gold pulse on dollar counter
			if delta > 0 and self._dollarLabel then
				self:_pulseCurrencyLabel(self._dollarLabel, Color3.fromRGB(255, 200, 0))
			end
		elseif currencyType == "stars" then
			self:_updateStarDisplay(newBalance)
			-- Brief cyan pulse on star counter
			if delta > 0 and self._starLabel then
				self:_pulseCurrencyLabel(self._starLabel, Color3.fromRGB(0, 220, 255))
			end
		end
	end)

	-- 14. Tab key for scoreboard toggle
	local lastScoreboardRequest = 0
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Tab then
			if self._scoreboardGui then
				self._scoreboardGui.Enabled = true
			end
			-- Request scoreboard data (with cooldown)
			local now = os.clock()
			if now - lastScoreboardRequest >= GameConfig.HUD.SCOREBOARD_UPDATE_COOLDOWN then
				lastScoreboardRequest = now
				local requestRemote = Net:RemoteEvent("RequestScoreboard")
				requestRemote:FireServer()
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Tab then
			if self._scoreboardGui then
				self._scoreboardGui.Enabled = false
			end
		end
	end)

	-- 15. PlayerJoinedNotice -- show join notification
	local playerJoinedRemote = Net:RemoteEvent("PlayerJoinedNotice")
	playerJoinedRemote.OnClientEvent:Connect(function(playerName: string)
		self:_showNotification(
			playerName .. " joined the game!",
			Color3.fromRGB(0, 220, 255), -- Cyan
			"slide"
		)
	end)

	-- 16. PlayerLeftNotice -- show leave notification with status
	local playerLeftRemote = Net:RemoteEvent("PlayerLeftNotice")
	playerLeftRemote.OnClientEvent:Connect(function(playerName: string, status: string)
		if status == "bot_active" then
			self:_showNotification(
				playerName .. " left -- bot replacing for 30s",
				Color3.fromRGB(255, 200, 0), -- Yellow
				"slide"
			)
		elseif status == "bot_removed" then
			self:_showNotification(
				playerName .. "'s bot has been removed",
				Color3.fromRGB(150, 145, 140), -- Gray
				"slide"
			)
		else
			self:_showNotification(
				playerName .. " left the game",
				Color3.fromRGB(255, 200, 0), -- Yellow
				"slide"
			)
		end
	end)

	-- 17. EndlosMilestone -- show milestone celebration
	local endlosMilestoneRemote = Net:RemoteEvent("EndlosMilestone")
	endlosMilestoneRemote.OnClientEvent:Connect(function(waveNumber: number, dollarBonus: number, starBonus: number)
		self:_showNotification(
			"MILESTONE WAVE " .. tostring(waveNumber) .. "! +" .. tostring(dollarBonus) .. " Dollars, +" .. tostring(starBonus) .. " Stars",
			Color3.fromRGB(255, 200, 0), -- Gold
			"pulse"
		)
	end)

	-- 18. WaveModifierActive -- show wave modifier warning
	local waveModifierRemote = Net:RemoteEvent("WaveModifierActive")
	waveModifierRemote.OnClientEvent:Connect(function(modifierName: string)
		self:_showNotification(
			"MODIFIER: " .. string.upper(modifierName) .. "!",
			Color3.fromRGB(255, 50, 50), -- Red warning
			"pulse"
		)
	end)
end

----------------------------------------------------------------------
-- Render Loop
----------------------------------------------------------------------

--[[
	_startRenderLoop: Per-frame updates for odometer, reload bar,
	wave info text, and ammo low warning.
]]
function HUDController:_startRenderLoop()
	self._renderConn = RunService.RenderStepped:Connect(function(dt: number)
		-- 1. Odometer animation for dollar counter
		if self._currentDollars ~= self._targetDollars then
			local diff = self._targetDollars - self._currentDollars
			local step = math.ceil(math.abs(diff) * dt * GameConfig.HUD.ODOMETER_SPEED)
			if math.abs(diff) <= step then
				self._currentDollars = self._targetDollars
			else
				self._currentDollars = self._currentDollars + (if diff > 0 then step else -step)
			end
			if self._dollarLabel then
				self._dollarLabel.Text = tostring(self._currentDollars)
			end
		end

		-- 2. Odometer animation for star counter
		if self._currentStars ~= self._targetStars then
			local diff = self._targetStars - self._currentStars
			local step = math.ceil(math.abs(diff) * dt * GameConfig.HUD.ODOMETER_SPEED)
			if math.abs(diff) <= step then
				self._currentStars = self._targetStars
			else
				self._currentStars = self._currentStars + (if diff > 0 then step else -step)
			end
			if self._starLabel then
				self._starLabel.Text = tostring(self._currentStars)
			end
		end

		-- 3. Reload bar progress
		if self._isReloading and self._reloadBar then
			local elapsed = os.clock() - self._reloadStartTime
			local duration = self._reloadDuration
			if duration <= 0 then
				duration = GameConfig.HUD.RELOAD_BAR_DURATION_FALLBACK
			end
			local progress = math.clamp(elapsed / duration, 0, 1)
			self._reloadBar.Size = UDim2.new(progress, 0, 0.08, 0)
		end

		-- 4. Wave info text based on game state
		if self._waveInfoLabel then
			local state = self._gameState
			if state == "Active" then
				self._waveInfoLabel.Text = string.format(
					GameConfig.HUD.WAVE_FORMAT,
					self._currentWave,
					math.max(0, self._enemiesRemaining)
				)
			elseif state == "Countdown" then
				local remaining = math.max(0, math.ceil(self._countdownEndTime - os.clock()))
				self._waveInfoLabel.Text = string.format(
					GameConfig.HUD.COUNTDOWN_FORMAT,
					self._currentWave,
					remaining
				)
			elseif state == "Intermission" then
				local remaining = math.max(0, math.ceil(self._countdownEndTime - os.clock()))
				self._waveInfoLabel.Text = string.format(
					GameConfig.HUD.COUNTDOWN_FORMAT,
					self._currentWave + 1,
					remaining
				)
			else
				-- Idle or GameOver
				self._waveInfoLabel.Text = ""
			end
		end

		-- 5. Ammo low warning color
		if self._ammoLabel then
			local currentAmmo = self._lastAmmo
			local maxAmmo = self._lastMaxAmmo

			-- Also try reading from WeaponController if available
			if WeaponController then
				local ok, cAmmo, mAmmo = pcall(function()
					return WeaponController:GetCurrentAmmo()
				end)
				if ok and cAmmo then
					currentAmmo = cAmmo
					maxAmmo = mAmmo or maxAmmo
					self._lastAmmo = currentAmmo
					self._lastMaxAmmo = maxAmmo
					self._ammoLabel.Text = string.format("%d/%d", currentAmmo, maxAmmo)
				end
			end

			if maxAmmo > 0 and (currentAmmo / maxAmmo) < GameConfig.HUD.AMMO_LOW_THRESHOLD then
				self._ammoLabel.TextColor3 = Color3.fromRGB(255, 50, 50) -- Red
			else
				self._ammoLabel.TextColor3 = Color3.fromRGB(255, 255, 255) -- White
			end
		end
	end)
end

----------------------------------------------------------------------
-- Helper Methods
----------------------------------------------------------------------

--[[
	_updateHPBar: Smooth tween animation for HP fill frame.
	Changes fill color to red when below low threshold.

	@param fillFrame Frame? -- the fill Frame to tween
	@param ratio number -- HP ratio 0-1
]]
function HUDController:_updateHPBar(fillFrame: Frame?, ratio: number)
	if not fillFrame then
		return
	end

	ratio = math.clamp(ratio, 0, 1)

	local tweenInfo = TweenInfo.new(
		GameConfig.HUD.HP_TWEEN_DURATION,
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.Out
	)

	-- Tween fill width
	TweenService:Create(fillFrame, tweenInfo, {
		Size = UDim2.new(ratio, 0, 1, 0),
	}):Play()

	-- Tween fill color based on HP level
	local targetColor: Color3
	if ratio < GameConfig.HUD.HP_LOW_THRESHOLD then
		targetColor = GameConfig.HUD.HP_LOW_COLOR
	else
		targetColor = GameConfig.HUD.HP_BAR_COLOR
	end

	TweenService:Create(fillFrame, tweenInfo, {
		BackgroundColor3 = targetColor,
	}):Play()
end

--[[
	_addKillfeedEntry: Add a text entry to the killfeed with slide-in and auto-fade.
	Follows research pattern: slide from right, auto-fade after display time, destroy.

	@param text string -- the killfeed text
	@param color Color3 -- text color (white/gold/red)
]]
function HUDController:_addKillfeedEntry(text: string, color: Color3)
	local container = self._killfeedContainer
	if not container then
		return
	end

	local entry = Instance.new("TextLabel")
	entry.Name = "KillEntry"
	entry.Size = UDim2.new(1, 0, 0, 22)
	entry.BackgroundTransparency = 1
	entry.Text = text
	entry.TextColor3 = color
	entry.Font = Enum.Font.Code
	entry.TextSize = 14
	entry.TextXAlignment = Enum.TextXAlignment.Right
	entry.LayoutOrder = -math.floor(os.clock() * 1000) -- Newest on top
	entry.TextTransparency = 0
	entry.Parent = container

	-- Slide-in animation: start offset to the right, tween to position
	local slideOffset = UDim2.new(0.3, 0, 0, 0)
	entry.Position = slideOffset
	TweenService:Create(entry, TweenInfo.new(GameConfig.HUD.KILLFEED_SLIDE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(0, 0, 0, 0),
	}):Play()

	-- Auto-fade after display time
	task.delay(GameConfig.HUD.KILLFEED_DISPLAY_TIME, function()
		if entry and entry.Parent then
			TweenService:Create(entry, TweenInfo.new(GameConfig.HUD.KILLFEED_FADE_TIME, Enum.EasingStyle.Linear), {
				TextTransparency = 1,
			}):Play()
			task.delay(GameConfig.HUD.KILLFEED_FADE_TIME + 0.1, function()
				if entry and entry.Parent then
					entry:Destroy()
				end
			end)
		end
	end)

	-- Limit entries: remove oldest if exceeding max
	local children = container:GetChildren()
	local entries: { TextLabel } = {}
	for _, child in children do
		if child:IsA("TextLabel") then
			table.insert(entries, child :: TextLabel)
		end
	end

	if #entries > GameConfig.HUD.KILLFEED_MAX_ENTRIES then
		-- Sort by LayoutOrder: oldest has highest (least negative) LayoutOrder
		table.sort(entries, function(a: TextLabel, b: TextLabel)
			return a.LayoutOrder > b.LayoutOrder
		end)
		-- Destroy the oldest entry
		entries[1]:Destroy()
	end
end

--[[
	_updateActiveSlot: Highlight the active weapon slot with blink animation.
	Sets all slot borders to inactive, then activates the target slot.

	@param slotIndex number -- 1, 2, or 3
]]
function HUDController:_updateActiveSlot(slotIndex: number)
	-- Move reload bar to new active slot
	if self._reloadBar and self._weaponSlots[slotIndex] then
		self._reloadBar.Parent = self._weaponSlots[slotIndex]
		self._reloadBar.Size = UDim2.new(0, 0, 0.08, 0) -- Reset on switch
	end

	-- Set all slots to inactive
	for i, slot in self._weaponSlots do
		local stroke = slot:FindFirstChild("SlotStroke") :: UIStroke?
		if stroke then
			if i == slotIndex then
				stroke.Color = GameConfig.HUD.SLOT_BORDER_ACTIVE
			else
				stroke.Color = GameConfig.HUD.SLOT_BORDER_INACTIVE
			end
		end
	end

	-- Blink animation on active slot (brief highlight)
	local activeSlot = self._weaponSlots[slotIndex]
	if activeSlot then
		local tweenInfo = TweenInfo.new(
			GameConfig.HUD.SLOT_HIGHLIGHT_DURATION / 2,
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.Out
		)

		-- Flash brighter then return
		TweenService:Create(activeSlot, tweenInfo, {
			BackgroundTransparency = 0,
		}):Play()

		task.delay(GameConfig.HUD.SLOT_HIGHLIGHT_DURATION / 2, function()
			if activeSlot and activeSlot.Parent then
				TweenService:Create(activeSlot, TweenInfo.new(
					GameConfig.HUD.SLOT_HIGHLIGHT_DURATION / 2,
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.In
				), {
					BackgroundTransparency = 0.3,
				}):Play()
			end
		end)
	end

	-- Update weapon name labels from WeaponController loadout if accessible
	if WeaponController and WeaponController._loadout then
		for i = 1, 3 do
			local weaponId = WeaponController._loadout[i]
			if weaponId and self._weaponSlotLabels[i] then
				local stats = GameConfig.WEAPONS[weaponId]
				if stats then
					local displayName = stats.displayName or weaponId
					local shortName = string.match(displayName, "^(%S+)") or displayName
					self._weaponSlotLabels[i].Text = string.upper(shortName)
				end
			elseif self._weaponSlotLabels[i] then
				self._weaponSlotLabels[i].Text = ""
			end
		end
	end

	self._activeSlot = slotIndex
end

--[[
	_populateScoreboard: Fill scoreboard with player data rows.
	Sorts by kills descending (fixed sort per discretion decision).

	@param data {{ playerName: string, kills: number, dollars: number, damage: number }}
]]
function HUDController:_populateScoreboard(data: any)
	local content = self._scoreboardContent
	if not content then
		return
	end

	-- Clear existing rows
	for _, child in content:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	-- Validate data is a table
	if typeof(data) ~= "table" then
		return
	end

	-- Sort by kills descending
	table.sort(data, function(a: any, b: any)
		return (a.kills or 0) > (b.kills or 0)
	end)

	-- Create rows
	local columnWidths = { 0.4, 0.2, 0.2, 0.2 }
	for idx, entry in data do
		local row = Instance.new("Frame")
		row.Name = "Row_" .. tostring(idx)
		row.Size = UDim2.new(1, 0, 0, 24)
		row.BackgroundTransparency = if idx % 2 == 0 then 0.85 else 1
		row.BackgroundColor3 = Color3.fromRGB(40, 35, 55)
		row.BorderSizePixel = 0
		row.LayoutOrder = idx
		row.Parent = content

		local values = {
			tostring(entry.playerName or "Unknown"),
			tostring(entry.kills or 0),
			tostring(entry.dollars or 0),
			tostring(entry.damage or 0),
		}

		local xOff = 0
		for colIdx, value in values do
			local colLabel = Instance.new("TextLabel")
			colLabel.Name = "Col" .. tostring(colIdx)
			colLabel.Size = UDim2.new(columnWidths[colIdx], 0, 1, 0)
			colLabel.Position = UDim2.new(xOff, 0, 0, 0)
			colLabel.BackgroundTransparency = 1
			colLabel.Text = value
			colLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
			colLabel.Font = Enum.Font.Code
			colLabel.TextScaled = true
			colLabel.TextXAlignment = if colIdx == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
			colLabel.Parent = row

			local colConstraint = Instance.new("UITextSizeConstraint")
			colConstraint.MaxTextSize = 14
			colConstraint.Parent = colLabel

			xOff += columnWidths[colIdx]
		end
	end
end

----------------------------------------------------------------------
-- Currency Display Helpers
----------------------------------------------------------------------

--[[
	_updateDollarDisplay: Set target dollar value for odometer animation.
	Called by CurrencyUpdate remote.

	@param newBalance number -- updated dollar balance from server
]]
function HUDController:_updateDollarDisplay(newBalance: number)
	self._targetDollars = newBalance
end

--[[
	_updateStarDisplay: Set target star value for odometer animation.
	Called by CurrencyUpdate remote.

	@param newBalance number -- updated star balance from server
]]
function HUDController:_updateStarDisplay(newBalance: number)
	self._targetStars = newBalance
end

--[[
	_pulseCurrencyLabel: Brief scale + color flash on a currency label
	when the balance changes. Subtle effect since this fires frequently.

	@param label TextLabel -- the currency value label to pulse
	@param pulseColor Color3 -- flash color (gold for dollars, cyan for stars)
]]
function HUDController:_pulseCurrencyLabel(label: TextLabel, pulseColor: Color3)
	if not label or not label.Parent then
		return
	end

	local originalColor = label.TextColor3

	-- Flash text color to pulse color then back
	label.TextColor3 = pulseColor
	local tweenInfo = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(label, tweenInfo, {
		TextColor3 = originalColor,
	}):Play()
end

----------------------------------------------------------------------
-- Multiplayer Notification Display
----------------------------------------------------------------------

--[[
	_showNotification: Display a notification message with slide-in animation
	and auto-fade after 5 seconds. Supports "slide" and "pulse" styles.
	Maximum 5 visible notifications at once (oldest removed if exceeded).

	@param text string -- notification message
	@param color Color3 -- text color
	@param style string -- "slide" for standard, "pulse" for milestone/warning
]]
function HUDController:_showNotification(text: string, color: Color3, style: string)
	local container = self._notificationContainer
	if not container then
		return
	end

	local entry = Instance.new("TextLabel")
	entry.Name = "Notification"
	entry.Size = UDim2.new(1, 0, 0, 26)
	entry.BackgroundColor3 = Color3.fromRGB(10, 8, 15)
	entry.BackgroundTransparency = 0.5
	entry.Text = text
	entry.TextColor3 = color
	entry.Font = Enum.Font.Code
	entry.TextSize = 14
	entry.TextXAlignment = Enum.TextXAlignment.Left
	entry.LayoutOrder = -math.floor(os.clock() * 1000) -- Newest on top
	entry.TextTransparency = 0
	entry.Parent = container

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 6)
	padding.Parent = entry

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = entry

	-- Slide-in animation from the left
	entry.Position = UDim2.new(-0.5, 0, 0, 0)
	TweenService:Create(entry, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.new(0, 0, 0, 0),
	}):Play()

	-- Pulse effect for milestone/warning notifications
	if style == "pulse" then
		-- Brief scale pulse via TextSize
		entry.TextSize = 18
		task.delay(0.15, function()
			if entry and entry.Parent then
				TweenService:Create(entry, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					TextSize = 14,
				} :: any):Play()
			end
		end)
	end

	-- Auto-fade after 5 seconds
	task.delay(5, function()
		if entry and entry.Parent then
			TweenService:Create(entry, TweenInfo.new(0.5, Enum.EasingStyle.Linear), {
				TextTransparency = 1,
				BackgroundTransparency = 1,
			}):Play()
			task.delay(0.6, function()
				if entry and entry.Parent then
					entry:Destroy()
				end
			end)
		end
	end)

	-- Limit notifications: maximum 5 visible
	local children = container:GetChildren()
	local notifications: { TextLabel } = {}
	for _, child in children do
		if child:IsA("TextLabel") then
			table.insert(notifications, child :: TextLabel)
		end
	end

	if #notifications > 5 then
		-- Sort by LayoutOrder: oldest has highest (least negative) LayoutOrder
		table.sort(notifications, function(a: TextLabel, b: TextLabel)
			return a.LayoutOrder > b.LayoutOrder
		end)
		-- Destroy the oldest
		notifications[1]:Destroy()
	end
end

return HUDController
