import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    required property var modelData
    readonly property string place: Settings.clock.position

    screen: modelData
    visible: Settings.clock.show
    color: "transparent"
    WlrLayershell.namespace: "myos-clock"
    WlrLayershell.layer: WlrLayer.Bottom // above the wallpaper, below windows
    exclusiveZone: 0
    mask: Region {} // clicks go through
    anchors {
        top: place.includes("top")
        bottom: place.includes("bottom")
        left: place.includes("left")
        right: place.includes("right")
    }
    margins { top: 56; bottom: 110; left: 40; right: 40 }
    implicitWidth: view.implicitWidth
    implicitHeight: view.implicitHeight

    SystemClock { id: clock; precision: SystemClock.Minutes }
    ClockView {
        id: view
        anchors.fill: parent
        now: clock.date
        use24h: Settings.clock.use24h
        card: Settings.clock.card
        glass: Settings.glass
        effects: Settings.effects
    }
}
