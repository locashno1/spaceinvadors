# Pitfalls Research

**Domain:** Roblox 3D co-op wave shooter with economy, gacha pets, and persistence
**Researched:** 2026-02-19
**Confidence:** MEDIUM-HIGH (verified against official docs, DevForum community evidence, and multiple corroborating sources)

---

## Critical Pitfalls

### Pitfall 1: DataStore Data Loss from Missing Session Locking

**What goes wrong:**
Players exploit the gap between loading and saving to duplicate items or currency. A player trades an item, immediately server-hops, and their old data (still containing the traded item) loads on the new server before the save from the first server completes. In a dual-currency game with pet trading, this is catastrophic -- players duplicate rare pets and flood the economy.

**Why it happens:**
Raw DataStoreService uses a "last-write-wins" model with no concept of which server "owns" a player's data. Without session locking, two servers can read/write the same key simultaneously, creating race conditions. Developers assume `PlayerRemoving` always fires before the player joins another server, but it does not.

**How to avoid:**
Use ProfileService (or implement equivalent session locking with `UpdateAsync`). ProfileService assigns a `SessionJobId` to each server's claim on a player's data. If another server already holds the session, the load returns `nil` and the player must wait for the previous session to release. This keeps saves strictly sequential: load -> save, never load -> load.

Specifically:
- Use `UpdateAsync` (never `SetAsync`) for all player data operations -- it provides atomic read-modify-write
- Store a `SessionJobId` in the data itself; check it on load
- Release the session on `PlayerRemoving` and in `BindToClose`
- For universe teleports, release the profile immediately before calling `TeleportService`

**Warning signs:**
- Players report losing progress after server-hopping
- Duplicate items appear in trading systems
- QA testing with rapid rejoin shows inconsistent data states

**Phase to address:**
Phase 1 (Core Infrastructure). Session locking must be the foundation of the data layer before any currency, inventory, or pet data is built on top of it.

---

### Pitfall 2: BindToClose / PlayerRemoving Save Failures on Server Shutdown

**What goes wrong:**
Player data silently fails to save when the server shuts down. The server closes before DataStore write operations complete, producing "Not running script because past shutdown deadline" errors. Data from the entire play session is lost for affected players.

**Why it happens:**
Three interacting failure modes:
1. `PlayerRemoving` fires for all players simultaneously during shutdown, but DataStore rate limits allow only a few writes at once (60 + numPlayers * 10 requests/min for SetAsync). With 8 players all saving at once, requests queue up and exceed the shutdown deadline.
2. `BindToClose` fires after `PlayerRemoving`, but the player objects may already be destroyed, so scripts that reference them error silently.
3. In Roblox Studio, the server shuts down much faster than live, masking the problem during development -- saves that fail in Studio might work in production (or vice versa).

**How to avoid:**
- Implement `BindToClose` that iterates over all remaining players and saves their data with a combined timeout. Use `task.spawn` to save each player in parallel, then `task.wait(5)` as a backstop to prevent premature shutdown.
- Track which players have already been saved by `PlayerRemoving` to avoid duplicate saves (which waste rate limit budget).
- Use `UpdateAsync` not `SetAsync` to avoid overwriting newer data from another server.
- Auto-save on a periodic timer (every 5-10 minutes) as a safety net so the worst-case loss is one session interval, not the entire play session.

```lua
-- Pattern: BindToClose with parallel saves
game:BindToClose(function()
    local players = game.Players:GetPlayers()
    local saveThreads = {}
    for _, player in players do
        table.insert(saveThreads, task.spawn(function()
            savePlayerData(player) -- your save function with pcall
        end))
    end
    task.wait(5) -- give DataStore time to complete
end)
```

**Warning signs:**
- Data loss reports after game updates (which trigger server restarts)
- Players who played for extended sessions lose more data than short-session players (indicates periodic saves are missing)
- Testing in Studio with API services enabled shows inconsistent saves

**Phase to address:**
Phase 1 (Core Infrastructure). This must be built and stress-tested before any progression data exists.

---

### Pitfall 3: Trusting the Client -- RemoteEvent Exploit Vulnerabilities

**What goes wrong:**
Exploiters fire RemoteEvents directly to give themselves currency, spawn items, kill enemies instantly, or crash the server. In a wave shooter with Robux monetization, this means players can bypass purchases entirely, duplicate premium currency (Stars), or grief other players.

**Why it happens:**
Developers build features client-side first (for rapid iteration), then forget to add server validation. Common mistakes:
- Sending damage amounts from client to server instead of just "I fired at position X"
- Letting clients tell the server "give me X currency" instead of the server calculating rewards
- No type-checking on RemoteEvent arguments (exploiters send Instances, huge tables, or NaN values that crash the save system)
- No cooldown enforcement (exploiters fire events thousands of times per second)

**How to avoid:**
Every RemoteEvent handler on the server must implement the full validation stack:

1. **Type checking:** Verify every argument with `typeof()`. Reject unexpected types immediately.
2. **Range validation:** Check that values are within expected bounds (damage within weapon range, positions within map bounds).
3. **Cooldown enforcement:** Track per-player cooldown with `tick()` or `os.clock()`. Minimum 0.2s between calls for most actions.
4. **String length caps:** Cap any string arguments at reasonable lengths (e.g., 200 chars for chat, 50 for names).
5. **Table sanitization:** Never unpack or iterate an entire table from the client. Access only expected indices and validate each element.
6. **State validation:** Verify the player is actually in a state where the action makes sense (alive, in a round, has the weapon equipped).
7. **Use `task.spawn`:** Wrap handlers in `task.spawn` to prevent queue exhaustion from blocking other remote signals.

**Warning signs:**
- Players with impossibly high scores or currency
- Server CPU spikes correlating with specific player joins
- Error logs showing unexpected argument types in remote handlers

**Phase to address:**
Phase 1 (Core Infrastructure). Establish the RemoteEvent validation middleware pattern before any game logic is wired through remotes.

---

### Pitfall 4: Humanoid-Based Enemy Performance Collapse at Scale

**What goes wrong:**
The game targets 50+ simultaneous enemies, but using `Humanoid` for each enemy causes server performance to degrade catastrophically. At 50 enemies per player in an 8-player server, that is potentially 400 active Humanoids. Empirical data from the DevForum shows 200 humanoids consume ~110 KB/s of bandwidth and 500 humanoids hit ~160 KB/s -- Roblox throttles replication at 50 KB/s, meaning even 75 humanoids push past the comfort zone.

**Why it happens:**
`Humanoid` is a heavyweight object designed for player characters. It includes health bars, state machines, physics simulation, auto-rotation, animation controllers, and automatic network replication. For enemies that just need to fly toward the station and shoot, 90% of this is waste. Developers use Humanoid because `Humanoid:MoveTo()` is the easiest movement API, not realizing the performance cost compounds multiplicatively with enemy count.

**How to avoid:**
Build a custom NPC system from the start:
- **Server:** Track enemy state as pure data (position, health, type, target) in a table. No Humanoid, no physics simulation on server.
- **Client:** Receive batched position updates via UnreliableRemoteEvent at 10Hz. Use `Workspace:BulkMoveTo()` to position visual models. Use `AnimationController` (not Humanoid) for animations.
- **Movement:** Use CFrame math or `TweenService` on anchored parts. Linear interpolation between server updates on client.
- **Compression:** Send positions as `Vector3int16` pairs (~12 bytes vs 20+ bytes per CFrame). Use arrays not dictionaries (saves ~8 bytes per entry).

Performance budget: At 10Hz updates with compressed position data for 50 enemies, you need roughly 50 * 12 bytes * 10 Hz = ~6 KB/s per client -- well within bandwidth limits.

**Warning signs:**
- Server heartbeat drops below 30 Hz during wave peaks
- Network receive/send in the Developer Console exceeds 50 KB/s
- Client FPS drops during large waves despite low part counts
- MicroProfiler shows Humanoid-related tasks consuming >5ms per frame

**Phase to address:**
Phase 2 (Core Gameplay Mechanics). The enemy system is the single most performance-critical subsystem. Get this right before building weapons, waves, or AI on top of it.

---

### Pitfall 5: Gacha/Pet System Violating Roblox Policy and Regional Regulations

**What goes wrong:**
The game launches a pet gacha system purchasable with Stars (premium currency bought with Robux), but fails to comply with Roblox's paid random items policy. The game gets restricted for UK users under 18 (a massive portion of the Roblox audience), and potentially faces issues in the Netherlands, Belgium, and other jurisdictions with loot box regulations.

**Why it happens:**
Developers build the gacha mechanic first and check compliance later. As of August 2024, Roblox requires games with paid random items to implement the `PolicyService` API (`ArePaidRandomItemsRestricted`). If you declare paid random items but do not implement this API check, your game is automatically blocked for UK under-18 users. Additionally:
- Roblox ToS requires displaying exact drop rates for all rarities
- Each item within a rarity tier must have equal probability
- Pity systems are allowed but must be fully disclosed
- The indirect purchase chain (Robux -> Stars -> Gacha Rolls) still counts as "paid" random items

**How to avoid:**
1. Call `PolicyService:GetPolicyInfoForPlayerAsync(player)` on join and cache the result.
2. Check `ArePaidRandomItemsRestricted` -- if `true`, disable the gacha for that player. Offer direct-purchase alternatives instead.
3. Display all drop rates in a visible UI before the player can spend currency.
4. Implement and disclose any pity system mechanics transparently.
5. Consider offering a "free currency" path to gacha (Dollars earned through gameplay) that is NOT purchasable with Robux, which may exempt that path from paid-random-items restrictions.
6. Keep the gacha system modular so it can be swapped for direct purchase in restricted regions without rewriting the pet system.

**Warning signs:**
- Analytics show zero players from the UK (they are being silently blocked)
- Player reports of "experience unavailable" in specific regions
- Roblox moderation warnings or content removal notices

**Phase to address:**
Phase 4 (Economy & Monetization) for the gacha implementation, but the PolicyService integration should be scaffolded in Phase 1 as part of player session setup.

---

### Pitfall 6: Economy Hyperinflation from Uncapped Currency Sources

**What goes wrong:**
Experienced players in later waves earn Dollars and Stars at rates far exceeding what the economy can absorb. Within weeks of launch, veteran players have millions of Dollars with nothing to spend them on. New players feel progression is pointless because high-level players trivialize content. The premium currency (Stars) loses value because free-to-play grinding generates too much.

**Why it happens:**
Developers balance the economy around early-game progression and forget that wave 30+ rewards compound. Common mistakes:
- Linear reward scaling when difficulty scales logarithmically
- No resource sinks (currency only enters the economy, never leaves)
- Auto-save of currency on every wave completion without caps
- Failing to model the "whale" player who plays 8 hours/day

Roblox's official economy guidance explicitly warns: when developers "launch without estimating the economic impact," excess currency accumulates and reduces purchase incentive.

**How to avoid:**
1. **Start small:** Launch with 3-5 weapons and 3-5 pets. Do NOT design the entire economy before validating core gameplay (the "#1 economy mistake").
2. **Design sinks:** Weapon upgrades should consume significant currency. Pet fusion/evolution should consume pets + currency. Cosmetic shops with rotating limited-time items drain hoarded currency.
3. **Cap earning rates:** Diminishing returns on currency after X waves per session. Daily bonus caps.
4. **Separate economies:** Dollars (gameplay-earned) should NOT convert to Stars (premium). If they can, whales just grind instead of paying.
5. **Spreadsheet model:** Calculate expected value per hour at each progression point. If a player at wave 30 earns 10x what a wave 5 player earns, but weapons only cost 3x more, you have inflation.
6. **Event isolation:** Use separate event currencies for limited-time events (per Roblox official guidance) to protect the main economy.

**Warning signs:**
- Top players accumulate currency faster than you release content to spend it on
- New items feel "cheap" within hours of release
- Conversion rate from free players to paying players drops over time
- Players ask "what is there to spend money on?"

**Phase to address:**
Phase 4 (Economy & Monetization), but the economy model spreadsheet should be created during Phase 3 (Wave System) when reward curves are first designed.

---

## Technical Debt Patterns

| Shortcut | Immediate Benefit | Long-term Cost | When Acceptable |
|----------|-------------------|----------------|-----------------|
| Using `SetAsync` instead of `UpdateAsync` | Simpler save code | Race conditions overwrite newer data; no session locking possible | Never for player data; acceptable only for global leaderboards |
| Per-enemy scripts instead of centralized controller | Faster prototyping | O(n) script overhead; impossible to optimize at scale | Early prototyping only; must refactor before wave system is built |
| Client-side hit detection | Responsive feel, no latency | Exploiters deal infinite damage; impossible to validate | Never for a competitive/monetized game |
| Storing all player data in one DataStore key | Simple data model | Approaching 4MB limit as inventory grows; single point of failure | Acceptable for MVP if data is compact; plan migration path early |
| Using `wait()` instead of `task.wait()` | Familiar API | `wait()` is deprecated; inconsistent timing; yields to random resume order | Never -- always use `task.wait()`, `task.delay()`, `task.spawn()` |
| Polling-based game loop (while true do) | Simple to understand | Burns CPU on idle frames; compounds with enemy count | Only acceptable with generous `task.wait()` intervals (0.5s+) |

## Integration Gotchas

| Integration | Common Mistake | Correct Approach |
|-------------|----------------|------------------|
| DataStoreService | Calling `GetAsync`/`SetAsync` without `pcall` | Always wrap in `pcall`; implement retry with exponential backoff (3 attempts, 1s/2s/4s delays) |
| DataStoreService | Saving on every value change | Cache in memory, save only on PlayerRemoving, BindToClose, and periodic timer (5-10 min) |
| TeleportService (lobby->game) | Assuming teleport success from return value | `TeleportService:TeleportAsync` can return success but fail silently; implement `TeleportService.TeleportInitFailed` handler with retry logic |
| TeleportService (lobby->game) | Sending game data via MessagingService after teleport | Use `TeleportOptions:SetTeleportData()` to attach data to the teleport itself; MessagingService has race conditions where data arrives after or never |
| MemoryStoreService (matchmaking) | All servers reading one key | Partition/shard data across multiple keys; global per-partition throttle is 1000 + 100*numUsers requests/min |
| MarketplaceService (Robux) | Not handling `ProcessReceipt` idempotently | `ProcessReceipt` can fire multiple times for the same purchase; always check if the item was already granted before granting again; return `Enum.ProductPurchaseDecision.PurchaseGranted` only after confirming the save succeeded |
| PolicyService | Calling it once at game start instead of per-player | Policy varies by player region and age; must call per player on join and cache the result |

## Performance Traps

| Trap | Symptoms | Prevention | When It Breaks |
|------|----------|------------|----------------|
| Humanoid-per-enemy | Server heartbeat <30 Hz, bandwidth >50 KB/s | Custom NPC system with data-only server state and client-side rendering | >30 active Humanoids with movement |
| Unanchored physics parts for projectiles | Physics solver time spikes in MicroProfiler | Use anchored parts with CFrame movement or raycasts for hit detection | >20 simultaneous projectiles |
| Individual RemoteEvent fires per enemy update | Network send saturates; client freezes during waves | Batch all enemy positions into one UnreliableRemoteEvent fire per tick (10Hz) | >20 enemies updating simultaneously |
| Part-based VFX (explosions, muzzle flash) | Part count exceeds 75K; GC spikes from creation/destruction | Use `ParticleEmitter`, `Beam`, `Trail` for VFX; pool and reuse models | >10 simultaneous explosions |
| Server-side animation playback | Animations replicate to all clients, doubling bandwidth | Play animations client-side only using `AnimationController` | Any number of animated enemies |
| `FindFirstChild` in hot loops | CPU spikes from tree traversal every frame | Cache references at initialization; use direct variable access | Any loop running >10Hz with >10 lookups |
| Garbage collection from table churn | Periodic frame hitches (every few seconds) | Pre-allocate enemy tables; reuse/pool objects instead of creating new ones | >50 enemies being spawned/despawned per wave |

## Security Mistakes

| Mistake | Risk | Prevention |
|---------|------|------------|
| Client sends damage amount via RemoteEvent | Exploiters one-shot all enemies; trivialize all content | Server calculates damage based on equipped weapon stats; client only sends "fire at position/direction" |
| Client sends currency reward amount | Infinite currency generation | Server tracks wave progress and calculates rewards; never accept currency values from client |
| No type-checking on RemoteEvent args | Exploiters send Instance objects that crash DataStore serialization (NaN, inf) | `typeof()` check every argument; reject non-primitive types |
| Gacha roll result determined client-side | Players always get legendary pets | Server generates random result using `math.random` with server-side seed; client only receives the result |
| No rate-limit on purchase RemoteEvents | Exploiters spam purchases to drain or duplicate currency | Enforce cooldowns; validate balance server-side before and after transaction |
| Pet/item IDs passed from client as strings | Exploiters request items they do not own | Server maintains authoritative inventory; look up items by server-side player data, not client-provided IDs |

## UX Pitfalls

| Pitfall | User Impact | Better Approach |
|---------|-------------|-----------------|
| No loading screen during lobby->game teleport | Players see black screen for 5-15 seconds; think game is broken; leave | Implement custom loading screen with `TeleportService:SetTeleportGui` showing tips/progress |
| Wave difficulty spikes without warning | Players die suddenly at wave 10; feel cheated; quit | Gradual difficulty curve; preview incoming enemy types; give 5-second countdown between waves |
| Gacha rates not visible before purchase | Players feel scammed when they get commons; report the game | Display full drop rate table in a persistent UI panel accessible before and during gacha |
| No feedback for failed DataStore saves | Players lose progress silently; never return | Show a non-intrusive warning ("Save failed, retrying...") and auto-retry; never silently swallow save errors |
| Overwhelming UI for new players | First-time players see weapons, pets, currencies, lobby, upgrades all at once | Progressive disclosure: show only core shooting in wave 1; unlock pet system at wave 5; reveal upgrades at wave 10 |
| Co-op with no contribution feedback | Players do not know if they are helping; feel useless | Show per-player damage dealt, enemies killed, and assist counts during and after each wave |

## "Looks Done But Isn't" Checklist

- [ ] **DataStore saves:** Test with 8 players leaving simultaneously during BindToClose -- verify ALL players' data persists, not just the first few
- [ ] **RemoteEvent security:** Test every remote with intentionally wrong argument types (string where number expected, nil, huge table, Instance) -- verify server does not error or crash
- [ ] **Gacha system:** Verify `PolicyService.ArePaidRandomItemsRestricted` is checked per player and actually disables paid gacha -- test with a UK under-18 account
- [ ] **Economy balance:** Run a simulation: player plays 2 hours/day for 30 days. Do they run out of things to buy? Do they have enough to stay engaged? Is there a reason to spend Robux?
- [ ] **Teleport system:** Test lobby-to-game teleport with 8 players -- verify ALL players arrive, data transfers correctly, and no one gets stuck in void
- [ ] **Enemy performance:** Spawn 50+ enemies with 8 connected clients on low-end hardware -- verify server heartbeat stays >30Hz and client FPS stays >30
- [ ] **Pet inventory:** Test with a player who has 200+ pets -- verify DataStore save completes without hitting 4MB limit and UI scrolling performs well
- [ ] **ProcessReceipt:** Purchase a developer product, force-close during receipt processing, rejoin -- verify the item is granted exactly once (not zero, not twice)
- [ ] **Wave system:** Start wave, all players die, verify clean reset (no orphaned enemies, no stuck state, economy rewards not double-granted)
- [ ] **Auto-save:** Disconnect internet mid-session, reconnect -- verify periodic auto-save preserved recent progress

## Recovery Strategies

| Pitfall | Recovery Cost | Recovery Steps |
|---------|---------------|----------------|
| Data loss from missing session locking | HIGH | Cannot recover lost data. Must implement ProfileService, then offer affected players compensation via admin tools. Build data versioning to enable rollbacks for future incidents. |
| BindToClose save failures | MEDIUM | Implement auto-save immediately. For already-lost data, use DataStore versioning (`ListVersionsAsync`) to attempt recovery of last good save. |
| RemoteEvent exploits in production | MEDIUM | Deploy server-side validation hotfix. Use DataStore versioning to roll back exploited player data. Implement logging to identify affected accounts. |
| Humanoid performance collapse | HIGH | Requires rewrite of enemy system. Cannot incrementally fix -- must replace Humanoid with custom NPC system. Plan 1-2 week refactor. |
| Economy inflation | MEDIUM | Introduce emergency sinks (limited-time expensive items). Adjust reward curves. Do NOT remove currency from players (causes outrage). Gradually rebalance over multiple updates. |
| PolicyService non-compliance | LOW | Implement the API check and deploy. No data migration needed. But reputation damage from silent blocking may have already lost players. |

## Pitfall-to-Phase Mapping

| Pitfall | Prevention Phase | Verification |
|---------|------------------|--------------|
| DataStore data loss / session locking | Phase 1: Core Infrastructure | 8-player simultaneous leave test; rapid rejoin test; verify no duplicate items |
| BindToClose save failures | Phase 1: Core Infrastructure | Force-shutdown server with 8 players; verify all data persists |
| RemoteEvent exploit vulnerabilities | Phase 1: Core Infrastructure (middleware), reinforced every phase | Fuzz-test every RemoteEvent with malformed inputs; penetration test with exploit tools |
| Humanoid performance collapse | Phase 2: Core Gameplay | Spawn 50 enemies with 8 clients; MicroProfiler analysis; heartbeat monitoring |
| Gacha policy compliance | Phase 1: PolicyService scaffold; Phase 4: Full gacha implementation | Test with region-restricted accounts; verify drop rate UI; audit against Roblox Community Standards |
| Economy inflation | Phase 3: Wave rewards design; Phase 4: Full economy | 30-day player simulation spreadsheet; first-week analytics review post-launch |
| Teleport failures (lobby system) | Phase 3: Lobby & Matchmaking | 8-player teleport test; verify TeleportInitFailed retry; test with high latency |
| ProcessReceipt idempotency | Phase 4: Monetization | Purchase-during-disconnect test; duplicate receipt simulation |
| Performance at scale (VFX, projectiles) | Phase 2: Weapons & Combat | 8-player stress test with all weapons firing simultaneously; MicroProfiler analysis |
| Progressive UX disclosure | Phase 5: Polish & Onboarding | First-time user testing; retention analytics for day 1 and day 7 |

## Sources

### Official Roblox Documentation
- [Performance Optimization](https://create.roblox.com/docs/performance-optimization) -- MEDIUM confidence
- [Balance Virtual Economies](https://create.roblox.com/docs/production/game-design/balance-virtual-economies) -- HIGH confidence
- [DataStore Rate Limits and Throttling](https://create.roblox.com/docs/cloud/guides/data-stores/throttling) -- HIGH confidence
- [Roblox Monetization Docs](https://create.roblox.com/docs/production/monetization) -- HIGH confidence

### Roblox Developer Forum (verified community patterns)
- [How to Use DataStoreService Correctly and Fix Dataloss](https://devforum.roblox.com/t/how-to-use-datastore-service-correctly-and-fix-dataloss/1691229) -- MEDIUM confidence
- [Session Locking Explained](https://devforum.roblox.com/t/session-locking-explained-datastore/846799) -- MEDIUM confidence
- [DataStoreService vs ProfileService](https://devforum.roblox.com/t/datastoreservice-vs-profileservice-which-should-you-use-for-your-game/3582901) -- MEDIUM confidence
- [How to Secure RemoteEvent and RemoteFunction](https://devforum.roblox.com/t/how-to-secure-your-remoteevent-and-remotefunction/3345363) -- MEDIUM confidence
- [Hitchhiker's Guide to Optimization](https://devforum.roblox.com/t/the-hitchhikers-guide-to-optimization-optimize-your-game-using-just-one-post-instead-of-many/3358345) -- MEDIUM confidence
- [Performance Tips for Custom NPC Replication](https://devforum.roblox.com/t/performance-tips-network-bandwidth-client-framerate-etc-for-custom-npc-replication/4202236) -- MEDIUM confidence (empirical bandwidth data)
- [Optimizing Large Amounts of Enemies](https://devforum.roblox.com/t/optimizing-large-amounts-of-enemies/4340671) -- MEDIUM confidence
- [Optimizing RemoteEvent Usage](https://devforum.roblox.com/t/optimizing-remoteevent-usage-a-practical-guide-for-beginners/4058311) -- MEDIUM confidence
- [The #1 Game Economy Mistake](https://devforum.roblox.com/t/the-1-game-economy-mistake-that-kills-projects/4095007) -- MEDIUM confidence
- [So Your Game Died](https://devforum.roblox.com/t/so-your-game-died-a-thread-on-game-design-and-the-market/2644450) -- LOW-MEDIUM confidence (anecdotal)
- [Paid Random Items Restriction for UK Under-18](https://devforum.roblox.com/t/update-on-paid-random-items-restriction-for-uk-users-under-18/3072183) -- HIGH confidence (official announcement)
- [TOS and Pity Systems](https://devforum.roblox.com/t/how-does-robloxs-tos-apply-to-pity-systems/1673345) -- MEDIUM confidence
- [PlayerRemoving and BindToClose Redundancy](https://devforum.roblox.com/t/playerremoving-and-bindtoclose-datastore-redundancy/281994) -- MEDIUM confidence

### ProfileService
- [ProfileService Documentation](https://madstudioroblox.github.io/ProfileService/) -- HIGH confidence
- [ProfileService GitHub](https://github.com/MadStudioRoblox/ProfileService) -- HIGH confidence

### Regulatory / Policy
- [2026 Gaming Law: Loot Boxes and Child Safety](https://completeaitraining.com/news/2026-gaming-law-ai-lawsuits-child-safety-loot-boxes-and-a/) -- MEDIUM confidence
- [DataStore Vulnerabilities (GitHub Gist)](https://gist.github.com/TheGreatSageEqualToHeaven/e0e1dc2698307c93f6013b9825705899) -- LOW-MEDIUM confidence (security research)

---
*Pitfalls research for: Roblox co-op wave shooter with economy, gacha, and persistence*
*Researched: 2026-02-19*
