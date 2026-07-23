#!/usr/bin/env python3
"""Audit statique minimal des contrastes du front ColdRoom ERP Pro.

Ce script ne remplace pas les tests visuels sur appareil, mais bloque les
régressions les plus fréquentes : thème sombre global sur écrans clairs,
couleurs Material brutes trop claires, texte blanc dans un fichier non prévu
pour une surface sombre et palette principale sous 4.5:1.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
UI_ROOTS = [ROOT / "lib/features", ROOT / "lib/shared"]
DARK_FILES = {
    ROOT / "lib/features/rapports/rapports_screen.dart",
    ROOT / "lib/shared/widgets/app_drawer.dart",
    ROOT / "lib/shared/widgets/premium_widgets.dart",
}
WHITE_TEXT_ALLOWED = {
    ROOT / "lib/features/ai_agent/ai_agent_screen.dart",
    ROOT / "lib/features/analytique/analytique_screen.dart",
    ROOT / "lib/features/ventes/ventes_screen.dart",
    *DARK_FILES,
}

PALETTE = {
    "primary": "0F5FCC",
    "success": "1B5E20",
    "warning": "8A4B00",
    "danger": "B3261E",
    "info": "0B57D0",
    "purple": "7B1FA2",
    "textMuted": "5F6368",
    "primaryOnDark": "8AB4F8",
    "successOnDark": "66BB6A",
    "warningOnDark": "FFB74D",
    "dangerOnDark": "EF5350",
    "infoOnDark": "64B5F6",
}


def luminance(hex_color: str) -> float:
    values = [int(hex_color[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    linear = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in values]
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]


def contrast(a: str, b: str) -> float:
    la, lb = luminance(a), luminance(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def dart_files() -> list[Path]:
    files: list[Path] = []
    for root in UI_ROOTS:
        files.extend(root.rglob("*.dart"))
    return sorted(files)


def main() -> int:
    errors: list[str] = []

    main_dart = (ROOT / "lib/main.dart").read_text(encoding="utf-8")
    if "themeMode: ThemeMode.light" not in main_dart:
        errors.append("Le thème clair n'est pas le thème global explicite.")

    reports = (ROOT / "lib/features/rapports/rapports_screen.dart").read_text(encoding="utf-8")
    if "data: AppTheme.dark" not in reports or "SystemUiOverlayStyle.light" not in reports:
        errors.append("L'écran Rapports sombre n'est pas correctement isolé.")

    raw_material = re.compile(r"(?<!App)Colors\.(?:grey|red|green|blue|orange|yellow|amber|purple)(?:\.|\b)")
    white_text = re.compile(r"TextStyle\([^\n]*color:\s*Colors\.white(?:\d+)?")

    for path in dart_files():
        text = path.read_text(encoding="utf-8")
        for match in raw_material.finditer(text):
            line = text.count("\n", 0, match.start()) + 1
            errors.append(f"{path.relative_to(ROOT)}:{line}: couleur Material brute {match.group(0)}")
        if path not in WHITE_TEXT_ALLOWED:
            for match in white_text.finditer(text):
                line = text.count("\n", 0, match.start()) + 1
                errors.append(f"{path.relative_to(ROOT)}:{line}: texte blanc hors surface sombre déclarée")

    for name in ("primary", "success", "warning", "danger", "info", "purple", "textMuted"):
        value = contrast(PALETTE[name], "FFFFFF")
        if value < 4.5:
            errors.append(f"Palette {name}: contraste sur blanc {value:.2f}:1")

    for name in ("primary", "success", "warning", "danger", "info", "purple"):
        value = contrast("FFFFFF", PALETTE[name])
        if value < 4.5:
            errors.append(f"Palette blanc sur {name}: contraste {value:.2f}:1")

    for name in ("primaryOnDark", "successOnDark", "warningOnDark", "dangerOnDark", "infoOnDark"):
        value = contrast(PALETTE[name], "050505")
        if value < 4.5:
            errors.append(f"Palette {name}: contraste sur noir {value:.2f}:1")

    if errors:
        print("AUDIT FRONT: ECHEC")
        for error in errors:
            print(f"- {error}")
        return 1

    print("AUDIT FRONT: OK")
    print(f"- {len(dart_files())} fichiers UI inspectés")
    print("- Thème global clair et écran Rapports sombre isolé")
    print("- Palette principale conforme au seuil WCAG AA 4.5:1")
    print("- Aucune couleur Material brute à risque détectée")
    return 0


if __name__ == "__main__":
    sys.exit(main())
