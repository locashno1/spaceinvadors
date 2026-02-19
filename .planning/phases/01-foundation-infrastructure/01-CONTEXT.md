# Phase 1: Foundation & Infrastructure - Context

**Gathered:** 2026-02-19
**Status:** Ready for planning

<domain>
## Phase Boundary

Working Rojo/Wally project with persistent player data (ProfileStore), server-authoritative architecture, and validated client-server communication. This is the technical bedrock — no gameplay, no visuals, no combat. Everything else builds on this.

</domain>

<decisions>
## Implementation Decisions

### Data schema design
- Three currencies from day one: Dollars (primary), Stars (premium), XP (future leveling — field reserved)
- Weapon inventory stored as detailed objects per weapon — each entry holds individual stats, upgrade tier, skin, and room for future attachments
- Full lifetime stats tracked from Phase 1: totalKills, highestWave, totalDollarsEarned, totalStarsEarned, gamesPlayed, bossesDefeated, etc.
- Player settings (graphics quality, audio volume, control sensitivity) persisted server-side via ProfileStore — follow the player across devices
- Full achievements table pre-defined with all achievement IDs, unlocked flags, and progress fields — ready for Phase 10
- Daily rewards and promo code data included now: dailyRewardDay, lastClaimDate, redeemedCodes list
- Wave checkpoint field: highestCheckpointWave — updated on boss wave completion (wave 10, 20, etc.)
- Purchase transaction log: array of {productId, timestamp, amount} entries for receipt verification and customer support

### Project & folder structure
- Module naming: PascalCase (DataManager.lua, WaveSystem.lua) — Roblox community standard

### Bootstrap & loading flow
- Custom branded loading screen during initialization — Galactic Defenders logo + progress bar showing initialization stages
- Graceful degradation on init failures — non-critical system failures are logged but don't block the player from entering the game

### Claude's Discretion
- **Folder layout:** Top-level src organization (by runtime location vs feature domain) — Claude picks what works best with Rojo + single-script bootstrap
- **Service/controller pattern:** Whether to use *Service/*Controller naming convention or flat modules distinguished by folder location
- **Config organization:** Centralized config modules vs inline constants — Claude picks what makes balancing easiest
- **RemoteEvent contract style:** All middleware decisions — validation strictness (silent reject vs error codes vs kick), event routing pattern (hub vs individual), rate limiting strategy, and type/schema validation approach
- **Debug tooling:** Developer debug mode approach (overlay vs console logging) for Studio development

</decisions>

<specifics>
## Specific Ideas

- Schema should be "forward-looking" — include fields for all 10 phases upfront rather than migrating later. ProfileStore handles defaults for new fields, but having the full shape defined from the start prevents schema drift.
- Loading screen should feel on-brand with the retro-futuristic neon aesthetic even at this early stage.

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope

</deferred>

---

*Phase: 01-foundation-infrastructure*
*Context gathered: 2026-02-19*
