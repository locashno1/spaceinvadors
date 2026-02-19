# Requirements: Galactic Defenders

**Defined:** 2026-02-19
**Core Value:** Players experience satisfying wave-based co-op combat — shooting aliens together on a space station must feel fun, responsive, and rewarding from the very first wave.

## v1 Requirements

Requirements for initial release. Each maps to roadmap phases.

### Infrastructure

- [ ] **INFRA-01**: Project uses Rojo + Wally for filesystem-based development with Git version control
- [ ] **INFRA-02**: Single-script bootstrap architecture (one server Script, one client LocalScript, ModuleScript services)
- [ ] **INFRA-03**: Player data persists across sessions via ProfileStore with session locking
- [ ] **INFRA-04**: BindToClose saves all player data safely on server shutdown (parallel saves, 5s safety wait)
- [ ] **INFRA-05**: Every RemoteEvent handler validates types, enforces cooldowns, and rejects malformed data
- [ ] **INFRA-06**: All game logic (damage, economy, loot, purchases) runs server-side — clients send intent only

### Combat & Waves

- [ ] **CMBT-01**: Game progresses through 20+ waves of increasing difficulty with escalating enemy count, HP, and speed
- [ ] **CMBT-02**: Scout enemy type — small, slow, flies directly toward base, low HP, no attack
- [ ] **CMBT-03**: Hunter enemy type — medium, shoots laser projectiles at players, medium HP
- [ ] **CMBT-04**: Bomber enemy type — large, slow, drops explosive AoE charges, high HP
- [ ] **CMBT-05**: Shield Drone enemy type — generates protective shield around nearby aliens, must be destroyed first
- [ ] **CMBT-06**: Sprinter enemy type — very fast, zigzag flight pattern, low HP, hard to hit
- [ ] **CMBT-07**: Boss (Mothership) appears every 10 waves with multiple attack phases and weak points
- [ ] **CMBT-08**: Enemies use custom NPC system (data-driven server, batched client rendering) — not Humanoids
- [ ] **CMBT-09**: Aliens approach from multiple directions — front, sides, and above
- [ ] **CMBT-10**: Player has 100 HP, takes damage from alien projectiles and collisions
- [ ] **CMBT-11**: Dead player respawns after 5 seconds in the spawn zone
- [ ] **CMBT-12**: Base has 1000 HP — aliens that reach the base deal damage to it
- [ ] **CMBT-13**: Game Over when base is destroyed or all players are dead simultaneously
- [ ] **CMBT-14**: Endless waves after Wave 20 with continuously scaling difficulty for highscore chasing
- [ ] **CMBT-15**: 30-second intermission between waves with countdown timer display
- [ ] **CMBT-16**: Enemy positions synced to clients via UnreliableRemoteEvent at 10Hz with compressed data

### Weapons

- [ ] **WEAP-01**: Laser Pistol — free starter weapon, 10 damage, medium fire rate
- [ ] **WEAP-02**: Plasma Rifle — 25$, 20 damage, medium fire rate, higher damage
- [ ] **WEAP-03**: Gatling Laser — 50$, 8 damage, very high fire rate, rapid fire
- [ ] **WEAP-04**: Rocket Launcher — 75$, 80 damage, slow fire rate, AoE explosion
- [ ] **WEAP-05**: Railgun — 100$, 150 damage, very slow fire rate, penetrates multiple enemies
- [ ] **WEAP-06**: EMP Blaster — 60$, 5 damage, medium fire rate, disables shields
- [ ] **WEAP-07**: Frost Ray — 40$, 12 damage, high fire rate, slows enemies
- [ ] **WEAP-08**: Player aims and shoots manually in 3D with equipped weapon
- [ ] **WEAP-09**: Hit detection via server-authoritative raycasting (client sends aim direction, server validates)
- [ ] **WEAP-10**: Each weapon upgradeable: damage +20%, fire rate +20%, range +30% — max 3 tiers each
- [ ] **WEAP-11**: Weapon upgrades purchased with Dollars at the Weapon Shop

### Economy

- [ ] **ECON-01**: Player earns 1 Dollar per alien kill (last-hit credit)
- [ ] **ECON-02**: Boss kills award 10 Dollars to the killing player
- [ ] **ECON-03**: Wave completion bonus: 5 Dollars per surviving player
- [ ] **ECON-04**: Stars drop from destroyed aliens (10% chance) as glowing collectibles on the field
- [ ] **ECON-05**: Boss aliens guarantee 3-5 Star drops
- [ ] **ECON-06**: Stars are first-come-first-serve pickups — any player can collect them
- [ ] **ECON-07**: Dollar and Star balances persist across sessions
- [ ] **ECON-08**: Weapon Shop NPC sells weapons and upgrades for Dollars
- [ ] **ECON-09**: Economy model with currency sinks to prevent hyperinflation at high waves

### Multiplayer & Lobby

- [ ] **MULT-01**: Server supports up to 8 simultaneous players
- [ ] **MULT-02**: Lobby area where players wait before game starts (ready system or timer)
- [ ] **MULT-03**: TeleportService transfers players from lobby to game server
- [ ] **MULT-04**: Enemy count and strength scales with number of active players
- [ ] **MULT-05**: Players can join mid-session — new players start with base equipment
- [ ] **MULT-06**: If a player leaves, enemy difficulty does not reduce
- [ ] **MULT-07**: MemoryStoreService-based matchmaking for lobby queues

### Monetization

- [ ] **MNTZ-01**: Robux shop where players can purchase Dollars with Robux
- [ ] **MNTZ-02**: Robux shop where players can purchase Stars with Robux
- [ ] **MNTZ-03**: VIP Game Pass with cosmetic/convenience perks (no direct power advantage)
- [ ] **MNTZ-04**: 2x Currency Game Pass — doubles Dollar and Star earnings
- [ ] **MNTZ-05**: MarketplaceService ProcessReceipt handles all Robux transactions server-side with idempotency
- [ ] **MNTZ-06**: No pay-to-win — all weapons and gameplay content earnable through gameplay

### UI / HUD

- [ ] **HUD-01**: Player HP bar displayed top-left
- [ ] **HUD-02**: Base HP bar displayed top-center (large, prominent)
- [ ] **HUD-03**: Dollar counter displayed top-right
- [ ] **HUD-04**: Star counter displayed next to Dollar counter
- [ ] **HUD-05**: Active weapon + ammo/cooldown displayed bottom-center
- [ ] **HUD-06**: Wave info displayed: "WAVE 12 / ENEMIES: 23 REMAINING" under base HP
- [ ] **HUD-07**: Killfeed on right side showing who destroyed which enemy
- [ ] **HUD-08**: Scoreboard on Tab key showing kills, dollars, and wave per player
- [ ] **HUD-09**: Wave countdown between waves: "WAVE 7 STARTS IN 15..."
- [ ] **HUD-10**: Mobile-compatible UI with touch-friendly buttons (min 44px), responsive layouts
- [ ] **HUD-11**: Switchable First-Person / Third-Person camera

### Environment

- [ ] **ENV-01**: Floating space station / asteroid base as the central play area
- [ ] **ENV-02**: Space skybox with stars, nebulae, and distant planets
- [ ] **ENV-03**: Retro-futuristic neon art style — neon colors, pixel-inspired effects
- [ ] **ENV-04**: Multiple elevated positions and trenches for tactical advantage
- [ ] **ENV-05**: Clearly marked shop area with Weapon Shop NPC
- [ ] **ENV-06**: Protected spawn zone for player spawning and preparation
- [ ] **ENV-07**: Sound design — weapon SFX, enemy death sounds, wave start/end jingles, retro-synth ambient music

### Player Systems

- [ ] **PLYR-01**: Tutorial waves (1-2 guided waves) teaching movement, shooting, and shop for new players
- [ ] **PLYR-02**: Wave checkpoint system — player can resume from last boss wave beaten (wave 10, 20, etc.)
- [ ] **PLYR-03**: Game Over restarts from Wave 1 — player keeps all earned currencies, weapons, and items
- [ ] **PLYR-04**: Settings menu with graphics quality, audio volume, control sensitivity options
- [ ] **PLYR-05**: Daily login rewards on 7-day non-punitive cycle (no penalty for missed days)
- [ ] **PLYR-06**: Promo codes system redeemable for currencies and items
- [ ] **PLYR-07**: Achievement/badge system using Roblox BadgeService (kill milestones, wave milestones, etc.)
- [ ] **PLYR-08**: Persistent highscore tracking per player

## v2 Requirements

Deferred to future release. Tracked but not in current roadmap.

### Pet / Gacha System

- **PET-01**: Egg Shop NPC selling 3 egg tiers (Basic 5★, Rare 15★, Legendary 40★)
- **PET-02**: 5 pet rarity tiers (Common, Uncommon, Rare, Epic, Legendary) with weighted drop rates
- **PET-03**: Pets hover beside player and provide passive combat buffs (damage, fire rate, speed)
- **PET-04**: 1 active pet at a time, swappable from inventory
- **PET-05**: Duplicate pets recyclable for Stars (25% of egg price)
- **PET-06**: PolicyService compliance — visible drop rates, paid random items check
- **PET-07**: Egg hatching animation

### Advanced Features

- **ADV-01**: Pet fusion/evolution — combine 3 of same tier for 1 of next tier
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
| Flying/jetpack for players | Players stay on the station — core design decision |

## Traceability

Which phases cover which requirements. Updated during roadmap creation.

| Requirement | Phase | Status |
|-------------|-------|--------|
| (Populated during roadmap creation) | | |

**Coverage:**
- v1 requirements: 63 total
- Mapped to phases: 0
- Unmapped: 63

---
*Requirements defined: 2026-02-19*
*Last updated: 2026-02-19 after initial definition*
