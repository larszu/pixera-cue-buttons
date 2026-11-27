# PIXERA Cue Buttons

Native macOS-App, die aus PIXERA-Timeline-Cues importierbare Buttons für Bitfocus Companion 5.1 erzeugt. Jeder Button übernimmt Cue-Nummer, Namen und Farbe. Auf Tastendruck springt PIXERA zum jeweiligen Cue und führt dessen eingestellte Operation aus.

## Verwendung

1. Aktiviere in **PIXERA → Settings → API → Access** einen Eingang vom Typ **JSON/TCP**, zum Beispiel auf Port 1400. Starte PIXERA nach einer Änderung der API-Einstellungen neu. Wenn eine Allowlist aktiv ist, erlaube den Zugriff für die Rechner mit der App und mit Companion. [PIXERA Native API](https://help.pixera.one/en_US/api/pixera-native-api-introduction-)
2. Installiere in Companion das Modul **AVStumpfl – Pixera**. [Companion-Modul](https://bitfocus.io/connections/avstumpfl-pixera)
3. Gib in der App die IPv4-Adresse des PIXERA-Servers ein und klicke **Cues scannen**. Du kannst alle Timelines oder eine einzelne Timeline wählen. Für die Farben stehen **Alle Farben**, **Grüntöne** und die exakten HEX-Farben aus dem Scan zur Auswahl.
4. Wähle das Raster **5 × 3** oder **8 × 4** und exportiere die Buttons. Die App reserviert links eine Spalte für die Seitennavigation und verteilt bei Bedarf weitere Cues auf zusätzliche Seiten.
5. Lade die erzeugten Dateien in Companion unter **Import/Export → Buttons**. Wähle eine freie oder reservierte Zielseite, da der Import ihren Inhalt ersetzt. Ordne die Verbindung dem vorhandenen PIXERA-Modul zu. Importiere mehrere Dateien in ihrer Nummernreihenfolge. [Companion Import/Export](https://companion.free/user-guide/v5.1/config/import-export/)

Wenn du Cues ergänzt, umlabelst oder umfärbst, scanne erneut und importiere die generierten Seiten erneut. Du kannst unter den Verbindungseinstellungen auch über einen **JSON/TCP (dl)**-Port scannen. Companion benötigt für das PIXERA-Modul weiterhin einen **JSON/TCP**-Port.

## Build

Voraussetzung für den Build ist Xcode mit Swift 6. Die gebaute App läuft ab macOS 14 auf Apple Silicon und Intel und braucht keine zusätzliche Laufzeitumgebung.

```sh
./test.sh
./build.sh
open "build/PIXERA Cue Buttons.app"
```

`./build.sh --local` baut nur für die Architektur des aktuellen Macs. Der Build signiert die App lokal ad hoc. Für die Verteilung außerhalb der eigenen Build-Umgebung gelten die macOS-Vorgaben für Signatur und Notarisierung.

## Integration

Der Scan verwendet `Pixera.Timelines.getTimelines`, `Timeline.getName`, `Timeline.getCues`, `Cue.getAttributes` und `Cue.getColor`. Die Buttons verwenden die **API**-Aktion des Companion-Moduls mit `Pixera.Timelines.Cue.apply` und dem eindeutigen Handle. Das erzeugte Dateiformat ist das Seitenimportformat von Companion 5.1. [PIXERA API-Referenz](https://help.pixera.one/en_US/api-commands) · [Companion-Modulquellcode](https://github.com/bitfocus/companion-module-avstumpfl-pixera)

Die Tests prüfen beide PIXERA-Protokolle und den Export mehrerer Companion-Seiten mit simulierten Antworten. Die Schrift Public Sans liegt unter der [SIL Open Font License](Resources/Fonts/OFL.txt) bei.
