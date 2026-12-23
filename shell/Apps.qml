pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland

// Matches open windows to installed applications.
Singleton {
    id: root

    readonly property var windows: ToplevelManager.toplevels.values
    // Desktop files load in the background; reading this makes lookups re-run.
    readonly property int installed: DesktopEntries.applications.values.length

    // Most recently used first.
    property var recent: []
    Connections {
        target: ToplevelManager
        function onActiveToplevelChanged() {
            const w = ToplevelManager.activeToplevel;
            if (w) root.recent = [w, ...root.recent.filter(r => r && r !== w)];
        }
    }

    function entryFor(id) {
        return DesktopEntries.byId(id) ?? DesktopEntries.heuristicLookup(id);
    }
    function icon(name) {
        return name?.startsWith("/") ? `file://${name}` : Quickshell.iconPath(name || "application-x-executable", "application-x-executable");
    }
    function launch(id) {
        const entry = entryFor(id);
        if (!entry) return;
        if (entry.runInTerminal) Quickshell.execDetached(["kitty", ...entry.command]);
        else entry.execute();
    }
    function describe(w) {
        const entry = entryFor(w.appId);
        return { window: w, title: w.title, app: entry?.name ?? w.appId, icon: icon(entry?.icon ?? w.appId) };
    }
    // Windows for the switcher: used ones in order of use, then the rest.
    function byRecency() {
        const open = windows.slice();
        const used = recent.filter(w => open.includes(w));
        return used.concat(open.filter(w => !used.includes(w)));
    }
}
