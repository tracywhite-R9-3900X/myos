#!/usr/bin/python3
# Small changes to the desktop's own files, made while the image is built. The desktop is good, but it is made for people who
# set up their system themselves. Some of its pages would break ours, or talk about things that are not here.
# If a change does not fit a newer version, that one is left out and the build says so: an old page is better than no update.
# desktop-changes.py FOLDER OUR_UPDATES_PAGE
import json
import pathlib
import sys

shell, our_page = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
problems = 0


def warn(what):
    global problems
    problems += 1
    print(f"::warning::This change to the desktop no longer fits, see build/desktop-changes.py: {what}")


def change(why, file, old, new):
    path = shell / file
    text = path.read_text(encoding="utf-8") if path.is_file() else ""
    if text.count(old) != 1:
        return warn(why)
    path.write_text(text.replace(old, new), encoding="utf-8")


# The app menu writes "Plugin" next to some lines, which says nothing to people. Labels that say something stay.
change("the word Plugin", "Modals/DLauncherV2/Components/LauncherRow.qml",
       'root.item.type !== "dmenu" && !Live',
       'root.item.type !== "dmenu" && (root.item.type !== "plugin" || (root.item.badgeLabel ?? "") !== "") && !Live')

# Pages of Settings that are not for this system. The number is the one in the list for searching.
HIDDEN = {
    "compositor_includes": 74,  # its buttons take our own settings out
    "greeter": 31, "greeter_auth": 62,  # would set up our login screen a second time, in another way
    "sounds": 15,  # needs a part that is not here
    "network_firewall": 92,  # a red warning about a program that is not here. Why there is none: skill os-security
    "multiplexers": 32,  # for a kind of terminal program that is not here
    "updater_changelog": 66,  # the news about the desktop alone. Ours are in the window "Updates"
}
change("hidden pages of Settings", "Common/SettingsTabs.qml",
       "    function isVisible(entry) {\n        if (!entry)\n",
       f"    function isVisible(entry) {{\n        if (!entry || {json.dumps(list(HIDDEN))}.includes(entry.id))\n")
index = shell / "translations/settings_search_index.json"
lines = json.loads(index.read_text(encoding="utf-8")) if index.is_file() else []
kept = [line for line in lines if line.get("tabIndex") not in HIDDEN.values() and (line.get("tabIndex") != 20 or line.get("label") == "Software updates")]
if len(lines) - len(kept) < 40 or not any(line.get("tabIndex") == 20 for line in kept):
    warn("hidden pages in the search of Settings")
else:
    index.write_text(json.dumps(kept, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

# One place for updates: ours.
page = shell / "Modules/Settings/SoftwareUpdatesTab.qml"
if page.is_file():
    page.write_text(our_page.read_text(encoding="utf-8"), encoding="utf-8")
else:
    warn("the page for updates")

# The bar shows which keyboard is on, for people who have two of them. Everyone else does not see it.
change("the keyboard in the bar", "Modules/SurfaceWidgets/SurfaceWidgetFactory.qml",
       '            "sysmon": DgopService.dgopAvailable\n',
       '            "sysmon": DgopService.dgopAvailable,\n            "keyboard_layout_name": KeyboardLayoutService.layoutCount > 1\n')

# Our helpers that say "no app here opens this yet" are not an app that someone chose.
change("default apps", "Modules/Settings/DefaultAppsTab.qml",
       "            if (!desktopFileId) {", '            if (!desktopFileId || desktopFileId.startsWith("myos-no-")) {')

print(f"Changes to the desktop: {problems} did not fit.")
