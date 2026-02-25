--!strict
--[[
	AudioService.luau
	Server-side audio management system for Galactic Defenders.

	Creates hierarchical SoundGroups (Master > Music, Ambient, SFX) for
	independent volume control. Manages chiptune ambient music with dynamic
	calm/combat state switching via TweenService crossfade. Places spatial
	ambient sounds on station geometry with distance-based rolloff. Provides
	wave jingle playback and a RegisterSFX/PlaySFX API for future phases.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: ENV-07 (sound design)
]]

local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage.Packages.Signal)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local PLACEHOLDER_ID = "rbxassetid://0"

local AudioService = {}

-- Current music state: "lobby", "calm", or "combat"
AudioService._musicState = "calm" :: string

-- SoundGroup references (set in OnInit)
AudioService._masterGroup = nil :: SoundGroup?
AudioService._musicGroup = nil :: SoundGroup?
AudioService._ambientGroup = nil :: SoundGroup?
AudioService._sfxGroup = nil :: SoundGroup?

-- Music track references (set in OnInit)
AudioService._musicCalm = nil :: Sound?
AudioService._musicCombat = nil :: Sound?
AudioService._musicLobby = nil :: Sound?

-- Lobby music pulse connection (Heartbeat-driven volume sine wave)
AudioService._lobbyPulseConnection = nil :: any

-- Wave jingle references (set in OnInit)
AudioService._jingleStart = nil :: Sound?
AudioService._jingleEnd = nil :: Sound?

-- SFX template sounds registered by future phases
-- Phase 3: RegisterSFX("EnemyDeath", assetId) -- enemy destruction sound
-- Phase 4: RegisterSFX("LaserShoot", assetId) -- weapon fire sounds
-- Phase 4: RegisterSFX("RocketExplode", assetId) -- explosion effect
-- Phase 6: RegisterSFX("BossAlert", assetId) -- boss spawn warning
AudioService._sfxSounds = {} :: { [string]: Sound }

-- Signal fired when music state changes (fires with new state string)
AudioService.OnMusicStateChanged = nil :: any

--[[
	OnInit: Create SoundGroup hierarchy and global sounds under SoundService.
	Runs synchronously during bootstrap.
]]
function AudioService:OnInit()
	-- Initialize SFX sounds table
	self._sfxSounds = {}

	-- Create Signal for music state changes
	self.OnMusicStateChanged = Signal.new()

	-- Create Master SoundGroup (root of the hierarchy)
	local masterGroup = Instance.new("SoundGroup")
	masterGroup.Name = "Master"
	masterGroup.Volume = 1
	masterGroup.Parent = SoundService
	self._masterGroup = masterGroup

	-- Create Music SoundGroup (child of Master)
	local musicGroup = Instance.new("SoundGroup")
	musicGroup.Name = "Music"
	musicGroup.Volume = GameConfig.AUDIO.VOLUME_MUSIC
	musicGroup.SoundGroup = masterGroup
	musicGroup.Parent = masterGroup
	self._musicGroup = musicGroup

	-- Create Ambient SoundGroup (child of Master)
	local ambientGroup = Instance.new("SoundGroup")
	ambientGroup.Name = "Ambient"
	ambientGroup.Volume = GameConfig.AUDIO.VOLUME_AMBIENT
	ambientGroup.SoundGroup = masterGroup
	ambientGroup.Parent = masterGroup
	self._ambientGroup = ambientGroup

	-- Create SFX SoundGroup (child of Master)
	local sfxGroup = Instance.new("SoundGroup")
	sfxGroup.Name = "SFX"
	sfxGroup.Volume = GameConfig.AUDIO.VOLUME_SFX
	sfxGroup.SoundGroup = masterGroup
	sfxGroup.Parent = masterGroup
	self._sfxGroup = sfxGroup

	-- Create calm music Sound (loops, starts at audible volume)
	local musicCalm = Instance.new("Sound")
	musicCalm.Name = "MusicCalm"
	musicCalm.SoundId = GameConfig.AUDIO.MUSIC_CALM
	musicCalm.SoundGroup = musicGroup
	musicCalm.Looped = true
	musicCalm.Volume = 0.5
	musicCalm.Parent = SoundService
	self._musicCalm = musicCalm

	-- Create combat music Sound (loops, starts silent for crossfade)
	local musicCombat = Instance.new("Sound")
	musicCombat.Name = "MusicCombat"
	musicCombat.SoundId = GameConfig.AUDIO.MUSIC_COMBAT
	musicCombat.SoundGroup = musicGroup
	musicCombat.Looped = true
	musicCombat.Volume = 0
	musicCombat.Parent = SoundService
	self._musicCombat = musicCombat

	-- Create lobby music Sound (loops, starts silent for crossfade)
	local musicLobby = Instance.new("Sound")
	musicLobby.Name = "MusicLobby"
	musicLobby.SoundId = GameConfig.AUDIO.MUSIC_LOBBY
	musicLobby.SoundGroup = musicGroup
	musicLobby.Looped = true
	musicLobby.Volume = 0
	musicLobby.Parent = SoundService
	self._musicLobby = musicLobby

	-- Create wave start jingle Sound (one-shot, SFX group)
	local jingleStart = Instance.new("Sound")
	jingleStart.Name = "JingleWaveStart"
	jingleStart.SoundId = GameConfig.AUDIO.JINGLE_WAVE_START
	jingleStart.SoundGroup = sfxGroup
	jingleStart.Looped = false
	jingleStart.Volume = 0.8
	jingleStart.Parent = SoundService
	self._jingleStart = jingleStart

	-- Create wave end jingle Sound (one-shot, SFX group)
	local jingleEnd = Instance.new("Sound")
	jingleEnd.Name = "JingleWaveEnd"
	jingleEnd.SoundId = GameConfig.AUDIO.JINGLE_WAVE_END
	jingleEnd.SoundGroup = sfxGroup
	jingleEnd.Looped = false
	jingleEnd.Volume = 0.8
	jingleEnd.Parent = SoundService
	self._jingleEnd = jingleEnd
end

--[[
	OnStart: Begin playback and attach spatial ambient sounds to station geometry.
	Runs asynchronously after all services have initialized.
]]
function AudioService:OnStart()
	-- Start calm music playback (only if a real asset is assigned)
	if self._musicCalm and self._musicCalm.SoundId ~= PLACEHOLDER_ID then
		self._musicCalm:Play()
	end

	-- Start combat music playback at Volume=0 (ready for crossfade)
	if self._musicCombat and self._musicCombat.SoundId ~= PLACEHOLDER_ID then
		self._musicCombat:Play()
	end

	-- Start lobby music playback at Volume=0 (ready for crossfade)
	if self._musicLobby and self._musicLobby.SoundId ~= PLACEHOLDER_ID then
		self._musicLobby:Play()
	end

	-- Attach spatial ambient sounds to station geometry
	self:_attachAmbientSounds()
end

--[[
	_attachAmbientSounds: Create spatial ambient sounds on station Parts.
	Uses RollOffMode.InverseTapered for realistic distance-based falloff.
	Gracefully handles missing Map folder (parallel plan execution).
]]
function AudioService:_attachAmbientSounds()
	-- Wait for Map folder with a safety timeout (other plans may create it)
	local map = workspace:FindFirstChild("Map")
	if not map then
		map = workspace:WaitForChild("Map", 5)
	end

	if not map then
		warn("[AudioService] Map folder not found after 5s timeout -- skipping ambient sounds")
		return
	end

	-- Helper: create a spatial ambient sound on a target Part
	local function attachSpatialSound(
		name: string,
		soundId: string,
		targetPart: BasePart?,
		volume: number,
		rollOffMin: number,
		rollOffMax: number,
		soundGroup: SoundGroup?
	)
		if not targetPart then
			return
		end

		local sound = Instance.new("Sound")
		sound.Name = name
		sound.SoundId = soundId
		sound.SoundGroup = soundGroup
		sound.Looped = true
		sound.Volume = volume
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = rollOffMin
		sound.RollOffMaxDistance = rollOffMax
		sound.Parent = targetPart

		-- Only play if a real asset is assigned
		if soundId ~= PLACEHOLDER_ID then
			sound:Play()
		end
	end

	-- Find station geometry for ambient sound placement
	local spawnZone = map:FindFirstChild("SpawnZone")
	local shopZone = map:FindFirstChild("ShopZone")
	local combatZone = map:FindFirstChild("CombatZone")
	local blastDoor = map:FindFirstChild("BlastDoor")

	-- Ambient hum sounds: mechanical station presence
	-- Place on spawn zone floor (central station area)
	local spawnFloor = if spawnZone then spawnZone:FindFirstChild("Floor") else nil
	attachSpatialSound(
		"AmbientHum_Spawn",
		GameConfig.AUDIO.AMBIENT_HUM,
		spawnFloor :: BasePart?,
		0.3,
		10,
		60,
		self._ambientGroup
	)

	-- Place on blast door frame (mechanical hum near machinery)
	local blastDoorFrame = if blastDoor then blastDoor:FindFirstChild("Frame") else nil
	if not blastDoorFrame and blastDoor then
		-- Fallback: use first BasePart child of BlastDoor
		for _, child in blastDoor:GetChildren() do
			if child:IsA("BasePart") then
				blastDoorFrame = child
				break
			end
		end
	end
	attachSpatialSound(
		"AmbientHum_BlastDoor",
		GameConfig.AUDIO.AMBIENT_HUM,
		blastDoorFrame :: BasePart?,
		0.3,
		10,
		60,
		self._ambientGroup
	)

	-- Place on combat zone floor (distant hum in battlefield)
	local combatFloor = if combatZone then combatZone:FindFirstChild("Floor") else nil
	attachSpatialSound(
		"AmbientHum_Combat",
		GameConfig.AUDIO.AMBIENT_HUM,
		combatFloor :: BasePart?,
		0.3,
		10,
		60,
		self._ambientGroup
	)

	-- Ambient beep sounds: electronic beeps near interactive areas
	-- Place on shop counter (electronic shop terminal beeps)
	local shopCounter = if shopZone then shopZone:FindFirstChild("Counter") else nil
	attachSpatialSound(
		"AmbientBeep_Shop",
		GameConfig.AUDIO.AMBIENT_BEEP,
		shopCounter :: BasePart?,
		0.2,
		5,
		30,
		self._ambientGroup
	)

	-- Place on spawn zone decoration (electronic equipment beeps)
	local spawnDeco = if spawnZone then spawnZone:FindFirstChild("Decorations") else nil
	local spawnDecoTarget: BasePart? = nil
	if spawnDeco then
		for _, child in spawnDeco:GetChildren() do
			if child:IsA("BasePart") then
				spawnDecoTarget = child :: BasePart
				break
			end
		end
	end
	attachSpatialSound(
		"AmbientBeep_Spawn",
		GameConfig.AUDIO.AMBIENT_BEEP,
		spawnDecoTarget,
		0.2,
		5,
		30,
		self._ambientGroup
	)
end

--[[
	SetMusicState: Switch between lobby, calm, and combat music with TweenService crossfade.
	Public API for Phase 3 GameManager and Phase 8 LobbyService.

	@param state string -- "lobby", "calm", or "combat"
]]
function AudioService:SetMusicState(state: string)
	-- Validate state
	if state ~= "lobby" and state ~= "calm" and state ~= "combat" then
		warn("[AudioService] Invalid music state: " .. tostring(state) .. ' (expected "lobby", "calm", or "combat")')
		return
	end

	-- No-op if already in requested state
	if state == self._musicState then
		return
	end

	-- Stop lobby pulse effect when leaving lobby state
	if self._musicState == "lobby" and self._lobbyPulseConnection then
		self._lobbyPulseConnection:Disconnect()
		self._lobbyPulseConnection = nil
	end

	-- Update internal state
	self._musicState = state

	-- Helper: fade a track to target volume
	local function fadeTo(track: Sound?, targetVol: number, duration: number)
		if track then
			TweenService:Create(
				track,
				TweenInfo.new(duration, Enum.EasingStyle.Linear),
				{ Volume = targetVol }
			):Play()
		end
	end

	-- Crossfade all three tracks
	if state == "lobby" then
		fadeTo(self._musicLobby, 0.5, 1.5)
		fadeTo(self._musicCalm, 0, 1.5)
		fadeTo(self._musicCombat, 0, 1.5)

		-- Start subtle volume pulse for arcade atmosphere (sine wave 0.4 to 0.5)
		self._lobbyPulseConnection = RunService.Heartbeat:Connect(function(_dt: number)
			if self._musicLobby and self._musicState == "lobby" then
				local pulse = 0.45 + 0.05 * math.sin(os.clock() * 2) -- ~2 Hz gentle pulse
				self._musicLobby.Volume = pulse
			end
		end)
	elseif state == "combat" then
		fadeTo(self._musicCombat, 0.5, 1.5)
		fadeTo(self._musicCalm, 0, 1.5)
		fadeTo(self._musicLobby, 0, 1.5)
	else -- "calm"
		fadeTo(self._musicCalm, 0.5, 2)
		fadeTo(self._musicCombat, 0, 2)
		fadeTo(self._musicLobby, 0, 2)
	end

	-- Fire signal for other systems listening to music state changes
	self.OnMusicStateChanged:Fire(state)
end

--[[
	GetMusicState: Returns the current music state.

	@return string -- "lobby", "calm", or "combat"
]]
function AudioService:GetMusicState(): string
	return self._musicState
end

--[[
	PlayWaveStartJingle: Play the wave start jingle (arcade-style fanfare).
	Public API for Phase 3 GameManager.
]]
function AudioService:PlayWaveStartJingle()
	if not self._jingleStart then
		return
	end

	-- Only play if a real asset is assigned
	if self._jingleStart.SoundId == PLACEHOLDER_ID then
		return
	end

	-- Stop and restart from beginning for clean playback
	self._jingleStart:Stop()
	self._jingleStart.TimePosition = 0
	self._jingleStart:Play()
end

--[[
	PlayWaveEndJingle: Play the wave end jingle (arcade-style victory fanfare).
	Public API for Phase 3 GameManager.
]]
function AudioService:PlayWaveEndJingle()
	if not self._jingleEnd then
		return
	end

	-- Only play if a real asset is assigned
	if self._jingleEnd.SoundId == PLACEHOLDER_ID then
		return
	end

	-- Stop and restart from beginning for clean playback
	self._jingleEnd:Stop()
	self._jingleEnd.TimePosition = 0
	self._jingleEnd:Play()
end

--[[
	RegisterSFX: Register a sound effect template for future playback via PlaySFX.
	Future phases call this to add their sound effects without modifying AudioService.

	@param name string -- Unique SFX name (e.g., "LaserShoot", "EnemyDeath")
	@param soundId string -- Roblox audio asset ID
]]
function AudioService:RegisterSFX(name: string, soundId: string)
	-- Create a template Sound (never played directly -- cloned by PlaySFX)
	local template = Instance.new("Sound")
	template.Name = name
	template.SoundId = soundId
	template.SoundGroup = self._sfxGroup
	template.Looped = false
	template.Volume = 1
	template.Parent = SoundService

	-- Store in the SFX registry
	self._sfxSounds[name] = template
end

--[[
	PlaySFX: Play a registered sound effect using the clone-play-destroy pattern.
	Supports overlapping sounds (multiple enemies dying at once) by cloning
	the template Sound each time.

	@param sfxName string -- Name of a previously registered SFX
]]
function AudioService:PlaySFX(sfxName: string)
	local template = self._sfxSounds[sfxName]
	if not template then
		warn("[AudioService] Unknown SFX: " .. sfxName)
		return
	end

	-- Only play if a real asset is assigned
	if template.SoundId == PLACEHOLDER_ID then
		return
	end

	-- Clone-play-destroy pattern for overlapping SFX
	local clone = template:Clone()
	clone.Parent = SoundService
	clone:Play()

	-- Clean up clone after it finishes playing
	clone.Ended:Once(function()
		clone:Destroy()
	end)
end

--[[
	SetCategoryVolume: Set the volume for an audio category.
	Public API for Phase 10 settings menu.

	@param category string -- "master", "music", "ambient", or "sfx"
	@param volume number -- Volume level between 0 and 1
]]
function AudioService:SetCategoryVolume(category: string, volume: number)
	-- Validate category
	local groups = {
		master = self._masterGroup,
		music = self._musicGroup,
		ambient = self._ambientGroup,
		sfx = self._sfxGroup,
	}

	local group = groups[category]
	if not group then
		warn('[AudioService] Invalid category: "' .. tostring(category) .. '" (expected "master", "music", "ambient", or "sfx")')
		return
	end

	-- Validate volume range
	if type(volume) ~= "number" then
		warn("[AudioService] Volume must be a number, got: " .. type(volume))
		return
	end
	volume = math.clamp(volume, 0, 1)

	-- Apply volume to the SoundGroup
	group.Volume = volume
end

return AudioService
