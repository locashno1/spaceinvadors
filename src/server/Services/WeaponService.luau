--!strict
--[[
	WeaponService.luau
	Server-authoritative weapon system for Galactic Defenders.

	Manages the complete weapon lifecycle:
	- Fire dispatch with weapon-specific hit detection (single, penetrate, aoe, emp, frost)
	- Magazine ammo tracking per player per slot with server-side reload timing
	- 3-slot loadout management with intermission-only changes
	- Part-based weapon model creation and Motor6D attachment
	- State initialization from DataService on PlayerAdded and cleanup on PlayerRemoving

	ALL weapon fire, ammo, and loadout state lives on the server. Clients send aim
	direction only; the server resolves the equipped weapon, validates fire rate and
	ammo, performs hit detection, and notifies clients of results.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: WEAP-01 through WEAP-07, WEAP-09
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

-- Forward-declare service references (resolved in OnStart via pcall)
local RemoteService: any = nil
local EnemyService: any = nil
local CombatService: any = nil
local WaveService: any = nil
local DataService: any = nil
local AudioService: any = nil
local BossService: any = nil
local EconomyService: any = nil

----------------------------------------------------------------------
-- Type Definitions
----------------------------------------------------------------------

type SlotAmmo = {
	currentAmmo: number,
	weaponId: string?,
}

type PlayerWeaponState = {
	equippedSlot: number,           -- 1-3
	loadout: { string? },           -- 3-element array of weaponId or nil
	slotAmmo: { SlotAmmo },         -- ammo per slot (3 entries)
	lastFireTime: number,           -- os.clock of last fire
	isReloading: boolean,           -- whether reload is in progress
	reloadNonce: number,            -- incremented on switch to cancel reload
}

----------------------------------------------------------------------
-- Module
----------------------------------------------------------------------

local WeaponService = {}

-- Per-player weapon state keyed by UserId
WeaponService._playerStates = {} :: { [number]: PlayerWeaponState }

-- Player lifecycle connections for cleanup
WeaponService._playerConnections = {} :: { [number]: { any } }

-- Per-session stats for scoreboard (reset each game, not persisted)
WeaponService._sessionStats = {} :: { [number]: { kills: number, damage: number, dollars: number } }

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization during bootstrap.
	No yielding allowed.
]]
function WeaponService:OnInit()
	WeaponService._playerStates = {}
	WeaponService._playerConnections = {}
	WeaponService._sessionStats = {}
end

--[[
	OnStart: Async startup after all services initialized.
	Resolves service references, connects player events, registers remote handlers.
]]
function WeaponService:OnStart()
	-- Resolve service references via pcall (lazy resolution pattern)
	local ServerServices = script.Parent
	local ok

	ok, RemoteService = pcall(function()
		return require(ServerServices:FindFirstChild("RemoteService"))
	end)
	if not ok then
		warn("[WeaponService] RemoteService not found -- remote notifications disabled")
		RemoteService = nil
	end

	ok, EnemyService = pcall(function()
		return require(ServerServices:FindFirstChild("EnemyService"))
	end)
	if not ok then
		EnemyService = nil
	end

	ok, CombatService = pcall(function()
		return require(ServerServices:FindFirstChild("CombatService"))
	end)
	if not ok then
		CombatService = nil
	end

	ok, WaveService = pcall(function()
		return require(ServerServices:FindFirstChild("WaveService"))
	end)
	if not ok then
		WaveService = nil
	end

	ok, DataService = pcall(function()
		return require(ServerServices:FindFirstChild("DataService"))
	end)
	if not ok then
		warn("[WeaponService] DataService not found -- weapon persistence disabled")
		DataService = nil
	end

	ok, AudioService = pcall(function()
		return require(ServerServices:FindFirstChild("AudioService"))
	end)
	if not ok then
		AudioService = nil
	end

	-- Phase 6: Resolve BossService for boss weak point hit detection
	ok, BossService = pcall(function()
		return require(ServerServices:FindFirstChild("BossService"))
	end)
	if not ok then
		BossService = nil
	end

	-- Phase 7: Resolve EconomyService for dollar awards on kills
	ok, EconomyService = pcall(function()
		return require(ServerServices:FindFirstChild("EconomyService"))
	end)
	if not ok then
		EconomyService = nil
	end

	-- Register weapon SFX sounds with AudioService (placeholder IDs for now)
	if AudioService and AudioService.RegisterSFX then
		for _, weaponId in GameConfig.WEAPON_IDS do
			local stats = GameConfig.WEAPONS[weaponId]
			if stats and stats.soundId then
				AudioService:RegisterSFX("WeaponFire_" .. weaponId, stats.soundId)
			end
		end
		AudioService:RegisterSFX("WeaponReload", "rbxassetid://0")
	end

	-- Connect player lifecycle events
	Players.PlayerAdded:Connect(function(player: Player)
		self:_initPlayerState(player)
		self._sessionStats[player.UserId] = { kills = 0, damage = 0, dollars = 0 }
	end)

	-- Handle existing players (late-start safety)
	for _, player in Players:GetPlayers() do
		task.spawn(function()
			self:_initPlayerState(player)
			self._sessionStats[player.UserId] = { kills = 0, damage = 0, dollars = 0 }
		end)
	end

	-- Clean up on player leave
	Players.PlayerRemoving:Connect(function(player: Player)
		self:_cleanupPlayer(player)
		self._sessionStats[player.UserId] = nil
	end)

	-- Register remote handlers via RemoteService
	if RemoteService then
		-- FireWeapon -- replaces CombatService's handler
		RemoteService:RegisterHandler("FireWeapon", function(player: Player, aimDirection: Vector3)
			self:HandleFire(player, aimDirection)
		end)

		RemoteService:RegisterHandler("SwitchWeaponSlot", function(player: Player, slotIndex: number)
			self:HandleSwitchSlot(player, slotIndex)
		end)

		RemoteService:RegisterHandler("RequestReload", function(player: Player)
			self:HandleReload(player)
		end)

		RemoteService:RegisterHandler("UpdateLoadout", function(player: Player, newLoadout: { any })
			self:HandleUpdateLoadout(player, newLoadout)
		end)

		-- Phase 5: Scoreboard data request handler
		RemoteService:RegisterHandler("RequestScoreboard", function(player: Player)
			local scoreboardEntries = {}
			for _, p in Players:GetPlayers() do
				local stats = self._sessionStats[p.UserId]
				table.insert(scoreboardEntries, {
					playerName = p.Name,
					kills = if stats then stats.kills else 0,
					dollars = if stats then stats.dollars else 0,
					damage = if stats then stats.damage else 0,
				})
			end
			RemoteService:FireClient("ScoreboardData", player, scoreboardEntries)
		end)
	end
end

----------------------------------------------------------------------
-- Player State Management
----------------------------------------------------------------------

--[[
	_initPlayerState: Initialize weapon state for a player from their saved data.
	Called on PlayerAdded. Listens to CharacterAdded for re-equip on respawn.
]]
function WeaponService:_initPlayerState(player: Player)
	local connections: { any } = {}

	-- Load loadout from DataService
	local loadout: { string? } = { GameConfig.LOADOUT.DEFAULT_SLOT_1, nil, nil }
	if DataService and DataService.GetData then
		local data = DataService:GetData(player)
		if data and data.loadout then
			loadout = {
				data.loadout[1] or GameConfig.LOADOUT.DEFAULT_SLOT_1,
				data.loadout[2],
				data.loadout[3],
			}
		end
	end

	-- Initialize slot ammo for each weapon in loadout
	local slotAmmo: { SlotAmmo } = {}
	for i = 1, 3 do
		local weaponId = loadout[i]
		if weaponId then
			local stats = GameConfig.WEAPONS[weaponId]
			table.insert(slotAmmo, {
				currentAmmo = if stats then stats.magazineSize else 0,
				weaponId = weaponId,
			})
		else
			table.insert(slotAmmo, {
				currentAmmo = 0,
				weaponId = nil,
			})
		end
	end

	local state: PlayerWeaponState = {
		equippedSlot = 1,
		loadout = loadout,
		slotAmmo = slotAmmo,
		lastFireTime = 0,
		isReloading = false,
		reloadNonce = 0,
	}

	self._playerStates[player.UserId] = state

	-- Attach weapon model if character already exists
	if player.Character then
		task.spawn(function()
			self:_onCharacterAdded(player, player.Character :: Model)
		end)
	end

	-- Connect CharacterAdded for re-equip on respawn
	local charConn = player.CharacterAdded:Connect(function(character: Model)
		self:_onCharacterAdded(player, character)
	end)
	table.insert(connections, charConn)

	self._playerConnections[player.UserId] = connections
end

--[[
	_onCharacterAdded: Called when player's character spawns or respawns.
	Re-attaches weapon model for currently equipped weapon.
]]
function WeaponService:_onCharacterAdded(player: Player, character: Model)
	local state = self._playerStates[player.UserId]
	if not state then
		return
	end

	-- Wait for RightHand with timeout (Pitfall 7: slow character loading)
	local rightHand = character:WaitForChild("RightHand", 5)
	if not rightHand then
		warn("[WeaponService] RightHand not found for " .. player.Name .. " after 5s timeout")
		return
	end

	-- Attach weapon model for current equipped slot
	local weaponId = state.loadout[state.equippedSlot]
	if weaponId then
		self:_attachWeaponModel(player, weaponId)
	end
end

--[[
	_cleanupPlayer: Remove player state and save loadout on disconnect.
]]
function WeaponService:_cleanupPlayer(player: Player)
	local state = self._playerStates[player.UserId]

	-- Save loadout back to DataService
	if state and DataService and DataService.UpdateData then
		DataService:UpdateData(player, function(data)
			data.loadout = state.loadout
		end)
	end

	-- Disconnect connections
	local connections = self._playerConnections[player.UserId]
	if connections then
		for _, conn in connections do
			if typeof(conn) == "RBXScriptConnection" then
				conn:Disconnect()
			end
		end
	end

	self._playerConnections[player.UserId] = nil
	self._playerStates[player.UserId] = nil
end

----------------------------------------------------------------------
-- Phase 7: Effective Stats (applies upgrade multipliers)
----------------------------------------------------------------------

--[[
	_getEffectiveStats: Get weapon stats with upgrade multipliers applied.
	Reads base stats from GameConfig.WEAPONS, then applies per-stat upgrade
	multipliers from the player's weapon entry in DataService.

	Damage: base * (1 + damageUpgrade * DAMAGE_PER_TIER)
	FireRate: base * (1 - fireRateUpgrade * FIRE_RATE_PER_TIER)  -- lower = faster
	Range: base * (1 + rangeUpgrade * RANGE_PER_TIER)
	Magazine/reload stay at base values (not upgraded).

	@param player Player
	@param weaponId string
	@return table -- effective stats table (copy with upgraded values)
]]
function WeaponService:_getEffectiveStats(player: Player, weaponId: string): any
	local baseStats = GameConfig.WEAPONS[weaponId]
	if not baseStats then
		return nil
	end

	-- Start with a shallow copy of base stats
	local effective = {}
	for k, v in baseStats do
		effective[k] = v
	end

	-- Look up player's weapon entry for upgrade tiers
	if not DataService then
		return effective
	end

	local data = DataService:GetData(player)
	if not data or not data.weapons then
		return effective
	end

	local weaponEntry = nil
	for _, entry in data.weapons do
		if entry.weaponId == weaponId then
			weaponEntry = entry
			break
		end
	end

	if not weaponEntry then
		return effective -- Player doesn't own this weapon (shouldn't happen), return base
	end

	-- Apply upgrade multipliers
	local MULT = GameConfig.ECONOMY.UPGRADE_MULTIPLIERS
	local damageUpgrade = weaponEntry.damageUpgrade or 0
	local fireRateUpgrade = weaponEntry.fireRateUpgrade or 0
	local rangeUpgrade = weaponEntry.rangeUpgrade or 0

	if damageUpgrade > 0 then
		effective.damage = baseStats.damage * (1 + damageUpgrade * MULT.DAMAGE_PER_TIER)
		effective.damage = math.floor(effective.damage + 0.5) -- round to nearest integer
	end

	if fireRateUpgrade > 0 then
		-- Fire rate decreases (shorter interval = faster firing)
		effective.fireRate = baseStats.fireRate * (1 - fireRateUpgrade * MULT.FIRE_RATE_PER_TIER)
		effective.fireRate = math.max(0.02, effective.fireRate) -- floor at 20ms
	end

	if rangeUpgrade > 0 then
		effective.range = baseStats.range * (1 + rangeUpgrade * MULT.RANGE_PER_TIER)
	end

	return effective
end

----------------------------------------------------------------------
-- Fire Dispatch (HandleFire)
----------------------------------------------------------------------

--[[
	HandleFire: Server-authoritative weapon fire handler.
	Validates player alive, fire rate, ammo, then dispatches to weapon-specific
	hit detection based on weapon's hitType stat.

	@param player Player -- Firing player
	@param aimDirection Vector3 -- Aim direction from client camera
]]
function WeaponService:HandleFire(player: Player, aimDirection: Vector3)
	-- Validate player is alive
	local character = player.Character
	if not character then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then
		return
	end

	-- Get player weapon state
	local state = self._playerStates[player.UserId]
	if not state then
		return
	end

	-- Cannot fire while reloading
	if state.isReloading then
		return
	end

	-- Get equipped weapon
	local weaponId = state.loadout[state.equippedSlot]
	if not weaponId then
		return -- Empty slot
	end

	-- Phase 7: Use effective stats (with upgrade multipliers) instead of base GameConfig
	local stats = self:_getEffectiveStats(player, weaponId)
	if not stats then
		return
	end

	-- Validate fire rate (effective, affected by fire rate upgrades)
	local now = os.clock()
	if (now - state.lastFireTime) < stats.fireRate then
		return -- Too fast, silently reject
	end

	-- Validate ammo (magazine size stays at base, not upgraded)
	local slotAmmo = state.slotAmmo[state.equippedSlot]
	if not slotAmmo or slotAmmo.currentAmmo <= 0 then
		return -- No ammo
	end

	-- Decrement ammo and update fire time
	slotAmmo.currentAmmo -= 1
	state.lastFireTime = now

	-- Get origin
	local origin = rootPart.Position
	local aimDir = aimDirection.Unit

	-- Dispatch to weapon-specific handler based on hitType (uses effective stats for damage/range)
	local hitPoint: Vector3 = origin + aimDir * stats.range
	local hitType = stats.hitType

	if hitType == "single" then
		hitPoint = self:_handleSingleTarget(player, origin, aimDir, stats)
	elseif hitType == "penetrate" then
		hitPoint = self:_handlePenetration(player, origin, aimDir, stats)
	elseif hitType == "aoe" then
		hitPoint = self:_handleAoE(player, origin, aimDir, stats)
	elseif hitType == "emp" then
		hitPoint = self:_handleEMP(player, origin, aimDir, stats)
	elseif hitType == "frost" then
		hitPoint = self:_handleFrost(player, origin, aimDir, stats)
	end

	-- Notify all clients of weapon fire for visuals
	if RemoteService then
		RemoteService:FireAllClients("WeaponFired", player, weaponId, origin, aimDir, hitPoint)
	end

	-- Send authoritative ammo count to firing player (base magazineSize used here)
	local baseStats = GameConfig.WEAPONS[weaponId]
	local baseMagazineSize = if baseStats then baseStats.magazineSize else 0
	if RemoteService then
		RemoteService:FireClient("AmmoUpdate", player, slotAmmo.currentAmmo, baseMagazineSize)
	end

	-- Play weapon fire sound (placeholder-guarded in AudioService)
	if AudioService and AudioService.PlaySFX then
		AudioService:PlaySFX("WeaponFire_" .. weaponId)
	end
end

----------------------------------------------------------------------
-- Weapon-Specific Hit Detection Handlers
----------------------------------------------------------------------

--[[
	_getRayGeometryHit: Check workspace geometry for ray hit.
	Returns hit position and distance, or max range if no geometry hit.

	@param origin Vector3
	@param aimDir Vector3
	@param maxRange number
	@param excludeChar Model
	@return Vector3, number -- hitPoint, maxCheckDistance
]]
function WeaponService:_getRayGeometryHit(origin: Vector3, aimDir: Vector3, maxRange: number, excludeChar: Model): (Vector3, number)
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.FilterDescendantsInstances = { excludeChar }

	local rayResult = workspace:Raycast(origin, aimDir * maxRange, raycastParams)
	if rayResult then
		return rayResult.Position, (rayResult.Position - origin).Magnitude
	end
	return origin + aimDir * maxRange, maxRange
end

--[[
	_handleSingleTarget: Same as Phase 3 ray-sphere intersection.
	Find nearest enemy within 3-stud hit radius along ray.

	@param player Player
	@param origin Vector3
	@param aimDir Vector3
	@param stats table -- weapon stats from GameConfig
	@return Vector3 -- hit point for visuals
]]
function WeaponService:_handleSingleTarget(player: Player, origin: Vector3, aimDir: Vector3, stats: any): Vector3
	local character = player.Character :: Model
	local hitPoint, maxCheckDist = self:_getRayGeometryHit(origin, aimDir, stats.range, character)

	if not EnemyService or not EnemyService.GetAllAliveEnemies then
		return hitPoint
	end

	local enemies = EnemyService:GetAllAliveEnemies()
	local hitRadius = 3
	local nearestDist = maxCheckDist
	local nearestEnemyId: number? = nil
	local nearestHitPos: Vector3? = nil

	for _, enemy in enemies do
		local toEnemy = enemy.position - origin
		local projection = toEnemy:Dot(aimDir)

		if projection > 0 and projection < nearestDist then
			local projectedPoint = origin + aimDir * projection
			local distanceToRay = (enemy.position - projectedPoint).Magnitude

			if distanceToRay < hitRadius then
				nearestDist = projection
				nearestEnemyId = enemy.id
				nearestHitPos = enemy.position
			end
		end
	end

	if nearestEnemyId and nearestHitPos then
		local killed = EnemyService:DamageEnemy(nearestEnemyId, stats.damage, origin)

		-- Phase 5: Track damage and kill credit
		local playerStats = self._sessionStats[player.UserId]
		if playerStats then
			playerStats.damage += stats.damage
		end
		if killed then
			if playerStats then
				playerStats.kills += 1
			end
			-- Phase 7: Award dollars for kill
			if EconomyService then
				EconomyService:AwardDollars(player, GameConfig.ECONOMY.DOLLARS_PER_KILL, "Kill")
			end
			local enemyData = EnemyService:GetEnemyById(nearestEnemyId)
			local enemyType = if enemyData then enemyData.enemyType else "Unknown"
			local weaponDisplayName = stats.displayName or self:GetEquippedWeaponId(player) or "Unknown"
			if RemoteService then
				RemoteService:FireAllClients("KillFeedEntry", player.Name, weaponDisplayName, enemyType, false)
			end
		end

		hitPoint = nearestHitPos
	end

	-- Phase 6: Boss weak point hit detection (single target -- nearest weak point along ray)
	if BossService and BossService.IsBossActive and BossService:IsBossActive() then
		local wpId, wpHitPos = BossService:CheckWeakPointHit(origin, aimDir, stats.range)
		if wpId and wpHitPos then
			BossService:DamageWeakPoint(wpId, stats.damage, player)
			local playerStats2 = self._sessionStats[player.UserId]
			if playerStats2 then
				playerStats2.damage += stats.damage
			end
			-- Use wp hit position as visual endpoint if no enemy was hit closer
			if not nearestEnemyId then
				hitPoint = wpHitPos
			end
		end
	end

	return hitPoint
end

--[[
	_handlePenetration: Railgun -- iterates ALL enemies along ray,
	sorts by distance, hits first 3 with damage decay (100%/70%/40%).

	@param player Player
	@param origin Vector3
	@param aimDir Vector3
	@param stats table -- weapon stats (must have maxPenetration, penetrationDecay)
	@return Vector3 -- furthest hit point for visuals
]]
function WeaponService:_handlePenetration(player: Player, origin: Vector3, aimDir: Vector3, stats: any): Vector3
	local character = player.Character :: Model
	local hitPoint, maxCheckDist = self:_getRayGeometryHit(origin, aimDir, stats.range, character)

	if not EnemyService or not EnemyService.GetAllAliveEnemies then
		return hitPoint
	end

	local enemies = EnemyService:GetAllAliveEnemies()
	local hitRadius = 3
	local hits: { { id: number, dist: number, pos: Vector3 } } = {}

	for _, enemy in enemies do
		local toEnemy = enemy.position - origin
		local projection = toEnemy:Dot(aimDir)

		if projection > 0 and projection < maxCheckDist then
			local projectedPoint = origin + aimDir * projection
			local distToRay = (enemy.position - projectedPoint).Magnitude

			if distToRay < hitRadius then
				table.insert(hits, { id = enemy.id, dist = projection, pos = enemy.position })
			end
		end
	end

	-- Sort by distance, take first N (maxPenetration)
	table.sort(hits, function(a, b) return a.dist < b.dist end)
	local maxPen = stats.maxPenetration or 3
	local decayTable = stats.penetrationDecay or { 1.0, 0.7, 0.4 }

	local playerStats = self._sessionStats[player.UserId]
	local weaponDisplayName = stats.displayName or self:GetEquippedWeaponId(player) or "Unknown"

	for i = 1, math.min(maxPen, #hits) do
		local dmgMultiplier = decayTable[i] or decayTable[#decayTable]
		local damage = math.floor(stats.damage * dmgMultiplier)
		local killed = EnemyService:DamageEnemy(hits[i].id, damage, origin)

		-- Phase 5: Track damage and kill credit
		if playerStats then
			playerStats.damage += damage
		end
		if killed then
			if playerStats then
				playerStats.kills += 1
			end
			-- Phase 7: Award dollars for kill
			if EconomyService then
				EconomyService:AwardDollars(player, GameConfig.ECONOMY.DOLLARS_PER_KILL, "Kill")
			end
			local enemyData = EnemyService:GetEnemyById(hits[i].id)
			local enemyType = if enemyData then enemyData.enemyType else "Unknown"
			if RemoteService then
				RemoteService:FireAllClients("KillFeedEntry", player.Name, weaponDisplayName, enemyType, false)
			end
		end

		-- Update hit point to furthest hit for beam visual
		hitPoint = hits[i].pos
	end

	-- Phase 6: Boss weak point hit detection (penetration -- can hit multiple weak points)
	if BossService and BossService.IsBossActive and BossService:IsBossActive() then
		local wpHits = BossService:CheckWeakPointsAlongRay(origin, aimDir, stats.range)
		for _, wpHit in wpHits do
			BossService:DamageWeakPoint(wpHit.id, stats.damage, player)
			if playerStats then
				playerStats.damage += stats.damage
			end
			-- Update hitPoint to furthest boss weak point if beyond enemy hits
			if wpHit.dist > (if #hits > 0 then hits[math.min(maxPen, #hits)].dist else 0) then
				hitPoint = wpHit.position
			end
		end
	end

	return hitPoint
end

--[[
	_handleAoE: Rocket Launcher -- find impact point via ray-sphere or geometry,
	then iterate all enemies within aoeRadius with distance falloff.
	Tracks directHitId to avoid double damage (Pitfall 6).

	@param player Player
	@param origin Vector3
	@param aimDir Vector3
	@param stats table -- weapon stats (must have aoeRadius, aoeFalloff)
	@return Vector3 -- impact point for explosion visual
]]
function WeaponService:_handleAoE(player: Player, origin: Vector3, aimDir: Vector3, stats: any): Vector3
	local character = player.Character :: Model
	local impactPoint, maxCheckDist = self:_getRayGeometryHit(origin, aimDir, stats.range, character)
	local directHitId: number? = nil

	if not EnemyService or not EnemyService.GetAllAliveEnemies then
		return impactPoint
	end

	local enemies = EnemyService:GetAllAliveEnemies()
	local hitRadius = 3

	-- Find direct hit enemy (nearest along ray)
	local nearestDist = maxCheckDist
	for _, enemy in enemies do
		local toEnemy = enemy.position - origin
		local projection = toEnemy:Dot(aimDir)

		if projection > 0 and projection < nearestDist then
			local projPoint = origin + aimDir * projection
			if (enemy.position - projPoint).Magnitude < hitRadius then
				nearestDist = projection
				impactPoint = enemy.position
				directHitId = enemy.id
			end
		end
	end

	-- Phase 5: Session stats and weapon display name for kill tracking
	local playerStats = self._sessionStats[player.UserId]
	local weaponDisplayName = stats.displayName or self:GetEquippedWeaponId(player) or "Unknown"

	-- Apply direct hit damage
	if directHitId then
		local killed = EnemyService:DamageEnemy(directHitId, stats.damage, origin)
		if playerStats then
			playerStats.damage += stats.damage
		end
		if killed then
			if playerStats then
				playerStats.kills += 1
			end
			-- Phase 7: Award dollars for kill
			if EconomyService then
				EconomyService:AwardDollars(player, GameConfig.ECONOMY.DOLLARS_PER_KILL, "Kill")
			end
			local enemyData = EnemyService:GetEnemyById(directHitId)
			local enemyType = if enemyData then enemyData.enemyType else "Unknown"
			if RemoteService then
				RemoteService:FireAllClients("KillFeedEntry", player.Name, weaponDisplayName, enemyType, false)
			end
		end
	end

	-- AoE: damage all enemies within explosion radius (except direct hit -- Pitfall 6)
	local aoeRadius = stats.aoeRadius or 12
	local aoeFalloff = stats.aoeFalloff or 0.5

	for _, enemy in enemies do
		if enemy.id ~= directHitId then
			local dist = (enemy.position - impactPoint).Magnitude
			if dist <= aoeRadius then
				-- Distance-based falloff: full at center, aoeFalloff at edge
				local falloff = 1 - (dist / aoeRadius) * (1 - aoeFalloff)
				local aoeDamage = math.floor(stats.damage * falloff)
				local killed = EnemyService:DamageEnemy(enemy.id, aoeDamage)
				if playerStats then
					playerStats.damage += aoeDamage
				end
				if killed then
					if playerStats then
						playerStats.kills += 1
					end
					-- Phase 7: Award dollars for kill
					if EconomyService then
						EconomyService:AwardDollars(player, GameConfig.ECONOMY.DOLLARS_PER_KILL, "Kill")
					end
					local enemyData = EnemyService:GetEnemyById(enemy.id)
					local enemyType = if enemyData then enemyData.enemyType else "Unknown"
					if RemoteService then
						RemoteService:FireAllClients("KillFeedEntry", player.Name, weaponDisplayName, enemyType, false)
					end
				end
			end
		end
	end

	-- Phase 6: Boss weak point AoE hit detection (all weak points within explosion radius)
	if BossService and BossService.IsBossActive and BossService:IsBossActive() then
		local wpHits = BossService:CheckWeakPointsInRadius(impactPoint, aoeRadius)
		for _, wpHit in wpHits do
			local dist = (wpHit.position - impactPoint).Magnitude
			local falloff = 1 - (dist / aoeRadius) * (1 - aoeFalloff)
			local aoeDamage = math.floor(stats.damage * falloff)
			BossService:DamageWeakPoint(wpHit.id, aoeDamage, player)
			if playerStats then
				playerStats.damage += aoeDamage
			end
		end
	end

	return impactPoint
end

--[[
	_handleEMP: EMP Blaster -- find impact point, then iterate enemies within
	empRadius, apply low damage + set shieldDisabled on enemy data.

	@param player Player
	@param origin Vector3
	@param aimDir Vector3
	@param stats table -- weapon stats (must have empRadius, empDuration)
	@return Vector3 -- impact point for pulse visual
]]
function WeaponService:_handleEMP(player: Player, origin: Vector3, aimDir: Vector3, stats: any): Vector3
	local character = player.Character :: Model
	local impactPoint, maxCheckDist = self:_getRayGeometryHit(origin, aimDir, stats.range, character)

	if not EnemyService or not EnemyService.GetAllAliveEnemies then
		return impactPoint
	end

	local enemies = EnemyService:GetAllAliveEnemies()
	local hitRadius = 3

	-- Find direct hit to determine pulse center
	local nearestDist = maxCheckDist
	for _, enemy in enemies do
		local toEnemy = enemy.position - origin
		local projection = toEnemy:Dot(aimDir)

		if projection > 0 and projection < nearestDist then
			local projPoint = origin + aimDir * projection
			if (enemy.position - projPoint).Magnitude < hitRadius then
				nearestDist = projection
				impactPoint = enemy.position
			end
		end
	end

	-- Apply EMP pulse: damage + shield disable to all enemies within empRadius
	local empRadius = stats.empRadius or 8
	local empDuration = stats.empDuration or 4.0
	local playerStats = self._sessionStats[player.UserId]
	local weaponDisplayName = stats.displayName or self:GetEquippedWeaponId(player) or "Unknown"

	for _, enemy in enemies do
		local dist = (enemy.position - impactPoint).Magnitude
		if dist <= empRadius then
			local killed = EnemyService:DamageEnemy(enemy.id, stats.damage)
			EnemyService:ApplyShieldDisable(enemy.id, empDuration)

			-- Phase 5: Track damage and kill credit
			if playerStats then
				playerStats.damage += stats.damage
			end
			if killed then
				if playerStats then
					playerStats.kills += 1
				end
				-- Phase 7: Award dollars for kill
				if EconomyService then
					EconomyService:AwardDollars(player, GameConfig.ECONOMY.DOLLARS_PER_KILL, "Kill")
				end
				local enemyData = EnemyService:GetEnemyById(enemy.id)
				local enemyType = if enemyData then enemyData.enemyType else "Unknown"
				if RemoteService then
					RemoteService:FireAllClients("KillFeedEntry", player.Name, weaponDisplayName, enemyType, false)
				end
			end
		end
	end

	-- Phase 6: Boss weak point EMP hit (normal damage only, no shield-disable on boss)
	if BossService and BossService.IsBossActive and BossService:IsBossActive() then
		local wpId, wpHitPos = BossService:CheckWeakPointHit(origin, aimDir, stats.range)
		if wpId then
			BossService:DamageWeakPoint(wpId, stats.damage, player)
			if playerStats then
				playerStats.damage += stats.damage
			end
		end
	end

	return impactPoint
end

--[[
	_handleFrost: Frost Ray -- same as single target hit detection, but on hit
	also applies stackable slow effect to enemy data.

	@param player Player
	@param origin Vector3
	@param aimDir Vector3
	@param stats table -- weapon stats (must have slowPerHit, maxSlow)
	@return Vector3 -- hit point for beam visual
]]
function WeaponService:_handleFrost(player: Player, origin: Vector3, aimDir: Vector3, stats: any): Vector3
	local character = player.Character :: Model
	local hitPoint, maxCheckDist = self:_getRayGeometryHit(origin, aimDir, stats.range, character)

	if not EnemyService or not EnemyService.GetAllAliveEnemies then
		return hitPoint
	end

	local enemies = EnemyService:GetAllAliveEnemies()
	local hitRadius = 3
	local nearestDist = maxCheckDist
	local nearestEnemyId: number? = nil
	local nearestHitPos: Vector3? = nil

	for _, enemy in enemies do
		local toEnemy = enemy.position - origin
		local projection = toEnemy:Dot(aimDir)

		if projection > 0 and projection < nearestDist then
			local projectedPoint = origin + aimDir * projection
			local distanceToRay = (enemy.position - projectedPoint).Magnitude

			if distanceToRay < hitRadius then
				nearestDist = projection
				nearestEnemyId = enemy.id
				nearestHitPos = enemy.position
			end
		end
	end

	if nearestEnemyId and nearestHitPos then
		-- Apply damage
		local killed = EnemyService:DamageEnemy(nearestEnemyId, stats.damage, origin)

		-- Apply stackable slow effect
		local slowPerHit = stats.slowPerHit or 0.15
		local maxSlow = stats.maxSlow or 0.75
		EnemyService:ApplySlow(nearestEnemyId, slowPerHit, maxSlow)

		-- Phase 5: Track damage and kill credit
		local playerStats = self._sessionStats[player.UserId]
		if playerStats then
			playerStats.damage += stats.damage
		end
		if killed then
			if playerStats then
				playerStats.kills += 1
			end
			-- Phase 7: Award dollars for kill
			if EconomyService then
				EconomyService:AwardDollars(player, GameConfig.ECONOMY.DOLLARS_PER_KILL, "Kill")
			end
			local enemyData = EnemyService:GetEnemyById(nearestEnemyId)
			local enemyType = if enemyData then enemyData.enemyType else "Unknown"
			local weaponDisplayName = stats.displayName or self:GetEquippedWeaponId(player) or "Unknown"
			if RemoteService then
				RemoteService:FireAllClients("KillFeedEntry", player.Name, weaponDisplayName, enemyType, false)
			end
		end

		hitPoint = nearestHitPos
	end

	-- Phase 6: Boss weak point Frost hit (normal damage only, no slow on boss)
	if BossService and BossService.IsBossActive and BossService:IsBossActive() then
		local wpId, wpHitPos = BossService:CheckWeakPointHit(origin, aimDir, stats.range)
		if wpId and wpHitPos then
			BossService:DamageWeakPoint(wpId, stats.damage, player)
			local playerStats2 = self._sessionStats[player.UserId]
			if playerStats2 then
				playerStats2.damage += stats.damage
			end
			if not nearestEnemyId then
				hitPoint = wpHitPos
			end
		end
	end

	return hitPoint
end

----------------------------------------------------------------------
-- Ammo and Reload
----------------------------------------------------------------------

--[[
	HandleReload: Player requests reload for currently equipped weapon.
	Validates: not already reloading, ammo < magazineSize.
	Uses nonce to cancel reload on weapon switch (Pitfall 3).

	@param player Player
]]
function WeaponService:HandleReload(player: Player)
	local state = self._playerStates[player.UserId]
	if not state then
		return
	end

	-- Cannot reload while already reloading
	if state.isReloading then
		return
	end

	local weaponId = state.loadout[state.equippedSlot]
	if not weaponId then
		return
	end

	-- Phase 7: Use base stats for magazine size and reload time (not upgraded)
	local stats = GameConfig.WEAPONS[weaponId]
	if not stats then
		return
	end

	local slotAmmo = state.slotAmmo[state.equippedSlot]
	if not slotAmmo then
		return
	end

	-- Already full (magazine size stays at base, not upgraded)
	if slotAmmo.currentAmmo >= stats.magazineSize then
		return
	end

	-- Start reload
	state.isReloading = true
	state.reloadNonce += 1
	local capturedNonce = state.reloadNonce
	local capturedSlot = state.equippedSlot

	-- Notify client that reload started
	if RemoteService then
		RemoteService:FireClient("ReloadStarted", player, stats.reloadTime, weaponId)
	end

	-- Play reload sound (placeholder-guarded in AudioService)
	if AudioService and AudioService.PlaySFX then
		AudioService:PlaySFX("WeaponReload")
	end

	-- Delayed completion -- check nonce to ensure reload wasn't cancelled
	task.delay(stats.reloadTime, function()
		-- Verify state still exists (player may have left)
		local currentState = self._playerStates[player.UserId]
		if not currentState then
			return
		end

		-- Verify nonce matches (reload not cancelled by weapon switch)
		if currentState.reloadNonce ~= capturedNonce then
			return
		end

		-- Complete reload
		currentState.isReloading = false
		local targetSlotAmmo = currentState.slotAmmo[capturedSlot]
		if targetSlotAmmo then
			targetSlotAmmo.currentAmmo = stats.magazineSize
		end

		-- Notify client
		if RemoteService then
			RemoteService:FireClient("ReloadCompleted", player, stats.magazineSize, weaponId)
			RemoteService:FireClient("AmmoUpdate", player, stats.magazineSize, stats.magazineSize)
		end
	end)
end

----------------------------------------------------------------------
-- Loadout Management
----------------------------------------------------------------------

--[[
	HandleSwitchSlot: Player switches active weapon slot.
	Validates slot 1-3, slot has weapon, differs from current.
	Cancels reload on switch. Re-attaches weapon model.

	@param player Player
	@param slotIndex number -- 1, 2, or 3
]]
function WeaponService:HandleSwitchSlot(player: Player, slotIndex: number)
	local state = self._playerStates[player.UserId]
	if not state then
		return
	end

	-- Validate slot index
	if slotIndex < 1 or slotIndex > 3 then
		return
	end

	-- Validate slot has a weapon
	local targetWeaponId = state.loadout[slotIndex]
	if not targetWeaponId then
		return -- Empty slot
	end

	-- Don't switch to same slot
	if slotIndex == state.equippedSlot then
		return
	end

	-- Cancel active reload (increment nonce -- Pitfall 3)
	if state.isReloading then
		state.isReloading = false
		state.reloadNonce += 1
	end

	-- Switch slot
	state.equippedSlot = slotIndex

	-- Load ammo for new weapon
	local slotAmmo = state.slotAmmo[slotIndex]
	local currentAmmo = if slotAmmo then slotAmmo.currentAmmo else 0
	local stats = GameConfig.WEAPONS[targetWeaponId]
	local magazineSize = if stats then stats.magazineSize else 0

	-- Destroy old weapon model, attach new one
	self:_attachWeaponModel(player, targetWeaponId)

	-- Notify client
	if RemoteService then
		RemoteService:FireClient("WeaponEquipped", player, targetWeaponId, currentAmmo, magazineSize)
		RemoteService:FireClient("AmmoUpdate", player, currentAmmo, magazineSize)
	end
end

--[[
	HandleUpdateLoadout: Player changes loadout slots.
	Validates: intermission state only, each weapon must be owned or nil.

	@param player Player
	@param newLoadout table -- { [1]=weaponId?, [2]=weaponId?, [3]=weaponId? }
]]
function WeaponService:HandleUpdateLoadout(player: Player, newLoadout: { any })
	local state = self._playerStates[player.UserId]
	if not state then
		return
	end

	-- Validate only during Intermission state (Pitfall 8: no combat loadout changes)
	if WaveService and WaveService.GetState then
		local gameState = WaveService:GetState()
		if gameState ~= "Intermission" and gameState ~= "Idle" then
			warn("[WeaponService] Loadout change rejected -- not in Intermission (state: " .. tostring(gameState) .. ")")
			return
		end
	end

	-- Validate loadout structure
	if type(newLoadout) ~= "table" then
		return
	end

	-- Get player's owned weapons from DataService
	local ownedWeapons: { [string]: boolean } = {}
	if DataService and DataService.GetData then
		local data = DataService:GetData(player)
		if data and data.weapons then
			for _, entry in data.weapons do
				if entry.weaponId then
					ownedWeapons[entry.weaponId] = true
				end
			end
		end
	end

	-- Validate each slot
	local validLoadout: { string? } = {}
	for i = 1, 3 do
		local weaponId = newLoadout[i]
		if weaponId == nil then
			validLoadout[i] = nil
		elseif type(weaponId) == "string" and GameConfig.WEAPONS[weaponId] and ownedWeapons[weaponId] then
			validLoadout[i] = weaponId
		else
			warn("[WeaponService] Invalid weapon in loadout slot " .. i .. ": " .. tostring(weaponId))
			return -- Reject entire loadout if any slot is invalid
		end
	end

	-- Slot 1 must not be empty (always have at least one weapon)
	if not validLoadout[1] then
		warn("[WeaponService] Loadout slot 1 cannot be empty")
		return
	end

	-- Apply new loadout
	state.loadout = validLoadout

	-- Update ammo for new weapons
	for i = 1, 3 do
		local weaponId = validLoadout[i]
		if weaponId then
			local stats = GameConfig.WEAPONS[weaponId]
			-- Only reset ammo if weapon in slot changed
			if state.slotAmmo[i].weaponId ~= weaponId then
				state.slotAmmo[i] = {
					currentAmmo = if stats then stats.magazineSize else 0,
					weaponId = weaponId,
				}
			end
		else
			state.slotAmmo[i] = {
				currentAmmo = 0,
				weaponId = nil,
			}
		end
	end

	-- Persist to DataService
	if DataService and DataService.UpdateData then
		DataService:UpdateData(player, function(data)
			data.loadout = validLoadout
		end)
	end

	-- If currently equipped slot changed weapons, re-equip
	local currentWeaponId = validLoadout[state.equippedSlot]
	if currentWeaponId then
		self:_attachWeaponModel(player, currentWeaponId)

		if RemoteService then
			local slotAmmo = state.slotAmmo[state.equippedSlot]
			local stats = GameConfig.WEAPONS[currentWeaponId]
			RemoteService:FireClient("WeaponEquipped", player, currentWeaponId,
				if slotAmmo then slotAmmo.currentAmmo else 0,
				if stats then stats.magazineSize else 0)
		end
	elseif state.equippedSlot ~= 1 then
		-- Equipped slot now empty, fall back to slot 1
		state.equippedSlot = 1
		local slot1Weapon = validLoadout[1]
		if slot1Weapon then
			self:_attachWeaponModel(player, slot1Weapon)
			if RemoteService then
				local slotAmmo = state.slotAmmo[1]
				local stats = GameConfig.WEAPONS[slot1Weapon]
				RemoteService:FireClient("WeaponEquipped", player, slot1Weapon,
					if slotAmmo then slotAmmo.currentAmmo else 0,
					if stats then stats.magazineSize else 0)
			end
		end
	end
end

----------------------------------------------------------------------
-- Weapon Model Creation & Attachment
----------------------------------------------------------------------

--[[
	_createWeaponModel: Create a Part-based weapon model for the given weapon.
	Returns a Model with Handle (PrimaryPart), Barrel, Accent (Neon), Muzzle,
	and PointLight. All parts are welded via WeldConstraint.

	@param weaponId string -- weapon ID from GameConfig
	@return Model
]]
function WeaponService:_createWeaponModel(weaponId: string): Model
	local stats = GameConfig.WEAPONS[weaponId]
	if not stats then
		-- Fallback: create minimal placeholder model
		local model = Instance.new("Model")
		model.Name = "WeaponModel"
		local handle = Instance.new("Part")
		handle.Name = "Handle"
		handle.Anchored = false
		handle.CanCollide = false
		handle.Size = Vector3.new(0.4, 0.4, 1.0)
		handle.Parent = model
		model.PrimaryPart = handle
		return model
	end

	local model = Instance.new("Model")
	model.Name = "WeaponModel"

	-- Handle (primary part, grip point)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Anchored = false
	handle.CanCollide = false
	handle.Material = Enum.Material.SmoothPlastic
	handle.Color = Color3.fromRGB(45, 40, 55) -- Dark metallic base
	handle.Size = Vector3.new(0.4, 0.4, 1.2)
	handle.Parent = model
	model.PrimaryPart = handle

	-- Barrel
	local barrel = Instance.new("Part")
	barrel.Name = "Barrel"
	barrel.Anchored = false
	barrel.CanCollide = false
	barrel.Material = Enum.Material.SmoothPlastic
	barrel.Color = Color3.fromRGB(55, 50, 65)
	barrel.Size = Vector3.new(0.3, 0.3, 1.6)
	barrel.Parent = model

	-- Weld barrel to handle
	local barrelWeld = Instance.new("WeldConstraint")
	barrelWeld.Part0 = handle
	barrelWeld.Part1 = barrel
	barrelWeld.Parent = barrel
	barrel.CFrame = handle.CFrame * CFrame.new(0, 0.1, -1.2)

	-- Neon accent strip (weapon-specific color)
	local accent = Instance.new("Part")
	accent.Name = "Accent"
	accent.Anchored = false
	accent.CanCollide = false
	accent.Material = Enum.Material.Neon
	accent.Color = stats.accentColor
	accent.Size = Vector3.new(0.35, 0.1, 1.0)
	accent.Parent = model

	local accentWeld = Instance.new("WeldConstraint")
	accentWeld.Part0 = handle
	accentWeld.Part1 = accent
	accentWeld.Parent = accent
	accent.CFrame = handle.CFrame * CFrame.new(0, 0.25, -0.4)

	-- PointLight for neon glow (Shadows=false for performance)
	local light = Instance.new("PointLight")
	light.Color = stats.accentColor
	light.Brightness = 0.6
	light.Range = 4
	light.Shadows = false
	light.Parent = accent

	-- Muzzle attachment point (transparent Part at barrel tip for visual origin)
	local muzzle = Instance.new("Part")
	muzzle.Name = "Muzzle"
	muzzle.Anchored = false
	muzzle.CanCollide = false
	muzzle.Transparency = 1
	muzzle.Size = Vector3.new(0.1, 0.1, 0.1)
	muzzle.Parent = model

	local muzzleWeld = Instance.new("WeldConstraint")
	muzzleWeld.Part0 = barrel
	muzzleWeld.Part1 = muzzle
	muzzleWeld.Parent = muzzle
	muzzle.CFrame = barrel.CFrame * CFrame.new(0, 0, -0.8)

	return model
end

--[[
	_applyWeaponTierVisuals: Apply server-side tier visual modifications to a weapon model.
	Reads the player's weapon upgrade tiers from DataService, calculates display tier
	(max of damage/fireRate/range upgrades), sets UpgradeTier attribute on model,
	and applies visual changes visible to all players.

	Tier 0 (base): no change
	Tier 1: brighten existing neon accent Parts slightly
	Tier 2: shift neon accent color toward electric blue
	Tier 3: shift to gold, add PointLight to handle Part

	@param player Player -- weapon owner (for DataService lookup)
	@param weaponId string -- weapon ID to look up upgrade tiers
	@param model Model -- the weapon model to modify
]]
function WeaponService:_applyWeaponTierVisuals(player: Player, weaponId: string, model: Model)
	-- Read player's weapon entry from DataService
	local displayTier = 0
	if DataService and DataService.GetData then
		local data = DataService:GetData(player)
		if data and data.weapons then
			for _, entry in data.weapons do
				if entry.weaponId == weaponId then
					local dmgTier = entry.damageUpgrade or 0
					local frTier = entry.fireRateUpgrade or 0
					local rngTier = entry.rangeUpgrade or 0
					displayTier = math.max(dmgTier, frTier, rngTier)
					break
				end
			end
		end
	end

	-- Set attribute on model for client-side reading
	model:SetAttribute("UpgradeTier", displayTier)

	-- Apply server-side visual modifications (replicate to all clients)
	if displayTier <= 0 then
		return
	end

	local accent = model:FindFirstChild("Accent") :: BasePart?
	local handle = model:FindFirstChild("Handle") :: BasePart?

	if displayTier == 1 then
		-- Tier 1: brighten existing accent light
		if accent then
			local light = accent:FindFirstChildOfClass("PointLight")
			if light then
				light.Brightness = 1.0
				light.Range = 6
			end
		end
	elseif displayTier == 2 then
		-- Tier 2: shift accent to electric blue, stronger glow
		local electricBlue = Color3.fromRGB(50, 120, 255)
		if accent then
			accent.Color = electricBlue
			local light = accent:FindFirstChildOfClass("PointLight")
			if light then
				light.Color = electricBlue
				light.Brightness = 1.8
				light.Range = 8
			end
		end
	else
		-- Tier 3: gold accent, brightest glow, add PointLight to handle
		local gold = Color3.fromRGB(255, 200, 50)
		if accent then
			accent.Color = gold
			local light = accent:FindFirstChildOfClass("PointLight")
			if light then
				light.Color = gold
				light.Brightness = 2.5
				light.Range = 10
			end
		end
		if handle then
			local handleLight = Instance.new("PointLight")
			handleLight.Name = "TierGlow"
			handleLight.Color = gold
			handleLight.Brightness = 1.2
			handleLight.Range = 6
			handleLight.Shadows = false
			handleLight.Parent = handle
		end
	end
end

--[[
	_attachWeaponModel: Destroy existing weapon model on character, create new one,
	parent to character, and attach via Motor6D to RightHand.

	@param player Player
	@param weaponId string -- weapon to attach
]]
function WeaponService:_attachWeaponModel(player: Player, weaponId: string)
	local character = player.Character
	if not character then
		return
	end

	local rightHand = character:FindFirstChild("RightHand")
	if not rightHand then
		return
	end

	-- Destroy existing weapon model
	local existing = character:FindFirstChild("WeaponModel")
	if existing then
		existing:Destroy()
	end

	-- Destroy existing motor if any
	local existingMotor = rightHand:FindFirstChild("WeaponGrip")
	if existingMotor then
		existingMotor:Destroy()
	end

	-- Create and attach new weapon model
	local model = self:_createWeaponModel(weaponId)
	model.Name = "WeaponModel"

	-- Apply tier-based visual modifications (visible to all players via replication)
	self:_applyWeaponTierVisuals(player, weaponId, model)

	model.Parent = character

	-- Create Motor6D to attach handle to right hand
	local motor = Instance.new("Motor6D")
	motor.Name = "WeaponGrip"
	motor.Part0 = rightHand :: BasePart
	motor.Part1 = model.PrimaryPart :: BasePart

	-- Get grip offset from config
	local modelConfig = GameConfig.WEAPON_MODELS[weaponId]
	motor.C0 = if modelConfig then modelConfig.gripOffset else CFrame.new(0, -0.5, -0.3)

	motor.Parent = rightHand
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

--[[
	GetPlayerState: Returns the weapon state for a player.
	Used by other services to check equipped weapon, ammo, etc.

	@param player Player
	@return PlayerWeaponState?
]]
function WeaponService:GetPlayerState(player: Player): PlayerWeaponState?
	return self._playerStates[player.UserId]
end

--[[
	GetEquippedWeaponId: Returns the currently equipped weapon ID for a player.

	@param player Player
	@return string? -- weapon ID or nil
]]
function WeaponService:GetEquippedWeaponId(player: Player): string?
	local state = self._playerStates[player.UserId]
	if not state then
		return nil
	end
	return state.loadout[state.equippedSlot]
end

return WeaponService
