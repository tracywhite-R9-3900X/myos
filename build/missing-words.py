#!/usr/bin/python3
# The makers of the desktop translate it, but not every text has made it into every language yet. A window that asks for the
# password then says "Authentication failed - try again" in the middle of Portuguese. missing-words.json has what people see here.
# As soon as theirs has a text, theirs is used, so nothing of ours can become an outdated copy.
# missing-words.py DESKTOP
import json
import pathlib
import sys

folder = pathlib.Path(sys.argv[1]) / "translations/poexports"
ours = json.loads((pathlib.Path(__file__).parent / "missing-words.json").read_text(encoding="utf-8"))
# Every text of the desktop. One that is not in here any more was changed or removed by its makers.
known = {entry["term"] for entry in json.loads((folder.parent / "en.json").read_text(encoding="utf-8"))}
for language, texts in ours.items():
    file = folder / f"{language}.json"
    theirs = json.loads(file.read_text(encoding="utf-8"))
    there = {text for some in theirs.values() for text, translated in some.items() if translated}
    added = [text for text in texts if text in known and text not in there]
    for text in added:
        if any(text.count(sign) != texts[text].count(sign) for sign in ("%1", "%2")):
            sys.exit(f"{language}: {text}: a %1 is missing")
        theirs.setdefault(text, {})[text] = texts[text]
    file.write_text(json.dumps(theirs, ensure_ascii=False), encoding="utf-8")
    old = [text for text in texts if text not in known or text in there]
    print(f"{language}: {len(added)} texts added" + (f". Not needed any more: {old}" if old else ""))
