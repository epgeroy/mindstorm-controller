pragma ComponentBehavior: Bound
import QtQuick

Item {
    id: brick
    required property color accent
    required property var input
    required property bool lit
    required property var ports
    readonly property real unit: height / 200
    width: 188 * unit

    Repeater {
        model: 2
        Item {
            id: wheel
            required property int index
            readonly property int speed: brick.input.motors["ABCD".indexOf(brick.ports[index])] || 0
            x: (index ? 163 : 0) * brick.unit
            y: 83 * brick.unit
            width: 25 * brick.unit
            height: 94 * brick.unit

            Rectangle {
                x: (wheel.index ? -12 : 12) * brick.unit
                y: 24 * brick.unit
                width: 25 * brick.unit
                height: 46 * brick.unit
                color: Qt.darker(brick.accent, 1.35)
                border.color: "#11141a"
            }
            Rectangle {
                anchors.fill: parent
                color: "#0a0d11"
                radius: 7 * brick.unit
                border.color: "#424952"
                Item {
                    anchors.fill: parent
                    anchors.margins: 2 * brick.unit
                    clip: true
                    Item {
                        id: belt
                        property real phase: 0
                        y: (phase - 1) * 10 * brick.unit
                        width: parent.width
                        FrameAnimation {
                            running: wheel.speed !== 0 && brick.visible
                            onTriggered: belt.phase = (belt.phase + frameTime * wheel.speed * 0.18) % 1
                        }
                        Repeater {
                            model: 12
                            Rectangle {
                                required property int index
                                y: index * 10 * brick.unit
                                width: belt.width
                                height: 7 * brick.unit
                                radius: 2 * brick.unit
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: "#272d35" }
                                    GradientStop { position: 0.32; color: "#525964" }
                                    GradientStop { position: 1; color: "#1d2128" }
                                }
                                Rectangle {
                                    visible: wheel.speed !== 0
                                    anchors.centerIn: parent
                                    width: parent.width * 0.6
                                    height: 2 * brick.unit
                                    color: brick.accent
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Canvas {
        anchors.fill: parent
        antialiasing: true
        property color tint: brick.accent
        onTintChanged: requestPaint()
        onPaint: {
            const c = getContext("2d")
            c.reset()
            c.scale(width / 188, height / 200)
            function box(x, y, w, h, r, color) {
                c.beginPath()
                c.roundedRect(x, y, w, h, r, r)
                c.fillStyle = color
                c.fill()
            }
            function poly(fill, ...points) {
                c.beginPath()
                c.moveTo(points[0], points[1])
                for (let i = 2; i < points.length; i += 2)
                    c.lineTo(points[i], points[i+1])
                c.closePath()
                c.fillStyle = fill
                c.fill()
            }
            function stud(x, y) {
                c.beginPath()
                c.arc(x, y, 4.5, 0, 2 * Math.PI)
                c.fillStyle = "#383f46"
                c.fill()
                c.strokeStyle = "#a2a9aa"
                c.stroke()
            }
            box(31, 2, 126, 195, 8, "#636974")
            box(31, 0, 126, 192, 8, "#a3a9aa")
            box(35, 0, 118, 190, 6, "#42484f")
            for (let i = 0; i < 4; ++i) {
                const x = 40 + 28 * i
                for (const y of [0, 181]) {
                    box(x, y, 24, 14, 2, "#747b80")
                    box(x+2, y+1, 20, 11, 1, "#141922")
                    box(x+7, y+1, 10, 2, 0, "#69727e")
                    for (let k = 0; k < 6; ++k)
                        box(x+4+k*2.8, y+8, 1, 3, 0, "#b8a16f")
                }
            }
            const plastic = c.createLinearGradient(0, 15, 0, 180)
            plastic.addColorStop(0, "#fbfbf4")
            plastic.addColorStop(0.52, "#dee1df")
            plastic.addColorStop(1, "#adb3b7")
            box(29, 15, 130, 167, 6, "#878e96")
            box(29, 13, 130, 165, 6, plastic)
            box(31, 25, 126, 78, 3, "#b2b9be")
            box(34, 26, 120, 75, 3, "#212731")
            box(43, 33, 102, 61, 2, "#0c0f14")
            const lcd = c.createLinearGradient(45, 36, 143, 92)
            lcd.addColorStop(0, "#afc6b0")
            lcd.addColorStop(1, "#7e998c")
            box(46, 36, 96, 55, 1, lcd)
            box(46, 36, 96, 2, 0, "#576c60")
            for (let i = 0; i < 10; i++)
                box(46, 41 + 5 * i, 96, 1, 0, "#121e2310")
            poly("#535b63", 29,105, 45,105, 62,123, 62,160, 49,173, 29,173)
            poly("#535b63", 159,105, 143,105, 126,123, 126,160, 139,173, 159,173)
            for (let i = 0; i < 6; i++)
                box(140, 121 + i*6, 15, 3, 1.5, "#181f25")
            box(33, 121, 18, 15, 3, "#181d24")
            box(36, 124, 12, 9, 2, "#b8bdbe")
            for (const x of [37, 151]) {
                stud(x, 112)
                stud(x, 166)
            }
            box(32, 74, 4, 20, 1, tint)
            box(152, 74, 4, 20, 1, tint)
            c.translate(94, 139)
            for (let i = 0; i < 4; i++) {
                poly("#71777c", -10,-12, -14,-17, -14,-28, 14,-28, 14,-17, 10,-12)
                poly("#e3e5e1", -10,-14, -13,-18, -13,-28, 13,-28, 13,-18, 10,-14)
                poly("#6c7377", -4,-20, 0,-24, 4,-20)
                c.rotate(Math.PI / 2)
            }
        }
    }
    Repeater {
        model: ["A", "B", "C", "D"]
        ConsoleText {
            required property int index
            required property string modelData
            x: (52 + 28 * index) * brick.unit - width / 2
            y: 19 * brick.unit - height / 2
            text: modelData
            color: "#3a4248"
            font.bold: true
            font.pixelSize: Math.max(7, 9 * brick.unit)
        }
    }
    ConsoleText {
        x: 42 * brick.unit - width / 2
        y: 148 * brick.unit - height / 2
        text: "EV3"
        font.bold: true
        font.pixelSize: Math.max(7, 10 * brick.unit)
        color: "#f3f3ed"
    }
    Rectangle {
        width: 24 * brick.unit
        height: width
        x: 94 * brick.unit - width / 2
        y: 139 * brick.unit - height / 2
        radius: 4 * brick.unit
        color: brick.input.button || brick.input.a || brick.input.b ? "#bfff8b" : "#303740"
        border.width: 3 * brick.unit
        border.color: brick.lit ? "#bfff8b" : brick.accent
    }
    Item {
        x: (94 + brick.input.x * 9) * brick.unit
        y: (64 + brick.input.y * 6) * brick.unit
        Behavior on x { NumberAnimation { duration: 110 } }
        Behavior on y { NumberAnimation { duration: 110 } }
        Repeater {
            model: 2
            Rectangle {
                required property int index
                width: 10 * brick.unit
                height: (brick.input.button || brick.input.a || brick.input.b ? 4 : 16) * brick.unit
                x: (index ? 16 : -16) * brick.unit - width / 2
                y: -height / 2
                radius: 2 * brick.unit
                color: "#1e3936"
            }
        }
        Rectangle {
            width: 8 * brick.unit
            height: 4 * brick.unit
            x: -width / 2
            y: 8 * brick.unit
            color: "#1e3936"
        }
    }
}
