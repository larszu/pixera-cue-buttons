# PIXERA Cue Buttons

Native macOS-App, die aus PIXERA-Timeline-Cues importierbare Buttons für Bitfocus Companion 5.1 erzeugt. Jeder Button übernimmt Cue-Nummer, Namen und Farbe. Auf Tastendruck springt PIXERA zum jeweiligen Cue und führt dessen eingestellte Operation aus.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshot-dunkel.webp">
  <img src="docs/screenshot-hell.webp" width="600" alt="PIXERA Cue Buttons nach dem Scan: 13 Cues aus zwei Timelines mit Nummer, Namen und HEX-Farbe, Raster 5 × 3">
</picture>

*Die App nach einem Scan gegen einen lokalen PIXERA-Simulator.*

## Download

Lade das macOS-Universal-ZIP von den [GitHub-Releases](https://github.com/larszu/pixera-cue-buttons/releases) herunter. Entpacke es und ziehe **PIXERA Cue Buttons.app** nach Programme. Die App läuft ab macOS 14 auf Apple Silicon und Intel. Sie ist ad hoc signiert und nicht Apple-notarisiert; macOS kann beim ersten Öffnen eine manuelle Freigabe unter **Datenschutz & Sicherheit** verlangen.

## Verwendung

1. Aktiviere in **PIXERA → Settings → API → Access** einen Eingang vom Typ **JSON/TCP**, zum Beispiel auf Port 1400. Starte PIXERA nach einer Änderung der API-Einstellungen neu. Wenn eine Allowlist aktiv ist, erlaube den Zugriff für die Rechner mit der App und mit Companion. [PIXERA Native API](https://help.pixera.one/en_US/api/pixera-native-api-introduction-)
2. Installiere in Companion das Modul **AVStumpfl – Pixera**. [Companion-Modul](https://bitfocus.io/connections/avstumpfl-pixera)
3. Gib in der App die IPv4-Adresse des PIXERA-Servers ein und klicke **Cues scannen**. Du kannst alle Timelines oder eine einzelne Timeline wählen. Für die Farben stehen **Alle Farben**, **Grüntöne** und die exakten HEX-Farben aus dem Scan zur Auswahl.
4. Wähle das Raster **5 × 3** oder **8 × 4** und exportiere die Buttons. Die App reserviert links eine Spalte für die Seitennavigation und verteilt bei Bedarf weitere Cues auf zusätzliche Seiten.
5. Lade die erzeugten Dateien in Companion unter **Import/Export → Buttons**. Wähle **Neue Seite**, um nichts zu überschreiben. Wenn du bereits reservierte Cue-Seiten aktualisierst, wähle diese als Ziel; der Import ersetzt ihren Inhalt. Ordne alle Seiten derselben PIXERA-Verbindung zu und importiere sie in ihrer Nummernreihenfolge. [Companion Import/Export](https://companion.free/user-guide/v5.1/config/import-export/)

Wenn du Cues ergänzt, umlabelst oder umfärbst, scanne erneut und importiere die generierten Seiten erneut. Du kannst unter den Verbindungseinstellungen auch über einen **JSON/TCP (dl)**-Port scannen. Companion benötigt für das PIXERA-Modul weiterhin einen **JSON/TCP**-Port.

## Build

Voraussetzung für den Build ist Xcode mit Swift 6. Die gebaute App läuft ab macOS 14 auf Apple Silicon und Intel und braucht keine zusätzliche Laufzeitumgebung.

```sh
./test.sh
./build.sh
open "build/PIXERA Cue Buttons.app"
```

`./build.sh --local` baut nur für die Architektur des aktuellen Macs. Der Build signiert die App lokal ad hoc. Für die Verteilung außerhalb der eigenen Build-Umgebung gelten die macOS-Vorgaben für Signatur und Notarisierung.

Das App-Symbol liegt fertig als `Resources/AppIcon.icns` im Repo und stammt aus dem gemeinsamen Icon-Satz der Lars Zumpe Medienproduktion (`larszu/lz-icons`). Der Build kopiert die Datei nur. `./test.sh` prüft vorher mit `iconutil`, dass macOS sie lesen kann und dass sie 16, 32, 128, 256 und 512 px je einfach und in Retina enthält. Der Release-Lauf prüft danach am fertigen Bündel, dass es genau diese Datei unter dem in `Info.plist` eingetragenen Namen mitbringt. Ein neues Icon ersetzt diese eine Datei; am Build ändert sich nichts.

Der GitHub-Workflow **Release** baut und testet die Universal-App. Ein Tag im Format `vX.Y.Z` setzt die App-Version aus dem Tag und veröffentlicht das ZIP im GitHub-Release. Ein manueller Start auf einem Branch speichert das ZIP nur als Workflow-Artefakt.

## Integration

Der Scan verwendet `Pixera.Timelines.getTimelines`, `Timeline.getName`, `Timeline.getCues`, `Cue.getAttributes` und `Cue.getColor`. Die Buttons verwenden die **API**-Aktion des Companion-Moduls mit `Pixera.Timelines.Cue.apply` und dem eindeutigen Handle. Das erzeugte Dateiformat ist das Seitenimportformat von Companion 5.1. [PIXERA API-Referenz](https://help.pixera.one/en_US/api-commands) · [Companion-Modulquellcode](https://github.com/bitfocus/companion-module-avstumpfl-pixera)

Die Tests prüfen beide PIXERA-Protokolle und den Export mehrerer Companion-Seiten mit simulierten Antworten. Die Schrift Public Sans liegt unter der [SIL Open Font License](Resources/Fonts/OFL.txt) bei.

Fremdbestandteile mit Lizenztexten stehen in [THIRD_PARTY_NOTICES.txt](Resources/THIRD_PARTY_NOTICES.txt); die App öffnet die Datei unter **PIXERA Cue Buttons → Lizenzen von Drittanbietern**. `Tools/drittlizenzen.py` erzeugt sie. Test und Build brechen ab, wenn ein mitgelieferter Bestandteil dort fehlt.

`./test.sh --companion` startet zusätzlich eine getrennte Companion-5.1-Instanz aus `/Applications/Companion.app` mit temporärer Konfiguration. Der Test importiert zwei erzeugte Seiten, prüft die gemeinsame Modulverbindung und drückt alle 13 Buttons. Ein lokaler PIXERA-Simulator prüft die tatsächlich gesendeten Cue-Befehle. Das PIXERA-Modul muss für die Testinstanz über den offiziellen Modulkatalog verfügbar sein. Die persönliche Companion-Konfiguration und ein echter PIXERA-Server werden nicht verwendet.
