import QtQuick
import QtQuick.Effects

// 3D cover flow of open windows.
//
// items:   [{ title, app, icon, window }]
// index:   set by the owner; the view asks for changes through moveTo()
// preview: component that draws `window` and reports `ready`; until then (or
//          without one) the card shows the app's icon.
Item {
    id: root

    property var items: []
    property int index: 0
    property Component preview: null
    property bool effects: true // reflections; needs a GPU
    property bool glass: true

    signal moveTo(int index)
    signal picked(int index)
    signal dismissed()

    readonly property real cardWidth: Math.min(width * 0.42, 860)
    readonly property real cardHeight: cardWidth * 0.62

    // Every card's place is a function of this one number, so the whole stack
    // glides together however fast the index changes.
    property real position: index
    Behavior on position { SpringAnimation { spring: 4.2; damping: 0.5; epsilon: 0.003 } }

    // Opening: the cards start as a flat pile and unfold into the arc.
    property real unfold: 0
    NumberAnimation on unfold { from: 0; to: 1; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 0.8 }

    function step(by) {
        if (items.length) moveTo((index + by + items.length) % items.length);
    }

    Rectangle {
        anchors.fill: parent
        color: root.glass ? "#6608090e" : "#ee0b0c12"
        opacity: Math.min(1, root.unfold)
    }
    MouseArea {
        anchors.fill: parent
        onClicked: root.dismissed()
        onWheel: event => root.step(event.angleDelta.y > 0 ? -1 : 1)
    }

    Repeater {
        model: root.items
        delegate: Item {
            id: card
            required property var modelData
            required property int index
            readonly property real offset: index - root.position
            readonly property real side: Math.max(-1, Math.min(1, offset))
            readonly property real depth: Math.min(1, Math.abs(offset))

            width: root.cardWidth
            height: root.cardHeight
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -root.height * 0.04
            // The first neighbour steps well aside, the rest fan out behind it.
            x: (root.width - width) / 2 + (side * 0.62 + (offset - side) * 0.24) * width * root.unfold
            z: 100 - Math.abs(offset)
            scale: 1 - depth * 0.18
            opacity: Math.max(0, Math.min(1, 4.2 - Math.abs(offset), root.unfold * 1.5))
            visible: opacity > 0

            transform: Rotation {
                origin.x: card.width / 2
                origin.y: card.height / 2
                axis { x: 0; y: 1; z: 0 }
                angle: -card.side * 52 * root.unfold
            }

            Rectangle {
                id: face
                anchors.fill: parent
                radius: 18
                color: "#161821"
                border { width: 1; color: card.depth < 0.5 ? "#59ffffff" : "#26ffffff" }
                clip: true

                Loader {
                    id: picture
                    anchors { fill: parent; margins: 8; topMargin: 42 }
                    active: root.preview !== null && card.visible
                    sourceComponent: root.preview
                    property var window: card.modelData.window
                }
                Image {
                    visible: !(picture.item?.ready ?? false)
                    anchors { centerIn: parent; verticalCenterOffset: 16 }
                    width: parent.height * 0.4; height: width
                    sourceSize: Qt.size(256, 256)
                    source: card.modelData.icon ?? ""
                    mipmap: true
                }
                Row {
                    x: 14; y: 9; spacing: 9
                    Image {
                        width: 24; height: 24
                        sourceSize: Qt.size(48, 48)
                        source: card.modelData.icon ?? ""
                        mipmap: true
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: face.width - 70
                        text: card.modelData.title ?? ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: "#f5f5f7"
                        font { family: "Inter"; pixelSize: 13; weight: Font.Medium }
                    }
                }
                Rectangle { // cards darken as they turn away from the light
                    anchors.fill: parent
                    radius: parent.radius
                    color: "black"
                    opacity: card.depth * 0.38
                }
            }

            // Reflection in the floor.
            Loader {
                active: root.effects
                anchors { top: face.bottom; topMargin: 6; left: face.left; right: face.right }
                height: face.height * 0.36
                sourceComponent: Item {
                    ShaderEffectSource {
                        id: mirror
                        anchors.fill: parent
                        sourceItem: face
                        sourceRect: Qt.rect(0, face.height * 0.64, face.width, face.height * 0.36)
                        textureMirroring: ShaderEffectSource.NoMirroring // upside down
                        visible: false
                    }
                    Rectangle {
                        id: fade
                        anchors.fill: parent
                        layer.enabled: true
                        visible: false
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#80ffffff" }
                            GradientStop { position: 0.9; color: "#00ffffff" }
                        }
                    }
                    MultiEffect {
                        anchors.fill: parent
                        source: mirror
                        maskEnabled: true
                        maskSource: fade
                        // Together these make the mask's alpha the opacity.
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1
                    }
                }
            }

            TapHandler {
                onTapped: if (card.index === root.index) root.picked(card.index); else root.moveTo(card.index)
            }
        }
    }

    Column {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: root.height * 0.1 }
        spacing: 4
        z: 200
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.items[root.index]?.app ?? "No open windows"
            textFormat: Text.PlainText
            color: "white"
            font { family: "Inter"; pixelSize: 24; weight: Font.DemiBold }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, root.width * 0.6)
            text: root.items[root.index]?.title ?? ""
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: "#b3ffffff"
            font { family: "Inter"; pixelSize: 14 }
        }
    }
}
