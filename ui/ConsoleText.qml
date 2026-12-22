import QtQuick

Text {
    property bool mono: false
    font.family: mono ? "monospace" : "Adwaita Sans"
    font.pixelSize: 14
    color: "#f3f3ed"
    textFormat: Text.PlainText
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
}
