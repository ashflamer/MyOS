import QtQuick
import QtQuick.Window

// Login screen. The sharp wallpaper melts into its pre-blurred copy, then the
// clock and the password field rise into place.
Rectangle {
    id: root
    // Follow the real screen. A fixed 1920x1080 canvas crops the password
    // panel off smaller laptop displays (e.g. 1366x768). The greeter gives
    // the theme no parent item, so size from the screen itself.
    width: Screen.width
    height: Screen.height
    color: "#0a0b10"

    property int user: Math.max(0, userModel.lastIndex)
    property int session: Math.max(0, sessionModel.lastIndex)
    property real reveal: 0
    property string message: ""
    readonly property real unit: Math.max(0.75, Math.min(width / 1920, height / 1080) * 1.1)

    // The models only speak through delegates, so collect the rows here.
    property var users: []
    property var sessions: []
    Repeater {
        model: userModel
        Item {
            required property int index
            required property string name
            required property string realName
            Component.onCompleted: root.users = root.users.concat({ login: name, title: realName || name })
        }
    }
    Repeater {
        model: sessionModel
        Item {
            required property int index
            required property string name
            Component.onCompleted: root.sessions = root.sessions.concat(name)
        }
    }

    function submit() {
        if (!password.text.length || !users.length) return;
        message = "";
        busy = true;
        sddm.login(users[user].login, password.text, session);
    }
    property bool busy: false
    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false;
            root.message = "Wrong password";
            password.text = "";
            shake.restart();
        }
        function onInformationMessage(message) { root.message = message; }
    }

    NumberAnimation on reveal { from: 0; to: 1; duration: 900; easing.type: Easing.OutCubic }

    Image { anchors.fill: parent; source: config.background; fillMode: Image.PreserveAspectCrop }
    Image { anchors.fill: parent; source: config.blurred; fillMode: Image.PreserveAspectCrop; opacity: root.reveal }
    Rectangle { anchors.fill: parent; color: "#08090e"; opacity: 0.28 * root.reveal }

    Timer { id: tick; property date now: new Date(); interval: 1000; running: true; repeat: true; onTriggered: now = new Date() }
    Column {
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: root.height * 0.11 + 30 * (1 - root.reveal) }
        opacity: root.reveal
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: tick.now.toLocaleDateString(Qt.locale(), "dddd, d MMMM")
            color: "#e6ffffff"
            font { family: "Inter"; pixelSize: 26 * root.unit; weight: Font.Medium }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(tick.now, "HH:mm")
            color: "white"
            font { family: "Inter"; pixelSize: 118 * root.unit; weight: Font.DemiBold; letterSpacing: -3 }
        }
    }

    Column {
        id: panel
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: root.height * 0.17 - 40 * (1 - root.reveal) }
        opacity: root.reveal
        spacing: 14 * root.unit

        Rectangle { // avatar; click to change user
            anchors.horizontalCenter: parent.horizontalCenter
            width: 96 * root.unit; height: width; radius: width / 2
            border { width: 1; color: "#40ffffff" }
            gradient: Gradient {
                GradientStop { position: 0; color: "#5e9bff" }
                GradientStop { position: 1; color: "#7a4dff" }
            }
            Text {
                anchors.centerIn: parent
                text: (root.users[root.user]?.title ?? "?").charAt(0).toUpperCase()
                color: "white"
                font { family: "Inter"; pixelSize: 42 * root.unit; weight: Font.DemiBold }
            }
            TapHandler { onTapped: root.user = (root.user + 1) % Math.max(1, root.users.length) }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: (root.users[root.user]?.title ?? "") + (root.users.length > 1 ? "  ⌄" : "")
            color: "white"
            font { family: "Inter"; pixelSize: 19 * root.unit; weight: Font.DemiBold }
            TapHandler { onTapped: root.user = (root.user + 1) % root.users.length }
        }

        Rectangle {
            id: field
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: nudge
            property real nudge: 0
            width: 290 * root.unit; height: 44 * root.unit; radius: height / 2
            color: "#73141620"
            border { width: 1; color: password.activeFocus ? "#80ffffff" : "#33ffffff" }

            SequentialAnimation {
                id: shake
                loops: 3
                NumberAnimation { target: field; property: "nudge"; to: 12; duration: 45 }
                NumberAnimation { target: field; property: "nudge"; to: -12; duration: 90 }
                NumberAnimation { target: field; property: "nudge"; to: 0; duration: 45 }
            }
            TextInput {
                id: password
                anchors { fill: parent; leftMargin: 20 * root.unit; rightMargin: 48 * root.unit }
                verticalAlignment: TextInput.AlignVCenter
                focus: true
                enabled: !root.busy
                clip: true
                echoMode: TextInput.Password
                passwordCharacter: "●"
                color: "white"
                font { family: "Inter"; pixelSize: 15 * root.unit; letterSpacing: 2 }
                onAccepted: root.submit()
                onEnabledChanged: if (enabled) forceActiveFocus()
                Component.onCompleted: forceActiveFocus()
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !password.text.length
                    text: root.busy ? "Signing in…" : "Enter password"
                    color: "#99ffffff"
                    font { family: "Inter"; pixelSize: 15 * root.unit }
                }
            }
            Rectangle {
                anchors { right: parent.right; rightMargin: 6 * root.unit; verticalCenter: parent.verticalCenter }
                width: 32 * root.unit; height: width; radius: width / 2
                color: password.text.length ? "#0a84ff" : "#26ffffff"
                Behavior on color { ColorAnimation { duration: 160 } }
                Text { anchors.centerIn: parent; text: "→"; color: "white"; font.pixelSize: 17 * root.unit }
                TapHandler { onTapped: root.submit() }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.message || (keyboard.capsLock ? "Caps Lock is on" : " ")
            color: "#ffd0cc"
            font { family: "Inter"; pixelSize: 14 * root.unit }
        }
    }

    component Pill: Rectangle {
        id: pill
        property string label
        signal tapped()
        width: caption.implicitWidth + 30 * root.unit
        height: 34 * root.unit
        radius: height / 2
        color: over.hovered ? "#40ffffff" : "#1fffffff"
        Text {
            id: caption
            anchors.centerIn: parent
            text: pill.label
            color: "white"
            font { family: "Inter"; pixelSize: 13 * root.unit; weight: Font.Medium }
        }
        HoverHandler { id: over }
        TapHandler { onTapped: pill.tapped() }
    }
    Row {
        anchors { left: parent.left; bottom: parent.bottom; margins: 28 * root.unit }
        spacing: 10 * root.unit
        opacity: root.reveal
        Pill { // click to go through the installed sessions
            label: root.sessions[root.session] ?? "Session"
            onTapped: root.session = (root.session + 1) % Math.max(1, root.sessions.length)
        }
        Pill {
            visible: keyboard.layouts.length > 1
            label: keyboard.layouts[keyboard.currentLayout]?.longName ?? ""
            onTapped: keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length
        }
    }
    Row {
        anchors { right: parent.right; bottom: parent.bottom; margins: 28 * root.unit }
        spacing: 10 * root.unit
        opacity: root.reveal
        Pill { label: "Sleep"; visible: sddm.canSuspend; onTapped: sddm.suspend() }
        Pill { label: "Restart"; visible: sddm.canReboot; onTapped: sddm.reboot() }
        Pill { label: "Shut down"; visible: sddm.canPowerOff; onTapped: sddm.powerOff() }
    }
}
