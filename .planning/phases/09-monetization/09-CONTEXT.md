# Phase 9: Monetization - Context

**Gathered:** 2026-02-28
**Status:** Ready for planning

<domain>
## Phase Boundary

Optional Robux purchases for in-game currencies (Dollars and Stars) and Game Passes (VIP, 2x Currency). All transactions handled server-side via MarketplaceService ProcessReceipt with idempotency. All gameplay content remains earnable through gameplay alone -- no pay-to-win.

</domain>

<decisions>
## Implementation Decisions

### Shop-UI & Zugang
- Shop erreichbar ueber BEIDES: Shop-NPC im Station-Bereich UND HUD-Button (maximale Sichtbarkeit)
- Shop zeigt nur Robux-Preis und Waehrungsmenge -- keine Gameplay-Zeitvergleiche

### Claude's Discretion: Shop-Layout & Preise
- Anzahl der Waehrungspaket-Stufen (pro Waehrung) liegt bei Claude -- passend zur Spielbalance waehlen
- Ob groessere Pakete einen ueberproportionalen Bonus geben, liegt bei Claude -- gaengige Roblox-Patterns beachten
- Tab-basiertes oder Single-Page Layout liegt bei Claude

### VIP Game Pass
- Einmalkauf (dauerhaft) -- kein Abo-Modell
- Leichte Convenience-Vorteile erlaubt (z.B. schnellerer Respawn, Extra-Slots) -- KEIN direkter Kampfvorteil
- Kosmetische VIP-Indikatoren (Glow, Nametag etc.) liegen bei Claude
- Ob ein exklusiver VIP-Bereich (Lounge) existiert, liegt bei Claude

### Kauferlebnis & Feedback
- Grosser Erfolgseffekt bei Kauf: Neon-Partikel-Explosion, Sound, Popup mit Bestaetigung
- Kein eigenes Confirm-Popup vor dem Roblox-Kaufdialog -- Roblox-Dialog reicht
- Fehlgeschlagene Kaeufe: klare Fehlermeldung mit Option zum Erneut-Versuchen
- Ob Kaeufe oeffentlich sichtbar sind (Chat-Nachricht), liegt bei Claude

### Pay-to-Win Grenzen
- Gekaufte und verdiente Dollars sind identisch -- keine Trennung. Zahler koennen Upgrades schneller kaufen, aber alles ist erspielbar
- Kein taegliches Kauflimit -- Roblox-eigene Schutzmassnahmen (Elternkontrollen) reichen
- Ob der 2x Currency Pass auch Stars verdoppelt oder nur Dollars, liegt bei Claude (Economy-Balance aus Phase 7 beachten)

</decisions>

<specifics>
## Specific Ideas

- Retro-futuristischer Neon-Stil passend zum Rest des Spiels fuer Shop-UI
- Kauf-Erfolgseffekt soll sich besonders anfuehlen -- grosser Neon-Partikel-Moment
- VIP-Perks muessen klar als Convenience kommuniziert werden, nicht als Macht-Vorteil

</specifics>

<deferred>
## Deferred Ideas

None -- discussion stayed within phase scope

</deferred>

---

*Phase: 09-monetization*
*Context gathered: 2026-02-28*
