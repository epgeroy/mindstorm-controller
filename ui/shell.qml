pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io

ShellRoot {
    id: app
    readonly property color cyan: "#53ddd4"
    readonly property color coral: "#ff7966"
    readonly property var neutral: ({ x: 0, y: 0, held: false, button: false, motors: [0, 0, 0, 0] })
    readonly property var defaults: ({
        joy: "", ev3: "", mode: "drive", leftPort: "B", rightPort: "C",
        xPort: "A", yPort: "B", buttonPort: "off", speed: 35
    })
    readonly property var idle: ({state: "idle", error: ""})
    readonly property var offline: ({
        bluetooth: false, scanning: false, prompt: null, busy: "", devices: [],
        routes: [defaults, defaults], sessions: [idle, idle]
    })
    property var snapshot: offline
    property bool online: false
    property var inputs: [neutral, neutral]
    property int starting: -1
    readonly property bool occupied: starting >= 0 || snapshot.sessions.some(s => !["idle", "error"].includes(s.state))
    property string panel: ""
    property int selected: 0

    function openPanel(name, index) {
        if (demo.playing) demo.stop()
        selected = index
        panel = name
    }
    function notify(text, error) {
        // Keep a missing BlueZ service actionable without dumping a shell command over the UI.
        toast.message = text.startsWith("BlueZ: Command failed:") || text.startsWith("BlueZ: spawn busctl")
            ? "Bluetooth service unavailable. Dry runs still work." : text
        toast.detail = text
        toast.error = error
        expire.restart()
    }
    function receive(line) {
        try {
            const data = JSON.parse(line)
            if (data.type === "snapshot") {
                for (const i of [0, 1]) {
                    const s = data.sessions[i]
                    if (s.state === "error" && s.error && s.error !== snapshot.sessions[i].error)
                        notify("Robot " + (i + 1) + ": " + s.error, true)
                }
                inputs = data.sessions.map((s, i) => ["ready", "locked", "active"].includes(s.state)
                                           ? inputs[i] : neutral)
                snapshot = data
                online = true
                if (starting >= 0 && !["idle", "error"].includes(data.sessions[starting].state))
                    starting = -1
                if (data.prompt) openPanel("devices", selected)
            } else if (data.type === "input") {
                inputs = inputs.map((v, i) => i === data.index ? data : v)
            } else if (data.type === "notice") {
                if (data.error) starting = -1
                notify(data.text, data.error)
            }
        } catch (e) {
            notify("Could not read the controller response.", true)
        }
    }
    function send(message) {
        if (!online) return
        if (message.cmd === "start") {
            if (demo.playing || starting >= 0) return
            starting = message.index
        }
        backend.write(JSON.stringify(message) + "\n")
    }
    function stopAll() {
        if (!demo.playing) send({cmd: "stopAll"})
        demo.stop()
    }

    Process {
        id: backend
        command: ["/usr/bin/env", "node", Quickshell.shellDir + "/../backend/server.mjs"]
        workingDirectory: Quickshell.shellDir + "/.."
        stdinEnabled: true
        running: true
        stdout: SplitParser { onRead: data => app.receive(data) }
        onExited: {
            app.online = false
            app.panel = ""
            app.starting = -1
            app.inputs = [app.neutral, app.neutral]
            app.snapshot = app.offline
            app.notify("Controller offline. You can still play a dry run.", true)
        }
    }

    FloatingWindow {
        id: window
        visible: true
        title: "Mindlink — EV3 Control"
        implicitWidth: 1100
        implicitHeight: 720
        minimumSize: Qt.size(410, 460)
        color: "#101319"
        onClosed: {
            app.stopAll()
            Qt.quit()
        }
        Shortcut { sequence: "Ctrl+."; onActivated: app.stopAll() }
        Shortcut { sequence: "Escape"; enabled: !app.panel; onActivated: app.stopAll() }

        ColumnLayout {
            id: dashboard
            anchors.fill: parent
            anchors.leftMargin: inset
            anchors.rightMargin: inset
            anchors.bottomMargin: inset
            anchors.topMargin: inset
            readonly property bool small: window.width < 900 || window.height < 660
            readonly property int inset: small ? 13 : 24
            readonly property bool stacked: width < 720
            spacing: small ? 12 : 18
            enabled: !app.panel

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: dashboard.small ? 40 : 46
                spacing: dashboard.stacked ? 7 : 12
                Glyph {
                    symbol: "brand"
                    Layout.preferredWidth: dashboard.stacked ? 30 : 40
                    Layout.preferredHeight: Layout.preferredWidth
                }
                ConsoleText {
                    text: "Mindlink"
                    font.pixelSize: dashboard.stacked ? 22 : 29
                    font.weight: Font.Bold
                    font.letterSpacing: -1.1
                }
                Rectangle {
                    visible: dashboard.width >= 790
                    Layout.leftMargin: 5
                    Layout.rightMargin: 5
                    implicitWidth: 1; implicitHeight: 22; color: "#3a424f"
                }
                ConsoleText {
                    visible: dashboard.width >= 790
                    mono: true
                    text: "EV3 CONTROL"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.7
                    color: "#99a3af"
                }
                Item { Layout.fillWidth: true }
                Row {
                    visible: dashboard.width > 610
                    spacing: 8
                    Layout.rightMargin: 9
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7; height: 7; radius: 4
                        color: app.snapshot.bluetooth ? "#b6f786" : "#99a3af"
                    }
                    ConsoleText {
                        color: "#aab3bf"
                        font.pixelSize: 13
                        text: !app.online ? backend.running ? "Starting…" : "Offline"
                            : app.snapshot.scanning ? "Scanning…" : app.snapshot.bluetooth ? "Bluetooth on" : "Bluetooth off"
                    }
                }
                ConsoleButton {
                    text: !backend.running ? "Retry" : dashboard.width < 510 ? "Pair" : "Pair devices"
                    symbol: backend.running ? "bluetooth" : "replay"
                    horizontalPadding: dashboard.stacked ? 11 : 17
                    enabled: !demo.playing && (app.online || !backend.running)
                    implicitHeight: dashboard.stacked ? 36 : 41
                    onClicked: {
                        if (!backend.running) backend.running = true
                        else app.openPanel("devices", app.selected)
                    }
                }
                ConsoleButton {
                    text: dashboard.width < 510 ? "STOP" : "STOP ALL"
                    horizontalPadding: dashboard.stacked ? 11 : 17
                    implicitHeight: dashboard.stacked ? 36 : 41
                    symbol: "stop"
                    fill: app.occupied ? "#ff685e" : "#362027"
                    ink: app.occupied ? "#101319" : "#ff8179"
                    rim: app.occupied ? "transparent" : "#834047"
                    Accessible.name: "Stop all robots"
                    Accessible.description: "Ctrl+."
                    ToolTip.visible: hovered
                    ToolTip.delay: 600
                    ToolTip.text: "Stop both robots (Ctrl+.)"
                    onClicked: app.stopAll()
                }
            }

            Flickable {
                id: viewport
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: width
                contentHeight: lanes.height
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                Grid {
                    id: lanes
                    width: viewport.width
                    columns: dashboard.stacked ? 1 : 2
                    spacing: dashboard.spacing
                    Repeater {
                        model: 2
                        RobotLane {
                            width: dashboard.stacked ? lanes.width : (lanes.width - lanes.spacing) / 2
                            height: dashboard.stacked ? Math.max(420, (viewport.height - lanes.spacing) / 2)
                                                      : Math.max(376, viewport.height)
                            accent: index ? app.coral : app.cyan
                            snapshot: app.snapshot
                            preview: demo.playing
                            online: app.online
                            pending: app.starting === index
                            input: preview ? demo.sample(route, index) : app.inputs[index]
                            onPair: app.openPanel("devices", index)
                            onMap: app.openPanel("mapping", index)
                            onSend: command => app.send(command)
                        }
                    }
                }
            }
            DryRun {
                id: demo
                Layout.fillWidth: true
                Layout.preferredHeight: dashboard.small ? 70 : 88
                blocked: app.occupied
            }
        }
        Loader {
            anchors.fill: parent
            active: app.panel === "devices"
            z: 5
            sourceComponent: DevicePanel {
                snapshot: app.snapshot
                lane: app.selected
                accent: lane ? app.coral : app.cyan
                onSend: message => app.send(message)
                onDismiss: app.panel = ""
            }
        }
        Loader {
            anchors.fill: parent
            active: app.panel === "mapping"
            z: 5
            sourceComponent: MappingPanel {
                snapshot: app.snapshot
                lane: app.selected
                accent: lane ? app.coral : app.cyan
                onSend: message => app.send(message)
                onDismiss: app.panel = ""
            }
        }
        Rectangle {
            id: toast
            property string message
            property string detail
            property bool error
            z: 10
            anchors.horizontalCenter: parent.horizontalCenter
            y: window.width < 740 ? 60 : 12
            width: Math.min(window.width - 32, 510, toastText.implicitWidth + 58)
            height: toastText.implicitHeight + 24
            radius: 11
            color: error ? "#40272e" : "#223331"
            border.color: error ? "#b65354" : "#45796e"
            visible: expire.running
            ConsoleText {
                id: toastText
                x: 14; y: 12
                width: parent.width - 54
                text: toast.message
                wrapMode: Text.Wrap
                maximumLineCount: 4
                Accessible.role: Accessible.AlertMessage
                Accessible.name: toast.detail
                HoverHandler { id: toastHover }
                ToolTip.visible: toastHover.hovered && (toast.detail !== text || truncated)
                ToolTip.text: toast.detail
            }
            ConsoleButton {
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                symbol: "close"
                width: 28; height: 28
                horizontalPadding: 0
                rim: "transparent"
                fill: toast.color
                Accessible.name: "Dismiss notice"
                onClicked: expire.stop()
            }
            Timer { id: expire; interval: toast.error ? 5800 : 3200 }
        }
    }
}
