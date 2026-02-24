--!strict
--[[
	CameraController.luau
	Manages camera zoom limits (FP/TP seamless scroll-zoom),
	automatic wall collision (via DevCameraOcclusionMode),
	and spectate mode after death.

	Zoom: CameraMinZoomDistance (0.5) to CameraMaxZoomDistance (20)
	lets mouse scroll seamlessly transition between first-person and
	third-person. Roblox built-in CameraType.Custom handles all
	camera movement, orbit, and touch controls.

	Wall collision: DevCameraOcclusionMode.Zoom (set in default.project.json
	under StarterPlayer properties) auto-pushes camera closer to the player
	when geometry obstructs the view.

	Spectate: After death (5-second death camera from CombatController),
	player enters spectate mode viewing an alive teammate. Q/E keys cycle
	between alive players. Spectate exits automatically on respawn.

	Mobile camera control (right-side drag for orbit, pinch for zoom)
	is handled automatically by Roblox's built-in camera system.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirement: HUD-11
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Trove = require(ReplicatedStorage.Packages.Trove)

local CameraController = {}

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

----------------------------------------------------------------------
-- Internal State
----------------------------------------------------------------------

CameraController._isSpectating = false :: boolean
CameraController._spectateIndex = 1 :: number
CameraController._spectateTrove = nil :: any -- Trove instance for spectate cleanup
CameraController._combatController = nil :: any -- Lazy reference to CombatController
CameraController._spectateGui = nil :: ScreenGui? -- Spectate mode UI overlay

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization.
	Declares module fields with default values.
]]
function CameraController:OnInit()
	self._isSpectating = false
	self._spectateIndex = 1
	self._spectateTrove = nil
	self._combatController = nil
	self._spectateGui = nil
end

--[[
	OnStart: Async startup after all controllers initialized.
	Sets zoom limits, resolves CombatController, and connects
	character lifecycle and input events.
]]
function CameraController:OnStart()
	-- 1. Set zoom limits for seamless FP/TP scroll-zoom
	LocalPlayer.CameraMinZoomDistance = 0.5 -- First-person when fully zoomed in
	LocalPlayer.CameraMaxZoomDistance = 20 -- Maximum third-person distance

	-- 2. Wall collision: DevCameraOcclusionMode.Zoom is set in default.project.json
	--    under StarterPlayer.$properties. StarterPlayer properties are read-only at
	--    runtime, so this must be configured in the project file. The property ensures
	--    the camera automatically pushes closer when walls obstruct the view.
	--    Attempt runtime set as a fallback (will silently fail if read-only):
	pcall(function()
		local StarterPlayer = game:GetService("StarterPlayer")
		StarterPlayer.DevCameraOcclusionMode = Enum.DevCameraOcclusionMode.Zoom
	end)

	-- 3. Lazy-resolve CombatController reference
	local ok, cc = pcall(function()
		return require(script.Parent:FindFirstChild("CombatController"))
	end)
	if ok and cc then
		self._combatController = cc
	end

	-- 4. Connect CharacterAdded for respawn detection
	LocalPlayer.CharacterAdded:Connect(function(_character: Model)
		if self._isSpectating then
			self:_exitSpectate()
		end
	end)

	-- 5. Monitor death state: when local player's humanoid dies,
	--    wait for the 5-second death camera, then start spectate
	LocalPlayer.CharacterAdded:Connect(function(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
		if not humanoid then
			return
		end

		humanoid.Died:Connect(function()
			-- Wait for CombatController's 5-second death camera sequence
			task.wait(5.5)

			-- If player is still dead (no new character), enter spectate mode
			local currentChar = LocalPlayer.Character
			if not currentChar then
				self:_startSpectate()
				return
			end

			local currentHumanoid = currentChar:FindFirstChildOfClass("Humanoid")
			if not currentHumanoid or currentHumanoid.Health <= 0 then
				self:_startSpectate()
			end
		end)
	end)

	-- Handle existing character (if already spawned when CameraController starts)
	if LocalPlayer.Character then
		local humanoid = LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Died:Connect(function()
				task.wait(5.5)
				local currentChar = LocalPlayer.Character
				if not currentChar then
					self:_startSpectate()
					return
				end
				local currentHumanoid = currentChar:FindFirstChildOfClass("Humanoid")
				if not currentHumanoid or currentHumanoid.Health <= 0 then
					self:_startSpectate()
				end
			end)
		end
	end

	-- 6. Spectate cycling input: Q/Left = backward, E/Right = forward
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if not self._isSpectating then
			return
		end

		if input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.Left then
			self:_cycleSpectate(-1)
		elseif input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.Right then
			self:_cycleSpectate(1)
		end
	end)
end

----------------------------------------------------------------------
-- Private: Spectate Mode
----------------------------------------------------------------------

--[[
	_startSpectate: Activates spectate mode after death.
	Sets camera to view an alive teammate with built-in Custom orbit controls.
	Creates a TextLabel showing the spectated player's name.
]]
function CameraController:_startSpectate()
	if self._isSpectating then
		return
	end
	self._isSpectating = true

	local alivePlayers = self:_getAlivePlayers()

	-- If no alive players, set camera to look at base position
	if #alivePlayers == 0 then
		if Camera then
			Camera.CameraType = Enum.CameraType.Scriptable
			Camera.CFrame = CFrame.lookAt(Vector3.new(0, 15, 15), Vector3.new(0, 5, 0))
		end
		self:_createSpectateGui("No teammates alive")
		return
	end

	-- Set spectate target to first alive player
	self._spectateIndex = 1
	local target = alivePlayers[self._spectateIndex]
	local humanoid = target.Character and target.Character:FindFirstChildOfClass("Humanoid")

	if humanoid then
		Camera.CameraSubject = humanoid
		Camera.CameraType = Enum.CameraType.Custom
	end

	self:_createSpectateGui(target.DisplayName)

	-- Create Trove for spectate-mode connections
	self._spectateTrove = Trove.new()

	-- Monitor spectated target: if they die, auto-cycle to next
	if target.Character then
		local targetHumanoid = target.Character:FindFirstChildOfClass("Humanoid")
		if targetHumanoid then
			self._spectateTrove:Add(targetHumanoid.Died:Connect(function()
				task.defer(function()
					if self._isSpectating then
						self:_cycleSpectate(1)
					end
				end)
			end))
		end

		self._spectateTrove:Add(target.CharacterRemoving:Connect(function()
			task.defer(function()
				if self._isSpectating then
					self:_cycleSpectate(1)
				end
			end)
		end))
	end

	-- Monitor PlayerRemoving: if spectated player leaves, cycle
	self._spectateTrove:Add(Players.PlayerRemoving:Connect(function(player: Player)
		if self._isSpectating then
			local currentAlivePlayers = self:_getAlivePlayers()
			if #currentAlivePlayers == 0 then
				-- No one alive, fallback to base camera
				if Camera then
					Camera.CameraType = Enum.CameraType.Scriptable
					Camera.CFrame = CFrame.lookAt(Vector3.new(0, 15, 15), Vector3.new(0, 5, 0))
				end
				self:_updateSpectateGui("No teammates alive")
			else
				-- Re-validate spectate index and cycle
				self._spectateIndex = math.clamp(self._spectateIndex, 1, #currentAlivePlayers)
				self:_cycleSpectate(0) -- Refresh to valid target (direction 0 just re-selects current)
			end
		end
	end))
end

--[[
	_cycleSpectate: Cycles to the next/previous alive player during spectate.
	Direction is +1 (forward) or -1 (backward). 0 refreshes current target.

	@param direction number -- +1, -1, or 0
]]
function CameraController:_cycleSpectate(direction: number)
	local alivePlayers = self:_getAlivePlayers()

	if #alivePlayers == 0 then
		-- No alive players: fallback to base camera
		if Camera then
			Camera.CameraType = Enum.CameraType.Scriptable
			Camera.CFrame = CFrame.lookAt(Vector3.new(0, 15, 15), Vector3.new(0, 5, 0))
		end
		self:_updateSpectateGui("No teammates alive")
		return
	end

	-- Wrap index with modular arithmetic
	if direction ~= 0 then
		self._spectateIndex = ((self._spectateIndex - 1 + direction) % #alivePlayers) + 1
	else
		-- direction == 0: just clamp to valid range
		self._spectateIndex = math.clamp(self._spectateIndex, 1, #alivePlayers)
	end

	local target = alivePlayers[self._spectateIndex]
	local humanoid = target.Character and target.Character:FindFirstChildOfClass("Humanoid")

	if humanoid then
		Camera.CameraSubject = humanoid
		Camera.CameraType = Enum.CameraType.Custom
	end

	self:_updateSpectateGui(target.DisplayName)

	-- Clean old spectate connections and create new ones for current target
	if self._spectateTrove then
		self._spectateTrove:Clean()
	end
	self._spectateTrove = Trove.new()

	-- Monitor new target
	if target.Character then
		local targetHumanoid = target.Character:FindFirstChildOfClass("Humanoid")
		if targetHumanoid then
			self._spectateTrove:Add(targetHumanoid.Died:Connect(function()
				task.defer(function()
					if self._isSpectating then
						self:_cycleSpectate(1)
					end
				end)
			end))
		end

		self._spectateTrove:Add(target.CharacterRemoving:Connect(function()
			task.defer(function()
				if self._isSpectating then
					self:_cycleSpectate(1)
				end
			end)
		end))
	end

	self._spectateTrove:Add(Players.PlayerRemoving:Connect(function(player: Player)
		if self._isSpectating then
			local currentAlivePlayers = self:_getAlivePlayers()
			if #currentAlivePlayers == 0 then
				if Camera then
					Camera.CameraType = Enum.CameraType.Scriptable
					Camera.CFrame = CFrame.lookAt(Vector3.new(0, 15, 15), Vector3.new(0, 5, 0))
				end
				self:_updateSpectateGui("No teammates alive")
			else
				self._spectateIndex = math.clamp(self._spectateIndex, 1, #currentAlivePlayers)
				self:_cycleSpectate(0)
			end
		end
	end))
end

--[[
	_exitSpectate: Cleans up spectate mode and restores camera to local player.
	Called automatically when player respawns (CharacterAdded).
]]
function CameraController:_exitSpectate()
	if not self._isSpectating then
		return
	end
	self._isSpectating = false

	-- Clean up spectate connections
	if self._spectateTrove then
		self._spectateTrove:Clean()
		self._spectateTrove = nil
	end

	-- Remove spectate GUI
	if self._spectateGui then
		self._spectateGui:Destroy()
		self._spectateGui = nil
	end

	-- Restore camera to local player
	if Camera then
		Camera.CameraType = Enum.CameraType.Custom

		local character = LocalPlayer.Character
		if character then
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				Camera.CameraSubject = humanoid
			end
		end
	end
end

----------------------------------------------------------------------
-- Private: Alive Player Query
----------------------------------------------------------------------

--[[
	_getAlivePlayers: Returns an array of alive players (excluding LocalPlayer).
	A player is considered alive if their character exists and their Humanoid
	has Health > 0.

	@return {Player}
]]
function CameraController:_getAlivePlayers(): { Player }
	local alivePlayers: { Player } = {}

	for _, player in Players:GetPlayers() do
		if player ~= LocalPlayer and player.Character then
			local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 then
				table.insert(alivePlayers, player)
			end
		end
	end

	return alivePlayers
end

----------------------------------------------------------------------
-- Private: Spectate UI
----------------------------------------------------------------------

--[[
	_createSpectateGui: Creates a small TextLabel at bottom-center
	showing "SPECTATING: [PlayerName]" and Q/E cycling hint.

	@param playerName string -- Display name of the spectated player
]]
function CameraController:_createSpectateGui(playerName: string)
	-- Remove existing spectate GUI if any
	if self._spectateGui then
		self._spectateGui:Destroy()
		self._spectateGui = nil
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "SpectateGui"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50 -- Above HUD, below death overlay
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 10)

	-- Container at bottom-center
	local container = Instance.new("Frame")
	container.Name = "SpectateContainer"
	container.Size = UDim2.new(0.4, 0, 0.06, 0)
	container.Position = UDim2.new(0.3, 0, 0.88, 0)
	container.BackgroundColor3 = Color3.fromRGB(20, 18, 30)
	container.BackgroundTransparency = 0.4
	container.BorderSizePixel = 0
	container.Parent = gui

	-- Cyan neon border
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(0, 220, 255)
	stroke.Thickness = 2
	stroke.Parent = container

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = container

	-- Main spectate text
	local label = Instance.new("TextLabel")
	label.Name = "SpectateLabel"
	label.Size = UDim2.new(1, 0, 0.6, 0)
	label.Position = UDim2.new(0, 0, 0.05, 0)
	label.BackgroundTransparency = 1
	label.Text = "SPECTATING: " .. playerName
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.Font = Enum.Font.Code
	label.TextScaled = true
	label.Parent = container

	local textConstraint = Instance.new("UITextSizeConstraint")
	textConstraint.MaxTextSize = 20
	textConstraint.Parent = label

	-- Cyan glow stroke on text
	local textStroke = Instance.new("UIStroke")
	textStroke.Color = Color3.fromRGB(0, 220, 255)
	textStroke.Thickness = 1
	textStroke.Transparency = 0.5
	textStroke.Parent = label

	-- Hint text: Q/E to cycle
	local hint = Instance.new("TextLabel")
	hint.Name = "CycleHint"
	hint.Size = UDim2.new(1, 0, 0.35, 0)
	hint.Position = UDim2.new(0, 0, 0.6, 0)
	hint.BackgroundTransparency = 1
	hint.Text = "[Q] Previous   [E] Next"
	hint.TextColor3 = Color3.fromRGB(180, 180, 180)
	hint.Font = Enum.Font.Code
	hint.TextScaled = true
	hint.TextTransparency = 0.3
	hint.Parent = container

	local hintConstraint = Instance.new("UITextSizeConstraint")
	hintConstraint.MaxTextSize = 14
	hintConstraint.Parent = hint

	self._spectateGui = gui
end

--[[
	_updateSpectateGui: Updates the spectate label text without recreating the GUI.

	@param playerName string -- Display name of the new spectate target
]]
function CameraController:_updateSpectateGui(playerName: string)
	if not self._spectateGui then
		self:_createSpectateGui(playerName)
		return
	end

	local container = self._spectateGui:FindFirstChild("SpectateContainer")
	if container then
		local label = container:FindFirstChild("SpectateLabel") :: TextLabel?
		if label then
			label.Text = "SPECTATING: " .. playerName
		end
	end
end

return CameraController
