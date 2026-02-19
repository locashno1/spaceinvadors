# Feature Research: Galactic Defenders

**Domain:** Roblox co-op wave shooter / tower defense hybrid
**Researched:** 2026-02-19
**Confidence:** MEDIUM -- based on competitor analysis of Tower Defense Simulator, All Star Tower Defense, Zombie Rush, Dungeon Quest, Pet Simulator X, and broader Roblox ecosystem patterns. Most findings verified across multiple sources (wiki pages, developer forums, game pages).

---

## Feature Landscape

### Table Stakes (Users Expect These)

Features Roblox players assume exist in any wave-based co-op game. Missing these means players leave within minutes.

| Feature | Why Expected | Complexity | Notes |
|---------|--------------|------------|-------|
| **Wave-based enemy progression** | Core genre loop. Every competitor (TDS, Zombie Rush, ASTD) escalates difficulty per wave. Players expect "easy start, hard finish." | MEDIUM | Must support 20-40+ waves with scaling HP/speed/count. Boss waves every 5-10 waves are standard. |
| **Co-op multiplayer (4-8 players)** | Roblox is social-first. Zombie Rush supports 6 players, TDS supports up to 4. Playing with friends is the #1 reason people stay. | HIGH | Requires lobby system, teleport service, server sync. 8 players is ambitious -- start with 4, scale to 8. |
| **Lobby hub with matchmaking** | TDS, Dungeon Quest, ASTD all have lobby areas. Players expect a social space to gear up before combat. | MEDIUM | Dungeon Quest lobby has: blacksmith, merchant, leaderboard, party formation, daily rewards NPC. This is the standard. |
| **Weapon variety (5+ weapons)** | Every shooter needs loadout choice. Dungeon Quest has entire weapon rarity tiers. Zombie Rush has melee + ranged + explosives. | MEDIUM | 7 weapons is good for launch. Each needs distinct feel (DPS, AoE, range, utility). |
| **Weapon upgrade system** | Dungeon Quest has blacksmith upgrades. TDS has tower upgrade tiers (1-5). Players expect gear to get stronger over time. | MEDIUM | Straightforward stat scaling (damage, fire rate, range). Exponential cost curve keeps economy healthy. |
| **Dual currency economy** | TDS has Coins + Gems. ASTD has Coins + Gems + Stardust. Pet Sim X has 5+ currencies. Two currencies minimum is standard. | LOW | Dollars (earned in-game) + Stars (premium/hard-earn) is a solid proven pattern. |
| **Data persistence (saves)** | DataStoreService is expected. Players quit immediately if progress is lost. Every successful Roblox game saves data. | HIGH | Use UpdateAsync with pcall error handling. Consolidate into one table per player. Rate limit awareness is critical. |
| **Leaderboard / stats display** | Standard Roblox leaderstats (kills, wave, level). Global leaderboards exist in TDS, Dungeon Quest, and ASTD. | LOW | leaderstats folder in Player object is built-in. Global leaderboard via OrderedDataStore. |
| **Daily login rewards** | TDS, Dungeon Quest, ASTD all have daily reward systems. Players expect free stuff for showing up. | LOW | 7-day cycle that resets. Give currency, crates, or cosmetics. Do NOT reset on missed days -- that's punitive and drives players away. |
| **Promo codes system** | Every major Roblox game has redeemable codes. TDS, ASTD, Pet Sim X all distribute codes through social media. | LOW | Simple string lookup table. Codes drive social media engagement and YouTube/TikTok content. |
| **Mobile-compatible UI** | 50%+ of Roblox players are on mobile. If controls feel bad on phone, half the audience is gone. | MEDIUM | Touch-friendly buttons (minimum 44px), auto-aim assist for mobile, responsive layouts using UIScale and UIAspectRatioConstraint. |
| **Settings menu** | Players expect graphics quality, audio volume, control sensitivity options. Roblox provides some defaults but custom menus are expected. | LOW | Graphics quality slider, SFX/music volume, sensitivity. Use Roblox's built-in settings as a base. |
| **Respawn / revival system** | Zombie Rush lets dead players spectate or respawn next wave. Dungeon Quest has revival mechanics. Permadeath is frustrating in co-op. | LOW | Respawn at wave end is simplest. Optional: teammates can revive downed players mid-wave for co-op feel. |
| **Enemy variety** | TDS has 50+ enemy types. Zombie Rush has varied zombie models. Monotone enemies make waves feel repetitive. | MEDIUM | Need at minimum: basic grunt, fast unit, tank unit, ranged unit, boss unit. 8-12 alien types for launch. |
| **Sound design and music** | Atmospheric audio is expected. Combat feedback sounds, wave start/end jingles, ambient music. Silence feels broken. | LOW | Retro-synth soundtrack fits space theme. Per-weapon firing sounds. Enemy death SFX. Wave complete fanfare. |

### Differentiators (Competitive Advantage)

Features that set Galactic Defenders apart. Not required but drive retention and word-of-mouth.

| Feature | Value Proposition | Complexity | Notes |
|---------|-------------------|------------|-------|
| **Pet gacha system (5 rarity tiers)** | Collection drive is the #1 retention mechanic on Roblox. Pet Sim X built an empire on it. Adopt Me's trading economy keeps 300K+ concurrent. Pets + combat = addictive loop. | HIGH | 5 tiers (Common/Uncommon/Rare/Epic/Legendary) with drop rates ~50%/25%/15%/8%/2%. Pets follow player, provide combat buffs. Egg hatching animation is critical -- make it feel exciting. |
| **Space station defense theme** | No dominant "space invaders co-op" game exists on Roblox. Space shooters are underrepresented vs. zombie/medieval/anime genres. Retro-futuristic neon aesthetic is visually distinctive on the platform. | LOW | Theme is free differentiation. Neon glow effects, floating platform, starfield skybox. Stand out in thumbnails. |
| **Boss fights with mechanics** | TDS has boss waves but they are just tanky enemies. Dungeon Quest bosses have attack patterns. Proper boss mechanics (phases, AoE attacks, weak points) are rare in Roblox wave shooters. | HIGH | Design 3-5 unique bosses with learnable patterns. Phase transitions. Co-op coordination required. This is the "clip-worthy" content that drives YouTube/TikTok shares. |
| **Weapon special abilities** | Most Roblox shooters have "point and shoot." Adding unique weapon abilities (freeze ray, gravity well, chain lightning) adds tactical depth that competitors lack. | MEDIUM | Each of 7 weapons gets one special ability on cooldown. Encourages team composition diversity. |
| **Season pass / battle pass** | TDS introduced Operation passes. This is the proven monetization model across all gaming. Roblox players are familiar with it from Fortnite, etc. | HIGH | Free + premium track. 30-50 tiers. Cosmetics, currency, exclusive pets. Requires content pipeline for seasonal refreshes. |
| **Pet fusion / evolution** | ASTD has unit evolution (combine to upgrade). Pet Sim X has golden/rainbow variants. Fusion gives collection depth and a currency sink. | MEDIUM | Combine 3 of same tier to get 1 of next tier. Or combine specific pets for unique fusions. Adds strategic depth to collection. |
| **Team roles / class system** | Most Roblox wave games are "everyone does same thing." Giving players distinct roles (Tank, DPS, Support, Engineer) encourages co-op play and replayability. | MEDIUM | Roles defined by weapon loadout, not hard class lock. Support weapons heal/buff, engineer weapons create barriers. |
| **Interactive space station** | Instead of a static arena, make the station a living environment -- repair systems, activate turrets, manage shields. Environmental interaction is rare in the genre. | HIGH | Power routing (divert to shields vs. weapons), turret placement spots, hull breach repair minigames. Differentiates from static "stand and shoot." |
| **Cosmetic skins and effects** | TDS monetizes heavily through skin crates. Cosmetics are the #1 non-pay-to-win revenue driver on Roblox. | MEDIUM | Weapon skins, pet skins, player trail effects, kill effects. Crate system with rarity tiers. |
| **Achievement / badge system** | Roblox has built-in badge support. Achievements give players goals beyond "survive more waves." Completionists will grind for 100%. | LOW | "Kill 1000 aliens," "Reach wave 50," "Hatch a Legendary pet." Use Roblox BadgeService. Free engagement mechanic. |
| **Difficulty modifiers** | TDS has modifiers that change gameplay (HP locked, cosmetic changes, increased rewards). Lets experienced players challenge themselves. | LOW | Implement 3-5 modifiers: "Double HP," "Speed Rush," "No Respawn," "Elite Enemies." Increase currency rewards for harder modifiers. |

### Anti-Features (Commonly Requested, Often Problematic)

Features that seem good but create problems. Deliberately do NOT build these.

| Feature | Why Requested | Why Problematic | Alternative |
|---------|---------------|-----------------|-------------|
| **PvP mode** | "Add PvP!" is the most common request in any Roblox game. Players want to fight each other. | Balancing PvP and PvE simultaneously is a nightmare. Different weapon stats needed. Splits player base. Creates toxicity in a co-op game. TDS does not have PvP. | Add competitive leaderboards for wave survival times. "PvE race" mode where teams compete for fastest clear. |
| **Open world exploration** | Players ask for explorable space. "Let me fly a ship around!" | Scope explosion. Wave shooters work because of tight arenas. Open worlds need content everywhere or they feel empty. Completely different game. | Make the lobby hub explorable and interesting. Add hidden easter eggs in the arena map. Multiple map variations. |
| **Player trading system** | Trading is huge in Adopt Me and Pet Sim X. Players will request it. | Trading enables real-money trading (RMT) which violates Roblox TOS. Creates scam vectors. Massive customer support burden. Duplication exploits crash economy. | Pet index / collection showcase. Let players show off without transferring value. Consider limited "gifting" for friends only. |
| **Infinite currencies / currency types** | Pet Sim X has 5+ currencies. More currencies = more complexity. | Each new currency needs its own earn/spend loop. Confuses players. Dilutes value. TDS learned this with event currencies that become useless post-event. | Stick with exactly 2 currencies (Dollars + Stars). Event rewards should give these currencies, not new ones. |
| **Real-time crafting system** | Dungeon Quest has blacksmith upgrading. Players might want deeper crafting. | Full crafting systems (gather materials, combine recipes) add massive complexity. Inventory management becomes the game instead of shooting. | Keep upgrades simple: spend currency to level up weapons. No material gathering. No recipe discovery. |
| **Chat-based commands** | "Type /give to send items" -- players suggest command systems. | Exploitable. Hard to moderate. Creates confusing UX for young players. Roblox chat filter already causes enough issues. | Use GUI buttons for all interactions. No command parsing needed. |
| **Massive player counts (20+)** | "Make it 50 players!" Bigger sounds better. | Roblox servers struggle past 12 players with intensive combat. Network bandwidth for projectiles, enemies, and effects scales badly. Lag makes the game unplayable. | 8 players maximum is the sweet spot. Larger feels epic, still performs. Test at 8 before even considering more. |
| **Pay-to-win weapons** | Robux-exclusive weapons with better stats generate short-term revenue. | Roblox community aggressively punishes P2W games with negative reviews and player exodus. Free players leave, then paying players have no one to play with. | Monetize cosmetics, convenience (2x XP), and gacha. Never sell direct power. All weapons earnable through gameplay. |
| **Complex skill trees** | RPG-style talent trees seem like depth. | Young Roblox audience (avg age 9-15) gets overwhelmed. Analysis paralysis. Hard to balance. Creates "meta builds" that reduce diversity. | Simple weapon upgrade paths (linear). Pet buffs provide the "build variety" instead of skill trees. |

---

## Feature Dependencies

```
[Data Persistence (DataStoreService)]
    |-- required by --> [Dual Currency Economy]
    |                       |-- required by --> [Weapon Upgrades]
    |                       |-- required by --> [Pet Gacha System]
    |                       |-- required by --> [Daily Login Rewards]
    |                       |-- required by --> [Season Pass]
    |
    |-- required by --> [Leaderboard System]
    |-- required by --> [Achievement / Badge System]
    |-- required by --> [Settings Persistence]

[Co-op Multiplayer + Lobby]
    |-- required by --> [Wave-Based Combat]
    |                       |-- required by --> [Enemy Variety]
    |                       |-- required by --> [Boss Fights]
    |                       |-- required by --> [Difficulty Modifiers]
    |
    |-- required by --> [Respawn / Revival System]
    |-- enhanced by --> [Team Roles / Class System]

[Weapon Variety]
    |-- required by --> [Weapon Upgrades]
    |-- required by --> [Weapon Special Abilities]
    |-- enhanced by --> [Cosmetic Skins]

[Pet Gacha System]
    |-- required by --> [Pet Fusion / Evolution]
    |-- enhanced by --> [Cosmetic Pet Skins]

[Dual Currency Economy]
    |-- required by --> [Robux Monetization (Game Passes)]
    |-- required by --> [Season Pass]
    |-- required by --> [Pet Gacha (egg purchases)]

[Promo Codes]
    |-- requires --> [Dual Currency Economy] (codes give currency)

[Mobile UI]
    |-- required by --> ALL combat features (if mobile broken, 50% audience lost)
```

### Dependency Notes

- **Data Persistence must come first:** Every progression feature depends on saving player state. Build this before anything else.
- **Co-op Multiplayer is the foundation:** Wave combat, respawn, and all gameplay depends on the networking layer working.
- **Currency economy gates monetization:** Cannot sell game passes or gacha until the earn/spend loop is functional.
- **Pet Gacha requires currency:** Players need a way to earn currency before gacha makes sense. Do not build gacha before the combat loop generates rewards.
- **Boss fights require enemy variety:** Build basic enemy types first, then add boss mechanics on top.
- **Season Pass is late-stage:** Requires working currency, cosmetics pipeline, and stable player base. Do not launch with this.

---

## MVP Definition

### Launch With (v1)

Minimum viable product -- what is needed to validate that players enjoy the core loop.

- [ ] **Wave-based combat (20 waves)** -- the core gameplay must be fun before anything else matters
- [ ] **4-player co-op with lobby** -- social play is why Roblox games succeed
- [ ] **5 weapons with basic upgrades** -- enough variety for loadout decisions
- [ ] **Dual currency (Dollars + Stars)** -- economy foundation for all progression
- [ ] **Data persistence** -- players must keep their progress or they never return
- [ ] **6-8 enemy types + 1 boss** -- enough variety to avoid monotony through 20 waves
- [ ] **Leaderboard (wave survived, kills)** -- competitive motivation from day one
- [ ] **Daily login rewards** -- retention hook that costs nothing
- [ ] **Mobile-compatible controls** -- do not launch without mobile support
- [ ] **Basic sound design** -- weapon SFX, enemy death, wave transitions, ambient music
- [ ] **2 Game Passes (VIP + 2x Currency)** -- early monetization validation

### Add After Validation (v1.x)

Features to add once core loop is proven and player count is growing.

- [ ] **Pet gacha system** -- add when daily active users stabilize; this is the retention engine
- [ ] **Promo codes system** -- add before first marketing push for social media engagement
- [ ] **Weapon special abilities** -- layer on after basic weapons feel good
- [ ] **2 additional weapons (total 7)** -- expand loadout after initial balancing
- [ ] **Achievement / badge system** -- gives players long-term goals
- [ ] **Cosmetic skin crates** -- second monetization stream after game passes
- [ ] **Additional boss fights (3-5 total)** -- content expansion for experienced players
- [ ] **Difficulty modifiers** -- endgame challenge for hardcore players
- [ ] **Scale to 8-player lobbies** -- only after networking is solid at 4 players

### Future Consideration (v2+)

Features to defer until product-market fit is established.

- [ ] **Season / battle pass** -- requires content pipeline and stable audience. Launch after 2-3 months minimum.
- [ ] **Pet fusion / evolution** -- adds collection depth but only valuable with large pet roster
- [ ] **Team roles / class system** -- adds strategic depth but requires extensive balancing
- [ ] **Interactive space station mechanics** -- high-effort differentiator, save for major update
- [ ] **Multiple arena maps** -- content variety for long-term retention
- [ ] **VIP+ subscription model** -- only after proving sufficient engaged player base (TDS model)

---

## Feature Prioritization Matrix

| Feature | User Value | Implementation Cost | Priority |
|---------|------------|---------------------|----------|
| Wave-based combat | HIGH | HIGH | P1 |
| 4-player co-op + lobby | HIGH | HIGH | P1 |
| Data persistence | HIGH | MEDIUM | P1 |
| Weapon variety (5 weapons) | HIGH | MEDIUM | P1 |
| Weapon upgrades | HIGH | LOW | P1 |
| Dual currency economy | HIGH | LOW | P1 |
| Enemy variety (6-8 types) | HIGH | MEDIUM | P1 |
| Boss fight (1 boss) | HIGH | MEDIUM | P1 |
| Mobile-compatible UI | HIGH | MEDIUM | P1 |
| Daily login rewards | MEDIUM | LOW | P1 |
| Leaderboard | MEDIUM | LOW | P1 |
| Sound design | MEDIUM | LOW | P1 |
| Game Passes (VIP + 2x) | MEDIUM | LOW | P1 |
| Pet gacha system | HIGH | HIGH | P2 |
| Promo codes | MEDIUM | LOW | P2 |
| Weapon special abilities | MEDIUM | MEDIUM | P2 |
| Achievement badges | MEDIUM | LOW | P2 |
| Cosmetic skins/crates | MEDIUM | MEDIUM | P2 |
| Additional bosses | MEDIUM | MEDIUM | P2 |
| Difficulty modifiers | MEDIUM | LOW | P2 |
| 8-player scaling | MEDIUM | MEDIUM | P2 |
| Season / battle pass | HIGH | HIGH | P3 |
| Pet fusion / evolution | MEDIUM | MEDIUM | P3 |
| Team roles / class system | MEDIUM | HIGH | P3 |
| Interactive station | MEDIUM | HIGH | P3 |
| Multiple maps | MEDIUM | MEDIUM | P3 |

**Priority key:**
- P1: Must have for launch
- P2: Should have, add post-launch validation
- P3: Nice to have, future consideration

---

## Competitor Feature Analysis

| Feature | Tower Defense Simulator | All Star Tower Defense | Zombie Rush | Dungeon Quest | Our Approach |
|---------|------------------------|----------------------|-------------|---------------|--------------|
| **Player count** | 4 co-op | 4 co-op | 6 co-op | 4 co-op | 4 at launch, scale to 8 |
| **Wave count** | 20-50 per mode | 40+ (infinite mode) | Endless | Dungeon-based | 20 waves MVP, expand to 40 |
| **Currencies** | Coins + Gems + event currencies | Coins + Gems + Stardust | Coins | Gold + loot drops | Dollars + Stars (keep it simple) |
| **Gacha/collection** | Skin crates | Unit summoning banners | None | Weapon drops by rarity | Pet gacha with egg hatching |
| **Upgrade system** | Tower upgrade tiers (1-5) | Unit evolution | Weapon purchases | Blacksmith upgrades | Linear weapon upgrades with currency |
| **Monetization** | VIP, tower passes, VIP+ sub, crates | Gem packs, game passes | Game passes | VIP, game passes | VIP, 2x boost, cosmetics, pet eggs |
| **Boss fights** | Tank bosses (high HP only) | Wave-end bosses | Zombie hordes | Dungeon bosses with mechanics | Bosses with phases and patterns |
| **Theme** | Military/modern | Anime crossover | Post-apocalyptic zombie | Fantasy RPG | Retro-futuristic space (unique niche) |
| **Daily rewards** | Yes (login calendar) | Yes | Limited | Yes (scaling with progress) | 7-day non-punitive cycle |
| **Codes** | Yes (social media) | Yes (social media + YouTube) | Limited | Yes | Yes, social media driven |
| **Mobile support** | Full | Full | Full | Full | Full (mandatory) |
| **Difficulty modes** | 5 base + modifiers | Story + Infinite | Single mode | Nightmare difficulty | Normal + modifiers post-launch |

---

## Sources

- [Tower Defense Simulator Wiki - How to Play](https://tds.fandom.com/wiki/How_to_Play) -- MEDIUM confidence (community wiki, well-maintained)
- [Tower Defense Simulator Wiki - Gamepasses](https://tds.fandom.com/wiki/Gamepasses) -- MEDIUM confidence
- [Tower Defense Simulator Wiki - Currencies](https://tds.fandom.com/wiki/Currencies) -- MEDIUM confidence
- [Tower Defense Simulator Wiki - Crates](https://tds.fandom.com/wiki/Crates) -- MEDIUM confidence
- [All Star Tower Defense Wiki - How to Play](https://allstartd.fandom.com/wiki/How_To_Play) -- MEDIUM confidence
- [Dungeon Quest Wiki - Lobby](https://dungeonquestroblox.fandom.com/wiki/Lobby) -- MEDIUM confidence
- [Dungeon Quest Wiki - Upgrades](https://dungeonquestroblox.fandom.com/wiki/Upgrades) -- MEDIUM confidence
- [Zombie Rush Wiki](https://zombie-rush-roblox.fandom.com/wiki/Zombie_Rush) -- MEDIUM confidence
- [Pet Simulator X Wiki - Currencies](https://pet-simulator.fandom.com/wiki/Currencies_(Pet_Simulator_X)) -- MEDIUM confidence
- [Roblox Monetization Guide 2025](https://boostroom.com/blog/monetization-for-creators-gamepasses-dev-products) -- LOW confidence (third-party blog)
- [Most Profitable Roblox Game Genres 2026](https://www.robloxdesk.com/most-profitable-roblox-game-genres-2026/) -- LOW confidence (third-party)
- [Roblox Developer Forum - Pet System Tutorial](https://devforum.roblox.com/t/new-how-to-make-a-pet-system-in-roblox-2025-high-effort-post/3792525) -- MEDIUM confidence (community tutorial)
- [Roblox Developer Forum - DataStore Best Practices](https://devforum.roblox.com/t/datastore-best-practices/2845439) -- MEDIUM confidence
- [Roblox Developer Forum - UI Best Practices](https://devforum.roblox.com/t/designing-ui-tips-and-best-practices/3074034) -- MEDIUM confidence (Roblox Staff post)
- [Roblox Official - Game Passes Documentation](https://create.roblox.com/docs/production/monetization/passes) -- HIGH confidence (official docs)
- [Roblox Developer Forum - Daily Rewards Discussion](https://devforum.roblox.com/t/do-daily-rewards-actually-keep-players-retention/3556728) -- LOW confidence (community discussion)

---
*Feature research for: Roblox co-op wave shooter / tower defense hybrid*
*Researched: 2026-02-19*
