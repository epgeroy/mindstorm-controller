pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: demo
    required property bool blocked
    readonly property bool playing: clock.running
    readonly property var steps: ["Forward", "Turn", "Reverse", "Clamp", "Brake"]
    readonly property int step: Math.floor(position)
    property real position: 0
    readonly property bool finished: position >= steps.length
    readonly property bool narrow: width < 820
    radius: 16
    color: "#1a1f28"
    border.color: "#303845"
    onBlockedChanged: if (blocked && playing) stop()
    function stop() {
        clock.stop()
        position = 0
    }
    // A local, deterministic input sequence. Full-scale axes use the mapped speed limit.
    function sample(route, index, rightHand) {
        const x = step === 1 ? (index ? -1 : 1) : 0
        const y = step === 0 ? -1 : step === 2 ? 1 : 0
        const button = step === 3 && !rightHand
        const a = step === 3 && rightHand && position < 3.5
        const b = step === 3 && rightHand && position >= 3.5
        const motors = [0, 0, 0, 0]
        function setMotor(port, value) {
            if (port !== "off") motors["ABCD".indexOf(port)] = value * route.speed
        }
        if (route.mode === "drive") {
            setMotor(route.leftPort, -y + x)
            setMotor(route.rightPort, -y - x)
        } else {
            setMotor(route.xPort, x)
            setMotor(route.yPort, -y)
        }
        if (button || a || b) setMotor(route.buttonPort, b !== route.invertButton ? -1 : 1)
        return { x, y, button, a, b, held: step < 4, motors }
    }
    NumberAnimation {
        id: clock
        target: demo
        property: "position"
        from: 0
        to: demo.steps.length
        duration: 10000
    }
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: demo.width < 600 ? 12 : 21
        anchors.rightMargin: anchors.leftMargin
        spacing: demo.narrow ? 14 : 22
        ConsoleButton {
            text: demo.playing ? "Stop dry run" : demo.finished ? "Replay dry run" : "Play dry run"
            symbol: demo.playing ? "stop" : demo.finished ? "replay" : "play"
            implicitHeight: 44
            implicitWidth: demo.width < 600 ? 146 : 167
            fill: "#f3f3ed"
            ink: "#101319"
            rim: "transparent"
            size: demo.width < 600 ? 14 : 15
            enabled: !demo.blocked
            onClicked: demo.playing ? demo.stop() : clock.restart()
        }
        Column {
            Layout.fillWidth: demo.width < 540
            spacing: 4
            ConsoleText {
                text: demo.blocked ? "Stop robots to preview" : demo.finished ? "Dry run complete"
                    : demo.playing ? "Simulating · " + demo.steps[demo.step] : "Motor-free preview"
                font.weight: Font.DemiBold
                font.pixelSize: demo.narrow ? 14 : 15
            }
            ConsoleText {
                text: demo.playing ? "No motors · " + Math.floor(demo.position * 2) + " / 10 s" : "Both robots  ·  10 seconds"
                color: "#a5b0bd"
                font.pixelSize: 13
            }
        }
        RowLayout {
            Layout.fillWidth: true
            visible: demo.width >= 540
            spacing: 6
            Repeater {
                model: demo.steps
                Column {
                    id: tick
                    required property int index
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    spacing: 9
                    ConsoleText {
                        visible: demo.width >= 760
                        text: tick.modelData
                        color: demo.step === tick.index && demo.playing ? "#f3f3ed" : "#a5b0bd"
                        width: parent.width
                        font.pixelSize: demo.narrow ? 11 : 13
                    }
                    Rectangle {
                        width: parent.width
                        height: 5
                        radius: 2
                        color: "#363e4b"
                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, demo.position - tick.index))
                            height: parent.height
                            color: demo.finished ? "#b6f786" : "#f3f3ed"
                            radius: 2
                        }
                    }
                }
            }
        }
    }
}
