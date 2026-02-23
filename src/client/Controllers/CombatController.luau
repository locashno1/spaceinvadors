--!strict
--[[
	CombatController.luau
	Client-side combat experience for Galactic Defenders.

	Provides the player-facing combat interface: centered crosshair for manual 3D
	aiming, mouse/touch fire input sending aim direction to server, laser beam
	visuals (local + other players), magenta auto-turret beam rendering, death
	camera with countdown overlay, and subtle damage flash feedback.

	ALL visuals are cosmetic only -- the server handles actual damage calculations.
	Uses TweenService for all transitions. Debris:AddItem for all temporary Parts.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: CMBT-10 (player HP feedback), CMBT-11 (death/respawn UX)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Packages.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local CombatController = {}

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

----------------------------------------------------------------------
-- Internal State
----------------------------------------------------------------------

-- Fire rate tracking
CombatController._lastFireTime = 0 :: number

-- Crosshair GUI references
CombatController._crosshairGui = nil :: ScreenGui?

-- Death camera state
CombatController._isDead = false :: boolean
CombatController._deathPosition = nil :: CFrame?
CombatController._deathOverlay = nil :: ScreenGui?
CombatController._deathRenderConn = nil :: any
CombatController._countdownThread = nil :: thread?

-- Damage flash overlay
CombatController._damageFlashGui = nil :: ScreenGui?
CombatController._damageFlashFrame = nil :: Frame?

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization.
	Creates crosshair UI and damage flash overlay.
]]
function CombatController:OnInit()
	self._lastFireTime = 0
	self._isDead = false

	-- Create crosshair GUI
	self:_createCrosshair()

	-- Create damage flash overlay (hidden by default)
	self:_createDamageFlashOverlay()
end

--[[
	OnStart: Async startup after all controllers initialized.
	Connects input, remote listeners, and character lifecycle events.
]]
function CombatController:OnStart()
	-- Connect fire input
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			self:_onFireInput()
		end
	end)

	-- Connect remote event listeners for visual feedback
	local laserFiredRemote = Net:RemoteEvent("LaserFired")
	laserFiredRemote.OnClientEvent:Connect(function(shooterPlayer: Player, origin: Vector3, hitPoint: Vector3)
		-- Skip if local player (already rendered on fire)
		if shooterPlayer == LocalPlayer then
			return
		end
		self:_createLaserBeam(origin, hitPoint, Color3.fromRGB(0, 220, 255), 0.15)
	end)

	local turretFiredRemote = Net:RemoteEvent("TurretFired")
	turretFiredRemote.OnClientEvent:Connect(function(turretIndex: number, turretPosition: Vector3, targetPosition: Vector3)
		self:_createTurretBeam(turretPosition, targetPosition)
	end)

	local playerDamagedRemote = Net:RemoteEvent("PlayerDamaged")
	playerDamagedRemote.OnClientEvent:Connect(function(damage: number, source: string)
		if source == "Death" then
			self:_startDeathCamera()
		else
			self:_flashDamage()
		end
	end)

	-- Connect character lifecycle for death camera cleanup
	LocalPlayer.CharacterAdded:Connect(function(character: Model)
		self:_onRespawn(character)
	end)

	-- Handle existing character
	if LocalPlayer.Character then
		-- If character already exists, ensure we're tracking it
		self._isDead = false
	end
end

----------------------------------------------------------------------
-- Crosshair UI
----------------------------------------------------------------------

--[[
	_createCrosshair: Creates a centered cross pattern on screen for manual 3D aiming.
	IgnoreGuiInset = true for accurate center positioning.
]]
function CombatController:_createCrosshair()
	local gui = Instance.new("ScreenGui")
	gui.Name = "CrosshairGui"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 10)

	-- Center dot (4x4 pixels)
	local centerDot = Instance.new("Frame")
	centerDot.Name = "CenterDot"
	centerDot.Size = UDim2.new(0, 4, 0, 4)
	centerDot.Position = UDim2.new(0.5, -2, 0.5, -2)
	centerDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	centerDot.BorderSizePixel = 0
	centerDot.Parent = gui

	-- Horizontal line (20x2 pixels, with gap around center)
	-- Left segment
	local hLineLeft = Instance.new("Frame")
	hLineLeft.Name = "HLineLeft"
	hLineLeft.Size = UDim2.new(0, 8, 0, 2)
	hLineLeft.Position = UDim2.new(0.5, -12, 0.5, -1)
	hLineLeft.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	hLineLeft.BorderSizePixel = 0
	hLineLeft.Parent = gui

	-- Right segment
	local hLineRight = Instance.new("Frame")
	hLineRight.Name = "HLineRight"
	hLineRight.Size = UDim2.new(0, 8, 0, 2)
	hLineRight.Position = UDim2.new(0.5, 4, 0.5, -1)
	hLineRight.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	hLineRight.BorderSizePixel = 0
	hLineRight.Parent = gui

	-- Vertical line (2x20 pixels, with gap around center)
	-- Top segment
	local vLineTop = Instance.new("Frame")
	vLineTop.Name = "VLineTop"
	vLineTop.Size = UDim2.new(0, 2, 0, 8)
	vLineTop.Position = UDim2.new(0.5, -1, 0.5, -12)
	vLineTop.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	vLineTop.BorderSizePixel = 0
	vLineTop.Parent = gui

	-- Bottom segment
	local vLineBottom = Instance.new("Frame")
	vLineBottom.Name = "VLineBottom"
	vLineBottom.Size = UDim2.new(0, 2, 0, 8)
	vLineBottom.Position = UDim2.new(0.5, -1, 0.5, 4)
	vLineBottom.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	vLineBottom.BorderSizePixel = 0
	vLineBottom.Parent = gui

	-- Subtle cyan glow behind crosshair for retro-neon feel
	local glow = Instance.new("Frame")
	glow.Name = "Glow"
	glow.Size = UDim2.new(0, 28, 0, 28)
	glow.Position = UDim2.new(0.5, -14, 0.5, -14)
	glow.BackgroundColor3 = Color3.fromRGB(0, 220, 255)
	glow.BackgroundTransparency = 0.85
	glow.BorderSizePixel = 0
	glow.ZIndex = 0 -- Behind the crosshair lines
	glow.Parent = gui

	local glowCorner = Instance.new("UICorner")
	glowCorner.CornerRadius = UDim.new(1, 0)
	glowCorner.Parent = glow

	self._crosshairGui = gui
end

----------------------------------------------------------------------
-- Fire Input
----------------------------------------------------------------------

--[[
	_onFireInput: Called when player presses mouse button 1 or touches screen.
	Enforces client-side fire rate, calculates aim direction from camera,
	fires remote to server, and creates local laser visual.
]]
function CombatController:_onFireInput()
	-- Don't fire if dead
	if self._isDead then
		return
	end

	-- Client-side fire rate cooldown
	local now = os.clock()
	if (now - self._lastFireTime) < GameConfig.TEMP_WEAPON.FIRE_RATE then
		return
	end
	self._lastFireTime = now

	-- Calculate aim direction from camera
	if not Camera then
		Camera = workspace.CurrentCamera
	end
	if not Camera then
		return
	end

	local character = LocalPlayer.Character
	if not character then
		return
	end

	local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then
		return
	end

	local aimDirection = Camera.CFrame.LookVector

	-- Fire remote to server with aim direction
	local fireWeaponRemote = Net:RemoteEvent("FireWeapon")
	fireWeaponRemote:FireServer(aimDirection)

	-- Create local laser visual immediately for responsiveness
	local origin = rootPart.Position + rootPart.CFrame:VectorToWorldSpace(Vector3.new(0, 0.5, -2))

	-- Client-side raycast for visual endpoint
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.FilterDescendantsInstances = { character }

	local rayResult = workspace:Raycast(origin, aimDirection * GameConfig.TEMP_WEAPON.RANGE, raycastParams)
	local hitPoint: Vector3
	if rayResult then
		hitPoint = rayResult.Position
	else
		hitPoint = origin + aimDirection * GameConfig.TEMP_WEAPON.RANGE
	end

	self:_createLaserBeam(origin, hitPoint, Color3.fromRGB(0, 220, 255), 0.15)
end

----------------------------------------------------------------------
-- Laser Beam Visual
----------------------------------------------------------------------

--[[
	_createLaserBeam: Creates a thin neon laser beam Part between two points.
	Fades out over the given duration via TweenService, then destroyed.

	@param startPos Vector3 -- Beam origin
	@param endPos Vector3 -- Beam endpoint
	@param color Color3 -- Beam color
	@param fadeTime number -- Time in seconds to fade out
]]
function CombatController:_createLaserBeam(startPos: Vector3, endPos: Vector3, color: Color3, fadeTime: number)
	local distance = (endPos - startPos).Magnitude
	if distance < 0.1 then
		return
	end

	local midPoint = (startPos + endPos) / 2
	local beamCFrame = CFrame.lookAt(midPoint, endPos)

	-- Create beam Part
	local beam = Instance.new("Part")
	beam.Name = "LaserBeam"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.Material = Enum.Material.Neon
	beam.Color = color
	beam.Size = Vector3.new(0.15, 0.15, distance)
	beam.CFrame = beamCFrame
	beam.Transparency = 0
	beam.CastShadow = false
	beam.Parent = workspace

	-- Add PointLight for brief glow
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = 2
	light.Range = 6
	light.Shadows = false
	light.Parent = beam

	-- Fade out via TweenService
	local tweenInfo = TweenInfo.new(fadeTime, Enum.EasingStyle.Linear)
	local tween = TweenService:Create(beam, tweenInfo, {
		Transparency = 1,
	})
	tween:Play()

	-- Also fade light
	TweenService:Create(light, tweenInfo, {
		Brightness = 0,
	}):Play()

	-- Safety net cleanup via Debris
	Debris:AddItem(beam, fadeTime + 0.1)
end

----------------------------------------------------------------------
-- Turret Beam Visual
----------------------------------------------------------------------

--[[
	_createTurretBeam: Creates a thicker magenta neon beam from turret to target.
	Fades over 0.2 seconds.

	@param turretPos Vector3 -- Turret position
	@param targetPos Vector3 -- Enemy target position
]]
function CombatController:_createTurretBeam(turretPos: Vector3, targetPos: Vector3)
	local distance = (targetPos - turretPos).Magnitude
	if distance < 0.1 then
		return
	end

	local midPoint = (turretPos + targetPos) / 2
	local beamCFrame = CFrame.lookAt(midPoint, targetPos)

	-- Create thicker beam Part
	local beam = Instance.new("Part")
	beam.Name = "TurretBeam"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.Material = Enum.Material.Neon
	beam.Color = Color3.fromRGB(255, 0, 180) -- Magenta
	beam.Size = Vector3.new(0.3, 0.3, distance)
	beam.CFrame = beamCFrame
	beam.Transparency = 0
	beam.CastShadow = false
	beam.Parent = workspace

	-- Add PointLight
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 0, 180)
	light.Brightness = 1.5
	light.Range = 8
	light.Shadows = false
	light.Parent = beam

	-- Fade out over 0.2 seconds
	local tweenInfo = TweenInfo.new(0.2, Enum.EasingStyle.Linear)
	TweenService:Create(beam, tweenInfo, { Transparency = 1 }):Play()
	TweenService:Create(light, tweenInfo, { Brightness = 0 }):Play()

	-- Safety cleanup
	Debris:AddItem(beam, 0.3)
end

----------------------------------------------------------------------
-- Death Camera
----------------------------------------------------------------------

--[[
	_startDeathCamera: Called when player dies.
	Keeps camera on body position with countdown overlay for 5 seconds.
	Camera is Scriptable, pulled back and above the death position.
]]
function CombatController:_startDeathCamera()
	if self._isDead then
		return -- Already in death state
	end
	self._isDead = true

	-- Store death position from current character
	local character = LocalPlayer.Character
	local deathCFrame: CFrame
	if character then
		local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if rootPart then
			deathCFrame = rootPart.CFrame
		else
			deathCFrame = CFrame.new(0, 10, 0)
		end
	else
		deathCFrame = CFrame.new(0, 10, 0)
	end

	self._deathPosition = deathCFrame

	-- Set camera to Scriptable mode
	if Camera then
		Camera.CameraType = Enum.CameraType.Scriptable
	end

	-- Calculate death camera position: slightly pulled back and above
	local deathCamCFrame = CFrame.new(deathCFrame.Position + Vector3.new(0, 5, 8))
		* CFrame.Angles(math.rad(-20), 0, 0)

	-- Connect RenderStepped to maintain death camera position
	if self._deathRenderConn then
		self._deathRenderConn:Disconnect()
	end
	self._deathRenderConn = RunService.RenderStepped:Connect(function()
		if Camera and self._isDead then
			Camera.CFrame = CFrame.lookAt(
				deathCFrame.Position + Vector3.new(0, 5, 8),
				deathCFrame.Position
			)
		end
	end)

	-- Create death overlay with countdown
	self:_createDeathOverlay()

	-- Start countdown thread
	self._countdownThread = task.spawn(function()
		local respawnTime = GameConfig.PLAYER.RESPAWN_TIME
		for i = respawnTime, 1, -1 do
			if not self._isDead then
				break
			end
			self:_updateCountdown(i)
			task.wait(1)
		end
	end)
end

--[[
	_createDeathOverlay: Creates the semi-transparent dark overlay with countdown text.
	Retro style with cyan UIStroke glow on white text.
]]
function CombatController:_createDeathOverlay()
	-- Remove existing overlay if any
	if self._deathOverlay then
		self._deathOverlay:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "DeathOverlay"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 100 -- Above everything
	gui.ResetOnSpawn = false
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 10)

	-- Semi-transparent dark overlay
	local overlay = Instance.new("Frame")
	overlay.Name = "Overlay"
	overlay.Size = UDim2.new(1, 0, 1, 0)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 0.5
	overlay.BorderSizePixel = 0
	overlay.Parent = gui

	-- Countdown text
	local countdownLabel = Instance.new("TextLabel")
	countdownLabel.Name = "Countdown"
	countdownLabel.Size = UDim2.new(0.8, 0, 0.15, 0)
	countdownLabel.Position = UDim2.new(0.1, 0, 0.42, 0)
	countdownLabel.BackgroundTransparency = 1
	countdownLabel.Text = "RESPAWNING IN " .. tostring(GameConfig.PLAYER.RESPAWN_TIME) .. "..."
	countdownLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	countdownLabel.TextScaled = true
	countdownLabel.Font = Enum.Font.Code
	countdownLabel.Parent = gui

	-- Cyan glow stroke on text (retro neon effect)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(0, 220, 255)
	stroke.Thickness = 2
	stroke.Transparency = 0.3
	stroke.Parent = countdownLabel

	-- Subtle "YOU DIED" header
	local headerLabel = Instance.new("TextLabel")
	headerLabel.Name = "Header"
	headerLabel.Size = UDim2.new(0.6, 0, 0.08, 0)
	headerLabel.Position = UDim2.new(0.2, 0, 0.33, 0)
	headerLabel.BackgroundTransparency = 1
	headerLabel.Text = "YOU DIED"
	headerLabel.TextColor3 = Color3.fromRGB(255, 50, 50)
	headerLabel.TextScaled = true
	headerLabel.Font = Enum.Font.Code
	headerLabel.TextTransparency = 0.3
	headerLabel.Parent = gui

	local headerStroke = Instance.new("UIStroke")
	headerStroke.Color = Color3.fromRGB(255, 0, 0)
	headerStroke.Thickness = 1
	headerStroke.Transparency = 0.5
	headerStroke.Parent = headerLabel

	self._deathOverlay = gui
end

--[[
	_updateCountdown: Update the countdown text in the death overlay.

	@param secondsLeft number -- Seconds remaining before respawn
]]
function CombatController:_updateCountdown(secondsLeft: number)
	if not self._deathOverlay then
		return
	end

	local countdownLabel = self._deathOverlay:FindFirstChild("Countdown") :: TextLabel?
	if countdownLabel then
		countdownLabel.Text = "RESPAWNING IN " .. tostring(secondsLeft) .. "..."
	end
end

--[[
	_onRespawn: Called when the local player's character respawns.
	Cleans up death camera, restores camera to default follow mode with smooth transition.
]]
function CombatController:_onRespawn(character: Model)
	if not self._isDead then
		return
	end
	self._isDead = false

	-- Disconnect death camera render connection
	if self._deathRenderConn then
		self._deathRenderConn:Disconnect()
		self._deathRenderConn = nil
	end

	-- Remove death overlay with quick fade
	if self._deathOverlay then
		local overlay = self._deathOverlay:FindFirstChild("Overlay") :: Frame?
		if overlay then
			-- Quick fade out
			TweenService:Create(overlay, TweenInfo.new(0.3, Enum.EasingStyle.Linear), {
				BackgroundTransparency = 1,
			}):Play()
		end
		-- Destroy after fade
		task.delay(0.35, function()
			if self._deathOverlay then
				self._deathOverlay:Destroy()
				self._deathOverlay = nil
			end
		end)
	end

	-- Restore camera to Custom (default follow) mode
	-- Wait a frame for the new character to be ready
	task.defer(function()
		if Camera then
			Camera.CameraType = Enum.CameraType.Custom

			-- Smooth transition: wait for HumanoidRootPart then set camera subject
			local rootPart = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
			local humanoid = character:WaitForChild("Humanoid", 5) :: Humanoid?
			if humanoid then
				Camera.CameraSubject = humanoid
			end
		end
	end)
end

----------------------------------------------------------------------
-- Damage Flash
----------------------------------------------------------------------

--[[
	_createDamageFlashOverlay: Creates the full-screen red vignette overlay.
	Hidden by default (fully transparent), shown briefly on damage.
]]
function CombatController:_createDamageFlashOverlay()
	local gui = Instance.new("ScreenGui")
	gui.Name = "DamageFlashGui"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 90 -- Below death overlay but above most UI
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 10)

	-- Full-screen red frame (starts fully transparent)
	local flashFrame = Instance.new("Frame")
	flashFrame.Name = "Flash"
	flashFrame.Size = UDim2.new(1, 0, 1, 0)
	flashFrame.BackgroundColor3 = Color3.fromRGB(200, 0, 0)
	flashFrame.BackgroundTransparency = 1 -- Fully hidden
	flashFrame.BorderSizePixel = 0
	flashFrame.Parent = gui

	-- Add UIGradient for vignette effect (edges visible, center clear)
	local gradient = Instance.new("UIGradient")
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0), -- Edges visible
		NumberSequenceKeypoint.new(0.4, 0.6), -- Mid fade
		NumberSequenceKeypoint.new(0.7, 1), -- Center transparent
		NumberSequenceKeypoint.new(1, 1), -- Center transparent
	})
	gradient.Parent = flashFrame

	self._damageFlashGui = gui
	self._damageFlashFrame = flashFrame
end

--[[
	_flashDamage: Briefly shows a subtle red vignette on screen edges.
	Gentle fade from 0.3 opacity to fully transparent over 0.3 seconds.
	Not jarring per user decision.
]]
function CombatController:_flashDamage()
	if not self._damageFlashFrame then
		return
	end

	-- Set starting transparency (subtle, not jarring)
	self._damageFlashFrame.BackgroundTransparency = 0.7

	-- Tween to fully transparent over 0.3 seconds
	local tweenInfo = TweenInfo.new(0.3, Enum.EasingStyle.Linear)
	TweenService:Create(self._damageFlashFrame, tweenInfo, {
		BackgroundTransparency = 1,
	}):Play()
end

return CombatController
