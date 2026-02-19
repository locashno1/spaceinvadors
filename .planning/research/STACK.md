# Stack Research: Galactic Defenders

**Domain:** Roblox co-op wave shooter (multiplayer, 8 players, monetized)
**Researched:** 2026-02-19
**Confidence:** MEDIUM-HIGH

> Overall confidence is MEDIUM-HIGH because Roblox services are well-documented (HIGH), but community library versions and exact current API behaviors were verified through multiple web sources rather than Context7 (MEDIUM). All recommendations below are standard patterns used by production Roblox games.

---

## Recommended Stack

### Core Platform

| Technology | Version | Purpose | Why Recommended | Confidence |
|------------|---------|---------|-----------------|------------|
| **Roblox Studio** | Latest (auto-updates) | IDE, level design, playtesting | The only authoring environment for Roblox experiences. All 3D level design, UI layout, and in-Studio playtesting happens here. Non-negotiable. | HIGH |
| **Luau** | Latest (engine-bundled) | Programming language | Roblox's native language. Superset of Lua 5.1 with gradual typing, string interpolation, generalized iteration, and type inference. No alternative exists within Roblox. Use strict type annotations (`--!strict`) on all modules for safety. | HIGH |
| **VS Code + Rojo** | Rojo v7.x | External code editing and sync | Rojo syncs a filesystem project into Roblox Studio, enabling version control, proper diffs, and use of a real code editor. The Studio script editor lacks multi-cursor, refactoring, and extension support. Every professional Roblox team uses Rojo or similar. | HIGH |

### External Toolchain

| Tool | Version | Purpose | Why Recommended | Confidence |
|------|---------|---------|-----------------|------------|
| **Rokit** | Latest | Toolchain manager | Installs and manages Rojo, Wally, Selene, StyLua in a single command. Replaces manual binary management. Created by the Rojo team. Use `rokit add rojo-rbx/rojo` etc. | HIGH |
| **Wally** | Latest via Rokit | Package manager | The standard Roblox package manager. Installs community libraries (ProfileStore, RbxUtil modules, TestEZ) from a central registry. Outputs to a `Packages/` folder that Rojo syncs in. | HIGH |
| **Selene** | Latest via Rokit | Linter | Roblox-aware linter by Kampfkarren. Catches common Luau mistakes, deprecated API usage, and type issues. Config: `selene.toml` with `std = "roblox"`. | HIGH |
| **StyLua** | Latest via Rokit | Code formatter | Deterministic Lua/Luau formatter. Follows the Roblox Lua Style Guide. Config: `.stylua.toml` with `syntax = "Luau"`. Run on save in VS Code. | HIGH |
| **Git** | Latest | Version control | Track all code changes. Rojo's filesystem-first approach makes this trivial. Use `.gitignore` for `Packages/` (Wally output) and `.rbxl`/`.rbxlx` place files. | HIGH |

### Roblox Engine Services (Server-Side)

| Service | Purpose | Why This Service | Confidence |
|---------|---------|------------------|------------|
| **DataStoreService** (via ProfileStore wrapper) | Player data persistence | Stores player profiles: currency balances, weapon unlocks, pet inventory, upgrade levels, statistics. Do NOT use raw DataStoreService -- use ProfileStore (see Libraries below) for session locking, auto-save, and data integrity. | HIGH |
| **MemoryStoreService** | Lobby matchmaking, transient cross-server state | Provides sorted maps and queues that expire automatically. Use MemoryStoreSortedMap for lobby listings (server availability, player counts) and MemoryStoreQueue for matchmaking queues. Data is ephemeral -- never use for persistence. | HIGH |
| **TeleportService** | Moving players between lobby and game servers | Teleports matched players from the lobby place to a reserved game server. Use `TeleportService:ReserveServer()` to create private game instances, then `TeleportService:TeleportToPrivateServer()` to move the party. | HIGH |
| **MarketplaceService** | Robux monetization | Handles Game Pass purchases (one-time: VIP, cosmetics) and Developer Product purchases (repeatable: currency packs, gacha rolls). The `ProcessReceipt` callback is the ONLY safe way to grant purchased items -- never use `PromptProductPurchaseFinished`. | HIGH |
| **MessagingService** | Cross-server communication | Pub/sub messaging between servers. Used by ProfileStore internally for session lock conflict resolution. Also useful for global announcements, event triggers, and real-time leaderboard updates across servers. | MEDIUM |
| **CollectionService** | Tag-based entity management | Tags instances (enemies, pickups, interactables) so systems can find and process them without hardcoded references. Foundation for the Component pattern. Use tags like "Enemy", "Weapon", "DamageZone", "Pickup". | HIGH |
| **RunService** | Game loop hooks | Provides `Heartbeat` (post-physics, ~60Hz) and `Stepped` (pre-physics) events. All game loop logic (wave spawning, enemy AI ticking, projectile updates) hooks into `Heartbeat` on the server. Clients use `RenderStepped` for visual-only updates. | HIGH |
| **Players** | Player lifecycle | `PlayerAdded` / `PlayerRemoving` events drive data loading, character setup, and cleanup. Critical for ProfileStore integration and session management. | HIGH |
| **ReplicatedStorage** | Shared modules and assets | Stores ModuleScripts needed by both client and server (shared types, config tables, utility modules). Also stores RemoteEvent/RemoteFunction instances and cloneable assets (weapon models, pet models, UI templates). | HIGH |
| **ServerStorage** | Server-only assets and modules | Stores server-only ModuleScripts (enemy AI, wave manager, combat resolver, data manager) and server-only assets (map prefabs). Never replicated to clients -- keeps server logic hidden from exploiters. | HIGH |
| **ServerScriptService** | Server script entry point | Contains the single server Script that bootstraps all server modules via the Loader pattern. Also contains server-side Scripts that must run independently (e.g., anti-cheat monitor). | HIGH |
| **StarterPlayerScripts** | Client script entry point | Contains the single client LocalScript that bootstraps all client controllers via the Loader pattern. Runs once per player join. | HIGH |
| **SoundService** | Audio management | Manages 3D spatial audio for weapon fire, explosions, alien sounds, and ambient space atmosphere. Use `SoundGroup` instances for volume control categories (SFX, Music, UI). | HIGH |

### Roblox Engine Services (Client-Side)

| Service | Purpose | Notes | Confidence |
|---------|---------|-------|------------|
| **UserInputService** | Input detection | Detects keyboard, mouse, touch, and gamepad input. Use for weapon firing, aiming, ability activation. Pair with ContextActionService for bindable actions. | HIGH |
| **ContextActionService** | Action binding | Binds input actions to functions with priority handling. Better than raw UserInputService for gameplay actions because it handles input source abstraction and priority conflicts. | HIGH |
| **TweenService** | UI and visual animations | Smooth property transitions for UI elements, damage numbers, health bars, and visual feedback. Runs on client only -- zero network cost. | HIGH |
| **Workspace.CurrentCamera** | Camera control | Custom camera system for the co-op shooter perspective. Whether top-down, third-person, or hybrid, camera manipulation happens via CFrame updates each RenderStepped. | HIGH |

### Community Libraries (via Wally)

| Library | Wally ID | Purpose | Why This Library | Confidence |
|---------|----------|---------|------------------|------------|
| **ProfileStore** | `madstudio/profilestore` | Player data wrapper | Successor to ProfileService by the same author. Session locking prevents data duplication in multi-server scenarios. Auto-saves every 300s (10x fewer DataStore calls than ProfileService). MessagingService integration for faster lock conflict resolution. Luau type support for autocompletion. Backward-compatible with ProfileService data. Use this, not raw DataStoreService, not the older ProfileService. | HIGH |
| **Signal** | `sleitnick/signal@2.0.3` | Custom event system | Direct port of GoodSignal (the community standard). Create custom events for game systems (OnWaveStart, OnEnemyDied, OnCurrencyChanged) without coupling to Roblox instances. Lightweight, typed, and fast. | HIGH |
| **Trove** | `sleitnick/trove@1.8.0` | Cleanup/disposal tracking | Tracks connections, instances, and callbacks for cleanup. Critical for preventing memory leaks when enemies are destroyed, players leave, or UI is torn down. Add signals, connections, and instances to a Trove, then call `trove:Clean()` to dispose everything. | HIGH |
| **Component** | `sleitnick/component@2.4.8` | Tag-based component binding | Binds Luau classes to CollectionService tags. When an instance gets tagged "Enemy", the EnemyComponent class auto-constructs. When the tag is removed, it auto-destructs. Perfect for enemies, pickups, weapons, and any entity that maps to a tagged instance. | HIGH |
| **Loader** | `sleitnick/loader` | Module bootstrapping | Requires all ModuleScripts in a folder and calls a lifecycle method (e.g., `OnStart`) on each. Replaces Knit's bootstrapping with zero framework lock-in. One server Script loads all server services; one client LocalScript loads all client controllers. | HIGH |
| **Net** | `sleitnick/net` | Networking abstraction | Simplifies RemoteEvent/RemoteFunction usage with a cleaner API than raw instances. Reduces boilerplate for client-server communication. Used alongside Loader for the service/controller pattern. | MEDIUM |
| **TableUtil** | `sleitnick/table-util` | Table manipulation helpers | Deep copy, merge, shuffle, filter, map operations on tables. Useful throughout (loot table processing, inventory management, config merging). | MEDIUM |
| **Timer** | `sleitnick/timer@2.0.0` | Interval timers | Heartbeat-based interval timer. Use for wave countdown timers, auto-save intervals, and periodic enemy spawning rather than rolling your own `while task.wait() do` loops. | MEDIUM |
| **TestEZ** | `roblox/testez` | Unit testing framework | BDD-style testing (describe/it/expect). Run tests in Studio or CI. Write tests for combat math, loot probability calculations, wave configuration validation, and data schema migrations. Not optional -- gacha probabilities and economy math must be tested. | MEDIUM |

### Development-Only Tools

| Tool | Purpose | Notes | Confidence |
|------|---------|-------|------------|
| **Roblox Studio Tag Editor Plugin** | Visual CollectionService tag management | Lets you add/remove tags from instances in the Explorer without scripting. Essential for the Component pattern workflow. Install from Creator Marketplace. | MEDIUM |
| **Roblox LSP (VS Code extension)** | IntelliSense, type checking | Provides autocompletion, go-to-definition, and inline type errors for Luau in VS Code. Pair with Selene for comprehensive code quality checking. | HIGH |

---

## Project Structure

### Filesystem Layout (Rojo-managed)

```
galactic-defenders/
  rokit.toml              -- Toolchain versions (rojo, wally, selene, stylua)
  default.project.json    -- Rojo project mapping filesystem to Roblox tree
  wally.toml              -- Package dependencies
  selene.toml             -- Linter config: std = "roblox"
  .stylua.toml            -- Formatter config: syntax = Luau
  .gitignore              -- Ignore Packages/, *.rbxl, *.rbxlx

  src/
    server/               -- Maps to ServerScriptService
      init.server.luau    -- Single server Script: bootstraps all services
      Services/           -- Server-side ModuleScripts (singletons)
        WaveService.luau
        CombatService.luau
        DataService.luau
        EconomyService.luau
        LobbyService.luau
        PetService.luau
        WeaponService.luau
        MonetizationService.luau

    client/               -- Maps to StarterPlayerScripts
      init.client.luau    -- Single client LocalScript: bootstraps all controllers
      Controllers/        -- Client-side ModuleScripts (singletons)
        InputController.luau
        CameraController.luau
        UIController.luau
        WeaponViewController.luau
        AudioController.luau
        PetViewController.luau

    shared/               -- Maps to ReplicatedStorage.Shared
      Types.luau          -- Shared type definitions
      Constants.luau      -- Game constants (weapon stats, wave configs, pet rarities)
      RemoteDefinitions.luau  -- Central registry of all RemoteEvent/Function names
      Utils/              -- Shared utility modules

    assets/               -- Maps to ReplicatedStorage.Assets
      Weapons/            -- Weapon models/animations
      Pets/               -- Pet models
      UI/                 -- UI prefabs
      Effects/            -- VFX prefabs

    server-assets/        -- Maps to ServerStorage
      EnemyModels/        -- Enemy ship models (server-spawned)
      MapPrefabs/         -- Map sections
      ServerModules/      -- Server-only utilities (loot tables, AI configs)

  Packages/               -- Wally output (gitignored, regenerated via `wally install`)
```

### Single-Script Architecture Pattern

The project uses the **single-script architecture** (one server Script, one client LocalScript) with the **Loader** module bootstrapping all services/controllers. This is the standard modern Roblox pattern that replaced multi-script chaos.

**Server bootstrap (`init.server.luau`):**
```luau
local ServerStorage = game:GetService("ServerStorage")
local Loader = require(path.to.Loader)

-- Load all server services and call OnInit, then OnStart
local services = Loader.LoadDescendants(
    script.Services,
    Loader.MatchesName("Service$")
)
Loader.SpawnAll(services, "OnStart")
```

**Client bootstrap (`init.client.luau`):**
```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Loader = require(path.to.Loader)

local controllers = Loader.LoadDescendants(
    script.Controllers,
    Loader.MatchesName("Controller$")
)
Loader.SpawnAll(controllers, "OnStart")
```

---

## Alternatives Considered

| Category | Recommended | Alternative | Why Not the Alternative |
|----------|-------------|-------------|------------------------|
| **Game Framework** | Loader + RbxUtil modules (modular) | Knit | Knit is no longer maintained (confirmed by its creator, Sleitnick). Its creator recommends using the individual RbxUtil modules (Loader, Net, Comm) instead. Knit's monolithic design also makes it harder to debug and provides poor IntelliSense. |
| **Game Framework** | Loader + RbxUtil modules | Flamework (roblox-ts) | Flamework requires roblox-ts (TypeScript transpilation). Adds a compilation step, larger learning curve, and TypeScript-specific debugging pain. Luau's native type system is sufficient for this project scope. |
| **Data Persistence** | ProfileStore | Raw DataStoreService | Raw DataStoreService requires manual implementation of session locking, auto-saving, retry logic, and data migration. ProfileStore handles all of this out of the box. Not using it is reinventing the wheel poorly. |
| **Data Persistence** | ProfileStore | ProfileService (older) | ProfileStore is the successor by the same author. 10x fewer DataStore calls, faster session lock resolution via MessagingService, and Luau type support. ProfileService still works but is legacy. |
| **Data Persistence** | ProfileStore | DataStore2 | DataStore2 uses an ordered backup approach that is less battle-tested at scale than ProfileStore's session-locking approach. ProfileStore is the community standard in 2025/2026. |
| **Networking** | Net (RbxUtil) + raw RemoteEvents | Comm (RbxUtil) | Comm provides a more structured client-server communication layer, but Net is simpler and sufficient for this project. Comm adds complexity only justified for very large codebases. Either works. |
| **External Editor Sync** | Rojo | Argon | Argon is a newer Rojo alternative with some nice features, but Rojo has far more community adoption, documentation, and template support. Stick with the proven tool. |
| **External Editor Sync** | Rojo | Lync | Lync is another sync tool. Smaller community, less documentation. Rojo is the standard. |
| **Toolchain Manager** | Rokit | Foreman | Rokit is the successor to Foreman, created by the Rojo team. Foreman is deprecated in favor of Rokit. |
| **ECS Library** | Component (RbxUtil) + CollectionService | Rocs (full ECS) | Rocs provides a more formal ECS framework but is overkill for this project. The Component + CollectionService tag pattern gives 80% of ECS benefits with 20% of the complexity. Enemies, weapons, and pickups map naturally to tagged instances. |
| **Testing** | TestEZ | Nexus Unit Testing | TestEZ is maintained by Roblox and is the community standard. BDD-style syntax is familiar. Nexus works but has a smaller community. |

---

## What NOT to Use

| Avoid | Why | Use Instead |
|-------|-----|-------------|
| **Knit framework** | Unmaintained. Creator explicitly recommends against it for new projects. Creates framework lock-in with poor IntelliSense. | Loader + Net + Signal + Trove from RbxUtil (modular, maintained) |
| **Raw DataStoreService** (without wrapper) | No session locking means data can be corrupted when players switch servers rapidly. No auto-save means data loss on server crashes. Manual retry logic is error-prone. | ProfileStore |
| **RemoteFunction (server-to-client)** | Exploiters can hang the server by never responding to the callback. This is a well-known denial-of-service vector. | RemoteEvent (server-to-client) with client-side handling. Only use RemoteFunction for client-to-server requests. |
| **`_G` / `shared` global tables** | Global mutable state causes untraceable bugs, race conditions, and makes code impossible to test. | ModuleScript singletons with explicit require() imports |
| **`while task.wait(n) do` loops** | Easy to leak (no cleanup), imprecise timing, no pause/resume. | Timer module from RbxUtil, or RunService.Heartbeat connections tracked in a Trove |
| **Client-side economy/damage calculations** | Exploiters can modify client-side values to give themselves infinite currency, one-shot kills, etc. | Server-authoritative: all damage resolution, currency transactions, and gacha rolls happen on the server. Client only renders results. |
| **PromptProductPurchaseFinished event** | This event fires regardless of purchase success/failure. Using it to grant items causes false grants on failed purchases. | ProcessReceipt callback (the only safe method for processing Developer Product purchases) |
| **roblox-ts** (for this project) | Adds TypeScript transpilation complexity, slower iteration, harder debugging. Luau's type system is sufficient for a project of this scope. | Native Luau with `--!strict` type mode |
| **Foreman** (toolchain manager) | Deprecated. Replaced by Rokit. | Rokit |
| **Multiple standalone Scripts** (scattered architecture) | Leads to load-order dependencies, impossible-to-trace bugs, and duplicated code. | Single-script architecture with Loader bootstrapping ModuleScript services/controllers |

---

## Stack Patterns by Game System

### Wave System
- **Server:** WaveService manages wave state machine (Intermission -> Spawning -> Active -> Complete). Enemy spawn data lives in a config table. Enemies are spawned on server with CollectionService tags.
- **Client:** UI shows wave number, timer, enemy count. No game logic.
- **Key tech:** Timer (wave countdown), Signal (OnWaveStart/OnWaveEnd), Component (EnemyComponent auto-binds to tagged enemies)

### Combat / Weapons
- **Server:** CombatService owns all damage resolution. Client sends "fire weapon" request with aim direction. Server validates (cooldown, ammo, position sanity), performs raycasts, calculates damage, applies to target.
- **Client:** Renders muzzle flash, tracer, hit effects immediately for responsiveness. Server corrections override client state.
- **Key tech:** Raycasting (workspace:Raycast), Net (fire requests), server-side cooldown tracking

### Pet Gacha System
- **Server:** PetService handles all gacha rolls server-side using weighted random selection. Client NEVER determines what pet is received. Rarity weights stored in server-only config. All rolls deduct currency server-side.
- **Client:** Shows gacha animation, receives result from server, displays pet.
- **Key tech:** ProfileStore (pet inventory), MarketplaceService (Robux-purchased gacha tokens), Random (Luau built-in for weighted selection)
- **Policy note:** Roblox requires visible drop rates for loot/gacha mechanics. Display rarity percentages in the UI.

### Economy (Dollars + Stars)
- **Server:** EconomyService is the single authority for all currency transactions. No client can modify balances. Earned Dollars come from wave completion; Stars come from achievements/milestones.
- **Key tech:** ProfileStore (balance persistence), MarketplaceService + ProcessReceipt (Robux purchases of currency packs)

### Lobby / Matchmaking
- **Server:** LobbyService uses MemoryStoreService sorted maps to list available games and queues for matchmaking. When enough players are matched, reserves a server via TeleportService and teleports the party.
- **Key tech:** MemoryStoreService (lobby state), TeleportService (server transfers), MessagingService (cross-server coordination)

### Data Persistence
- **Server:** DataService wraps ProfileStore. Loads player profile on PlayerAdded, releases on PlayerRemoving. All other services read/write through DataService, never directly to DataStore.
- **Schema:** Single profile table per player containing: currencies, weapon unlocks/upgrades, pet inventory, statistics, settings.
- **Key tech:** ProfileStore (session-locked profiles), DataStoreService (underlying, managed by ProfileStore)

---

## Setup / Installation

```bash
# 1. Install Rokit (Windows PowerShell)
Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression

# 2. Initialize project toolchain
rokit init
rokit add rojo-rbx/rojo
rokit add UpliftGames/wally
rokit add Kampfkarren/selene
rokit add JohnnyMorganz/StyLua

# 3. Initialize Rojo project
rojo init galactic-defenders

# 4. Configure Wally dependencies (wally.toml)
# [dependencies]
# ProfileStore = "madstudio/profilestore@*"
# Signal = "sleitnick/signal@2.0.3"
# Trove = "sleitnick/trove@1.8.0"
# Component = "sleitnick/component@2.4.8"
# Loader = "sleitnick/loader@*"
# Net = "sleitnick/net@*"
# TableUtil = "sleitnick/table-util@*"
# Timer = "sleitnick/timer@2.0.0"
# TestEZ = "roblox/testez@*"

# 5. Install packages
wally install

# 6. Configure linter (selene.toml)
# std = "roblox"

# 7. Configure formatter (.stylua.toml)
# column_width = 120
# line_endings = "Unix"
# indent_type = "Tabs"
# indent_width = 4
# quote_style = "AutoPreferDouble"
# call_parentheses = "Always"

# 8. Start Rojo sync (connects VS Code to Roblox Studio)
rojo serve
```

---

## Version Compatibility Notes

| Component | Compatible With | Notes |
|-----------|-----------------|-------|
| ProfileStore | DataStoreService (engine) | ProfileStore manages DataStoreService calls internally. Do not make raw DataStore calls to the same keys ProfileStore manages. |
| ProfileStore | ProfileService data | Profiles created by ProfileService can be loaded by ProfileStore. Migration path exists. Reverse is limited. |
| Rojo v7 | Rokit (latest) | Rokit manages Rojo installation. Ensure `rokit.toml` pins Rojo to v7.x. |
| Wally packages | Rojo project | Wally outputs to `Packages/` folder. Rojo `default.project.json` must map this folder into ReplicatedStorage or ServerStorage as appropriate. |
| Selene | Roblox std | Set `std = "roblox"` in `selene.toml`. Selene auto-generates the Roblox standard library file on first run. |
| StyLua | Luau syntax | Set `syntax = "Luau"` in `.stylua.toml` to ensure Luau-specific syntax (type annotations, string interpolation) is formatted correctly. |
| Component (RbxUtil) | CollectionService | Component class listens for CollectionService tag add/remove events. Tags set in Studio or via script both work. |

---

## Sources

### Official Documentation (HIGH confidence)
- [Roblox Creator Documentation - DataStoreService](https://create.roblox.com/docs/reference/engine/classes/DataStoreService)
- [Roblox Creator Documentation - Developer Products](https://create.roblox.com/docs/production/monetization/developer-products)
- [Roblox Creator Documentation - MemoryStoreService](https://create.roblox.com/docs/reference/engine/classes/MemoryStoreService)
- [Roblox Creator Documentation - CollectionService](https://create.roblox.com/docs/reference/engine/classes/CollectionService)
- [Roblox Creator Documentation - Parallel Luau](https://create.roblox.com/docs/scripting/multithreading)
- [Roblox Creator Docs - Game Passes](https://github.com/Roblox/creator-docs/blob/main/content/en-us/production/monetization/game-passes.md)
- [Rojo Documentation v7](https://rojo.space/docs/v7/)

### Library Documentation (HIGH confidence)
- [ProfileStore Documentation](https://madstudioroblox.github.io/ProfileStore/)
- [ProfileService Documentation](https://madstudioroblox.github.io/ProfileService/)
- [RbxUtil Documentation](https://sleitnick.github.io/RbxUtil/)
- [RbxUtil GitHub - Package versions and Wally IDs](https://github.com/Sleitnick/RbxUtil)
- [Knit GitHub (archived reference)](https://github.com/Sleitnick/Knit)
- [TestEZ Documentation](https://roblox.github.io/testez/)
- [Selene Documentation](https://kampfkarren.github.io/selene/)
- [Rokit GitHub](https://github.com/rojo-rbx/rokit)

### Community Sources (MEDIUM confidence)
- [DevForum: Best Practices Handbook](https://devforum.roblox.com/t/best-practices-handbook/2593598)
- [DevForum: DataStoreService vs ProfileService comparison](https://devforum.roblox.com/t/datastoreservice-vs-profileservice-which-should-you-use-for-your-game/3582901)
- [DevForum: Is Knit Framework still reliable?](https://devforum.roblox.com/t/is-the-knit-framework-still-reliable/3386821)
- [DevForum: Service Registry Design Pattern](https://devforum.roblox.com/t/the-service-registry-design-pattern-in-roblox-luau-a-comprehensive-guide/3614490)
- [DevForum: Single Script Architecture](https://devforum.roblox.com/t/single-script-architecture/3659625)
- [DevForum: How to secure RemoteEvents](https://devforum.roblox.com/t/how-to-secure-your-remoteevent-and-remotefunction/3345363)
- [DevForum: MatchMaker module (2025)](https://devforum.roblox.com/t/betav022025-matchmaker-a-flexible-matchmaking-module-built-on-promises-and-memorystores/3663545)
- [DevForum: Tower Defense architecture guide](https://devforum.roblox.com/t/an-in-depth-guide-to-a-tower-defense-game-part-1/3019857)
- [DevForum: Lootbox policies discussion](https://devforum.roblox.com/t/lootbox-chances-is-this-allowed/2840972)
- [DevForum: Chance module for random items](https://devforum.roblox.com/t/chance-easy-random-items-luck-modifiers/2806263)
- [GitHub: Advanced Roblox Project Setup template](https://github.com/AridAjd/GameTemplate)
- [GitHub: Rokit + Rojo + Wally template](https://github.com/Ferxas/RokitRojoTemplateProject)

---

*Stack research for: Galactic Defenders (Roblox co-op wave shooter)*
*Researched: 2026-02-19*
