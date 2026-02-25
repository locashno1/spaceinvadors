# Phase 7: Economy & Progression - Context

**Gathered:** 2026-02-25
**Status:** Ready for planning

<domain>
## Phase Boundary

Players earn Dollars and Stars through combat, spend them on weapons and upgrades at the Weapon Shop NPC, and experience a balanced progression curve that rewards play without hyperinflation. Requirements: ECON-01 through ECON-09, WEAP-10, WEAP-11.

This phase does NOT include: Robux purchases (Phase 9), lobby systems (Phase 8), daily rewards (Phase 10), or pet/gacha systems (v2).

</domain>

<decisions>
## Implementation Decisions

### Shop-Erlebnis
- Proximity-Prompt am NPC zum Öffnen der Shop-UI (E-Taste / Tap)
- Shop nur während der Intermission-Phase nutzbar — zwingt zu strategischen Entscheidungen zwischen den Wellen
- Auffälliges Kauf-Feedback: Kauf-Animation, Partikel-Burst, Waffe leuchtet kurz auf, satisfying Sound-Effekt
- Waffen-Preise und aktuelle Spieler-Saldi gut sichtbar in der UI

### Star-Pickups
- Leuchtende Stern-Formen mit Neon-Glow, pulsierend — passend zum Retro-Neon-Artstyle
- Magnet-Effekt: Stars fliegen zum Spieler wenn er nah genug ist (ca. 10-15 Studs Radius)
- Stars verschwinden nach einer gewissen Zeit (Despawn-Timer) — erzeugt Dringlichkeit und hält das Feld performant sauber
- Stars sind first-come-first-serve: jeder Spieler kann sie aufsammeln
- Boss-Kills garantieren 3-5 Star-Drops, normale Aliens 10% Chance

### Upgrade-System
- Einzelne Stats separat upgradebar: Damage, Fire Rate, Range — jeweils 3 Tiers = 9 Käufe pro Waffe
- Eskalierende Preise pro Tier (Tier 1 günstig, Tier 2 teurer, Tier 3 sehr teuer)
- Sichtbare Veränderung der Waffe pro Tier (z.B. Glow-Effekt oder Farbwechsel — Tier 1/2/3 visuell unterscheidbar)
- Vorher/Nachher Stat-Vorschau vor dem Kauf (z.B. "Damage: 25 → 30")

### Wirtschafts-Balance
- Erster zusätzlicher Waffenkauf nach ca. 3-5 Wellen möglich — schnelles erstes Erfolgserlebnis
- Neuer Spieler startet mit nur dem Blaster und 0 Dollars / 0 Stars — alles muss verdient werden
- Bei Game Over: Spieler behält alle Dollars, Stars, gekaufte Waffen und Upgrades permanent — nur nicht eingesammelter Loot auf dem Feld geht verloren
- Permanenter Fortschritt über Sessions hinweg (ProfileStore-Persistenz)

### Claude's Discretion
- Shop-UI Layout (Grid vs. Tabs vs. Liste)
- Star-Sammel-Feedback (Sound, Pop-up-Stil, evtl. Kombo-Zähler)
- Exakte Despawn-Zeit für Stars
- Anti-Inflations-Strategie (gedeckelte Einnahmen, Preis-Skalierung, oder Kombination)
- Exakte Waffenpreise und Upgrade-Kosten (passend zu "erste Waffe nach 3-5 Wellen")
- Visuelles Tier-System für Waffen (Farbschema, Glow-Intensität)

</decisions>

<specifics>
## Specific Ideas

- Shop-Zugang bewusst auf Intermission beschränkt — der Moment zwischen Wellen soll sich wie eine "Aufrüstungs-Phase" anfühlen
- Kauf-Feedback soll sich richtig belohnend anfühlen (Partikel, Sound, Glow) — nicht nur eine UI-Bestätigung
- Star-Magnet-Effekt soll das Einsammeln im Kampfchaos weniger frustrierend machen
- 9 Upgrades pro Waffe (3 Stats x 3 Tiers) gibt eine lange, befriedigende Progressionskurve
- "Alles behalten außer Feld-Loot" bei Game Over belohnt aktives Spielen ohne Bestrafungs-Gefühl

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope

</deferred>

---

*Phase: 07-economy-progression*
*Context gathered: 2026-02-25*
