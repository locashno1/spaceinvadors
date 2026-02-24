# Phase 6: Enemy Variety & Bosses - Context

**Gathered:** 2026-02-24
**Status:** Ready for planning

<domain>
## Phase Boundary

Combat has full tactical depth with 6 enemy types requiring different strategies, a multi-phase Mothership boss every 10 waves, and endless scaling difficulty after Wave 20 for highscore chasing. This phase adds 3 new enemy types (Bomber, Shield Drone, Sprinter), the Mothership boss fight, and endless mode with scaling composition.

</domain>

<decisions>
## Implementation Decisions

### Enemy Behaviors
- **Bomber**: Suicide dive attack — charges toward the base/players and detonates on impact. Must be shot down before it reaches its target. AoE damage on detonation.
- **Shield Drone**: Damage reduction aura — nearby enemies take reduced damage (e.g. 75% less). Shield Drone must be killed first to deal full damage to protected enemies.
- **Sprinter**: Random dodge jukes — moves straight then randomly jukes left/right at intervals. Unpredictable movement rewards tracking aim over prediction.
- Each enemy type is distinct in both color AND shape for maximum readability in chaotic fights.

### Mothership Boss Fight
- **3 attack phases** — Phase 1: turrets. Phase 2: spawns adds + new attacks. Phase 3: desperate final stand. Classic boss arc with escalating intensity.
- **Simultaneous weak points** — Multiple weak points active at once. Team splits up to attack different spots for coordination gameplay.
- **Unique boss minions** — Boss spawns special minions only seen during boss fights. Unique mechanics (not regular enemies).
- **No enrage timer** — Take as long as needed. The boss mechanics are the challenge, not a clock.
- **Big explosion + loot shower on defeat** — Dramatic destruction sequence, bonus Dollars/Stars rain down for all players.
- **Fixed loot per player** — Each player gets the same reward regardless of team size. Simple and fair.
- **Boss repeats every 10 waves** — Wave 10, 20, 30, 40... Mothership returns with scaled-up stats each time. Periodic climax moments in endless mode.

### Endless Scaling (After Wave 20)
- **Composition scaling** — Higher waves introduce more dangerous enemy mixes (more Bombers, Shield Drone combos, Sprinter swarms). Tactical pressure increases through composition, not raw stat inflation.
- **Dual game-over condition** — Run ends if base is destroyed OR all players are dead simultaneously. Both the base and the team must survive.
- **Repeating bosses** — Mothership returns every 10 waves with scaled stats throughout endless mode.

### Visual Identity
- **Color + shape coded enemies** — Each enemy type has a distinct neon color AND unique silhouette. Instant recognition even in chaos.

### Claude's Discretion
- Attack telegraph style (visual tells before enemy attacks)
- Boss phase transition attack patterns and mechanics
- Boss minion specific mechanic (healing, shielding, or swarming)
- Highscore metric formula
- Enemy death effects (pixel explosion vs neon dissolve vs other)
- Mothership entrance sequence (warp-in vs slow descent vs other)
- Bomber suicide dive visual telegraph (glowing trail, beeping, etc.)
- Specific neon colors and shapes per enemy type
- Damage reduction percentage for Shield Drone aura
- Sprinter juke timing and distance parameters
- Bomber detonation AoE radius and damage values

</decisions>

<specifics>
## Specific Ideas

- Bomber is a "shoot it before it reaches you" threat — creates urgency and target priority
- Shield Drone creates a "kill the support first" dynamic — forces tactical target selection
- Sprinter rewards aim skill — hard to hit but not unfair, random dodges keep it interesting
- Boss fight should feel like a co-op event where the team naturally splits to cover weak points
- Loot shower after boss defeat should feel rewarding — a rain of bonus currencies for everyone
- Endless mode is about pushing your wave count — composition gets nastier, not just stat-inflated

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope

</deferred>

---

*Phase: 06-enemy-variety-bosses*
*Context gathered: 2026-02-24*
