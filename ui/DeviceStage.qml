pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import QtQuick.Templates as T
import "Colors.js" as Colors

Rectangle {
    id: stage
    required property var route
    required property var ports
    required property var joy
    required property var ev3
    required property bool rightHand
    required property color accent
    required property var input
    required property bool lit
    required property bool connected
    required property bool canChoose
    signal choose()
    color: "#141921"
    readonly property int captionHeight: height < 220 ? 49 : 59
    readonly property int centerY: (height - captionHeight + 11) / 2
    readonly property int artSize: Math.max(1, Math.min(354, width * 0.402, height - captionHeight - 26))
    readonly property real spacing: Math.min(width * 0.232, Math.max(94, artSize * 0.77))
    readonly property real middle: width / 2 - artSize * 0.09
    property int hovering: -1

    Canvas {
        anchors.fill: parent
        onPaint: {
            const c = getContext("2d")
            c.reset()
            const glow = c.createRadialGradient(width/2, height/2, 5, width/2, height/2, width/1.8)
            glow.addColorStop(0, Qt.rgba(stage.accent.r, stage.accent.g, stage.accent.b, 0.06))
            glow.addColorStop(1, "transparent")
            c.fillStyle = glow
            c.fillRect(0, 0, width, height)
            c.fillStyle = "#343b45"
            for (let x = (width % 16) / 2; x < width; x += 16)
                for (let y = 10; y < stage.centerY + stage.artSize / 2 + 8; y += 16)
                    c.fillRect(Math.round(x), y, 1.5, 1.5)
        }
    }
    Item {
        id: link
        x: stage.middle - stage.spacing + pad.width * 0.32
        width: Math.max(1, robot.x + robot.width * 0.19 - x)
        y: stage.centerY - height / 2
        height: stage.artSize * 0.28
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: stage.accent
                strokeWidth: 2
                fillColor: "transparent"
                strokeStyle: ShapePath.DashLine
                dashPattern: [3, 3]
                capStyle: ShapePath.RoundCap
                startX: 0
                startY: link.height
                PathCubic {
                    control1X: link.width * 0.5; control1Y: link.height
                    control2X: link.width * 0.5; control2Y: 0
                    x: link.width; y: 0
                }
                NumberAnimation on dashOffset {
                    running: stage.lit
                    loops: Animation.Infinite
                    from: 6; to: 0; duration: stage.input.held ? 240 : 650
                }
            }
        }
        Rectangle {
            anchors.centerIn: parent
            width: stage.artSize > 150 ? 36 : 30
            height: width
            radius: width / 2
            color: stage.lit ? stage.accent : "#1b232c"
            border.color: stage.accent
            Glyph {
                anchors.centerIn: parent
                symbol: "bluetooth"
                width: parent.width * 0.57
                ink: stage.lit ? "#101319" : stage.accent
            }
        }
    }
    JoyPad {
        id: pad
        x: stage.middle - stage.spacing - width / 2
        y: stage.centerY - height / 2
        height: stage.artSize * 0.94
        accent: Colors.joy(stage.rightHand ? "right" : "left")
        rightHand: stage.rightHand
        input: stage.input
        lit: stage.lit
        scale: stage.hovering === 0 ? 1.045 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }
    Brick {
        id: robot
        x: stage.middle + stage.spacing - width / 2
        y: stage.centerY - height / 2
        height: stage.artSize
        accent: stage.accent
        input: stage.input
        lit: stage.lit
        ports: stage.ports
        scale: stage.hovering === 1 ? 1.045 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }
    Repeater {
        model: 2
        T.Button {
            id: device
            required property int index
            readonly property var info: index ? stage.ev3 : stage.joy
            readonly property string address: index ? stage.route.ev3 : stage.route.joy
            readonly property string label: info?.name || (index ? "EV3 brick" : "Joy-Con")
            readonly property bool linked: !!info?.connected || stage.connected
            readonly property string status: !address ? "Not assigned"
                : (linked ? "Connected" : info?.paired ? "Paired" : "Unavailable") + " · " + address.slice(-5)
            text: label + " — " + status
            Accessible.name: "Select " + text
            enabled: stage.canChoose
            focusPolicy: Qt.StrongFocus
            hoverEnabled: true
            x: (index ? robot.x + robot.width/2 : pad.x + pad.width/2) - width/2
            width: Math.min(stage.spacing * 2, stage.width * 0.39)
            height: stage.height
            onClicked: stage.choose()
            onHoveredChanged: {
                if (hovered) stage.hovering = index
                else if (stage.hovering === index) stage.hovering = -1
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            contentItem: Item {
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.max(5, stage.centerY - stage.artSize / 2 - 23)
                    width: parent.width
                    height: stage.captionHeight - 4
                    radius: 8
                    color: device.hovered ? "#252c36" : "transparent"
                    border.color: device.visualFocus ? stage.accent : "transparent"
                    Column {
                        anchors.centerIn: parent
                        spacing: 2
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 4
                            ConsoleText {
                                text: device.label
                                width: Math.min(implicitWidth, device.width - 26)
                                font.weight: Font.DemiBold
                                color: device.hovered ? stage.accent : "#f3f3ed"
                            }
                            Glyph {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: device.enabled
                                symbol: "down"
                                width: 15
                                ink: stage.accent
                            }
                        }
                        ConsoleText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(implicitWidth, device.width - 4)
                            text: device.status
                            font.pixelSize: 12
                            color: device.linked ? "#b5ef8f" : "#99a3af"
                        }
                    }
                }
            }
        }
    }
}
