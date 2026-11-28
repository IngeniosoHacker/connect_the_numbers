#!/usr/bin/env python3
"""
Genera localization/GameStrings.csv a partir de:
  - src/shared/Strings.lua   (inglés, idioma fuente)
  - localization/<idioma>.lua (traducciones hechas a mano, p. ej. es.lua)

Rojo convierte el CSV en una LocalizationTable (LocalizationService.GameStrings).
El mismo CSV se puede subir al Creator Dashboard (Localization → tabla de la
experiencia) para que la traducción automática rellene otros idiomas.

Uso:  python3 localization/build.py
"""
import csv
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "src" / "shared" / "Strings.lua"
LANG_DIR = ROOT / "localization"
OUT = LANG_DIR / "GameStrings.csv"

ENTRY = re.compile(r'^\s*([A-Z][A-Z0-9_]*)\s*=\s*"((?:[^"\\]|\\.)*)"\s*,?\s*(--.*)?$')
PARAM = re.compile(r"\{(\w+)\}")


def unescape(s: str) -> str:
    return s.replace('\\"', '"').replace("\\\\", "\\")


def parse(path: Path) -> dict:
    out = {}
    started = False  # solo se leen las entradas que van después de "return {"
    for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not started:
            started = line.strip().startswith("return {")
            continue
        m = ENTRY.match(line)
        if not m:
            if re.match(r'^\s*[A-Z][A-Z0-9_]*\s*=', line):
                sys.exit(f"{path.name}:{n}: línea con formato no válido: {line.strip()}")
            continue
        key, text = m.group(1), unescape(m.group(2))
        if key in out:
            sys.exit(f"{path.name}:{n}: clave repetida {key}")
        out[key] = text
    return out


def main():
    en = parse(SOURCE)
    langs = {}
    for f in sorted(LANG_DIR.glob("*.lua")):
        langs[f.stem] = parse(f)

    problems = []
    for code, table in langs.items():
        for key in en:
            if key not in table:
                problems.append(f"[{code}] falta la traducción de {key}")
            elif set(PARAM.findall(en[key])) != set(PARAM.findall(table[key])):
                problems.append(f"[{code}] {key}: los parámetros no coinciden con el inglés")
        for key in table:
            if key not in en:
                problems.append(f"[{code}] {key} no existe en Strings.lua")
    if problems:
        print("\n".join(problems))
        sys.exit(1)

    codes = list(langs)
    with OUT.open("w", encoding="utf-8", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["Key", "Source", "Context", "Example", "en", *codes])
        for key, text in en.items():
            w.writerow([key, text, "", "", text, *(langs[c][key] for c in codes)])
    print(f"OK: {len(en)} textos · idiomas: en, {', '.join(codes)} → {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
