pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "Colors.js" as Colors

Item {
    id: root
    property var snapshot
    property int lane: 0
    property color accent: Colors.robot(lane)
    signal send(var message)
    signal dismiss()

    readonly property bool online: !!snapshot?.bluetooth
    readonly property bool scanning: !!snapshot?.scanning
    readonly property bool live: snapshot?.sessions?.some(s => !["idle", "error"].includes(s.state)) ?? false
    readonly property string lock: snapshot?.busy || (live ? "Stop running robots before changing devices." : "")
    readonly property var prompt: snapshot?.prompt
    readonly property bool pin: prompt?.kind === "pin"
    readonly property string question: prompt ? prompt.kind + ":" + prompt.text : ""
    readonly property var paired: snapshot?.devices?.filter(d => d.paired) ?? []
    readonly property var nearby: snapshot?.devices?.filter(d => !d.paired) ?? []
    readonly property int bricks: paired.filter(d => d.kind === "ev3").length
    readonly property int joys: paired.length - bricks
    property var removing: null
    property bool manual: false
    property string kind: "ev3"
    readonly property bool listing: !prompt && !manual && !removing
    readonly property string mac: address.text.trim().toUpperCase().replace(/-/g, ":")
    readonly property bool validMac: /^([A-F0-9]{2}:){5}[A-F0-9]{2}$/.test(mac)

    function reset() {
        removing = null
        manual = false
        kind = "ev3"
        address.clear()
        code.clear()
        if (visible) {
            panel.resetView()
            if (pin)
                code.forceActiveFocus()
        }
    }
    Component.onCompleted: reset()
    onVisibleChanged: if (visible) reset()
    onQuestionChanged: if (visible) reset()

    function cancel() {
        if (prompt) {
            send({cmd: "answer", value: pin ? "" : "no"})
        } else if (!listing) {
            reset()
        } else {
            if (scanning && !snapshot.busy)
                send({cmd: "scan", enabled: false})
            dismiss()
        }
    }
    function submit() {
        if (prompt) {
            if (!pin || code.acceptableInput)
                send({cmd: "answer", value: pin ? code.text : "yes"})
        } else if (listing) {
            cancel()
        } else if (!lock && online) {
            if (removing)
                send({cmd: "remove", mac: removing.mac, kind: removing.kind})
            else if (validMac && !full(kind))
                send({cmd: "pair", mac: mac, kind: kind})
            reset()
        }
    }
    function full(kind) {
        return (kind === "ev3" ? bricks : joys) >= 2
    }
    function owner(device) {
        const field = device.kind === "ev3" ? "ev3" : "joy"
        return snapshot?.routes?.findIndex(r => r[field] === device.mac) ?? -1
    }
    function assign(device, target) {
        if (lock || !snapshot?.routes?.[target])
            return
        const field = device.kind === "ev3" ? "ev3" : "joy"
        const from = owner(device)
        if (from !== -1 && from !== target) {
            send({cmd: "swap", field: field})
        } else {
            const route = Object.assign({}, snapshot.routes[target])
            route[field] = from === target ? "" : device.mac
            send({cmd: "route", index: target, route: route})
        }
    }

    component InputField: TextField {
        width: parent.width
        height: 48
        font.family: "monospace"
        font.pixelSize: 17
        color: "#f3f3ed"
        placeholderTextColor: "#8894a0"
        selectionColor: root.accent
        selectedTextColor: "#101319"
        leftPadding: 14
        background: Rectangle {
            color: "#101319"
            radius: 9
            border.color: parent.activeFocus ? root.accent : "#39424f"
        }
        onAccepted: if (primary.enabled) root.submit()
    }
    component Device: PanelDevice {
        width: parent.width
        online: root.online
        enabled: !root.lock && !!root.snapshot?.routes
        accent: root.accent
        assigned: root.owner(device)
        full: root.full(device.kind)
        onAssign: target => root.assign(device, target)
        onCommand: cmd => {
            if (cmd === "remove") {
                root.removing = device
                panel.resetView()
            } else {
                root.send({cmd: cmd, mac: device.mac, kind: device.kind})
            }
        }
    }

    PanelFrame {
        id: panel
        anchors.fill: parent
        preferredWidth: root.listing ? 710 : 470
        eyebrow: "MINDLINK  /  BLUETOOTH"
        title: root.prompt ? (root.pin ? "Enter Bluetooth PIN" : "Confirm pairing")
            : root.manual ? "Pair by address" : root.removing ? "Unpair device?" : "Devices"
        accent: root.accent
        onCloseRequested: root.cancel()

        Column {
            visible: root.listing
            width: parent.width
            spacing: 12
            RowLayout {
                width: parent.width
                spacing: 8
                Rectangle {
                    id: scanLight
                    implicitWidth: 8; implicitHeight: 8; radius: 4
                    color: !root.online ? "#ff7966" : root.scanning ? root.accent : "#bbef78"
                    SequentialAnimation on opacity {
                        running: root.visible && root.scanning
                        loops: Animation.Infinite
                        NumberAnimation { from: 1; to: 0.25; duration: 600 }
                        NumberAnimation { to: 1; duration: 600 }
                        onRunningChanged: if (!running) scanLight.opacity = 1
                    }
                }
                PanelLabel {
                    Layout.fillWidth: true
                    text: !root.online ? "Bluetooth off" : root.scanning ? "Scanning…" : "Bluetooth on"
                    font.weight: Font.DemiBold
                }
                PanelButton {
                    glyph: "refresh"
                    Layout.preferredWidth: 38
                    Accessible.name: "Refresh devices"
                    enabled: !root.snapshot?.busy
                    onClicked: root.send({cmd: "refresh"})
                }
                PanelButton {
                    text: root.scanning ? "Stop scan" : "Scan"
                    highlighted: !root.scanning
                    selected: root.scanning
                    tint: root.accent
                    enabled: root.online && (!root.lock || (root.scanning && !root.snapshot?.busy))
                    onClicked: root.send({cmd: "scan", enabled: !root.scanning})
                }
            }
            PanelLabel {
                width: parent.width
                color: "#b4bfcb"
                text: root.online
                    ? "Hold SYNC until the Joy-Con lights chase. On the EV3, turn on Bluetooth and Visibility."
                    : "Turn on Bluetooth in system settings, then refresh the device list."
            }
            Repeater {
                model: root.nearby
                Device {
                    required property var modelData
                    device: modelData
                }
            }
            Rectangle { width: parent.width; height: 1; color: "#343c49" }
            RowLayout {
                width: parent.width
                PanelLabel {
                    Layout.fillWidth: true
                    text: "Paired devices"
                    size: 18
                    font.weight: Font.DemiBold
                }
                PanelLabel {
                    size: 12
                    color: "#99a3af"
                    text: "Joy-Con  " + root.joys + "/2     EV3  " + root.bricks + "/2"
                }
            }
            PanelLabel {
                width: parent.width
                color: "#b4bfcb"
                text: root.paired.length
                    ? "Select a robot to assign or swap devices. Select it again to clear. Start connects the EV3."
                    : "Scan to pair a Joy-Con and an EV3 for each robot. Use Pair by address for a custom brick."
            }
            Repeater {
                model: root.paired
                Device {
                    required property var modelData
                    device: modelData
                }
            }
        }
        Column {
            visible: root.manual && !root.prompt
            width: parent.width
            spacing: 14
            PanelLabel {
                width: parent.width
                text: "Make the device discoverable, then enter its Bluetooth MAC address."
                color: "#b4bfcb"
            }
            RowLayout {
                width: parent.width
                spacing: 6
                Repeater {
                    model: ["ev3", "left", "right"]
                    PanelButton {
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        selected: root.kind === modelData
                        text: modelData === "ev3" ? "EV3" : modelData === "left" ? "Joy-Con L" : "Joy-Con R"
                        size: 13
                        tint: root.accent
                        onClicked: root.kind = modelData
                    }
                }
            }
            InputField {
                id: address
                placeholderText: "00:16:53:01:02:03"
                Accessible.name: "Bluetooth MAC address"
            }
            PanelLabel {
                width: parent.width
                color: "#ffab99"
                visible: !!text
                text: root.full(root.kind) ? "Unpair one of the two " + (root.kind === "ev3" ? "EV3s" : "Joy-Cons") + " first."
                    : root.mac && !root.validMac ? "Use six pairs of hexadecimal digits separated by colons." : ""
            }
        }
        Column {
            visible: !!root.prompt
            width: parent.width
            spacing: 14
            PanelLabel {
                width: parent.width
                color: "#b4bfcb"
                text: root.snapshot?.busy || ""
                visible: !!text
            }
            PanelLabel {
                width: parent.width
                text: root.prompt?.text ?? ""
                mono: true; size: 16
            }
            InputField {
                id: code
                visible: root.pin
                placeholderText: "PIN"
                Accessible.name: "Bluetooth PIN"
                inputMethodHints: Qt.ImhDigitsOnly
                validator: RegularExpressionValidator { regularExpression: /[0-9]{1,16}/ }
            }
            PanelLabel {
                width: parent.width
                color: "#b4bfcb"
                text: root.pin ? "Use the same PIN on the device. The EV3 default is usually 1234."
                               : "Check the pairing request on your device before accepting."
            }
        }
        Column {
            visible: !!root.removing && !root.prompt
            width: parent.width
            spacing: 10
            PanelLabel {
                width: parent.width
                text: root.removing?.name ?? ""
                size: 18; font.weight: Font.DemiBold
            }
            PanelLabel {
                text: root.removing?.mac ?? ""
                mono: true; color: root.accent
            }
            PanelLabel {
                width: parent.width
                color: "#b4bfcb"
                text: "This removes the Bluetooth pairing and clears its robot assignment. Pair again to use this device."
            }
        }

        footer: Column {
            width: parent.width
            spacing: 12
            PanelLabel {
                width: parent.width
                visible: !root.prompt && !!text
                text: root.lock
                color: root.snapshot?.busy ? root.accent : "#ffab99"
            }
            RowLayout {
                width: parent.width
                PanelButton {
                    text: root.listing ? "Pair by address" : root.prompt && !root.pin ? "Decline" : "Cancel"
                    enabled: !root.listing || (root.online && !root.lock)
                    onClicked: {
                        if (!root.listing) {
                            root.cancel()
                            return
                        }
                        root.manual = true
                        panel.resetView()
                        address.forceActiveFocus()
                    }
                }
                Item { Layout.fillWidth: true }
                PanelButton {
                    id: primary
                    text: root.prompt ? (root.pin ? "Send PIN" : "Confirm")
                        : root.removing ? "Unpair" : root.manual ? "Pair device" : "Done"
                    enabled: root.prompt ? (!root.pin || code.acceptableInput) : root.listing
                        || (root.online && !root.lock && (!!root.removing || (root.validMac && !root.full(root.kind))))
                    tint: root.removing ? "#ff7966" : root.accent
                    highlighted: true
                    onClicked: root.submit()
                }
            }
        }
    }
}
