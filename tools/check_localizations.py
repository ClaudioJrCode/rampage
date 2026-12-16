#!/usr/bin/env python3
"""Confere se cada idioma em Resources/*.lproj traduz todas as frases L("…") do código,
sem frases sobrando e com os mesmos %@. Roda sozinho no build.sh."""
import glob
import re
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
keys = []
for source in sorted(root.glob("Sources/MenuBarStats/*.swift")):
    for match in re.finditer(r'\bL\("((?:[^"\\]|\\.)*)"', source.read_text(encoding="utf-8")):
        if match.group(1) not in keys:
            keys.append(match.group(1))

entry = re.compile(r'^"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)";\s*$')
failed = False
for strings in sorted(root.glob("Resources/*.lproj/Localizable.strings")):
    table = {}
    for line in strings.read_text(encoding="utf-8").splitlines():
        found = entry.match(line)
        if found:
            table[found.group(1)] = found.group(2)
    lang = strings.parent.name
    for key in keys:
        if key not in table:
            print(f"{lang}: falta traduzir: {key}")
            failed = True
        elif table[key].count("%@") != key.count("%@"):
            print(f"{lang}: quantidade de %@ diferente em: {key}")
            failed = True
    for key in table:
        if key not in keys:
            print(f"{lang}: frase que não existe mais no código: {key}")
            failed = True

if failed:
    sys.exit(1)
print(f"Traduções OK: {len(keys)} frases")
