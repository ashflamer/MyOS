import QtQuick
import QtQuick.Effects

// Desktop clock. It has to stay readable over any wallpaper, including a bright
// moving one, so it never relies on the wallpaper being dark. Three layers do
// the work: compositor blur flattens detail behind the card, a dark tint caps
// the brightness, and a soft shadow separates the glyphs from what is left.
Item {
    id: root

    property date now: new Date()
    property bool use24h: true
    property bool card: true    // card background; off = text plain on the wallpaper (iOS style)
    property bool glass: true   // the compositor blurs behind us
    property bool effects: true // real shadow; otherwise a cheap outline

    implicitWidth: content.implicitWidth + (root.card ? 64 : 16)
    implicitHeight: content.implicitHeight + (root.card ? 34 : 16)

    Rectangle {
        visible: root.card
        anchors.fill: parent
        radius: 26
        // 55% tint keeps white text above 4.5:1 even on a pure white frame.
        color: root.glass ? "#8c0b0c12" : "#a60b0c12"
        border { width: 1; color: "#24ffffff" }
    }

    Column {
        id: content
        anchors.centerIn: parent
        spacing: 0

        layer.enabled: root.effects
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#000000"
            shadowOpacity: 0.75
            shadowBlur: 0.7
            shadowVerticalOffset: 2
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.now.toLocaleDateString(Qt.locale(), "dddd, d MMMM")
            color: "#e6ffffff"
            style: root.effects ? Text.Normal : Text.Outline
            styleColor: "#66000000"
            font { family: "Inter"; pixelSize: 19; weight: Font.Medium }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(root.now, root.use24h ? "HH:mm" : "h:mm")
            color: "white"
            style: root.effects ? Text.Normal : Text.Outline
            styleColor: "#66000000"
            font { family: "Inter"; pixelSize: 84; weight: Font.DemiBold; letterSpacing: -2; features: { "tnum": 1 } }
        }
    }
}
