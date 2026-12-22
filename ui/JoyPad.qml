pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: pad
    required property color accent
    required property bool rightHand
    required property var input
    required property bool lit
    readonly property real unit: height / 200
    readonly property real stickY: (rightHand ? 120 : 59) * unit
    readonly property real keysY: (rightHand ? 59 : 120) * unit
    width: 85 * unit
    rotation: (rightHand ? 9 : -9) + input.x * 5
    Behavior on rotation { NumberAnimation { duration: 140 } }

    Canvas {
        anchors.fill: parent
        antialiasing: true
        transform: Scale { origin.x: pad.width / 2; xScale: pad.rightHand ? -1 : 1 }
        property bool pressed: pad.input.button
        property color tint: pad.accent
        onTintChanged: requestPaint()
        onPressedChanged: requestPaint()
        onPaint: {
            const c = getContext("2d")
            c.reset()
            c.scale(width / 85, height / 200)
            c.fillStyle = "#0a0d12"
            c.beginPath()
            c.roundedRect(73, 17, 12, 162, 3, 3)
            c.fill()
            c.fillStyle = "#383f48"
            c.fillRect(82, 20, 2, 156)
            c.fillStyle = pressed ? "#bcff7d" : "#30353f"
            c.beginPath()
            c.moveTo(4, 42)
            c.bezierCurveTo(4, 15, 24, 0, 51, 0)
            c.lineTo(65, 0)
            c.quadraticCurveTo(70, 0, 70, 10)
            c.lineTo(4, 42)
            c.fill()
            c.strokeStyle = pressed ? "#dafdb7" : "#515862"
            c.stroke()
            function body(y, fill, rim) {
                c.beginPath()
                c.moveTo(77, 12 + y)
                c.quadraticCurveTo(77, 5 + y, 70, 5 + y)
                c.lineTo(49, 5 + y)
                c.bezierCurveTo(18, 5 + y, 1, 26 + y, 1, 54 + y)
                c.lineTo(1, 146 + y)
                c.bezierCurveTo(1, 175 + y, 19, 194 + y, 49, 194 + y)
                c.lineTo(70, 194 + y)
                c.quadraticCurveTo(77, 194 + y, 77, 187 + y)
                c.closePath()
                c.fillStyle = fill
                c.fill()
                c.strokeStyle = rim
                c.stroke()
            }
            body(5, Qt.darker(tint, 1.65), "#11141a")
            const gradient = c.createLinearGradient(0, 0, 79, 192)
            gradient.addColorStop(0, Qt.lighter(tint, 1.24))
            gradient.addColorStop(0.42, tint)
            gradient.addColorStop(1, Qt.darker(tint, 1.14))
            body(0, gradient, Qt.lighter(tint, 1.16))
            c.fillStyle = "#202632"
            c.fillRect(52, 20, 14, 4)
            if (pad.rightHand) c.fillRect(57, 15, 4, 14)
            c.beginPath()
            c.roundedRect(45, 151, 17, 17, pad.rightHand ? 8.5 : 3, pad.rightHand ? 8.5 : 3)
            c.fill()
            c.beginPath()
            c.arc(53.5, 159.5, 5, 0, 2 * Math.PI)
            c.strokeStyle = "#68717d"
            c.lineWidth = 1.5
            c.stroke()
        }
    }

    Repeater {
        model: 4
        Rectangle {
            required property int index
            x: (pad.rightHand ? 2 : 80) * pad.unit
            y: (84 + index * 8) * pad.unit
            width: 3 * pad.unit
            height: 4 * pad.unit
            radius: 1
            color: pad.lit && index < (pad.rightHand ? 2 : 1) ? "#bdff86" : "#515764"
        }
    }

    Rectangle {
        id: socket
        width: 44 * pad.unit
        height: width
        radius: width / 2
        x: (pad.rightHand ? 46 : 39) * pad.unit - radius
        y: pad.stickY - radius
        color: "#0e1219"
        border.color: Qt.darker(pad.accent, 1.5)
        border.width: 2 * pad.unit
        Rectangle {
            width: 38 * pad.unit
            height: width
            radius: width / 2
            x: (3 + 10 * pad.input.x) * pad.unit
            y: (1 + 10 * pad.input.y) * pad.unit
            Behavior on x { NumberAnimation { duration: 90 } }
            Behavior on y { NumberAnimation { duration: 90 } }
            gradient: Gradient {
                GradientStop { position: 0; color: "#49505b" }
                GradientStop { position: 1; color: "#181b21" }
            }
            border.color: pad.input.held ? "#beff89" : "#11161d"
            border.width: 2 * pad.unit
            Rectangle {
                anchors.fill: parent
                anchors.margins: 5 * pad.unit
                radius: width / 2
                border.color: "#12161c"
                gradient: Gradient {
                    GradientStop { position: 0; color: "#242832" }
                    GradientStop { position: 1; color: "#3b4049" }
                }
            }
        }
    }
    Repeater {
        model: 4
        Rectangle {
            required property int index
            readonly property bool pressed: pad.rightHand && ((index === 1 && pad.input.a) || (index === 2 && pad.input.b))
            width: 19 * pad.unit
            height: width
            radius: width / 2
            x: socket.x + socket.radius + [0, 17, 0, -17][index] * pad.unit - radius
            y: pad.keysY + [-17, 0, 17, 0][index] * pad.unit - radius
            color: pressed ? "#bcff7d" : "#252a33"
            border.color: "#12161b"
            border.width: 1.4 * pad.unit
            ConsoleText {
                anchors.centerIn: parent
                color: parent.pressed ? "#101319" : pad.rightHand ? "#f3f3ed" : "#909aa6"
                text: pad.rightHand ? "XABY"[parent.index] : "▲"
                rotation: pad.rightHand ? 0 : 90 * parent.index
                font.pixelSize: Math.max(7, (pad.rightHand ? 11 : 9) * pad.unit)
                font.bold: true
            }
        }
    }
}
