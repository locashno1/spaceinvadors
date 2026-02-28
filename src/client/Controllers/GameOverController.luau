--!strict
--[[
	GameOverController.luau
	Game Over overlay UI for Galactic Defenders.

	Shows round statistics with personal highscore comparison after game ends.
	Provides two action buttons:
	- "NOCHMAL" (Restart): Fires RequestRestart to restart from Wave 1
	- "ZURUECK ZUR LOBBY" (Return to Lobby): Fires RequestReturnToLobby

	Encourages the player by showing what was gained (currencies, kills)
	and comparing against personal best (highscore).

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: PLYR-03 (Game Over screen), PLYR-04 (restart flow)
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Packages.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local GameOverController = {}

local LocalPlayer = Players.LocalPlayer

----------------------------------------------------------------------
-- UI element references
----------------------------------------------------------------------

GameOverController._screenGui = nil :: ScreenGui?
GameOverController._overlay = nil :: Frame?
GameOverController._centerPanel = nil :: Frame?
GameOverController._wavesLabel = nil :: TextLabel?
GameOverController._killsLabel = nil :: TextLabel?
GameOverController._earningsLabel = nil :: TextLabel?
GameOverController._highscoreSection = nil :: Frame?
GameOverController._highscoreLabel = nil :: TextLabel?
GameOverController._reassuranceLabel = nil :: TextLabel?
GameOverController._nochmalBtn = nil :: TextButton?
GameOverController._lobbyBtn = nil :: TextButton?

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------

local DISPLAY_ORDER = 100 -- Above HUD (15), spectate (50), scoreboard (95)
local PANEL_WIDTH = 600
local PANEL_HEIGHT = 520
local NEON_CYAN = Color3.fromRGB(0, 220, 255)
local NEON_RED = Color3.fromRGB(255, 50, 50)
local NEON_MAGENTA = Color3.fromRGB(255, 0, 180)
local NEON_GOLD = Color3.fromRGB(255, 200, 0)
local NEON_GREEN = Color3.fromRGB(50, 255, 100)
local PANEL_BG = Color3.fromRGB(20, 18, 30)
local WHITE = Color3.fromRGB(255, 255, 255)

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Build the Game Over overlay UI (hidden by default).
	Runs synchronously during bootstrap.
]]
function GameOverController:OnInit()
	self:_createScreenGui()
	self:_createOverlay()
	self:_createCenterPanel()
	self:_createTitle()
	self:_createStatsSection()
	self:_createHighscoreSection()
	self:_createDivider()
	self:_createReassuranceText()
	self:_createButtons()
end

--[[
	OnStart: Connect to GameOverData remote and button handlers.
	Runs asynchronously after all controllers initialized.
]]
function GameOverController:OnStart()
	-- Listen for GameOverData from server
	local gameOverDataRemote = Net:RemoteEvent("GameOverData")
	gameOverDataRemote.OnClientEvent:Connect(function(data: any)
		self:_onGameOverData(data)
	end)
end

----------------------------------------------------------------------
-- UI Creation Methods
----------------------------------------------------------------------

--[[
	_createScreenGui: Create ScreenGui with high DisplayOrder.
]]
function GameOverController:_createScreenGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "GameOverGui"
	gui.DisplayOrder = DISPLAY_ORDER
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Enabled = false -- Hidden by default
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 10)

	self._screenGui = gui
end

--[[
	_createOverlay: Full-screen semi-transparent dark overlay.
]]
function GameOverController:_createOverlay()
	local gui = self._screenGui
	if not gui then return end

	local overlay = Instance.new("Frame")
	overlay.Name = "Overlay"
	overlay.Size = UDim2.new(1, 0, 1, 0)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 0.3
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 1
	overlay.Parent = gui

	self._overlay = overlay
end

--[[
	_createCenterPanel: Center panel with dark background and neon cyan border.
	Responsive sizing using Scale + offset for desktop, constrained for mobile.
]]
function GameOverController:_createCenterPanel()
	local gui = self._screenGui
	if not gui then return end

	local panel = Instance.new("Frame")
	panel.Name = "CenterPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	panel.Size = UDim2.new(0, PANEL_WIDTH, 0, PANEL_HEIGHT)
	panel.BackgroundColor3 = PANEL_BG
	panel.BorderSizePixel = 0
	panel.ZIndex = 2
	panel.Parent = gui

	-- Neon cyan border
	local stroke = Instance.new("UIStroke")
	stroke.Color = NEON_CYAN
	stroke.Thickness = 3
	stroke.Parent = panel

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = panel

	-- Padding for content
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 20)
	padding.PaddingBottom = UDim.new(0, 20)
	padding.PaddingLeft = UDim.new(0, 30)
	padding.PaddingRight = UDim.new(0, 30)
	padding.Parent = panel

	-- Size constraint for mobile responsiveness
	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MaxSize = Vector2.new(PANEL_WIDTH, PANEL_HEIGHT)
	sizeConstraint.MinSize = Vector2.new(320, 400)
	sizeConstraint.Parent = panel

	self._centerPanel = panel
end

--[[
	_createTitle: "GAME OVER" title in large retro font, neon red color.
]]
function GameOverController:_createTitle()
	local panel = self._centerPanel
	if not panel then return end

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0, 50)
	title.Position = UDim2.new(0, 0, 0, 0)
	title.BackgroundTransparency = 1
	title.Text = "GAME OVER"
	title.TextColor3 = NEON_RED
	title.Font = Enum.Font.GothamBold
	title.TextSize = 40
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.ZIndex = 3
	title.Parent = panel

	-- Subtle glow effect via TextStrokeColor3
	title.TextStrokeTransparency = 0.6
	title.TextStrokeColor3 = NEON_RED
end

--[[
	_createStatsSection: Three stat rows (waves, kills, earnings).
]]
function GameOverController:_createStatsSection()
	local panel = self._centerPanel
	if not panel then return end

	local statsFrame = Instance.new("Frame")
	statsFrame.Name = "Stats"
	statsFrame.Size = UDim2.new(1, 0, 0, 110)
	statsFrame.Position = UDim2.new(0, 0, 0, 65)
	statsFrame.BackgroundTransparency = 1
	statsFrame.ZIndex = 3
	statsFrame.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = statsFrame

	-- Row helper
	local function createStatRow(name: string, text: string, order: number): TextLabel
		local label = Instance.new("TextLabel")
		label.Name = name
		label.Size = UDim2.new(1, 0, 0, 28)
		label.BackgroundTransparency = 1
		label.Text = text
		label.TextColor3 = WHITE
		label.Font = Enum.Font.Code
		label.TextSize = 20
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.LayoutOrder = order
		label.ZIndex = 3
		label.Parent = statsFrame
		return label
	end

	self._wavesLabel = createStatRow("Waves", "Wellen ueberlebt: 0", 1)
	self._killsLabel = createStatRow("Kills", "Kills: 0", 2)
	self._earningsLabel = createStatRow("Earnings", "Verdient: $0 + 0 Stars", 3)
end

--[[
	_createHighscoreSection: Highscore comparison with "NEUER REKORD!" or distance.
]]
function GameOverController:_createHighscoreSection()
	local panel = self._centerPanel
	if not panel then return end

	local section = Instance.new("Frame")
	section.Name = "HighscoreSection"
	section.Size = UDim2.new(1, 0, 0, 70)
	section.Position = UDim2.new(0, 0, 0, 190)
	section.BackgroundTransparency = 1
	section.ZIndex = 3
	section.Parent = panel

	-- Main highscore label (text changes based on whether new record)
	local label = Instance.new("TextLabel")
	label.Name = "HighscoreLabel"
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = ""
	label.TextColor3 = WHITE
	label.Font = Enum.Font.GothamBold
	label.TextSize = 22
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextWrapped = true
	label.ZIndex = 3
	label.Parent = section

	self._highscoreSection = section
	self._highscoreLabel = label
end

--[[
	_createDivider: Thin neon cyan horizontal line.
]]
function GameOverController:_createDivider()
	local panel = self._centerPanel
	if not panel then return end

	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.Size = UDim2.new(1, 0, 0, 2)
	divider.Position = UDim2.new(0, 0, 0, 275)
	divider.BackgroundColor3 = NEON_CYAN
	divider.BorderSizePixel = 0
	divider.ZIndex = 3
	divider.Parent = panel
end

--[[
	_createReassuranceText: "Alle Waffen & Waehrungen behalten!" in green.
]]
function GameOverController:_createReassuranceText()
	local panel = self._centerPanel
	if not panel then return end

	local label = Instance.new("TextLabel")
	label.Name = "Reassurance"
	label.Size = UDim2.new(1, 0, 0, 30)
	label.Position = UDim2.new(0, 0, 0, 290)
	label.BackgroundTransparency = 1
	label.Text = "Alle Waffen & Waehrungen behalten!"
	label.TextColor3 = NEON_GREEN
	label.Font = Enum.Font.Code
	label.TextSize = 16
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.ZIndex = 3
	label.Parent = panel

	self._reassuranceLabel = label
end

--[[
	_createButtons: "NOCHMAL" and "ZURUECK ZUR LOBBY" buttons side by side.
	Both have minimum 44px height for mobile, hover glow effect.
]]
function GameOverController:_createButtons()
	local panel = self._centerPanel
	if not panel then return end

	local buttonFrame = Instance.new("Frame")
	buttonFrame.Name = "Buttons"
	buttonFrame.Size = UDim2.new(1, 0, 0, 60)
	buttonFrame.Position = UDim2.new(0, 0, 0, 340)
	buttonFrame.BackgroundTransparency = 1
	buttonFrame.ZIndex = 3
	buttonFrame.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 20)
	layout.Parent = buttonFrame

	-- Helper: create a button with glow hover effect
	local function createButton(name: string, text: string, bgColor: Color3, order: number): TextButton
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Size = UDim2.new(0, 200, 0, 50)
		btn.BackgroundColor3 = bgColor
		btn.Text = text
		btn.TextColor3 = WHITE
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 20
		btn.LayoutOrder = order
		btn.ZIndex = 4
		btn.Parent = buttonFrame

		-- Mobile touch target minimum
		local sizeConstraint = Instance.new("UISizeConstraint")
		sizeConstraint.MinSize = Vector2.new(140, 44)
		sizeConstraint.Parent = btn

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = btn

		local stroke = Instance.new("UIStroke")
		stroke.Name = "ButtonStroke"
		stroke.Color = bgColor
		stroke.Thickness = 0
		stroke.Parent = btn

		-- Hover glow effect
		btn.MouseEnter:Connect(function()
			TweenService:Create(stroke, TweenInfo.new(0.2), {
				Thickness = 3,
			}):Play()
			TweenService:Create(btn, TweenInfo.new(0.2), {
				BackgroundTransparency = 0.15,
			}):Play()
		end)

		btn.MouseLeave:Connect(function()
			TweenService:Create(stroke, TweenInfo.new(0.2), {
				Thickness = 0,
			}):Play()
			TweenService:Create(btn, TweenInfo.new(0.2), {
				BackgroundTransparency = 0,
			}):Play()
		end)

		return btn
	end

	-- Nochmal (Restart) button -- cyan
	local nochmalBtn = createButton("NochmalBtn", "NOCHMAL", NEON_CYAN, 1)
	nochmalBtn.MouseButton1Click:Connect(function()
		self:_onNochmalClicked()
	end)
	self._nochmalBtn = nochmalBtn

	-- Zurueck zur Lobby button -- magenta
	local lobbyBtn = createButton("LobbyBtn", "ZURUECK ZUR LOBBY", NEON_MAGENTA, 2)
	lobbyBtn.MouseButton1Click:Connect(function()
		self:_onLobbyClicked()
	end)
	self._lobbyBtn = lobbyBtn
end

----------------------------------------------------------------------
-- Game Over Data Handler
----------------------------------------------------------------------

--[[
	_onGameOverData: Populate stats from server data and show overlay.
	Data format: { stats: { wavesReached, totalKills, bossesDefeated, roundScore },
	               isNewHighscore: boolean, highscore: number }
]]
function GameOverController:_onGameOverData(data: any)
	if not data then return end

	local stats = data.stats or {}
	local wavesReached = stats.wavesReached or 0
	local totalKills = stats.totalKills or 0
	local roundScore = stats.roundScore or 0
	local isNewHighscore = data.isNewHighscore or false
	local personalBest = data.highscore or 0

	-- Populate stat labels
	if self._wavesLabel then
		self._wavesLabel.Text = "Wellen ueberlebt: " .. tostring(wavesReached)
	end

	if self._killsLabel then
		self._killsLabel.Text = "Kills: " .. tostring(totalKills)
	end

	-- Earnings: show dollars and stars earned this round
	-- Use roundScore as a summary since per-round earnings are included in stats
	if self._earningsLabel then
		local dollarsEarned = stats.dollarsEarned or 0
		local starsEarned = stats.starsEarned or 0
		self._earningsLabel.Text = "Verdient: $" .. tostring(dollarsEarned) .. " + " .. tostring(starsEarned) .. " Stars"
	end

	-- Highscore comparison
	if self._highscoreLabel then
		if isNewHighscore then
			self._highscoreLabel.Text = "NEUER REKORD!\nWelle " .. tostring(wavesReached) .. " erreicht!"
			self._highscoreLabel.TextColor3 = NEON_GOLD
			-- Add glow effect
			self._highscoreLabel.TextStrokeTransparency = 0.5
			self._highscoreLabel.TextStrokeColor3 = NEON_GOLD
		else
			local diff = personalBest - wavesReached
			if diff > 0 then
				self._highscoreLabel.Text = "Noch " .. tostring(diff) .. " Wellen bis zum Rekord\nDein Bester: Welle " .. tostring(personalBest)
			else
				self._highscoreLabel.Text = "Dein Bester: Welle " .. tostring(personalBest)
			end
			self._highscoreLabel.TextColor3 = WHITE
			self._highscoreLabel.TextStrokeTransparency = 1
		end
	end

	-- Re-enable buttons
	if self._nochmalBtn then
		self._nochmalBtn.Text = "NOCHMAL"
		self._nochmalBtn.Active = true
	end
	if self._lobbyBtn then
		self._lobbyBtn.Text = "ZURUECK ZUR LOBBY"
		self._lobbyBtn.Active = true
	end

	-- Show overlay with fade-in animation
	self:_showOverlay()
end

----------------------------------------------------------------------
-- Show / Hide
----------------------------------------------------------------------

--[[
	_showOverlay: Fade-in the Game Over overlay with TweenService (0.5s).
]]
function GameOverController:_showOverlay()
	local gui = self._screenGui
	if not gui then return end

	gui.Enabled = true

	-- Start transparent and fade in
	if self._overlay then
		self._overlay.BackgroundTransparency = 1
		TweenService:Create(self._overlay, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 0.3,
		}):Play()
	end

	if self._centerPanel then
		self._centerPanel.BackgroundTransparency = 1
		TweenService:Create(self._centerPanel, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 0,
		}):Play()
	end
end

--[[
	_hideOverlay: Fade-out the Game Over overlay.
]]
function GameOverController:_hideOverlay()
	local gui = self._screenGui
	if not gui then return end

	if self._overlay then
		TweenService:Create(self._overlay, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			BackgroundTransparency = 1,
		}):Play()
	end

	if self._centerPanel then
		TweenService:Create(self._centerPanel, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			BackgroundTransparency = 1,
		}):Play()
	end

	task.delay(0.35, function()
		if gui then
			gui.Enabled = false
		end
	end)
end

----------------------------------------------------------------------
-- Button Handlers
----------------------------------------------------------------------

--[[
	_onNochmalClicked: Fire RequestRestart remote and hide overlay.
	Server handles actual restart via WaveService:RestartGame().
]]
function GameOverController:_onNochmalClicked()
	-- Prevent double-click
	if self._nochmalBtn then
		self._nochmalBtn.Active = false
		self._nochmalBtn.Text = "NEUSTART..."
	end

	-- Fire restart remote
	local restartRemote = Net:RemoteEvent("RequestRestart")
	restartRemote:FireServer()

	-- Hide overlay
	self:_hideOverlay()
end

--[[
	_onLobbyClicked: Fire RequestReturnToLobby remote and show teleport text.
	Server handles teleport via TeleportService back to lobby place.
]]
function GameOverController:_onLobbyClicked()
	-- Prevent double-click
	if self._lobbyBtn then
		self._lobbyBtn.Active = false
		self._lobbyBtn.Text = "TELEPORTING..."
	end

	-- Fire return to lobby remote
	local lobbyRemote = Net:RemoteEvent("RequestReturnToLobby")
	lobbyRemote:FireServer()
end

return GameOverController
