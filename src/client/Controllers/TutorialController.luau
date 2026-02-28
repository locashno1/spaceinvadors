--!strict
--[[
	TutorialController.luau
	Client-side tutorial UI for Galactic Defenders.

	Displays NPC dialogue with typewriter text animation, tutorial HUD overlay
	with current objective, and tutorial lobby button. Connects to server
	TutorialService via remotes for dialogue, state, and completion events.

	Features:
	- NPC dialogue box at bottom-center with typewriter text effect
	- Speaker name "Kommandant" in gold, message in white
	- Click/touch to skip typewriter and show full text instantly
	- Tutorial HUD overlay showing "TUTORIAL" banner and current objective
	- ProximityPrompt on Kommandant NPC fires RequestTutorial remote
	- Completion celebration message ("Tutorial abgeschlossen!")

	Mobile considerations:
	- Dialogue box responsive width
	- Touch-to-skip typewriter
	- All buttons min 44px

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: PLYR-01 (tutorial)
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Packages.Net)

local TutorialController = {}

local LocalPlayer = Players.LocalPlayer

----------------------------------------------------------------------
-- UI Colors
----------------------------------------------------------------------

local PANEL_BG = Color3.fromRGB(12, 10, 20)
local BORDER_CYAN = Color3.fromRGB(0, 220, 255)
local SPEAKER_GOLD = Color3.fromRGB(255, 200, 50)
local TEXT_WHITE = Color3.fromRGB(255, 255, 255)
local OVERLAY_CYAN = Color3.fromRGB(0, 220, 255)

----------------------------------------------------------------------
-- UI References
----------------------------------------------------------------------

TutorialController._tutorialGui = nil :: ScreenGui?
TutorialController._dialogueFrame = nil :: Frame?
TutorialController._dialogueSpeaker = nil :: TextLabel?
TutorialController._dialogueText = nil :: TextLabel?
TutorialController._dialoguePortrait = nil :: Frame?
TutorialController._overlayFrame = nil :: Frame?
TutorialController._overlayLabel = nil :: TextLabel?
TutorialController._objectiveLabel = nil :: TextLabel?
TutorialController._completionLabel = nil :: TextLabel?

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------

TutorialController._isActive = false :: boolean
TutorialController._isTypewriting = false :: boolean
TutorialController._typewriteCancel = false :: boolean
TutorialController._fullText = "" :: string
TutorialController._dialogueDismissThread = nil :: thread?
TutorialController._proximityConnection = nil :: any

----------------------------------------------------------------------
-- Typewriter Effect
----------------------------------------------------------------------

--[[
	_typewrite: Animate text appearing character-by-character.
	Can be interrupted by setting _typewriteCancel to true.

	@param label TextLabel -- target label
	@param fullText string -- full text to reveal
	@param charsPerSecond number -- reveal speed (default 30)
]]
local function _typewrite(self: any, label: TextLabel, fullText: string, charsPerSecond: number?)
	local speed = charsPerSecond or 30
	self._isTypewriting = true
	self._typewriteCancel = false
	self._fullText = fullText
	label.Text = ""

	for i = 1, #fullText do
		if self._typewriteCancel then
			label.Text = fullText
			break
		end
		label.Text = string.sub(fullText, 1, i)
		task.wait(1 / speed)
	end

	self._isTypewriting = false
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Build all tutorial UI components synchronously.
]]
function TutorialController:OnInit()
	self._isActive = false
	self._isTypewriting = false
	self._typewriteCancel = false
	self._fullText = ""

	self:_createTutorialGui()
	self:_createDialogueBox()
	self:_createOverlay()
	self:_createCompletionDisplay()
end

--[[
	OnStart: Connect remotes and ProximityPrompt.
]]
function TutorialController:OnStart()
	self:_connectRemotes()
	self:_connectProximityPrompt()
end

----------------------------------------------------------------------
-- UI Creation
----------------------------------------------------------------------

--[[
	_createTutorialGui: Main ScreenGui for tutorial UI.
	DisplayOrder 70 (above HUD at 15, above shop at 60/65).
]]
function TutorialController:_createTutorialGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "TutorialGui"
	gui.DisplayOrder = 70
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 10)

	self._tutorialGui = gui
end

--[[
	_createDialogueBox: Bottom-center NPC dialogue panel.
	550x120 on desktop, responsive on mobile.
	Dark semi-transparent background with neon cyan border.
	Speaker portrait area (left) + text area (right).
]]
function TutorialController:_createDialogueBox()
	local gui = self._tutorialGui
	if not gui then
		return
	end

	-- Main dialogue frame at bottom-center
	local dialogueFrame = Instance.new("Frame")
	dialogueFrame.Name = "DialogueBox"
	dialogueFrame.AnchorPoint = Vector2.new(0.5, 1)
	dialogueFrame.Position = UDim2.new(0.5, 0, 0.92, 0)
	dialogueFrame.Size = UDim2.new(0, 550, 0, 120)
	dialogueFrame.BackgroundColor3 = PANEL_BG
	dialogueFrame.BackgroundTransparency = 0.15
	dialogueFrame.BorderSizePixel = 0
	dialogueFrame.Visible = false
	dialogueFrame.Parent = gui

	-- Size constraint for mobile responsiveness
	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(280, 80)
	sizeConstraint.MaxSize = Vector2.new(600, 140)
	sizeConstraint.Parent = dialogueFrame

	-- Rounded corners
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = dialogueFrame

	-- Cyan border (2px)
	local stroke = Instance.new("UIStroke")
	stroke.Color = BORDER_CYAN
	stroke.Thickness = 2
	stroke.Parent = dialogueFrame

	-- Speaker portrait area (left, 80x80, placeholder colored frame)
	local portrait = Instance.new("Frame")
	portrait.Name = "Portrait"
	portrait.Size = UDim2.new(0, 80, 0, 80)
	portrait.Position = UDim2.new(0, 10, 0.5, 0)
	portrait.AnchorPoint = Vector2.new(0, 0.5)
	portrait.BackgroundColor3 = Color3.fromRGB(30, 50, 80)
	portrait.BorderSizePixel = 0
	portrait.Parent = dialogueFrame

	local portraitCorner = Instance.new("UICorner")
	portraitCorner.CornerRadius = UDim.new(0, 6)
	portraitCorner.Parent = portrait

	local portraitStroke = Instance.new("UIStroke")
	portraitStroke.Color = SPEAKER_GOLD
	portraitStroke.Thickness = 2
	portraitStroke.Parent = portrait

	-- Portrait icon (simple silhouette text)
	local portraitIcon = Instance.new("TextLabel")
	portraitIcon.Name = "Icon"
	portraitIcon.Size = UDim2.new(1, 0, 1, 0)
	portraitIcon.BackgroundTransparency = 1
	portraitIcon.Text = "K"
	portraitIcon.TextColor3 = SPEAKER_GOLD
	portraitIcon.Font = Enum.Font.Code
	portraitIcon.TextScaled = true
	portraitIcon.Parent = portrait

	-- Speaker name label
	local speakerLabel = Instance.new("TextLabel")
	speakerLabel.Name = "SpeakerName"
	speakerLabel.Size = UDim2.new(0, 350, 0, 22)
	speakerLabel.Position = UDim2.new(0, 100, 0, 8)
	speakerLabel.BackgroundTransparency = 1
	speakerLabel.Text = "Kommandant"
	speakerLabel.TextColor3 = SPEAKER_GOLD
	speakerLabel.Font = Enum.Font.Code
	speakerLabel.TextSize = 16
	speakerLabel.TextXAlignment = Enum.TextXAlignment.Left
	speakerLabel.Parent = dialogueFrame

	-- Message text (wrapping, typewriter effect)
	local messageLabel = Instance.new("TextLabel")
	messageLabel.Name = "MessageText"
	messageLabel.Size = UDim2.new(1, -110, 1, -38)
	messageLabel.Position = UDim2.new(0, 100, 0, 32)
	messageLabel.BackgroundTransparency = 1
	messageLabel.Text = ""
	messageLabel.TextColor3 = TEXT_WHITE
	messageLabel.Font = Enum.Font.GothamMedium
	messageLabel.TextSize = 15
	messageLabel.TextXAlignment = Enum.TextXAlignment.Left
	messageLabel.TextYAlignment = Enum.TextYAlignment.Top
	messageLabel.TextWrapped = true
	messageLabel.Parent = dialogueFrame

	-- Click/touch to skip typewriter (invisible button over dialogue)
	local skipButton = Instance.new("TextButton")
	skipButton.Name = "SkipButton"
	skipButton.Size = UDim2.new(1, 0, 1, 0)
	skipButton.BackgroundTransparency = 1
	skipButton.Text = ""
	skipButton.ZIndex = 5
	skipButton.Parent = dialogueFrame

	skipButton.MouseButton1Click:Connect(function()
		if self._isTypewriting then
			-- Skip typewriter: show full text immediately
			self._typewriteCancel = true
			if self._dialogueText then
				self._dialogueText.Text = self._fullText
			end
		end
	end)

	self._dialogueFrame = dialogueFrame
	self._dialogueSpeaker = speakerLabel
	self._dialogueText = messageLabel
	self._dialoguePortrait = portrait
end

--[[
	_createOverlay: Top-center tutorial HUD overlay.
	Shows "TUTORIAL" banner and current objective text.
]]
function TutorialController:_createOverlay()
	local gui = self._tutorialGui
	if not gui then
		return
	end

	-- Overlay frame at top-center
	local overlayFrame = Instance.new("Frame")
	overlayFrame.Name = "TutorialOverlay"
	overlayFrame.AnchorPoint = Vector2.new(0.5, 0)
	overlayFrame.Position = UDim2.new(0.5, 0, 0.02, 0)
	overlayFrame.Size = UDim2.new(0, 300, 0, 50)
	overlayFrame.BackgroundColor3 = PANEL_BG
	overlayFrame.BackgroundTransparency = 0.5
	overlayFrame.BorderSizePixel = 0
	overlayFrame.Visible = false
	overlayFrame.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = overlayFrame

	local stroke = Instance.new("UIStroke")
	stroke.Color = OVERLAY_CYAN
	stroke.Thickness = 1
	stroke.Transparency = 0.5
	stroke.Parent = overlayFrame

	-- "TUTORIAL" text at top
	local tutorialLabel = Instance.new("TextLabel")
	tutorialLabel.Name = "TutorialBanner"
	tutorialLabel.Size = UDim2.new(1, 0, 0.4, 0)
	tutorialLabel.Position = UDim2.new(0, 0, 0, 0)
	tutorialLabel.BackgroundTransparency = 1
	tutorialLabel.Text = "TUTORIAL"
	tutorialLabel.TextColor3 = OVERLAY_CYAN
	tutorialLabel.Font = Enum.Font.Code
	tutorialLabel.TextSize = 14
	tutorialLabel.Parent = overlayFrame

	-- Objective text below
	local objectiveLabel = Instance.new("TextLabel")
	objectiveLabel.Name = "ObjectiveText"
	objectiveLabel.Size = UDim2.new(0.9, 0, 0.5, 0)
	objectiveLabel.Position = UDim2.new(0.05, 0, 0.4, 0)
	objectiveLabel.BackgroundTransparency = 1
	objectiveLabel.Text = ""
	objectiveLabel.TextColor3 = TEXT_WHITE
	objectiveLabel.Font = Enum.Font.GothamMedium
	objectiveLabel.TextSize = 13
	objectiveLabel.TextWrapped = true
	objectiveLabel.Parent = overlayFrame

	self._overlayFrame = overlayFrame
	self._overlayLabel = tutorialLabel
	self._objectiveLabel = objectiveLabel
end

--[[
	_createCompletionDisplay: Centered completion celebration message.
	Hidden by default, shown briefly on tutorial completion.
]]
function TutorialController:_createCompletionDisplay()
	local gui = self._tutorialGui
	if not gui then
		return
	end

	local completionLabel = Instance.new("TextLabel")
	completionLabel.Name = "CompletionMessage"
	completionLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	completionLabel.Position = UDim2.new(0.5, 0, 0.4, 0)
	completionLabel.Size = UDim2.new(0, 400, 0, 60)
	completionLabel.BackgroundColor3 = PANEL_BG
	completionLabel.BackgroundTransparency = 0.2
	completionLabel.BorderSizePixel = 0
	completionLabel.Text = "Tutorial abgeschlossen!"
	completionLabel.TextColor3 = SPEAKER_GOLD
	completionLabel.Font = Enum.Font.Code
	completionLabel.TextSize = 24
	completionLabel.Visible = false
	completionLabel.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = completionLabel

	local stroke = Instance.new("UIStroke")
	stroke.Color = SPEAKER_GOLD
	stroke.Thickness = 2
	stroke.Parent = completionLabel

	self._completionLabel = completionLabel
end

----------------------------------------------------------------------
-- Remote Connections
----------------------------------------------------------------------

--[[
	_connectRemotes: Wire up tutorial server remotes.
]]
function TutorialController:_connectRemotes()
	-- 1. TutorialDialogue -- NPC dialogue messages
	local dialogueRemote = Net:RemoteEvent("TutorialDialogue")
	dialogueRemote.OnClientEvent:Connect(function(data: any)
		if typeof(data) ~= "table" then
			return
		end

		local speakerName = data.speakerName or "Kommandant"
		local message = data.message or ""
		local duration = data.duration or 5

		self:_showDialogue(speakerName, message, duration)
	end)

	-- 2. TutorialState -- state/objective updates
	local stateRemote = Net:RemoteEvent("TutorialState")
	stateRemote.OnClientEvent:Connect(function(data: any)
		if typeof(data) ~= "table" then
			return
		end

		local phase = data.phase or ""
		local message = data.message or ""

		self._isActive = phase ~= "COMPLETE" and phase ~= "IDLE"

		-- Show/hide overlay
		if self._overlayFrame then
			self._overlayFrame.Visible = self._isActive
		end

		-- Update objective text
		if self._objectiveLabel then
			self._objectiveLabel.Text = message
		end
	end)

	-- 3. TutorialComplete -- tutorial finished
	local completeRemote = Net:RemoteEvent("TutorialComplete")
	completeRemote.OnClientEvent:Connect(function()
		self._isActive = false
		self:_showCompletion()
	end)

	-- 4. TutorialEnemySpawned -- tutorial-specific enemy rendering
	local enemySpawnRemote = Net:RemoteEvent("TutorialEnemySpawned")
	enemySpawnRemote.OnClientEvent:Connect(function(data: any)
		if typeof(data) ~= "table" then
			return
		end
		-- Tutorial enemies can reuse EnemyController's visual system
		-- For now, the data is sent to client for potential visual rendering
		-- EnemyController already handles EnemySpawned; tutorial enemies
		-- are rendered separately via this remote for isolation
	end)
end

----------------------------------------------------------------------
-- ProximityPrompt Connection
----------------------------------------------------------------------

--[[
	_connectProximityPrompt: Find Kommandant NPC in workspace and connect
	ProximityPrompt to fire RequestTutorial remote.
]]
function TutorialController:_connectProximityPrompt()
	task.spawn(function()
		-- Wait for lobby zone to load
		local map = workspace:WaitForChild("Map", 15)
		if not map then
			return
		end

		local lobbyZone = map:WaitForChild("LobbyZone", 10)
		if not lobbyZone then
			return
		end

		local kommandantFolder = lobbyZone:WaitForChild("KommandantNPC", 10)
		if not kommandantFolder then
			return
		end

		local body = kommandantFolder:WaitForChild("KommandantBody", 5)
		if not body then
			return
		end

		local prompt = body:WaitForChild("TutorialPrompt", 5)
		if not prompt or not prompt:IsA("ProximityPrompt") then
			return
		end

		self._proximityConnection = prompt.Triggered:Connect(function(_triggeringPlayer: Player)
			-- Only fire if not already in tutorial
			if self._isActive then
				return
			end

			local requestRemote = Net:RemoteEvent("RequestTutorial")
			requestRemote:FireServer()
		end)
	end)
end

----------------------------------------------------------------------
-- Dialogue Display
----------------------------------------------------------------------

--[[
	_showDialogue: Display NPC dialogue with typewriter animation.
	Auto-dismisses after duration seconds.

	@param speakerName string
	@param message string
	@param duration number
]]
function TutorialController:_showDialogue(speakerName: string, message: string, duration: number)
	local frame = self._dialogueFrame
	local speakerLabel = self._dialogueSpeaker
	local textLabel = self._dialogueText

	if not frame or not speakerLabel or not textLabel then
		return
	end

	-- Cancel any pending dismiss
	if self._dialogueDismissThread then
		task.cancel(self._dialogueDismissThread)
		self._dialogueDismissThread = nil
	end

	-- Update speaker name
	speakerLabel.Text = speakerName

	-- Show dialogue box
	frame.Visible = true

	-- Typewriter effect in task.spawn so it can be interrupted
	task.spawn(function()
		_typewrite(self, textLabel, message, 30)
	end)

	-- Auto-dismiss after duration
	self._dialogueDismissThread = task.delay(duration, function()
		self:_hideDialogue()
	end)
end

--[[
	_hideDialogue: Hide the dialogue box with a brief fade.
]]
function TutorialController:_hideDialogue()
	local frame = self._dialogueFrame
	if not frame then
		return
	end

	-- Quick fade out
	local tween = TweenService:Create(frame, TweenInfo.new(0.3), {
		BackgroundTransparency = 1,
	})
	tween:Play()
	tween.Completed:Connect(function()
		frame.Visible = false
		frame.BackgroundTransparency = 0.15 -- Reset for next dialogue
	end)
end

----------------------------------------------------------------------
-- Completion Display
----------------------------------------------------------------------

--[[
	_showCompletion: Show completion celebration message.
	Hides all tutorial UI, shows "Tutorial abgeschlossen!" briefly
	with a flash effect.
]]
function TutorialController:_showCompletion()
	-- Hide dialogue and overlay
	if self._dialogueFrame then
		self._dialogueFrame.Visible = false
	end
	if self._overlayFrame then
		self._overlayFrame.Visible = false
	end

	-- Show completion message
	local label = self._completionLabel
	if not label then
		return
	end

	label.Visible = true
	label.TextTransparency = 1
	label.BackgroundTransparency = 1

	-- Fade in
	local fadeIn = TweenService:Create(label, TweenInfo.new(0.5), {
		TextTransparency = 0,
		BackgroundTransparency = 0.2,
	})
	fadeIn:Play()

	-- Flash effect: briefly brighten the gold text
	task.delay(0.5, function()
		local stroke = label:FindFirstChildOfClass("UIStroke")
		if stroke then
			local flash = TweenService:Create(stroke, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 1, true), {
				Thickness = 5,
			})
			flash:Play()
		end
	end)

	-- Fade out after 3 seconds
	task.delay(3, function()
		local fadeOut = TweenService:Create(label, TweenInfo.new(1), {
			TextTransparency = 1,
			BackgroundTransparency = 1,
		})
		fadeOut:Play()
		fadeOut.Completed:Connect(function()
			label.Visible = false
		end)
	end)
end

return TutorialController
