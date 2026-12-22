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

    readonly property var route: snapshot?.routes?.[lane]
    readonly property string session: snapshot?.sessions?.[lane]?.state ?? "idle"
    readonly property string side: {
        const joy = snapshot?.devices?.find(d => d.mac === route?.joy)
        return joy?.kind === "left" ? "L" : joy?.kind === "right" ? "R" : ""
    }
    readonly property string locked: !route ? "Waiting for the robot configuration…"
        : session !== "idle" && session !== "error" ? "Stop Robot " + (lane + 1) + " before editing its motors."
        : snapshot?.prompt ? "Finish Bluetooth pairing first." : snapshot?.busy || ""

    // Traffic from the live dashboard must not replace an in-progress edit.
    property var draft: null
    function reset() {
        draft = route ? Object.assign({}, route) : null
    }
    Component.onCompleted: reset()
    onVisibleChanged: if (visible) reset()
    onLaneChanged: reset()
    onRouteChanged: if (!draft || !route) reset()

    function change(key, value) {
        const edit = Object.assign({}, draft)
        edit[key] = value
        draft = edit
    }
    readonly property bool tank: draft?.mode !== "direct"
    readonly property bool rightHand: side ? side === "R" : lane === 1
    readonly property var keys: tank ? ["leftPort", "rightPort", "buttonPort"]
                                     : ["xPort", "yPort", "buttonPort"]
    readonly property string problem: {
        if (!draft)
            return ""
        const used = []
        for (const key of keys) {
            const port = draft[key]
            if (port === "off" && (!tank || key === "buttonPort"))
                continue
            if (!["A", "B", "C", "D"].includes(port))
                return "Select both drive motors."
            if (used.includes(port))
                return "Port " + port + " is assigned twice. Choose another output."
            used.push(port)
        }
        return used.length ? "" : "Assign at least one motor before saving."
    }
    function save() {
        if (!draft || locked || problem)
            return
        const edit = Object.assign({}, route, {
            mode: draft.mode, speed: draft.speed, invertButton: draft.invertButton
        })
        for (const key of keys)
            edit[key] = draft[key]
        send({cmd: "route", index: lane, route: edit})
        dismiss()
    }

    PanelFrame {
        id: panel
        anchors.fill: parent
        title: "Motor mapping"
        eyebrow: "ROBOT 0" + (root.lane + 1) + (root.side ? "  /  JOY-CON " + root.side : "")
        accent: root.accent
        onCloseRequested: root.dismiss()

        Column {
            width: parent.width
            enabled: !root.locked
            spacing: 18

            Column {
                width: parent.width
                spacing: 9
                RowLayout {
                    width: parent.width
                    spacing: 8
                    Repeater {
                        model: ["drive", "direct"]
                        PanelButton {
                            required property string modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 54
                            selected: root.draft?.mode === modelData
                            glyph: modelData
                            text: modelData === "drive" ? "Tank drive" : "Direct"
                            tint: root.accent
                            onClicked: root.change("mode", modelData)
                        }
                    }
                }
                PanelLabel {
                    width: parent.width
                    color: "#b4bfcb"
                    text: root.tank ? "Stick Y drives both motors forward or back. Stick X turns."
                                    : "Each stick axis controls a separate motor."
                }
            }
            Column {
                width: parent.width
                spacing: 8
                PanelLabel {
                    mono: true; size: 11
                    font.letterSpacing: 1.3
                    color: "#99a3af"
                    text: "EV3 OUTPUTS"
                }
                Repeater {
                    model: 3
                    Column {
                        id: mapping
                        required property int index
                        readonly property string field: root.keys[index]
                        readonly property bool compact: width < 415
                        readonly property string current: root.draft?.[field] ?? "off"
                        readonly property bool conflict: current !== "off" && root.keys.some(
                            key => key !== mapping.field && root.draft?.[key] === mapping.current)
                        width: parent.width
                        spacing: 6
                        GridLayout {
                            width: parent.width
                            columns: mapping.compact ? 1 : 2
                            columnSpacing: 10
                            rowSpacing: 6
                            Row {
                                spacing: 10
                                Rectangle {
                                    color: "#101319"
                                    radius: 6
                                    width: 56; height: 26
                                    PanelLabel {
                                        anchors.centerIn: parent
                                        mono: true; size: 13
                                        color: root.accent
                                        text: mapping.index === 2 ? (root.rightHand ? "A / B" : "L")
                                            : root.tank ? ["Y + X", "Y − X"][mapping.index]
                                                        : ["X", "Y"][mapping.index]
                                    }
                                }
                                PanelLabel {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: mapping.index === 2 ? "Clamp"
                                        : root.tank ? ["Left motor", "Right motor"][mapping.index]
                                                    : ["Horizontal", "Vertical"][mapping.index]
                                }
                            }
                            RowLayout {
                                Layout.alignment: Qt.AlignRight
                                Layout.fillWidth: true
                                Layout.maximumWidth: mapping.compact ? Infinity : 290
                                spacing: 5
                                Repeater {
                                    model: ["A", "B", "C", "D", "off"]
                                    PanelButton {
                                        required property string modelData
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 1
                                        opacity: modelData === "off" && root.tank && mapping.index < 2 ? 0
                                                   : enabled ? 1 : 0.46
                                        enabled: !(modelData === "off" && root.tank && mapping.index < 2)
                                        text: modelData === "off" ? "Off" : modelData
                                        highlighted: mapping.current === modelData
                                        tint: mapping.conflict ? "#ff9a86"
                                            : modelData === "off" ? "#99a3af" : root.accent
                                        Accessible.name: mapping.field + " " + text
                                        onClicked: root.change(mapping.field, modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Column {
                width: parent.width
                spacing: 6
                RowLayout {
                    width: parent.width
                    PanelLabel {
                        Layout.fillWidth: true
                        text: "Speed limit"
                        font.weight: Font.DemiBold
                    }
                    PanelLabel {
                        mono: true; size: 20
                        color: root.accent
                        text: (root.draft?.speed ?? 35) + "%"
                    }
                }
                Slider {
                    id: speed
                    width: parent.width
                    height: 34
                    padding: 0
                    from: 1; to: 100; stepSize: 1
                    snapMode: Slider.SnapAlways
                    value: root.draft?.speed ?? 35
                    Accessible.name: "Speed limit"
                    onMoved: root.change("speed", Math.round(value))
                    background: Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: speed.width
                        height: 7; radius: 4
                        color: "#101319"
                        Rectangle {
                            width: speed.handle.x + speed.handle.width / 2
                            height: parent.height; radius: 4
                            color: root.accent
                        }
                        Repeater {
                            model: 9
                            Rectangle {
                                required property int index
                                x: Math.round(parent.width * (index + 1) / 10)
                                width: 1; height: 7
                                color: "#801a1f28"
                            }
                        }
                    }
                    handle: Rectangle {
                        x: speed.visualPosition * (speed.width - width)
                        y: (speed.height - height) / 2
                        width: 21; height: 21; radius: 11
                        color: "#f3f3ed"
                        border.width: speed.visualFocus || speed.pressed ? 4 : 2
                        border.color: root.accent
                        Behavior on border.width { NumberAnimation { duration: 90 } }
                    }
                }
            }
            Rectangle {
                width: parent.width
                height: safety.implicitHeight + 24
                radius: 10
                color: "#101319"
                RowLayout {
                    id: safety
                    anchors.centerIn: parent
                    width: parent.width - 26
                    spacing: 12
                    Rectangle {
                        implicitWidth: trigger.implicitWidth + 18
                        implicitHeight: 28; radius: 8
                        color: Qt.alpha(root.accent, 0.09)
                        border.color: root.accent
                        PanelLabel {
                            id: trigger
                            anchors.centerIn: parent
                            color: root.accent
                            mono: true; size: 13
                            text: root.side ? "Z" + root.side : "ZL/ZR"
                        }
                    }
                    PanelLabel {
                        Layout.fillWidth: true
                        text: root.draft?.buttonPort === "off" ? "Hold the trigger to run motors. Release to brake."
                            : root.rightHand ? "Hold ZR: A closes, B opens. Release the button to stop."
                            : "Hold ZL + L to run the clamp. Release L to stop."
                        size: 13
                    }
                    PanelButton {
                        visible: !!root.draft && root.draft.buttonPort !== "off"
                        text: "Reverse motor"
                        size: 12
                        tint: root.accent
                        highlighted: !!root.draft?.invertButton
                        Accessible.name: "Reverse clamp motor"
                        Accessible.checkable: true
                        Accessible.checked: highlighted
                        onClicked: root.change("invertButton", !root.draft.invertButton)
                    }
                }
            }
        }

        footer: Column {
            width: parent.width
            spacing: 12
            PanelLabel {
                width: parent.width
                color: "#ffab99"
                text: root.locked || root.problem
                visible: !!text
            }
            RowLayout {
                width: parent.width
                PanelButton { text: "Cancel"; onClicked: root.dismiss() }
                Item { Layout.fillWidth: true }
                PanelButton {
                    text: "Save mapping"
                    tint: root.accent
                    highlighted: true
                    enabled: !root.locked && !root.problem && !!root.draft
                    onClicked: root.save()
                }
            }
        }
    }
}
