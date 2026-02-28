# Roadmap: Galactic Defenders

## Overview

Galactic Defenders is built in 10 phases, progressing from technical foundation through environment, combat, weapons, UI, enemy variety, economy, multiplayer, monetization, and player systems. Each phase delivers a coherent, testable capability. The first four phases establish a playable single-player combat loop. Phases 5-7 add depth (full HUD, all enemies, economy). Phases 8-10 layer on multiplayer, monetization, and retention systems. By the end, 8 players can co-op defend a neon space station against 20+ waves of aliens, earn currencies, buy weapons and upgrades, purchase Robux items, and chase highscores.

## Phases

**Phase Numbering:**
- Integer phases (1, 2, 3): Planned milestone work
- Decimal phases (2.1, 2.2): Urgent insertions (marked with INSERTED)

Decimal phases appear between their surrounding integers in numeric order.

- [x] **Phase 1: Foundation & Infrastructure** - Rojo/Wally project setup, ProfileStore data persistence, server-authoritative architecture, RemoteEvent validation
- [x] **Phase 2: Space Station Environment** - Floating station arena, space skybox, neon art style, shop area, spawn zone, tactical positions, sound design
- [ ] **Phase 3: Core Combat Loop** - Wave system, GameManager state machine, custom NPC enemies (Scout + Hunter), player HP/death, base HP, intermission timer
- [ ] **Phase 4: Weapons & Shooting** - 7 distinct weapons, manual aiming, server-authoritative raycasting, hit detection, weapon stats and effects
- [ ] **Phase 5: HUD & Player Interface** - Full heads-up display with HP bars, currency counters, weapon display, wave info, killfeed, scoreboard, camera modes, mobile UI
- [ ] **Phase 6: Enemy Variety & Bosses** - Bomber, Shield Drone, Sprinter enemy types, Mothership boss every 10 waves, endless mode after Wave 20
- [x] **Phase 7: Economy & Progression** - Dual currency earn/spend loops, weapon upgrades, Weapon Shop NPC, Star drops and pickups, economy balancing (completed 2026-02-25)
- [ ] **Phase 8: Multiplayer & Lobby** - 8-player servers, lobby with ready system, TeleportService transfers, enemy scaling, mid-session join, matchmaking
- [ ] **Phase 9: Monetization** - Robux shop for Dollars and Stars, VIP Game Pass, 2x Currency Pass, ProcessReceipt handling, no pay-to-win compliance
- [x] **Phase 10: Player Systems & Polish** - Tutorial waves, wave checkpoints, game over flow, settings menu, daily rewards, promo codes, achievements, highscores

## Phase Details

### Phase 1: Foundation & Infrastructure
**Goal**: A working Rojo/Wally project with persistent player data, server-authoritative architecture, and validated client-server communication -- the technical bedrock everything else builds on
**Depends on**: Nothing (first phase)
**Requirements**: INFRA-01, INFRA-02, INFRA-03, INFRA-04, INFRA-05, INFRA-06
**Success Criteria** (what must be TRUE):
  1. Developer can sync project files between filesystem and Roblox Studio via Rojo, and install dependencies via Wally
  2. Player data (currencies, inventory, stats) persists correctly across sessions -- rejoining the game shows previously saved state
  3. Rapid server shutdown (BindToClose) saves all 8 players' data without loss
  4. Malformed or exploitative RemoteEvent calls from clients are rejected and logged, never processed
  5. All game logic (damage, economy, loot) executes server-side -- clients send intent only
**Plans:** 3 plans

Plans:
- [x] 01-01-PLAN.md -- Project scaffolding (Rojo/Wally config, toolchain) and shared data modules (schema, config, remotes, validators)
- [x] 01-02-PLAN.md -- Server bootstrap, DataService (ProfileStore persistence), and RemoteService (validation middleware)
- [x] 01-03-PLAN.md -- Client bootstrap, LoadingController, and branded loading screen with neon aesthetic

### Phase 2: Space Station Environment
**Goal**: Players spawn into a visually compelling retro-futuristic space station arena with distinct functional zones, ready to host combat
**Depends on**: Phase 1
**Requirements**: ENV-01, ENV-02, ENV-03, ENV-04, ENV-05, ENV-06, ENV-07
**Success Criteria** (what must be TRUE):
  1. Player spawns on a floating space station surrounded by a space skybox with stars, nebulae, and distant planets
  2. Station has distinct neon-lit zones: spawn area (safe), shop area (with NPC placeholder), and combat area with elevated positions and trenches
  3. The retro-futuristic neon art style is visually cohesive -- neon colors, glowing elements, pixel-inspired effects throughout the station
  4. Sound design is present: ambient retro-synth music plays, spatial audio responds to player position
**Plans:** 2/2 plans complete

Plans:
- [x] 02-01-PLAN.md -- Station environment: EnvironmentService with lighting/skybox, station base geometry, three functional zones (spawn, shop, combat), tactical platforms/ramps, blast door, neon art style
- [x] 02-02-PLAN.md -- Audio system: AudioService with SoundGroup hierarchy, chiptune music with calm/combat crossfade, spatial ambient sounds, wave jingles, SFX framework

### Phase 3: Core Combat Loop
**Goal**: Players experience the fundamental wave-based combat loop -- aliens spawn, approach from multiple directions, damage the base, players take damage and respawn, waves escalate in difficulty with intermissions between them
**Depends on**: Phase 2
**Requirements**: CMBT-01, CMBT-02, CMBT-03, CMBT-08, CMBT-09, CMBT-10, CMBT-11, CMBT-12, CMBT-13, CMBT-15, CMBT-16
**Success Criteria** (what must be TRUE):
  1. Waves of aliens spawn and approach the station from front, sides, and above with increasing count, HP, and speed each wave
  2. Two enemy types are functional: Scouts fly directly toward the base, Hunters shoot laser projectiles at players
  3. Enemies use a custom NPC system (not Humanoids) with server-side data tables and batched client rendering at 10Hz -- server maintains 30+ Hz heartbeat with 50+ active enemies
  4. Player has 100 HP, takes damage from alien projectiles and collisions, and respawns after 5 seconds in the spawn zone when killed
  5. Base has 1000 HP, takes damage from aliens that reach it, and Game Over triggers when base is destroyed or all players die simultaneously
**Plans:** 3 plans

Plans:
- [x] 03-01-PLAN.md -- Shared config (wave/enemy/combat constants), combat remote definitions, WaveService state machine (Idle/Countdown/Active/Intermission/GameOver) with dynamic intermissions
- [ ] 03-02-PLAN.md -- EnemyService data-driven NPC system (Scout/Hunter types, spawning, movement, buffer-packed 10Hz sync) and EnemyController client rendering (model pool, Lerp interpolation, BulkMoveTo, portal effects, HP bars)
- [ ] 03-03-PLAN.md -- CombatService (player HP, base HP, temp laser raycast, auto-turrets, game over logic) and CombatController (crosshair, fire input, laser visuals, death camera, damage feedback)

### Phase 4: Weapons & Shooting
**Goal**: Players can aim and shoot with 7 distinct weapons, each with unique damage, fire rate, range, and special effects -- combat feels responsive and satisfying
**Depends on**: Phase 3
**Requirements**: WEAP-01, WEAP-02, WEAP-03, WEAP-04, WEAP-05, WEAP-06, WEAP-07, WEAP-08, WEAP-09
**Success Criteria** (what must be TRUE):
  1. Player starts with a free Laser Pistol and can aim and shoot manually in 3D space
  2. All 7 weapons are functional with distinct stats: Laser Pistol, Plasma Rifle, Gatling Laser, Rocket Launcher (AoE), Railgun (penetration), EMP Blaster (shield disable), Frost Ray (slow)
  3. Hit detection uses server-authoritative raycasting -- client sends aim direction, server validates and applies damage
  4. Each weapon's special effect works correctly: explosions deal AoE, railgun penetrates multiple enemies, EMP disables shields, frost slows targets
**Plans:** 2 plans

Plans:
- [ ] 04-01-PLAN.md -- Server weapon system: GameConfig WEAPONS table (7 weapons), Validators, RemoteDefinitions, WeaponService (fire dispatch, 5 hit types, ammo/reload, loadout, weapon models), CombatService refactor
- [ ] 04-02-PLAN.md -- Client WeaponController: hybrid fire modes (auto/semi), weapon switching (1-2-3 keys, scroll, mobile), ammo prediction, recoil, 7 unique projectile visuals, muzzle flash, reload effects

### Phase 5: HUD & Player Interface
**Goal**: Players have full situational awareness through a comprehensive heads-up display showing health, base status, currencies, weapon info, wave progress, kills, and scores -- with mobile-friendly layout and camera options
**Depends on**: Phase 4
**Requirements**: HUD-01, HUD-02, HUD-03, HUD-04, HUD-05, HUD-06, HUD-07, HUD-08, HUD-09, HUD-10, HUD-11
**Success Criteria** (what must be TRUE):
  1. Player sees HP bar (top-left), base HP bar (top-center, prominent), Dollar counter (top-right), Star counter (next to Dollars), and active weapon with ammo/cooldown (bottom-center) at all times during gameplay
  2. Wave information ("WAVE 12 / ENEMIES: 23 REMAINING") displays under base HP during combat, and countdown timer ("WAVE 7 STARTS IN 15...") displays between waves
  3. Killfeed on the right side shows who destroyed which enemy, and Tab key opens scoreboard showing kills, dollars, and wave per player
  4. Player can switch between First-Person and Third-Person camera at will
  5. All UI elements are mobile-compatible with touch-friendly buttons (min 44px) and responsive layouts that work across screen sizes
**Plans:** 3 plans

Plans:
- [ ] 05-01-PLAN.md -- Server data infrastructure: HUD remote definitions (KillFeedEntry, BaseDamageEntry, ScoreboardData, RequestScoreboard), GameConfig HUD constants, WeaponService kill tracking and killfeed broadcasting, CombatService base damage broadcasting, WeaponController scroll-zoom conflict fix
- [ ] 05-02-PLAN.md -- CameraController: seamless FP/TP scroll-zoom via CameraMinZoomDistance/CameraMaxZoomDistance, automatic wall collision (DevCameraOcclusionMode.Zoom), death spectate mode with player cycling (Q/E keys)
- [ ] 05-03-PLAN.md -- HUDController: player HP bar (top-left, smooth tween), base HP bar (top-center), dollar/star counters (top-right, odometer effect), wave info, 3-slot weapon bar (bottom-center, ammo, reload bar), killfeed (right side, auto-fade), scoreboard overlay (Tab key), retro-arcade styling, mobile-responsive layouts

### Phase 6: Enemy Variety & Bosses
**Goal**: Combat has full tactical depth with 6 enemy types requiring different strategies, a multi-phase Mothership boss every 10 waves, and endless scaling difficulty after Wave 20 for highscore chasing
**Depends on**: Phase 4
**Requirements**: CMBT-04, CMBT-05, CMBT-06, CMBT-07, CMBT-14
**Success Criteria** (what must be TRUE):
  1. Three new enemy types are functional: Bomber (drops AoE charges), Shield Drone (protects nearby aliens, must be killed first), Sprinter (fast zigzag, hard to hit)
  2. Mothership boss appears every 10 waves with multiple attack phases and targetable weak points -- requires coordination and strategy to defeat
  3. After Wave 20, endless waves continue with continuously scaling difficulty, enabling highscore competition
**Plans:** 2 plans

Plans:
- [ ] 06-01-PLAN.md -- New enemy types (Bomber, Shield Drone, Sprinter), wave composition tables, endless scaling, distinct client visuals with aura/detonation effects
- [ ] 06-02-PLAN.md -- Mothership boss system: BossService phase state machine (3 phases, 4 weak points, minion spawning, loot), BossController visuals (entrance, attacks, defeat sequence), WeaponService/WaveService boss integration

### Phase 7: Economy & Progression
**Goal**: Players earn Dollars and Stars through combat, spend them on weapons and upgrades at the shop, and experience a balanced progression curve that rewards play without hyperinflation
**Depends on**: Phase 4, Phase 5
**Requirements**: ECON-01, ECON-02, ECON-03, ECON-04, ECON-05, ECON-06, ECON-07, ECON-08, ECON-09, WEAP-10, WEAP-11
**Success Criteria** (what must be TRUE):
  1. Player earns Dollars per kill (1 per alien, 10 per boss, 5 wave completion bonus per survivor) and Stars from glowing field pickups (10% alien drop chance, 3-5 guaranteed from bosses)
  2. Stars are first-come-first-serve physical pickups on the battlefield that any player can collect
  3. Weapon Shop NPC sells all 7 weapons for Dollars and offers 3-tier upgrades (damage +20%, fire rate +20%, range +30%) purchasable with Dollars
  4. Dollar and Star balances persist across sessions -- player keeps all earned currency after Game Over
  5. Economy has modeled currency sinks that prevent hyperinflation at high waves -- earning rates stay bounded
**Plans:** 3/3 plans complete

Plans:
- [ ] 07-01-PLAN.md -- Server economy core: EconomyService currency gateway, GameConfig ECONOMY constants, economy remotes, Dollar earning integration (kill/wave/boss), upgrade stat multiplier application, BossService loot refactor
- [ ] 07-02-PLAN.md -- Star pickups: physical neon Star Parts with 10% drop chance on enemy death, 3-5 guaranteed from bosses, first-come-first-serve Touched collection, magnet movement, despawn timer, active cap
- [ ] 07-03-PLAN.md -- Client shop & visuals: ShopController tabbed UI (weapons + upgrades), purchase feedback (sound, glow, particles), HUD currency counter wiring, Star collection effects, weapon tier visual changes

### Phase 8: Multiplayer & Lobby
**Goal**: Up to 8 players can matchmake through a lobby, teleport into a game server together, and fight aliens cooperatively with difficulty that scales to player count -- including mid-session joins
**Depends on**: Phase 7
**Requirements**: MULT-01, MULT-02, MULT-03, MULT-04, MULT-05, MULT-06, MULT-07
**Success Criteria** (what must be TRUE):
  1. Players enter a lobby area and can ready up or wait for a timer to start the game, then teleport together to a game server
  2. Enemy count and strength scales up with the number of active players -- more players means harder waves
  3. New players can join a game mid-session with base equipment, and enemy difficulty does not decrease when a player leaves
  4. MemoryStoreService-based matchmaking fills lobbies efficiently across servers
**Plans:** 3 plans

Plans:
- [ ] 08-01-PLAN.md -- Server scaling & game modes: GameConfig MULTIPLAYER section, Phase 8 remote definitions, ScalingService (player-count difficulty scaling with peak tracking), GameModeService (Normal/Hard/Endlos modifiers, wave modifiers, Endlos milestone rewards), WaveService/EnemyService integration
- [ ] 08-02-PLAN.md -- Matchmaking, lobby server, and bot replacement: MatchmakingService (MemoryStoreSortedMap cross-server lobby discovery and merge), LobbyService (ready system, countdown, teleport orchestration, mid-session join gate), BotService (30s disconnect bot replacement), DataService teleport profile handoff, CombatService ForceField guard
- [ ] 08-03-PLAN.md -- Client lobby & hangar environment: Physical hangar lobby room with neon arcade atmosphere and practice shooting range (EnvironmentService), LobbyController UI (mode selector, ready button, countdown, player list, invite), lobby music (AudioService), multiplayer HUD notifications (HUDController)

### Phase 9: Monetization
**Goal**: Players can optionally spend Robux to purchase currencies and convenience passes, with all transactions handled securely server-side -- no gameplay content is locked behind payment
**Depends on**: Phase 7
**Requirements**: MNTZ-01, MNTZ-02, MNTZ-03, MNTZ-04, MNTZ-05, MNTZ-06
**Success Criteria** (what must be TRUE):
  1. Player can purchase Dollars and Stars with Robux through an in-game shop interface
  2. VIP Game Pass provides cosmetic/convenience perks with no direct power advantage
  3. 2x Currency Game Pass doubles Dollar and Star earnings from gameplay
  4. All Robux transactions are processed server-side via MarketplaceService ProcessReceipt with idempotency -- no duplicate grants, no lost purchases
  5. All weapons and gameplay content remain earnable through gameplay alone -- no pay-to-win
**Plans:** 2 plans

Plans:
- [ ] 09-01-PLAN.md -- Server monetization infrastructure: GameConfig MONETIZATION section, MonetizationService (ProcessReceipt idempotency, Game Pass caching, VIP perks), EconomyService 2x currency multiplier, CombatService VIP respawn
- [ ] 09-02-PLAN.md -- Client Robux shop & access points: RobuxShopController (3-tab UI: Dollars/Stars/Passes, purchase flow, neon celebration effects), HUD Robux shop button, Robux Shop NPC with ProximityPrompt

### Phase 10: Player Systems & Polish
**Goal**: New players are guided through tutorial waves, returning players resume from checkpoints, and all players benefit from retention systems (daily rewards, promo codes, achievements) and quality-of-life settings
**Depends on**: Phase 8
**Requirements**: PLYR-01, PLYR-02, PLYR-03, PLYR-04, PLYR-05, PLYR-06, PLYR-07, PLYR-08
**Success Criteria** (what must be TRUE):
  1. First-time players experience 1-2 guided tutorial waves teaching movement, shooting, and the shop before entering regular waves
  2. Returning players can resume from the last boss wave beaten (wave 10, 20, etc.) -- progress checkpoints persist across sessions
  3. Game Over restarts from Wave 1 but player keeps all earned currencies, weapons, and items
  4. Player can access settings menu to adjust graphics quality, audio volume, and control sensitivity
  5. Daily login rewards (7-day non-punitive cycle), redeemable promo codes, achievement badges (kill/wave milestones), and per-player highscore tracking are all functional
**Plans:** 5/5 plans complete

Plans:
- [x] 10-01-PLAN.md -- Server foundation: GameConfig Phase 10 constants, RemoteDefinitions, PlayerSystemsService (daily rewards, promo codes, achievements, checkpoints), LeaderboardService (OrderedDataStore rankings), WaveService restart/game-over integration
- [x] 10-02-PLAN.md -- Game Over & Settings: GameOverController (stats display, highscore comparison, Nochmal/Lobby buttons), SettingsController (graphics, audio, sensitivity sliders with persistence)
- [x] 10-03-PLAN.md -- Daily Rewards & Achievements UI: DailyRewardController (7-day calendar popup, promo code entry), AchievementController (unlock toasts, achievement panel with progress)
- [x] 10-04-PLAN.md -- Tutorial system: TutorialService (isolated 2-wave tutorial, NPC Kommandant dialogue), TutorialController (dialogue UI, typewriter effect, tutorial overlay), Kommandant NPC in lobby
- [x] 10-05-PLAN.md -- Leaderboard & Checkpoints: LeaderboardController (3-tab lobby leaderboard), checkpoint resume integration in LobbyController/LobbyService

## Progress

**Execution Order:**
Phases execute in numeric order: 1 -> 2 -> 3 -> 4 -> 5 -> 6 -> 7 -> 8 -> 9 -> 10

| Phase | Plans Complete | Status | Completed |
|-------|----------------|--------|-----------|
| 1. Foundation & Infrastructure | 3/3 | Complete | 2026-02-21 |
| 2. Space Station Environment | 2/2 | Complete    | 2026-02-22 |
| 3. Core Combat Loop | 1/3 | In progress | - |
| 4. Weapons & Shooting | 0/2 | Not started | - |
| 5. HUD & Player Interface | 0/3 | Not started | - |
| 6. Enemy Variety & Bosses | 0/2 | Not started | - |
| 7. Economy & Progression | 3/3 | Complete   | 2026-02-25 |
| 8. Multiplayer & Lobby | 0/3 | Not started | - |
| 9. Monetization | 0/2 | Not started | - |
| 10. Player Systems & Polish | 5/5 | Complete    | 2026-02-28 |

---
*Roadmap created: 2026-02-19*
*Last updated: 2026-02-28*
