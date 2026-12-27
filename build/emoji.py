#!/usr/bin/env python3
"""Makes the lists for the emoji window (share/myos/welcome/Emoji.qml), one per language, from Unicode's own files.
Usage: emoji.py EMOJI-TEST.TXT CLDR-FOLDER SIGNS OUTPUT-FOLDER
SIGNS is what the emoji font on the PC can draw, from fc-query. Newer emoji than that would be empty boxes.
Each list: [group, [[emoji, name, other words for it, the same in five skin tones or nothing], ...]], in Unicode's order."""
import json
import pathlib
import re
import sys
import xml.etree.ElementTree as xml

order, cldr, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), pathlib.Path(sys.argv[4])
drawn = {c for part in sys.argv[3].split() for a, _, b in [part.partition("-")] for c in range(int(a, 16), int(b or a, 16) + 1)}
TONES = [chr(c) for c in range(0x1F3FB, 0x1F400)]
# What people look at first in a group stands for it on its button.
GROUPS = {"Smileys & Emotion": "😀", "People & Body": "👋", "Animals & Nature": "🐻", "Food & Drink": "🍕", "Travel & Places": "🚗",
          "Activities": "⚽", "Objects": "💡", "Symbols": "❤️", "Flags": "🏁"}


LINE = re.compile(r"([0-9A-F ]+?)\s*; fully-qualified\s+# \S+ E(\d+\.\d+) (.*)$")
text = order.read_text(encoding="utf-8")
# Newer ones that are put together from older parts cannot be seen in the font. They come with new parts, so leave out both.
missing = [float(m[2]) for m in map(LINE.match, text.split("\n")) if m and " " not in m[1] and int(m[1], 16) not in drawn]
newest = min(missing, default=99)


def bare(text):
    return text.replace("\ufe0f", "")


groups, toned, group = [], {}, None
for line in text.split("\n"):
    if line.startswith("# group: "):
        group = line[9:].strip()
        if group in GROUPS:
            groups.append((GROUPS[group], []))
        continue
    found = LINE.match(line)
    if not found or float(found[2]) >= newest:
        continue
    emoji = "".join(chr(int(c, 16)) for c in found[1].split())
    tones = {c for c in emoji if c in TONES}
    if not tones:
        groups[-1][1].append((emoji, found[3]))
    elif len(tones) == 1:  # two people with two tones: too many to choose from
        toned.setdefault(bare("".join(c for c in emoji if c not in TONES)), {})[tones.pop()] = emoji
assert [g[0] for g in groups] == list(GROUPS.values()), "Unicode changed the groups"


def names(language):
    """What is written there goes before what the language it comes from says. "↑↑↑" means: the same as there."""
    known, words = {}, {}
    for folder in ("annotations", "annotationsDerived"):
        file = cldr / folder / f"{language}.xml"
        if not file.exists():
            continue
        for one in xml.parse(file).getroot().iter("annotation"):
            if one.text and "↑" not in one.text:
                (known if one.get("type") == "tts" else words)[bare(one.get("cp"))] = one.text
    return known, words


out.mkdir(parents=True, exist_ok=True)
english = names("en")
for language, sources in {"en": ["en"], "pt": ["pt_PT", "pt"], "es": ["es"], "fr": ["fr"], "de": ["de"]}.items():
    lists = [names(source) for source in sources]
    result, unnamed = [], 0
    for sign, entries in groups:
        here = []
        for emoji, unicode_name in entries:
            key = bare(emoji)
            name = next((known[key] for known, _ in lists if key in known), None)
            unnamed += name is None
            name = name or english[0].get(key, unicode_name)
            words = {word.strip() for _, words in lists[:1] + (lists[1:] if len(lists) > 1 else []) for word in words.get(key, "").split("|")}
            if language != "en":  # many people know the English word
                words |= {english[0].get(key, unicode_name)}
            words -= {"", name}
            tones = toned.get(key, {})
            here.append([emoji, name, " ".join(sorted(words)), [tones[t] for t in TONES] if len(tones) == 5 else []])
        result.append([sign, here])
    assert unnamed < 60, f"{language}: {unnamed} emoji have no name"
    count = sum(len(here) for _, here in result)
    assert count > 1500, count
    (out / f"{language}.json").write_text(json.dumps(result, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"{language}: {count} emoji, {unnamed} without a name of their own" + (f", version {newest} and later left out" if missing else ""))
