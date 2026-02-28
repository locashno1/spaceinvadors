--!strict
--[[
	LeaderboardController.luau
	Client-side leaderboard display for Galactic Defenders lobby.

	Creates a right-side panel in the lobby with tabbed category switching
	(WELLE / KILLS / PUNKTE), scrollable top-50 list with special styling
	for top 3, and personal stats display at bottom.

	Data is fetched from server via RequestLeaderboard / LeaderboardData
	remotes and cached per category for efficient tab switching.

	UI follows retro-arcade neon styling matching existing HUD/lobby aesthetic
	(Enum.Font.Code, dark panels, cyan/magenta accents, rounded corners).
	Minimum 44px touch targets for mobile friendliness.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: PLYR-02, PLYR-08
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Net = require(ReplicatedStorage.Packages.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local LeaderboardController = {}

local LocalPlayer = Players.LocalPlayer

----------------------------------------------------------------------
-- UI Colors (matching HUD/lobby aesthetic)
----------------------------------------------------------------------

local PANEL_BG = Color3.fromRGB(12, 10, 20)
local PANEL_BORDER = Color3.fromRGB(0, 220, 255)
local TEXT_WHITE = Color3.fromRGB(255, 255, 255)
local TEXT_DIM = Color3.fromRGB(140, 130, 160)
local HIGHLIGHT_BG = Color3.fromRGB(0, 40, 50)
local ROW_DARK = Color3.fromRGB(18, 15, 28)
local ROW_LIGHT = Color3.fromRGB(24, 20, 35)

-- Tab accent colors
local TAB_COLORS = {
	HighestWave = Color3.fromRGB(255, 200, 0),    -- Gold
	TotalKills = Color3.fromRGB(0, 220, 255),       -- Cyan
	BestRoundScore = Color3.fromRGB(255, 0, 180),   -- Magenta
}

-- Tab display names (German)
local TAB_LABELS = {
	HighestWave = "WELLE",
	TotalKills = "KILLS",
	BestRoundScore = "PUNKTE",
}

-- Rank medal colors for top 3
local MEDAL_COLORS = {
	Color3.fromRGB(255, 215, 0),   -- Gold
	Color3.fromRGB(192, 192, 192), -- Silver
	Color3.fromRGB(205, 127, 50),  -- Bronze
}

----------------------------------------------------------------------
-- UI element references
----------------------------------------------------------------------

LeaderboardController._leaderboardGui = nil :: ScreenGui?
LeaderboardController._tabButtons = {} :: { [string]: Frame }
LeaderboardController._tabIndicators = {} :: { [string]: Frame }
LeaderboardController._scrollFrame = nil :: ScrollingFrame?
LeaderboardController._personalRankLabel = nil :: TextLabel?
LeaderboardController._personalScoreLabel = nil :: TextLabel?
LeaderboardController._toggleButton = nil :: TextButton?

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------

LeaderboardController._activeCategory = "HighestWave" :: string
LeaderboardController._cache = {} :: { [string]: { entries: any, timestamp: number } }
LeaderboardController._isVisible = true :: boolean

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Create the leaderboard UI hierarchy synchronously.
	ScreenGui DisplayOrder 60 (visible in lobby context alongside LobbyGui).
]]
function LeaderboardController:OnInit()
	self._activeCategory = "HighestWave"
	self._cache = {}
	self._tabButtons = {}
	self._tabIndicators = {}
	self._isVisible = true

	self:_createLeaderboardGui()
	self:_createTitleBar()
	self:_createTabBar()
	self:_createScrollFrame()
	self:_createPersonalStats()
	self:_createRefreshIndicator()
	self:_createToggleButton()
end

--[[
	OnStart: Connect remotes and request initial data.
]]
function LeaderboardController:OnStart()
	self:_connectRemotes()

	-- Request default category on initial load
	local requestRemote = Net:RemoteEvent("RequestLeaderboard")
	requestRemote:FireServer("HighestWave")
end

----------------------------------------------------------------------
-- UI Creation
----------------------------------------------------------------------

--[[
	_createLeaderboardGui: Main ScreenGui for leaderboard interface.
]]
function LeaderboardController:_createLeaderboardGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "LeaderboardGui"
	gui.DisplayOrder = 60
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 10)

	-- Main panel (right side of screen)
	local isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local panel = Instance.new("Frame")
	panel.Name = "LeaderboardPanel"

	if isMobile then
		-- Full-width on mobile
		panel.Position = UDim2.new(0.02, 0, 0.05, 0)
		panel.Size = UDim2.new(0.96, 0, 0.85, 0)
	else
		-- Right-side panel on desktop
		panel.Position = UDim2.new(0.01, 0, 0.08, 0)
		panel.Size = UDim2.new(0, 400, 0, 550)
	end

	panel.BackgroundColor3 = PANEL_BG
	panel.BackgroundTransparency = 0.15
	panel.BorderSizePixel = 0
	panel.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = panel

	local stroke = Instance.new("UIStroke")
	stroke.Color = PANEL_BORDER
	stroke.Thickness = 2
	stroke.Parent = panel

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 10)
	padding.PaddingBottom = UDim.new(0, 10)
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.Parent = panel

	self._leaderboardGui = gui
end

--[[
	_createTitleBar: "BESTENLISTE" title at top of panel.
]]
function LeaderboardController:_createTitleBar()
	local gui = self._leaderboardGui
	if not gui then return end

	local panel = gui:FindFirstChild("LeaderboardPanel") :: Frame?
	if not panel then return end

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Position = UDim2.new(0, 0, 0, 0)
	title.Size = UDim2.new(1, 0, 0, 30)
	title.BackgroundTransparency = 1
	title.Text = "BESTENLISTE"
	title.TextColor3 = PANEL_BORDER
	title.Font = Enum.Font.Code
	title.TextScaled = true
	title.Parent = panel

	local textConstraint = Instance.new("UITextSizeConstraint")
	textConstraint.MaxTextSize = 22
	textConstraint.Parent = title
end

--[[
	_createTabBar: Three category tabs with accent colors and underline indicator.
]]
function LeaderboardController:_createTabBar()
	local gui = self._leaderboardGui
	if not gui then return end

	local panel = gui:FindFirstChild("LeaderboardPanel") :: Frame?
	if not panel then return end

	local tabBar = Instance.new("Frame")
	tabBar.Name = "TabBar"
	tabBar.Position = UDim2.new(0, 0, 0, 36)
	tabBar.Size = UDim2.new(1, 0, 0, 36)
	tabBar.BackgroundTransparency = 1
	tabBar.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.Parent = tabBar

	local categories = GameConfig.LEADERBOARD.CATEGORIES
	for _, category in categories do
		local tabColor = TAB_COLORS[category] or PANEL_BORDER
		local label = TAB_LABELS[category] or category

		local tabFrame = Instance.new("Frame")
		tabFrame.Name = "Tab_" .. category
		tabFrame.Size = UDim2.new(0, 100, 1, 0)
		tabFrame.BackgroundTransparency = 1
		tabFrame.Parent = tabBar

		local sizeConstraint = Instance.new("UISizeConstraint")
		sizeConstraint.MinSize = Vector2.new(44, 36)
		sizeConstraint.Parent = tabFrame

		-- Tab label
		local tabLabel = Instance.new("TextLabel")
		tabLabel.Name = "TabLabel"
		tabLabel.Size = UDim2.new(1, 0, 0.75, 0)
		tabLabel.Position = UDim2.new(0, 0, 0, 0)
		tabLabel.BackgroundTransparency = 1
		tabLabel.Text = label
		tabLabel.TextColor3 = if category == "HighestWave" then tabColor else TEXT_DIM
		tabLabel.Font = Enum.Font.Code
		tabLabel.TextScaled = true
		tabLabel.Parent = tabFrame

		local tabTextConstraint = Instance.new("UITextSizeConstraint")
		tabTextConstraint.MaxTextSize = 16
		tabTextConstraint.Parent = tabLabel

		-- Underline indicator
		local indicator = Instance.new("Frame")
		indicator.Name = "Indicator"
		indicator.Size = UDim2.new(0.8, 0, 0, 3)
		indicator.Position = UDim2.new(0.1, 0, 1, -3)
		indicator.BackgroundColor3 = tabColor
		indicator.BorderSizePixel = 0
		indicator.Visible = (category == "HighestWave")
		indicator.Parent = tabFrame

		local indicatorCorner = Instance.new("UICorner")
		indicatorCorner.CornerRadius = UDim.new(0, 2)
		indicatorCorner.Parent = indicator

		-- Click target
		local clickBtn = Instance.new("TextButton")
		clickBtn.Name = "ClickTarget"
		clickBtn.Size = UDim2.new(1, 0, 1, 0)
		clickBtn.BackgroundTransparency = 1
		clickBtn.Text = ""
		clickBtn.ZIndex = 5
		clickBtn.Parent = tabFrame

		local cat = category -- capture for closure
		clickBtn.MouseButton1Click:Connect(function()
			self:_switchTab(cat)
		end)

		self._tabButtons[category] = tabFrame
		self._tabIndicators[category] = indicator
	end
end

--[[
	_createScrollFrame: Scrollable list for top 50 entries.
]]
function LeaderboardController:_createScrollFrame()
	local gui = self._leaderboardGui
	if not gui then return end

	local panel = gui:FindFirstChild("LeaderboardPanel") :: Frame?
	if not panel then return end

	local scrollFrame = Instance.new("ScrollingFrame")
	scrollFrame.Name = "EntryList"
	scrollFrame.Position = UDim2.new(0, 0, 0, 80)
	scrollFrame.Size = UDim2.new(1, 0, 1, -150) -- Leave room for title, tabs, personal stats
	scrollFrame.BackgroundTransparency = 1
	scrollFrame.BorderSizePixel = 0
	scrollFrame.ScrollBarThickness = 6
	scrollFrame.ScrollBarImageColor3 = PANEL_BORDER
	scrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0) -- Dynamically set
	scrollFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scrollFrame.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = scrollFrame

	self._scrollFrame = scrollFrame
end

--[[
	_createPersonalStats: Bottom section showing player's personal rank and score.
]]
function LeaderboardController:_createPersonalStats()
	local gui = self._leaderboardGui
	if not gui then return end

	local panel = gui:FindFirstChild("LeaderboardPanel") :: Frame?
	if not panel then return end

	local statsFrame = Instance.new("Frame")
	statsFrame.Name = "PersonalStats"
	statsFrame.Position = UDim2.new(0, 0, 1, -60)
	statsFrame.Size = UDim2.new(1, 0, 0, 40)
	statsFrame.BackgroundColor3 = HIGHLIGHT_BG
	statsFrame.BackgroundTransparency = 0.3
	statsFrame.BorderSizePixel = 0
	statsFrame.Parent = panel

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = statsFrame

	-- Personal score label
	local scoreLabel = Instance.new("TextLabel")
	scoreLabel.Name = "PersonalScore"
	scoreLabel.Position = UDim2.new(0.02, 0, 0, 0)
	scoreLabel.Size = UDim2.new(0.55, 0, 1, 0)
	scoreLabel.BackgroundTransparency = 1
	scoreLabel.Text = "Dein Rekord: --"
	scoreLabel.TextColor3 = PANEL_BORDER
	scoreLabel.Font = Enum.Font.Code
	scoreLabel.TextScaled = true
	scoreLabel.TextXAlignment = Enum.TextXAlignment.Left
	scoreLabel.Parent = statsFrame

	local scoreConstraint = Instance.new("UITextSizeConstraint")
	scoreConstraint.MaxTextSize = 14
	scoreConstraint.Parent = scoreLabel

	-- Personal rank label
	local rankLabel = Instance.new("TextLabel")
	rankLabel.Name = "PersonalRank"
	rankLabel.Position = UDim2.new(0.6, 0, 0, 0)
	rankLabel.Size = UDim2.new(0.38, 0, 1, 0)
	rankLabel.BackgroundTransparency = 1
	rankLabel.Text = "Rang: --"
	rankLabel.TextColor3 = TEXT_DIM
	rankLabel.Font = Enum.Font.Code
	rankLabel.TextScaled = true
	rankLabel.TextXAlignment = Enum.TextXAlignment.Right
	rankLabel.Parent = statsFrame

	local rankConstraint = Instance.new("UITextSizeConstraint")
	rankConstraint.MaxTextSize = 14
	rankConstraint.Parent = rankLabel

	self._personalScoreLabel = scoreLabel
	self._personalRankLabel = rankLabel
end

--[[
	_createRefreshIndicator: Small label at bottom indicating cache interval.
]]
function LeaderboardController:_createRefreshIndicator()
	local gui = self._leaderboardGui
	if not gui then return end

	local panel = gui:FindFirstChild("LeaderboardPanel") :: Frame?
	if not panel then return end

	local refreshLabel = Instance.new("TextLabel")
	refreshLabel.Name = "RefreshIndicator"
	refreshLabel.Position = UDim2.new(0, 0, 1, -16)
	refreshLabel.Size = UDim2.new(1, 0, 0, 14)
	refreshLabel.BackgroundTransparency = 1
	refreshLabel.Text = "Aktualisiert alle 60s"
	refreshLabel.TextColor3 = TEXT_DIM
	refreshLabel.Font = Enum.Font.Code
	refreshLabel.TextScaled = true
	refreshLabel.TextXAlignment = Enum.TextXAlignment.Center
	refreshLabel.Parent = panel

	local refreshConstraint = Instance.new("UITextSizeConstraint")
	refreshConstraint.MaxTextSize = 10
	refreshConstraint.Parent = refreshLabel
end

--[[
	_createToggleButton: Button to toggle leaderboard visibility in lobby.
]]
function LeaderboardController:_createToggleButton()
	local gui = self._leaderboardGui
	if not gui then return end

	local button = Instance.new("TextButton")
	button.Name = "LeaderboardToggle"
	button.Position = UDim2.new(0.01, 0, 0.01, 0)
	button.Size = UDim2.new(0, 36, 0, 36)
	button.BackgroundColor3 = PANEL_BG
	button.BackgroundTransparency = 0.3
	button.BorderSizePixel = 0
	button.Text = "LB"
	button.TextColor3 = PANEL_BORDER
	button.Font = Enum.Font.Code
	button.TextScaled = true
	button.Visible = false -- Only shown when panel is hidden
	button.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.Color = PANEL_BORDER
	stroke.Thickness = 1
	stroke.Parent = button

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(44, 44)
	sizeConstraint.Parent = button

	button.MouseButton1Click:Connect(function()
		self:_toggleVisibility()
	end)

	self._toggleButton = button
end

----------------------------------------------------------------------
-- Tab Switching
----------------------------------------------------------------------

--[[
	_switchTab: Switch to a different leaderboard category.
	Checks cache first; if stale (>60s) or missing, requests from server.

	@param category string -- "HighestWave", "TotalKills", or "BestRoundScore"
]]
function LeaderboardController:_switchTab(category: string)
	if category == self._activeCategory then return end

	self._activeCategory = category
	self:_updateTabHighlight(category)

	-- Check cache
	local cached = self._cache[category]
	if cached and (os.clock() - cached.timestamp) < GameConfig.LEADERBOARD.CACHE_INTERVAL then
		-- Use cached data
		self:_populateEntries(cached.entries, category)
	else
		-- Request fresh data from server
		local requestRemote = Net:RemoteEvent("RequestLeaderboard")
		requestRemote:FireServer(category)
	end
end

--[[
	_updateTabHighlight: Highlight active tab, dim inactive tabs.

	@param activeCategory string
]]
function LeaderboardController:_updateTabHighlight(activeCategory: string)
	for category, tabFrame in self._tabButtons do
		local tabColor = TAB_COLORS[category] or PANEL_BORDER
		local tabLabel = tabFrame:FindFirstChild("TabLabel") :: TextLabel?
		local indicator = self._tabIndicators[category]

		if category == activeCategory then
			if tabLabel then
				tabLabel.TextColor3 = tabColor
			end
			if indicator then
				indicator.Visible = true
			end
		else
			if tabLabel then
				tabLabel.TextColor3 = TEXT_DIM
			end
			if indicator then
				indicator.Visible = false
			end
		end
	end
end

----------------------------------------------------------------------
-- Data Population
----------------------------------------------------------------------

--[[
	_populateEntries: Fill the scroll frame with leaderboard entries.

	@param entries table -- Array of { userId, displayName, score }
	@param category string -- Category name for personal stats lookup
]]
function LeaderboardController:_populateEntries(entries: any, category: string)
	local scrollFrame = self._scrollFrame
	if not scrollFrame then return end

	-- Clear existing entries
	for _, child in scrollFrame:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	if typeof(entries) ~= "table" then return end

	local localUserId = LocalPlayer.UserId
	local personalRank: number? = nil
	local personalScore: number? = nil

	for idx, entry in entries do
		local rank = idx
		local name = entry.displayName or "Unknown"
		local score = entry.score or 0
		local userId = entry.userId or 0

		-- Check if this is the local player
		local isLocalPlayer = (userId == localUserId)
		if isLocalPlayer then
			personalRank = rank
			personalScore = score
		end

		local row = Instance.new("Frame")
		row.Name = "Entry_" .. tostring(rank)
		row.Size = UDim2.new(1, 0, 0, 30)
		row.BorderSizePixel = 0
		row.LayoutOrder = rank
		row.Parent = scrollFrame

		-- Row background
		if isLocalPlayer then
			row.BackgroundColor3 = HIGHLIGHT_BG
			row.BackgroundTransparency = 0.2
		else
			row.BackgroundColor3 = if rank % 2 == 0 then ROW_DARK else ROW_LIGHT
			row.BackgroundTransparency = 0.4
		end

		local rowCorner = Instance.new("UICorner")
		rowCorner.CornerRadius = UDim.new(0, 4)
		rowCorner.Parent = row

		-- Rank number
		local rankLabel = Instance.new("TextLabel")
		rankLabel.Name = "Rank"
		rankLabel.Position = UDim2.new(0, 4, 0, 0)
		rankLabel.Size = UDim2.new(0, 30, 1, 0)
		rankLabel.BackgroundTransparency = 1
		rankLabel.Text = "#" .. tostring(rank)
		rankLabel.Font = Enum.Font.Code
		rankLabel.TextScaled = true
		rankLabel.TextXAlignment = Enum.TextXAlignment.Left
		rankLabel.Parent = row

		local rankConstraint = Instance.new("UITextSizeConstraint")
		rankConstraint.MaxTextSize = if rank <= 3 then 16 else 13
		rankConstraint.Parent = rankLabel

		-- Top 3 special styling: medal color
		if rank <= 3 then
			rankLabel.TextColor3 = MEDAL_COLORS[rank]
			row.Size = UDim2.new(1, 0, 0, 34) -- Slightly taller
		else
			rankLabel.TextColor3 = TEXT_WHITE
		end

		-- Player name
		local nameLabel = Instance.new("TextLabel")
		nameLabel.Name = "PlayerName"
		nameLabel.Position = UDim2.new(0, 40, 0, 0)
		nameLabel.Size = UDim2.new(1, -150, 1, 0)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Text = name
		nameLabel.Font = Enum.Font.Code
		nameLabel.TextScaled = true
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		nameLabel.Parent = row

		local nameConstraint = Instance.new("UITextSizeConstraint")
		nameConstraint.MaxTextSize = if rank <= 3 then 15 else 13
		nameConstraint.Parent = nameLabel

		if rank <= 3 then
			nameLabel.TextColor3 = MEDAL_COLORS[rank]
		elseif isLocalPlayer then
			nameLabel.TextColor3 = PANEL_BORDER
		else
			nameLabel.TextColor3 = TEXT_WHITE
		end

		-- Score (right-aligned)
		local scoreLabel = Instance.new("TextLabel")
		scoreLabel.Name = "Score"
		scoreLabel.Position = UDim2.new(1, -105, 0, 0)
		scoreLabel.Size = UDim2.new(0, 100, 1, 0)
		scoreLabel.BackgroundTransparency = 1
		scoreLabel.Text = tostring(score)
		scoreLabel.Font = Enum.Font.Code
		scoreLabel.TextScaled = true
		scoreLabel.TextXAlignment = Enum.TextXAlignment.Right
		scoreLabel.Parent = row

		local scoreConstraint = Instance.new("UITextSizeConstraint")
		scoreConstraint.MaxTextSize = if rank <= 3 then 15 else 13
		scoreConstraint.Parent = scoreLabel

		if rank <= 3 then
			scoreLabel.TextColor3 = MEDAL_COLORS[rank]
		elseif isLocalPlayer then
			scoreLabel.TextColor3 = PANEL_BORDER
		else
			scoreLabel.TextColor3 = TEXT_WHITE
		end
	end

	-- Update personal stats
	self:_updatePersonalStats(personalRank, personalScore)
end

--[[
	_updatePersonalStats: Update the personal rank and score labels.

	@param rank number? -- Player's rank (nil if not in top 50)
	@param score number? -- Player's score for current category
]]
function LeaderboardController:_updatePersonalStats(rank: number?, score: number?)
	if self._personalScoreLabel then
		if score then
			self._personalScoreLabel.Text = "Dein Rekord: " .. tostring(score)
		else
			self._personalScoreLabel.Text = "Dein Rekord: --"
		end
	end

	if self._personalRankLabel then
		if rank then
			self._personalRankLabel.Text = "Rang: #" .. tostring(rank)
		else
			self._personalRankLabel.Text = "Nicht in Top 50"
		end
	end
end

----------------------------------------------------------------------
-- Remote Connections
----------------------------------------------------------------------

--[[
	_connectRemotes: Wire up leaderboard data remote.
]]
function LeaderboardController:_connectRemotes()
	-- Listen for leaderboard data from server
	local leaderboardDataRemote = Net:RemoteEvent("LeaderboardData")
	leaderboardDataRemote.OnClientEvent:Connect(function(data: any)
		if typeof(data) ~= "table" then return end

		local category = data.category
		local entries = data.entries

		if not category or not entries then return end

		-- Cache the data
		self._cache[category] = {
			entries = entries,
			timestamp = os.clock(),
		}

		-- Populate if this is the active category
		if category == self._activeCategory then
			self:_populateEntries(entries, category)
		end
	end)

	-- Hide leaderboard when game starts (GameStateUpdate)
	local gameStateRemote = Net:RemoteEvent("GameStateUpdate")
	gameStateRemote.OnClientEvent:Connect(function(state: string, _duration: number?)
		if state == "Active" or state == "Countdown" then
			self:_hideLeaderboard()
		end
	end)
end

----------------------------------------------------------------------
-- Visibility
----------------------------------------------------------------------

--[[
	_toggleVisibility: Toggle leaderboard panel visibility.
]]
function LeaderboardController:_toggleVisibility()
	if self._isVisible then
		self:_hideLeaderboard()
	else
		self:_showLeaderboard()
	end
end

--[[
	_hideLeaderboard: Hide the leaderboard panel, show toggle button.
]]
function LeaderboardController:_hideLeaderboard()
	self._isVisible = false
	local gui = self._leaderboardGui
	if not gui then return end

	local panel = gui:FindFirstChild("LeaderboardPanel") :: Frame?
	if panel then
		panel.Visible = false
	end

	if self._toggleButton then
		self._toggleButton.Visible = true
	end
end

--[[
	_showLeaderboard: Show the leaderboard panel, hide toggle button.
]]
function LeaderboardController:_showLeaderboard()
	self._isVisible = true
	local gui = self._leaderboardGui
	if not gui then return end

	local panel = gui:FindFirstChild("LeaderboardPanel") :: Frame?
	if panel then
		panel.Visible = true
	end

	if self._toggleButton then
		self._toggleButton.Visible = false
	end
end

return LeaderboardController
