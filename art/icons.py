#!/usr/bin/env python3
"""Draws our own icons, one look for all of them. Run it after a change: python3 art/icons.py

Plain shapes only (no blur, no text), so every program draws them the same.
"""
import pathlib

OUT = pathlib.Path(__file__).parent.parent / "system_files/usr/share/icons/hicolor/scalable/apps"


def line(path, width=4):
    return f'<path fill="none" stroke="#fff" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round" d="{path}"/>'


def star(x, y, r, fill="#fff"):
    k = r * 0.22
    return f'<path fill="{fill}" d="M{x} {y - r}L{x + k:.1f} {y - k:.1f}L{x + r} {y}L{x + k:.1f} {y + k:.1f}L{x} {y + r}L{x - k:.1f} {y + k:.1f}L{x - r} {y}L{x - k:.1f} {y - k:.1f}Z"/>'


MOON = "M40 15A19 19 0 1 0 50 40A16 16 0 0 1 40 15Z"
WINDOW = '<rect x="13" y="16" width="38" height="32" rx="6" fill="#fff" fill-opacity=".16" stroke="#fff" stroke-width="3.5"/><path d="M14 25H50" stroke="#fff" stroke-width="3.5"/><circle cx="20" cy="20.600" r="1.600" fill="#fff"/><circle cx="25.500" cy="20.600" r="1.600" fill="#fff"/>'
ICONS = {
    "org.myos.welcome": f'<path fill="#fff" d="{MOON}"/>' + star(46, 22, 6, "#ffe9a8") + star(52, 34, 3.5, "#ffe9a8"),
    "org.myos.bring": f'<path fill="none" stroke="#fff" stroke-width="4" stroke-linecap="round" stroke-linejoin="round" d="M12 24V46a4 4 0 0 0 4 4H48a4 4 0 0 0 4-4V24a4 4 0 0 0-4-4H42M12 24a4 4 0 0 1 4-4H22"/>{line("M32 12V37M23 29L32 38L41 29")}',
    "org.myos.fresh": f'{line("M47 24A17 17 0 1 0 49 34")}{line("M48.500 13V24.500H37")}' + star(32, 32, 8, "#ffe9a8"),
    "org.myos.games": f'<path fill="#fff" d="M22 20H42C51 20 55 30 55 39C55 47 48 48 44 42L42 39H22L20 42C16 48 9 47 9 39C9 30 13 20 22 20Z"/><path fill="none" stroke="#5a3fd0" stroke-width="3.500" stroke-linecap="round" d="M22 25V34M17.500 29.500H26.500"/><circle cx="39" cy="32" r="2.600" fill="#5a3fd0"/><circle cx="45" cy="27" r="2.600" fill="#5a3fd0"/>',
    "org.myos.easier": f'<circle cx="32" cy="15.500" r="5" fill="#fff"/>{line("M15 24C26 28 38 28 49 24M32 27V36M32 36L24 51M32 36L40 51", 4.5)}',
    "org.myos.look": WINDOW + star(41, 39, 10, "#ffe9a8") + star(26, 36, 5),
    "org.myos.repair": '<path fill="none" stroke="#fff" stroke-width="7" stroke-linecap="round" d="M41.500 14.500A9 9 0 1 0 49.500 22.500"/><path stroke="#fff" stroke-width="9" stroke-linecap="round" d="M33.500 30.500L18.500 45.500"/>',
    "org.myos.updates": f'{line("M47 30A15.500 15.500 0 0 0 19 23M17 34A15.500 15.500 0 0 0 45 41")}{line("M18 13V24H29M46 51V40H35")}',
    "org.myos.arch": '<path fill="#fff" fill-opacity=".2" stroke="#fff" stroke-width="4" stroke-linejoin="round" d="M14 24L32 15L50 24V43L32 52L14 43Z"/><path fill="none" stroke="#fff" stroke-width="4" stroke-linejoin="round" d="M14 24L32 33L50 24M32 33V52"/>' + star(41, 38, 6, "#ffe9a8"),
    "org.myos.erase": '<rect x="22" y="26" width="20" height="26" rx="5" fill="#fff" fill-opacity=".2" stroke="#fff" stroke-width="4"/><path fill="none" stroke="#fff" stroke-width="4" stroke-linejoin="round" d="M26 26V13H38V26"/>' + star(32, 39, 7, "#ffe9a8"),
    "org.myos.room": '<rect x="12" y="20" width="40" height="24" rx="6" fill="#fff" fill-opacity=".16" stroke="#fff" stroke-width="4"/><rect x="18" y="26" width="15" height="12" rx="2.500" fill="#fff"/>' + star(43, 32, 6, "#ffe9a8"),
    "org.myos.emoji": '<circle cx="32" cy="32" r="19" fill="#ffe08a"/><circle cx="25" cy="28" r="2.800" fill="#40278f"/><circle cx="39" cy="28" r="2.800" fill="#40278f"/><path fill="none" stroke="#40278f" stroke-width="3.500" stroke-linecap="round" d="M23 37.500C26 43.500 38 43.500 41 37.500"/>',
    "org.myos.terminal": f'{line("M17 22L28 32L17 42M33 43H47", 5)}',
    "org.myos.program": WINDOW + '<path fill="#fff" d="M27 30.500V43L38 36.700Z"/>',
    "org.myos.restart-to-windows": f'{line("M12 32H30M23 24L31 32L23 40")}<rect x="36" y="17" width="17" height="30" rx="4" fill="#fff"/><path stroke="#5a3fd0" stroke-width="2.500" d="M44.500 17V47M36 32H53"/>',
    "org.myos.restart-to-linux": f'{line("M10 32H27M20 24L28 32L20 40")}<rect x="33" y="18" width="21" height="28" rx="5" fill="#fff"/><path fill="none" stroke="#5a3fd0" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" d="M38.500 27L43 31.500L38.500 36M45 38H49"/>',
    "org.myos.waiting": f'{line("M32 15V36M23 28L32 37L41 28")}<path stroke="#fff" stroke-opacity=".45" stroke-width="4.5" stroke-linecap="round" d="M17 48H47"/><path stroke="#fff" stroke-width="4.5" stroke-linecap="round" d="M17 48H30"/>',
    "org.myos.check": f'<path fill="#fff" fill-opacity=".16" stroke="#fff" stroke-width="4" stroke-linejoin="round" d="M32 12L49 18V31C49 41 42 48 32 53C22 48 15 41 15 31V18Z"/>{line("M24.500 32L30 37.500L40 27", 4.5)}',
    "org.myos.about": f'<rect x="11" y="14" width="42" height="28" rx="5" fill="#fff" fill-opacity=".16" stroke="#fff" stroke-width="4"/>{line("M24 51H40M32 43V50")}<circle cx="32" cy="21.500" r="2.600" fill="#ffe9a8"/><path stroke="#ffe9a8" stroke-width="4.500" stroke-linecap="round" d="M32 28V35.500"/>',
    "org.myos.bluetooth": line("M22 23L42 41L32 51V13L42 23L22 41", 4.5),
    "org.myos.account": '<circle cx="25" cy="24" r="8" fill="#fff"/><path fill="#fff" d="M11 48C11 39 17 35 25 35C27.500 35 30 35.500 32 36.500A15 15 0 0 0 31 50H13A2 2 0 0 1 11 48Z"/><circle cx="43" cy="43" r="10" fill="none" stroke="#ffe9a8" stroke-width="3.500"/><path fill="none" stroke="#ffe9a8" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" d="M43 37.500V43L47 45.500"/>',
    "org.myos.screenshot": f'{line("M14 24V18A4 4 0 0 1 18 14H24")}{line("M40 14H46A4 4 0 0 1 50 18V24")}{line("M50 40V46A4 4 0 0 1 46 50H40")}{line("M24 50H18A4 4 0 0 1 14 46V40")}' + star(32, 32, 10, "#ffe9a8"),
    "org.myos.vpn": f'<rect x="15" y="29" width="34" height="22" rx="6" fill="#fff"/>{line("M22 28V23A10 10 0 0 1 42 23V28", 5)}<circle cx="32" cy="38" r="3.200" fill="#5a3fd0"/><path stroke="#5a3fd0" stroke-width="3" stroke-linecap="round" d="M32 39V44.500"/>',
    "org.myos.files": f'<path fill="#fff" d="M11 20a5 5 0 0 1 5-5H26L31 21H48a5 5 0 0 1 5 5V29H11Z" fill-opacity=".55"/><path fill="#fff" d="M11 28H53V44a5 5 0 0 1-5 5H16a5 5 0 0 1-5-5Z"/>',
}
BACK = '<defs><linearGradient id="b" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8f74ff"/><stop offset="1" stop-color="#40278f"/></linearGradient></defs><rect x="2" y="2" width="60" height="60" rx="16" fill="url(#b)"/>'


def save(name, inside, folder=OUT):
    folder.mkdir(parents=True, exist_ok=True)
    (folder / f"{name}.svg").write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">{inside}</svg>\n')


for name, inside in ICONS.items():
    save(name, BACK + inside)
# The windows of all Windows programs call themselves this. Without a picture, the dock shows an "S".
save("steam_app_default", BACK + ICONS["org.myos.program"])
# For the app menu button in the dock: only the moon. Dark enough for the light look as well.
save("moon", f'<path fill="#9a7dff" transform="translate(-9.600 -9.600) scale(1.300)" d="{MOON}"/>' + star(49, 15, 7, "#f5b63c") + star(57, 31, 4, "#f5b63c"),
     OUT.parents[3] / "myos/look")
