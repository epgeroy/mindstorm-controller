import QtQuick
import QtQuick.Templates as T

T.Button {
    id: control
    property string symbol
    property color ink: "#f3f3ed"
    property color fill: "#20252e"
    property color rim: "#363d49"
    property int size: 14
    property int glyphSize: size + 3

    focusPolicy: Qt.StrongFocus
    hoverEnabled: true
    implicitWidth: contentItem.implicitWidth + 2 * horizontalPadding
    implicitHeight: 38
    horizontalPadding: 15
    opacity: enabled ? 1 : 0.48
    scale: down ? 0.975 : 1
    Behavior on scale { NumberAnimation { duration: 90 } }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    background: Rectangle {
        radius: 9
        color: control.down ? Qt.darker(control.fill, 1.12)
                            : control.hovered ? Qt.lighter(control.fill, 1.16) : control.fill
        border.width: control.visualFocus ? 2 : 1
        border.color: control.visualFocus ? "#f3f3ed"
                    : control.hovered ? Qt.lighter(control.rim, 1.55) : control.rim
        Behavior on color { ColorAnimation { duration: 120 } }
    }
    contentItem: Item {
        implicitWidth: label.implicitWidth + (control.symbol ? control.glyphSize + 7 : 0)
        Row {
            anchors.centerIn: parent
            spacing: 7
            Glyph {
                visible: !!control.symbol
                symbol: control.symbol
                ink: control.ink
                width: control.glyphSize
                anchors.verticalCenter: parent.verticalCenter
            }
            ConsoleText {
                id: label
                anchors.verticalCenter: parent.verticalCenter
                text: control.text
                font.pixelSize: control.size
                font.weight: Font.DemiBold
                color: control.ink
            }
        }
    }
}
