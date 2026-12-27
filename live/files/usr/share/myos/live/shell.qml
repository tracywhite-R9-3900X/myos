// The first window when started from the ISO. It shows Start.qml.
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    Process {
        running: true
        command: ["sh", "-c", ". /etc/os-release; echo \"$NAME\""]
        stdout: StdioCollector { onStreamFinished: start.osName = text.trim() }
    }
    Process {
        id: list
        running: true
        command: ["/usr/libexec/myos/live-keyboard", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const answer = JSON.parse(text)
                    start.keyboard = answer.now; start.two = answer.two; start.keyboards = answer.all
                } catch (e) { console.warn("Unknown which keyboards there are:", e) }
            }
        }
    }
    Process {
        running: true
        command: ["/usr/libexec/myos/live-graphics", "info"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const pc = JSON.parse(text)
                    if (pc.card === "") return
                    start.graphics = pc.works ? pc.card + ": NVIDIA's own driver is running, and gets installed too."
                        : pc.version !== "latest" ? pc.card + ": the basic driver is running for now. NVIDIA's own driver gets installed."
                        : pc.card + ": uses the open driver. Good for everyday things, too slow for newer games."
                } catch (e) { console.warn("Unknown which graphics card this is:", e) }
            }
        }
    }
    Process {
        id: change
        onExited: code => { start.problem = code === 0 ? "" : "That keyboard did not work. Nothing was changed."; list.running = true }
    }
    Process {
        id: install
        command: ["/usr/libexec/myos/live-install"]
        onExited: code => { if (code === 0) Qt.quit(); else start.problem = "The installer is already open, or it did not start." }
    }
    Process {
        id: restart
        command: ["systemctl", "reboot"]
        onExited: code => { if (code !== 0) start.problem = "That did not work. Hold the power button of the PC until it is off, then switch it on again." }
    }
    FloatingWindow {
        title: start.installed ? "Installed" : "Welcome"
        implicitWidth: 960; implicitHeight: 640
        minimumSize: Qt.size(800, 560)
        color: "#0f0e1c"
        onClosed: Qt.quit()
        Start {
            id: start
            anchors.fill: parent
            opening: install.running
            // The same window, after the installer: see live-install.
            installed: Quickshell.env("MYOS_INSTALLED") === "1"
            onRestart: restart.running = true
            onInstall: { problem = ""; if (!install.running) install.running = true }
            onLook: Qt.quit()
            onPickKeyboard: code => { if (!change.running) { change.command = ["/usr/libexec/myos/live-keyboard", "set", code]; change.running = true } }
        }
    }
}
