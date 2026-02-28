--!strict
--[[
	LobbyController.luau
	Client-side lobby UI for Galactic Defenders multiplayer lobby.

	Creates a full lobby interface with mode selection (Normal/Hard/Endlos),
	ready button with toggle, countdown timer display, 8-player ready list,
	friend invite via SocialService, matchmaking status indicator, and
	checkpoint start-wave selector for returning players.

	All UI follows retro-arcade neon styling matching existing HUD aesthetic
	(Enum.Font.Code, dark panels, cyan/magenta accents, rounded corners).
	Minimum 44px touch targets for mobile friendliness (HUD-10 pattern).

	Remote connections: LobbyReadyUpdate, LobbyCountdown, LobbyPlayerList,
	GameModeSelected, MatchmakingStatus, GameStateUpdate, LobbyCheckpointInfo,
	SelectStartWave.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: MULT-02 (lobby/ready system), MULT-05 (player list), PLYR-02 (checkpoints)
]]

local Players = game:GetService("Players")
local SocialService = game:GetService("SocialService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Packages.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local LobbyController = {}

local LocalPlayer = Players.LocalPlayer

----------------------------------------------------------------------
-- UI Colors (matching HUD aesthetic)
----------------------------------------------------------------------

local PANEL_BG = Color3.fromRGB(12, 10, 20)
local PANEL_BORDER = Color3.fromRGB(0, 220, 255)
local TEXT_COLOR = Color3.fromRGB(0, 220, 255)
local TEXT_WHITE = Color3.fromRGB(255, 255, 255)
local MODE_COLORS = {
	Normal = Color3.fromRGB(0, 200, 100),
	Hard = Color3.fromRGB(255, 50, 50),
	Endlos = Color3.fromRGB(160, 50, 255),
}
local READY_GREEN = Color3.fromRGB(0, 220, 100)
local READY_DIM = Color3.fromRGB(80, 70, 100)

----------------------------------------------------------------------
-- UI element references
----------------------------------------------------------------------

LobbyController._lobbyGui = nil :: ScreenGui?
LobbyController._modeButtons = {} :: { [string]: Frame }
LobbyController._readyButton = nil :: TextButton?
LobbyController._readyLabel = nil :: TextLabel?
LobbyController._countdownLabel = nil :: TextLabel?
LobbyController._countdownContainer = nil :: Frame?
LobbyController._playerListContainer = nil :: Frame?
LobbyController._matchmakingLabel = nil :: TextLabel?
LobbyController._inviteButton = nil :: TextButton?
LobbyController._checkpointContainer = nil :: Frame?
LobbyController._checkpointButtons = {} :: { [number]: TextButton }
LobbyController._checkpointLabel = nil :: TextLabel?

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------

LobbyController._isReady = false :: boolean
LobbyController._selectedMode = "Normal" :: string
LobbyController._countdownActive = false :: boolean
LobbyController._countdownEndTime = 0 :: number
LobbyController._playerEntries = {} :: { Frame }
LobbyController._pulseConnection = nil :: any
LobbyController._countdownConnection = nil :: any
LobbyController._selectedStartWave = 1 :: number
LobbyController._highestCheckpointWave = 0 :: number

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Create the lobby UI hierarchy synchronously.
	UI is created in a ScreenGui with DisplayOrder 60 (above HUD).
]]
function LobbyController:OnInit()
	self._isReady = false
	self._selectedMode = "Normal"
	self._countdownActive = false
	self._countdownEndTime = 0
	self._modeButtons = {}
	self._playerEntries = {}
	self._selectedStartWave = 1
	self._highestCheckpointWave = 0
	self._checkpointButtons = {}

	self:_createLobbyGui()
	self:_createModeSelector()
	self:_createCheckpointSelector()
	self:_createReadyButton()
	self:_createCountdownDisplay()
	self:_createPlayerList()
	self:_createInviteButton()
	self:_createMatchmakingStatus()
end

--[[
	OnStart: Connect remotes and start button handlers.
	Hides lobby UI when game starts.
]]
function LobbyController:OnStart()
	self:_connectRemotes()
	self:_connectButtonHandlers()
	self:_startReadyButtonPulse()
end

----------------------------------------------------------------------
-- UI Creation
----------------------------------------------------------------------

--[[
	_createLobbyGui: Main ScreenGui for lobby interface.
]]
function LobbyController:_createLobbyGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "LobbyGui"
	gui.DisplayOrder = 60
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 10)

	self._lobbyGui = gui
end

--[[
	_createModeSelector: Three mode buttons (Normal/Hard/Endlos) at top center.
]]
function LobbyController:_createModeSelector()
	local gui = self._lobbyGui
	if not gui then
		return
	end

	local container = Instance.new("Frame")
	container.Name = "ModeSelector"
	container.Position = UDim2.new(0.25, 0, 0.05, 0)
	container.Size = UDim2.new(0.5, 0, 0.08, 0)
	container.BackgroundTransparency = 1
	container.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0.02, 0)
	layout.Parent = container

	local modeNames = { "Normal", "Hard", "Endlos" }

	for _, modeName in modeNames do
		local modeColor = MODE_COLORS[modeName]

		local buttonFrame = Instance.new("Frame")
		buttonFrame.Name = "Mode_" .. modeName
		buttonFrame.Size = UDim2.new(0.3, 0, 1, 0)
		buttonFrame.BackgroundColor3 = PANEL_BG
		buttonFrame.BackgroundTransparency = 0.3
		buttonFrame.BorderSizePixel = 0
		buttonFrame.Parent = container

		local sizeConstraint = Instance.new("UISizeConstraint")
		sizeConstraint.MinSize = Vector2.new(44, 44)
		sizeConstraint.Parent = buttonFrame

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = buttonFrame

		local stroke = Instance.new("UIStroke")
		stroke.Name = "ModeStroke"
		stroke.Color = if modeName == "Normal" then modeColor else READY_DIM
		stroke.Thickness = 2
		stroke.Parent = buttonFrame

		local label = Instance.new("TextLabel")
		label.Name = "ModeLabel"
		label.Size = UDim2.new(1, 0, 1, 0)
		label.BackgroundTransparency = 1
		label.Text = string.upper(modeName)
		label.TextColor3 = if modeName == "Normal" then modeColor else READY_DIM
		label.Font = Enum.Font.Code
		label.TextScaled = true
		label.Parent = buttonFrame

		local textConstraint = Instance.new("UITextSizeConstraint")
		textConstraint.MaxTextSize = 20
		textConstraint.Parent = label

		-- Click target
		local clickButton = Instance.new("TextButton")
		clickButton.Name = "ClickTarget"
		clickButton.Size = UDim2.new(1, 0, 1, 0)
		clickButton.BackgroundTransparency = 1
		clickButton.Text = ""
		clickButton.ZIndex = 5
		clickButton.Parent = buttonFrame

		self._modeButtons[modeName] = buttonFrame
	end

	-- Highlight default mode
	self:_updateModeHighlight("Normal")
end

--[[
	_createCheckpointSelector: Start-Welle dropdown selector below mode buttons.
	Shows available checkpoint waves based on player's highestCheckpointWave.
	Locked waves are grayed out with a lock indicator.
]]
function LobbyController:_createCheckpointSelector()
	local gui = self._lobbyGui
	if not gui then
		return
	end

	local container = Instance.new("Frame")
	container.Name = "CheckpointSelector"
	container.Position = UDim2.new(0.3, 0, 0.15, 0)
	container.Size = UDim2.new(0.4, 0, 0.15, 0)
	container.BackgroundColor3 = PANEL_BG
	container.BackgroundTransparency = 0.3
	container.BorderSizePixel = 0
	container.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = container

	local stroke = Instance.new("UIStroke")
	stroke.Color = PANEL_BORDER
	stroke.Thickness = 2
	stroke.Parent = container

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 4)
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = container

	-- Label: "Start-Welle:"
	local label = Instance.new("TextLabel")
	label.Name = "StartWaveLabel"
	label.Size = UDim2.new(1, 0, 0, 18)
	label.Position = UDim2.new(0, 0, 0, 0)
	label.BackgroundTransparency = 1
	label.Text = "Start-Welle:"
	label.TextColor3 = TEXT_COLOR
	label.Font = Enum.Font.Code
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = container

	local labelConstraint = Instance.new("UITextSizeConstraint")
	labelConstraint.MaxTextSize = 14
	labelConstraint.Parent = label

	self._checkpointLabel = label

	-- Wave options container (horizontal scroll of buttons)
	local optionsFrame = Instance.new("Frame")
	optionsFrame.Name = "WaveOptions"
	optionsFrame.Size = UDim2.new(1, 0, 1, -22)
	optionsFrame.Position = UDim2.new(0, 0, 0, 22)
	optionsFrame.BackgroundTransparency = 1
	optionsFrame.Parent = container

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.Parent = optionsFrame

	self._checkpointContainer = container

	-- Build initial options (only Wave 1 available until server sends checkpoint info)
	self:_rebuildCheckpointOptions()
end

--[[
	_rebuildCheckpointOptions: Rebuild checkpoint wave buttons based on
	current highestCheckpointWave. Shows Welle 1 (always), plus earned
	checkpoints in increments of CHECKPOINT_INTERVAL.
]]
function LobbyController:_rebuildCheckpointOptions()
	local gui = self._lobbyGui
	if not gui then return end

	local container = gui:FindFirstChild("CheckpointSelector") :: Frame?
	if not container then return end

	local optionsFrame = container:FindFirstChild("WaveOptions") :: Frame?
	if not optionsFrame then return end

	-- Clear existing buttons
	for _, child in optionsFrame:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	self._checkpointButtons = {}

	local interval = GameConfig.CHECKPOINT_INTERVAL
	local maxWave = self._highestCheckpointWave

	-- Generate available wave options: 1, 10, 20, 30, etc.
	local waveOptions: { number } = { 1 }
	local w = interval
	while w <= 100 do -- reasonable upper bound
		table.insert(waveOptions, w)
		w += interval
	end

	for _, wave in waveOptions do
		local isAvailable = (wave == 1) or (wave <= maxWave)
		local isSelected = (wave == self._selectedStartWave)

		local btn = Instance.new("TextButton")
		btn.Name = "Wave_" .. tostring(wave)
		btn.Size = UDim2.new(0, 60, 0, 32)
		btn.BackgroundColor3 = if isSelected then Color3.fromRGB(0, 80, 100) else PANEL_BG
		btn.BackgroundTransparency = if isSelected then 0.2 else 0.5
		btn.BorderSizePixel = 0
		btn.Font = Enum.Font.Code
		btn.TextScaled = true
		btn.Parent = optionsFrame

		local sizeConstraint = Instance.new("UISizeConstraint")
		sizeConstraint.MinSize = Vector2.new(44, 32)
		sizeConstraint.Parent = btn

		local btnCorner = Instance.new("UICorner")
		btnCorner.CornerRadius = UDim.new(0, 6)
		btnCorner.Parent = btn

		local btnStroke = Instance.new("UIStroke")
		btnStroke.Name = "WaveStroke"
		btnStroke.Thickness = if isSelected then 2 else 1
		btnStroke.Parent = btn

		local textConstraint = Instance.new("UITextSizeConstraint")
		textConstraint.MaxTextSize = 13
		textConstraint.Parent = btn

		if isAvailable then
			btn.Text = "W" .. tostring(wave)
			btn.TextColor3 = if isSelected then TEXT_COLOR else TEXT_WHITE
			btnStroke.Color = if isSelected then TEXT_COLOR else READY_DIM

			local capturedWave = wave -- capture for closure
			btn.MouseButton1Click:Connect(function()
				self:_selectStartWave(capturedWave)
			end)
		else
			-- Locked: grayed out with lock symbol
			btn.Text = "W" .. tostring(wave) .. " X"
			btn.TextColor3 = READY_DIM
			btnStroke.Color = Color3.fromRGB(50, 45, 60)
			btn.Active = false
		end

		self._checkpointButtons[wave] = btn
	end
end

--[[
	_selectStartWave: Select a start wave and notify server.

	@param wave number -- Selected start wave
]]
function LobbyController:_selectStartWave(wave: number)
	if self._countdownActive then return end
	if wave == self._selectedStartWave then return end

	self._selectedStartWave = wave

	-- Notify server
	local selectRemote = Net:RemoteEvent("SelectStartWave")
	selectRemote:FireServer(wave)

	-- Rebuild options to update visual selection
	self:_rebuildCheckpointOptions()
end

--[[
	_createReadyButton: Large centered ready/not-ready toggle button.
]]
function LobbyController:_createReadyButton()
	local gui = self._lobbyGui
	if not gui then
		return
	end

	local container = Instance.new("Frame")
	container.Name = "ReadyContainer"
	container.Position = UDim2.new(0.35, 0, 0.35, 0)
	container.Size = UDim2.new(0.3, 0, 0.1, 0)
	container.BackgroundColor3 = PANEL_BG
	container.BackgroundTransparency = 0.2
	container.BorderSizePixel = 0
	container.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = container

	local stroke = Instance.new("UIStroke")
	stroke.Name = "ReadyStroke"
	stroke.Color = READY_DIM
	stroke.Thickness = 3
	stroke.Parent = container

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(44, 44)
	sizeConstraint.Parent = container

	local readyButton = Instance.new("TextButton")
	readyButton.Name = "ReadyButton"
	readyButton.Size = UDim2.new(1, 0, 1, 0)
	readyButton.BackgroundTransparency = 1
	readyButton.Text = ""
	readyButton.ZIndex = 5
	readyButton.Parent = container

	local readyLabel = Instance.new("TextLabel")
	readyLabel.Name = "ReadyLabel"
	readyLabel.Size = UDim2.new(1, 0, 1, 0)
	readyLabel.BackgroundTransparency = 1
	readyLabel.Text = "READY"
	readyLabel.TextColor3 = READY_DIM
	readyLabel.Font = Enum.Font.Code
	readyLabel.TextScaled = true
	readyLabel.Parent = container

	local textConstraint = Instance.new("UITextSizeConstraint")
	textConstraint.MaxTextSize = 28
	textConstraint.Parent = readyLabel

	self._readyButton = readyButton
	self._readyLabel = readyLabel
end

--[[
	_createCountdownDisplay: Countdown timer shown when countdown is active.
]]
function LobbyController:_createCountdownDisplay()
	local gui = self._lobbyGui
	if not gui then
		return
	end

	local container = Instance.new("Frame")
	container.Name = "CountdownDisplay"
	container.Position = UDim2.new(0.3, 0, 0.18, 0)
	container.Size = UDim2.new(0.4, 0, 0.12, 0)
	container.BackgroundColor3 = PANEL_BG
	container.BackgroundTransparency = 0.4
	container.BorderSizePixel = 0
	container.Visible = false
	container.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = container

	local stroke = Instance.new("UIStroke")
	stroke.Color = PANEL_BORDER
	stroke.Thickness = 2
	stroke.Parent = container

	local label = Instance.new("TextLabel")
	label.Name = "CountdownText"
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = "STARTING IN 60..."
	label.TextColor3 = TEXT_COLOR
	label.Font = Enum.Font.Code
	label.TextScaled = true
	label.Parent = container

	local textConstraint = Instance.new("UITextSizeConstraint")
	textConstraint.MaxTextSize = 36
	textConstraint.Parent = label

	self._countdownContainer = container
	self._countdownLabel = label
end

--[[
	_createPlayerList: Right-side player list with ready status indicators.
]]
function LobbyController:_createPlayerList()
	local gui = self._lobbyGui
	if not gui then
		return
	end

	local container = Instance.new("Frame")
	container.Name = "PlayerList"
	container.Position = UDim2.new(0.72, 0, 0.15, 0)
	container.Size = UDim2.new(0.26, 0, 0.55, 0)
	container.BackgroundColor3 = PANEL_BG
	container.BackgroundTransparency = 0.3
	container.BorderSizePixel = 0
	container.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = container

	local stroke = Instance.new("UIStroke")
	stroke.Color = PANEL_BORDER
	stroke.Thickness = 2
	stroke.Parent = container

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = container

	-- Title
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0.08, 0)
	title.Position = UDim2.new(0, 0, 0, 0)
	title.BackgroundTransparency = 1
	title.Text = "PLAYERS"
	title.TextColor3 = TEXT_COLOR
	title.Font = Enum.Font.Code
	title.TextScaled = true
	title.Parent = container

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MaxTextSize = 16
	titleConstraint.Parent = title

	-- Player entries area
	local entriesFrame = Instance.new("Frame")
	entriesFrame.Name = "Entries"
	entriesFrame.Size = UDim2.new(1, 0, 0.88, 0)
	entriesFrame.Position = UDim2.new(0, 0, 0.1, 0)
	entriesFrame.BackgroundTransparency = 1
	entriesFrame.Parent = container

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = entriesFrame

	self._playerListContainer = entriesFrame
end

--[[
	_createInviteButton: Bottom-right invite friends button.
]]
function LobbyController:_createInviteButton()
	local gui = self._lobbyGui
	if not gui then
		return
	end

	local button = Instance.new("TextButton")
	button.Name = "InviteButton"
	button.Position = UDim2.new(0.72, 0, 0.75, 0)
	button.Size = UDim2.new(0.26, 0, 0.06, 0)
	button.BackgroundColor3 = PANEL_BG
	button.BackgroundTransparency = 0.2
	button.BorderSizePixel = 0
	button.Text = "INVITE FRIENDS"
	button.TextColor3 = TEXT_COLOR
	button.Font = Enum.Font.Code
	button.TextScaled = true
	button.Parent = gui

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(44, 44)
	sizeConstraint.Parent = button

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.Color = TEXT_COLOR
	stroke.Thickness = 2
	stroke.Parent = button

	local textConstraint = Instance.new("UITextSizeConstraint")
	textConstraint.MaxTextSize = 16
	textConstraint.Parent = button

	self._inviteButton = button
end

--[[
	_createMatchmakingStatus: Bottom-center matchmaking status label.
]]
function LobbyController:_createMatchmakingStatus()
	local gui = self._lobbyGui
	if not gui then
		return
	end

	local label = Instance.new("TextLabel")
	label.Name = "MatchmakingStatus"
	label.Position = UDim2.new(0.3, 0, 0.85, 0)
	label.Size = UDim2.new(0.4, 0, 0.04, 0)
	label.BackgroundTransparency = 1
	label.Text = ""
	label.TextColor3 = TEXT_COLOR
	label.Font = Enum.Font.Code
	label.TextScaled = true
	label.Visible = false
	label.Parent = gui

	local textConstraint = Instance.new("UITextSizeConstraint")
	textConstraint.MaxTextSize = 16
	textConstraint.Parent = label

	self._matchmakingLabel = label
end

----------------------------------------------------------------------
-- Remote Connections
----------------------------------------------------------------------

--[[
	_connectRemotes: Wire up all lobby-related server remotes.
]]
function LobbyController:_connectRemotes()
	-- 1. GameModeSelected -- sync mode selection across clients
	local gameModeRemote = Net:RemoteEvent("GameModeSelected")
	gameModeRemote.OnClientEvent:Connect(function(mode: string)
		self._selectedMode = mode
		self:_updateModeHighlight(mode)
	end)

	-- 2. LobbyReadyUpdate -- individual ready state change
	local readyUpdateRemote = Net:RemoteEvent("LobbyReadyUpdate")
	readyUpdateRemote.OnClientEvent:Connect(function(playerName: string, isReady: boolean)
		self:_updatePlayerReadyState(playerName, isReady)
	end)

	-- 3. LobbyCountdown -- countdown timer update
	local countdownRemote = Net:RemoteEvent("LobbyCountdown")
	countdownRemote.OnClientEvent:Connect(function(secondsRemaining: number)
		self._countdownActive = secondsRemaining > 0
		self._countdownEndTime = os.clock() + secondsRemaining

		if self._countdownContainer then
			self._countdownContainer.Visible = self._countdownActive
		end

		if secondsRemaining <= 0 then
			-- Game starting
			if self._countdownLabel then
				self._countdownLabel.Text = "TELEPORTING..."
			end
		end

		-- Start countdown update loop if not already running
		if self._countdownActive and not self._countdownConnection then
			self:_startCountdownLoop()
		end
	end)

	-- 4. LobbyPlayerList -- full player list update
	local playerListRemote = Net:RemoteEvent("LobbyPlayerList")
	playerListRemote.OnClientEvent:Connect(function(playerData: any)
		self:_populatePlayerList(playerData)
	end)

	-- 5. MatchmakingStatus -- matchmaking indicator
	local matchmakingRemote = Net:RemoteEvent("MatchmakingStatus")
	matchmakingRemote.OnClientEvent:Connect(function(statusText: string)
		if self._matchmakingLabel then
			self._matchmakingLabel.Text = statusText
			self._matchmakingLabel.Visible = statusText ~= ""
		end
	end)

	-- 6. GameStateUpdate -- hide lobby UI when game starts
	local gameStateRemote = Net:RemoteEvent("GameStateUpdate")
	gameStateRemote.OnClientEvent:Connect(function(state: string, _duration: number?)
		if state == "Active" or state == "Countdown" then
			-- Game has started, destroy lobby UI
			self:_destroyLobbyUI()
		end
	end)

	-- 7. LobbyCheckpointInfo -- available checkpoint waves from server
	local checkpointRemote = Net:RemoteEvent("LobbyCheckpointInfo")
	checkpointRemote.OnClientEvent:Connect(function(data: any)
		if typeof(data) == "table" and typeof(data.highestCheckpointWave) == "number" then
			self._highestCheckpointWave = data.highestCheckpointWave
			self:_rebuildCheckpointOptions()
		end
	end)
end

----------------------------------------------------------------------
-- Button Handlers
----------------------------------------------------------------------

--[[
	_connectButtonHandlers: Connect click handlers for all interactive elements.
]]
function LobbyController:_connectButtonHandlers()
	-- Ready button toggle
	if self._readyButton then
		self._readyButton.MouseButton1Click:Connect(function()
			self._isReady = not self._isReady

			if self._isReady then
				local readyRemote = Net:RemoteEvent("RequestReady")
				readyRemote:FireServer()
			else
				local unreadyRemote = Net:RemoteEvent("RequestUnready")
				unreadyRemote:FireServer()
			end

			self:_updateReadyVisual()
		end)
	end

	-- Mode selection buttons
	for modeName, buttonFrame in self._modeButtons do
		local clickTarget = buttonFrame:FindFirstChild("ClickTarget")
		if clickTarget and clickTarget:IsA("TextButton") then
			local mode = modeName -- Capture for closure
			clickTarget.MouseButton1Click:Connect(function()
				if self._countdownActive then
					return -- Buttons disabled after countdown starts
				end

				local selectRemote = Net:RemoteEvent("SelectGameMode")
				selectRemote:FireServer(mode)
			end)
		end
	end

	-- Invite button
	if self._inviteButton then
		self._inviteButton.MouseButton1Click:Connect(function()
			pcall(function()
				SocialService:PromptGameInvite(LocalPlayer)
			end)
		end)
	end
end

----------------------------------------------------------------------
-- Visual Updates
----------------------------------------------------------------------

--[[
	_updateModeHighlight: Highlight the selected mode, dim others.
]]
function LobbyController:_updateModeHighlight(selectedMode: string)
	for modeName, buttonFrame in self._modeButtons do
		local stroke = buttonFrame:FindFirstChild("ModeStroke") :: UIStroke?
		local label = buttonFrame:FindFirstChild("ModeLabel") :: TextLabel?
		local modeColor = MODE_COLORS[modeName]

		if modeName == selectedMode then
			-- Active: filled background with glow
			buttonFrame.BackgroundTransparency = 0.1
			if stroke then
				stroke.Color = modeColor
			end
			if label then
				label.TextColor3 = modeColor
			end
		else
			-- Inactive: outline only
			buttonFrame.BackgroundTransparency = 0.6
			if stroke then
				stroke.Color = READY_DIM
			end
			if label then
				label.TextColor3 = READY_DIM
			end
		end
	end
end

--[[
	_updateReadyVisual: Update ready button appearance based on state.
]]
function LobbyController:_updateReadyVisual()
	local readyLabel = self._readyLabel
	if not readyLabel then
		return
	end

	local container = readyLabel.Parent :: Frame?
	if not container then
		return
	end

	local stroke = container:FindFirstChild("ReadyStroke") :: UIStroke?

	if self._isReady then
		readyLabel.Text = "NOT READY"
		readyLabel.TextColor3 = READY_GREEN
		if stroke then
			stroke.Color = READY_GREEN
		end
		container.BackgroundTransparency = 0.1
	else
		readyLabel.Text = "READY"
		readyLabel.TextColor3 = READY_DIM
		if stroke then
			stroke.Color = READY_DIM
		end
		container.BackgroundTransparency = 0.2
	end
end

--[[
	_updatePlayerReadyState: Update a single player's ready indicator in the list.
]]
function LobbyController:_updatePlayerReadyState(playerName: string, isReady: boolean)
	local container = self._playerListContainer
	if not container then
		return
	end

	for _, entry in container:GetChildren() do
		if entry:IsA("Frame") then
			local nameLabel = entry:FindFirstChild("PlayerName") :: TextLabel?
			local statusLabel = entry:FindFirstChild("ReadyStatus") :: TextLabel?
			if nameLabel and nameLabel.Text == playerName and statusLabel then
				if isReady then
					statusLabel.Text = "[READY]"
					statusLabel.TextColor3 = READY_GREEN
				else
					statusLabel.Text = "[-]"
					statusLabel.TextColor3 = READY_DIM
				end
			end
		end
	end
end

--[[
	_populatePlayerList: Fill the player list with full data from server.
	Data format: { { name = "Player1", isReady = true }, ... }
]]
function LobbyController:_populatePlayerList(playerData: any)
	local container = self._playerListContainer
	if not container then
		return
	end

	-- Clear existing entries
	for _, child in container:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	if typeof(playerData) ~= "table" then
		return
	end

	for idx, entry in playerData do
		local row = Instance.new("Frame")
		row.Name = "Player_" .. tostring(idx)
		row.Size = UDim2.new(1, 0, 0, 28)
		row.BackgroundTransparency = if idx % 2 == 0 then 0.85 else 1
		row.BackgroundColor3 = Color3.fromRGB(30, 25, 40)
		row.BorderSizePixel = 0
		row.LayoutOrder = idx
		row.Parent = container

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Name = "PlayerName"
		nameLabel.Size = UDim2.new(0.65, 0, 1, 0)
		nameLabel.Position = UDim2.new(0, 0, 0, 0)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Text = entry.name or "Unknown"
		nameLabel.TextColor3 = TEXT_WHITE
		nameLabel.Font = Enum.Font.Code
		nameLabel.TextScaled = true
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.Parent = row

		local nameConstraint = Instance.new("UITextSizeConstraint")
		nameConstraint.MaxTextSize = 14
		nameConstraint.Parent = nameLabel

		local statusLabel = Instance.new("TextLabel")
		statusLabel.Name = "ReadyStatus"
		statusLabel.Size = UDim2.new(0.35, 0, 1, 0)
		statusLabel.Position = UDim2.new(0.65, 0, 0, 0)
		statusLabel.BackgroundTransparency = 1
		statusLabel.Font = Enum.Font.Code
		statusLabel.TextScaled = true
		statusLabel.TextXAlignment = Enum.TextXAlignment.Right
		statusLabel.Parent = row

		local statusConstraint = Instance.new("UITextSizeConstraint")
		statusConstraint.MaxTextSize = 14
		statusConstraint.Parent = statusLabel

		if entry.isReady then
			statusLabel.Text = "[READY]"
			statusLabel.TextColor3 = READY_GREEN
		else
			statusLabel.Text = "[-]"
			statusLabel.TextColor3 = READY_DIM
		end
	end
end

----------------------------------------------------------------------
-- Countdown Loop
----------------------------------------------------------------------

--[[
	_startCountdownLoop: Update countdown display every frame.
	Adds urgency effects in last 10 seconds.
]]
function LobbyController:_startCountdownLoop()
	if self._countdownConnection then
		return -- Already running
	end

	local RunService = game:GetService("RunService")
	self._countdownConnection = RunService.RenderStepped:Connect(function()
		if not self._countdownActive then
			if self._countdownConnection then
				self._countdownConnection:Disconnect()
				self._countdownConnection = nil
			end
			return
		end

		local remaining = math.max(0, math.ceil(self._countdownEndTime - os.clock()))
		if self._countdownLabel then
			if remaining <= 0 then
				self._countdownLabel.Text = "TELEPORTING..."
				self._countdownActive = false
			else
				self._countdownLabel.Text = "STARTING IN " .. tostring(remaining) .. "..."
			end

			-- Urgency effect in last 10 seconds: pulse text size
			if remaining <= 10 and remaining > 0 then
				local pulse = 1 + 0.1 * math.sin(os.clock() * 6)
				self._countdownLabel.TextScaled = false
				self._countdownLabel.TextSize = math.floor(32 * pulse)
			else
				self._countdownLabel.TextScaled = true
			end
		end
	end)
end

----------------------------------------------------------------------
-- Ready Button Pulse
----------------------------------------------------------------------

--[[
	_startReadyButtonPulse: Pulsing border animation on the ready button.
]]
function LobbyController:_startReadyButtonPulse()
	local readyLabel = self._readyLabel
	if not readyLabel then
		return
	end

	local container = readyLabel.Parent :: Frame?
	if not container then
		return
	end

	local stroke = container:FindFirstChild("ReadyStroke") :: UIStroke?
	if not stroke then
		return
	end

	local RunService = game:GetService("RunService")
	self._pulseConnection = RunService.RenderStepped:Connect(function()
		if self._isReady then
			-- Steady glow when ready
			stroke.Thickness = 3
		else
			-- Pulse thickness when not ready (invite to click)
			local pulse = 2 + 1.5 * math.abs(math.sin(os.clock() * 3))
			stroke.Thickness = pulse
		end
	end)
end

----------------------------------------------------------------------
-- Cleanup
----------------------------------------------------------------------

--[[
	_destroyLobbyUI: Remove all lobby UI when transitioning to gameplay.
]]
function LobbyController:_destroyLobbyUI()
	-- Disconnect animations
	if self._pulseConnection then
		self._pulseConnection:Disconnect()
		self._pulseConnection = nil
	end
	if self._countdownConnection then
		self._countdownConnection:Disconnect()
		self._countdownConnection = nil
	end

	-- Destroy ScreenGui
	if self._lobbyGui then
		self._lobbyGui:Destroy()
		self._lobbyGui = nil
	end

	-- Clear references
	self._modeButtons = {}
	self._readyButton = nil
	self._readyLabel = nil
	self._countdownLabel = nil
	self._countdownContainer = nil
	self._playerListContainer = nil
	self._matchmakingLabel = nil
	self._inviteButton = nil
	self._checkpointContainer = nil
	self._checkpointButtons = {}
	self._checkpointLabel = nil
end

return LobbyController
