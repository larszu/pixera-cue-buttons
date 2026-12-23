# PROJECT_CONTEXT – pixera-cue-buttons
Stand 2026-12-16 · erzeugt aus Issues, PRs, Doku, git log, Memory (keine Chats) · Verifikationsstatus je Punkt: getestet / nur gebaut / unklar

## Zweck, Zielgruppe, Reife, Version
- Native macOS-App, die aus PIXERA-Timeline-Cues importierbare Buttons für Bitfocus Companion 5.1 erzeugt (Nummer, Name, Farbe); Tastendruck springt zum Cue und führt dessen Operation aus (README).
- Zielgruppe: Bediener von PIXERA-Medienservern, die Companion nutzen (README; Zielgruppe nicht ausdrücklich beschrieben, abgeleitet).
- Läuft ab macOS 14, Apple Silicon und Intel; mit Developer ID signiert und notarisiert (README).
- Reife: kleines Repo, 4 Commits seit 2026-11-27, ein Release (git log, gh release).
- Version: v1.0.0 (2026-11-27) (Release/Tag). Memory-Dateien zu diesem Repo: keine.

## Entscheidungen (Datum, Quelle, wer: Nutzer/KI)
- Anbindung über PIXERA Native API (JSON/TCP) mit `Pixera.Timelines.getTimelines`, `Timeline.getName/getCues`, `Cue.getAttributes/getColor`; Buttons nutzen die API-Aktion des Companion-Moduls mit `Pixera.Timelines.Cue.apply` und eindeutigem Handle (README; Urheber nicht belegt, Commit 8b0cef6).
- Export als Seitenimportformat von Companion 5.1; links eine Spalte für Seitennavigation, Überlauf auf weitere Seiten; Raster 5x3 oder 8x4 (README).
- Import-Hinweis "Neue Seite", um nichts zu überschreiben (README).
- Release per Tag `vX.Y.Z`, Version kommt aus dem Tag (README, Commit 8ccee22).
- Schrift Public Sans (SIL OFL) beigelegt (README).
- Test gegen Companion nur mit getrennter Instanz und temporärer Konfiguration, nie mit persönlicher Companion-Konfiguration oder echtem PIXERA-Server (README).

## Abgelehnt oder verworfen (mit Grund)
- Keine Issues, keine geschlossenen PRs mit Ablehnung; nichts belegt.

## Bekannte Bugs und Grenzen
- Ein lokaler Build ist nur ad hoc signiert; signiert und notarisiert wird im Release-Workflow (`packaging/mac-signieren.sh`).
- PIXERA muss nach Änderung der API-Einstellungen neu gestartet werden; Allowlist muss App-Rechner und Companion erlauben (README).
- Änderungen an Cues erfordern erneuten Scan und Re-Import; Import in bestehende Seiten ersetzt deren Inhalt (README).
- Companion braucht weiterhin einen JSON/TCP-Port, auch wenn die App über JSON/TCP (dl) scannt (README).
- Nur macOS (README).

## Verifikationsstand je Kernfunktion
| Funktion | Stand | Beleg |
| --- | --- | --- |
| Scan und Export (Protokolle, mehrere Seiten) | getestet gegen Simulator | README, Tests/Smoke.swift, test.sh |
| Companion-Import, 13 Buttons drücken | getestet gegen Companion 5.1 und PIXERA-Simulator | Tests/CompanionIntegration.mjs (`./test.sh --companion`); Lauf nur lokal, kein CI-Beleg |
| Gegen echten PIXERA-Server | unklar | README: echter Server wird in Tests nicht verwendet; kein Hardware-Issue |
| Universal-Build und Release | getestet (Release-Lauf) | Workflow-Lauf 2026-11-27 success (Commit 8fa3b0b); ein Dispatch-Lauf cancelled |
| CI auf PRs/main | unklar | nur release.yml vorhanden, kein Test-Workflow auf Push |

## Abhängigkeiten zu anderen LZ-Repos
- `larszu/lz-icons`: Das App-Symbol `Resources/AppIcon.icns` kommt aus dem gemeinsamen Icon-Satz und liegt fertig im Repo (Issue #4). Extern: Bitfocus Companion 5.1, Modul AVStumpfl – Pixera, PIXERA Native API.

## Offene Punkte (Issues)
- Keine offenen Issues oder PRs.

## Widersprüche Doku/Code
- Keine gefunden. README beschreibt Build, Tests und Release konsistent mit Workflow und Tag v1.0.0.
