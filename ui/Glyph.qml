import QtQuick

Canvas {
    id: icon
    antialiasing: true
    property string symbol
    property color ink: "#f3f3ed"
    implicitWidth: 18
    implicitHeight: width
    onSymbolChanged: requestPaint()
    onInkChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ctx.scale(width / 24, height / 24)
        ctx.strokeStyle = ink
        ctx.fillStyle = ink
        ctx.lineWidth = 2
        ctx.lineJoin = ctx.lineCap = "round"
        function line(...points) {
            ctx.beginPath()
            ctx.moveTo(points[0], points[1])
            for (let i = 2; i < points.length; i += 2)
                ctx.lineTo(points[i], points[i + 1])
            ctx.stroke()
        }
        switch (symbol) {
        case "brand":
            ctx.translate(12, 12)
            ctx.rotate(-Math.PI / 4)
            ctx.lineWidth = 3.3
            for (const color of ["#53ddd4", "#ff7966"]) {
                ctx.strokeStyle = color
                ctx.beginPath()
                ctx.moveTo(-2.6, -5.5)
                ctx.lineTo(-6, -5.5)
                ctx.arc(-6, 0, 5.5, -Math.PI / 2, Math.PI / 2, true)
                ctx.lineTo(-2.6, 5.5)
                ctx.stroke()
                ctx.rotate(Math.PI)
            }
            ctx.strokeStyle = "#f3f3ed"
            line(-5, 0, 5, 0)
            break
        case "bluetooth":
            line(5, 6, 17.5, 17, 12, 22, 12, 2, 17.5, 7, 5, 18)
            break
        case "map":
            for (const [y,x] of [[5,8],[12,16],[19,9]]) {
                line(2, y, x - 2, y)
                line(x + 2, y, 22, y)
                ctx.beginPath()
                ctx.arc(x, y, 2, 0, 2 * Math.PI)
                ctx.stroke()
            }
            break
        case "stop":
            ctx.beginPath()
            ctx.roundedRect(4, 4, 16, 16, 3, 3)
            ctx.fill()
            break
        case "play":
            line(6, 3.5, 20, 12, 6, 20.5, 6, 3.5)
            ctx.fill()
            break
        case "replay":
            line(3, 3, 3, 9, 9, 9)
            ctx.beginPath()
            ctx.arc(12, 12, 9, -2.72, 2.7)
            ctx.stroke()
            break
        case "down":
            line(6, 9, 12, 15, 18, 9)
            break
        case "close":
            line(6, 6, 18, 18)
            line(18, 6, 6, 18)
            break
        }
    }
}
