# Phase 10: Player Systems & Polish - Context

**Gathered:** 2026-02-28
**Status:** Ready for planning

<domain>
## Phase Boundary

Guide new players through tutorial waves, let returning players resume from wave checkpoints, handle Game Over with progression retention, and add retention systems (daily login rewards, promo codes, achievements/badges, highscores) plus a settings menu. This phase delivers PLYR-01 through PLYR-08.

</domain>

<decisions>
## Implementation Decisions

### Tutorial Flow
- Tutorial is **optional** — accessible via a "Tutorial starten" button in the lobby (not forced on first login)
- Presentation via a **recurring NPC guide** character (e.g., a Commander/Kommandant) who speaks to the player
- The NPC guide is a **recurring character** that also appears later to explain new mechanics (shop, daily rewards, etc.)
- **Fixed two-wave structure:**
  - Wave 1: Movement + Shooting (NPC explains controls, player practices on easy enemies)
  - Wave 2: Shop tutorial (NPC guides player to open shop and buy first weapon/upgrade)
- Tutorial waves are separate from the regular wave progression

### Checkpoint & Game Over
- **Checkpoint resume:** Claude's Discretion — choose best UX for lobby-based or auto-resume checkpoint selection
- **Game Over screen shows:**
  - Round statistics (kills, waves survived, credits earned)
  - **Comparison with personal highscore** ("Neuer Rekord!" or "Noch X Wellen bis zum Rekord")
  - Whether the player kept items/currencies: Claude's Discretion on how prominently to show this
- **Post-Game-Over options:** Both buttons available — "Nochmal" (restart from Wave 1) AND "Zurueck zur Lobby"
- Game Over always restarts from Wave 1, but all currencies, weapons, and items are retained

### Daily Rewards & Promo Codes
- **Daily reward popup:** Appears **automatically on login** (when player joins the server)
- **UI layout:** Claude's Discretion (calendar grid vs progress bar vs other)
- **Reward structure:** Claude's Discretion — design based on the existing economy (Credits/Gems balance, appropriate amounts that don't cause inflation)
- **7-day non-punitive cycle:** No penalty for missed days, cycle resets after day 7
- **Promo code entry:** Claude's Discretion — choose best placement (settings menu, lobby button, or NPC terminal)

### Achievements & Highscores
- **Achievement categories:** Claude's Discretion — design meaningful achievement tiers (kill milestones, wave milestones, special challenges)
- **Badge system:** Claude's Discretion — Roblox BadgeService only vs. BadgeService + in-game achievement panel
- **Highscores:** Global **leaderboard** visible in the lobby
- **Leaderboard categories:** Multiple tabs — highest wave, most kills, best single round, etc.
- Leaderboard uses Roblox OrderedDataStore for persistence

### Settings Menu
- Graphics quality, audio volume, and control sensitivity options (as specified in PLYR-04)
- Claude's Discretion on layout and specific setting ranges

### Claude's Discretion
- Checkpoint resume flow (lobby choice vs auto-resume)
- Daily reward UI layout style
- Daily reward amounts and reward types (aligned with economy)
- Promo code entry point location
- Achievement categories and tiers
- Whether to include in-game achievement panel beyond Roblox badges
- Game Over "items retained" display prominence
- Settings menu layout and control ranges
- NPC guide visual design and dialogue tone

</decisions>

<specifics>
## Specific Ideas

- NPC guide is a recurring character — not just tutorial, reappears for new systems (builds familiarity)
- Game Over should feel encouraging, not punishing — show what was gained, compare to personal best
- Leaderboard with multiple categories gives competitive players more to chase
- Daily rewards trigger on login so players see value immediately

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope

</deferred>

---

*Phase: 10-player-systems-polish*
*Context gathered: 2026-02-28*
