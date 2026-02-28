# Project State

## Project Reference

See: .planning/PROJECT.md (updated 2026-02-19)

**Core value:** Players experience satisfying wave-based co-op combat -- shooting aliens together on a space station must feel fun, responsive, and rewarding from the very first wave.
**Current focus:** Phase 10: Player Systems & Polish -- Complete

## Current Position

Phase: 10 of 10 (Player Systems & Polish)
Plan: 5 of 5 in current phase (10-05 complete)
Status: Phase 10 Complete -- All 10 phases finished
Last activity: 2026-02-28 -- Completed 10-05-PLAN.md

Progress: [##########] 100%

## Performance Metrics

**Velocity:**
- Total plans completed: 27
- Average duration: 6 min
- Total execution time: 2.7 hours

**By Phase:**

| Phase | Plans | Total | Avg/Plan |
|-------|-------|-------|----------|
| 01-foundation-infrastructure | 3 | 12 min | 4 min |
| 02-space-station-environment | 2 | 8 min | 4 min |
| 03-core-combat-loop | 3 | 16 min | 5 min |
| 04-weapons-shooting | 2 | 15 min | 8 min |
| 05-hud-player-interface | 3 | 14 min | 5 min |
| 06-enemy-variety-bosses | 2 | 31 min | 16 min |

**Recent Trend:**
- Last 5 plans: 10-01 (6 min), 10-02 (6 min), 10-03 (6 min), 10-04 (5 min), 10-05 (8 min)
- Trend: Consistent fast execution (6 min avg)

*Updated after each plan completion*
| Phase 06 P01 | 14 min | 2 tasks | 5 files |
| Phase 06 P02 | 17 min | 2 tasks | 7 files |
| Phase 07 P01 | 7 min | 2 tasks | 7 files |
| Phase 07 P02 | 5 min | 2 tasks | 3 files |
| Phase 07 P03 | 6 min | 2 tasks | 5 files |
| Phase 08 P01 | 7 min | 2 tasks | 6 files |
| Phase 08 P02 | 7 min | 2 tasks | 6 files |
| Phase 09 P01 | 5 min | 3 tasks | 6 files |
| Phase 09 P02 | 5 min | 2 tasks | 3 files |
| Phase 10 P01 | 6 min | 2 tasks | 7 files |
| Phase 10 P02 | 6 min | 2 tasks | 4 files |
| Phase 10 P03 | 6 min | 2 tasks | 2 files |
| Phase 10 P04 | 5 min | 2 tasks | 4 files |
| Phase 10 P05 | 8 min | 2 tasks | 6 files |

## Accumulated Context

### Decisions

Decisions are logged in PROJECT.md Key Decisions table.
Recent decisions affecting current work:

- Roadmap: 10-phase structure derived from 81 requirements across 9 categories
- Roadmap: Pet/gacha system deferred to v2 per REQUIREMENTS.md
- Roadmap: Custom NPC enemy system (not Humanoids) mandated in Phase 3 per research pitfall findings
- 01-01: Forward-looking schema includes all 10 phase fields in PlayerTemplate from day one
- 01-01: RemoteDefinitions uses typed registry pattern with t-library validators
- 01-01: GameConfig centralizes all constants with commented future-phase placeholders
- 01-01: DataTypes module re-exports types for decoupled importing
- 01-02: DataService is the sole ProfileStore gateway -- no other module touches DataStoreService
- 01-02: RemoteService silently rejects bad/rate-limited data with server-side warn (no client error info)
- 01-02: BindToClose explicitly ends all sessions as safety net alongside ProfileStore internal handling
- 01-02: Per-player per-event cooldown tracking with os.clock for rate limiting
- 01-02: UpdateData callback pattern for safe traceable data mutations
- 01-03: LoadingController creates ClientDataReady BindableEvent as bridge to loading screen
- 01-03: 35s safety timeout in LoadingController covers server-side failure edge case
- 01-03: All WaitForChild calls use explicit timeout -- no infinite waits anywhere
- 02-02: All audio created server-side under SoundService for automatic client replication
- 02-02: Clone-play-destroy SFX pattern supports overlapping sounds without pooling complexity
- 02-02: Placeholder asset guard: check SoundId ~= rbxassetid://0 before Play() throughout all audio code
- 02-02: RegisterSFX/PlaySFX extensible pattern: future phases register sounds, AudioService handles playback lifecycle
- 02-02: TweenService crossfade with asymmetric times (1.5s to combat, 2s to calm)
- 02-01: Station floor at Y=0 with Z-axis layout: spawn (+Z back), combat (-Z front)
- 02-01: Blast door energy barrier CanCollide=false (static open); Phase 3 adds TweenService animation
- 02-01: Neon accents use thin strips with PointLights (Shadows=false) for performance
- 02-01: Skybox textures placeholder with fallback to StarCount-only rendering
- 02-01: Part count ~73 total, well under 200 budget
- 03-01: Wave number increments in Countdown enter so clients see correct wave during countdown
- 03-01: Service references (EnemyService, CombatService) resolved lazily via pcall -- nil if not yet created
- 03-01: GameOver is terminal state -- Phase 10 handles restart/lobby flow
- 03-01: TakeDamage placeholder renamed to PlayerDamaged per research naming convention
- 03-02: Enemy spawn uses portal delay (2-3s) for player visual warning before enemies materialize
- 03-02: Hunter projectile hit detection is server-side instant raycast; client only shows visual beam
- 03-02: Enemy HP bar created lazily on first hit (not pre-allocated) to avoid per-model overhead
- 03-02: UnreliableRemoteEvent accessed directly for position sync to ensure unreliable delivery
- 03-02: WeldConstraints attach model parts so BulkMoveTo only moves root parts
- 03-03: Server-side ray-sphere intersection (3 stud hit radius) for data-only enemy hit detection
- 03-03: Per-player fire rate tracking at 0.3s in CombatService beyond RemoteService 0.05s cooldown
- 03-03: Death camera uses CFrame.lookAt from (0,5,8) offset for atmospheric overhead view
- 03-03: Damage flash uses UIGradient vignette -- subtle red edges, not jarring per user decision
- 03-03: Auto-turrets use magenta neon accents matching station synthwave aesthetic
- 04-01: WeaponService registers FireWeapon handler directly -- CombatService no longer owns weapon fire
- 04-01: Per-slot ammo tracking (SlotAmmo type) preserves magazine state when switching weapons
- 04-01: Reload nonce pattern: incrementing integer cancels pending task.delay callbacks on weapon switch
- 04-01: EnemyService owns effect application (ApplySlow/ApplyShieldDisable) for encapsulation
- 04-01: Slot 1 always required non-empty in loadout validation -- player can never be weaponless
- 04-02: WeaponController checks CombatController._isDead directly for alive gating -- simple cross-controller communication
- 04-02: Projectile visuals inline in WeaponController dispatch, not separate modules -- cohesion over separation
- 04-02: Audio SFX registration in WeaponService.OnStart since AudioService is server-side
- 04-02: Mobile weapon switch buttons conditionally created only on TouchEnabled devices
- 04-02: CombatController fire input and laser beam visuals fully removed -- delegated to WeaponController
- 05-02: DevCameraOcclusionMode.Zoom set in default.project.json $properties (read-only at runtime) with pcall fallback
- 05-02: Spectate activates 5.5s after Humanoid.Died to follow CombatController 5s death camera cleanly
- 05-02: No CombatController modification needed for spectate -- both controllers converge to same camera state on respawn
- 05-02: Spectate GUI at DisplayOrder 50 (between HUD and death overlay layers)
- 05-01: KillFeedEntry fires from each hit handler individually for accurate per-kill weapon/enemy data
- 05-01: Session stats (_sessionStats) keyed by UserId, not persisted -- reset each game session
- 05-01: BaseDamageEntry fired from CombatService.DamageBase with optional enemyType parameter (backward compatible)
- 05-01: Scroll wheel weapon cycling removed; reserved for camera zoom (built-in Roblox behavior)
- 05-01: Dollars in session stats initialized to 0, populated when Phase 7 economy is implemented
- 05-03: Single HUDController owns all HUD sections via private _create* methods -- no separate controllers per section
- 05-03: Ammo display dual-source: AmmoUpdate remote + WeaponController:GetCurrentAmmo() polling for maximum responsiveness
- 05-03: Weapon bar slots clickable (MouseButton1Click fires SwitchWeaponSlot) for mobile weapon switching
- 05-03: WeaponSwitchGui (Phase 4) disabled in HUDController.OnStart to prevent duplicate weapon switch UIs
- 05-03: Scoreboard sorted by kills descending (fixed sort, no clickable headers)
- 05-03: Killfeed entries sorted by -os.clock()*1000 LayoutOrder so newest entries appear on top
- 06-01: Option A model pooling (resize Parts on claim) for type-agnostic 5-silhouette support
- 06-01: Bomber bypasses main-loop base collision; _tickBomber handles proximity detonation separately
- 06-01: Sprinter X-position clamped to -80..80 after each tick to prevent juking through station walls
- 06-01: Shield aura remote updates throttled to 0.5s; visual ring follows locally in RenderStepped
- 06-01: Boss waves reduce regular enemy count by 50%; actual boss spawn deferred to Plan 02
- 06-01: Composition roller pattern: WaveService owns weight lookup, EnemyService consumes via callback
- 06-01: Per-tick aura clear/reapply cycle with early-exit optimization when no active ShieldDrones
- 06-02: BossMinions spawned via EnemyService:SpawnBossMinion as regular EnemyData entries with special _tickBossMinion
- 06-02: Boss weak point HP as fractions of total (25%/25%/30%/20%) scaled by cycle multiplier
- 06-02: Core weak point (id=4) only active in Phase 3 -- creates distinct phase personality
- 06-02: All 7 weapon types check BossService:CheckWeakPointHit; EMP/Frost skip special effects on boss
- 06-02: Boss wave dual completion: requires BOTH boss defeated AND regular enemies dead
- 06-02: Fixed loot per player (50 Dollars + 5 Stars) regardless of team size
- 06-02: No enrage timer on boss -- phase mechanics are the sole challenge per user decision
- 07-01: EconomyService is sole currency gateway -- no other service writes data.dollars or data.stars directly
- 07-01: Weapon upgrades affect damage (+20%/tier), fire rate (+20%/tier interval reduction), range (+30%/tier) via _getEffectiveStats
- 07-01: Magazine size and reload time stay at base values (not affected by upgrades)
- 07-01: BossService loot fallback removed -- EconomyService enforced as sole path
- 07-01: Fire rate upgrade reduces interval with 20ms floor to prevent zero-interval exploits
- 07-01: Purchase validation chain: game state -> ownership -> balance -> atomic deduction -> grant
- 07-02: Single shared Heartbeat for Star magnet movement -- O(n*m) with n<=50, m<=8 is fine
- 07-02: Direct Position lerp for magnet instead of TweenService -- simpler, no overhead for many Stars
- 07-02: Pulsing visual via math.sin server-side size modulation -- replicates automatically to all clients
- 07-02: BossMinion deaths excluded from Star drops to prevent exploit farming
- 07-03: ShopController creates/destroys GUI on each open -- clean slate prevents stale state
- 07-03: Weapon tier display tier = max(damageUpgrade, fireRateUpgrade, rangeUpgrade) for visual simplicity
- 07-03: Server-side tier visuals via _applyWeaponTierVisuals replicate to all players automatically
- 07-03: Client-side _applyWeaponTierVisual supplements server for immediate post-purchase feedback
- 07-03: EconomyService calls WeaponService._attachWeaponModel after upgrade to refresh model with new tier
- 08-01: Peak player count never decreases -- difficulty scales up only (MULT-06)
- 08-01: Solo players get 0.7x enemy count multiplier for solo-friendly experience
- 08-01: Wave modifier effects applied at spawn time (HP/speed/shield) and tick time (fire rate)
- 08-01: "all_shielded" modifier uses virtual shield source (id=-1) to bypass drone-based aura logic
- 08-01: Endlos milestone rewards increment per milestone: dollars 20+10n, stars 2+1n
- 08-01: Intermission duration has 10s floor after mode multiplier to prevent zero-length breaks
- 08-02: CombatService ForceField guard prevents false damage notifications during mid-join protection
- 08-02: Bot AI intentionally simple: stand in place, face nearest enemy, deal fixed damage (no pathfinding/movement)
- 08-02: Server role detection via PrivateServerId: reserved servers (PrivateServerId ~= "" and PrivateServerOwnerId == 0) are game servers
- 08-02: Lobby merge polling at 5s intervals balances responsiveness with MemoryStore rate limits
- 08-02: Profile release 0.5s before teleport prevents session lock conflicts on destination server
- 09-01: ProcessReceipt assigned exactly once in OnStart (not OnInit) to ensure all services resolved first
- 09-01: Manual respawn via LoadCharacter with Players.RespawnTime=999 to support per-player VIP timing (3s vs 5s)
- 09-01: 2x multiplier guarded by source != RobuxPurchase to prevent compounding pay-to-advance
- 09-01: VIP cosmetics use Highlight (gold/magenta) + BillboardGui nametag for visibility without combat advantage
- 09-01: Product handlers skip registration for productId=0 placeholders to avoid runtime errors
- 09-02: Robux shop available at ALL times (not intermission-locked) per research recommendation
- 09-02: No custom confirm popup before Roblox dialog -- native dialog handles confirmation per user decision
- 09-02: ProximityPrompt.Triggered connected on client side to keep all shop logic centralized in RobuxShopController
- 09-02: Placeholder packs (productId=0) rendered grayed out with COMING SOON instead of hidden
- 09-02: Game Pass cards show BUY without inline price -- Roblox native dialog shows actual price
- 10-01: UTC date comparison via os.date("!%Y-%m-%d") for daily reward clock manipulation prevention
- 10-01: Promo codes stored in GameConfig for v1 simplicity (not external API)
- 10-01: Badge awarding always task.spawn + pcall to prevent blocking game loop
- 10-01: Leaderboard uses SetAsync on game over (not UpdateAsync) for simplicity
- 10-01: Settings handler clamps values to per-key ranges instead of rejecting
- 10-01: GameOverData fired from PlayerSystemsService via OnGameOver signal (not WaveService directly)
- 10-02: Game Over DisplayOrder 100 above all other UIs for guaranteed visibility
- 10-02: Settings apply immediately client-side then fire-and-forget to server for zero-latency feedback
- 10-02: Slider drag via global UserInputService.InputChanged for reliable desktop/touch tracking
- 10-02: LobbyService.HandleReturnToLobby replaces v1 kick stub with proper TeleportService + profile release
- 10-02: Settings DisplayOrder 90 allows in-game access without pausing gameplay
- 10-03: 4+3 calendar grid layout for mobile-friendly daily reward popup (4 top row, 3 centered bottom)
- 10-03: Promo code feedback maps server English reasons to German UI text (Ungueltiger Code, etc.)
- 10-03: Achievement DISPLAY_INFO table in controller (presentation-only, not shared config)
- 10-03: Toast notifications stack with UIListLayout and auto-dismiss after 4s via TweenService
- 10-03: Achievement panel refreshes on intermission/game over for live progress updates
- 10-03: Daily reward popup auto-closes 2s after successful claim
- 10-04: Tutorial enemies use negative IDs to avoid collision with EnemyService's sequential positive IDs
- 10-04: _isTutorialEnemy flag in enemy data enables economy/achievement/checkpoint isolation
- 10-04: Shop interaction detected by listening on OpenShop, PurchaseWeapon, OpenRobuxShop remotes
- 10-04: Kommandant NPC placed near shooting range entrance in lobby for natural discoverability
- 10-04: Typewriter dialogue at 30 chars/second with click/touch-to-skip interruption
- 10-05: Leaderboard panel at left side of lobby (DisplayOrder 60) with toggle button for hide/show
- 10-05: Tab data cached per category with 60s staleness check matching server cache interval
- 10-05: Checkpoint selector uses minimum-of-all-players rule for multiplayer fairness
- 10-05: WaveService.StartGame accepts optional startWave parameter; sets _currentWave = startWave - 1 before Countdown
- 10-05: Start wave included in teleport data for game server handoff
- 10-05: LobbyCheckpointInfo sent on player join after DataService loads player data

### Pending Todos

None yet.

### Blockers/Concerns

None yet.

## Session Continuity

Last session: 2026-02-28
Stopped at: Completed 10-05-PLAN.md -- All phases complete
Resume file: .planning/phases/10-player-systems-polish/10-05-SUMMARY.md
