import QtQuick

// The dock's appearance and motion. It knows nothing about the compositor: it
// draws `items` and reports clicks, so it can also run in a plain QML window.
//
// items: [{ key, name, icon, windows, active, pinned, fixed, separator }]
Item {
    id: root

    property var items: []
    property bool wanted: true // stay up even without the cursor (auto-hide off, empty desktop)
    property bool magnify: true
    property bool glass: true
    property int iconSize: 50
    property real zoom: 1.75

    signal activated(string key)
    signal newWindow(string key)
    signal closed(string key)
    signal pinToggled(string key)

    readonly property int gap: 10
    readonly property int padding: 10
    readonly property int separatorWidth: 14
    // What should catch the mouse; everything else on the surface is click-through.
    readonly property Item hitArea: menu.visible ? menuArea : zone

    property bool shown: true
    readonly property bool holding: wanted || pointer.hovered || menu.visible
    onHoldingChanged: if (holding) { linger.stop(); shown = true; } else linger.restart()
    Timer { id: linger; interval: 450; onTriggered: root.shown = false }

    // Resting geometry. Hit-testing always uses this, never the magnified
    // layout, so icons cannot flee from the cursor.
    readonly property var slots: items.map(i => i.separator ? separatorWidth : iconSize + gap)
    readonly property real restWidth: slots.reduce((a, b) => a + b, 0)
    readonly property real restLeft: (width - restWidth) / 2

    // 0 at rest, 1 when fully magnified. Animating this single number makes the
    // whole row swell and settle together.
    property real strength: magnify && pointer.hovered && !menu.visible ? 1 : 0
    Behavior on strength { SpringAnimation { spring: 5; damping: 0.55; epsilon: 0.002 } }

    readonly property var places: {
        const reach = (iconSize + gap) * 2.6;
        const cursor = pointer.lastX - restLeft;
        const out = [];
        let rest = 0, left = 0, anchor = null;
        for (let i = 0; i < items.length; i++) {
            const distance = Math.abs(cursor - (rest + slots[i] / 2));
            let scale = 1;
            if (strength > 0.001 && distance < reach && !items[i].separator)
                scale = 1 + (zoom - 1) * strength * Math.pow(Math.cos(Math.PI * distance / (2 * reach)), 2);
            const w = slots[i] * scale;
            if (cursor >= rest && cursor < rest + slots[i])
                anchor = left + w * (cursor - rest) / slots[i];
            out.push({ x: left, width: w, scale: scale });
            rest += slots[i];
            left += w;
        }
        // Slide the row so the point under the cursor stays under the cursor.
        const total = left;
        const offset = anchor !== null ? cursor - anchor : cursor < 0 ? 0 : cursor >= restWidth ? restWidth - total : 0;
        return { icons: out, left: restLeft + offset * (strength > 0.001 ? 1 : 0), width: total };
    }

    function indexAt(x) {
        let left = restLeft;
        for (let i = 0; i < items.length; i++) {
            if (x >= left && x < left + slots[i]) return items[i].separator ? -1 : i;
            left += slots[i];
        }
        return -1;
    }

    // Mouse handling sits outside the moving parts: a strip along the screen
    // edge while hidden, the whole shelf down to the edge while shown.
    Item {
        id: zone
        anchors.bottom: parent.bottom
        x: root.shown ? pill.x : root.width * 0.2
        width: root.shown ? pill.width : root.width * 0.6
        height: root.shown ? pill.height + 8 + (root.zoom - 1) * root.iconSize * root.strength : 3

        HoverHandler {
            id: pointer
            // Kept after the cursor leaves, so the row relaxes around the last
            // position instead of jumping.
            property real lastX: 0
            onPointChanged: if (hovered) lastX = zone.mapToItem(root, point.position.x, 0).x
        }
        TapHandler {
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: (event, button) => {
                const i = root.indexAt(zone.mapToItem(root, point.position.x, 0).x);
                if (i < 0) return;
                const item = root.items[i];
                if (button === Qt.RightButton) { menu.open(i); return; }
                if (!item.windows && !item.fixed) icons.itemAt(i).bounce();
                if (button === Qt.MiddleButton) root.newWindow(item.key);
                else root.activated(item.key);
            }
        }
    }

    Item {
        id: stage
        width: parent.width
        height: parent.height
        y: root.shown ? 0 : root.iconSize + root.padding * 2 + 14
        opacity: root.shown ? 1 : 0
        Behavior on y { SpringAnimation { spring: 3.6; damping: 0.42; epsilon: 0.2 } }
        Behavior on opacity { NumberAnimation { duration: 180 } }

        // The glass shelf.
        Rectangle {
            id: pill
            x: root.places.left - root.padding
            width: root.places.width + root.padding * 2
            height: root.iconSize + root.padding * 2 + 4
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 8
            radius: 20
            color: root.glass ? "#59141620" : "#f0181a22"
            border.width: 1
            border.color: "#30ffffff"

            Rectangle { // light catching the top edge
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 1 }
                height: parent.height / 2
                radius: parent.radius - 1
                gradient: Gradient {
                    GradientStop { position: 0; color: "#1effffff" }
                    GradientStop { position: 1; color: "#00ffffff" }
                }
            }
        }

        Repeater {
            id: icons
            model: root.items.length
            delegate: Item {
                id: slot
                required property int index
                readonly property var item: root.items[index] ?? ({})
                readonly property var place: root.places.icons[index] ?? ({ x: 0, width: 0, scale: 1 })
                readonly property bool pointed: pointer.hovered && !menu.visible && root.indexAt(pointer.lastX) === index
                property real hop: 0

                function bounce() { hopping.restart(); }

                x: root.places.left + place.x
                width: place.width
                height: root.iconSize * place.scale
                y: pill.y + pill.height - root.padding - 6 - height

                SequentialAnimation {
                    id: hopping
                    loops: 3
                    NumberAnimation { target: slot; property: "hop"; to: -26; duration: 230; easing.type: Easing.OutQuad }
                    NumberAnimation { target: slot; property: "hop"; to: 0; duration: 230; easing.type: Easing.InQuad }
                }

                Rectangle {
                    visible: !!slot.item.separator
                    anchors.centerIn: parent
                    width: 1; height: parent.height * 0.75
                    color: "#38ffffff"
                }
                Image {
                    visible: !slot.item.separator
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: slot.hop
                    width: root.iconSize * slot.place.scale
                    height: width
                    // Decoded once at full zoom, then scaled by the GPU.
                    sourceSize: Qt.size(root.iconSize * root.zoom, root.iconSize * root.zoom)
                    source: slot.item.icon ?? ""
                    mipmap: true
                    smooth: true
                    asynchronous: true
                }
                Row { // one dot per window, three at most
                    visible: (slot.item.windows ?? 0) > 0
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 3 }
                    spacing: 3
                    Repeater {
                        model: Math.min(3, slot.item.windows ?? 0)
                        Rectangle {
                            width: 4; height: 4; radius: 2
                            color: slot.item.active ? "#ffffff" : "#99ffffff"
                        }
                    }
                }
                Rectangle { // name
                    opacity: slot.pointed && root.strength > 0.5 ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 90 } }
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.top; bottomMargin: 10 }
                    width: label.implicitWidth + 22; height: label.implicitHeight + 10
                    radius: 9
                    color: root.glass ? "#8c14161f" : "#f0181a22"
                    border { width: 1; color: "#28ffffff" }
                    Text {
                        id: label
                        anchors.centerIn: parent
                        text: slot.item.name ?? ""
                        textFormat: Text.PlainText
                        color: "#f5f5f7"
                        font { family: "Inter"; pixelSize: 13; weight: Font.Medium }
                    }
                }
            }
        }

        // Right-click menu. Covers the surface while open so that a click
        // anywhere else closes it.
        MouseArea {
            id: menuArea
            anchors.fill: parent
            visible: menu.visible
            acceptedButtons: Qt.AllButtons
            onClicked: menu.close()
        }
        Rectangle {
            id: menu
            property int target: -1
            readonly property var item: root.items[target] ?? ({})
            readonly property var place: root.places.icons[target] ?? ({ x: 0, width: 0 })
            function open(i) { target = i; }
            function close() { target = -1; }

            visible: target >= 0
            onVisibleChanged: if (visible) appear.restart()
            NumberAnimation { id: appear; target: menu; property: "scale"; from: 0.9; to: 1; duration: 140; easing.type: Easing.OutCubic }
            transformOrigin: Item.Bottom
            x: Math.max(8, Math.min(root.width - width - 8, root.places.left + place.x + place.width / 2 - width / 2))
            y: pill.y - height - 10
            width: 190
            height: entries.implicitHeight + 12
            radius: 13
            color: root.glass ? "#a614161f" : "#f5181a22"
            border { width: 1; color: "#30ffffff" }

            Column {
                id: entries
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
                Repeater {
                    model: [
                        { label: menu.item.windows ? "New window" : "Open", run: () => root.newWindow(menu.item.key), show: true },
                        { label: menu.item.pinned ? "Remove from dock" : "Keep in dock", run: () => root.pinToggled(menu.item.key), show: !menu.item.fixed },
                        { label: menu.item.windows > 1 ? "Close all windows" : "Close", run: () => root.closed(menu.item.key), show: menu.item.windows > 0 }
                    ].filter(e => e.show)
                    delegate: Rectangle {
                        required property var modelData
                        width: entries.width; height: 30; radius: 8
                        color: over.hovered ? "#0a84ff" : "transparent"
                        Text {
                            anchors { left: parent.left; leftMargin: 11; verticalCenter: parent.verticalCenter }
                            text: modelData.label
                            color: "#f5f5f7"
                            font { family: "Inter"; pixelSize: 13 }
                        }
                        HoverHandler { id: over }
                        TapHandler { onTapped: { const run = modelData.run; run(); menu.close(); } }
                    }
                }
            }
        }
    }
}
