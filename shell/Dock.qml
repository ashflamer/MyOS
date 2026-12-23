import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

PanelWindow {
    id: panel

    required property var modelData
    screen: modelData
    color: "transparent"
    WlrLayershell.namespace: "myos-dock"
    WlrLayershell.layer: WlrLayer.Top
    exclusiveZone: Settings.dock.autohide ? 0 : Settings.dock.iconSize + 34
    anchors { left: true; right: true; bottom: true }
    implicitHeight: Math.ceil(Settings.dock.iconSize * Settings.dock.zoom) + 190
    mask: Region { item: view.hitArea }

    readonly property bool desktopEmpty: {
        if (Settings.onHyprland)
            return (Hyprland.monitorFor(screen)?.activeWorkspace?.toplevels.values.length ?? 0) === 0;
        return !Apps.windows.some(w => !w.minimized && w.screens.includes(screen));
    }

    readonly property var groups: {
        Apps.installed;
        const map = new Map();
        for (const id of Settings.dock.pinned) {
            const entry = Apps.entryFor(id);
            if (entry) map.set(entry.id, { entry, windows: [], pinned: true });
        }
        for (const w of Apps.windows) {
            if (!w.appId) continue;
            const entry = Apps.entryFor(w.appId);
            const key = entry?.id ?? w.appId;
            if (!map.has(key)) map.set(key, { entry, windows: [], pinned: false });
            map.get(key).windows.push(w);
        }
        return map;
    }

    DockView {
        id: view
        anchors.fill: parent
        glass: Settings.glass
        magnify: Settings.dock.magnify && Settings.tier !== "potato"
        iconSize: Settings.dock.iconSize
        zoom: Settings.dock.zoom
        wanted: !Settings.dock.autohide || panel.desktopEmpty

        items: {
            const out = [{ key: ":launchpad", name: "Launchpad", icon: Apps.icon("launchpad"), windows: 0, fixed: true }];
            for (const [key, g] of panel.groups)
                out.push({
                    key: key,
                    name: g.entry?.name ?? key,
                    icon: Apps.icon(g.entry?.icon ?? key),
                    windows: g.windows.length,
                    active: g.windows.some(w => w.activated),
                    pinned: g.pinned
                });
            out.push({ key: ":separator", separator: true });
            out.push({ key: ":trash", name: "Trash", icon: Apps.icon("user-trash"), windows: 0, fixed: true });
            return out;
        }

        onActivated: key => {
            const windows = panel.groups.get(key)?.windows ?? [];
            const current = windows.findIndex(w => w.activated);
            if (!windows.length) newWindow(key);
            else if (current < 0) (Apps.recent.find(w => windows.includes(w)) ?? windows[0]).activate();
            else if (windows.length > 1) windows[(current + 1) % windows.length].activate();
            else windows[0].minimized = true;
        }
        onNewWindow: key => {
            if (key === ":launchpad") Quickshell.execDetached(["myos-menu", "launchpad"]);
            else if (key === ":trash") Quickshell.execDetached(["thunar", "trash:///"]);
            else Apps.launch(key);
        }
        onClosed: key => (panel.groups.get(key)?.windows ?? []).slice().forEach(w => w.close())
        onPinToggled: key => {
            const pinned = Settings.dock.pinned.map(id => Apps.entryFor(id)?.id ?? id);
            Settings.dock.pinned = pinned.includes(key) ? pinned.filter(id => id !== key) : [...pinned, key];
        }
    }
}
