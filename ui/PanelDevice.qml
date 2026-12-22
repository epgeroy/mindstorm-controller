pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "Colors.js" as Colors

Rectangle {
    id: row
    required property var device
    required property int assigned
    required property bool full
    required property bool online
    required property color accent
    signal command(string cmd)
    signal assign(int target)

    readonly property bool brick: device.kind === "ev3"
    readonly property bool compact: width < 555
    readonly property string label: device.name && device.name !== device.mac
        ? device.name : brick ? "EV3" : device.kind === "left" ? "Joy-Con (L)" : "Joy-Con (R)"
    readonly property color iconColor: !brick ? Colors.joy(device.kind)
        : assigned < 0 ? "#a6b2bf" : Colors.robot(assigned)
    height: layout.implicitHeight + 20
    radius: 12
    color: "#131820"
    border.color: "#2b3340"
    GridLayout {
        id: layout
        x: 12; y: 10
        width: parent.width - 24
        columns: row.compact ? 1 : 2
        columnSpacing: 10; rowSpacing: 10
        RowLayout {
            spacing: 11
            Layout.fillWidth: true
            Rectangle {
                implicitWidth: 38; implicitHeight: 43
                color: Qt.alpha(row.iconColor, 0.09)
                radius: 9
                PanelIcon {
                    anchors.centerIn: parent
                    width: 26; height: 26
                    icon: row.device.kind
                    ink: row.iconColor
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                RowLayout {
                    spacing: 8
                    Layout.fillWidth: true
                    PanelLabel {
                        Layout.fillWidth: true
                        text: row.label
                        size: 15
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        wrapMode: Text.NoWrap
                    }
                    Rectangle {
                        implicitWidth: 7; implicitHeight: 7
                        radius: 4
                        color: row.device.connected ? "#b6f786" : "#737e8c"
                    }
                    PanelLabel {
                        size: 12
                        color: row.device.connected ? "#b6f786" : "#b4bfcb"
                        text: row.device.connected ? "Connected" : row.device.paired ? "Paired" : "Nearby"
                    }
                }
                PanelLabel {
                    mono: true; size: 12
                    text: row.device.mac
                    color: "#99a3af"
                }
            }
        }
        RowLayout {
            Layout.fillWidth: row.compact
            spacing: 6
            PanelButton {
                id: connect
                visible: !row.device.paired || (!row.brick && !row.device.connected)
                enabled: row.online && (row.device.paired || !row.full)
                text: row.device.paired ? "Connect" : row.full ? "Limit reached" : "Pair"
                size: 13
                tint: row.accent
                selected: true
                Layout.preferredHeight: 34
                onClicked: row.command(row.device.paired ? "connect" : "pair")
            }
            Item {
                visible: !row.compact && !connect.visible
                Layout.preferredWidth: connect.implicitWidth
            }
            Item { Layout.fillWidth: true; visible: row.compact }
            Repeater {
                model: row.device.paired ? 2 : 0
                PanelButton {
                    required property int index
                    Layout.preferredHeight: 34
                    Layout.preferredWidth: row.width < 340 ? 48 : 69
                    text: (row.width < 340 ? "R" : "Robot ") + (index + 1)
                    size: 13
                    tint: Colors.robot(index)
                    highlighted: row.assigned === index
                    Accessible.name: row.label + " • " + text
                    onClicked: row.assign(index)
                }
            }
            PanelButton {
                visible: row.device.paired
                enabled: row.online
                Layout.preferredWidth: 34; Layout.preferredHeight: 34
                glyph: "remove"
                Accessible.name: "Unpair " + row.label
                selected: hovered
                tint: "#ff7966"
                onClicked: row.command("remove")
            }
        }
    }
}
