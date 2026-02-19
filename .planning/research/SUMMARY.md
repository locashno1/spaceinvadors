# Project Research Summary

**Project:** Galactic Defenders
**Domain:** Roblox 3D co-op wave shooter with pet gacha and economy systems
**Researched:** 2026-02-19
**Confidence:** MEDIUM-HIGH

## Executive Summary

Galactic Defenders is a multiplayer co-op wave-based shooter on Roblox where 4-8 players defend a space station against alien waves. Research reveals this is a proven genre with clear architectural patterns, but success depends on avoiding critical pitfalls in data persistence, performance, and economy design. The recommended approach uses the modern Roblox stack (Rojo + Wally + RbxUtil modules) with server-authoritative architecture, ProfileStore for session-locked data persistence, and a custom NPC system to avoid Humanoid performance collapse at 50+ enemies.

The core challenge is balancing three interdependent systems: combat (wave shooter), progression (dual currency + weapon upgrades), and collection (pet gacha). Each requires careful security (server-authoritative validation), performance optimization (batched network updates, custom enemy rendering), and policy compliance (PolicyService for paid random items). The recommended approach is to build the foundation incrementally: data layer first, then core combat loop, then economy/monetization, avoiding the common mistake of building all features before validating the core gameplay.

Key risks include data loss from improper DataStore session locking, server performance collapse from Humanoid-based enemies, economy hyperinflation from uncapped rewards, and policy violations from non-compliant gacha implementation. All are preventable with upfront architecture decisions and cannot be easily fixed after launch.

## Key Findings

### Recommended Stack

The modern Roblox development stack centers on external tooling (Rojo + Wally + Rokit) for version control and package management, with a modular architecture pattern using RbxUtil libraries instead of monolithic frameworks. Knit is explicitly deprecated by its creator in favor of individual libraries (Loader, Net, Signal, Trove, Component). ProfileStore is the community standard for data persistence, providing automatic session locking and MessagingService integration that raw DataStoreService lacks.

**Core technologies:**
- **Rojo + Wally + Rokit**: Filesystem-based development with Git version control, package management, and toolchain management — the only viable workflow for professional Roblox development with proper diffs and collaboration
- **Luau with --!strict typing**: Roblox's native language with gradual typing — no TypeScript transpilation overhead needed for this project scope
- **ProfileStore (via Wally)**: Session-locked player data wrapper — prevents data duplication/loss and handles auto-save with 10x fewer DataStore calls than manual implementation
- **RbxUtil modules (Loader, Signal, Trove, Component)**: Modular service architecture — replaces deprecated Knit framework with maintained, composable libraries
- **Server-authoritative architecture**: All game logic on server, client renders only — prevents exploits in a monetized game

**Critical services:**
- **DataStoreService** (via ProfileStore wrapper): Player persistence with session locking mandatory
- **MemoryStoreService**: Lobby matchmaking with sorted maps and queues for cross-server coordination
- **TeleportService**: Lobby-to-game server transfers with TeleportData for state passing
- **MarketplaceService**: Robux monetization via ProcessReceipt callback (never PromptProductPurchaseFinished)
- **CollectionService**: Tag-based entity management for Component pattern with enemies/weapons/pickups

### Expected Features

Research shows a clear feature hierarchy: table stakes (baseline expectations), differentiators (competitive advantage), and anti-features (commonly requested but problematic).

**Must have (table stakes):**
- Wave-based enemy progression (20-40+ waves with scaling difficulty) — core genre loop that every competitor implements
- Co-op multiplayer (4-8 players) with lobby hub and matchmaking — Roblox is social-first, solo play is not viable
- Weapon variety (5-7 weapons) with upgrade system — loadout choice is expected, not optional
- Dual currency economy (Dollars + Stars) — standard Roblox pattern for free/premium progression separation
- Data persistence via DataStoreService — players quit immediately if progress is lost
- Enemy variety (6-8 types minimum) — monotone enemies make waves feel repetitive by wave 10
- Mobile-compatible UI and controls — 50%+ of Roblox players are mobile, non-negotiable requirement
- Daily login rewards and promo codes — retention and social media engagement drivers

**Should have (competitive advantage):**
- Pet gacha system (5 rarity tiers) — collection drive is the top retention mechanic on Roblox (Pet Sim X model)
- Boss fights with actual mechanics — most competitors have tanky bosses, not pattern-based encounters
- Weapon special abilities on cooldown — adds tactical depth missing from "point and shoot" competitors
- Space station defense theme with retro-futuristic neon aesthetic — underrepresented genre on platform
- Season/battle pass — proven monetization model from TDS and broader gaming ecosystem

**Defer (v2+):**
- Pet fusion/evolution system — adds collection depth but only valuable with large pet roster
- Team roles/class system — strategic depth but requires extensive balancing
- Interactive space station mechanics (power routing, turret management) — high-effort differentiator
- Multiple arena maps — content variety for long-term retention, not launch-critical
- Difficulty modifiers — endgame challenge for hardcore players

**Explicitly avoid (anti-features):**
- PvP mode — balancing nightmare, splits player base, creates toxicity in co-op game
- Player trading system — enables real-money trading (RMT violations), scam vectors, massive support burden
- Pay-to-win weapons — community aggressively punishes P2W games, causes player exodus
- Open world exploration — scope explosion, different game entirely
- 20+ player servers — network bandwidth and performance breakdown

### Architecture Approach

The architecture follows Roblox's modern single-script pattern: one server Script bootstraps all server-side ModuleScript services via Loader, one client LocalScript bootstraps all client controllers. All game state lives server-side (GameManager state machine, WaveManager, EnemyManager, WeaponManager, EconomyManager, DataManager), with clients receiving updates via RemoteEvents and rendering results locally. This creates clear separation: server owns truth, clients render predictions.

**Major components:**
1. **DataManager** — session cache wrapper around ProfileStore, single source of truth for all player data (currencies, weapons, pets, stats); loads on PlayerAdded, saves on PlayerRemoving/BindToClose/periodic timer
2. **GameManager** — server-side state machine (Lobby → Countdown → WaveActive → Intermission → GameOver) broadcasting state changes to all clients; orchestrates all other managers
3. **EnemyManager** — centralized enemy lifecycle management with flat table iteration on Heartbeat instead of per-enemy scripts; must use custom NPC system (not Humanoids) to avoid performance collapse at 50+ enemies
4. **WeaponManager** — server-authoritative hit detection via raycasting, damage calculation, cooldown enforcement; client sends "fire at direction", server validates and applies damage
5. **EconomyManager** — single authority for currency transactions, validates all purchases, processes MarketplaceService ProcessReceipt callback for Robux purchases
6. **PetManager** — server-side gacha rolls using weighted random selection from config tables, pet inventory management, buff calculation
7. **RemoteEvent validation handlers** — thin adapter layer between RemoteEvents and managers that type-checks, rate-limits, and validates all client requests before delegation

**Key patterns:**
- Server-authoritative state with client prediction for responsive weapon fire
- Centralized data layer with in-memory session cache (no direct DataStore calls from managers)
- OOP enemy classes with centralized manager iteration (not per-enemy scripts)
- Component pattern via CollectionService tags for entity management
- Batched network updates via UnreliableRemoteEvent for enemy positions (10Hz, compressed)

**Data flow:** Client fires weapon (local VFX) → FireWeapon RemoteEvent → handler validates → WeaponManager raycasts → EnemyManager.ApplyDamage → enemy dies → EconomyManager.AwardKill → CurrencyChanged RemoteEvent to client → HUD updates

### Critical Pitfalls

Research identified six critical pitfalls that cannot be easily fixed post-launch and must be addressed architecturally from the start.

1. **DataStore data loss from missing session locking** — Players server-hopping can duplicate items/currency when two servers load the same profile simultaneously. Use ProfileStore (not raw DataStoreService) for automatic session locking via SessionJobId. Without this, economy integrity is impossible to maintain. Must be solved in Phase 1 before any progression data exists.

2. **BindToClose save failures on server shutdown** — PlayerRemoving fires for all 8 players simultaneously during shutdown, but DataStore rate limits cause queued saves to exceed shutdown deadline, silently losing data. Implement BindToClose with parallel task.spawn saves for all remaining players, 5-second safety wait, and periodic auto-save (every 5-10 min) as safety net. Must be solved in Phase 1.

3. **Trusting client data in RemoteEvents** — Exploiters send arbitrary damage values, currency amounts, or malformed data to crash saves or grant infinite resources. Every RemoteEvent handler must validate: type-check all arguments, enforce cooldowns, verify player state, range-check values, and calculate results server-side. Client sends intent only, never values. Must be established as pattern in Phase 1 and reinforced in every phase.

4. **Humanoid performance collapse at scale** — Humanoid NPCs are heavyweight (animations, physics, auto-replication); 50+ active Humanoids saturate network bandwidth (>50 KB/s) and drop server heartbeat below 30 Hz. Build custom NPC system from start: server tracks enemy state as pure data tables, clients receive batched position updates via UnreliableRemoteEvent at 10Hz with compressed Vector3int16 positions. Must be solved in Phase 2 before enemy system is built.

5. **Gacha system policy violations** — Roblox requires PolicyService.ArePaidRandomItemsRestricted check per player; UK under-18 users are automatically blocked if you declare paid random items without implementing the check. Also requires visible drop rates, equal probability within tiers, and disclosed pity systems. PolicyService scaffold in Phase 1, full gacha implementation in Phase 4 with compliance checks.

6. **Economy hyperinflation from uncapped rewards** — Players at wave 30+ earn currency at 10x the rate of wave 5 players, but items only cost 3x more, causing hoarding and devalued progression. Design currency sinks (upgrades, pet fusion, cosmetics), model expected value-per-hour at each progression point in a spreadsheet, cap earning rates with diminishing returns, separate free (Dollars) from premium (Stars) currency. Economy model in Phase 3, full implementation in Phase 4.

## Implications for Roadmap

Based on research, the dependency chain dictates a six-phase structure: foundation → core loop → combat → economy → monetization → polish. Each phase delivers a testable increment and avoids building features before the foundation they depend on exists.

### Phase 1: Core Infrastructure
**Rationale:** All systems depend on data persistence and networking foundation; building features before this creates unfixable technical debt
**Delivers:** DataManager with ProfileStore session locking, BindToClose save safety, RemoteEvent validation middleware pattern, project structure (Rojo + Wally), server/client bootstrap with Loader
**Addresses:** Data persistence (table stakes), project setup
**Avoids:** Pitfall 1 (session locking), Pitfall 2 (BindToClose failures), Pitfall 3 (RemoteEvent exploits)
**Testing:** 8-player simultaneous leave test, rapid rejoin test, malformed RemoteEvent fuzzing

### Phase 2: Core Gameplay Loop
**Rationale:** Combat loop must feel good before adding progression systems on top of it; custom enemy system prevents performance pitfalls
**Delivers:** GameManager state machine, WaveManager with 10 waves, custom NPC enemy system (data-driven server, batched client rendering), basic enemy type (1-2 types), player respawn system
**Uses:** RunService.Heartbeat for enemy updates, UnreliableRemoteEvent for batched position sync
**Avoids:** Pitfall 4 (Humanoid performance collapse)
**Testing:** Spawn 50 enemies with 8 clients, verify server heartbeat >30 Hz and client FPS >30

### Phase 3: Weapons & Combat
**Rationale:** Combat must be satisfying before economy/monetization; client prediction with server validation establishes security pattern
**Delivers:** WeaponManager with server-authoritative raycasting, 5 weapons with distinct stats, InputController with mobile support, weapon firing VFX/SFX, basic HUD (health, ammo, wave number)
**Implements:** Client-predicted server-validated action pattern from Architecture research
**Addresses:** Weapon variety (table stakes), mobile UI (table stakes)
**Avoids:** Pitfall 3 reinforced (client sends aim direction, server calculates damage)
**Testing:** Penetration test weapon RemoteEvents, verify mobile touch controls feel responsive

### Phase 4: Economy & Progression
**Rationale:** Currency must flow before monetization can exist; economy model prevents inflation pitfalls
**Delivers:** EconomyManager with dual currency (Dollars/Stars), weapon upgrade system, wave completion rewards with scaling curve, ShopManager with purchase validation, economy spreadsheet model
**Addresses:** Dual currency economy (table stakes), weapon upgrades (table stakes), daily login rewards (table stakes)
**Avoids:** Pitfall 6 (economy inflation via modeled sinks and caps)
**Testing:** 30-day player simulation spreadsheet, verify value-per-hour stays bounded

### Phase 5: Lobby & Matchmaking
**Rationale:** Multiplayer foundation enables co-op social play; deferring until core loop is fun avoids building matchmaking for bad gameplay
**Delivers:** LobbyManager with ready system, MemoryStoreService matchmaking queues, TeleportService lobby-to-game transfers with TeleportData, 4-player co-op tested
**Uses:** MemoryStoreService sorted maps, TeleportService.TeleportAsync with retry on TeleportInitFailed
**Addresses:** Co-op multiplayer with lobby (table stakes)
**Testing:** 8-player teleport stress test, verify all players arrive with data intact

### Phase 6: Monetization & Pets
**Rationale:** Monetization only valuable with stable player base; gacha is retention engine but requires compliance infrastructure
**Delivers:** PetManager with server-side weighted gacha, 5 rarity tiers, pet following system, PolicyService integration for paid random items, MarketplaceService ProcessReceipt for Robux purchases (VIP pass, 2x currency, egg bundles), visible drop rate UI
**Addresses:** Pet gacha system (differentiator), Robux monetization (table stakes)
**Avoids:** Pitfall 5 (gacha policy compliance), Pitfall 3 reinforced (server-only gacha rolls)
**Testing:** PolicyService region-restriction test with UK under-18 account, ProcessReceipt idempotency test, drop rate audit

### Phase 7: Content & Polish
**Rationale:** Expand content after core loop validated; add remaining enemies, weapons, bosses, and visual polish
**Delivers:** Expand to 6-8 enemy types, 7 weapons, 3 boss fights with mechanics, full HUD (leaderboard, killfeed, scoreboard), promo codes system, achievement badges, improved VFX/SFX, tutorial system
**Addresses:** Enemy variety (table stakes), boss fights (differentiator), weapon special abilities (differentiator)

### Phase Ordering Rationale

- **Foundation-first approach:** DataManager and RemoteEvent validation in Phase 1 prevent all downstream security and data loss pitfalls. Building features before this creates unfixable technical debt per Architecture research.
- **Core loop validation before monetization:** Phases 2-3 establish the combat loop that must be fun before economy (Phase 4) or gacha (Phase 6) have any value. Matches Feature research finding that #1 economy mistake is "launching without estimating economic impact" on unvalidated gameplay.
- **Custom enemy system upfront:** Phase 2 builds the custom NPC architecture to avoid Humanoid performance collapse. Refactoring from Humanoid-based to custom later is HIGH recovery cost (1-2 week rewrite per Pitfalls research).
- **Economy before monetization:** Phase 4 establishes currency earn/spend loops and models inflation before Phase 6 adds Robux purchases. Prevents pay-to-win perception and ensures premium currency (Stars) has clear value.
- **Matchmaking deferred until core loop validated:** Phase 5 comes after combat works to avoid building lobby system for bad gameplay. TeleportService complexity justifies dedicated phase.
- **Gacha after compliance infrastructure:** Phase 1 scaffolds PolicyService checks, Phase 6 implements full gacha with compliance testing. Avoids the common pitfall of building mechanics first and checking policy later.

### Research Flags

**Phases likely needing deeper research during planning:**
- **Phase 5 (Lobby & Matchmaking):** MemoryStoreService matchmaking patterns and TeleportService edge cases (cross-region latency, reserved server failures) may need API-specific research during detailed planning
- **Phase 6 (Monetization & Pets):** PolicyService compliance requirements evolve; check official Roblox Creator Hub for policy updates during implementation

**Phases with standard patterns (skip research-phase):**
- **Phase 1 (Core Infrastructure):** ProfileStore and RemoteEvent validation are well-documented community standards with HIGH confidence sources
- **Phase 2 (Core Gameplay):** Custom NPC pattern verified by multiple DevForum sources with empirical bandwidth data
- **Phase 3 (Weapons & Combat):** Server-authoritative raycasting is established pattern with official documentation
- **Phase 4 (Economy & Progression):** Dual currency model is standard Roblox pattern with official economy guidance

## Confidence Assessment

| Area | Confidence | Notes |
|------|------------|-------|
| Stack | HIGH | Roblox services verified via official docs; RbxUtil modules verified via GitHub/Wally; ProfileStore is maintained community standard with HIGH adoption |
| Features | MEDIUM | Feature expectations verified across multiple competitors (TDS, ASTD, Dungeon Quest) and community wikis; some inferences from genre patterns |
| Architecture | MEDIUM-HIGH | Core patterns verified via official Roblox docs (client-server, RemoteEvents, DataStore); community patterns (single-script, Component) verified across multiple DevForum sources with corroboration |
| Pitfalls | MEDIUM-HIGH | Critical pitfalls verified via official docs (DataStore rate limits, performance optimization) and multiple DevForum community reports; empirical data provided for performance thresholds |

**Overall confidence:** MEDIUM-HIGH

Research is solid for core architectural decisions and critical pitfalls. Stack recommendations are verified and current (2025-2026). Feature expectations are inferred from competitor analysis with MEDIUM confidence but align across multiple sources. The recommended approach is proven by production Roblox games at scale.

### Gaps to Address

**Gaps identified:**

- **Economy balance specifics:** Research provides principles (sinks, caps, modeling) but exact weapon upgrade costs, wave reward curves, and Star earn rates require playtesting and iteration. Handle via spreadsheet modeling in Phase 4 and analytics monitoring post-launch.

- **Boss fight mechanics design:** Research confirms bosses are a differentiator but does not specify exact mechanics. Handle via dedicated design phase within Phase 7 referencing Dungeon Quest boss patterns.

- **MemoryStoreService matchmaking implementation:** Research confirms MemoryStoreService is the correct tool but matchmaking queue logic needs algorithm design. Consider using existing MatchMaker module from DevForum (referenced in Stack research) or custom implementation in Phase 5.

- **Pet buff balance:** Research confirms pets should provide combat buffs but does not specify buff types or magnitude. Handle via design iteration in Phase 6 with conservative starting values (5-10% DPS increase per rarity tier).

- **Mobile control feel:** Research confirms mobile support is mandatory but control schemes (virtual joystick vs touch-to-move, auto-aim sensitivity) need UX testing. Handle via iterative prototyping in Phase 3 with mobile playtest feedback.

**Validation during implementation:**

- **ProfileStore vs ProfileService:** Stack research recommends ProfileStore (successor with better performance). Validate during Phase 1 implementation that ProfileStore Wally package installs correctly and has current documentation.

- **UnreliableRemoteEvent performance:** Architecture research claims 10Hz batched updates with Vector3int16 compression fits bandwidth budget. Validate with MicroProfiler during Phase 2 enemy system implementation.

- **PolicyService API stability:** Pitfall research references August 2024 policy update. Check for any 2026 updates to paid random items restrictions during Phase 6 gacha implementation.

## Sources

### Primary (HIGH confidence)
- [Roblox Creator Documentation - DataStoreService](https://create.roblox.com/docs/reference/engine/classes/DataStoreService) — persistence patterns, rate limits
- [Roblox Creator Documentation - Client-Server Runtime](https://create.roblox.com/docs/projects/client-server) — architecture patterns
- [Roblox Creator Documentation - Remote Events](https://create.roblox.com/docs/scripting/events/remote) — networking patterns
- [Roblox Creator Documentation - Developer Products](https://create.roblox.com/docs/production/monetization/developer-products) — monetization via ProcessReceipt
- [Roblox Creator Documentation - Balance Virtual Economies](https://create.roblox.com/docs/production/game-design/balance-virtual-economies) — economy design guidance
- [ProfileStore Documentation](https://madstudioroblox.github.io/ProfileStore/) — session locking implementation
- [RbxUtil Documentation](https://sleitnick.github.io/RbxUtil/) — Loader, Signal, Trove, Component patterns
- [Rojo Documentation v7](https://rojo.space/docs/v7/) — filesystem sync tooling

### Secondary (MEDIUM confidence)
- [DevForum: How to Use DataStoreService Correctly](https://devforum.roblox.com/t/how-to-use-datastore-service-correctly-and-fix-dataloss/1691229) — session locking patterns
- [DevForum: How to Secure RemoteEvents](https://devforum.roblox.com/t/how-to-secure-your-remoteevent-and-remotefunction/3345363) — validation patterns
- [DevForum: Performance Tips for Custom NPC Replication](https://devforum.roblox.com/t/performance-tips-network-bandwidth-client-framerate-etc-for-custom-npc-replication/4202236) — empirical bandwidth data
- [DevForum: Optimizing Large Amounts of Enemies](https://devforum.roblox.com/t/optimizing-large-amounts-of-enemies/4340671) — Humanoid alternatives
- [DevForum: The #1 Game Economy Mistake](https://devforum.roblox.com/t/the-1-game-economy-mistake-that-kills-projects/4095007) — economy pitfalls
- [DevForum: Update on Paid Random Items Restriction](https://devforum.roblox.com/t/update-on-paid-random-items-restriction-for-uk-users-under-18/3072183) — PolicyService requirements
- [Tower Defense Simulator Wiki](https://tds.fandom.com/wiki/) — competitor feature analysis
- [Dungeon Quest Wiki](https://dungeonquestroblox.fandom.com/wiki/) — competitor feature analysis
- [Pet Simulator X Wiki](https://pet-simulator.fandom.com/wiki/) — gacha mechanics analysis

### Tertiary (LOW-MEDIUM confidence)
- [DevForum: Open Source Wave Based Game](https://devforum.roblox.com/t/open-source-wave-based-game/2661050) — reference implementation
- [DevForum: So Your Game Died](https://devforum.roblox.com/t/so-your-game-died-a-thread-on-game-design-and-the-market/2644450) — anecdotal design lessons
- [Roblox Monetization Guide 2025](https://boostroom.com/blog/monetization-for-creators-gamepasses-dev-products) — third-party monetization patterns

---
*Research completed: 2026-02-19*
*Ready for roadmap: yes*
