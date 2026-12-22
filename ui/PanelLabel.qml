import QtQuick

Text {
    property bool mono: false
    property int size: 14
    color: "#f3f3ed"
    font.family: mono ? "monospace" : "Adwaita Sans"
    font.pixelSize: size
    textFormat: Text.PlainText
    verticalAlignment: Text.AlignVCenter
    wrapMode: Text.Wrap
}
