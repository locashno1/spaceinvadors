# Phase 8: Multiplayer & Lobby - Context

**Gathered:** 2026-02-25
**Status:** Ready for planning

<domain>
## Phase Boundary

Up to 8 players matchmake through a lobby, teleport into a game server together, and fight aliens cooperatively with difficulty that scales to player count -- including mid-session joins. Three game modes: Normal, Hard, Endlos (Endless). MemoryStoreService-based matchmaking with lobby merging.

</domain>

<decisions>
## Implementation Decisions

### Lobby-Erlebnis
- Raumstation-Hangar als physischer Lobby-Raum (passend zum Space Station Environment aus Phase 2)
- Spieler laufen frei herum, sehen andere Spieler, können Emotes nutzen
- Shop-NPC ist in der Lobby zugänglich -- Waffen kaufen/upgraden vor dem Spiel
- Kleiner Übungsbereich (Schießstand) zum Waffen-Testen während man wartet
- Arcade-Aufregung als Atmosphäre: Neon-Lichter, pulsierende Elektronik-Musik, leuchtende Countdown-Displays
- Ready-System mit 60-Sekunden-Timer: alle Ready = sofortiger Start, Timer-Ablauf startet auch für nicht-ready Spieler
- Timer startet bei 2+ Spielern in der Lobby

### Matchmaking-Flow
- Auto-Match plus Freunde-Einladung (Invite-Button für private Lobbies)
- Matchmaking nach gewähltem Modus (Normal / Hard / Endlos) -- nur gleiche Modi gematcht
- Timer startet bei 2+ Spielern in der Lobby
- Halbvolle Lobbies werden per MemoryStoreService gemergt bevor der Timer abläuft
- Ziel: Möglichst volle Lobbies durch Merge-Mechanik

### Mid-Session-Join
- Spieler spawnt direkt beim Team mit kurzem Schutzschild (3-5s Unverwundbarkeit)
- Behält eigenes gespeichertes Inventar (Waffen, Upgrades aus ProfileStore)
- Beitreten nur bis zum ersten Boss-Wave (Wave 10) möglich -- danach Session geschlossen
- Beim Verlassen: 30-Sekunden Bot-Ersatz (einfache KI), dann verschwindet der Bot
- Team bekommt Nachricht bei Join und Leave

### Spieler-Skalierung & Game-Modi
- Feind-Skalierung: Beides kombiniert -- mehr Feinde UND höhere HP pro zusätzlichem Spieler
- Schwierigkeit reduziert sich NICHT beim Verlassen (per MULT-06)
- Hard-Modus unterscheidet sich durch: +50% Feind-HP/Schaden, schnellere Waves (kürzere Pausen), zufällige Wave-Modifier (z.B. "alle Feinde haben Schilde", "doppelte Geschwindigkeit")
- Endlos-Modus: Endlose Waves mit steigender Schwierigkeit, Bonus-Belohnungen alle 10 Waves (extra Dollars/Stars), Highscore basiert auf höchster Wave
- Weniger Drops ist NICHT Teil des Hard-Modus -- Belohnungen bleiben gleich

### Claude's Discretion
- Solo-Spieler-Balance (machbar vs fordernd -- Claude optimiert so dass beides Spaß macht)
- Genaue Skalierungs-Multiplikatoren pro Spieler (z.B. +25% oder +30% HP pro Spieler)
- Bot-KI-Verhalten beim 30s-Ersatz (einfach halten)
- Lobby-Merge-Algorithmus (MemoryStoreService-Implementierung)
- Spawn-Schutzschild-Dauer (3-5 Sekunden)
- Übungsbereich-Layout im Hangar
- Endlos-Modus Belohnungs-Skalierung pro 10-Wave-Meilenstein

</decisions>

<specifics>
## Specific Ideas

- Lobby-Atmosphäre: Arcade-Aufregung -- Neon-Lichter, pulsierende Musik, Countdown-Displays wie eine Arcade-Halle
- Übungsbereich: Kleiner Schießstand in der Lobby zum Waffen-Testen
- Hard-Modus Wave-Modifier: Zufällige Effekte pro Wave (Schild-Feinde, Geschwindigkeits-Boost, etc.) -- sorgt für Abwechslung
- Endlos-Modus: Milestone-Belohnungen alle 10 Waves motivieren zum Weiterspielen
- Bot-Ersatz beim Verlassen: Weicher Übergang statt plötzlichem Verschwinden

</specifics>

<deferred>
## Deferred Ideas

None -- discussion stayed within phase scope

</deferred>

---

*Phase: 08-multiplayer-lobby*
*Context gathered: 2026-02-25*
