// Takes the place of the page "Software updates" in the desktop's own Settings. That one starts another kind of update, which
// wants a password and knows nothing about undoing one. This one leads to our window. See desktop-changes.py.
import QtQuick
import Quickshell
import qs.Common
import qs.Modules.Settings.Widgets

Item {
    property var parentModal: null

    SettingsPage {
        SettingsDeferred {
            SettingsCard {
                iconName: "system_update_alt"
                title: I18n.tr("Software updates", "settings page, modal and bar widget title, DMS and system package updates")

                SettingsNavRow {
                    iconName: "autorenew"
                    title: I18n.trFor("myosLook", "Updates")
                    hint: I18n.trFor("myosLook", "Come by themselves and are used at the next restart. A bad one is undone.")
                    onClicked: Quickshell.execDetached(["/usr/libexec/myos/welcome", "updates"])
                }
            }
        }
    }
}
