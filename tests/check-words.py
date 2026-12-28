#!/usr/bin/env python3
"""Every text of ours must be in words.txt in all five languages, with the same things filled in. Run by "Check the scripts"."""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).parent.parent / "system_files"
problems = []
known = {}
blocks = [b.strip("\n").split("\n") for b in (ROOT / "usr/share/myos/words.txt").read_text(encoding="utf-8").split("\n\n")]
for block in blocks[1:]:
    english = block[0]
    if len(block) != 5 or not all(line.strip() == line and line for line in block):
        problems.append(f"needs exactly 5 lines without spaces around them: {english}")
        continue
    if english in known:
        problems.append(f"is there twice: {english}")
    known[english] = block[1:]
    for language, text in zip(("pt", "es", "fr", "de"), block[1:]):
        if sorted(re.findall(r"%\d", text)) != sorted(re.findall(r"%\d", english)):
            problems.append(f"{language} fills in other things than English: {english}")

used = {"Documents", "Pictures", "Music", "Videos", "Desktop", "Downloads", "Bookmarks"}  # names of folders, from bring-files.py
quoted = r'"((?:[^"\\]|\\.)*)"'
for file in [*ROOT.rglob("*"), *(ROOT.parent / "build").glob("*.qml")]:
    if file.is_symlink() or not file.is_file() or file.suffix in (".jpg", ".svg", ".txt"):
        continue
    text = file.read_text(encoding="utf-8", errors="replace")
    found = []
    if file.suffix == ".qml":
        found = re.findall(r"L\.t\(" + quoted, text) + re.findall(r'I18n\.trFor\("myosLook", ' + quoted, text)
    elif file.suffix == ".desktop":
        found = re.findall(r"^(?:Name|Comment|Keywords)=(.*)$", text, re.M)
    elif file.name == "defaults.kdl":
        found = re.findall(r'hotkey-overlay-title="([^"]*)"', text)
        # The rule for the example window finds it by its title.
        if not all(title in text for title in known.get("Example window", ())):
            problems.append("defaults.kdl does not know the example window by its title in every language")
    elif file.suffix == ".py":
        found = re.findall(r"\b(?:words|Stop)\(" + quoted, text) + re.findall(r'^\s+"(?:done|full|gone)": \("([^"]*)"', text, re.M) + re.findall(r'^\s+"(?:full|gone)": \("[^"]*", "([^"]*)"\)', text, re.M)
    elif text.startswith("#!/usr/bin/bash"):
        if file.name == "myos":  # the command for people who use the terminal is in English
            continue
        for line in text.split("\n"):
            if re.search(r"\b(words|tell|fail|ask) ", line) and not line.lstrip().startswith("#"):
                found += [s for s in re.findall(r'"([A-Z%](?:[^"\\$]|\\.)*)"', line) if not s.startswith("Keywords=")]
                found += re.findall(r'words "([a-z](?:[^"\\$]|\\.)*)"', line)
        found += re.findall(r'(?:title|text|button)="([A-Z%](?:[^"\\$]|\\.)*)"', text)
        found += [words for words in re.findall(r'"(?:\S+\.\S+) [A-Z]\w+ ((?:[\w ]+;)+)"', text)]
    for one in found:
        one = re.sub(r"\\(.)", r"\1", one)
        used.add(one)
        if one not in known and one not in ("Steam", "Usage: myos-run-exe program.exe"):
            problems.append(f"has no translation ({file.name}): {one}")
# What an update brings. The first 22 were written before there was anyone to tell.
for number, line in re.findall(r"^(\d+) (.*)$", (ROOT / "usr/share/myos/whats-new").read_text(encoding="utf-8"), re.M):
    if int(number) > 22:
        used.add(line)
        if line not in known:
            problems.append(f"has no translation (whats-new): {line}")
build = (ROOT.parent / "build/80-our-files.sh").read_text(encoding="utf-8")
used |= {a or b for a, b in re.findall(r'^entry \S+ (?:"([^"]+)"|(\S+))', build, re.M)}
for script in ("file-menu.py", "desktop-changes.py"):
    used |= {text for text in known if f'"{text}"' in (ROOT.parent / "build" / script).read_text(encoding="utf-8")}
for text in sorted(set(known) - used):
    problems.append(f"is not used anywhere: {text}")

# The pages on the stick have a list of their own, because the ISO is made from an older version of the system.
live = ROOT.parent / "live/files/usr/share/myos/live"
blocks = [b.strip("\n").split("\n") for b in (live / "words.txt").read_text(encoding="utf-8").split("\n\n")][1:]
stick = {block[0]: block[1:] for block in blocks}
for block in blocks:
    if len(block) != 5 or not all(line.strip() == line and line for line in block):
        problems.append(f"stick: needs exactly 5 lines without spaces around them: {block[0]}")
    elif any(sorted(re.findall(r"%\d", line)) != sorted(re.findall(r"%\d", block[0])) for line in block):
        problems.append(f"stick: fills in other things than English: {block[0]}")
text = "\n".join(file.read_text(encoding="utf-8") for file in live.glob("*.qml"))
text = "\n".join(line for line in text.split("\n") if not line.lstrip().startswith("//"))
# Every whole sentence in those files, and what stands in t(...).
shown = {re.sub(r"\\(.)", r"\1", one) for one in re.findall(r'"((?:[A-Z%](?:[^"\\]|\\.)* (?:[^"\\]|\\.)*[.:?!]))"', text) + re.findall(r"\bt\(" + quoted, text)}
shown -= {one for one in shown if one.startswith(("No texts", "Did not understand", "Unknown "))}  # only for the log
problems += [f"stick: has no translation: {one}" for one in sorted(shown - set(stick))]
problems += [f"stick: is not used anywhere: {one}" for one in sorted(set(stick) - shown) if f'"{one}"' not in text.replace('\\"', '"')]
print("\n".join(problems) or f"{len(known)} texts in 5 languages, and {len(stick)} for the stick.")
sys.exit(bool(problems))
