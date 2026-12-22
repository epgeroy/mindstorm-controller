import QtQuick

Canvas {
    property string icon
    property color ink: "#f3f3ed"
    implicitWidth: 24
    implicitHeight: 24
    onIconChanged: requestPaint()
    onInkChanged: requestPaint()
    onPaint: {
        const c = getContext("2d")
        c.reset()
        c.scale(width / 24, height / 24)
        c.strokeStyle = ink
        c.fillStyle = ink
        c.lineWidth = 1.7
        c.lineCap = "round"
        c.lineJoin = "round"
        function line(...points) {
            c.beginPath()
            c.moveTo(points[0], points[1])
            for (let i = 2; i < points.length; i += 2)
                c.lineTo(points[i], points[i + 1])
            c.stroke()
        }
        function box(x, y, w, h, r) {
            c.beginPath()
            c.roundedRect(x, y, w, h, r, r)
            c.stroke()
        }
        function dot(x, y, r) {
            c.beginPath()
            c.arc(x, y, r, 0, 2 * Math.PI)
            c.fill()
        }
        switch (icon) {
        case "ev3":
            box(4, 2, 16, 20, 2)
            box(7.5, 5.5, 9, 6, 0.5)
            line(10, 16.5, 14, 16.5)
            line(12, 14.5, 12, 18.5)
            break
        case "left":
        case "right": {
            const left = icon === "left"
            if (!left) {
                c.translate(24, 24)
                c.rotate(Math.PI)
            }
            c.beginPath()
            c.moveTo(17, 2)
            c.lineTo(13, 2)
            c.quadraticCurveTo(6, 2, 6, 9)
            c.lineTo(6, 15)
            c.quadraticCurveTo(6, 22, 13, 22)
            c.lineTo(17, 22)
            c.closePath()
            c.stroke()
            dot(11.8, 8, 2.1)
            dot(11.8, 14, 0.9)
            dot(11.8, 18, 0.9)
            dot(9.8, 16, 0.9)
            dot(13.8, 16, 0.9)
            break
        }
        case "drive":
            box(2, 5, 4.5, 16, 2)
            box(17.5, 5, 4.5, 16, 2)
            line(6.5, 16, 17.5, 16)
            line(12, 16, 12, 3)
            line(9, 6, 12, 3, 15, 6)
            break
        case "direct":
            line(12, 2, 12, 22)
            line(2, 12, 22, 12)
            line(9, 5, 12, 2, 15, 5)
            line(9, 19, 12, 22, 15, 19)
            line(5, 9, 2, 12, 5, 15)
            line(19, 9, 22, 12, 19, 15)
            break
        case "close":
            line(6, 6, 18, 18)
            line(6, 18, 18, 6)
            break
        case "remove":
            line(4, 6, 20, 6)
            line(9, 6, 9, 3, 15, 3, 15, 6)
            line(6, 6, 7, 21, 17, 21, 18, 6)
            line(10, 10, 10, 17)
            line(14, 10, 14, 17)
            break
        case "refresh":
            c.beginPath()
            c.arc(12, 12, 8, -0.4, 4.4)
            c.stroke()
            line(14, 8, 20, 9, 21, 3)
            break
        }
    }
}
