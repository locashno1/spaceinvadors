# Requirements: Galactic Defenders

**Defined:** 2026-02-19
**Core Value:** Players experience satisfying wave-based co-op combat -- shooting aliens together on a space station must feel fun, responsive, and rewarding from the very first wave.

## v1 Requirements

Requirements for initial release. Each maps to roadmap phases.

### Infrastructure

- [ ] **INFRA-01**: Project uses Rojo + Wally for filesystem-based development with Git version control
- [ ] **INFRA-02**: Single-script bootstrap architecture (one server Script, one client LocalScript, ModuleScript services)
- [ ] **INFRA-03**: Player data persists across sessions via ProfileStore with session locking
- [ ] **INFRA-04**: BindToClose saves all player data safely on server shutdown (parallel saves, 5s safety wait)
- [ ] **INFRA-05**: Every RemoteEvent handler validates types, enforces cooldowns, and rejects malformed data
- [ ] **INFRA-06**: All game logic (damage, economy, loot, purchases) runs server-side -- clients send intent only

### Combat & Waves

- [ ] **CMBT-01**: Game progresses through 20+ waves of increasing difficulty with escalating enemy count, HP, and speed
- [x] **CMBT-02**: Scout enemy type -- small, slow, flies directly toward base, low HP, no attack
- [x] **CMBT-03**: Hunter enemy type -- medium, shoots laser projectiles at players, medium HP
- [x] **CMBT-04**: Bomber enemy type -- large, slow, drops explosive AoE charges, high HP
- [x] **CMBT-05**: Shield Drone enemy type -- generates protective shield around nearby aliens, must be destroyed first
- [x] **CMBT-06**: Sprinter enemy type -- very fast, zigzag flight pattern, low HP, hard to hit
- [x] **CMBT-07**: Boss (Mothership) appears every 10 waves with multiple attack phases and weak points
- [x] **CMBT-08**: Enemies use custom NPC system (data-driven server, batched client rendering) -- not Humanoids
- [x] **CMBT-09**: Aliens approach from multiple directions -- front, sides, and above
- [x] **CMBT-10**: Player has 100 HP, takes damage from alien projectiles and collisions
- [x] **CMBT-11**: Dead player respawns after 5 seconds in the spawn zone
- [x] **CMBT-12**: Base has 1000 HP -- aliens that reach the base deal damage to it
- [x] **CMBT-13**: Game Over when base is destroyed or all players are dead simultaneously
- [x] **CMBT-14**: Endless waves after Wave 20 with continuously scaling difficulty for highscore chasing
- [ ] **CMBT-15**: 30-second intermission between waves with countdown timer display
- [x] **CMBT-16**: Enemy positions synced to clients via UnreliableRemoteEvent at 10Hz with compressed data

### Weapons

- [x] **WEAP-01**: Laser Pistol -- free starter weapon, 10 damage, medium fire rate
- [x] **WEAP-02**: Plasma Rifle -- 25$, 20 damage, medium fire rate, higher damage
- [x] **WEAP-03**: Gatling Laser -- 50$, 8 damage, very high fire rate, rapid fire
- [x] **WEAP-04**: Rocket Launcher -- 75$, 80 damage, slow fire rate, AoE explosion
- [x] **WEAP-05**: Railgun -- 100$, 150 damage, very slow fire rate, penetrates multiple enemies
- [x] **WEAP-06**: EMP Blaster -- 60$, 5 damage, medium fire rate, disables shields
- [x] **WEAP-07**: Frost Ray -- 40$, 12 damage, high fire rate, slows enemies
- [x] **WEAP-08**: Player aims and shoots manually in 3D with equipped weapon
- [x] **WEAP-09**: Hit detection via server-authoritative raycasting (client sends aim direction, server validates)
- [x] **WEAP-10**: Each weapon upgradeable: damage +20%, fire rate +20%, range +30% -- max 3 tiers each
- [x] **WEAP-11**: Weapon upgrades purchased with Dollars at the Weapon Shop

### Economy

- [x] **ECON-01**: Player earns 1 Dollar per alien kill (last-hit credit)
- [x] **ECON-02**: Boss kills award 10 Dollars to the killing player
- [x] **ECON-03**: Wave completion bonus: 5 Dollars per surviving player
- [x] **ECON-04**: Stars drop from destroyed aliens (10% chance) as glowing collectibles on the field
- [x] **ECON-05**: Boss aliens guarantee 3-5 Star drops
- [x] **ECON-06**: Stars are first-come-first-serve pickups -- any player can collect them
- [x] **ECON-07**: Dollar and Star balances persist across sessions
- [x] **ECON-08**: Weapon Shop NPC sells weapons and upgrades for Dollars
- [x] **ECON-09**: Economy model with currency sinks to prevent hyperinflation at high waves

### Multiplayer & Lobby

- [x] **MULT-01**: Server supports up to 8 simultaneous players
- [x] **MULT-02**: Lobby area where players wait before game starts (ready system or timer)
- [x] **MULT-03**: TeleportService transfers players from lobby to game server
- [x] **MULT-04**: Enemy count and strength scales with number of active players
- [x] **MULT-05**: Players can join mid-session -- new players start with base equipment
- [x] **MULT-06**: If a player leaves, enemy difficulty does not reduce
- [x] **MULT-07**: MemoryStoreService-based matchmaking for lobby queues

### Monetization

- [x] **MNTZ-01**: Robux shop where players can purchase Dollars with Robux
- [x] **MNTZ-02**: Robux shop where players can purchase Stars with Robux
- [x] **MNTZ-03**: VIP Game Pass with cosmetic/convenience perks (no direct power advantage)
- [x] **MNTZ-04**: 2x Currency Game Pass -- doubles Dollar and Star earnings
- [x] **MNTZ-05**: MarketplaceService ProcessReceipt handles all Robux transactions server-side with idempotency
- [x] **MNTZ-06**: No pay-to-win -- all weapons and gameplay content earnable through gameplay

### UI / HUD

- [x] **HUD-01**: Player HP bar displayed top-left
- [x] **HUD-02**: Base HP bar displayed top-center (large, prominent)
- [x] **HUD-03**: Dollar counter displayed top-right
- [x] **HUD-04**: Star counter displayed next to Dollar counter
- [x] **HUD-05**: Active weapon + ammo/cooldown displayed bottom-center
- [x] **HUD-06**: Wave info displayed: "WAVE 12 / ENEMIES: 23 REMAINING" under base HP
- [x] **HUD-07**: Killfeed on right side showing who destroyed which enemy
- [x] **HUD-08**: Scoreboard on Tab key showing kills, dollars, and wave per player
- [x] **HUD-09**: Wave countdown between waves: "WAVE 7 STARTS IN 15..."
- [x] **HUD-10**: Mobile-compatible UI with touch-friendly buttons (min 44px), responsive layouts
- [x] **HUD-11**: Switchable First-Person / Third-Person camera

### Environment

- [x] **ENV-01**: Floating space station / asteroid base as the central play area
- [x] **ENV-02**: Space skybox with stars, nebulae, and distant planets
- [x] **ENV-03**: Retro-futuristic neon art style -- neon colors, pixel-inspired effects
- [x] **ENV-04**: Multiple elevated positions and trenches for tactical advantage
- [x] **ENV-05**: Clearly marked shop area with Weapon Shop NPC
- [x] **ENV-06**: Protected spawn zone for player spawning and preparation
- [x] **ENV-07**: Sound design -- weapon SFX, enemy death sounds, wave start/end jingles, retro-synth ambient music

### Player Systems

- [x] **PLYR-01**: Tutorial waves (1-2 guided waves) teaching movement, shooting, and shop for new players
- [x] **PLYR-02**: Wave checkpoint system -- player can resume from last boss wave beaten (wave 10, 20, etc.)
- [x] **PLYR-03**: Game Over restarts from Wave 1 -- player keeps all earned currencies, weapons, and items
- [x] **PLYR-04**: Settings menu with graphics quality, audio volume, control sensitivity options
- [x] **PLYR-05**: Daily login rewards on 7-day non-punitive cycle (no penalty for missed days)
- [x] **PLYR-06**: Promo codes system redeemable for currencies and items
- [x] **PLYR-07**: Achievement/badge system using Roblox BadgeService (kill milestones, wave milestones, etc.)
- [x] **PLYR-08**: Persistent highscore tracking per player

## v2 Requirements

Deferred to future release. Tracked but not in current roadmap.

### Pet / Gacha System

- **PET-01**: Egg Shop NPC selling 3 egg tiers (Basic 5 Stars, Rare 15 Stars, Legendary 40 Stars)
- **PET-02**: 5 pet rarity tiers (Common, Uncommon, Rare, Epic, Legendary) with weighted drop rates
- **PET-03**: Pets hover beside player and provide passive combat buffs (damage, fire rate, speed)
- **PET-04**: 1 active pet at a time, swappable from inventory
- **PET-05**: Duplicate pets recyclable for Stars (25% of egg price)
- **PET-06**: PolicyService compliance -- visible drop rates, paid random items check
- **PET-07**: Egg hatching animation

### Advanced Features

- **ADV-01**: Pet fusion/evolution -- combine 3 of same tier for 1 of next tier
- **ADV-02**: Season/battle pass with free + premium track (30-50 tiers)
- **ADV-03**: Team roles / class system (Tank, DPS, Support, Engineer)
- **ADV-04**: Interactive station mechanics (power routing, turret placement, hull repair)
- **ADV-05**: Multiple arena maps for variety
- **ADV-06**: Difficulty modifiers (Double HP, Speed Rush, No Respawn, Elite Enemies)
- **ADV-07**: Cosmetic weapon skins and player effects
- **ADV-08**: Weapon special abilities on cooldown (freeze, gravity well, chain lightning)

## Out of Scope

Explicitly excluded. Documented to prevent scope creep.

| Feature | Reason |
|---------|--------|
| PvP mode | Balancing nightmare, splits player base, creates toxicity in co-op game |
| Player trading system | Enables real-money trading (RMT), scam vectors, duplication exploits |
| Pay-to-win weapons | Community aggressively punishes P2W, causes player exodus |
| Open world exploration | Scope explosion, completely different game |
| 20+ player servers | Network bandwidth and performance breakdown |
| Complex skill trees | Young audience gets overwhelmed, analysis paralysis |
| Chat-based commands | Exploitable, hard to moderate, confusing UX |
| Infinite/event currencies | Confuses players, dilutes value, becomes useless post-event |
| Real-time crafting system | Inventory management becomes the game, massive complexity |
| Flying/jetpack for players | Players stay on the station -- core design decision |

## Traceability

Which phases cover which requirements. Updated during roadmap creation.

| Requirement | Phase | Status |
|-------------|-------|--------|
| INFRA-01 | Phase 1 | Pending |
| INFRA-02 | Phase 1 | Pending |
| INFRA-03 | Phase 1 | Pending |
| INFRA-04 | Phase 1 | Pending |
| INFRA-05 | Phase 1 | Pending |
| INFRA-06 | Phase 1 | Pending |
| ENV-01 | Phase 2 | Complete |
| ENV-02 | Phase 2 | Complete |
| ENV-03 | Phase 2 | Complete |
| ENV-04 | Phase 2 | Complete |
| ENV-05 | Phase 2 | Complete |
| ENV-06 | Phase 2 | Complete |
| ENV-07 | Phase 2 | Complete |
| CMBT-01 | Phase 3 | In Progress |
| CMBT-02 | Phase 3 | Complete |
| CMBT-03 | Phase 3 | Complete |
| CMBT-08 | Phase 3 | Complete |
| CMBT-09 | Phase 3 | In Progress |
| CMBT-10 | Phase 3 | Complete |
| CMBT-11 | Phase 3 | Complete |
| CMBT-12 | Phase 3 | Complete |
| CMBT-13 | Phase 3 | Complete |
| CMBT-15 | Phase 3 | In Progress |
| CMBT-16 | Phase 3 | Complete |
| WEAP-01 | Phase 4 | Complete |
| WEAP-02 | Phase 4 | Complete |
| WEAP-03 | Phase 4 | Complete |
| WEAP-04 | Phase 4 | Complete |
| WEAP-05 | Phase 4 | Complete |
| WEAP-06 | Phase 4 | Complete |
| WEAP-07 | Phase 4 | Complete |
| WEAP-08 | Phase 4 | Complete |
| WEAP-09 | Phase 4 | Complete |
| HUD-01 | Phase 5 | Complete |
| HUD-02 | Phase 5 | Complete |
| HUD-03 | Phase 5 | Complete |
| HUD-04 | Phase 5 | Complete |
| HUD-05 | Phase 5 | Complete |
| HUD-06 | Phase 5 | Complete |
| HUD-07 | Phase 5 | Complete |
| HUD-08 | Phase 5 | Complete |
| HUD-09 | Phase 5 | Complete |
| HUD-10 | Phase 5 | Complete |
| HUD-11 | Phase 5 | Complete |
| CMBT-04 | Phase 6 | Complete |
| CMBT-05 | Phase 6 | Complete |
| CMBT-06 | Phase 6 | Complete |
| CMBT-07 | Phase 6 | Complete |
| CMBT-14 | Phase 6 | Complete |
| ECON-01 | Phase 7 | Complete |
| ECON-02 | Phase 7 | Complete |
| ECON-03 | Phase 7 | Complete |
| ECON-04 | Phase 7 | Complete |
| ECON-05 | Phase 7 | Complete |
| ECON-06 | Phase 7 | Complete |
| ECON-07 | Phase 7 | Complete |
| ECON-08 | Phase 7 | Complete |
| ECON-09 | Phase 7 | Complete |
| WEAP-10 | Phase 7 | Complete |
| WEAP-11 | Phase 7 | Complete |
| MULT-01 | Phase 8 | Complete |
| MULT-02 | Phase 8 | Complete |
| MULT-03 | Phase 8 | Complete |
| MULT-04 | Phase 8 | Complete |
| MULT-05 | Phase 8 | Complete |
| MULT-06 | Phase 8 | Complete |
| MULT-07 | Phase 8 | Complete |
| MNTZ-01 | Phase 9 | Complete |
| MNTZ-02 | Phase 9 | Complete |
| MNTZ-03 | Phase 9 | Complete |
| MNTZ-04 | Phase 9 | Complete |
| MNTZ-05 | Phase 9 | Complete |
| MNTZ-06 | Phase 9 | Complete |
| PLYR-01 | Phase 10 | Complete |
| PLYR-02 | Phase 10 | Complete |
| PLYR-03 | Phase 10 | Complete |
| PLYR-04 | Phase 10 | Complete |
| PLYR-05 | Phase 10 | Complete |
| PLYR-06 | Phase 10 | Complete |
| PLYR-07 | Phase 10 | Complete |
| PLYR-08 | Phase 10 | Complete |

**Coverage:**
- v1 requirements: 81 total
- Mapped to phases: 81
- Unmapped: 0

---
*Requirements defined: 2026-02-19*
*Last updated: 2026-02-23 after 03-01 plan execution*
