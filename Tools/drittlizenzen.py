#!/usr/bin/env python3
"""Erzeugt Resources/THIRD_PARTY_NOTICES.txt: Fremdbestandteile der App mit Lizenztexten.

    python3 Tools/drittlizenzen.py            # Datei neu schreiben
    python3 Tools/drittlizenzen.py --pruefen  # Exit 1, wenn sie veraltet ist

build.sh und test.sh rufen --pruefen auf. Der Lauf bricht ab, wenn etwas in die App käme, das hier
nicht steht: eine Datei in Resources/Fonts/ oder ein importiertes Modul, das nicht zu macOS gehört.
"""
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
FONTS = REPO / "Resources" / "Fonts"
ZIEL = REPO / "Resources" / "THIRD_PARTY_NOTICES.txt"

# Module aus macOS selbst; sie werden nicht mitgeliefert.
MACOS = {"AppKit", "CoreText", "Darwin", "Foundation", "Network", "SwiftUI", "UniformTypeIdentifiers"}

# Mitgelieferte Schriften: Datei -> (Name, Quelle, Lizenz, Textdatei)
SCHRIFTEN = {
    "PublicSans.ttf": ("Public Sans", "https://github.com/uswds/public-sans", "SIL Open Font License 1.1", "OFL.txt"),
}

KOPF = """PIXERA Cue Buttons – Lizenzen von Drittanbietern / Third-party notices
Lars Zumpe Medienproduktion · https://github.com/larszu/pixera-cue-buttons

Erzeugt mit Tools/drittlizenzen.py. Nicht von Hand bearbeiten.

Diese Fremdbestandteile stecken in der App. Für sie gelten ihre eigenen Lizenzen.
These third-party components ship with the app under their own licences.
"""


def fehlende_hinweise():
    texte = {eintrag[3] for eintrag in SCHRIFTEN.values()}
    fehlt = [f"Resources/Fonts/{d.name}: kein Eintrag in SCHRIFTEN"
             for d in sorted(FONTS.iterdir()) if d.name not in SCHRIFTEN and d.name not in texte and d.name != ".DS_Store"]
    fehlt += [f"Resources/Fonts/{n}: steht in SCHRIFTEN, fehlt aber" for n in sorted({*SCHRIFTEN, *texte})
              if not (FONTS / n).is_file()]
    for quelle in sorted((REPO / "Sources").rglob("*.swift")):
        for modul in re.findall(r"^\s*(?:@\w+\s+)*import\s+(?:(?:struct|class|enum|protocol|func|let|var|typealias)\s+)?(\w+)",
                                quelle.read_text(encoding="utf-8"), re.M):
            if modul not in MACOS:
                fehlt.append(f"{quelle.name}: Modul {modul} gehört nicht zu macOS")
    if (REPO / "Package.swift").exists():
        fehlt.append("Package.swift: Swift-Pakete hier aufnehmen")
    return fehlt


def erzeugen():
    teile = [KOPF]
    for datei, (name, quelle, lizenz, text) in sorted(SCHRIFTEN.items()):
        teile.append(f"{'=' * 78}\n{name} (Schrift, {datei})\nLizenz: {lizenz}\nQuelle: {quelle}\n{'=' * 78}\n\n"
                     + (FONTS / text).read_text(encoding="utf-8").replace("\r\n", "\n").strip() + "\n")
    return "\n".join(teile)


def main():
    if fehlt := fehlende_hinweise():
        raise SystemExit("Lizenzhinweise fehlen (Tools/drittlizenzen.py):\n  " + "\n  ".join(fehlt))
    neu = erzeugen()
    if "--pruefen" in sys.argv[1:]:
        if not ZIEL.exists() or ZIEL.read_text(encoding="utf-8") != neu:
            raise SystemExit(f"{ZIEL.name} ist veraltet: python3 Tools/drittlizenzen.py")
        return
    ZIEL.write_text(neu, encoding="utf-8")


if __name__ == "__main__":
    main()
