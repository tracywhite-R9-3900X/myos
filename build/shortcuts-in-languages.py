#!/usr/bin/env python3
"""Writes the shortcuts that show in the list (Super+F1) once per language: shortcuts-in-languages.py WORDS.TXT FOLDER"""
import re
import sys

with open(sys.argv[1], encoding="utf-8") as file:
    blocks = [block.strip("\n").split("\n") for block in file.read().split("\n\n")]
known = {block[0]: block[1:] for block in blocks if len(block) == 5}
with open(f"{sys.argv[2]}/defaults.kdl", encoding="utf-8") as file:
    lines = [line for line in file.read().split("\n") if "hotkey-overlay-title=" in line and not line.lstrip().startswith("//")]
for i, language in enumerate(("pt", "es", "fr", "de")):
    here = [re.sub(r'hotkey-overlay-title="([^"]*)"', lambda m: f'hotkey-overlay-title="{known[m[1]][i]}"', line) for line in lines]
    with open(f"{sys.argv[2]}/shortcuts-{language}.kdl", "w", encoding="utf-8") as file:
        file.write("// Made from defaults.kdl and words.txt when the system is built.\nbinds {\n" + "\n".join(here) + "\n}\n")
