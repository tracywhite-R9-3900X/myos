#!/usr/bin/env python3
"""Adds our translations to entries of the app menu: entries-in-languages.py WORDS.TXT ENTRY..."""
import re
import sys

LANGUAGES = ("pt", "es", "fr", "de")
with open(sys.argv[1], encoding="utf-8") as file:
    blocks = [block.strip("\n").split("\n") for block in file.read().split("\n\n")]
known = {block[0]: block[1:] for block in blocks if len(block) == 5}

for path in sys.argv[2:]:
    with open(path, encoding="utf-8") as file:
        lines = file.read().rstrip("\n").split("\n")
    end = next((i for i, line in enumerate(lines) if i and line.startswith("[")), len(lines))
    head, rest = [], lines[end:]
    texts = {}
    for line in lines[:end]:
        key, _, value = line.partition("=")
        if key in ("Name", "Comment", "Keywords"):
            texts[key] = value
    for line in lines[:end]:
        found = re.match(r"(Name|Comment|Keywords)\[(\w+)", line)
        # What others wrote stays, unless we have something for that language. "pt_BR" would win over our "pt".
        if found and found[2] in LANGUAGES and (texts.get(found[1], "") in known or found[1] == "Keywords"):
            continue
        head.append(line)
        key, _, value = line.partition("=")
        if key in texts and "[" not in key:
            for language, text in zip(LANGUAGES, known.get(value, ())):
                head.append(f"{key}[{language}]={text}{value if key == 'Keywords' else ''}")
    while head and not head[-1]:
        head.pop()
    with open(path, "w", encoding="utf-8") as file:
        file.write("\n".join(head + ([""] if rest else []) + rest) + "\n")
