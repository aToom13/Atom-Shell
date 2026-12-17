// Run with the regular shell stopped: CAELESTIA_CHECK_DRAWERS=1 qs -c caelestia -n
// Exercises the real panels. Restores their state after the check.
import QtQuick
import Quickshell
import qs.services

Scope {
    id: root
    property var parts
    property var state
    property var saved
    property var pages: []
    property var cat
    property var catFrames: new Set()
    property var sizes
    property string measuring: ""
    property int failures: 0
    property int tabIndex: 0
    property int sampledFrames: 0
    property real maxFrameTime: 0

    function check(ok, message): void {
        if (!ok) {
            failures++;
            console.error("DRAWER CHECK: " + message);
        }
    }

    function descendants(item): var {
        return [item, ...item.children.flatMap(child => descendants(child))];
    }

    function verifyPages(): void {
        for (const page of pages)
            check(page.loader.status === Loader.Ready && page.loader.item === page.item, "tab content recreated");
    }

    FrameAnimation {
        running: !!root.saved
        onTriggered: {
            root.maxFrameTime = Math.max(root.maxFrameTime, frameTime * 1000);
            if (root.cat?.visible)
                root.catFrames.add(root.cat.currentFrame);
            if (root.measuring) {
                root.sampledFrames++;
                const panel = root.parts.panels[root.measuring];
                const size = root.sizes[root.measuring];
                root.check(panel.width === size.width && panel.height === size.height, root.measuring + " resized during opening");
            }
        }
    }

    Timer {
        id: tabs
        interval: 500
        repeat: true
        onTriggered: {
            root.verifyPages();
            root.state.dashboardTab = ++root.tabIndex % root.pages.length;
            if (root.tabIndex >= root.pages.length * 2)
                stop();
        }
    }

    SequentialAnimation {
        running: true
        PauseAnimation { duration: 1500 }
        ScriptAction {
            script: {
                root.parts = ShellState.componentsForActive();
                root.state = ShellState.forActive();
                root.saved = {dashboard: root.state.dashboard, utilities: root.state.utilities,
                    tab: root.state.dashboardTab, enabled: root.parts.interactionWrapper.enabled};
                root.parts.interactionWrapper.enabled = false;
                const content = root.parts.panels.dashboard.children.find(child => child instanceof Loader).item;
                const items = root.descendants(content);
                root.pages = items.filter(item => item instanceof Loader && content.dashboardTabs.some(tab => item.sourceComponent === tab.component))
                    .map(loader => ({loader, item: loader.item}));
                root.check(root.pages.length === content.dashboardTabs.length && root.pages.length > 0, "missing cached tabs");
                root.verifyPages();
                root.cat = items.find(item => String(item).startsWith("QQuickAnimatedImage"));
                root.state.dashboard = false;
                root.state.utilities = false;
                root.state.dashboardTab = 0;
            }
        }
        PauseAnimation { duration: 800 }
        ScriptAction {
            script: {
                root.sizes = Object.fromEntries(["dashboard", "utilities"].map(name => {
                    const panel = root.parts.panels[name];
                    return [name, {width: panel.width, height: panel.height}];
                }));
                root.measuring = "dashboard";
                root.state.dashboard = true;
            }
        }
        PauseAnimation { duration: 800 }
        ScriptAction { script: { root.measuring = ""; tabs.start(); } }
        PauseAnimation { duration: tabs.interval * root.pages.length * 2 + 500 }
        ScriptAction {
            script: {
                root.verifyPages();
                if (root.cat)
                    root.check(root.catFrames.size > 1, "cat animation frozen");
                root.state.dashboard = false;
            }
        }
        PauseAnimation { duration: 800 }
        ScriptAction {
            script: {
                if (root.cat)
                    root.check(!root.cat.playing, "hidden cat still animating");
                root.measuring = "utilities";
                root.state.utilities = true;
            }
        }
        PauseAnimation { duration: 800 }
        ScriptAction {
            script: {
                root.measuring = "";
                root.check(root.sampledFrames > 10, "no rendered frames sampled");
                root.state.dashboard = root.saved.dashboard;
                root.state.utilities = root.saved.utilities;
                root.state.dashboardTab = root.saved.tab;
                root.parts.interactionWrapper.enabled = root.saved.enabled;
                root.saved = null;
                console.log("DRAWER CHECK: " + (root.failures ? "FAIL " + root.failures : "PASS")
                    + "; " + root.pages.length + " cached tabs; " + root.sampledFrames
                    + " opening frames; max frame time " + Math.round(root.maxFrameTime) + " ms");
            }
        }
    }
}
