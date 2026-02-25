--!strict
--[[
	BossController.luau
	Client-side Mothership boss visual rendering system for Galactic Defenders.

	Builds and manages the boss visual model (~20-25 Parts), handles entrance
	warp-in sequence, phase transition effects, weak point state rendering,
	attack telegraph visuals (turret laser lines, missile ground circles),
	and the dramatic defeat breakup/loot shower sequence.

	Listens for BossStateUpdate, BossAttack, BossWeakPointHit, and BossDefeated
	remotes from BossService to drive all client-side visuals.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: CMBT-07 (boss encounter visuals)
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Net = require(ReplicatedStorage.Packages.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------

local BOSS_CONFIG = GameConfig.BOSS

-- Colors
local GOLD_NEON = Color3.fromRGB(255, 200, 0)
local ORANGE_NEON = Color3.fromRGB(255, 130, 0)
local RED_NEON = Color3.fromRGB(255, 50, 50)
local DARK_GRAY = Color3.fromRGB(50, 50, 50)
local WHITE = Color3.fromRGB(255, 255, 255)
local CYAN_LOOT = Color3.fromRGB(0, 220, 255)
local GOLD_LOOT = Color3.fromRGB(255, 200, 50)

----------------------------------------------------------------------
-- Module
----------------------------------------------------------------------

local BossController = {}

-- Boss visual state
local bossModel: Model? = nil
local bossFolder: Folder? = nil
local bodyPart: BasePart? = nil
local wingParts: { BasePart } = {}
local turretParts: { BasePart } = {}
local accentParts: { BasePart } = {}
local weakPointParts: { [number]: BasePart } = {} -- keyed by weak point id
local weakPointGlows: { [number]: PointLight } = {} -- pulse lights
local weakPointBars: { [number]: { billboard: BillboardGui, fill: Frame } } = {}

-- State tracking
local isActive: boolean = false
local currentPhase: string = "Idle"
local accentPulseConnections: { any } = {} -- tween references for cleanup

----------------------------------------------------------------------
-- Model Creation
----------------------------------------------------------------------

--[[
	_createBossModel: Build the Mothership from Parts.
	Main body, 2 wings, 4 turret mounts, accent strips, and 4 weak point markers.
	~20-25 Parts total. Created once in OnInit and hidden until needed.

	@return Model
]]
local function _createBossModel(): Model
	local model = Instance.new("Model")
	model.Name = "BossModel"

	-- Main body (PrimaryPart)
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = false
	body.Size = Vector3.new(60, 15, 40)
	body.Color = Color3.fromRGB(50, 45, 65)
	body.Material = Enum.Material.SmoothPlastic
	body.Transparency = 1 -- Hidden until boss spawns
	body.Parent = model
	model.PrimaryPart = body
	bodyPart = body

	-- Left wing
	local wingL = Instance.new("Part")
	wingL.Name = "WingL"
	wingL.Anchored = true
	wingL.CanCollide = false
	wingL.Size = Vector3.new(25, 3, 30)
	wingL.Color = Color3.fromRGB(45, 40, 58)
	wingL.Material = Enum.Material.SmoothPlastic
	wingL.Transparency = 1
	wingL.Parent = model

	local weldL = Instance.new("WeldConstraint")
	weldL.Part0 = body
	weldL.Part1 = wingL
	weldL.Parent = body
	wingL.CFrame = body.CFrame * CFrame.new(-35, -3, 0)
	table.insert(wingParts, wingL)

	-- Right wing
	local wingR = Instance.new("Part")
	wingR.Name = "WingR"
	wingR.Anchored = true
	wingR.CanCollide = false
	wingR.Size = Vector3.new(25, 3, 30)
	wingR.Color = Color3.fromRGB(45, 40, 58)
	wingR.Material = Enum.Material.SmoothPlastic
	wingR.Transparency = 1
	wingR.Parent = model

	local weldR = Instance.new("WeldConstraint")
	weldR.Part0 = body
	weldR.Part1 = wingR
	weldR.Parent = body
	wingR.CFrame = body.CFrame * CFrame.new(35, -3, 0)
	table.insert(wingParts, wingR)

	-- 4 turret mounts (small neon parts at corners)
	local turretPositions = {
		CFrame.new(-25, 5, -15), -- front-left
		CFrame.new(25, 5, -15),  -- front-right
		CFrame.new(-25, 5, 15),  -- rear-left
		CFrame.new(25, 5, 15),   -- rear-right
	}

	for i, offset in turretPositions do
		local turret = Instance.new("Part")
		turret.Name = "Turret" .. i
		turret.Anchored = true
		turret.CanCollide = false
		turret.Size = Vector3.new(3, 2, 3)
		turret.Color = GOLD_NEON
		turret.Material = Enum.Material.Neon
		turret.Transparency = 1
		turret.Parent = model

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = body
		weld.Part1 = turret
		weld.Parent = body
		turret.CFrame = body.CFrame * offset

		table.insert(turretParts, turret)
	end

	-- Accent neon strips along body edges (6 strips)
	local accentConfigs = {
		{ offset = CFrame.new(0, 8, 0), size = Vector3.new(55, 0.3, 2) },     -- top center
		{ offset = CFrame.new(0, -5, 0), size = Vector3.new(55, 0.3, 2) },    -- bottom center
		{ offset = CFrame.new(-28, 0, 0), size = Vector3.new(0.3, 12, 35) },  -- left edge
		{ offset = CFrame.new(28, 0, 0), size = Vector3.new(0.3, 12, 35) },   -- right edge
		{ offset = CFrame.new(0, 0, -18), size = Vector3.new(50, 0.3, 0.3) }, -- front edge
		{ offset = CFrame.new(0, 0, 18), size = Vector3.new(50, 0.3, 0.3) },  -- rear edge
	}

	for i, config in accentConfigs do
		local accent = Instance.new("Part")
		accent.Name = "Accent" .. i
		accent.Anchored = true
		accent.CanCollide = false
		accent.Size = config.size
		accent.Color = GOLD_NEON
		accent.Material = Enum.Material.Neon
		accent.Transparency = 1
		accent.Parent = model

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = body
		weld.Part1 = accent
		weld.Parent = body
		accent.CFrame = body.CFrame * config.offset

		-- PointLight for neon glow (Shadows=false for performance)
		local light = Instance.new("PointLight")
		light.Color = GOLD_NEON
		light.Brightness = 1
		light.Range = 12
		light.Shadows = false
		light.Parent = accent

		table.insert(accentParts, accent)
	end

	-- 4 weak point markers (Ball parts at configured offsets)
	for _, wpConfig in BOSS_CONFIG.WEAK_POINTS do
		local wp = Instance.new("Part")
		wp.Name = "WeakPoint" .. wpConfig.id
		wp.Anchored = true
		wp.CanCollide = false
		wp.Shape = Enum.PartType.Ball
		wp.Size = Vector3.new(wpConfig.hitRadius * 2, wpConfig.hitRadius * 2, wpConfig.hitRadius * 2)
		wp.Color = RED_NEON
		wp.Material = Enum.Material.Neon
		wp.Transparency = 1 -- Hidden initially
		wp.Parent = model

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = body
		weld.Part1 = wp
		weld.Parent = body
		wp.CFrame = body.CFrame * CFrame.new(wpConfig.offset)

		-- Pulsing glow light
		local glow = Instance.new("PointLight")
		glow.Name = "Glow"
		glow.Color = RED_NEON
		glow.Brightness = 2
		glow.Range = 8
		glow.Shadows = false
		glow.Enabled = false
		glow.Parent = wp

		weakPointParts[wpConfig.id] = wp
		weakPointGlows[wpConfig.id] = glow
	end

	return model
end

----------------------------------------------------------------------
-- Visual State Management
----------------------------------------------------------------------

--[[
	_showBossModel: Make all boss model parts visible.
]]
local function _showBossModel()
	if not bossModel then return end

	if bodyPart then bodyPart.Transparency = 0 end
	for _, wing in wingParts do wing.Transparency = 0 end
	for _, turret in turretParts do turret.Transparency = 0 end
	for _, accent in accentParts do accent.Transparency = 0 end
	-- Weak points are shown/hidden based on isActive state
end

--[[
	_hideBossModel: Make all boss model parts invisible.
]]
local function _hideBossModel()
	if not bossModel then return end

	if bodyPart then bodyPart.Transparency = 1 end
	for _, wing in wingParts do wing.Transparency = 1 end
	for _, turret in turretParts do turret.Transparency = 1 end
	for _, accent in accentParts do accent.Transparency = 1 end
	for _, wp in weakPointParts do wp.Transparency = 1 end
	for _, glow in weakPointGlows do glow.Enabled = false end

	-- Clean up weak point HP bars
	for id, barData in weakPointBars do
		barData.billboard:Destroy()
	end
	table.clear(weakPointBars)

	-- Clean up accent pulse tweens
	for _, tween in accentPulseConnections do
		if typeof(tween) == "Instance" then
			-- It might be a Tween object
		end
	end
	table.clear(accentPulseConnections)
end

--[[
	_positionBossModel: Set the boss model CFrame.

	@param position Vector3
]]
local function _positionBossModel(position: Vector3)
	if bodyPart then
		bodyPart.CFrame = CFrame.new(position)
	end
end

--[[
	_updateWeakPointVisuals: Update weak point appearance based on state.

	@param wpId number
	@param hp number
	@param maxHp number
	@param isActiveWp boolean
	@param destroyed boolean
]]
local function _updateWeakPointVisuals(wpId: number, hp: number, maxHp: number, isActiveWp: boolean, destroyed: boolean?)
	local wp = weakPointParts[wpId]
	local glow = weakPointGlows[wpId]
	if not wp then return end

	if destroyed or hp <= 0 then
		-- Destroyed: dark gray, partially transparent, no glow
		wp.Color = DARK_GRAY
		wp.Transparency = 0.6
		if glow then glow.Enabled = false end
	elseif isActiveWp then
		-- Active: red neon, visible, pulsing glow
		wp.Color = RED_NEON
		wp.Transparency = 0
		if glow then
			glow.Enabled = true
			glow.Color = RED_NEON
		end
	else
		-- Inactive (Core in Phase 1/2): dim, mostly transparent
		wp.Color = Color3.fromRGB(80, 40, 40)
		wp.Transparency = 0.8
		if glow then glow.Enabled = false end
	end

	-- Update or create HP bar for active weak points
	if isActiveWp and hp > 0 then
		local barData = weakPointBars[wpId]
		if not barData then
			-- Create BillboardGui HP bar above weak point
			local billboard = Instance.new("BillboardGui")
			billboard.Name = "WPBar" .. wpId
			billboard.Size = UDim2.new(3, 0, 0.3, 0)
			billboard.StudsOffset = Vector3.new(0, 4, 0)
			billboard.AlwaysOnTop = false
			billboard.Adornee = wp
			billboard.Parent = wp

			local bgFrame = Instance.new("Frame")
			bgFrame.Name = "Background"
			bgFrame.Size = UDim2.new(1, 0, 1, 0)
			bgFrame.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
			bgFrame.BorderSizePixel = 0
			bgFrame.Parent = billboard

			local fillFrame = Instance.new("Frame")
			fillFrame.Name = "Fill"
			fillFrame.Size = UDim2.new(1, 0, 1, 0)
			fillFrame.BackgroundColor3 = Color3.fromRGB(255, 50, 50)
			fillFrame.BorderSizePixel = 0
			fillFrame.Parent = bgFrame

			barData = { billboard = billboard, fill = fillFrame }
			weakPointBars[wpId] = barData
		end

		-- Update fill
		local ratio = math.clamp(hp / math.max(maxHp, 1), 0, 1)
		barData.fill.Size = UDim2.new(ratio, 0, 1, 0)

		-- Color transition
		if ratio > 0.5 then
			barData.fill.BackgroundColor3 = Color3.fromRGB(255, 50, 50) -- Red (boss color scheme)
		elseif ratio > 0.25 then
			barData.fill.BackgroundColor3 = Color3.fromRGB(255, 200, 0) -- Gold
		else
			barData.fill.BackgroundColor3 = Color3.fromRGB(200, 0, 0) -- Dark red
		end
	end
end

----------------------------------------------------------------------
-- Entrance Sequence
----------------------------------------------------------------------

--[[
	_playEntranceSequence: Tween boss from far above to BOSS.POSITION.
	Includes warp flash effect at start and gold neon pulse during descent.

	@param targetPosition Vector3
]]
local function _playEntranceSequence(targetPosition: Vector3)
	if not bodyPart or not bossModel then return end

	-- Start position: far above and behind the battlefield
	local startPos = Vector3.new(0, 120, -300)
	_positionBossModel(startPos)

	-- Show the model
	_showBossModel()

	-- Hide weak points initially (show after entrance)
	for _, wp in weakPointParts do
		wp.Transparency = 1
	end

	-- Warp flash at start position (brief bright sphere expanding and fading)
	local flash = Instance.new("Part")
	flash.Name = "WarpFlash"
	flash.Anchored = true
	flash.CanCollide = false
	flash.Shape = Enum.PartType.Ball
	flash.Size = Vector3.new(5, 5, 5)
	flash.Material = Enum.Material.Neon
	flash.Color = WHITE
	flash.Transparency = 0
	flash.CFrame = CFrame.new(startPos)
	flash.Parent = bossFolder

	local flashExpand = TweenService:Create(flash,
		TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(40, 40, 40), Transparency = 1 }
	)
	flashExpand:Play()
	Debris:AddItem(flash, 0.7)

	-- Tween boss to target position with dramatic deceleration
	local entranceTween = TweenService:Create(bodyPart,
		TweenInfo.new(BOSS_CONFIG.ENTRANCE_DURATION, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ CFrame = CFrame.new(targetPosition) }
	)
	entranceTween:Play()

	-- Gold accent pulse during entrance
	for _, accent in accentParts do
		if accent and accent.Parent then
			local pulse = TweenService:Create(accent,
				TweenInfo.new(0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, math.floor(BOSS_CONFIG.ENTRANCE_DURATION / 0.8), true),
				{ Color = WHITE }
			)
			pulse:Play()
		end
	end
end

----------------------------------------------------------------------
-- Phase Transition Effects
----------------------------------------------------------------------

--[[
	_playPhaseTransition: Visual feedback when boss changes phase.

	@param newPhase string
]]
local function _playPhaseTransition(newPhase: string)
	if not bodyPart then return end

	-- Screen shake (subtle position offsets for 1 second)
	task.spawn(function()
		local originalCFrame = bodyPart.CFrame
		for _ = 1, 10 do
			if not bodyPart or not bodyPart.Parent then break end
			local shakeOffset = Vector3.new(
				(math.random() - 0.5) * 3,
				(math.random() - 0.5) * 2,
				(math.random() - 0.5) * 3
			)
			bodyPart.CFrame = originalCFrame * CFrame.new(shakeOffset)
			task.wait(0.1)
		end
		if bodyPart and bodyPart.Parent then
			bodyPart.CFrame = originalCFrame
		end
	end)

	-- Color transition based on phase
	if newPhase == "Phase2" then
		-- Gold -> Orange tint
		for _, accent in accentParts do
			if accent and accent.Parent then
				local tween = TweenService:Create(accent,
					TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Color = ORANGE_NEON }
				)
				tween:Play()

				local light = accent:FindFirstChildOfClass("PointLight")
				if light then
					light.Color = ORANGE_NEON
				end
			end
		end
	elseif newPhase == "Phase3" then
		-- Orange -> Red tint, some accents flicker
		for _, accent in accentParts do
			if accent and accent.Parent then
				local tween = TweenService:Create(accent,
					TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Color = RED_NEON }
				)
				tween:Play()

				local light = accent:FindFirstChildOfClass("PointLight")
				if light then
					light.Color = RED_NEON
				end
			end
		end

		-- Flicker effect on some accent strips (simulate damage)
		task.spawn(function()
			for i = 1, 4 do
				local idx = math.random(1, #accentParts)
				local accent = accentParts[idx]
				if accent and accent.Parent then
					accent.Transparency = 0.8
					task.wait(0.15)
					if accent and accent.Parent then
						accent.Transparency = 0
					end
				end
				task.wait(0.2)
			end
		end)

		-- Reveal Core weak point (id=4) with dramatic glow
		local coreWp = weakPointParts[4]
		if coreWp and coreWp.Parent then
			-- Flash bright then settle to red
			coreWp.Transparency = 0
			coreWp.Color = WHITE
			local coreGlow = weakPointGlows[4]
			if coreGlow then
				coreGlow.Enabled = true
				coreGlow.Brightness = 5
			end

			task.delay(0.3, function()
				if coreWp and coreWp.Parent then
					local settle = TweenService:Create(coreWp,
						TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ Color = RED_NEON }
					)
					settle:Play()
				end
				if coreGlow then
					coreGlow.Brightness = 2
				end
			end)
		end
	end

	-- Brief neon flash on all turrets
	for _, turret in turretParts do
		if turret and turret.Parent then
			turret.Color = WHITE
			task.delay(0.2, function()
				if turret and turret.Parent then
					turret.Color = GOLD_NEON
				end
			end)
		end
	end
end

----------------------------------------------------------------------
-- Attack Telegraph Visuals
----------------------------------------------------------------------

--[[
	_playTurretTelegraph: Show a red laser line from boss to target position.
	0.5s warning line, then thicker gold beam fires.

	@param bossPosition Vector3
	@param targetPosition Vector3
]]
local function _playTurretTelegraph(bossPosition: Vector3, targetPosition: Vector3)
	if not bossFolder then return end

	local direction = (targetPosition - bossPosition)
	local distance = direction.Magnitude
	if distance < 0.1 then return end

	-- Pick a random turret as the visual source
	local turretIdx = math.random(1, #turretParts)
	local turretPart = turretParts[turretIdx]
	local sourcePos = if turretPart and turretPart.Parent then turretPart.Position else bossPosition

	local midpoint = (sourcePos + targetPosition) / 2

	-- Warning line (thin red)
	local warnLine = Instance.new("Part")
	warnLine.Name = "TurretWarn"
	warnLine.Anchored = true
	warnLine.CanCollide = false
	warnLine.Material = Enum.Material.Neon
	warnLine.Color = RED_NEON
	warnLine.Transparency = 0.3
	warnLine.Size = Vector3.new(0.2, 0.2, (targetPosition - sourcePos).Magnitude)
	warnLine.CFrame = CFrame.lookAt(midpoint, targetPosition)
	warnLine.Parent = bossFolder

	-- After 0.4s, flash to gold beam then fade
	task.delay(0.4, function()
		if warnLine and warnLine.Parent then
			warnLine.Color = GOLD_NEON
			warnLine.Size = Vector3.new(0.8, 0.8, warnLine.Size.Z)
			warnLine.Transparency = 0

			local fade = TweenService:Create(warnLine,
				TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Transparency = 1, Size = Vector3.new(0.1, 0.1, warnLine.Size.Z) }
			)
			fade:Play()
		end
	end)

	Debris:AddItem(warnLine, 0.7)
end

--[[
	_playMissileTelegraph: Show a red targeting circle on the ground expanding over 1.5s,
	then an explosion effect.

	@param bossPosition Vector3
	@param targetPosition Vector3
]]
local function _playMissileTelegraph(bossPosition: Vector3, targetPosition: Vector3)
	if not bossFolder then return end

	-- Red targeting circle on ground
	local circle = Instance.new("Part")
	circle.Name = "MissileTarget"
	circle.Anchored = true
	circle.CanCollide = false
	circle.Shape = Enum.PartType.Cylinder
	circle.Material = Enum.Material.Neon
	circle.Color = RED_NEON
	circle.Transparency = 0.3
	circle.Size = Vector3.new(0.3, 2, 2) -- Start small
	circle.CFrame = CFrame.new(Vector3.new(targetPosition.X, 0.5, targetPosition.Z))
		* CFrame.Angles(0, 0, math.rad(90))
	circle.Parent = bossFolder

	-- Expand ring over 1.3s
	local expand = TweenService:Create(circle,
		TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.3, 24, 24) }
	)
	expand:Play()

	-- At 1.5s: explosion effect
	task.delay(1.5, function()
		if circle and circle.Parent then
			circle:Destroy()
		end

		-- Explosion sphere
		local explosion = Instance.new("Part")
		explosion.Name = "MissileExplosion"
		explosion.Anchored = true
		explosion.CanCollide = false
		explosion.Shape = Enum.PartType.Ball
		explosion.Material = Enum.Material.Neon
		explosion.Color = ORANGE_NEON
		explosion.Transparency = 0
		explosion.Size = Vector3.new(3, 3, 3)
		explosion.CFrame = CFrame.new(Vector3.new(targetPosition.X, 2, targetPosition.Z))
		explosion.Parent = bossFolder

		local explode = TweenService:Create(explosion,
			TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(24, 24, 24), Transparency = 1 }
		)
		explode:Play()
		Debris:AddItem(explosion, 0.6)
	end)

	Debris:AddItem(circle, 2.0) -- Safety cleanup
end

----------------------------------------------------------------------
-- Weak Point Hit Feedback
----------------------------------------------------------------------

--[[
	_playWeakPointHitFlash: Flash weak point white briefly on damage.

	@param wpId number
]]
local function _playWeakPointHitFlash(wpId: number)
	local wp = weakPointParts[wpId]
	if not wp or not wp.Parent then return end

	local originalColor = wp.Color
	wp.Color = WHITE

	task.delay(0.1, function()
		if wp and wp.Parent then
			local restore = TweenService:Create(wp,
				TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Color = originalColor }
			)
			restore:Play()
		end
	end)
end

--[[
	_playWeakPointDestroyed: Dramatic effect when a weak point is destroyed.

	@param wpId number
]]
local function _playWeakPointDestroyed(wpId: number)
	local wp = weakPointParts[wpId]
	if not wp or not wp.Parent then return end

	-- Flash white -> dark
	wp.Color = WHITE

	-- Small explosion at weak point
	local explosion = Instance.new("Part")
	explosion.Name = "WPExplosion"
	explosion.Anchored = true
	explosion.CanCollide = false
	explosion.Shape = Enum.PartType.Ball
	explosion.Material = Enum.Material.Neon
	explosion.Color = RED_NEON
	explosion.Transparency = 0
	explosion.Size = Vector3.new(2, 2, 2)
	explosion.CFrame = wp.CFrame
	explosion.Parent = bossFolder

	local expand = TweenService:Create(explosion,
		TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(12, 12, 12), Transparency = 1 }
	)
	expand:Play()
	Debris:AddItem(explosion, 0.5)

	-- Transition to destroyed appearance
	task.delay(0.15, function()
		if wp and wp.Parent then
			wp.Color = DARK_GRAY
			wp.Transparency = 0.6
		end
		local glow = weakPointGlows[wpId]
		if glow then
			glow.Enabled = false
		end

		-- Remove HP bar
		local barData = weakPointBars[wpId]
		if barData then
			barData.billboard:Destroy()
			weakPointBars[wpId] = nil
		end
	end)
end

----------------------------------------------------------------------
-- Defeat Sequence
----------------------------------------------------------------------

--[[
	_playDefeatSequence: Boss model breaks apart with expansion, explosion flash,
	and loot shower particles.

	@param position Vector3
	@param lootDollars number
	@param lootStars number
]]
local function _playDefeatSequence(position: Vector3, lootDollars: number, lootStars: number)
	if not bossModel then return end

	-- Collect all visible parts for breakup animation
	local allParts: { BasePart } = {}
	if bodyPart and bodyPart.Parent then table.insert(allParts, bodyPart) end
	for _, wing in wingParts do
		if wing and wing.Parent then table.insert(allParts, wing) end
	end
	for _, turret in turretParts do
		if turret and turret.Parent then table.insert(allParts, turret) end
	end
	for _, accent in accentParts do
		if accent and accent.Parent then table.insert(allParts, accent) end
	end
	for _, wp in weakPointParts do
		if wp and wp.Parent then table.insert(allParts, wp) end
	end

	-- Break apart: each part tweens outward from center with random velocity
	for _, part in allParts do
		local direction = (part.Position - position)
		if direction.Magnitude < 0.1 then
			direction = Vector3.new(math.random() - 0.5, math.random(), math.random() - 0.5)
		end
		direction = direction.Unit

		local targetPos = part.Position + direction * (20 + math.random() * 15)
		local breakTween = TweenService:Create(part,
			TweenInfo.new(2.0, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ CFrame = CFrame.new(targetPos), Transparency = 1 }
		)
		breakTween:Play()
	end

	-- Large explosion flash at boss position
	local flash = Instance.new("Part")
	flash.Name = "DefeatFlash"
	flash.Anchored = true
	flash.CanCollide = false
	flash.Shape = Enum.PartType.Ball
	flash.Material = Enum.Material.Neon
	flash.Color = GOLD_LOOT
	flash.Transparency = 0
	flash.Size = Vector3.new(10, 10, 10)
	flash.CFrame = CFrame.new(position)
	flash.Parent = bossFolder

	local flashExpand = TweenService:Create(flash,
		TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(80, 80, 80), Transparency = 1 }
	)
	flashExpand:Play()
	Debris:AddItem(flash, 1.0)

	-- Loot shower: 20-30 small gold (Dollar) and cyan (Star) neon parts falling
	task.delay(0.5, function()
		local lootCount = 25
		for i = 1, lootCount do
			local isGold = (i <= math.floor(lootCount * 0.6)) -- 60% gold, 40% cyan
			local lootPart = Instance.new("Part")
			lootPart.Name = if isGold then "LootGold" else "LootStar"
			lootPart.Anchored = true
			lootPart.CanCollide = false
			lootPart.Size = Vector3.new(1.5, 1.5, 1.5)
			lootPart.Material = Enum.Material.Neon
			lootPart.Color = if isGold then GOLD_LOOT else CYAN_LOOT
			lootPart.Transparency = 0

			-- Start at boss position with random lateral offset
			local startOffset = Vector3.new(
				(math.random() - 0.5) * 30,
				math.random() * 10,
				(math.random() - 0.5) * 30
			)
			lootPart.CFrame = CFrame.new(position + startOffset)
			lootPart.Parent = bossFolder

			-- Fall with random drift and fade
			local fallTarget = lootPart.Position + Vector3.new(
				(math.random() - 0.5) * 10,
				-60,
				(math.random() - 0.5) * 10
			)

			local fallDuration = 2.0 + math.random() * 1.0
			local fallTween = TweenService:Create(lootPart,
				TweenInfo.new(fallDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ CFrame = CFrame.new(fallTarget), Transparency = 1 }
			)
			fallTween:Play()

			Debris:AddItem(lootPart, fallDuration + 0.5)
		end
	end)

	-- Screen flash: brief gold overlay
	task.spawn(function()
		local playerGui = game:GetService("Players").LocalPlayer
			and game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui")
		if not playerGui then return end

		local screenGui = Instance.new("ScreenGui")
		screenGui.Name = "BossDefeatFlash"
		screenGui.DisplayOrder = 200
		screenGui.IgnoreGuiInset = true
		screenGui.Parent = playerGui

		local flashFrame = Instance.new("Frame")
		flashFrame.Size = UDim2.new(1, 0, 1, 0)
		flashFrame.BackgroundColor3 = GOLD_LOOT
		flashFrame.BackgroundTransparency = 1
		flashFrame.BorderSizePixel = 0
		flashFrame.Parent = screenGui

		-- Flash in
		local flashIn = TweenService:Create(flashFrame,
			TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 0.4 }
		)
		flashIn:Play()

		task.delay(0.2, function()
			local flashOut = TweenService:Create(flashFrame,
				TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ BackgroundTransparency = 1 }
			)
			flashOut:Play()
		end)

		Debris:AddItem(screenGui, 1.0)
	end)

	-- Clean up boss model after effects
	task.delay(3.0, function()
		isActive = false
		currentPhase = "Idle"
		_hideBossModel()

		-- Reposition model to hidden location
		if bodyPart then
			bodyPart.CFrame = CFrame.new(0, -500, 0)
		end
	end)
end

----------------------------------------------------------------------
-- State Update Processing
----------------------------------------------------------------------

--[[
	_processBossStateUpdate: Handle BossStateUpdate remote from server.
	Updates boss model position, phase visuals, and weak point states.

	@param stateData table -- serialized boss state from BossService
]]
local function _processBossStateUpdate(stateData: any)
	if not stateData then return end

	local phase = stateData.phase
	local position = stateData.position

	if phase == "Entrance" then
		if not isActive then
			-- First time seeing boss: play entrance
			isActive = true
			currentPhase = "Entrance"
			_playEntranceSequence(position)
		end
		return
	end

	-- Check for phase transition
	if phase ~= currentPhase and phase ~= "Entrance" then
		local oldPhase = currentPhase
		currentPhase = phase

		if not isActive then
			-- Late join: show boss at position directly
			isActive = true
			_positionBossModel(position)
			_showBossModel()
		end

		if oldPhase == "Entrance" then
			-- Just finished entrance, show weak points
		elseif phase == "Phase2" or phase == "Phase3" then
			_playPhaseTransition(phase)
		end
	end

	-- Update weak point visuals
	if stateData.weakPoints then
		for _, wpData in stateData.weakPoints do
			_updateWeakPointVisuals(wpData.id, wpData.hp, wpData.maxHp, wpData.isActive, wpData.hp <= 0)
		end
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization during bootstrap.
	Creates the boss model and workspace folder. No yielding allowed.
]]
function BossController:OnInit()
	-- Create Boss folder in workspace
	local folder = workspace:FindFirstChild("Boss") :: Folder
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Boss"
		folder.Parent = workspace
	end
	bossFolder = folder

	-- Create boss model (hidden until needed)
	bossModel = _createBossModel()
	bossModel.Parent = folder

	-- Position far away (hidden)
	if bodyPart then
		bodyPart.CFrame = CFrame.new(0, -500, 0)
	end
end

--[[
	OnStart: Async startup after all controllers initialized.
	Connects remote event listeners for boss visuals.
]]
function BossController:OnStart()
	-- BossStateUpdate: periodic state sync from server (0.5s interval)
	local stateEvent = Net:RemoteEvent("BossStateUpdate")
	stateEvent.OnClientEvent:Connect(function(stateData: any)
		_processBossStateUpdate(stateData)
	end)

	-- BossAttack: attack telegraph visuals
	local attackEvent = Net:RemoteEvent("BossAttack")
	attackEvent.OnClientEvent:Connect(function(attackType: string, bossPosition: Vector3, targetPosition: Vector3, damage: number?)
		if attackType == "turret" then
			_playTurretTelegraph(bossPosition, targetPosition)
		elseif attackType == "missile" then
			_playMissileTelegraph(bossPosition, targetPosition)
		end
	end)

	-- BossWeakPointHit: hit feedback on weak points
	local wpHitEvent = Net:RemoteEvent("BossWeakPointHit")
	wpHitEvent.OnClientEvent:Connect(function(wpId: number, damage: number, currentHp: number, maxHp: number, destroyed: boolean?)
		if destroyed then
			_playWeakPointDestroyed(wpId)
		else
			_playWeakPointHitFlash(wpId)
			_updateWeakPointVisuals(wpId, currentHp, maxHp, true, false)
		end
	end)

	-- BossDefeated: defeat sequence
	local defeatedEvent = Net:RemoteEvent("BossDefeated")
	defeatedEvent.OnClientEvent:Connect(function(position: Vector3, lootDollars: number, lootStars: number)
		_playDefeatSequence(position, lootDollars, lootStars)
	end)

	-- Weak point glow pulse: pulsing brightness on active weak points
	RunService.RenderStepped:Connect(function(_dt: number)
		if not isActive then return end

		local t = os.clock()
		for id, glow in weakPointGlows do
			if glow.Enabled then
				-- Pulse between brightness 1 and 3
				glow.Brightness = 2 + math.sin(t * 3 + id * 1.5)
			end
		end
	end)
end

return BossController
