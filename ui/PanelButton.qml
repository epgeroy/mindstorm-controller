import QtQuick
import QtQuick.Controls.Basic

Button {
    id: control
    property color tint: "#53ddd4"
    property bool selected: false
    property string glyph: ""
    property int size: 14
    readonly property color ink: highlighted ? "#101319" : selected ? tint : "#f3f3ed"
    implicitHeight: 38
    implicitWidth: Math.max(implicitHeight, contentItem.implicitWidth + 26)
    padding: 0
    Accessible.name: text
    opacity: enabled ? 1 : 0.46
    hoverEnabled: true
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    scale: down ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: 90 } }
    background: Rectangle {
        radius: 9
        color: control.highlighted ? (control.hovered ? Qt.lighter(control.tint, 1.1) : control.tint)
             : control.selected ? Qt.alpha(control.tint, control.hovered ? 0.22 : 0.12)
             : control.hovered ? "#343f4e" : "#242b36"
        border.color: control.visualFocus ? "#f3f3ed" : control.selected ? control.tint
                      : control.highlighted ? "transparent" : "#39424f"
        border.width: control.visualFocus ? 2 : 1
        Behavior on color { ColorAnimation { duration: 120 } }
    }
    contentItem: Item {
        implicitWidth: labelRow.implicitWidth
        Row {
            id: labelRow
            spacing: 9
            anchors.centerIn: parent
            PanelIcon {
                visible: control.glyph !== ""
                icon: control.glyph
                ink: control.ink
                width: control.text ? 22 : 19
                height: width
                anchors.verticalCenter: parent.verticalCenter
            }
            PanelLabel {
                visible: !!control.text
                text: control.text
                size: control.size
                color: control.ink
                font.weight: Font.DemiBold
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
}
