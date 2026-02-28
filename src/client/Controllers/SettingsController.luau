--!strict
--[[
	SettingsController.luau
	Settings menu UI for Galactic Defenders.

	Provides 5 sliders for player customization:
	1. Grafik-Qualitaet (Graphics Quality): 1-10
	2. Lautstaerke (Master Volume): 0-100
	3. Musik (Music Volume): 0-100
	4. Effekte (SFX Volume): 0-100
	5. Maus-Empfindlichkeit (Control Sensitivity): 1-10

	All settings apply immediately on client and persist via UpdateSettings
	remote to server. Settings load from saved data on join.

	Toggle: ESC key or dedicated settings button.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: PLYR-04 (settings)
]]

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Packages.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local SettingsController = {}

local LocalPlayer = Players.LocalPlayer

----------------------------------------------------------------------
-- UI element references
----------------------------------------------------------------------

SettingsController._screenGui = nil :: ScreenGui?
SettingsController._panel = nil :: Frame?
SettingsController._sliders = {} :: { [string]: { frame: Frame, handle: TextButton, valueLabel: TextLabel, currentValue: number } }
SettingsController._isVisible = false :: boolean

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------

local DISPLAY_ORDER = 90 -- Above HUD (15), below Game Over (100)
local PANEL_WIDTH = 500
local PANEL_HEIGHT = 560
local NEON_CYAN = Color3.fromRGB(0, 220, 255)
local PANEL_BG = Color3.fromRGB(20, 18, 30)
local SLIDER_BG = Color3.fromRGB(40, 35, 55)
local SLIDER_FILL = Color3.fromRGB(0, 180, 220)
local WHITE = Color3.fromRGB(255, 255, 255)
local HANDLE_COLOR = Color3.fromRGB(0, 220, 255)

-- Slider definitions: { key, label, min, max, default, step, applyFn }
local SETTINGS_CFG = GameConfig.SETTINGS

----------------------------------------------------------------------
-- Settings Definitions
----------------------------------------------------------------------

type SliderDef = {
	key: string,
	label: string,
	min: number,
	max: number,
	default: number,
	step: number,
}

local SLIDER_DEFS: { SliderDef } = {
	{ key = "graphicsQuality", label = "Grafik-Qualitaet", min = SETTINGS_CFG.GRAPHICS_MIN, max = SETTINGS_CFG.GRAPHICS_MAX, default = SETTINGS_CFG.GRAPHICS_DEFAULT, step = 1 },
	{ key = "audioVolume", label = "Lautstaerke", min = SETTINGS_CFG.AUDIO_MIN, max = SETTINGS_CFG.AUDIO_MAX, default = SETTINGS_CFG.AUDIO_DEFAULT, step = 1 },
	{ key = "musicVolume", label = "Musik", min = SETTINGS_CFG.MUSIC_MIN, max = SETTINGS_CFG.MUSIC_MAX, default = SETTINGS_CFG.MUSIC_DEFAULT, step = 1 },
	{ key = "sfxVolume", label = "Effekte", min = SETTINGS_CFG.SFX_MIN, max = SETTINGS_CFG.SFX_MAX, default = SETTINGS_CFG.SFX_DEFAULT, step = 1 },
	{ key = "controlSensitivity", label = "Maus-Empfindlichkeit", min = SETTINGS_CFG.SENSITIVITY_MIN, max = SETTINGS_CFG.SENSITIVITY_MAX, default = SETTINGS_CFG.SENSITIVITY_DEFAULT, step = 1 },
}

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Build settings menu UI (hidden by default).
	Runs synchronously during bootstrap.
]]
function SettingsController:OnInit()
	self._sliders = {}
	self._isVisible = false

	self:_createScreenGui()
	self:_createPanel()
	self:_createTitle()
	self:_createCloseButton()
	self:_createSliders()
end

--[[
	OnStart: Load saved settings, connect toggle input.
	Runs asynchronously after all controllers initialized.
]]
function SettingsController:OnStart()
	-- Apply defaults immediately on startup
	for _, def in SLIDER_DEFS do
		self:_applySetting(def.key, def.default)
	end

	-- Listen for PlayerDataLoaded to apply saved settings
	local dataLoadedRemote = Net:RemoteEvent("PlayerDataLoaded")
	dataLoadedRemote.OnClientEvent:Connect(function(data: any)
		self:_onPlayerDataLoaded(data)
	end)

	-- Toggle on ESC key
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then return end

		if input.KeyCode == Enum.KeyCode.Escape then
			self:Toggle()
		end
	end)
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

--[[
	Toggle: Show or hide the settings panel.
]]
function SettingsController:Toggle()
	if self._isVisible then
		self:Close()
	else
		self:Open()
	end
end

--[[
	Open: Show the settings panel with a fade-in.
]]
function SettingsController:Open()
	if self._isVisible then return end
	self._isVisible = true

	local gui = self._screenGui
	if not gui then return end

	gui.Enabled = true

	if self._panel then
		self._panel.BackgroundTransparency = 1
		TweenService:Create(self._panel, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 0,
		}):Play()
	end
end

--[[
	Close: Hide the settings panel with a fade-out.
]]
function SettingsController:Close()
	if not self._isVisible then return end
	self._isVisible = false

	if self._panel then
		TweenService:Create(self._panel, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			BackgroundTransparency = 1,
		}):Play()
	end

	task.delay(0.25, function()
		if self._screenGui and not self._isVisible then
			self._screenGui.Enabled = false
		end
	end)
end

----------------------------------------------------------------------
-- UI Creation Methods
----------------------------------------------------------------------

--[[
	_createScreenGui: Create ScreenGui for settings menu.
]]
function SettingsController:_createScreenGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "SettingsGui"
	gui.DisplayOrder = DISPLAY_ORDER
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Enabled = false -- Hidden by default
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 10)

	self._screenGui = gui
end

--[[
	_createPanel: Center panel with dark background and neon cyan border.
]]
function SettingsController:_createPanel()
	local gui = self._screenGui
	if not gui then return end

	local panel = Instance.new("Frame")
	panel.Name = "SettingsPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	panel.Size = UDim2.new(0, PANEL_WIDTH, 0, PANEL_HEIGHT)
	panel.BackgroundColor3 = PANEL_BG
	panel.BorderSizePixel = 0
	panel.ZIndex = 2
	panel.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Color = NEON_CYAN
	stroke.Thickness = 3
	stroke.Parent = panel

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = panel

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 20)
	padding.PaddingBottom = UDim.new(0, 20)
	padding.PaddingLeft = UDim.new(0, 30)
	padding.PaddingRight = UDim.new(0, 30)
	padding.Parent = panel

	-- Size constraint for mobile
	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MaxSize = Vector2.new(PANEL_WIDTH, PANEL_HEIGHT)
	sizeConstraint.MinSize = Vector2.new(320, 440)
	sizeConstraint.Parent = panel

	self._panel = panel
end

--[[
	_createTitle: "EINSTELLUNGEN" title in retro style.
]]
function SettingsController:_createTitle()
	local panel = self._panel
	if not panel then return end

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0, 40)
	title.Position = UDim2.new(0, 0, 0, 0)
	title.BackgroundTransparency = 1
	title.Text = "EINSTELLUNGEN"
	title.TextColor3 = NEON_CYAN
	title.Font = Enum.Font.GothamBold
	title.TextSize = 28
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.ZIndex = 3
	title.Parent = panel
end

--[[
	_createCloseButton: X button in top-right corner.
]]
function SettingsController:_createCloseButton()
	local panel = self._panel
	if not panel then return end

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseBtn"
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, 0, 0, -10)
	closeBtn.Size = UDim2.new(0, 44, 0, 44) -- Mobile touch target
	closeBtn.BackgroundTransparency = 1
	closeBtn.Text = "X"
	closeBtn.TextColor3 = WHITE
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 24
	closeBtn.ZIndex = 4
	closeBtn.Parent = panel

	-- Mobile touch target constraint
	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(44, 44)
	sizeConstraint.Parent = closeBtn

	-- Hover effect
	closeBtn.MouseEnter:Connect(function()
		closeBtn.TextColor3 = Color3.fromRGB(255, 50, 50)
	end)
	closeBtn.MouseLeave:Connect(function()
		closeBtn.TextColor3 = WHITE
	end)

	closeBtn.MouseButton1Click:Connect(function()
		self:Close()
	end)
end

--[[
	_createSliders: Create all 5 slider rows.
]]
function SettingsController:_createSliders()
	local panel = self._panel
	if not panel then return end

	local sliderContainer = Instance.new("Frame")
	sliderContainer.Name = "Sliders"
	sliderContainer.Size = UDim2.new(1, 0, 0, 420)
	sliderContainer.Position = UDim2.new(0, 0, 0, 55)
	sliderContainer.BackgroundTransparency = 1
	sliderContainer.ZIndex = 3
	sliderContainer.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 12)
	layout.Parent = sliderContainer

	for idx, def in SLIDER_DEFS do
		self:_createSliderRow(sliderContainer, def, idx)
	end
end

--[[
	_createSliderRow: Create a single slider row with label, slider bar, and value display.
	Supports drag interaction for desktop and mobile.

	@param parent Frame -- Container to parent the slider row into
	@param def SliderDef -- Slider definition table
	@param order number -- Layout order
]]
function SettingsController:_createSliderRow(parent: Frame, def: SliderDef, order: number)
	local row = Instance.new("Frame")
	row.Name = "Slider_" .. def.key
	row.Size = UDim2.new(1, 0, 0, 70)
	row.BackgroundTransparency = 1
	row.LayoutOrder = order
	row.ZIndex = 3
	row.Parent = parent

	-- Label
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.new(0.65, 0, 0, 22)
	label.Position = UDim2.new(0, 0, 0, 0)
	label.BackgroundTransparency = 1
	label.Text = def.label
	label.TextColor3 = WHITE
	label.Font = Enum.Font.Code
	label.TextSize = 16
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.ZIndex = 3
	label.Parent = row

	-- Value display
	local valueLabel = Instance.new("TextLabel")
	valueLabel.Name = "Value"
	valueLabel.Size = UDim2.new(0.3, 0, 0, 22)
	valueLabel.Position = UDim2.new(0.7, 0, 0, 0)
	valueLabel.BackgroundTransparency = 1
	valueLabel.Text = tostring(def.default)
	valueLabel.TextColor3 = NEON_CYAN
	valueLabel.Font = Enum.Font.Code
	valueLabel.TextSize = 16
	valueLabel.TextXAlignment = Enum.TextXAlignment.Right
	valueLabel.ZIndex = 3
	valueLabel.Parent = row

	-- Slider track (background bar)
	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Size = UDim2.new(1, 0, 0, 8)
	track.Position = UDim2.new(0, 0, 0, 38)
	track.BackgroundColor3 = SLIDER_BG
	track.BorderSizePixel = 0
	track.ZIndex = 3
	track.Parent = row

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0, 4)
	trackCorner.Parent = track

	-- Slider fill (colored portion indicating current value)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.new((def.default - def.min) / (def.max - def.min), 0, 1, 0)
	fill.BackgroundColor3 = SLIDER_FILL
	fill.BorderSizePixel = 0
	fill.ZIndex = 4
	fill.Parent = track

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 4)
	fillCorner.Parent = fill

	-- Draggable handle
	local handle = Instance.new("TextButton")
	handle.Name = "Handle"
	handle.AnchorPoint = Vector2.new(0.5, 0.5)
	handle.Position = UDim2.new((def.default - def.min) / (def.max - def.min), 0, 0.5, 0)
	handle.Size = UDim2.new(0, 20, 0, 44) -- 44px height for mobile touch target
	handle.BackgroundColor3 = HANDLE_COLOR
	handle.Text = ""
	handle.ZIndex = 5
	handle.Parent = track

	local handleCorner = Instance.new("UICorner")
	handleCorner.CornerRadius = UDim.new(0, 4)
	handleCorner.Parent = handle

	-- Mobile touch constraint
	local handleSize = Instance.new("UISizeConstraint")
	handleSize.MinSize = Vector2.new(20, 44)
	handleSize.Parent = handle

	-- Store slider reference
	self._sliders[def.key] = {
		frame = track,
		handle = handle,
		valueLabel = valueLabel,
		currentValue = def.default,
	}

	-- Drag interaction
	local isDragging = false

	local function updateFromPosition(absX: number)
		local trackAbsPos = track.AbsolutePosition.X
		local trackAbsSize = track.AbsoluteSize.X

		if trackAbsSize <= 0 then return end

		local ratio = math.clamp((absX - trackAbsPos) / trackAbsSize, 0, 1)

		-- Snap to step
		local range = def.max - def.min
		local rawValue = def.min + ratio * range
		local steppedValue = math.round(rawValue / def.step) * def.step
		steppedValue = math.clamp(steppedValue, def.min, def.max)

		-- Update ratio from stepped value
		local steppedRatio = (steppedValue - def.min) / range

		-- Update visuals
		handle.Position = UDim2.new(steppedRatio, 0, 0.5, 0)
		fill.Size = UDim2.new(steppedRatio, 0, 1, 0)
		valueLabel.Text = tostring(steppedValue)

		-- Apply setting if value changed
		local slider = self._sliders[def.key]
		if slider and slider.currentValue ~= steppedValue then
			slider.currentValue = steppedValue
			self:_applySetting(def.key, steppedValue)
			self:_persistSetting(def.key, steppedValue)
		end
	end

	handle.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			isDragging = true
		end
	end)

	-- Also allow clicking anywhere on the track
	track.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			isDragging = true
			updateFromPosition(input.Position.X)
		end
	end)

	-- Global input tracking for drag
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if isDragging then
			if input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch then
				updateFromPosition(input.Position.X)
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			isDragging = false
		end
	end)
end

----------------------------------------------------------------------
-- Setting Application
----------------------------------------------------------------------

--[[
	_applySetting: Apply a setting change immediately on the client.
	No server round-trip needed; persistence handled separately.

	@param key string -- Setting key
	@param value number -- New value
]]
function SettingsController:_applySetting(key: string, value: number)
	if key == "graphicsQuality" then
		-- Apply graphics quality via settings()
		pcall(function()
			settings().Rendering.QualityLevel = value
		end)

	elseif key == "audioVolume" then
		-- Master volume: find Master SoundGroup under SoundService
		local masterGroup = SoundService:FindFirstChild("Master") :: SoundGroup?
		if masterGroup then
			masterGroup.Volume = value / 100
		end

	elseif key == "musicVolume" then
		-- Music volume: find Music SoundGroup under Master
		local masterGroup = SoundService:FindFirstChild("Master")
		if masterGroup then
			local musicGroup = masterGroup:FindFirstChild("Music") :: SoundGroup?
			if musicGroup then
				musicGroup.Volume = value / 100
			end
		end

	elseif key == "sfxVolume" then
		-- SFX volume: find SFX SoundGroup under Master
		local masterGroup = SoundService:FindFirstChild("Master")
		if masterGroup then
			local sfxGroup = masterGroup:FindFirstChild("SFX") :: SoundGroup?
			if sfxGroup then
				sfxGroup.Volume = value / 100
			end
		end

	elseif key == "controlSensitivity" then
		-- Mouse sensitivity: range 0.2 to 2.0 (value 1-10, step 0.2)
		UserInputService.MouseDeltaSensitivity = value * 0.2
	end
end

--[[
	_persistSetting: Fire UpdateSettings remote to server for persistence.
	Fire-and-forget -- server validates and saves.

	@param key string -- Setting key
	@param value number -- New value
]]
function SettingsController:_persistSetting(key: string, value: number)
	local settingsRemote = Net:RemoteEvent("UpdateSettings")
	settingsRemote:FireServer(key, value)
end

----------------------------------------------------------------------
-- Data Loading
----------------------------------------------------------------------

--[[
	_onPlayerDataLoaded: Apply saved settings from player data.
	Called when server sends PlayerDataLoaded remote.

	@param data any -- Player data table
]]
function SettingsController:_onPlayerDataLoaded(data: any)
	if not data or not data.settings then return end

	local savedSettings = data.settings

	for _, def in SLIDER_DEFS do
		local savedValue = (savedSettings :: any)[def.key]
		if savedValue ~= nil and type(savedValue) == "number" then
			-- Clamp to valid range
			savedValue = math.clamp(savedValue, def.min, def.max)

			-- Apply to client
			self:_applySetting(def.key, savedValue)

			-- Update slider visual
			local slider = self._sliders[def.key]
			if slider then
				slider.currentValue = savedValue
				local ratio = (savedValue - def.min) / (def.max - def.min)
				slider.handle.Position = UDim2.new(ratio, 0, 0.5, 0)

				-- Update fill bar
				local fill = slider.frame:FindFirstChild("Fill") :: Frame?
				if fill then
					fill.Size = UDim2.new(ratio, 0, 1, 0)
				end

				slider.valueLabel.Text = tostring(savedValue)
			end
		end
	end
end

return SettingsController
