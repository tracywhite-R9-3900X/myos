#!/usr/bin/env python3
"""Makes the list of cities for "Password, time zone and keyboard": every time zone with its city and country in our five languages.

The places are from tzdata (zone.tab), the names from ICU, the library that knows how languages call things. Both are in the
image already. places.py OUTPUT
"""
import ctypes
import glob
import json
import re
import sys

LANGUAGES = {"en": "en", "pt": "pt_PT", "es": "es", "fr": "fr", "de": "de"}
FOLDER = sys.argv[2] if len(sys.argv) > 2 else "/usr/lib64"
library = max(glob.glob(FOLDER + "/libicui18n.so.*"), key=lambda path: [int(n) for n in re.findall(r"\d+", path.rsplit(".so.", 1)[1])])
number = re.search(r"\.so\.(\d+)", library).group(1)
common, dates = ctypes.CDLL(library.replace("i18n", "uc")), ctypes.CDLL(library)
country_name = getattr(common, "uloc_getDisplayCountry_" + number)
open_format = getattr(dates, "udat_open_" + number)
open_format.restype = ctypes.c_void_p
do_format = getattr(dates, "udat_format_" + number)
do_format.argtypes = [ctypes.c_void_p, ctypes.c_double, ctypes.c_void_p, ctypes.c_int32, ctypes.c_void_p, ctypes.c_void_p]
close_format = getattr(dates, "udat_close_" + number)
close_format.argtypes = [ctypes.c_void_p]


def wide(text):
    data = text.encode("utf-16-le") + b"\0\0"
    return ctypes.create_string_buffer(data, len(data))


def read(out, length):
    return out.raw[: length * 2].decode("utf-16-le")


def country(code, language):
    out, error = ctypes.create_string_buffer(400), ctypes.c_int(0)
    length = country_name(("_" + code).encode(), language.encode(), out, 200, ctypes.byref(error))
    assert error.value <= 0, (code, language, error.value)
    return read(out, length)


def city(zone, language):
    error, out = ctypes.c_int(0), ctypes.create_string_buffer(400)
    pattern = open_format(-2, -2, language.encode(), wide(zone), -1, wide("VVV"), -1, ctypes.byref(error))  # VVV: the city
    assert error.value <= 0, (zone, language, error.value)
    length = do_format(pattern, 0.0, out, 200, None, ctypes.byref(error))
    close_format(pattern)
    assert error.value <= 0, (zone, language, error.value)
    return read(out, length)


places = {}
with open("/usr/share/zoneinfo/zone.tab", encoding="utf-8") as table:
    for line in table:
        if line.startswith("#"):
            continue
        code, _, zone = line.rstrip("\n").split("\t")[:3]
        places[zone] = {ours: [city(zone, theirs), country(code, theirs)] for ours, theirs in LANGUAGES.items()}
places["UTC"] = {ours: ["UTC", ""] for ours in LANGUAGES}

# If one of the two changes its form, the build should stop and not show nonsense.
assert len(places) > 380, len(places)
assert places["Europe/Lisbon"]["pt"] == ["Lisboa", "Portugal"], places["Europe/Lisbon"]
assert places["Europe/London"]["fr"] == ["Londres", "Royaume-Uni"], places["Europe/London"]
with open(sys.argv[1], "w", encoding="utf-8") as out_file:
    json.dump(places, out_file, ensure_ascii=False, separators=(",", ":"))
print(len(places), "places")
