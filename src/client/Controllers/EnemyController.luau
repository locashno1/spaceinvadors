--!strict
--[[
	EnemyController.luau
	Client-side visual rendering system for enemies in Galactic Defenders.

	Pre-creates a pool of 60 enemy visual models on init. Claims models from pool
	when enemies spawn, configures appearance by type (Scout=red, Hunter=blue),
	and releases them back to pool on death with flash+fade effects.

	RenderStepped Lerp interpolation with framerate-normalized alpha provides
	smooth 60fps rendering from 10Hz server position snapshots. All active models
	are moved in a single workspace:BulkMoveTo() call per frame.

	Portal effects warn of incoming spawns. HP bars appear on hit and fade
	after 2.5 seconds. Hit flash changes accent color briefly.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: CMBT-02 (Scout visual), CMBT-03 (Hunter visual),
	              CMBT-08 (client rendering), CMBT-16 (buffer unpack)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Trove = require(ReplicatedStorage.Packages.Trove)
local Net = require(ReplicatedStorage.Packages.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------

local POOL_SIZE = 60
local LERP_SPEED = 0.15 -- Base interpolation speed at 60fps
local POSITION_SCALE = GameConfig.NETWORK.POSITION_SCALE
local BYTES_PER_ENEMY = GameConfig.NETWORK.BYTES_PER_ENEMY
local HP_BAR_FADE_TIME = 2.5 -- Seconds before HP bar fades after hit

-- Type-specific visual config
local TYPE_CONFIG = {
	Scout = {
		bodyColor = Color3.fromRGB(180, 40, 40),
		accentColor = Color3.fromRGB(255, 50, 50),
		wingColor = Color3.fromRGB(150, 35, 35),
		bodySize = Vector3.new(4, 2, 6),
		wingSize = Vector3.new(3, 0.5, 4),
		accentSize = Vector3.new(3.5, 0.3, 5.5),
	},
	Hunter = {
		bodyColor = Color3.fromRGB(50, 40, 180),
		accentColor = Color3.fromRGB(80, 50, 255),
		wingColor = Color3.fromRGB(45, 35, 150),
		bodySize = Vector3.new(5, 2.5, 7),
		wingSize = Vector3.new(3.5, 0.6, 4.5),
		accentSize = Vector3.new(4, 0.35, 6),
	},
}

----------------------------------------------------------------------
-- Type Definitions
----------------------------------------------------------------------

type ActiveModel = {
	model: Model,
	rootPart: BasePart,
	wingL: BasePart,
	wingR: BasePart,
	accentPart: BasePart,
	currentPosition: Vector3,
	targetPosition: Vector3,
	hpBar: BillboardGui?,
	hpFillFrame: Frame?,
	hpFadeThread: thread?,
	originalAccentColor: Color3,
	trove: any, -- Trove instance for per-enemy cleanup
}

----------------------------------------------------------------------
-- Module
----------------------------------------------------------------------

local EnemyController = {}

-- Pool of available enemy visual models
local pool: { Model } = {}

-- Active models indexed by enemy id
local activeModels: { [number]: ActiveModel } = {}

-- Enemies folder in workspace (created on init)
local enemiesFolder: Folder

----------------------------------------------------------------------
-- Model Creation
----------------------------------------------------------------------

--[[
	_createEnemyModel: Create a simple spaceship model from Parts.
	Body is the PrimaryPart. Wings and accent are attached via WeldConstraints
	so BulkMoveTo only needs to move the body part.

	@return Model, BasePart (body), BasePart (wingL), BasePart (wingR), BasePart (accent)
]]
local function _createEnemyModel(): (Model, BasePart, BasePart, BasePart, BasePart)
	local model = Instance.new("Model")
	model.Name = "EnemyVisual"

	-- Main body (root part, PrimaryPart)
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = false
	body.Size = Vector3.new(4, 2, 6)
	body.Material = Enum.Material.SmoothPlastic
	body.Color = Color3.fromRGB(180, 40, 40)
	body.Parent = model
	model.PrimaryPart = body

	-- Left wing
	local wingL = Instance.new("Part")
	wingL.Name = "WingL"
	wingL.Anchored = true
	wingL.CanCollide = false
	wingL.Size = Vector3.new(3, 0.5, 4)
	wingL.Material = Enum.Material.SmoothPlastic
	wingL.Color = Color3.fromRGB(150, 35, 35)
	wingL.CFrame = body.CFrame * CFrame.new(-3, 0, 0)
	wingL.Parent = model

	-- WeldConstraint: wingL to body
	local weldL = Instance.new("WeldConstraint")
	weldL.Part0 = body
	weldL.Part1 = wingL
	weldL.Parent = body

	-- Right wing
	local wingR = Instance.new("Part")
	wingR.Name = "WingR"
	wingR.Anchored = true
	wingR.CanCollide = false
	wingR.Size = Vector3.new(3, 0.5, 4)
	wingR.Material = Enum.Material.SmoothPlastic
	wingR.Color = Color3.fromRGB(150, 35, 35)
	wingR.CFrame = body.CFrame * CFrame.new(3, 0, 0)
	wingR.Parent = model

	-- WeldConstraint: wingR to body
	local weldR = Instance.new("WeldConstraint")
	weldR.Part0 = body
	weldR.Part1 = wingR
	weldR.Parent = body

	-- Neon accent strip (centered on body)
	local accent = Instance.new("Part")
	accent.Name = "Accent"
	accent.Anchored = true
	accent.CanCollide = false
	accent.Size = Vector3.new(3.5, 0.3, 5.5)
	accent.Material = Enum.Material.Neon
	accent.Color = Color3.fromRGB(255, 50, 50)
	accent.CFrame = body.CFrame
	accent.Parent = model

	-- WeldConstraint: accent to body
	local weldAccent = Instance.new("WeldConstraint")
	weldAccent.Part0 = body
	weldAccent.Part1 = accent
	weldAccent.Parent = body

	return model, body, wingL, wingR, accent
end

----------------------------------------------------------------------
-- Type Configuration
----------------------------------------------------------------------

--[[
	_configureForType: Set visual appearance based on enemy type.

	@param active ActiveModel
	@param enemyType string -- "Scout" or "Hunter"
]]
local function _configureForType(active: ActiveModel, enemyType: string)
	local config = TYPE_CONFIG[enemyType]
	if not config then
		config = TYPE_CONFIG.Scout -- Default fallback
	end

	active.rootPart.Color = config.bodyColor
	active.rootPart.Size = config.bodySize
	active.wingL.Color = config.wingColor
	active.wingL.Size = config.wingSize
	active.wingR.Color = config.wingColor
	active.wingR.Size = config.wingSize
	active.accentPart.Color = config.accentColor
	active.accentPart.Size = config.accentSize
	active.originalAccentColor = config.accentColor

	-- Reset transparency
	active.rootPart.Transparency = 0
	active.wingL.Transparency = 0
	active.wingR.Transparency = 0
	active.accentPart.Transparency = 0
end

----------------------------------------------------------------------
-- HP Bar
----------------------------------------------------------------------

--[[
	_createHPBar: Create a BillboardGui HP bar above the enemy.

	@param rootPart BasePart -- the enemy body part to attach to
	@return BillboardGui, Frame (fill frame)
]]
local function _createHPBar(rootPart: BasePart): (BillboardGui, Frame)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "HPBar"
	billboard.Size = UDim2.new(4, 0, 0.4, 0)
	billboard.StudsOffset = Vector3.new(0, 3, 0)
	billboard.AlwaysOnTop = false
	billboard.Adornee = rootPart
	billboard.Parent = rootPart

	-- Background (dark)
	local bgFrame = Instance.new("Frame")
	bgFrame.Name = "Background"
	bgFrame.Size = UDim2.new(1, 0, 1, 0)
	bgFrame.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
	bgFrame.BorderSizePixel = 0
	bgFrame.Parent = billboard

	-- HP fill (green -> red as HP drops)
	local fillFrame = Instance.new("Frame")
	fillFrame.Name = "Fill"
	fillFrame.Size = UDim2.new(1, 0, 1, 0)
	fillFrame.BackgroundColor3 = Color3.fromRGB(0, 200, 0)
	fillFrame.BorderSizePixel = 0
	fillFrame.Parent = bgFrame

	-- Start invisible (will show on first hit)
	billboard.Enabled = false

	return billboard, fillFrame
end

--[[
	_updateHPBar: Update the HP bar fill and color, show it, and schedule fade.

	@param active ActiveModel
	@param currentHp number
	@param maxHp number
]]
local function _updateHPBar(active: ActiveModel, currentHp: number, maxHp: number)
	-- Create HP bar lazily on first hit
	if not active.hpBar then
		local bar, fill = _createHPBar(active.rootPart)
		active.hpBar = bar
		active.hpFillFrame = fill
	end

	local hpBar = active.hpBar
	local fillFrame = active.hpFillFrame
	if not hpBar or not fillFrame then return end

	-- Calculate fill ratio
	local ratio = math.clamp(currentHp / math.max(maxHp, 1), 0, 1)

	-- Update fill width
	fillFrame.Size = UDim2.new(ratio, 0, 1, 0)

	-- Color transitions: green -> yellow -> red
	local fillColor: Color3
	if ratio > 0.5 then
		fillColor = Color3.fromRGB(0, 200, 0) -- Green
	elseif ratio > 0.25 then
		fillColor = Color3.fromRGB(255, 200, 0) -- Yellow
	else
		fillColor = Color3.fromRGB(255, 40, 40) -- Red
	end
	fillFrame.BackgroundColor3 = fillColor

	-- Show the HP bar
	hpBar.Enabled = true

	-- Cancel previous fade thread
	if active.hpFadeThread then
		task.cancel(active.hpFadeThread)
		active.hpFadeThread = nil
	end

	-- Schedule fade after HP_BAR_FADE_TIME
	active.hpFadeThread = task.delay(HP_BAR_FADE_TIME, function()
		if hpBar and hpBar.Parent then
			-- Fade out via transparency tween on the billboard
			hpBar.Enabled = false
		end
		active.hpFadeThread = nil
	end)
end

----------------------------------------------------------------------
-- Effects
----------------------------------------------------------------------

--[[
	_playPortalEffect: Show a neon portal disc at a position for a duration.
	Portal fades in, pulses, then fades out. Auto-cleans via Debris.

	@param position Vector3 -- portal center position
	@param duration number -- how long the portal lasts (seconds)
]]
local function _playPortalEffect(position: Vector3, duration: number)
	local portal = Instance.new("Part")
	portal.Name = "SpawnPortal"
	portal.Anchored = true
	portal.CanCollide = false
	portal.Size = Vector3.new(8, 0.5, 8)
	portal.Shape = Enum.PartType.Cylinder
	portal.Material = Enum.Material.Neon
	portal.Color = Color3.fromRGB(0, 220, 255)
	portal.Transparency = 1 -- Start invisible
	portal.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	portal.Parent = enemiesFolder

	-- Fade in (0.3s)
	local fadeIn = TweenService:Create(portal, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Transparency = 0.2,
	})
	fadeIn:Play()

	-- Pulse effect (scale between 0.8 and 1.2 of size)
	task.delay(0.3, function()
		if portal and portal.Parent then
			local pulseInfo = TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
			local pulse = TweenService:Create(portal, pulseInfo, {
				Size = Vector3.new(10, 0.6, 10),
			})
			pulse:Play()
		end
	end)

	-- Fade out before duration ends (last 0.4s)
	task.delay(math.max(0, duration - 0.4), function()
		if portal and portal.Parent then
			local fadeOut = TweenService:Create(portal, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Transparency = 1,
			})
			fadeOut:Play()
		end
	end)

	-- Auto-cleanup
	Debris:AddItem(portal, duration + 0.5)
end

--[[
	_playDeathEffect: Play death effect on an enemy model -- white flash then fade out.
	After effect completes, calls the cleanup callback.

	@param active ActiveModel
	@param onComplete function -- called when effect is done
]]
local function _playDeathEffect(active: ActiveModel, onComplete: () -> ())
	-- Flash all parts white for 0.1s
	local parts = { active.rootPart, active.wingL, active.wingR, active.accentPart }
	local originalColors: { Color3 } = {}

	for i, part in parts do
		originalColors[i] = part.Color
		part.Color = Color3.fromRGB(255, 255, 255)
	end

	-- After 0.1s, start fade out
	task.delay(0.1, function()
		-- Restore colors briefly so fade looks natural
		for i, part in parts do
			if part and part.Parent then
				part.Color = originalColors[i]
			end
		end

		-- Fade transparency to 1 over 0.3s
		for _, part in parts do
			if part and part.Parent then
				local tween = TweenService:Create(part, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
					Transparency = 1,
				})
				tween:Play()
			end
		end

		-- Clean up after fade completes
		task.delay(0.35, function()
			onComplete()
		end)
	end)
end

--[[
	_playHitFlash: Flash the accent part white briefly on hit.

	@param active ActiveModel
]]
local function _playHitFlash(active: ActiveModel)
	local accent = active.accentPart
	if not accent or not accent.Parent then return end

	-- Flash to white
	accent.Color = Color3.fromRGB(255, 255, 255)

	-- Return to original color after 0.15s via tween
	task.delay(0.05, function()
		if accent and accent.Parent then
			local tween = TweenService:Create(accent, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Color = active.originalAccentColor,
			})
			tween:Play()
		end
	end)
end

----------------------------------------------------------------------
-- Model Pool Management
----------------------------------------------------------------------

--[[
	_claimModel: Take a model from pool, configure it for a specific enemy type,
	and position it in the world.

	@param enemyId number
	@param enemyType string -- "Scout" or "Hunter"
	@param position Vector3
	@return ActiveModel?
]]
local function _claimModel(enemyId: number, enemyType: string, position: Vector3): ActiveModel?
	-- Check if already active (prevent duplicate)
	if activeModels[enemyId] then
		return activeModels[enemyId]
	end

	local model: Model?
	local body: BasePart
	local wingL: BasePart
	local wingR: BasePart
	local accent: BasePart

	if #pool > 0 then
		model = table.remove(pool) :: Model
		body = model.PrimaryPart :: BasePart
		wingL = model:FindFirstChild("WingL") :: BasePart
		wingR = model:FindFirstChild("WingR") :: BasePart
		accent = model:FindFirstChild("Accent") :: BasePart
	else
		-- Pool empty -- create a new model (fallback)
		model, body, wingL, wingR, accent = _createEnemyModel()
	end

	if not model then return nil end

	local active: ActiveModel = {
		model = model,
		rootPart = body,
		wingL = wingL,
		wingR = wingR,
		accentPart = accent,
		currentPosition = position,
		targetPosition = position,
		hpBar = nil,
		hpFillFrame = nil,
		hpFadeThread = nil,
		originalAccentColor = Color3.fromRGB(255, 50, 50),
		trove = Trove.new(),
	}

	-- Configure appearance for type
	_configureForType(active, enemyType)

	-- Position the model
	body.CFrame = CFrame.new(position)

	-- Parent to workspace
	model.Parent = enemiesFolder

	activeModels[enemyId] = active
	return active
end

--[[
	_releaseModel: Play death effect, then return model to pool.

	@param enemyId number
]]
local function _releaseModel(enemyId: number)
	local active = activeModels[enemyId]
	if not active then return end

	-- Remove from active immediately (prevent double release)
	activeModels[enemyId] = nil

	-- Cancel HP bar fade thread
	if active.hpFadeThread then
		task.cancel(active.hpFadeThread)
		active.hpFadeThread = nil
	end

	-- Play death effect, then return to pool
	_playDeathEffect(active, function()
		-- Clean up HP bar
		if active.hpBar then
			active.hpBar:Destroy()
			active.hpBar = nil
			active.hpFillFrame = nil
		end

		-- Clean trove
		if active.trove then
			active.trove:Clean()
		end

		-- Return model to pool
		local model = active.model
		if model then
			model.Parent = nil -- Unparent (hidden)
			table.insert(pool, model)
		end
	end)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization during bootstrap.
	Pre-creates the model pool and the Enemies workspace folder.
]]
function EnemyController:OnInit()
	-- Create Enemies folder in workspace
	enemiesFolder = workspace:FindFirstChild("Enemies") :: Folder
	if not enemiesFolder then
		enemiesFolder = Instance.new("Folder")
		enemiesFolder.Name = "Enemies"
		enemiesFolder.Parent = workspace
	end

	-- Pre-create model pool
	for _ = 1, POOL_SIZE do
		local model = _createEnemyModel()
		model.Parent = nil -- Hidden in pool
		table.insert(pool, model)
	end
end

--[[
	OnStart: Async startup after all controllers initialized.
	Connects remote event listeners and RenderStepped interpolation.
]]
function EnemyController:OnStart()
	--------------------------------------------------------------
	-- Remote event connections
	--------------------------------------------------------------

	-- EnemySpawned: create visual model (with optional portal delay)
	local spawnedEvent = Net:RemoteEvent("EnemySpawned")
	spawnedEvent.OnClientEvent:Connect(function(enemyId: number, enemyType: string, position: Vector3, spawnDelay: number?)
		if spawnDelay and spawnDelay > 0 then
			-- Show portal effect at spawn position
			_playPortalEffect(position, spawnDelay)

			-- Claim model after delay
			task.delay(spawnDelay, function()
				_claimModel(enemyId, enemyType, position)
			end)
		else
			-- No delay: claim model immediately
			_claimModel(enemyId, enemyType, position)
		end
	end)

	-- EnemyDied: play death effect and release model
	local diedEvent = Net:RemoteEvent("EnemyDied")
	diedEvent.OnClientEvent:Connect(function(enemyId: number)
		_releaseModel(enemyId)
	end)

	-- EnemyPositions: unpack buffer and update target positions
	-- Access the UnreliableRemoteEvent directly for position data
	local positionsEvent = ReplicatedStorage:WaitForChild("EnemyPositions", 10)
	if positionsEvent then
		positionsEvent.OnClientEvent:Connect(function(buf: buffer)
			local size = buffer.len(buf)
			local offset = 0

			while offset + BYTES_PER_ENEMY <= size do
				local id = buffer.readu16(buf, offset)
				local x = buffer.readi16(buf, offset + 2) / POSITION_SCALE
				local y = buffer.readi16(buf, offset + 4) / POSITION_SCALE
				local z = buffer.readi16(buf, offset + 6) / POSITION_SCALE
				offset += BYTES_PER_ENEMY

				-- Update target position for interpolation
				local active = activeModels[id]
				if active then
					active.targetPosition = Vector3.new(x, y, z)
				end
				-- If id not in activeModels, skip (spawn event may not have arrived yet)
			end
		end)
	else
		warn("[EnemyController] EnemyPositions remote not found within timeout")
	end

	-- EnemySnapshot: handle late-join model creation
	local snapshotEvent = Net:RemoteEvent("EnemySnapshot")
	snapshotEvent.OnClientEvent:Connect(function(snapshotData: { { id: number, enemyType: string, position: Vector3 } })
		for _, entry in snapshotData do
			-- Only create if not already active (no portal since they already exist)
			if not activeModels[entry.id] then
				_claimModel(entry.id, entry.enemyType, entry.position)
			end
		end
	end)

	-- EnemyHit: show HP bar and hit flash
	local hitEvent = Net:RemoteEvent("EnemyHit")
	hitEvent.OnClientEvent:Connect(function(enemyId: number, remainingHp: number, maxHp: number)
		local active = activeModels[enemyId]
		if active then
			_updateHPBar(active, remainingHp, maxHp)
			_playHitFlash(active)
		end
	end)

	--------------------------------------------------------------
	-- RenderStepped: Lerp interpolation + BulkMoveTo
	--------------------------------------------------------------
	RunService.RenderStepped:Connect(function(dt: number)
		local parts: { BasePart } = {}
		local cframes: { CFrame } = {}

		-- Framerate-normalized Lerp factor (Pitfall 2)
		local dtFactor = dt / (1 / 60)
		local alpha = math.clamp(LERP_SPEED * dtFactor, 0, 1)

		for _, active in activeModels do
			local current = active.currentPosition
			local target = active.targetPosition

			-- Lerp toward target position
			local newPos = current:Lerp(target, alpha)
			active.currentPosition = newPos

			-- Calculate look direction (toward target/movement direction)
			local lookDir = (target - newPos)
			if lookDir.Magnitude > 0.01 then
				lookDir = lookDir.Unit
			else
				-- Fallback: look toward base target
				lookDir = (GameConfig.BASE_TARGET - newPos)
				if lookDir.Magnitude > 0.01 then
					lookDir = lookDir.Unit
				else
					lookDir = Vector3.new(0, 0, -1) -- Default forward
				end
			end

			-- NaN guard (Pitfall: lookDir ~= lookDir means NaN)
			if lookDir ~= lookDir then
				continue
			end

			table.insert(parts, active.rootPart)
			table.insert(cframes, CFrame.lookAt(newPos, newPos + lookDir))
		end

		-- Batch move all enemy models in one call
		if #parts > 0 then
			workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return EnemyController
