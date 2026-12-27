            // Takes the place of the card "Layouts" on the page "Keyboard" of Settings. See desktop-changes.py.
            SettingsCard {
                width: parent.width
                tags: ["keyboard", "layout", "language", "input", "xkb"]
                title: I18n.tr("Layouts")
                settingKey: "keyboardLayoutsSettings"
                iconName: "keyboard"

                SettingsNavRow {
                    iconName: "language"
                    title: I18n.trFor("myosLook", "Keyboard")
                    hint: I18n.trFor("myosLook", "Pick yours from a list and try it.")
                    onClicked: Quickshell.execDetached(["/usr/libexec/myos/welcome", "account", "keyboard"])
                }
            }
