import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// Opened by Super+Tab / Alt+Tab. The Hyprland config sends `commit` when the
// modifier is released. `toggle` opens it without a held key (touchpad gesture).
Scope {
    id: root

    property bool open: false
    property var items: []
    property int index: 0
    property var picked: null

    function show() {
        const windows = Apps.byRecency();
        if (!windows.length) return false;
        items = windows.map(w => Apps.describe(w));
        index = 0;
        open = true;
        return true;
    }
    function step(by) {
        if (!open && !show()) return;
        index = (index + by + items.length) % items.length;
        // A quick tap switches at once, without flashing the overlay.
        if (!loader.active) delay.restart();
    }
    function commit() {
        picked = open ? items[index]?.window ?? null : null;
        close();
        if (picked) handOver.restart();
    }
    function close() {
        delay.stop();
        open = false;
        loader.active = false;
        items = [];
    }

    // Hyprland ignores focus changes while the overlay holds the keyboard, so the
    // window is activated once the overlay is gone.
    Timer { id: handOver; interval: 25; onTriggered: root.picked?.activate() }
    Timer { id: delay; interval: 90; onTriggered: loader.active = root.open }

    GlobalShortcut { appid: "myos"; name: "switcher-next";   description: "Next window";       onPressed: root.step(1) }
    GlobalShortcut { appid: "myos"; name: "switcher-prev";   description: "Previous window";   onPressed: root.step(-1) }
    GlobalShortcut { appid: "myos"; name: "switcher-commit"; description: "Switch to window";  onPressed: root.commit() }
    GlobalShortcut {
        appid: "myos"; name: "switcher-toggle"; description: "Show all windows in 3D"
        onPressed: if (root.open) root.close(); else if (root.show()) loader.active = true
    }

    LazyLoader {
        id: loader
        PanelWindow {
            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
            color: "transparent"
            WlrLayershell.namespace: "myos-switcher"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }

            SwitcherView {
                anchors.fill: parent
                focus: true
                items: root.items
                index: root.index
                glass: Settings.glass
                effects: Settings.effects
                preview: Settings.tier === "potato" ? null : preview
                onMoveTo: i => root.index = i
                onPicked: i => { root.index = i; root.commit(); }
                onDismissed: root.close()
                Keys.onEscapePressed: root.close()
                Keys.onReturnPressed: root.commit()
                Keys.onRightPressed: root.step(1)
                Keys.onLeftPressed: root.step(-1)
            }
            Component {
                id: preview
                Item {
                    readonly property bool ready: view.hasContent
                    ScreencopyView {
                        id: view
                        anchors.centerIn: parent
                        captureSource: parent.parent.window
                        constraintSize: Qt.size(parent.width, parent.height)
                        live: Settings.tier === "ultra"
                    }
                }
            }
        }
    }
}
