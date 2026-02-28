--!strict
--[[
	AchievementController.luau
	Client-side achievement UI for Galactic Defenders.

	Creates and manages:
	1. Achievement unlock popup (toast notification)
	   - Slides in from right side with TweenService animation
	   - Shows badge icon, achievement name, "Erfolg freigeschaltet!"
	   - Auto-dismisses after 4 seconds, stacks if multiple unlock
	   - DisplayOrder 80 (below settings, above HUD)

	2. Achievement panel (full view, toggled)
	   - Scrollable list of all 12 achievements with progress bars
	   - Each row: icon (gold/gray star), name, description, progress bar
	   - Unlocked: green "FREIGESCHALTET" label
	   - Locked: gray progress bar with remaining count
	   - DisplayOrder 85

	DISPLAY_INFO table maps achievementId to German display name,
	description, and icon text. Achievement definitions derive from
	GameConfig.ACHIEVEMENT_THRESHOLDS and PlayerTemplate achievements.

	Remote connections: AchievementUnlocked, PlayerDataLoaded.
	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: PLYR-07
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Packages.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local AchievementController = {}

local LocalPlayer = Players.LocalPlayer

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------

local NEON_CYAN = Color3.fromRGB(0, 220, 255)
local NEON_GOLD = Color3.fromRGB(255, 200, 0)
local PANEL_BG = Color3.fromRGB(10, 10, 25)
local ROW_BG = Color3.fromRGB(25, 22, 40)
local ROW_BG_ALT = Color3.fromRGB(30, 27, 48)
local TEXT_WHITE = Color3.fromRGB(255, 255, 255)
local TEXT_DIM = Color3.fromRGB(140, 135, 150)
local GREEN_SUCCESS = Color3.fromRGB(30, 200, 80)
local GRAY_LOCKED = Color3.fromRGB(80, 70, 100)
local PROGRESS_BG = Color3.fromRGB(40, 35, 55)
local PROGRESS_FILL = Color3.fromRGB(0, 180, 220)
local PROGRESS_FILL_DONE = Color3.fromRGB(30, 200, 80)
local TOAST_BG = Color3.fromRGB(15, 12, 30)

local TOAST_DISPLAY_ORDER = 80
local PANEL_DISPLAY_ORDER = 85
local TOAST_DURATION = 4 -- seconds before auto-dismiss
local TOAST_SLIDE_TIME = 0.4
local TOAST_WIDTH = 300
local TOAST_HEIGHT = 70
local TOAST_GAP = 8

----------------------------------------------------------------------
-- Achievement Display Info
----------------------------------------------------------------------

-- Maps achievementId to { name, description, icon, threshold }
-- Display names and descriptions defined locally (controller owns presentation)
local DISPLAY_INFO: { [string]: { name: string, description: string, icon: string, threshold: number } } = {
	FIRST_KILL = {
		name = "Erster Kill",
		description = "Besiege deinen ersten Feind",
		icon = "K",
		threshold = 1,
	},
	KILL_100 = {
		name = "100 Kills",
		description = "Besiege 100 Feinde insgesamt",
		icon = "K",
		threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.KILL_100,
	},
	KILL_1000 = {
		name = "1000 Kills",
		description = "Besiege 1000 Feinde insgesamt",
		icon = "K",
		threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.KILL_1000,
	},
	WAVE_5 = {
		name = "Welle 5 erreicht",
		description = "Ueberlebe bis Welle 5",
		icon = "W",
		threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.WAVE_5,
	},
	WAVE_10 = {
		name = "Welle 10 erreicht",
		description = "Ueberlebe bis Welle 10",
		icon = "W",
		threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.WAVE_10,
	},
	WAVE_20 = {
		name = "Welle 20 erreicht",
		description = "Ueberlebe bis Welle 20",
		icon = "W",
		threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.WAVE_20,
	},
	FIRST_BOSS = {
		name = "Erster Boss",
		description = "Besiege deinen ersten Boss",
		icon = "B",
		threshold = 1,
	},
	BUY_FIRST_WEAPON = {
		name = "Erste Waffe",
		description = "Kaufe deine erste Waffe",
		icon = "$",
		threshold = 1,
	},
	MAX_UPGRADE = {
		name = "Voll aufgeruestet",
		description = "Verbessere eine Waffe auf Maximum",
		icon = "^",
		threshold = 1,
	},
	EARN_1000_DOLLARS = {
		name = "Reichtum",
		description = "Verdiene 1000 Dollars insgesamt",
		icon = "$",
		threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.EARN_1000_DOLLARS,
	},
	EARN_100_STARS = {
		name = "Sternensammler",
		description = "Verdiene 100 Stars insgesamt",
		icon = "*",
		threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.EARN_100_STARS,
	},
	PLAY_10_GAMES = {
		name = "Veteran",
		description = "Spiele 10 Runden",
		icon = "V",
		threshold = GameConfig.ACHIEVEMENT_THRESHOLDS.PLAY_10_GAMES,
	},
}

-- Ordered list for consistent display in panel
local ACHIEVEMENT_ORDER: { string } = {
	"FIRST_KILL", "KILL_100", "KILL_1000",
	"WAVE_5", "WAVE_10", "WAVE_20",
	"FIRST_BOSS", "BUY_FIRST_WEAPON", "MAX_UPGRADE",
	"EARN_1000_DOLLARS", "EARN_100_STARS", "PLAY_10_GAMES",
}

----------------------------------------------------------------------
-- UI element references
----------------------------------------------------------------------

AchievementController._toastGui = nil :: ScreenGui?
AchievementController._toastContainer = nil :: Frame?
AchievementController._panelGui = nil :: ScreenGui?
AchievementController._panelFrame = nil :: Frame?
AchievementController._scrollFrame = nil :: ScrollingFrame?
AchievementController._achievementRows = {} :: { [string]: Frame }
AchievementController._toggleButton = nil :: TextButton?

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------

AchievementController._activeToasts = 0 :: number
AchievementController._panelOpen = false :: boolean
AchievementController._playerData = nil :: any

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization.
	Builds toast notification GUI and achievement panel GUI (both hidden).
]]
function AchievementController:OnInit()
	self._activeToasts = 0
	self._panelOpen = false
	self._achievementRows = {}
	self._playerData = nil

	self:_createToastGui()
	self:_createPanelGui()
	self:_createToggleButton()
end

--[[
	OnStart: Async startup after all controllers initialized.
	Connects to server remotes for achievement unlock notifications
	and player data for progress display.
]]
function AchievementController:OnStart()
	-- AchievementUnlocked: server fires when achievement is newly unlocked
	local unlockRemote = Net:RemoteEvent("AchievementUnlocked")
	unlockRemote.OnClientEvent:Connect(function(data: any)
		if not data then return end

		local achievementId = data.achievementId or data.name or ""
		self:_showUnlockToast(achievementId)

		-- Update local data cache
		if self._playerData and self._playerData.achievements then
			local entry = self._playerData.achievements[achievementId]
			if entry then
				entry.unlocked = true
				entry.unlockedAt = os.time()
			end
		end

		-- Refresh panel row if visible
		self:_updateAchievementRow(achievementId)
	end)

	-- PlayerDataLoaded: initial data to populate achievement panel
	local dataLoadedRemote = Net:RemoteEvent("PlayerDataLoaded")
	dataLoadedRemote.OnClientEvent:Connect(function(data: any)
		if not data then return end
		self._playerData = data
		-- Populate all achievement rows with current progress
		self:_populateAllRows()
	end)

	-- GameStateUpdate: use to trigger progress refresh during gameplay
	local gameStateRemote = Net:RemoteEvent("GameStateUpdate")
	gameStateRemote.OnClientEvent:Connect(function(state: string)
		-- Refresh achievement data on intermission/game over for live progress
		if state == "Intermission" or state == "GameOver" then
			-- Re-request data (will arrive via PlayerDataLoaded callback)
			local requestRemote = Net:RemoteEvent("RequestData")
			requestRemote:FireServer()
		end
	end)
end

----------------------------------------------------------------------
-- Toast Notification GUI
----------------------------------------------------------------------

--[[
	_createToastGui: ScreenGui at DisplayOrder 80 for toast notifications.
	Contains a right-aligned container for stacking toasts.
]]
function AchievementController:_createToastGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "AchievementToastGui"
	gui.DisplayOrder = TOAST_DISPLAY_ORDER
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 10)

	self._toastGui = gui

	-- Container for toast stack (right side, below top)
	local container = Instance.new("Frame")
	container.Name = "ToastContainer"
	container.AnchorPoint = Vector2.new(1, 0)
	container.Position = UDim2.new(1, -10, 0, 80)
	container.Size = UDim2.new(0, TOAST_WIDTH + 20, 0.6, 0)
	container.BackgroundTransparency = 1
	container.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, TOAST_GAP)
	layout.Parent = container

	self._toastContainer = container
end

--[[
	_showUnlockToast: Display an achievement unlock toast notification.
	Slides in from the right with gold border, auto-dismisses after 4s.
	Stacks if multiple unlock at once.

	@param achievementId string
]]
function AchievementController:_showUnlockToast(achievementId: string)
	local container = self._toastContainer
	if not container then return end

	local info = DISPLAY_INFO[achievementId]
	local displayName = if info then info.name else achievementId
	local iconText = if info then info.icon else "?"

	self._activeToasts += 1
	local toastOrder = self._activeToasts

	-- Toast frame
	local toast = Instance.new("Frame")
	toast.Name = "Toast_" .. achievementId
	toast.Size = UDim2.new(0, TOAST_WIDTH, 0, TOAST_HEIGHT)
	toast.BackgroundColor3 = TOAST_BG
	toast.BorderSizePixel = 0
	toast.LayoutOrder = toastOrder
	toast.ClipsDescendants = true
	toast.Parent = container

	local toastCorner = Instance.new("UICorner")
	toastCorner.CornerRadius = UDim.new(0, 8)
	toastCorner.Parent = toast

	local toastStroke = Instance.new("UIStroke")
	toastStroke.Color = NEON_GOLD
	toastStroke.Thickness = 2
	toastStroke.Parent = toast

	-- Icon badge (left side)
	local iconFrame = Instance.new("Frame")
	iconFrame.Name = "Icon"
	iconFrame.Size = UDim2.new(0, 50, 0, 50)
	iconFrame.Position = UDim2.new(0, 10, 0.5, -25)
	iconFrame.BackgroundColor3 = NEON_GOLD
	iconFrame.BorderSizePixel = 0
	iconFrame.Parent = toast

	local iconCorner = Instance.new("UICorner")
	iconCorner.CornerRadius = UDim.new(0.5, 0) -- Circle
	iconCorner.Parent = iconFrame

	local iconLabel = Instance.new("TextLabel")
	iconLabel.Name = "IconText"
	iconLabel.Size = UDim2.new(1, 0, 1, 0)
	iconLabel.BackgroundTransparency = 1
	iconLabel.Text = iconText
	iconLabel.TextColor3 = Color3.fromRGB(10, 10, 25)
	iconLabel.Font = Enum.Font.Code
	iconLabel.TextScaled = true
	iconLabel.Parent = iconFrame

	-- "Erfolg freigeschaltet!" header
	local headerLabel = Instance.new("TextLabel")
	headerLabel.Name = "Header"
	headerLabel.Size = UDim2.new(0, TOAST_WIDTH - 80, 0, 22)
	headerLabel.Position = UDim2.new(0, 70, 0, 10)
	headerLabel.BackgroundTransparency = 1
	headerLabel.Text = "Erfolg freigeschaltet!"
	headerLabel.TextColor3 = NEON_GOLD
	headerLabel.Font = Enum.Font.Code
	headerLabel.TextScaled = true
	headerLabel.TextXAlignment = Enum.TextXAlignment.Left
	headerLabel.Parent = toast

	local headerConstraint = Instance.new("UITextSizeConstraint")
	headerConstraint.MaxTextSize = 13
	headerConstraint.Parent = headerLabel

	-- Achievement name
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "AchName"
	nameLabel.Size = UDim2.new(0, TOAST_WIDTH - 80, 0, 24)
	nameLabel.Position = UDim2.new(0, 70, 0, 35)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Text = displayName
	nameLabel.TextColor3 = TEXT_WHITE
	nameLabel.Font = Enum.Font.Code
	nameLabel.TextScaled = true
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Parent = toast

	local nameConstraint = Instance.new("UITextSizeConstraint")
	nameConstraint.MaxTextSize = 16
	nameConstraint.Parent = nameLabel

	-- Slide-in animation from right
	toast.Position = UDim2.new(0, TOAST_WIDTH + 20, 0, 0)
	TweenService:Create(toast, TweenInfo.new(TOAST_SLIDE_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.new(0, 0, 0, 0),
	}):Play()

	-- Auto-dismiss after TOAST_DURATION seconds with slide-out
	task.delay(TOAST_DURATION, function()
		if not toast or not toast.Parent then return end

		TweenService:Create(toast, TweenInfo.new(TOAST_SLIDE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(0, TOAST_WIDTH + 20, 0, 0),
		}):Play()

		task.delay(TOAST_SLIDE_TIME + 0.1, function()
			if toast and toast.Parent then
				toast:Destroy()
			end
		end)
	end)
end

----------------------------------------------------------------------
-- Achievement Panel GUI
----------------------------------------------------------------------

--[[
	_createPanelGui: Full achievement panel with scrollable list.
	DisplayOrder 85, hidden by default.
]]
function AchievementController:_createPanelGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "AchievementPanelGui"
	gui.DisplayOrder = PANEL_DISPLAY_ORDER
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 10)

	self._panelGui = gui

	-- Dim overlay
	local overlay = Instance.new("Frame")
	overlay.Name = "Overlay"
	overlay.Size = UDim2.new(1, 0, 1, 0)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 0.5
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 1
	overlay.Parent = gui

	-- Main panel
	local panel = Instance.new("Frame")
	panel.Name = "PanelFrame"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	panel.Size = UDim2.new(0, 550, 0, 600)
	panel.BackgroundColor3 = PANEL_BG
	panel.BorderSizePixel = 0
	panel.ZIndex = 2
	panel.Parent = gui

	local panelCorner = Instance.new("UICorner")
	panelCorner.CornerRadius = UDim.new(0, 8)
	panelCorner.Parent = panel

	local panelStroke = Instance.new("UIStroke")
	panelStroke.Color = NEON_CYAN
	panelStroke.Thickness = 2
	panelStroke.Parent = panel

	local panelSizeConstraint = Instance.new("UISizeConstraint")
	panelSizeConstraint.MaxSize = Vector2.new(550, 600)
	panelSizeConstraint.MinSize = Vector2.new(340, 450)
	panelSizeConstraint.Parent = panel

	self._panelFrame = panel

	-- Title: "ERFOLGE"
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(0.7, 0, 0, 36)
	title.Position = UDim2.new(0.15, 0, 0, 12)
	title.BackgroundTransparency = 1
	title.Text = "ERFOLGE"
	title.TextColor3 = NEON_CYAN
	title.Font = Enum.Font.Code
	title.TextScaled = true
	title.ZIndex = 3
	title.Parent = panel

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MaxTextSize = 26
	titleConstraint.Parent = title

	-- Close button (X) top-right
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.Size = UDim2.new(0, 36, 0, 36)
	closeBtn.Position = UDim2.new(1, -42, 0, 6)
	closeBtn.BackgroundColor3 = Color3.fromRGB(40, 35, 55)
	closeBtn.Text = "X"
	closeBtn.TextColor3 = TEXT_WHITE
	closeBtn.Font = Enum.Font.Code
	closeBtn.TextSize = 18
	closeBtn.ZIndex = 5
	closeBtn.Parent = panel

	local closeCorner = Instance.new("UICorner")
	closeCorner.CornerRadius = UDim.new(0, 6)
	closeCorner.Parent = closeBtn

	closeBtn.MouseButton1Click:Connect(function()
		self:_hidePanel()
	end)

	-- Divider below title
	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.Size = UDim2.new(0.9, 0, 0, 2)
	divider.Position = UDim2.new(0.05, 0, 0, 55)
	divider.BackgroundColor3 = NEON_CYAN
	divider.BorderSizePixel = 0
	divider.ZIndex = 3
	divider.Parent = panel

	-- Scrolling frame for achievement rows
	local scrollFrame = Instance.new("ScrollingFrame")
	scrollFrame.Name = "AchievementList"
	scrollFrame.Size = UDim2.new(0.92, 0, 0, 520)
	scrollFrame.Position = UDim2.new(0.04, 0, 0, 65)
	scrollFrame.BackgroundTransparency = 1
	scrollFrame.BorderSizePixel = 0
	scrollFrame.ScrollBarThickness = 6
	scrollFrame.ScrollBarImageColor3 = NEON_CYAN
	scrollFrame.CanvasSize = UDim2.new(0, 0, 0, #ACHIEVEMENT_ORDER * 80)
	scrollFrame.ZIndex = 3
	scrollFrame.Parent = panel

	local scrollLayout = Instance.new("UIListLayout")
	scrollLayout.FillDirection = Enum.FillDirection.Vertical
	scrollLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	scrollLayout.SortOrder = Enum.SortOrder.LayoutOrder
	scrollLayout.Padding = UDim.new(0, 4)
	scrollLayout.Parent = scrollFrame

	self._scrollFrame = scrollFrame

	-- Create rows for all achievements
	for order, achievementId in ACHIEVEMENT_ORDER do
		self:_createAchievementRow(achievementId, order)
	end
end

--[[
	_createAchievementRow: Create a single achievement row in the scrolling list.
	Shows: icon, name, description, progress bar, unlock status.

	@param achievementId string
	@param order number -- layout order
]]
function AchievementController:_createAchievementRow(achievementId: string, order: number)
	local scrollFrame = self._scrollFrame
	if not scrollFrame then return end

	local info = DISPLAY_INFO[achievementId]
	if not info then return end

	local rowHeight = 74

	local row = Instance.new("Frame")
	row.Name = "Row_" .. achievementId
	row.Size = UDim2.new(1, -12, 0, rowHeight)
	row.BackgroundColor3 = if order % 2 == 0 then ROW_BG_ALT else ROW_BG
	row.BackgroundTransparency = 0.2
	row.BorderSizePixel = 0
	row.LayoutOrder = order
	row.ZIndex = 4
	row.Parent = scrollFrame

	local rowCorner = Instance.new("UICorner")
	rowCorner.CornerRadius = UDim.new(0, 6)
	rowCorner.Parent = row

	-- Touch target constraint
	local rowSizeConstraint = Instance.new("UISizeConstraint")
	rowSizeConstraint.MinSize = Vector2.new(0, 44)
	rowSizeConstraint.Parent = row

	-- Icon (star badge -- gold if unlocked, gray if locked)
	local iconFrame = Instance.new("Frame")
	iconFrame.Name = "IconBadge"
	iconFrame.Size = UDim2.new(0, 40, 0, 40)
	iconFrame.Position = UDim2.new(0, 8, 0.5, -20)
	iconFrame.BackgroundColor3 = GRAY_LOCKED -- Default locked
	iconFrame.BorderSizePixel = 0
	iconFrame.ZIndex = 5
	iconFrame.Parent = row

	local iconCorner = Instance.new("UICorner")
	iconCorner.CornerRadius = UDim.new(0.5, 0)
	iconCorner.Parent = iconFrame

	local iconLabel = Instance.new("TextLabel")
	iconLabel.Name = "IconText"
	iconLabel.Size = UDim2.new(1, 0, 1, 0)
	iconLabel.BackgroundTransparency = 1
	iconLabel.Text = info.icon
	iconLabel.TextColor3 = Color3.fromRGB(40, 35, 55)
	iconLabel.Font = Enum.Font.Code
	iconLabel.TextScaled = true
	iconLabel.ZIndex = 6
	iconLabel.Parent = iconFrame

	-- Achievement name
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "AchName"
	nameLabel.Size = UDim2.new(0.5, 0, 0, 20)
	nameLabel.Position = UDim2.new(0, 56, 0, 6)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Text = info.name
	nameLabel.TextColor3 = TEXT_WHITE
	nameLabel.Font = Enum.Font.Code
	nameLabel.TextScaled = true
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.ZIndex = 5
	nameLabel.Parent = row

	local nameConstraint = Instance.new("UITextSizeConstraint")
	nameConstraint.MaxTextSize = 15
	nameConstraint.Parent = nameLabel

	-- Description
	local descLabel = Instance.new("TextLabel")
	descLabel.Name = "Description"
	descLabel.Size = UDim2.new(0.55, 0, 0, 16)
	descLabel.Position = UDim2.new(0, 56, 0, 28)
	descLabel.BackgroundTransparency = 1
	descLabel.Text = info.description
	descLabel.TextColor3 = TEXT_DIM
	descLabel.Font = Enum.Font.Code
	descLabel.TextScaled = true
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	descLabel.ZIndex = 5
	descLabel.Parent = row

	local descConstraint = Instance.new("UITextSizeConstraint")
	descConstraint.MaxTextSize = 11
	descConstraint.Parent = descLabel

	-- Progress bar background
	local progressBg = Instance.new("Frame")
	progressBg.Name = "ProgressBg"
	progressBg.Size = UDim2.new(0.55, 0, 0, 14)
	progressBg.Position = UDim2.new(0, 56, 0, 50)
	progressBg.BackgroundColor3 = PROGRESS_BG
	progressBg.BorderSizePixel = 0
	progressBg.ZIndex = 5
	progressBg.Parent = row

	local progressBgCorner = Instance.new("UICorner")
	progressBgCorner.CornerRadius = UDim.new(0, 4)
	progressBgCorner.Parent = progressBg

	-- Progress bar fill
	local progressFill = Instance.new("Frame")
	progressFill.Name = "ProgressFill"
	progressFill.Size = UDim2.new(0, 0, 1, 0)
	progressFill.BackgroundColor3 = PROGRESS_FILL
	progressFill.BorderSizePixel = 0
	progressFill.ZIndex = 6
	progressFill.Parent = progressBg

	local progressFillCorner = Instance.new("UICorner")
	progressFillCorner.CornerRadius = UDim.new(0, 4)
	progressFillCorner.Parent = progressFill

	-- Progress text (e.g., "47 / 100")
	local progressLabel = Instance.new("TextLabel")
	progressLabel.Name = "ProgressText"
	progressLabel.Size = UDim2.new(1, 0, 1, 0)
	progressLabel.BackgroundTransparency = 1
	progressLabel.Text = "0 / " .. tostring(info.threshold)
	progressLabel.TextColor3 = TEXT_WHITE
	progressLabel.Font = Enum.Font.Code
	progressLabel.TextScaled = true
	progressLabel.ZIndex = 7
	progressLabel.Parent = progressBg

	local progressTextConstraint = Instance.new("UITextSizeConstraint")
	progressTextConstraint.MaxTextSize = 11
	progressTextConstraint.Parent = progressLabel

	-- Status label (right side -- "FREIGESCHALTET" or remaining count)
	local statusLabel = Instance.new("TextLabel")
	statusLabel.Name = "Status"
	statusLabel.Size = UDim2.new(0.28, 0, 0, 20)
	statusLabel.Position = UDim2.new(0.7, 0, 0.5, -10)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Text = ""
	statusLabel.TextColor3 = TEXT_DIM
	statusLabel.Font = Enum.Font.Code
	statusLabel.TextScaled = true
	statusLabel.TextXAlignment = Enum.TextXAlignment.Right
	statusLabel.ZIndex = 5
	statusLabel.Parent = row

	local statusConstraint = Instance.new("UITextSizeConstraint")
	statusConstraint.MaxTextSize = 12
	statusConstraint.Parent = statusLabel

	self._achievementRows[achievementId] = row
end

----------------------------------------------------------------------
-- Toggle Button (HUD integration)
----------------------------------------------------------------------

--[[
	_createToggleButton: Trophy icon button in HUD for opening achievement panel.
	Positioned in the top area, accessible during gameplay.
]]
function AchievementController:_createToggleButton()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui", 10)
	if not playerGui then return end

	-- Find or create the HUD GUI for placement
	local hudGui = playerGui:FindFirstChild("HUDGui") :: ScreenGui?

	-- If HUD GUI not found yet, create our own small GUI for the button
	local targetParent: Instance
	if hudGui then
		targetParent = hudGui
	else
		local btnGui = Instance.new("ScreenGui")
		btnGui.Name = "AchievementButtonGui"
		btnGui.DisplayOrder = 16 -- Just above HUD
		btnGui.ResetOnSpawn = false
		btnGui.Parent = playerGui
		targetParent = btnGui
	end

	local btn = Instance.new("TextButton")
	btn.Name = "AchievementButton"
	btn.Position = UDim2.new(0.78, 0, 0.10, 0)
	btn.Size = UDim2.new(0.08, 0, 0, 44)
	btn.BackgroundColor3 = Color3.fromRGB(20, 18, 30) -- PANEL_BG match
	btn.Text = "ERFOLGE"
	btn.TextColor3 = TEXT_WHITE
	btn.Font = Enum.Font.Code
	btn.TextSize = 14
	btn.ZIndex = 5
	btn.Parent = targetParent

	local btnCorner = Instance.new("UICorner")
	btnCorner.CornerRadius = UDim.new(0, 6)
	btnCorner.Parent = btn

	local btnStroke = Instance.new("UIStroke")
	btnStroke.Color = NEON_CYAN
	btnStroke.Thickness = 2
	btnStroke.Parent = btn

	local btnSizeConstraint = Instance.new("UISizeConstraint")
	btnSizeConstraint.MinSize = Vector2.new(70, 44) -- Mobile compliance
	btnSizeConstraint.Parent = btn

	btn.MouseButton1Click:Connect(function()
		if self._panelOpen then
			self:_hidePanel()
		else
			self:_showPanel()
		end
	end)

	self._toggleButton = btn
end

----------------------------------------------------------------------
-- Panel Show / Hide
----------------------------------------------------------------------

--[[
	_showPanel: Open the achievement panel, refresh data.
]]
function AchievementController:_showPanel()
	local gui = self._panelGui
	if not gui then return end

	-- Refresh achievement data before showing
	self:_populateAllRows()

	gui.Enabled = true
	self._panelOpen = true

	-- Slide-in animation
	local panel = self._panelFrame
	if panel then
		panel.Position = UDim2.new(0.5, 0, -0.5, 0)
		TweenService:Create(panel, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, 0, 0.5, 0),
		}):Play()
	end
end

--[[
	_hidePanel: Close the achievement panel.
]]
function AchievementController:_hidePanel()
	local panel = self._panelFrame
	if panel then
		TweenService:Create(panel, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(0.5, 0, -0.5, 0),
		}):Play()

		task.delay(0.35, function()
			if self._panelGui then
				self._panelGui.Enabled = false
			end
		end)
	else
		if self._panelGui then
			self._panelGui.Enabled = false
		end
	end

	self._panelOpen = false
end

----------------------------------------------------------------------
-- Data Population
----------------------------------------------------------------------

--[[
	_populateAllRows: Update all achievement rows with current player data.
]]
function AchievementController:_populateAllRows()
	if not self._playerData then return end

	for _, achievementId in ACHIEVEMENT_ORDER do
		self:_updateAchievementRow(achievementId)
	end
end

--[[
	_updateAchievementRow: Update a single achievement row with current progress.

	@param achievementId string
]]
function AchievementController:_updateAchievementRow(achievementId: string)
	local row = self._achievementRows[achievementId]
	if not row then return end

	local info = DISPLAY_INFO[achievementId]
	if not info then return end

	local data = self._playerData
	local achievement = if data and data.achievements then data.achievements[achievementId] else nil

	local progress = if achievement then (achievement.progress or 0) else 0
	local isUnlocked = if achievement then (achievement.unlocked == true) else false
	local threshold = info.threshold

	-- Update icon badge color
	local iconBadge = row:FindFirstChild("IconBadge") :: Frame?
	if iconBadge then
		iconBadge.BackgroundColor3 = if isUnlocked then NEON_GOLD else GRAY_LOCKED
	end

	-- Update progress bar
	local progressBg = row:FindFirstChild("ProgressBg") :: Frame?
	if progressBg then
		local progressFill = progressBg:FindFirstChild("ProgressFill") :: Frame?
		local progressText = progressBg:FindFirstChild("ProgressText") :: TextLabel?

		if progressFill then
			local ratio = math.clamp(if threshold > 0 then progress / threshold else 0, 0, 1)
			progressFill.Size = UDim2.new(ratio, 0, 1, 0)
			progressFill.BackgroundColor3 = if isUnlocked then PROGRESS_FILL_DONE else PROGRESS_FILL
		end

		if progressText then
			local displayProgress = math.min(progress, threshold)
			progressText.Text = tostring(displayProgress) .. " / " .. tostring(threshold)
		end
	end

	-- Update status label
	local statusLabel = row:FindFirstChild("Status") :: TextLabel?
	if statusLabel then
		if isUnlocked then
			statusLabel.Text = "FREIGESCHALTET"
			statusLabel.TextColor3 = GREEN_SUCCESS
		else
			local remaining = math.max(0, threshold - progress)
			statusLabel.Text = "Noch " .. tostring(remaining)
			statusLabel.TextColor3 = TEXT_DIM
		end
	end

	-- Update name color based on unlock state
	local nameLabel = row:FindFirstChild("AchName") :: TextLabel?
	if nameLabel then
		nameLabel.TextColor3 = if isUnlocked then NEON_GOLD else TEXT_WHITE
	end
end

return AchievementController
