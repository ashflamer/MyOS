pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// User settings live in ~/.config/myos/shell.json and apply as soon as the file
// is saved. The graphics tier is written by `myos-tier`.
Singleton {
    readonly property string home: Quickshell.env("HOME")
    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || `${home}/.config`
    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || `${home}/.local/state`

    readonly property alias dock: adapter.dock
    readonly property alias clock: adapter.clock

    readonly property string tier: {
        const word = (Quickshell.env("MYOS_TIER") || tierFile.text()).trim();
        return ["ultra", "balanced", "lite", "potato"].includes(word) ? word : "balanced";
    }
    readonly property bool onHyprland: !!Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
    // Only Hyprland blurs behind panels; elsewhere they are drawn near-opaque.
    readonly property bool glass: tier !== "potato" && onHyprland
    readonly property bool effects: tier === "ultra" || tier === "balanced"

    FileView {
        id: tierFile
        path: `${stateHome}/myos/tier`
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
    FileView {
        path: `${configHome}/myos/shell.json`
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()

        JsonAdapter {
            id: adapter
            property JsonObject dock: JsonObject {
                property list<string> pinned: ["org.gnome.Software", "thunar", "firefox", "kitty", "org.xfce.mousepad", "btop"]
                property bool autohide: true
                property bool magnify: true
                property int iconSize: 50
                property real zoom: 1.75
            }
            property JsonObject clock: JsonObject {
                property bool show: true
                property bool use24h: true
                property bool card: true // false: clock text plain on the wallpaper (iOS style)
                property string position: "top" // top, center, bottom-left, top-right, ...
            }
        }
    }
}
