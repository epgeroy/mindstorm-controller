pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic

Rectangle {
    id: lane
    required property int index
    required property color accent
    required property var snapshot
    required property var input
    required property bool preview
    required property bool online
    required property bool pending
    signal pair()
    signal map()
    signal send(var command)

    readonly property var route: snapshot.routes[index]
    readonly property var session: snapshot.sessions[index]
    readonly property var joy: snapshot.devices.find(d => d.mac === route.joy)
    readonly property var ev3: snapshot.devices.find(d => d.mac === route.ev3)
    readonly property bool assignedRight: joy ? joy.kind === "right" : index === 1
    readonly property bool rightHand: input.side ? input.side === "right" : assignedRight
    readonly property string trigger: rightHand ? "ZR" : "ZL"
    readonly property bool drive: route.mode === "drive"
    readonly property var ports: drive ? [route.leftPort, route.rightPort] : [route.xPort, route.yPort]
    readonly property bool mapped: route.buttonPort !== "off" || ports.some(p => p !== "off")
    readonly property bool connected: ["locked", "ready", "active"].includes(session.state)
    readonly property bool running: connected || session.state === "connecting" || pending
    readonly property bool canStart: snapshot.bluetooth && !!joy?.paired && !!joy?.connected && !!ev3?.paired
    readonly property bool lit: preview || connected
    readonly property int inset: width < 445 ? 14 : 21
    readonly property bool compact: height < 470
    readonly property string status: preview ? "Simulated" : pending ? "Connecting"
        : ({idle:"Idle", ready:"Ready", active:"Live", connecting:"Connecting", locked:"Locked", error:"Error"})[session.state]
    readonly property color light: preview ? accent : session.state === "error" ? "#ff877a"
        : running && !["active", "ready"].includes(session.state) ? "#ffcc81"
        : connected ? "#b6f786" : "#a2adba"
    readonly property string help: {
        if (preview || connected) {
            if (!preview && session.state === "locked") return "Center stick and release buttons"
            if (input.button || input.a || input.b) {
                if (route.buttonPort === "off") return "Choose a clamp port in Map controls"
                if ((input.button || input.a) && input.b) return "Clamp stopped · Release both buttons"
                if (!input.held) return "Hold " + trigger + " to run the clamp"
                return (input.b ? "Opening" : "Closing") + " clamp · Port " + route.buttonPort
            }
            if (route.buttonPort !== "off" && (!preview || input.held))
                return rightHand ? "ZR + A closes · ZR + B opens" : "ZL + L runs the clamp"
            if (input.held) return trigger + " held · Release to brake"
            if (preview) return "Trigger released · Brake"
            return "Hold " + trigger + " to drive"
        }
        if (running) return "Opening EV3 connection…"
        if (!online) return "Preview available offline"
        if (session.state === "error") return session.error
        if (!route.joy || !route.ev3) return "Choose a Joy-Con and EV3"
        if (!snapshot.bluetooth) return "Turn on Bluetooth"
        if (!joy?.paired || !ev3?.paired) return "Pair both devices"
        if (!joy.connected) return "Wake and connect your Joy-Con"
        if (!mapped) return "Map at least one motor"
        return "Start to connect the EV3"
    }
    color: "#1a1f28"
    border.color: "#303845"
    radius: 17

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 1
        spacing: 0
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: lane.compact ? 54 : 67
            Layout.leftMargin: lane.inset
            Layout.rightMargin: lane.inset
            spacing: lane.width < 420 ? 7 : 11
            Rectangle {
                implicitWidth: lane.width < 420 ? 25 : 30
                implicitHeight: implicitWidth
                color: lane.accent
                radius: 7
                Grid {
                    columns: 2
                    spacing: 4
                    anchors.centerIn: parent
                    Repeater {
                        model: 4
                        Rectangle {
                            width: 5; height: 5; radius: 3
                            color: "#17232b"
                        }
                    }
                }
            }
            ConsoleText {
                text: "Robot " + (lane.index + 1)
                font.pixelSize: lane.width < 420 ? 18 : 21
                font.letterSpacing: -0.5
                font.weight: Font.Bold
            }
            Rectangle {
                color: Qt.rgba(lane.light.r, lane.light.g, lane.light.b, 0.095)
                implicitWidth: badge.implicitWidth + 18
                implicitHeight: 24
                radius: 12
                Row {
                    id: badge
                    anchors.centerIn: parent
                    spacing: 6
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7; height: 7; radius: 4
                        color: lane.light
                    }
                    ConsoleText {
                        text: lane.status
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: lane.light
                    }
                }
            }
            Item { Layout.fillWidth: true }
            ConsoleButton {
                text: lane.width < 405 ? "Map" : "Map controls"
                symbol: "map"
                horizontalPadding: 11
                size: 13
                implicitHeight: 33
                enabled: lane.online && !lane.preview && !lane.running && !lane.snapshot.busy
                Accessible.name: "Map controls for robot " + (lane.index + 1)
                onClicked: lane.map()
            }
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: "#2b333e" }
        DeviceStage {
            Layout.fillWidth: true
            Layout.fillHeight: true
            route: lane.route
            ports: lane.ports
            joy: lane.joy
            ev3: lane.ev3
            rightHand: lane.rightHand
            accent: lane.accent
            input: lane.input
            connected: lane.connected
            lit: lane.lit
            canChoose: lane.online && !lane.preview && !lane.running
            onChoose: lane.pair()
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: "#2b333e" }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: lane.inset
            Layout.rightMargin: lane.inset
            Layout.topMargin: lane.compact ? 10 : 16
            Layout.bottomMargin: lane.compact ? 10 : 16
            spacing: lane.compact ? 9 : 13
            RowLayout {
                Layout.fillWidth: true
                ConsoleText {
                    text: "MOTOR OUTPUT"
                    mono: true
                    font.pixelSize: 11
                    font.letterSpacing: 1.2
                    font.weight: Font.DemiBold
                    color: "#a8b2bf"
                }
                Item { Layout.fillWidth: true }
                ConsoleText {
                    text: (lane.drive ? "Drive" : "Direct") + "   ·   " + lane.route.speed + "% limit"
                    color: "#b7c1cb"
                    font.pixelSize: 13
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: lane.width < 420 ? 11 : 18
                Repeater {
                    model: ["A", "B", "C", "D"]
                    Column {
                        id: meter
                        required property int index
                        required property string modelData
                        readonly property bool mapped: lane.ports.includes(modelData) || lane.route.buttonPort === modelData
                        readonly property int speed: lane.input.motors[index]
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        spacing: 7
                        RowLayout {
                            width: parent.width
                            Rectangle {
                                implicitWidth: 23; implicitHeight: 22; radius: 5
                                color: meter.mapped ? Qt.rgba(lane.accent.r, lane.accent.g, lane.accent.b, 0.13) : "#272e38"
                                ConsoleText {
                                    anchors.centerIn: parent
                                    text: meter.modelData
                                    mono: true
                                    font.weight: Font.Bold
                                    color: meter.mapped ? lane.accent : "#99a3af"
                                }
                            }
                            Item { Layout.fillWidth: true }
                            ConsoleText {
                                text: meter.mapped ? meter.speed + "%" : "—"
                                mono: true
                                font.pixelSize: lane.width < 430 ? 12 : 14
                                color: meter.speed ? lane.accent : meter.mapped ? "#f3f3ed" : "#99a3af"
                            }
                        }
                        Rectangle {
                            width: meter.width
                            height: 6
                            color: meter.mapped ? "#3b4452" : "#2b323d"
                            radius: 3
                            Rectangle {
                                width: parent.width * Math.abs(meter.speed) / 100
                                height: parent.height
                                radius: 3
                                color: lane.accent
                                x: meter.speed < 0 ? parent.width - width : 0
                                Behavior on width { NumberAnimation { duration: 95 } }
                            }
                        }
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: lane.inset
            Layout.rightMargin: lane.inset
            Layout.bottomMargin: lane.compact ? 12 : 18
            spacing: 10
            ConsoleText {
                Layout.fillWidth: true
                text: lane.help
                font.pixelSize: 13
                color: lane.preview ? lane.accent : lane.session.state === "error" ? "#ff877a" : "#aeb8c4"
                wrapMode: Text.Wrap
                maximumLineCount: 2
                HoverHandler { id: hover }
                ToolTip.visible: truncated && hover.hovered
                ToolTip.text: lane.help
            }
            ConsoleButton {
                text: lane.running ? "Stop" : lane.canStart || lane.preview ? "Start" : "Connect"
                symbol: lane.running ? "stop" : lane.canStart || lane.preview ? "play" : "bluetooth"
                fill: lane.running ? "#ff7966" : lane.accent
                ink: "#101319"
                rim: "transparent"
                implicitWidth: lane.width < 430 ? 111 : 133
                implicitHeight: lane.compact ? 35 : 39
                enabled: lane.running || (lane.online && !lane.preview && !lane.snapshot.busy && (!lane.canStart || lane.mapped))
                Accessible.name: text + " robot " + (lane.index + 1)
                onClicked: {
                    if (lane.running) lane.send({cmd: "stop", index: lane.index})
                    else if (lane.canStart) lane.send({cmd: "start", index: lane.index})
                    else lane.pair()
                }
            }
        }
    }
}
