#!/usr/bin/env python3
"""Fills a folder like the one of a person on Windows. Usage: pretend-person.py FOLDER"""
import json
import os
import sqlite3
import sys

HOME = sys.argv[1]


def put(name, data=b"x"):
    path = os.path.join(HOME, name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as file:
        file.write(data)
    os.utime(path, (1600000000, 1600000000))


put("Documents/letter to the bank.txt", b"Dear bank,\n")
put("Documents/desktop.ini")
put("Documents/Férias/programa ção.txt", "Olá\n".encode())
put("Documents/already here.txt", b"the one from Windows\n")
put("Pictures/2020/beach.jpg", os.urandom(3_000_000))
put("Music/song.mp3", os.urandom(200_000))
put("Desktop/to do.txt", b"milk\n")
put("AppData/Local/Temp/rubbish.tmp", os.urandom(500_000))
os.symlink("/etc/passwd", os.path.join(HOME, "Documents", "My Videos"))
put("AppData/Local/Google/Chrome/User Data/Default/Bookmarks", json.dumps({"roots": {
    "bookmark_bar": {"children": [{"type": "url", "name": "News & more", "url": "https://news.example/?a=1&b=2"},
                                  {"type": "folder", "name": "Work", "children": [{"type": "url", "name": "Mail", "url": "https://mail.example/"}]}]},
    "other": {"children": [{"type": "url", "name": "Recipes", "url": "https://recipes.example/"}]}, "synced": {"children": []}}}).encode())
PLACES = "AppData/Roaming/Mozilla/Firefox/Profiles/abc.default-release/places.sqlite"
put(PLACES, b"")
data = sqlite3.connect("/tmp/pretend-places.sqlite")
data.executescript("""CREATE TABLE moz_places (id INTEGER PRIMARY KEY, url TEXT);
CREATE TABLE moz_bookmarks (id INTEGER PRIMARY KEY, type INTEGER, fk INTEGER, parent INTEGER, position INTEGER, title TEXT, guid TEXT);
INSERT INTO moz_places VALUES (1, 'https://games.example/'), (2, 'https://support.mozilla.org/products/firefox');
INSERT INTO moz_bookmarks VALUES (1, 2, NULL, 0, 0, '', 'root________'), (2, 2, NULL, 1, 0, 'menu', 'menu________'),
    (3, 2, NULL, 1, 1, 'toolbar', 'toolbar_____'), (4, 1, 1, 3, 0, 'Games', 'a'), (5, 1, 2, 2, 0, 'Help', 'b');""")
data.commit()
data.close()
with open("/tmp/pretend-places.sqlite", "rb") as file:
    put(PLACES, file.read())
os.unlink("/tmp/pretend-places.sqlite")
