pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic

FocusScope {
    id: frame
    default property alias content: body.data
    property alias footer: buttons.data
    property string title
    property string eyebrow
    property color accent
    property int preferredWidth: 560
    signal closeRequested()

    readonly property int margin: width < 520 || height < 510 ? 8 : 24
    readonly property int inset: width < 520 || height < 510 ? 14 : 24
    function resetView() {
        scroll.contentY = 0
        frame.forceActiveFocus()
    }
    function reveal() {
        resetView()
        appear.restart()
    }
    Component.onCompleted: if (visible) reveal()
    onVisibleChanged: if (visible) reveal()
    Shortcut { sequence: "Escape"; enabled: frame.visible; onActivated: frame.closeRequested() }
    Shortcut { sequence: "Tab"; enabled: frame.visible; onActivated: frame.moveFocus(true) }
    Shortcut { sequence: "Shift+Tab"; enabled: frame.visible; onActivated: frame.moveFocus(false) }

    // Keep tab navigation and its scroll position inside this modal.
    function moveFocus(forward) {
        const start = frame.Window.window.activeFocusItem ?? close
        let next = start
        let ancestor
        do {
            next = next.nextItemInFocusChain(forward)
            ancestor = next
            while (ancestor && ancestor !== frame)
                ancestor = ancestor.parent
        } while ((!ancestor || !next.activeFocusOnTab || !next.visible || !next.enabled) && next !== start)
        next.forceActiveFocus(forward ? Qt.TabFocusReason : Qt.BacktabFocusReason)
        let parentItem = next.parent
        while (parentItem && parentItem !== body)
            parentItem = parentItem.parent
        if (parentItem) {
            const y = next.mapToItem(body, 0, 0).y
            if (y < scroll.contentY)
                scroll.contentY = y
            else if (y + next.height + 20 > scroll.contentY + scroll.height)
                scroll.contentY = y + next.height + 20 - scroll.height
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#bd090c11"
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            hoverEnabled: true
            onClicked: frame.closeRequested()
            onWheel: event => event.accepted = true
        }
    }
    ParallelAnimation {
        id: appear
        NumberAnimation { target: frame; property: "opacity"; from: 0; to: 1; duration: 130 }
        NumberAnimation {
            target: sheet; property: "scale"; from: 0.97; to: 1
            duration: 190; easing.type: Easing.OutCubic
        }
    }
    Rectangle {
        id: sheet
        anchors.centerIn: parent
        width: Math.max(0, Math.min(frame.width - 2 * frame.margin, frame.preferredWidth))
        height: Math.min(frame.height - 2 * frame.margin,
                         header.height + body.height + actions.height + 2 * frame.inset)
        radius: 20
        color: "#1a1f28"
        border.color: "#38414f"
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onWheel: event => event.accepted = true
        }
        Item {
            id: header
            width: parent.width
            height: heading.height + frame.inset + 12
            Column {
                id: heading
                x: frame.inset
                y: frame.inset
                width: close.x - x - 6
                spacing: 4
                Row {
                    spacing: 5
                    Repeater {
                        model: 3
                        Rectangle {
                            width: 3; height: 11
                            rotation: 22
                            color: frame.accent
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    PanelLabel {
                        leftPadding: 5
                        text: frame.eyebrow
                        mono: true; size: 11
                        font.letterSpacing: 1.2
                        color: frame.accent
                    }
                }
                PanelLabel {
                    width: parent.width
                    text: frame.title
                    size: frame.width < 460 ? 22 : 27
                    font.weight: Font.DemiBold
                    font.letterSpacing: -0.6
                }
            }
            PanelButton {
                id: close
                anchors.right: parent.right
                anchors.rightMargin: frame.inset
                anchors.verticalCenter: heading.verticalCenter
                glyph: "close"
                width: 36; height: 36
                Accessible.name: "Close"
                onClicked: frame.closeRequested()
            }
        }
        Flickable {
            id: scroll
            y: header.height
            width: parent.width
            height: Math.max(0, sheet.height - header.height - actions.height)
            contentWidth: width
            contentHeight: body.height + 2 * frame.inset
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            ScrollBar.vertical: ScrollBar {
                visible: size < 1
                policy: ScrollBar.AlwaysOn
                focusPolicy: Qt.NoFocus
                padding: 4
                background: null
                contentItem: Rectangle {
                    implicitWidth: 4; radius: 2
                    color: "#667381"
                }
            }
            Column {
                id: body
                x: frame.inset
                y: 10
                spacing: 16
                width: parent.width - frame.inset * 2
            }
        }
        Item {
            id: actions
            anchors.bottom: parent.bottom
            width: parent.width
            height: buttons.height + frame.inset + 16
            Rectangle { width: parent.width; height: 1; color: "#343c49" }
            Column {
                id: buttons
                x: frame.inset
                y: 16
                width: parent.width - frame.inset * 2
            }
        }
    }
}
