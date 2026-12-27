#!/usr/bin/env python3
"""Our entries in the right-click menu of the file manager, in every language: file-menu.py WORDS.TXT UCA.XML"""
import sys
from xml.sax.saxutils import escape

ENTRIES = (
    # icon, what it is called, what it says below, command, for which files
    ("org.myos.terminal", "Open a terminal here", "For typing commands in this folder", "foot --working-directory=%f", ("directories",)),
    ("org.myos.check", "Check for malware", "Compares it with a list of known malware, on this PC", "/usr/libexec/myos/welcome check %F",
     ("directories", "other-files", "text-files")),
    ("org.myos.look", "Set as wallpaper", "Shows this picture behind your windows", "/usr/libexec/myos/wallpaper %f", ("image-files",)),
)
with open(sys.argv[1], encoding="utf-8") as file:
    blocks = [block.strip("\n").split("\n") for block in file.read().split("\n\n")]
known = {block[0]: block[1:] for block in blocks if len(block) == 5}


def in_languages(tag, text):
    lines = [f"<{tag}>{escape(text)}</{tag}>"]
    lines += [f'<{tag} xml:lang="{language}">{escape(other)}</{tag}>' for language, other in zip(("pt", "es", "fr", "de"), known[text])]
    return "\n    ".join(lines)


with open(sys.argv[2], "w", encoding="utf-8") as file:
    file.write('<?xml version="1.0" encoding="UTF-8"?>\n<actions>\n')
    for number, (icon, name, text, command, kinds) in enumerate(ENTRIES, 1):
        file.write(f"""  <action>
    <icon>{icon}</icon>
    <patterns>*</patterns>
    {in_languages("name", name)}
    <unique-id>1700000000000000-{number}</unique-id>
    <command>{command}</command>
    {in_languages("description", text)}
    <startup-notify/>
    {"".join(f"<{kind}/>" for kind in kinds)}
  </action>
""")
    file.write("</actions>\n")
