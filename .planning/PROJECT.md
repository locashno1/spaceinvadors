# Galactic Defenders

## What This Is

A 3D co-op Space Invaders game for Roblox where up to 8 players defend a floating space station against waves of alien spaceships. Players earn dual currencies (Dollars and Stars) to buy weapons, upgrades, and gacha-style pet eggs. The game features a retro-futuristic neon art style, blending classic arcade aesthetics with modern 3D Roblox environments.

## Core Value

Players experience satisfying wave-based co-op combat — shooting aliens together on a space station must feel fun, responsive, and rewarding from the very first wave.

## Requirements

### Validated

(None yet — ship to validate)

### Active

- [ ] 3D space station defense base with retro-futuristic neon aesthetic
- [ ] Free 3D player movement on the station (walk, jump, cover) with switchable First/Third-Person camera
- [ ] Wave-based enemy spawning system with escalating difficulty (6 enemy types + bosses every 10 waves)
- [ ] Manual aiming and shooting with raycasting/projectile hit detection
- [ ] 7 distinct weapons with unique stats (damage, fire rate, range, special effects)
- [ ] Weapon upgrade system (damage, fire rate, range — 3 tiers each)
- [ ] Dual currency: Dollars (per kill) and Stars (rare drops, collectible on field)
- [ ] Weapon Shop NPC for buying weapons and upgrades with Dollars
- [ ] Egg Shop NPC for buying gacha eggs with Stars
- [ ] Pet system with 5 rarity tiers giving passive combat buffs
- [ ] Player HP (100) with respawn after 5 seconds on death
- [ ] Base HP (1000) — aliens that reach the base deal damage
- [ ] 8-player co-op with enemy scaling based on player count
- [ ] Lobby system — players wait, game starts when ready or timer expires
- [ ] Tutorial waves (1-2 guided waves) for new players
- [ ] Wave checkpoint system — resume from last boss wave beaten on return
- [ ] Game Over on base destruction or all players dead simultaneously — restart from Wave 1, keep earned currencies/items
- [ ] Endless waves after Wave 20 with scaling difficulty for highscore chasing
- [ ] Full HUD: player HP, base HP, currency counters, active weapon, active pet, wave info, killfeed, scoreboard
- [ ] Robux shop for purchasing Dollars and Stars with real money
- [ ] Persistent data: currencies, weapons, pet collection, wave checkpoints, highscores via DataStoreService
- [ ] Space skybox with stars, nebulae, distant planets
- [ ] Shop area, spawn zone, defense turrets/trenches on the station
- [ ] Aliens approach from multiple directions (front, sides, above)
- [ ] 30-second intermission between waves with countdown timer
- [ ] Individual Dollar earnings (killer gets credit), Stars are first-come-first-serve pickups
- [ ] Mid-session join support — new players start with base equipment
- [ ] Pet inventory management — 1 active pet, swap anytime, recycle duplicates for Stars

### Out of Scope

- PvP modes — this is purely co-op
- Flying/jetpack movement for players — players stay on the station
- Real-time chat system beyond Roblox default
- Mobile-specific controls optimization (standard Roblox mobile support only)
- Clan/guild system
- Leaderboards beyond in-game scoreboard (no global leaderboards in v1)

## Context

- **Platform:** Roblox (Lua/Luau, Roblox Studio)
- **Target audience:** Roblox players who enjoy co-op wave shooters, tower defense, and pet collection mechanics
- **Inspiration:** Classic Space Invaders reimagined in 3D with modern Roblox game design patterns (dual currency, gacha pets, upgrade loops)
- **Art direction:** Retro-futuristic — neon colors, pixel-inspired visual effects, blend of classic arcade and modern 3D
- **Server model:** 8-player dedicated servers via Roblox matchmaking
- **Session model:** Lobby → Tutorial (first-time) → Waves → Game Over → Lobby. Progress persists across sessions via DataStoreService.

## Constraints

- **Platform:** Roblox Studio / Luau only — all code must run within Roblox's ecosystem
- **Server capacity:** Max 8 players per server (Roblox Place settings)
- **Data persistence:** Must use Roblox DataStoreService — no external databases
- **Monetization:** Robux purchases must comply with Roblox marketplace guidelines
- **Performance:** Must run smoothly with 8 players and 50+ active enemy instances
- **Client-Server:** Critical game logic (damage, economy, loot) must be server-authoritative to prevent exploits

## Key Decisions

| Decision | Rationale | Outcome |
|----------|-----------|---------|
| Retro-futuristic neon art style | Strong visual identity, differentiates from realistic Roblox shooters | — Pending |
| Lobby before game start | Allows matchmaking, prevents solo players from starting alone | — Pending |
| Robux shop for currencies | Monetization strategy, faster progression for paying players | — Pending |
| Game Over restarts from Wave 1 | Creates tension and stakes — currencies/items persist as consolation | — Pending |
| Wave checkpoints at boss waves | Returning players don't lose all progress, but must earn continuation | — Pending |
| Tutorial waves for new players | Reduces churn from confusion, teaches core mechanics gently | — Pending |
| Server-authoritative economy | Prevents exploits on currency/items — critical for monetized game | — Pending |

---
*Last updated: 2026-02-19 after initialization*
