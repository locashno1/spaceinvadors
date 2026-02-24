# Phase 5: HUD & Player Interface - Context

**Gathered:** 2026-02-23
**Status:** Ready for planning

<domain>
## Phase Boundary

Comprehensive heads-up display showing health, base status, currencies, weapon info, wave progress, kills, and scores — with mobile-friendly layout, camera options (First/Third-Person), and responsive design across screen sizes. No new gameplay mechanics — purely visual information and camera controls.

</domain>

<decisions>
## Implementation Decisions

### HUD-Layout & Stil
- **Retro-Arcade visual style**: Pixel-artige Schrift, dicke Balken mit harten Kanten, klassischer Arcade-Look — passend zum Retro-Futuristic-Neon-Thema des Spiels
- Player-HP-Balken reagiert auf Schaden mit **Smooth Tween** (gleitet sanft zum neuen Wert über ~0.3s)
- Basis-HP-Balken (oben Mitte) hat **gleiche Größe wie Player-HP** — konsistenter Stil, nur andere Position und Label
- Währungen (Dollar + Stars) mit **animierten Icons + Odometer-Effekt** — Zahlen zählen hoch/runter bei Änderungen

### Waffen- & Ammo-Anzeige
- **3-Slot-Leiste sichtbar** (unten Mitte): Alle 3 Loadout-Slots permanent sichtbar, aktiver Slot hervorgehoben, Ammo-Details nur für aktive Waffe
- Nachladen: **Ammo-Balken füllt sich** sichtbar von links nach rechts während Reload
- Waffen-Wechsel: **Slot-Highlight-Animation** — aktiver Slot blinkt kurz auf bei Wechsel
- Wenig Ammo: **Farbwechsel unter 25%** — Zahl wird rot, kein Blinken

### Scoreboard & Killfeed
- Killfeed zeigt **Spielername + Waffe + Gegnertyp** (z.B. "xPlayer42 [Railgun] ▸ Drone Scout")
- **Boss-Kills farblich hervorgehoben** in Gold/Gelb, normale Kills in Weiß
- Killfeed zeigt auch **Basis-Schaden** als eigener Eintrag (z.B. "Drone Scout ▸ BASE [-15 HP]" in Rot)
- Scoreboard (Tab): **Kills, Dollars, Schaden** pro Spieler
- Scoreboard mit **dunklem Hintergrund-Overlay** — Bildschirm abgedunkelt, Scoreboard klar lesbar

### Kamera-System
- FP/TP-Wechsel via **stufenlosen Scroll-Zoom** — Mausrad zoomt nahtlos rein/raus, nah genug = First-Person
- **Kein Screen Shake** bei Schaden — Kamera bleibt stabil, nur rote Vignette zeigt Treffer
- Mobile: **Rechte Bildschirmhälfte** für Kamera-Drehen (Touch-Drag), linke für Bewegung
- **Min/Max-Zoom-Grenzen** — Zoom nur zwischen Minimum (First-Person) und Maximum begrenzt
- **Automatische Wand-Kollision** — Kamera springt näher ran bei Hindernissen, geht zurück wenn frei
- **Spectate nach Tod** — Nach Tod auf einen Mitspieler wechseln und dessen Sicht sehen

### Claude's Discretion
- Third-Person Kamera-Stil (Over-the-Shoulder vs Center-Cam)
- Standard-Kamera-Abstand in Third-Person
- Killfeed-Eintragszahl (5 vs 8 gleichzeitig sichtbar)
- Killfeed Ein-/Ausblende-Animation
- Scoreboard-Sortierung (klickbare Header vs fest)
- Exakte Retro-Arcade Farbpalette und Schriftgröße

</decisions>

<specifics>
## Specific Ideas

- Retro-Arcade Stil soll zum bestehenden "Retro-futuristic neon" Art Style des Spiels passen — dicke Pixel-Balken und harte Kanten, aber mit Neon-Glow als Akzent
- Killfeed mit Waffennamen in eckigen Klammern: "[Railgun]", "[Frost Ray]" etc. — gut lesbar
- Basis-Schaden im Killfeed in Rot dargestellt — macht sofort klar dass die Basis angegriffen wird
- 3-Slot Waffen-Leiste unten in der Mitte erinnert an klassische Shooter-HUDs
- Spectate-Modus nach Tod: Spieler soll zwischen lebenden Mitspielern wechseln können

</specifics>

<deferred>
## Deferred Ideas

None — discussion stayed within phase scope

</deferred>

---

*Phase: 05-hud-player-interface*
*Context gathered: 2026-02-23*
