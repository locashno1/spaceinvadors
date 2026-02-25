--!strict
--[[
	WeaponController.luau
	Client-side weapon system for Galactic Defenders.

	Manages all player-facing weapon interactions: hybrid fire modes
	(auto-fire on hold for fast weapons, single-shot on click for slow
	weapons), weapon switching via 1-2-3 keys / mobile buttons,
	client-predicted ammo with server correction, reload input
	(R key + auto-reload on empty), weapon-dependent recoil camera with
	Lerp recovery, and weapon-specific projectile visuals for all 7
	weapon types.

	ALL fire requests are sent to the server for authoritative validation.
	Client-side ammo is a prediction for responsive feel; AmmoUpdate from
	the server overwrites it on mismatch.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: WEAP-08
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Packages.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local WeaponController = {}

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

----------------------------------------------------------------------
-- Forward-declare CombatController reference (resolved in OnStart)
----------------------------------------------------------------------

local CombatController: any = nil

----------------------------------------------------------------------
-- Internal State
----------------------------------------------------------------------

-- Equipped weapon state
WeaponController._equippedSlot = 1 :: number
WeaponController._loadout = { "LaserPistol", nil, nil } :: { string? }
WeaponController._equippedWeaponId = "LaserPistol" :: string?

-- Ammo state (client-predicted)
WeaponController._currentAmmo = 20 :: number
WeaponController._maxAmmo = 20 :: number
WeaponController._isReloading = false :: boolean
WeaponController._reloadEndTime = 0 :: number

-- Fire state
WeaponController._isFireHeld = false :: boolean
WeaponController._lastClientFireTime = 0 :: number

-- Recoil state
WeaponController._recoilOffset = CFrame.identity :: CFrame
local RECOIL_RECOVERY_SPEED = 8 -- per second

-- Mobile weapon switch buttons
WeaponController._mobileGui = nil :: ScreenGui?
WeaponController._mobileButtons = {} :: { TextButton }

-- RenderStepped connection
WeaponController._renderConn = nil :: any

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization.
	Creates mobile weapon switch buttons and initializes state.
]]
function WeaponController:OnInit()
	self._equippedSlot = 1
	self._loadout = { GameConfig.LOADOUT.DEFAULT_SLOT_1, nil, nil }
	self._equippedWeaponId = GameConfig.LOADOUT.DEFAULT_SLOT_1
	self._isFireHeld = false
	self._isReloading = false
	self._recoilOffset = CFrame.identity
	self._lastClientFireTime = 0
	self._mobileButtons = {}

	-- Initialize ammo from default weapon stats
	local defaultStats = GameConfig.WEAPONS[self._equippedWeaponId :: string]
	if defaultStats then
		self._currentAmmo = defaultStats.magazineSize
		self._maxAmmo = defaultStats.magazineSize
	end

	-- Create mobile weapon switch UI
	self:_createMobileButtons()
end

--[[
	OnStart: Async startup after all controllers initialized.
	Connects input handlers, remote listeners, and the render loop.
]]
function WeaponController:OnStart()
	-- Resolve CombatController reference for alive state checking
	local ok, combatCtrl = pcall(function()
		return require(script.Parent:FindFirstChild("CombatController"))
	end)
	if ok and combatCtrl then
		CombatController = combatCtrl
	end

	----------------------------------------------------------------------
	-- Fire Input (InputBegan / InputEnded)
	----------------------------------------------------------------------

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end

		-- Fire input (mouse / touch)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			self._isFireHeld = true
			self:_tryFire()
			return
		end

		-- Weapon switching via number keys
		if input.KeyCode == Enum.KeyCode.One then
			self:_switchSlot(1)
			return
		elseif input.KeyCode == Enum.KeyCode.Two then
			self:_switchSlot(2)
			return
		elseif input.KeyCode == Enum.KeyCode.Three then
			self:_switchSlot(3)
			return
		end

		-- Reload via R key
		if input.KeyCode == Enum.KeyCode.R then
			self:_requestReload()
			return
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			self._isFireHeld = false
		end
	end)

	-- NOTE: Scroll wheel is reserved for camera zoom (built-in Roblox behavior).
	-- Weapon cycling is via 1-2-3 keys and mobile buttons only.

	----------------------------------------------------------------------
	-- Remote Event Listeners
	----------------------------------------------------------------------

	-- WeaponEquipped: server confirms weapon switch, provides ammo state
	local weaponEquippedRemote = Net:RemoteEvent("WeaponEquipped")
	weaponEquippedRemote.OnClientEvent:Connect(function(weaponId: string, currentAmmo: number, magazineSize: number)
		self._equippedWeaponId = weaponId
		self._currentAmmo = currentAmmo
		self._maxAmmo = magazineSize
		self._isReloading = false

		-- Find which slot this corresponds to
		for i, slotWeapon in self._loadout do
			if slotWeapon == weaponId then
				self._equippedSlot = i
				break
			end
		end

		-- Update mobile button highlights
		self:_updateMobileButtons()

		-- Apply weapon tier visual on equip
		task.defer(function()
			local character = LocalPlayer.Character
			if character then
				local weaponModel = character:FindFirstChild("WeaponModel") :: Model?
				if weaponModel then
					local tier = weaponModel:GetAttribute("UpgradeTier") or 0
					self:_applyWeaponTierVisual(weaponModel, tier)
				end
			end
		end)
	end)

	-- PurchaseResult: listen for successful upgrade to refresh weapon tier visual
	local purchaseResultRemote = Net:RemoteEvent("PurchaseResult")
	purchaseResultRemote.OnClientEvent:Connect(function(purchaseType: string, _weaponId: string, success: boolean, _message: string)
		if success and purchaseType == "upgrade" then
			-- Refresh weapon model tier visual after upgrade purchase
			task.defer(function()
				local character = LocalPlayer.Character
				if character then
					local weaponModel = character:FindFirstChild("WeaponModel") :: Model?
					if weaponModel then
						local tier = weaponModel:GetAttribute("UpgradeTier") or 0
						-- The server will update the model attribute shortly; wait briefly
						task.wait(0.2)
						if weaponModel and weaponModel.Parent then
							tier = weaponModel:GetAttribute("UpgradeTier") or tier
							self:_applyWeaponTierVisual(weaponModel, tier)
						end
					end
				end
			end)
		end
	end)

	-- AmmoUpdate: server sends authoritative ammo count (overwrite prediction)
	local ammoUpdateRemote = Net:RemoteEvent("AmmoUpdate")
	ammoUpdateRemote.OnClientEvent:Connect(function(currentAmmo: number, magazineSize: number)
		self._currentAmmo = currentAmmo
		self._maxAmmo = magazineSize
	end)

	-- ReloadStarted: server confirms reload has begun
	local reloadStartedRemote = Net:RemoteEvent("ReloadStarted")
	reloadStartedRemote.OnClientEvent:Connect(function(reloadTime: number, weaponId: string)
		self._isReloading = true
		self._reloadEndTime = os.clock() + reloadTime

		-- Trigger reload visual effect
		self:_renderReloadEffect(weaponId, reloadTime)
	end)

	-- ReloadCompleted: server confirms reload finished
	local reloadCompletedRemote = Net:RemoteEvent("ReloadCompleted")
	reloadCompletedRemote.OnClientEvent:Connect(function(magazineSize: number, _weaponId: string)
		self._isReloading = false
		self._currentAmmo = magazineSize
		self._maxAmmo = magazineSize
	end)

	-- WeaponFired: another player fired their weapon (render their projectile)
	local weaponFiredRemote = Net:RemoteEvent("WeaponFired")
	weaponFiredRemote.OnClientEvent:Connect(function(shooterPlayer: Player, weaponId: string, origin: Vector3, aimDir: Vector3, hitPoint: Vector3)
		-- Skip local player (already rendered on input for responsiveness)
		if shooterPlayer == LocalPlayer then
			return
		end

		-- Render other player's weapon projectile visual
		self:_renderProjectile(weaponId, origin, aimDir, hitPoint)
		self:_renderMuzzleFlash(weaponId, origin)
	end)

	----------------------------------------------------------------------
	-- Character lifecycle: clear fire state on death/removal
	----------------------------------------------------------------------

	LocalPlayer.CharacterAdded:Connect(function(_character: Model)
		-- Reset fire state on respawn
		self._isFireHeld = false
	end)

	if LocalPlayer.Character then
		-- Track existing character removal
		local character = LocalPlayer.Character
		character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(workspace) then
				self._isFireHeld = false
			end
		end)
	end

	----------------------------------------------------------------------
	-- RenderStepped: auto-fire loop + recoil recovery
	----------------------------------------------------------------------

	self._renderConn = RunService.RenderStepped:Connect(function(dt: number)
		-- Auto-fire loop for "auto" fire mode weapons
		if self._isFireHeld and self:_getFireMode() == "auto" then
			self:_tryFire()
		end

		-- Recoil recovery: Lerp offset back toward identity
		self:_updateRecoilRecovery(dt)
	end)
end

----------------------------------------------------------------------
-- Fire Logic
----------------------------------------------------------------------

--[[
	_tryFire: Attempt to fire the currently equipped weapon.
	Validates alive state, reload state, ammo, and fire rate cooldown.
	On success: decrements client ammo, sends FireWeapon remote,
	applies recoil, renders local projectile visual.
]]
function WeaponController:_tryFire()
	-- Check alive state via CombatController
	if CombatController and CombatController._isDead then
		self._isFireHeld = false
		return
	end

	-- Cannot fire while reloading
	if self._isReloading then
		return
	end

	-- Check equipped weapon exists
	local weaponId = self._equippedWeaponId
	if not weaponId then
		return
	end

	local stats = GameConfig.WEAPONS[weaponId]
	if not stats then
		return
	end

	-- Client-predicted ammo check
	if self._currentAmmo <= 0 then
		-- Auto-trigger reload on empty magazine
		self:_requestReload()
		return
	end

	-- Client-side fire rate cooldown
	local now = os.clock()
	if (now - self._lastClientFireTime) < stats.fireRate then
		return
	end
	self._lastClientFireTime = now

	-- Decrement client-predicted ammo
	self._currentAmmo -= 1

	-- Get aim direction from camera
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

	-- Determine muzzle origin for visuals
	local weaponModel = character:FindFirstChild("WeaponModel") :: Model?
	local muzzlePart: BasePart? = nil
	if weaponModel then
		muzzlePart = weaponModel:FindFirstChild("Muzzle") :: BasePart?
	end

	local origin: Vector3
	if muzzlePart then
		origin = muzzlePart.Position
	else
		-- Fallback: offset from root part
		origin = rootPart.Position + rootPart.CFrame:VectorToWorldSpace(Vector3.new(0, 0.5, -2))
	end

	-- Client-side raycast for visual endpoint
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.FilterDescendantsInstances = { character }

	local rayResult = workspace:Raycast(origin, aimDirection * stats.range, raycastParams)
	local hitPoint: Vector3
	if rayResult then
		hitPoint = rayResult.Position
	else
		hitPoint = origin + aimDirection * stats.range
	end

	-- Render local projectile visual immediately (responsive feel)
	self:_renderProjectile(weaponId, origin, aimDirection, hitPoint)

	-- Render muzzle flash
	self:_renderMuzzleFlash(weaponId, origin)

	-- Apply weapon-dependent recoil
	self:_applyRecoil(stats.recoilIntensity)

	-- Play weapon fire sound
	self:_playWeaponSound(weaponId)

	-- Auto-reload if ammo just hit 0
	if self._currentAmmo <= 0 then
		self:_requestReload()
	end
end

--[[
	_getFireMode: Returns the fire mode of the currently equipped weapon.
	@return string -- "semi" or "auto"
]]
function WeaponController:_getFireMode(): string
	local weaponId = self._equippedWeaponId
	if not weaponId then
		return "semi"
	end

	local stats = GameConfig.WEAPONS[weaponId]
	if not stats then
		return "semi"
	end

	return stats.fireMode or "semi"
end

----------------------------------------------------------------------
-- Weapon Switching
----------------------------------------------------------------------

--[[
	_switchSlot: Switch to a specific weapon slot (1-3).
	Only switches if slot has a weapon and differs from current.
	Sends SwitchWeaponSlot remote to server for authoritative switch.

	@param slotIndex number -- 1, 2, or 3
]]
function WeaponController:_switchSlot(slotIndex: number)
	-- Validate slot range
	if slotIndex < 1 or slotIndex > 3 then
		return
	end

	-- Check slot has a weapon in local loadout
	local targetWeapon = self._loadout[slotIndex]
	if not targetWeapon then
		return -- Empty slot
	end

	-- Don't switch to same slot
	if slotIndex == self._equippedSlot then
		return
	end

	-- Optimistic local update for instant feedback
	self._equippedSlot = slotIndex
	self._equippedWeaponId = targetWeapon
	self._isReloading = false -- Cancel client-side reload state
	self._isFireHeld = false -- Clear fire state on switch

	-- Update ammo from weapon stats (best guess until server confirms)
	local stats = GameConfig.WEAPONS[targetWeapon]
	if stats then
		self._maxAmmo = stats.magazineSize
		-- Note: actual current ammo will be set by WeaponEquipped remote
	end

	-- Update mobile button highlights
	self:_updateMobileButtons()

	-- Send to server
	local switchRemote = Net:RemoteEvent("SwitchWeaponSlot")
	switchRemote:FireServer(slotIndex)
end

--[[
	_cycleSlot: Cycle through non-empty weapon slots.
	Scroll up = next slot, scroll down = previous slot. Wraps around.

	@param direction number -- positive = next, negative = previous
]]
function WeaponController:_cycleSlot(direction: number)
	local currentSlot = self._equippedSlot
	local step = if direction > 0 then 1 else -1

	-- Search through slots wrapping around
	for _ = 1, 3 do
		currentSlot = ((currentSlot - 1 + step) % 3) + 1
		if self._loadout[currentSlot] then
			self:_switchSlot(currentSlot)
			return
		end
	end
end

----------------------------------------------------------------------
-- Reload
----------------------------------------------------------------------

--[[
	_requestReload: Request a reload for the currently equipped weapon.
	Sets local reloading state optimistically and sends RequestReload remote.
]]
function WeaponController:_requestReload()
	-- Cannot reload while already reloading
	if self._isReloading then
		return
	end

	-- Check if weapon exists
	local weaponId = self._equippedWeaponId
	if not weaponId then
		return
	end

	local stats = GameConfig.WEAPONS[weaponId]
	if not stats then
		return
	end

	-- Don't reload if already full
	if self._currentAmmo >= stats.magazineSize then
		return
	end

	-- Set local reload state optimistically
	self._isReloading = true

	-- Send to server
	local reloadRemote = Net:RemoteEvent("RequestReload")
	reloadRemote:FireServer()
end

----------------------------------------------------------------------
-- Recoil Camera
----------------------------------------------------------------------

--[[
	_applyRecoil: Apply weapon-dependent recoil to the camera offset.
	Upward pitch kick + random horizontal yaw wobble.

	@param intensity number -- recoilIntensity from weapon stats (0-1)
]]
function WeaponController:_applyRecoil(intensity: number)
	local pitchKick = math.rad(intensity * 2.5) -- upward kick
	local yawWobble = math.rad((math.random() - 0.5) * intensity * 1.5) -- random horizontal
	self._recoilOffset = self._recoilOffset * CFrame.Angles(-pitchKick, yawWobble, 0)
end

--[[
	_updateRecoilRecovery: Lerp recoil offset back toward identity.
	Apply the current recoil offset to the camera CFrame.

	@param dt number -- delta time from RenderStepped
]]
function WeaponController:_updateRecoilRecovery(dt: number)
	-- Lerp recoil toward identity
	self._recoilOffset = self._recoilOffset:Lerp(CFrame.identity, math.min(1, RECOIL_RECOVERY_SPEED * dt))

	-- Apply recoil offset to camera
	if Camera then
		Camera.CFrame = Camera.CFrame * self._recoilOffset
	end
end

----------------------------------------------------------------------
-- Audio
----------------------------------------------------------------------

--[[
	_playWeaponSound: Play the weapon fire sound via AudioService.
	AudioService handles placeholder guard (soundId ~= rbxassetid://0).

	@param weaponId string -- weapon ID for sound lookup
]]
function WeaponController:_playWeaponSound(_weaponId: string)
	-- Audio is server-side (AudioService). The server's WeaponFired broadcast
	-- triggers AudioService:PlaySFX. Client does not play audio directly.
	-- This is a placeholder for future client-side audio if needed.
end

----------------------------------------------------------------------
-- Mobile Weapon Switch Buttons
----------------------------------------------------------------------

--[[
	_createMobileButtons: Create 3 TextButtons in a horizontal layout at
	bottom-left of screen for mobile weapon switching.
	Size 50x50, labeled "1" "2" "3". Active slot highlighted with weapon
	accent color. Empty slots greyed out.
]]
function WeaponController:_createMobileButtons()
	-- Only show on mobile/touch devices
	if not UserInputService.TouchEnabled then
		return
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "WeaponSwitchGui"
	gui.IgnoreGuiInset = false
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 10)

	self._mobileGui = gui

	for i = 1, 3 do
		local button = Instance.new("TextButton")
		button.Name = "Slot" .. i
		button.Size = UDim2.new(0, 50, 0, 50)
		button.Position = UDim2.new(0, 10 + (i - 1) * 60, 1, -70)
		button.BackgroundColor3 = Color3.fromRGB(40, 35, 55)
		button.BorderSizePixel = 0
		button.Text = tostring(i)
		button.TextColor3 = Color3.fromRGB(200, 200, 200)
		button.TextScaled = true
		button.Font = Enum.Font.Code
		button.Parent = gui

		-- Rounded corners
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = button

		-- Border stroke for slot visibility
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(80, 70, 100)
		stroke.Thickness = 2
		stroke.Parent = button

		-- Connect tap handler
		button.Activated:Connect(function()
			self:_switchSlot(i)
		end)

		self._mobileButtons[i] = button
	end

	-- Initial highlight update
	self:_updateMobileButtons()
end

--[[
	_updateMobileButtons: Update mobile button appearance to reflect
	current equipped slot and loadout state.
]]
function WeaponController:_updateMobileButtons()
	for i, button in self._mobileButtons do
		local weaponId = self._loadout[i]
		local stroke = button:FindFirstChildOfClass("UIStroke")

		if weaponId then
			local stats = GameConfig.WEAPONS[weaponId]
			if i == self._equippedSlot then
				-- Active slot: highlight with weapon accent color
				local accentColor = if stats then stats.accentColor else Color3.fromRGB(0, 220, 255)
				button.BackgroundColor3 = Color3.fromRGB(60, 55, 75)
				button.TextColor3 = Color3.fromRGB(255, 255, 255)
				if stroke then
					stroke.Color = accentColor
					stroke.Thickness = 3
				end
			else
				-- Inactive slot with weapon: normal appearance
				button.BackgroundColor3 = Color3.fromRGB(40, 35, 55)
				button.TextColor3 = Color3.fromRGB(200, 200, 200)
				if stroke then
					stroke.Color = Color3.fromRGB(80, 70, 100)
					stroke.Thickness = 2
				end
			end
		else
			-- Empty slot: greyed out
			button.BackgroundColor3 = Color3.fromRGB(25, 22, 35)
			button.TextColor3 = Color3.fromRGB(80, 80, 80)
			if stroke then
				stroke.Color = Color3.fromRGB(50, 45, 65)
				stroke.Thickness = 1
			end
		end
	end
end

----------------------------------------------------------------------
-- Projectile Visuals: Dispatch
----------------------------------------------------------------------

--[[
	_renderProjectile: Dispatch to weapon-specific projectile visual
	based on the weapon's hitType stat.

	@param weaponId string -- weapon ID for visual lookup
	@param origin Vector3 -- muzzle position
	@param aimDir Vector3 -- aim direction
	@param hitPoint Vector3 -- impact position
]]
function WeaponController:_renderProjectile(weaponId: string, origin: Vector3, _aimDir: Vector3, hitPoint: Vector3)
	local stats = GameConfig.WEAPONS[weaponId]
	if not stats then
		return
	end

	local hitType = stats.hitType

	if weaponId == "LaserPistol" then
		self:_renderLaserPistolBeam(origin, hitPoint, stats)
	elseif weaponId == "PlasmaRifle" then
		self:_renderPlasmaOrb(origin, hitPoint, stats)
	elseif weaponId == "GatlingLaser" then
		self:_renderGatlingBurst(origin, hitPoint, stats)
	elseif weaponId == "RocketLauncher" then
		self:_renderRocket(origin, hitPoint, stats)
	elseif weaponId == "Railgun" then
		self:_renderRailgunBeam(origin, hitPoint, stats)
	elseif weaponId == "EMPBlaster" then
		self:_renderEMPProjectile(origin, hitPoint, stats)
	elseif weaponId == "FrostRay" then
		self:_renderFrostBeam(origin, hitPoint, stats)
	else
		-- Fallback: generic laser beam
		self:_renderLaserPistolBeam(origin, hitPoint, stats)
	end
end

----------------------------------------------------------------------
-- Projectile Visuals: Laser Pistol (thin cyan beam)
----------------------------------------------------------------------

function WeaponController:_renderLaserPistolBeam(origin: Vector3, hitPoint: Vector3, stats: any)
	local distance = (hitPoint - origin).Magnitude
	if distance < 0.1 then
		return
	end

	local midPoint = (origin + hitPoint) / 2
	local beamCFrame = CFrame.lookAt(midPoint, hitPoint)

	local beam = Instance.new("Part")
	beam.Name = "LaserBeam"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.Material = Enum.Material.Neon
	beam.Color = stats.projectileColor
	beam.Size = Vector3.new(stats.projectileSize, stats.projectileSize, distance)
	beam.CFrame = beamCFrame
	beam.Transparency = 0
	beam.CastShadow = false
	beam.Parent = workspace

	local light = Instance.new("PointLight")
	light.Color = stats.projectileColor
	light.Brightness = 2
	light.Range = 6
	light.Shadows = false
	light.Parent = beam

	-- Fade out over 0.15s
	local tweenInfo = TweenInfo.new(0.15, Enum.EasingStyle.Linear)
	TweenService:Create(beam, tweenInfo, { Transparency = 1 }):Play()
	TweenService:Create(light, tweenInfo, { Brightness = 0 }):Play()

	Debris:AddItem(beam, 0.3)
end

----------------------------------------------------------------------
-- Projectile Visuals: Plasma Rifle (glowing purple orb)
----------------------------------------------------------------------

function WeaponController:_renderPlasmaOrb(origin: Vector3, hitPoint: Vector3, stats: any)
	local distance = (hitPoint - origin).Magnitude
	if distance < 0.1 then
		return
	end

	local orb = Instance.new("Part")
	orb.Name = "PlasmaOrb"
	orb.Anchored = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.Material = Enum.Material.Neon
	orb.Color = stats.projectileColor
	orb.Size = Vector3.new(stats.projectileSize, stats.projectileSize, stats.projectileSize)
	orb.Shape = Enum.PartType.Ball
	orb.CFrame = CFrame.new(origin)
	orb.Transparency = 0
	orb.CastShadow = false
	orb.Parent = workspace

	local light = Instance.new("PointLight")
	light.Color = stats.projectileColor
	light.Brightness = 2
	light.Range = 6
	light.Shadows = false
	light.Parent = orb

	-- Tween position from origin to hitPoint quickly (0.1s)
	local travelTime = math.clamp(distance / 800, 0.05, 0.15)
	local moveTween = TweenService:Create(orb, TweenInfo.new(travelTime, Enum.EasingStyle.Linear), {
		CFrame = CFrame.new(hitPoint),
	})
	moveTween:Play()

	-- Fade after arrival
	moveTween.Completed:Connect(function()
		TweenService:Create(orb, TweenInfo.new(0.1, Enum.EasingStyle.Linear), {
			Transparency = 1,
		}):Play()
		TweenService:Create(light, TweenInfo.new(0.1, Enum.EasingStyle.Linear), {
			Brightness = 0,
		}):Play()
	end)

	Debris:AddItem(orb, travelTime + 0.3)
end

----------------------------------------------------------------------
-- Projectile Visuals: Gatling Laser (short rapid gold bursts)
----------------------------------------------------------------------

function WeaponController:_renderGatlingBurst(origin: Vector3, hitPoint: Vector3, stats: any)
	local distance = (hitPoint - origin).Magnitude
	if distance < 0.1 then
		return
	end

	local midPoint = (origin + hitPoint) / 2
	local beamCFrame = CFrame.lookAt(midPoint, hitPoint)

	local beam = Instance.new("Part")
	beam.Name = "GatlingBurst"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.Material = Enum.Material.Neon
	beam.Color = stats.projectileColor
	beam.Size = Vector3.new(stats.projectileSize, stats.projectileSize, distance)
	beam.CFrame = beamCFrame
	beam.Transparency = 0
	beam.CastShadow = false
	beam.Parent = workspace

	-- Very fast fade (0.08s) for rapid fire stream look
	local tweenInfo = TweenInfo.new(0.08, Enum.EasingStyle.Linear)
	TweenService:Create(beam, tweenInfo, { Transparency = 1 }):Play()

	Debris:AddItem(beam, 0.15)
end

----------------------------------------------------------------------
-- Projectile Visuals: Rocket Launcher (flying rocket + explosion)
----------------------------------------------------------------------

function WeaponController:_renderRocket(origin: Vector3, hitPoint: Vector3, stats: any)
	local distance = (hitPoint - origin).Magnitude
	if distance < 0.1 then
		return
	end

	-- Create rocket body
	local rocket = Instance.new("Part")
	rocket.Name = "Rocket"
	rocket.Anchored = true
	rocket.CanCollide = false
	rocket.CanQuery = false
	rocket.CanTouch = false
	rocket.Material = Enum.Material.Neon
	rocket.Color = stats.projectileColor
	rocket.Size = Vector3.new(stats.projectileSize, stats.projectileSize, stats.projectileSize * 2)
	rocket.CFrame = CFrame.lookAt(origin, hitPoint)
	rocket.Transparency = 0
	rocket.CastShadow = false
	rocket.Parent = workspace

	local rocketLight = Instance.new("PointLight")
	rocketLight.Color = stats.projectileColor
	rocketLight.Brightness = 3
	rocketLight.Range = 8
	rocketLight.Shadows = false
	rocketLight.Parent = rocket

	-- Calculate travel time from projectile speed
	local projectileSpeed = stats.projectileSpeed or 120
	local travelTime = math.clamp(distance / projectileSpeed, 0.05, 2.0)

	-- Tween rocket from origin to hitPoint
	local moveTween = TweenService:Create(rocket, TweenInfo.new(travelTime, Enum.EasingStyle.Linear), {
		CFrame = CFrame.lookAt(hitPoint, hitPoint + (hitPoint - origin).Unit),
	})
	moveTween:Play()

	-- On arrival: create explosion visual
	moveTween.Completed:Connect(function()
		-- Destroy rocket
		rocket:Destroy()

		-- Create explosion sphere
		local aoeRadius = stats.aoeRadius or 12
		local explosion = Instance.new("Part")
		explosion.Name = "Explosion"
		explosion.Anchored = true
		explosion.CanCollide = false
		explosion.CanQuery = false
		explosion.CanTouch = false
		explosion.Material = Enum.Material.Neon
		explosion.Color = stats.projectileColor
		explosion.Shape = Enum.PartType.Ball
		explosion.Size = Vector3.new(2, 2, 2) -- starts small
		explosion.CFrame = CFrame.new(hitPoint)
		explosion.Transparency = 0.3
		explosion.CastShadow = false
		explosion.Parent = workspace

		local explosionLight = Instance.new("PointLight")
		explosionLight.Color = stats.projectileColor
		explosionLight.Brightness = 5
		explosionLight.Range = aoeRadius * 2
		explosionLight.Shadows = false
		explosionLight.Parent = explosion

		-- Expand + fade over 0.3s
		local expandSize = aoeRadius * 2
		local expandTween = TweenService:Create(explosion, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(expandSize, expandSize, expandSize),
			Transparency = 1,
		})
		expandTween:Play()

		TweenService:Create(explosionLight, TweenInfo.new(0.3, Enum.EasingStyle.Linear), {
			Brightness = 0,
		}):Play()

		Debris:AddItem(explosion, 0.5)
	end)

	-- Safety cleanup for rocket in case tween doesn't fire
	Debris:AddItem(rocket, travelTime + 0.5)
end

----------------------------------------------------------------------
-- Projectile Visuals: Railgun (thick electric-blue beam)
----------------------------------------------------------------------

function WeaponController:_renderRailgunBeam(origin: Vector3, hitPoint: Vector3, stats: any)
	local distance = (hitPoint - origin).Magnitude
	if distance < 0.1 then
		return
	end

	local midPoint = (origin + hitPoint) / 2
	-- Slight random offset for "lightning" feel
	local offsetX = (math.random() - 0.5) * 0.3
	local offsetY = (math.random() - 0.5) * 0.3
	local beamCFrame = CFrame.lookAt(midPoint + Vector3.new(offsetX, offsetY, 0), hitPoint)

	local beam = Instance.new("Part")
	beam.Name = "RailgunBeam"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.Material = Enum.Material.Neon
	beam.Color = stats.projectileColor
	beam.Size = Vector3.new(stats.projectileSize, stats.projectileSize, distance)
	beam.CFrame = beamCFrame
	beam.Transparency = 0
	beam.CastShadow = false
	beam.Parent = workspace

	-- Intense flash at muzzle
	local muzzleFlash = Instance.new("PointLight")
	muzzleFlash.Color = stats.projectileColor
	muzzleFlash.Brightness = 4
	muzzleFlash.Range = 10
	muzzleFlash.Shadows = false
	muzzleFlash.Parent = beam

	-- Linger slightly longer for visual impact (0.25s fade)
	local tweenInfo = TweenInfo.new(0.25, Enum.EasingStyle.Linear)
	TweenService:Create(beam, tweenInfo, { Transparency = 1 }):Play()
	TweenService:Create(muzzleFlash, tweenInfo, { Brightness = 0 }):Play()

	Debris:AddItem(beam, 0.4)
end

----------------------------------------------------------------------
-- Projectile Visuals: EMP Blaster (green orb + pulse ring on impact)
----------------------------------------------------------------------

function WeaponController:_renderEMPProjectile(origin: Vector3, hitPoint: Vector3, stats: any)
	local distance = (hitPoint - origin).Magnitude
	if distance < 0.1 then
		return
	end

	-- Small green projectile orb traveling to hitPoint
	local orb = Instance.new("Part")
	orb.Name = "EMPOrb"
	orb.Anchored = true
	orb.CanCollide = false
	orb.CanQuery = false
	orb.CanTouch = false
	orb.Material = Enum.Material.Neon
	orb.Color = stats.projectileColor
	orb.Size = Vector3.new(stats.projectileSize, stats.projectileSize, stats.projectileSize)
	orb.Shape = Enum.PartType.Ball
	orb.CFrame = CFrame.new(origin)
	orb.Transparency = 0
	orb.CastShadow = false
	orb.Parent = workspace

	local orbLight = Instance.new("PointLight")
	orbLight.Color = stats.projectileColor
	orbLight.Brightness = 2
	orbLight.Range = 4
	orbLight.Shadows = false
	orbLight.Parent = orb

	-- Travel to hitPoint
	local travelTime = math.clamp(distance / 600, 0.05, 0.2)
	local moveTween = TweenService:Create(orb, TweenInfo.new(travelTime, Enum.EasingStyle.Linear), {
		CFrame = CFrame.new(hitPoint),
	})
	moveTween:Play()

	-- On impact: create expanding pulse ring
	moveTween.Completed:Connect(function()
		orb:Destroy()

		local empRadius = stats.empRadius or 8

		-- Expanding ring (cylinder as a ring)
		local ring = Instance.new("Part")
		ring.Name = "EMPRing"
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.Material = Enum.Material.Neon
		ring.Color = stats.projectileColor
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.3, 1, 1) -- thin disc, starts small
		ring.CFrame = CFrame.new(hitPoint) * CFrame.Angles(0, 0, math.rad(90))
		ring.Transparency = 0.2
		ring.CastShadow = false
		ring.Parent = workspace

		local ringLight = Instance.new("PointLight")
		ringLight.Color = stats.projectileColor
		ringLight.Brightness = 3
		ringLight.Range = empRadius * 2
		ringLight.Shadows = false
		ringLight.Parent = ring

		-- Expand ring to empRadius diameter over 0.3s then fade
		local expandDiameter = empRadius * 2
		TweenService:Create(ring, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(0.3, expandDiameter, expandDiameter),
			Transparency = 1,
		}):Play()

		TweenService:Create(ringLight, TweenInfo.new(0.3, Enum.EasingStyle.Linear), {
			Brightness = 0,
		}):Play()

		Debris:AddItem(ring, 0.5)
	end)

	Debris:AddItem(orb, travelTime + 0.5)
end

----------------------------------------------------------------------
-- Projectile Visuals: Frost Ray (ice-blue crystal beam + sparkles)
----------------------------------------------------------------------

function WeaponController:_renderFrostBeam(origin: Vector3, hitPoint: Vector3, stats: any)
	local distance = (hitPoint - origin).Magnitude
	if distance < 0.1 then
		return
	end

	local midPoint = (origin + hitPoint) / 2
	local beamCFrame = CFrame.lookAt(midPoint, hitPoint)

	local beam = Instance.new("Part")
	beam.Name = "FrostBeam"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.Material = Enum.Material.Neon
	beam.Color = stats.projectileColor
	beam.Size = Vector3.new(stats.projectileSize, stats.projectileSize, distance)
	beam.CFrame = beamCFrame
	beam.Transparency = 0
	beam.CastShadow = false
	beam.Parent = workspace

	-- Frost beam fades slightly slower than gatling for overlap (continuous look)
	local tweenInfo = TweenInfo.new(0.12, Enum.EasingStyle.Linear)
	TweenService:Create(beam, tweenInfo, { Transparency = 1 }):Play()

	-- Add small sparkle particles along the beam path for ice crystal feel
	local sparkleCount = math.clamp(math.floor(distance / 20), 1, 5)
	for i = 1, sparkleCount do
		local t = i / (sparkleCount + 1)
		local sparklePos = origin + (hitPoint - origin) * t
		sparklePos = sparklePos + Vector3.new(
			(math.random() - 0.5) * 1.5,
			(math.random() - 0.5) * 1.5,
			(math.random() - 0.5) * 1.5
		)

		local sparkle = Instance.new("Part")
		sparkle.Name = "IceSparkle"
		sparkle.Anchored = true
		sparkle.CanCollide = false
		sparkle.CanQuery = false
		sparkle.CanTouch = false
		sparkle.Material = Enum.Material.Neon
		sparkle.Color = Color3.fromRGB(200, 240, 255)
		sparkle.Size = Vector3.new(0.1, 0.1, 0.1)
		sparkle.CFrame = CFrame.new(sparklePos)
		sparkle.Transparency = 0.3
		sparkle.CastShadow = false
		sparkle.Parent = workspace

		-- Fade sparkle quickly
		TweenService:Create(sparkle, TweenInfo.new(0.15, Enum.EasingStyle.Linear), {
			Transparency = 1,
			Size = Vector3.new(0.05, 0.05, 0.05),
		}):Play()

		Debris:AddItem(sparkle, 0.25)
	end

	Debris:AddItem(beam, 0.2)
end

----------------------------------------------------------------------
-- Muzzle Flash
----------------------------------------------------------------------

--[[
	_renderMuzzleFlash: Create a brief bright flash at the weapon muzzle.
	Size varies by weapon class. Neon material with weapon's projectile color.

	@param weaponId string -- weapon ID for flash color/size
	@param muzzlePos Vector3 -- position of the muzzle
]]
function WeaponController:_renderMuzzleFlash(weaponId: string, muzzlePos: Vector3)
	local stats = GameConfig.WEAPONS[weaponId]
	if not stats then
		return
	end

	-- Larger flash for heavy weapons (Rocket, Railgun)
	local flashSize = 0.3
	if weaponId == "RocketLauncher" or weaponId == "Railgun" then
		flashSize = 0.6
	elseif weaponId == "GatlingLaser" then
		flashSize = 0.2
	end

	local flash = Instance.new("Part")
	flash.Name = "MuzzleFlash"
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.Material = Enum.Material.Neon
	flash.Color = stats.projectileColor
	flash.Size = Vector3.new(flashSize, flashSize, flashSize)
	flash.CFrame = CFrame.new(muzzlePos)
	flash.Transparency = 0
	flash.CastShadow = false
	flash.Parent = workspace

	-- Brief PointLight burst
	local light = Instance.new("PointLight")
	light.Color = stats.projectileColor
	light.Brightness = 2
	light.Range = 4
	light.Shadows = false
	light.Parent = flash

	-- Shrink + fade over 0.1s
	local tweenInfo = TweenInfo.new(0.1, Enum.EasingStyle.Linear)
	TweenService:Create(flash, tweenInfo, {
		Size = Vector3.new(0.05, 0.05, 0.05),
		Transparency = 1,
	}):Play()
	TweenService:Create(light, tweenInfo, { Brightness = 0 }):Play()

	Debris:AddItem(flash, 0.2)
end

----------------------------------------------------------------------
-- Reload Visual Effect
----------------------------------------------------------------------

--[[
	_renderReloadEffect: Play the energy cell swap visual on the weapon model.
	Old cell ejects outward, new cell inserts with glow.

	@param weaponId string -- weapon ID for accent color
	@param reloadTime number -- total reload duration
]]
function WeaponController:_renderReloadEffect(weaponId: string, reloadTime: number)
	local stats = GameConfig.WEAPONS[weaponId]
	if not stats then
		return
	end

	local character = LocalPlayer.Character
	if not character then
		return
	end

	local weaponModel = character:FindFirstChild("WeaponModel") :: Model?
	if not weaponModel then
		return
	end

	local accent = weaponModel:FindFirstChild("Accent") :: BasePart?
	if not accent then
		return
	end

	local accentColor = stats.accentColor

	-- Phase 1: Eject old energy cell (outward offset over 0.2s, fading out)
	local oldCell = Instance.new("Part")
	oldCell.Name = "OldCell"
	oldCell.Anchored = true
	oldCell.CanCollide = false
	oldCell.CanQuery = false
	oldCell.CanTouch = false
	oldCell.Material = Enum.Material.Neon
	oldCell.Color = accentColor
	oldCell.Size = Vector3.new(0.2, 0.2, 0.3)
	oldCell.CFrame = accent.CFrame
	oldCell.Transparency = 0
	oldCell.CastShadow = false
	oldCell.Parent = workspace

	local ejectTarget = accent.CFrame * CFrame.new(0, -0.5, 0)
	TweenService:Create(oldCell, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = ejectTarget,
		Transparency = 1,
	}):Play()

	Debris:AddItem(oldCell, 0.3)

	-- Phase 2: After brief pause, insert new cell (from offset inward, fading in)
	local insertDelay = math.min(reloadTime * 0.6, reloadTime - 0.3)
	task.delay(insertDelay, function()
		-- Safety check: still alive and weapon exists
		if not character or not character:IsDescendantOf(workspace) then
			return
		end
		local wpnModel = character:FindFirstChild("WeaponModel") :: Model?
		if not wpnModel then
			return
		end
		local wpnAccent = wpnModel:FindFirstChild("Accent") :: BasePart?
		if not wpnAccent then
			return
		end

		local newCell = Instance.new("Part")
		newCell.Name = "NewCell"
		newCell.Anchored = true
		newCell.CanCollide = false
		newCell.CanQuery = false
		newCell.CanTouch = false
		newCell.Material = Enum.Material.Neon
		newCell.Color = accentColor
		newCell.Size = Vector3.new(0.2, 0.2, 0.3)
		newCell.CFrame = wpnAccent.CFrame * CFrame.new(0, -0.5, 0)
		newCell.Transparency = 0.8
		newCell.CastShadow = false
		newCell.Parent = workspace

		-- Glow during insertion
		local insertLight = Instance.new("PointLight")
		insertLight.Color = accentColor
		insertLight.Brightness = 2
		insertLight.Range = 3
		insertLight.Shadows = false
		insertLight.Parent = newCell

		TweenService:Create(newCell, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			CFrame = wpnAccent.CFrame,
			Transparency = 1,
		}):Play()

		TweenService:Create(insertLight, TweenInfo.new(0.2, Enum.EasingStyle.Linear), {
			Brightness = 0,
		}):Play()

		Debris:AddItem(newCell, 0.4)
	end)
end

----------------------------------------------------------------------
-- Weapon Tier Visuals
----------------------------------------------------------------------

--[[
	_applyWeaponTierVisual: Apply visual changes to weapon model based on upgrade tier.
	Tier 0 (base): no change, default weapon appearance
	Tier 1 (any stat at 1+): subtle neon glow, slight cyan tint
	Tier 2 (any stat at 2+): stronger glow, electric blue shift
	Tier 3 (any stat at 3+): maximum glow, gold neon accents

	@param weaponModel Model -- the weapon model to modify
	@param tier number -- display tier (0-3), max of all stat upgrades
]]
function WeaponController:_applyWeaponTierVisual(weaponModel: Model, tier: number)
	if not weaponModel or not weaponModel.Parent then
		return
	end

	local accent = weaponModel:FindFirstChild("Accent") :: BasePart?
	local handle = weaponModel:FindFirstChild("Handle") :: BasePart?

	-- Tier 0: default appearance (no modification needed)
	if tier <= 0 then
		return
	end

	-- Tier-based visual scheme
	local tierColor: Color3
	local tierBrightness: number
	local tierRange: number

	if tier == 1 then
		-- Tier 1: subtle cyan glow
		tierColor = Color3.fromRGB(0, 220, 255)
		tierBrightness = 1.0
		tierRange = 6
	elseif tier == 2 then
		-- Tier 2: electric blue shift, stronger glow
		tierColor = Color3.fromRGB(50, 120, 255)
		tierBrightness = 1.8
		tierRange = 8
	else
		-- Tier 3: gold neon accents, maximum glow
		tierColor = Color3.fromRGB(255, 200, 50)
		tierBrightness = 2.5
		tierRange = 10
	end

	-- Apply accent color shift
	if accent then
		if tier >= 3 then
			accent.Color = tierColor
			accent.Material = Enum.Material.Neon
		elseif tier >= 2 then
			-- Blend toward electric blue
			accent.Color = tierColor
		end
		-- Tier 1: keep original accent color, just brighten light

		-- Update or create PointLight on accent
		local light = accent:FindFirstChildOfClass("PointLight")
		if light then
			light.Brightness = tierBrightness
			light.Range = tierRange
			if tier >= 3 then
				light.Color = tierColor
			elseif tier >= 2 then
				light.Color = tierColor
			end
		end
	end

	-- Add a subtle glow to handle at higher tiers
	if handle and tier >= 2 then
		local handleLight = handle:FindFirstChild("TierGlow") :: PointLight?
		if not handleLight then
			handleLight = Instance.new("PointLight")
			handleLight.Name = "TierGlow"
			handleLight.Shadows = false
			handleLight.Parent = handle
		end
		handleLight.Color = tierColor
		handleLight.Brightness = tierBrightness * 0.5
		handleLight.Range = tierRange * 0.6
	end
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

--[[
	IsDead: Returns whether the player is currently dead.
	Checks CombatController alive state for WeaponController gating.
	@return boolean
]]
function WeaponController:IsDead(): boolean
	if CombatController then
		return CombatController._isDead == true
	end
	return false
end

--[[
	GetCurrentAmmo: Returns current magazine ammo (client-predicted).
	Used by HUD in Phase 5.
	@return number, number -- currentAmmo, maxAmmo
]]
function WeaponController:GetCurrentAmmo(): (number, number)
	return self._currentAmmo, self._maxAmmo
end

--[[
	GetEquippedWeaponId: Returns currently equipped weapon ID.
	Used by HUD in Phase 5.
	@return string?
]]
function WeaponController:GetEquippedWeaponId(): string?
	return self._equippedWeaponId
end

--[[
	IsReloading: Returns whether the player is currently reloading.
	Used by HUD in Phase 5.
	@return boolean
]]
function WeaponController:IsReloading(): boolean
	return self._isReloading
end

return WeaponController
