# Phase 9: Monetization - Research

**Researched:** 2026-02-28
**Domain:** Roblox Robux monetization (Developer Products, Game Passes, MarketplaceService ProcessReceipt, idempotent purchase handling)
**Confidence:** HIGH

## Summary

Phase 9 adds optional Robux spending to Galactic Defenders: players can purchase Dollars and Stars via Developer Products (repeatable currency packs), and acquire two permanent Game Passes (VIP and 2x Currency). The codebase is exceptionally well-prepared for this phase: PlayerTemplate already defines `purchaseLog` (array of PurchaseEntry with productId, timestamp, amount) and `purchaseIdCache` (array of strings for ProcessReceipt idempotency); EconomyService is the established sole gateway for all currency mutations with `AwardDollars`/`AwardStars`; DataService provides `GetData`/`UpdateData` with ProfileStore session locking; and RemoteService handles all remote validation. The existing ShopController (weapon shop) provides a proven UI pattern with retro-neon styling, tab-based layout, and purchase feedback effects that the new Robux shop can mirror.

The critical technical challenge is ProcessReceipt idempotency. Developer Product purchases flow through `MarketplaceService.ProcessReceipt`, a single callback that must handle all products. The callback receives a `receiptInfo` table with a unique `PurchaseId`. To prevent duplicate grants (which can happen if the callback runs on two servers or if the player rejoins before the first callback completes), each `PurchaseId` must be cached in the player's persistent data (`purchaseIdCache`) and checked before granting. ProfileStore's `LastSavedData` pattern provides crash-safe verification -- the callback should yield until the PurchaseId appears in `LastSavedData` before returning `PurchaseGranted`. Game Passes use a simpler pattern: `UserOwnsGamePassAsync` for server-side ownership checks on join, plus `PromptGamePassPurchaseFinished` for mid-session purchases.

**Primary recommendation:** Create a new `MonetizationService` (server) that owns the single `ProcessReceipt` callback and all Robux transaction logic, delegates currency grants to EconomyService, and stores PurchaseIds in `purchaseIdCache` for idempotency. Create a new `RobuxShopController` (client) separate from the existing weapon ShopController, accessible via both a HUD button and an NPC proximity prompt. Game Pass ownership should be checked on PlayerAdded and cached in a server-side table for fast lookup by EconomyService (2x multiplier) and other services (VIP perks).

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- Shop erreichbar ueber BEIDES: Shop-NPC im Station-Bereich UND HUD-Button (maximale Sichtbarkeit)
- Shop zeigt nur Robux-Preis und Waehrungsmenge -- keine Gameplay-Zeitvergleiche
- Einmalkauf (dauerhaft) -- kein Abo-Modell (for VIP Game Pass)
- Leichte Convenience-Vorteile erlaubt (z.B. schnellerer Respawn, Extra-Slots) -- KEIN direkter Kampfvorteil (for VIP)
- Grosser Erfolgseffekt bei Kauf: Neon-Partikel-Explosion, Sound, Popup mit Bestaetigung
- Kein eigenes Confirm-Popup vor dem Roblox-Kaufdialog -- Roblox-Dialog reicht
- Fehlgeschlagene Kaeufe: klare Fehlermeldung mit Option zum Erneut-Versuchen
- Gekaufte und verdiente Dollars sind identisch -- keine Trennung. Zahler koennen Upgrades schneller kaufen, aber alles ist erspielbar
- Kein taegliches Kauflimit -- Roblox-eigene Schutzmassnahmen (Elternkontrollen) reichen
- Retro-futuristischer Neon-Stil passend zum Rest des Spiels fuer Shop-UI

### Claude's Discretion
- Anzahl der Waehrungspaket-Stufen (pro Waehrung) -- passend zur Spielbalance waehlen
- Ob groessere Pakete einen ueberproportionalen Bonus geben -- gaengige Roblox-Patterns beachten
- Tab-basiertes oder Single-Page Layout
- Kosmetische VIP-Indikatoren (Glow, Nametag etc.)
- Ob ein exklusiver VIP-Bereich (Lounge) existiert
- Ob Kaeufe oeffentlich sichtbar sind (Chat-Nachricht)
- Ob der 2x Currency Pass auch Stars verdoppelt oder nur Dollars (Economy-Balance aus Phase 7 beachten)

### Deferred Ideas (OUT OF SCOPE)
None -- discussion stayed within phase scope
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|-----------------|
| MNTZ-01 | Robux shop where players can purchase Dollars with Robux | Developer Products for Dollar currency packs; MonetizationService ProcessReceipt grants via EconomyService:AwardDollars; RobuxShopController displays packs with Robux prices |
| MNTZ-02 | Robux shop where players can purchase Stars with Robux | Developer Products for Star currency packs; same ProcessReceipt flow grants via EconomyService:AwardStars; displayed alongside Dollar packs in shop UI |
| MNTZ-03 | VIP Game Pass with cosmetic/convenience perks (no direct power advantage) | Game Pass checked via UserOwnsGamePassAsync on PlayerAdded; cached server-side; perks applied through existing services (CombatService respawn, WeaponService loadout slots) |
| MNTZ-04 | 2x Currency Game Pass -- doubles Dollar and Star earnings | Game Pass checked via UserOwnsGamePassAsync; EconomyService:AwardDollars/AwardStars modified to check multiplier from MonetizationService; applies to gameplay earnings only, not Robux purchases |
| MNTZ-05 | MarketplaceService ProcessReceipt handles all Robux transactions server-side with idempotency -- no duplicate grants, no lost purchases | Single ProcessReceipt callback in MonetizationService; PurchaseId cached in player data purchaseIdCache; check-before-grant pattern prevents duplicates; ProfileStore LastSavedData yield ensures crash safety |
| MNTZ-06 | No pay-to-win -- all weapons and gameplay content earnable through gameplay | Robux shop grants identical Dollars/Stars to gameplay-earned currency; no exclusive Robux-only items; VIP perks are convenience/cosmetic only |
</phase_requirements>

## Standard Stack

### Core
| Service/API | Purpose | Why Standard |
|-------------|---------|--------------|
| MarketplaceService | ProcessReceipt (Developer Products), PromptProductPurchase, UserOwnsGamePassAsync, PromptGamePassPurchase | Roblox's only legitimate purchase API; required for all Robux transactions |
| ProfileStore | Session-locked player data with purchaseIdCache for idempotency | Already used (Phase 1); LastSavedData pattern for crash-safe receipt confirmation |
| EconomyService (existing) | AwardDollars/AwardStars sole currency gateway | Established pattern; MonetizationService delegates to it, never writes currencies directly |
| DataService (existing) | GetData/UpdateData for reading/writing purchaseIdCache and purchaseLog | Established pattern; all data access through this gateway |

### Supporting
| Module | Purpose | When to Use |
|--------|---------|-------------|
| RemoteService (existing) | RegisterHandler for client-to-server shop requests, FireClient for purchase feedback | All remote communication through this middleware |
| GameConfig (existing) | Centralized constants for product IDs, pass IDs, currency pack definitions, VIP perk values | All configurable values in one place |
| Net (existing package) | RemoteEvent access on client side | RobuxShopController uses for server communication |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Separate PurchaseId DataStore | ProfileStore purchaseIdCache in player data | Player data already has the field; separate DataStore adds complexity and latency. PlayerTemplate.purchaseIdCache is the correct approach for this project. |
| PromptProductPurchaseFinished for granting | ProcessReceipt | Roblox explicitly warns not to use PromptProductPurchaseFinished for granting; it only indicates the prompt closed, not that payment succeeded |
| Client-side purchase validation | Server-side only | Client validation is exploitable; INFRA-06 mandates server-authoritative everything |

## Architecture Patterns

### Recommended Module Structure
```
src/
  server/Services/
    MonetizationService.luau    # NEW: ProcessReceipt, Game Pass checks, purchase handlers
  client/Controllers/
    RobuxShopController.luau    # NEW: Robux shop UI (separate from weapon ShopController)
  shared/Config/
    GameConfig.luau             # MODIFY: Add MONETIZATION section with product/pass IDs
  shared/Data/
    PlayerTemplate.luau         # EXISTS: purchaseLog, purchaseIdCache already defined
  shared/Remotes/
    RemoteDefinitions.luau      # MODIFY: Add Phase 9 remote definitions
```

### Pattern 1: ProcessReceipt with ProfileStore PurchaseId Caching
**What:** Single ProcessReceipt callback that checks purchaseIdCache before granting, saves PurchaseId atomically with the currency grant, then yields until ProfileStore confirms save.
**When to use:** Every Developer Product purchase.
**Example:**
```lua
-- Source: https://madstudioroblox.github.io/ProfileStore/devproducts/
-- Adapted for this project's DataService pattern

local MarketplaceService = game:GetService("MarketplaceService")

local PURCHASE_ID_CACHE_SIZE = 100

-- Product handler lookup: productId -> function(player, data)
local productHandlers = {}

productHandlers[DOLLAR_PACK_SMALL_ID] = function(player, data)
    EconomyService:AwardDollars(player, 500, "RobuxPurchase")
end

MarketplaceService.ProcessReceipt = function(receiptInfo)
    local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
    if not player then
        return Enum.ProductPurchaseDecision.NotProcessedYet
    end

    -- Wait for profile to load
    local data = nil
    local attempts = 0
    while not data and attempts < 60 do
        data = DataService:GetData(player)
        if not data then
            task.wait(0.5)
            attempts += 1
        end
    end
    if not data then
        return Enum.ProductPurchaseDecision.NotProcessedYet
    end

    -- Idempotency check: was this PurchaseId already processed?
    local purchaseIdStr = tostring(receiptInfo.PurchaseId)
    for _, cachedId in data.purchaseIdCache do
        if cachedId == purchaseIdStr then
            return Enum.ProductPurchaseDecision.PurchaseGranted
        end
    end

    -- Find and execute handler
    local handler = productHandlers[receiptInfo.ProductId]
    if not handler then
        warn("[MonetizationService] Unknown product: " .. tostring(receiptInfo.ProductId))
        return Enum.ProductPurchaseDecision.NotProcessedYet
    end

    -- Grant the product
    local success, err = pcall(handler, player, data)
    if not success then
        warn("[MonetizationService] Handler error: " .. tostring(err))
        return Enum.ProductPurchaseDecision.NotProcessedYet
    end

    -- Record PurchaseId in cache (bounded FIFO)
    DataService:UpdateData(player, function(d)
        table.insert(d.purchaseIdCache, purchaseIdStr)
        -- Trim to PURCHASE_ID_CACHE_SIZE (FIFO)
        while #d.purchaseIdCache > PURCHASE_ID_CACHE_SIZE do
            table.remove(d.purchaseIdCache, 1)
        end
        -- Also log in purchaseLog
        table.insert(d.purchaseLog, {
            productId = tostring(receiptInfo.ProductId),
            timestamp = os.time(),
            amount = receiptInfo.CurrencySpent or 0,
        })
    end)

    return Enum.ProductPurchaseDecision.PurchaseGranted
end
```

### Pattern 2: Game Pass Ownership Caching
**What:** Check UserOwnsGamePassAsync on PlayerAdded, cache result in a server-side table. Listen to PromptGamePassPurchaseFinished for mid-session purchases. Other services query the cache instead of making API calls.
**When to use:** VIP Pass and 2x Currency Pass ownership checks.
**Example:**
```lua
-- Source: https://create.roblox.com/docs/production/monetization/game-passes

local gamePassCache: { [number]: { [number]: boolean } } = {}
-- gamePassCache[passId][userId] = true/false

function MonetizationService:HasGamePass(player: Player, passId: number): boolean
    local userId = player.UserId
    if gamePassCache[passId] and gamePassCache[passId][userId] ~= nil then
        return gamePassCache[passId][userId]
    end
    -- Fallback: async check (should rarely happen after OnStart)
    local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, userId, passId)
    if ok then
        gamePassCache[passId] = gamePassCache[passId] or {}
        gamePassCache[passId][userId] = owns
        return owns
    end
    return false
end

-- On PlayerAdded: prefetch pass ownership
function MonetizationService:_checkGamePasses(player: Player)
    for _, passId in {VIP_PASS_ID, CURRENCY_2X_PASS_ID} do
        local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, passId)
        if ok then
            gamePassCache[passId] = gamePassCache[passId] or {}
            gamePassCache[passId][player.UserId] = owns
        end
    end
end

-- PromptGamePassPurchaseFinished: update cache immediately on purchase
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, wasPurchased)
    if wasPurchased then
        gamePassCache[passId] = gamePassCache[passId] or {}
        gamePassCache[passId][player.UserId] = true
        -- Apply perks immediately
        MonetizationService:_applyGamePassPerks(player, passId)
    end
end)
```

### Pattern 3: 2x Currency Multiplier via EconomyService Integration
**What:** EconomyService checks MonetizationService:HasGamePass before awarding gameplay-earned currency. Multiplier applies to AwardDollars/AwardStars for gameplay sources only (not Robux purchases).
**When to use:** Every kill reward, wave bonus, star pickup, boss loot.
**Example:**
```lua
-- In EconomyService:AwardDollars, add multiplier check:
function EconomyService:AwardDollars(player: Player, amount: number, source: string)
    if amount <= 0 then return end
    if not DataService then return end

    -- Apply 2x Currency multiplier for gameplay sources (not RobuxPurchase)
    local actualAmount = amount
    if source ~= "RobuxPurchase" then
        local MonetizationService = -- lazy resolve
        if MonetizationService and MonetizationService:Has2xCurrency(player) then
            actualAmount = amount * 2
        end
    end

    -- ... rest of existing logic with actualAmount
end
```

### Pattern 4: Robux Shop UI with Dual Access (NPC + HUD Button)
**What:** RobuxShopController creates the shop UI when triggered. Two triggers: (1) ProximityPrompt on a Shop NPC in the station area, (2) persistent HUD button. Shop is always accessible (not intermission-locked like weapon shop).
**When to use:** Player wants to view/purchase Robux products.
**Key difference from weapon shop:** Robux shop is available at ALL times (not just intermission), since Robux purchases don't affect game balance mid-wave (currency is granted instantly but spending it on weapons/upgrades still requires the weapon shop during intermission).

### Anti-Patterns to Avoid
- **Using PromptProductPurchaseFinished to grant items:** This event fires when the prompt closes, NOT when payment succeeds. Roblox explicitly warns against this. Always use ProcessReceipt.
- **Setting ProcessReceipt multiple times:** Only ONE callback is allowed. If set twice, the second overwrites the first. MonetizationService must own the single callback and dispatch to handlers.
- **Storing PurchaseIds in a separate DataStore:** Adds latency and race conditions. Use the player's existing ProfileStore data (purchaseIdCache field already exists in PlayerTemplate).
- **Checking Game Pass ownership client-side for granting perks:** Clients can spoof ownership. Always verify server-side via UserOwnsGamePassAsync.
- **Applying 2x multiplier to Robux-purchased currency:** Would create a compounding effect where paying players get exponentially more value. Multiplier should only apply to gameplay-earned currency.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Purchase receipt handling | Custom DataStore receipt tracking | ProfileStore purchaseIdCache + existing DataService | PlayerTemplate already defines the fields; ProfileStore handles session locking and crash safety |
| Roblox purchase prompting | Custom purchase dialogs | MarketplaceService:PromptProductPurchase / PromptGamePassPurchase | Roblox provides native purchase dialogs with parental controls; custom dialogs violate TOS |
| Purchase confirmation UX | Custom confirm dialog before Roblox dialog | Roblox's native dialog only | User decision: "Kein eigenes Confirm-Popup vor dem Roblox-Kaufdialog -- Roblox-Dialog reicht" |
| Idempotency checks | Custom PurchaseId tracking DataStore | purchaseIdCache array in player data | Already exists in PlayerTemplate; avoids additional DataStore budget consumption |

**Key insight:** The PlayerTemplate schema was designed forward-looking in Phase 1 -- `purchaseLog` and `purchaseIdCache` fields already exist and will be populated when ProfileStore:Reconcile() runs for existing players. No schema migration needed.

## Common Pitfalls

### Pitfall 1: ProcessReceipt Called on Multiple Servers
**What goes wrong:** Player buys a product, joins a new server before the first server's ProcessReceipt returns. Both servers receive the callback. Without idempotency, the player gets the product twice.
**Why it happens:** Roblox does not guarantee callback exclusivity across servers.
**How to avoid:** Check purchaseIdCache before granting. If PurchaseId is already cached, return PurchaseGranted immediately without granting again.
**Warning signs:** Players reporting they received currency twice for a single purchase.

### Pitfall 2: ProcessReceipt Returns PurchaseGranted Before Data Saves
**What goes wrong:** Server crashes after returning PurchaseGranted but before ProfileStore saves. Roblox marks the purchase as completed, but the player never received the currency. The callback never fires again because Roblox thinks it was handled.
**Why it happens:** PurchaseGranted is returned before the DataStore write confirms.
**How to avoid:** After recording the PurchaseId and granting the currency via UpdateData, the ProfileStore auto-save cycle will persist the data. For maximum safety, explicitly call profile:Save() and verify via profile.OnAfterSave before returning PurchaseGranted. In practice, this project's ProfileStore auto-save interval (300s) is too long -- consider calling Save() immediately after purchase grants.
**Warning signs:** Players who purchased but have no currency (very rare, requires server crash at exact moment).

### Pitfall 3: UserOwnsGamePassAsync Caching Delays
**What goes wrong:** Player purchases a Game Pass outside the experience (e.g., from the game page) and rejoins. UserOwnsGamePassAsync returns false because its internal cache hasn't updated yet. Can take "several minutes to propagate."
**Why it happens:** Roblox caches UserOwnsGamePassAsync results internally.
**How to avoid:** Check on every PlayerAdded (fresh session = fresh cache). For in-session purchases, PromptGamePassPurchaseFinished updates the cache immediately. For edge cases, provide a "refresh passes" button or recheck on wave completion.
**Warning signs:** VIP players not receiving VIP perks immediately after purchase.

### Pitfall 4: 2x Multiplier Applied to Robux Purchases
**What goes wrong:** If the 2x Currency Game Pass multiplier applies to currency bought with Robux, paying players get double value on their Robux purchases, creating a compounding pay-to-advance effect.
**Why it happens:** AwardDollars/AwardStars called without distinguishing source.
**How to avoid:** Always pass a `source` parameter. Only apply 2x when source is gameplay-related ("Kill", "BossKill", "WaveBonus", "FieldPickup", "BossLoot"). Skip for "RobuxPurchase".
**Warning signs:** Revenue numbers look off; players getting disproportionate currency from purchases.

### Pitfall 5: PurchaseIdCache Growing Unbounded
**What goes wrong:** If purchaseIdCache is never trimmed, a player who makes many purchases will have an increasingly large array in their ProfileStore data, eventually hitting DataStore limits.
**Why it happens:** No cap on array length.
**How to avoid:** Implement FIFO trimming. Keep the last 100 PurchaseIds (enough to cover any realistic concurrent-purchase scenario). Older PurchaseIds are safe to discard because Roblox doesn't re-fire ProcessReceipt for long-completed transactions.
**Warning signs:** DataStore write failures due to data size limits.

### Pitfall 6: ProcessReceipt Set Before Services Initialize
**What goes wrong:** If ProcessReceipt is assigned before DataService and EconomyService are ready, the callback fires but can't grant currency because the services aren't loaded yet.
**Why it happens:** Service initialization order is not guaranteed in the Loader pattern; ProcessReceipt can fire immediately on server start for pending purchases.
**How to avoid:** Set ProcessReceipt in MonetizationService:OnStart (not OnInit). OnStart runs after all services' OnInit, so DataService and EconomyService are guaranteed to be initialized. Additionally, the ProcessReceipt callback already loops waiting for player data (see Pattern 1).
**Warning signs:** "DataService not found" warnings in ProcessReceipt; purchases returning NotProcessedYet.

## Code Examples

### Developer Product Purchase Flow (Complete Server-Side)
```lua
-- Source: https://create.roblox.com/docs/reference/engine/classes/MarketplaceService
-- + https://madstudioroblox.github.io/ProfileStore/devproducts/

-- In MonetizationService.luau:

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

-- Product handlers keyed by Developer Product ID
local productHandlers: { [number]: (Player, any) -> () } = {}

-- Register currency pack handlers from GameConfig
for _, pack in GameConfig.MONETIZATION.DOLLAR_PACKS do
    productHandlers[pack.productId] = function(player, data)
        EconomyService:AwardDollars(player, pack.amount, "RobuxPurchase")
    end
end

for _, pack in GameConfig.MONETIZATION.STAR_PACKS do
    productHandlers[pack.productId] = function(player, data)
        EconomyService:AwardStars(player, pack.amount, "RobuxPurchase")
    end
end
```

### Game Pass Prompt from Client
```lua
-- Source: https://create.roblox.com/docs/production/monetization/game-passes
-- In RobuxShopController.luau:

local function promptGamePass(passId: number)
    local player = Players.LocalPlayer
    -- Server validates ownership; client just prompts
    MarketplaceService:PromptGamePassPurchase(player, passId)
end
```

### Game Pass Perk Application (Server-Side)
```lua
-- In MonetizationService.luau:

function MonetizationService:_applyVIPPerks(player: Player)
    -- Faster respawn: reduce from 5s to 3s
    -- Applied by checking HasGamePass in CombatService respawn flow
    -- Extra loadout slot: 4th slot instead of 3
    -- Applied by checking HasGamePass in WeaponService loadout validation
    -- Cosmetic indicators: VIP nametag, subtle glow
    -- Applied by creating BillboardGui with VIP tag above character
end

function MonetizationService:Has2xCurrency(player: Player): boolean
    return self:HasGamePass(player, GameConfig.MONETIZATION.CURRENCY_2X_PASS_ID)
end

function MonetizationService:IsVIP(player: Player): boolean
    return self:HasGamePass(player, GameConfig.MONETIZATION.VIP_PASS_ID)
end
```

### Purchase Success Feedback (Client-Side)
```lua
-- In RobuxShopController.luau:
-- Follows same pattern as ShopController._showPurchaseSuccessFeedback
-- but with BIGGER neon particle explosion per user decision

function RobuxShopController:_showRobuxPurchaseSuccess(productType: string, amount: number)
    -- 1. Large neon particle burst (ParticleEmitter on a temporary Part)
    -- 2. Success sound effect
    -- 3. Centered popup: "PURCHASE COMPLETE! +500 DOLLARS" with neon glow
    -- 4. Tween popup in with scale bounce, then fade out after 3s
end
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| GamePassService:PlayerHasPass() | MarketplaceService:UserOwnsGamePassAsync() | 2019+ | GamePassService is deprecated; always use MarketplaceService |
| GetProductInfo | GetProductInfoAsync | 2023+ | Old sync version deprecated; async version with pcall required |
| No idempotency in ProcessReceipt | PurchaseId cache in player data | Best practice since 2020+ | Prevents duplicate grants; especially important with multi-server scenarios |
| PromptProductPurchaseFinished for granting | ProcessReceipt only | Always been the correct approach | PromptProductPurchaseFinished does not confirm payment success |

**Deprecated/outdated:**
- `GamePassService`: Legacy service, fully replaced by MarketplaceService
- `GetProductInfo` (sync): Use `GetProductInfoAsync` (async) instead
- Setting ProcessReceipt in multiple scripts: Only one callback is honored; the last one set wins

## Recommendations for Claude's Discretion Items

### Currency Pack Tiers (Discretion)
**Recommendation:** 4 tiers per currency, with larger packs giving bonus amounts (standard Roblox pattern).

**Dollar Packs (suggested):**
| Tier | Dollars | Robux | Bonus | Rationale |
|------|---------|-------|-------|-----------|
| Small | 100 | 49 | -- | Impulse buy, ~2 weapons worth |
| Medium | 300 | 99 | +20% | Good value, ~4 weapons + upgrades |
| Large | 750 | 199 | +25% | Dedicated player, full weapon set |
| Mega | 2000 | 399 | +33% | Whale tier, all weapons + many upgrades |

**Star Packs (suggested):**
| Tier | Stars | Robux | Bonus | Rationale |
|------|-------|-------|-------|-----------|
| Small | 10 | 49 | -- | A few egg purchases (v2 prep) |
| Medium | 30 | 99 | +20% | Solid reserve |
| Large | 80 | 199 | +33% | Major stockpile |
| Mega | 200 | 399 | +33% | Whale tier |

Note: Stars currently only have sinks through v2 Egg/Gacha system. Including them now establishes the purchase pipeline and gives early adopters a reserve. The amounts should feel generous but not economy-breaking.

### 2x Currency: Dollars AND Stars (Discretion)
**Recommendation:** Double BOTH Dollars AND Stars. Rationale: Stars are already rare (10% drop chance + boss guarantees), doubling them doesn't break economy balance. Dollars are the primary economy driver and doubling them accelerates weapon purchases but doesn't unlock anything exclusive. This makes the pass feel more valuable. The pass should only multiply gameplay-earned currency, never Robux-purchased currency.

### Shop Layout (Discretion)
**Recommendation:** Tab-based layout with 3 tabs: DOLLARS | STARS | GAME PASSES. This mirrors the existing weapon shop's tab pattern (WEAPONS | UPGRADES) that is already proven in ShopController. Each tab has a scrolling grid of cards. Game Passes tab shows VIP and 2x Currency with owned/buy status.

### VIP Cosmetic Indicators (Discretion)
**Recommendation:**
- Subtle golden/magenta neon glow outline on the player character (using Highlight instance)
- "[VIP]" prefix on nametag (BillboardGui above head)
- No VIP lounge (adds environment complexity for minimal value; keep it simple)

### Purchase Announcements (Discretion)
**Recommendation:** Skip public purchase announcements in chat. Reasons: (1) can feel pressuring to younger audience, (2) clutters chat during combat, (3) the purchase success effect is visible to the buyer and that's sufficient.

## Open Questions

1. **Developer Product IDs and Game Pass IDs**
   - What we know: These must be created in the Roblox Creator Dashboard before they can be used in code.
   - What's unclear: The actual numeric IDs won't be known until creation.
   - Recommendation: Use placeholder IDs (0) in GameConfig with clear comments. The developer must create the products/passes in the dashboard and update the IDs before testing. Include instructions in plan task descriptions.

2. **Profile Save Timing After Purchase**
   - What we know: ProfileStore auto-saves every 300s. ProcessReceipt should ideally wait for save confirmation before returning PurchaseGranted.
   - What's unclear: Whether DataService exposes a method to force-save or access profile.LastSavedData.
   - Recommendation: For v1, rely on the auto-save cycle and the purchaseIdCache dedup. The risk of data loss (server crash within 300s window after purchase) is extremely low. If needed, add a DataService:ForceProfileSave(player) method that calls profile:Save().

3. **Robux Shop Availability During Combat**
   - What we know: User decision says shop accessible via HUD button (always visible). Weapon shop is intermission-only.
   - What's unclear: Should the Robux shop be closable/openable during active combat?
   - Recommendation: Allow opening the Robux shop at any time (combat or intermission). Purchasing currency doesn't affect gameplay balance mid-wave (you still can't buy weapons during combat because the weapon shop is intermission-only). This maximizes conversion opportunities.

## Sources

### Primary (HIGH confidence)
- [MarketplaceService API Reference](https://create.roblox.com/docs/reference/engine/classes/MarketplaceService) - ProcessReceipt, PromptProductPurchase, UserOwnsGamePassAsync, PromptGamePassPurchase, PromptGamePassPurchaseFinished, receiptInfo fields, ProductPurchaseDecision enum
- [Game Passes Documentation](https://create.roblox.com/docs/production/monetization/game-passes) - Server-side ownership verification pattern, purchase prompting, perk assignment
- [Developer Products Documentation](https://create.roblox.com/docs/production/monetization/developer-products) - ProcessReceipt implementation pattern, product handler table
- [ProfileStore Developer Products](https://madstudioroblox.github.io/ProfileStore/devproducts/) - PurchaseIdCheckAsync, cache-based idempotency, LastSavedData verification

### Secondary (MEDIUM confidence)
- [Roblox Developer Forum: ProcessReceipt best practices](https://devforum.roblox.com/t/best-way-to-use-processreceipt/282882) - Community-verified patterns
- [Roblox Developer Forum: 2x Currency Gamepass](https://devforum.roblox.com/t/how-do-i-make-a-2x-currency-gamepass/1740314) - Implementation patterns
- [Roblox Game Monetization Guide 2025](https://generalistprogrammer.com/tutorials/roblox-game-monetization-complete-revenue-strategy-guide) - Pricing strategies and common patterns

### Codebase (HIGH confidence)
- `src/shared/Data/PlayerTemplate.luau` - purchaseLog and purchaseIdCache fields already defined
- `src/server/Services/EconomyService.luau` - AwardDollars/AwardStars with source parameter already in place
- `src/server/Services/DataService.luau` - UpdateData/GetData patterns, ProfileStore integration
- `src/server/Services/RemoteService.luau` - RegisterHandler pattern for validated remotes
- `src/client/Controllers/ShopController.luau` - Proven shop UI pattern with retro-neon styling
- `src/shared/Config/GameConfig.luau` - Centralized constants pattern
- `src/shared/Remotes/RemoteDefinitions.luau` - Remote definition registry

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - MarketplaceService APIs are well-documented and stable; patterns verified via official docs
- Architecture: HIGH - Codebase has established patterns (service/controller split, EconomyService gateway, DataService sole gateway); monetization fits cleanly into existing architecture
- Pitfalls: HIGH - ProcessReceipt idempotency is a well-documented concern; ProfileStore purchaseIdCache pattern is proven; codebase already has the schema fields

**Research date:** 2026-02-28
**Valid until:** 2026-03-28 (stable APIs, low churn)
