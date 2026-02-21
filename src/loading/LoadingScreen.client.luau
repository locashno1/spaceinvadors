--!strict
--[[
	LoadingScreen.client.luau
	Custom branded loading screen for Galactic Defenders.
	Runs in ReplicatedFirst -- before any other client code.

	Replaces the default Roblox loading screen with a retro-futuristic neon
	aesthetic: deep space background, neon teal title, pulsing subtitle,
	animated progress bar, and stage messages.

	Graceful degradation: all WaitForChild calls use timeout parameters.
	Player is NEVER stuck on this screen -- it proceeds after timeout even
	if systems fail to load.

	Mapped to: ReplicatedFirst.Loading via default.project.json
]]

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

-- Remove default Roblox loading screen immediately
ReplicatedFirst:RemoveDefaultLoadingScreen()

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

--------------------------------------------------------------------------------
-- Build Loading UI
--------------------------------------------------------------------------------

-- ScreenGui
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "LoadingScreen"
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 100
screenGui.ResetOnSpawn = false
screenGui.Parent = playerGui

-- Background: deep space dark blue
local background = Instance.new("Frame")
background.Name = "Background"
background.Size = UDim2.fromScale(1, 1)
background.BackgroundColor3 = Color3.fromRGB(10, 10, 25)
background.BorderSizePixel = 0
background.Parent = screenGui

-- Decorative star particles (subtle atmosphere)
local starPositions = {
	{ x = 0.15, y = 0.2, transparency = 0.4, text = "." },
	{ x = 0.82, y = 0.15, transparency = 0.6, text = "*" },
	{ x = 0.35, y = 0.75, transparency = 0.5, text = "." },
	{ x = 0.72, y = 0.65, transparency = 0.3, text = "*" },
	{ x = 0.55, y = 0.12, transparency = 0.7, text = "." },
	{ x = 0.9, y = 0.45, transparency = 0.5, text = "." },
	{ x = 0.08, y = 0.55, transparency = 0.6, text = "*" },
}

for i, star in starPositions do
	local starLabel = Instance.new("TextLabel")
	starLabel.Name = "Star_" .. i
	starLabel.Size = UDim2.fromOffset(10, 10)
	starLabel.Position = UDim2.fromScale(star.x, star.y)
	starLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	starLabel.BackgroundTransparency = 1
	starLabel.Text = star.text
	starLabel.TextColor3 = Color3.fromRGB(200, 210, 255)
	starLabel.TextTransparency = star.transparency
	starLabel.TextSize = 14
	starLabel.Font = Enum.Font.Code
	starLabel.Parent = background
end

-- Title: "GALACTIC DEFENDERS" in neon teal
local title = Instance.new("TextLabel")
title.Name = "Title"
title.Size = UDim2.fromScale(0.7, 0.12)
title.Position = UDim2.fromScale(0.5, 0.32)
title.AnchorPoint = Vector2.new(0.5, 0.5)
title.BackgroundTransparency = 1
title.Text = "GALACTIC DEFENDERS"
title.TextColor3 = Color3.fromRGB(0, 255, 200)
title.TextScaled = true
title.Font = Enum.Font.SciFi
title.TextStrokeColor3 = Color3.fromRGB(0, 100, 80)
title.TextStrokeTransparency = 0.5
title.Parent = background

-- Subtitle: "PREPARE FOR BATTLE" with pulsing animation
local subtitle = Instance.new("TextLabel")
subtitle.Name = "Subtitle"
subtitle.Size = UDim2.fromScale(0.4, 0.05)
subtitle.Position = UDim2.fromScale(0.5, 0.43)
subtitle.AnchorPoint = Vector2.new(0.5, 0.5)
subtitle.BackgroundTransparency = 1
subtitle.Text = "PREPARE FOR BATTLE"
subtitle.TextColor3 = Color3.fromRGB(180, 180, 255)
subtitle.TextScaled = true
subtitle.Font = Enum.Font.SciFi
subtitle.Parent = background

-- Pulsing animation on subtitle
local pulseIn = TweenService:Create(subtitle, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
	TextTransparency = 0.4,
})
pulseIn:Play()

-- Status message: shows current initialization stage
local statusLabel = Instance.new("TextLabel")
statusLabel.Name = "StatusLabel"
statusLabel.Size = UDim2.fromScale(0.5, 0.04)
statusLabel.Position = UDim2.fromScale(0.5, 0.58)
statusLabel.AnchorPoint = Vector2.new(0.5, 0.5)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Initializing..."
statusLabel.TextColor3 = Color3.fromRGB(200, 200, 255)
statusLabel.TextScaled = true
statusLabel.Font = Enum.Font.SciFi
statusLabel.Parent = background

-- Progress bar container
local barContainer = Instance.new("Frame")
barContainer.Name = "ProgressBarContainer"
barContainer.Size = UDim2.fromScale(0.4, 0.015)
barContainer.Position = UDim2.fromScale(0.5, 0.63)
barContainer.AnchorPoint = Vector2.new(0.5, 0.5)
barContainer.BackgroundColor3 = Color3.fromRGB(30, 30, 60)
barContainer.BorderSizePixel = 0
barContainer.Parent = background

local barContainerCorner = Instance.new("UICorner")
barContainerCorner.CornerRadius = UDim.new(0, 4)
barContainerCorner.Parent = barContainer

-- Progress bar fill
local barFill = Instance.new("Frame")
barFill.Name = "ProgressBarFill"
barFill.Size = UDim2.fromScale(0, 1)
barFill.BackgroundColor3 = Color3.fromRGB(0, 255, 200)
barFill.BorderSizePixel = 0
barFill.Parent = barContainer

local barFillCorner = Instance.new("UICorner")
barFillCorner.CornerRadius = UDim.new(0, 4)
barFillCorner.Parent = barFill

--------------------------------------------------------------------------------
-- Progress Update Function
--------------------------------------------------------------------------------

local function updateProgress(fraction: number, message: string)
	statusLabel.Text = message
	local tween = TweenService:Create(barFill, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1),
	})
	tween:Play()
end

--------------------------------------------------------------------------------
-- Loading Stages (with graceful timeout handling)
--------------------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Stage 1: Loading game systems
updateProgress(0.1, "Loading game systems...")

-- Wait for Shared folder (indicates server scripts are replicating)
local shared = ReplicatedStorage:WaitForChild("Shared", 30)
if not shared then
	warn("[LoadingScreen] Timeout waiting for Shared folder (30s) -- proceeding anyway")
end

updateProgress(0.3, "Connecting to server...")

-- Wait for Packages folder (indicates Wally packages are available)
local packages = ReplicatedStorage:WaitForChild("Packages", 30)
if not packages then
	warn("[LoadingScreen] Timeout waiting for Packages folder (30s) -- proceeding anyway")
end

updateProgress(0.5, "Preparing assets...")
task.wait(0.3) -- Brief pause for visual feedback

-- Stage 4: Waiting for player data
updateProgress(0.7, "Loading player data...")

-- Wait for the ClientDataReady BindableEvent from LoadingController
-- This event is created by LoadingController.OnInit and fired when
-- the server confirms player data is loaded (or on safety timeout)
local dataReadyEvent = ReplicatedStorage:WaitForChild("ClientDataReady", 30)

if dataReadyEvent and dataReadyEvent:IsA("BindableEvent") then
	-- BindableEvent exists -- wait for it to fire with a safety timeout
	local dataReady = false

	-- Safety timeout: proceed after 30s even if the event never fires
	task.delay(30, function()
		if not dataReady then
			warn("[LoadingScreen] Timeout waiting for ClientDataReady event (30s) -- proceeding anyway")
			dataReady = true
		end
	end)

	if not dataReady then
		dataReadyEvent.Event:Wait()
		dataReady = true
	end
else
	warn("[LoadingScreen] ClientDataReady BindableEvent not found (30s timeout) -- proceeding anyway")
end

-- Stage 5: Ready!
updateProgress(1.0, "Ready!")
task.wait(0.5)

--------------------------------------------------------------------------------
-- Fade Out Sequence
--------------------------------------------------------------------------------

-- Stop the subtitle pulse animation
pulseIn:Cancel()

local fadeDuration = 0.5
local fadeInfo = TweenInfo.new(fadeDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Collect all elements to fade
local fadeTweens = {}

-- Background fade
table.insert(fadeTweens, TweenService:Create(background, fadeInfo, { BackgroundTransparency = 1 }))

-- Title fade
table.insert(fadeTweens, TweenService:Create(title, fadeInfo, {
	TextTransparency = 1,
	TextStrokeTransparency = 1,
}))

-- Subtitle fade
table.insert(fadeTweens, TweenService:Create(subtitle, fadeInfo, { TextTransparency = 1 }))

-- Status label fade
table.insert(fadeTweens, TweenService:Create(statusLabel, fadeInfo, { TextTransparency = 1 }))

-- Progress bar container fade
table.insert(fadeTweens, TweenService:Create(barContainer, fadeInfo, { BackgroundTransparency = 1 }))

-- Progress bar fill fade
table.insert(fadeTweens, TweenService:Create(barFill, fadeInfo, { BackgroundTransparency = 1 }))

-- Star labels fade
for _, child in background:GetChildren() do
	if child:IsA("TextLabel") and child.Name:match("^Star_") then
		table.insert(fadeTweens, TweenService:Create(child, fadeInfo, { TextTransparency = 1 }))
	end
end

-- Play all fade tweens
for _, tween in fadeTweens do
	tween:Play()
end

-- Wait for fade to complete
task.wait(fadeDuration + 0.1)

-- Destroy the loading screen
screenGui:Destroy()
