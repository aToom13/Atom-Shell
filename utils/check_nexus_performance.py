#!/usr/bin/env python3
"""Run in a Wayland session: python3 utils/check_nexus_performance.py."""
import os
from pathlib import Path
import subprocess
import tempfile

shell = Path(__file__).resolve().parent.parent
qml = r'''import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import qs.modules.nexus as Nexus

ShellRoot {
    id: root
    settings.watchFiles: false
    property var page
    property var rows: []
    property var gaps: []
    property double previous: 0
    property double started: 0
    property int queryStep: 0
    property int stage: 0
    readonly property var queries: ["p", "pe", "pen", "penc", "pence", "pencer", "pencere", "", "s", "su", "sup", "supe", "super", "super t", "", "ses"]

    function check(condition, message) {
        if (!condition) throw new Error(message);
    }
    function findAll(item, predicate) {
        let found = predicate(item) ? [item] : [];
        for (const child of item.children ?? []) found = found.concat(findAll(child, predicate));
        return found;
    }
    function run() {
        try {
            const nav = findAll(nexus, item => item.pageIndices !== undefined)[0];
            const search = findAll(nexus, item => item.clearIcon !== undefined)[0];
            if (stage === 0) {
                page = findAll(nexus, item => item.resultCount !== undefined)[0];
                check(page && page.totalCount > 50, "Shortcut page not loaded");
                rows = findAll(page, item => item.bindings !== undefined && item.custom !== undefined);
                check(rows.length === page.totalCount, "Shortcut delegates missing");
                search.text = "AUDIO";
            } else if (stage === 1) {
                check(nav.pageIndices.length === 1 && nav.pageIndices[0] === 4, "Title search / original page index");
                check(nav.normalize("İıŞĞÜÖÇ") === "iisguoc", "Turkish normalization");
                search.text = "wallpaper fonts";
            } else if (stage === 2) {
                check(nav.pageIndices.length === 1 && nav.pageIndices[0] === 0, "Description / multiple terms");
                search.text = "xyzzynothingmatches";
            } else if (stage === 3) {
                check(nav.pageIndices.length === 0, "Empty settings results");
                search.clear();
                page.query = "Win+T";
            } else if (stage === 4) {
                check(nav.pageIndices.length === Nexus.PageRegistry.pages.length, "Clear settings search");
                check(Math.abs(nav.contentY + nav.topMargin) < 1, "Search must reset sidebar scroll");
                check(page.resultCount === 1 && rows.filter(row => row.visible).length === 1, "Shortcut filtering");
                page.category = "windows";
            } else if (stage === 5) {
                check(page.resultCount === 0 && rows.every(row => !row.visible), "Category filtering");
                page.category = "";
                page.query = "";
            } else if (stage === 6) {
                check(rows.every(row => row.visible), "Clearing shortcut filters");
                const f = page.flickable;
                check(f.clip && !f.layer.enabled, "Settings must clip without a mask layer");
                f.contentY = -f.topMargin;
                f.flick(0, -1000);
            } else if (stage === 7) {
                const f = page.flickable;
                check(f.contentY > 0, "Native scrolling failed");
                f.cancelFlick();
                f.ScrollBar.vertical.position = 1 - f.ScrollBar.vertical.size;
            } else if (stage === 8) {
                const f = page.flickable;
                check(Math.abs(f.contentY - (f.contentHeight + f.bottomMargin - f.height)) < 2, "Scrollbar cannot reach bottom");
                f.contentY = -f.topMargin;
                started = Date.now(); previous = started; frames.running = true; typing.running = true;
                return;
            }
            stage++;
            steps.restart();
        } catch (error) {
            console.error("NEXUS_CHECK_FAIL " + error);
            Qt.quit();
        }
    }

    FloatingWindow {
        id: window
        visible: true
        title: "Atom Shell verification"
        implicitWidth: 1100
        implicitHeight: 800
        color: "#202020"
        contentItem.Config.screen: screen.name
        contentItem.Tokens.screen: screen.name
        Nexus.Nexus {
            id: nexus
            anchors.fill: parent
            nState.screen: window.screen
            nState.isWindow: true
            nState.currentPageIdx: Nexus.PageRegistry.shortcutsPageIndex
        }
    }
    Timer { interval: 2500; running: true; onTriggered: root.run() }
    Timer { id: steps; interval: 180; onTriggered: root.run() }
    Timer {
        id: typing
        interval: 80
        repeat: true
        onTriggered: root.page.query = root.queries[root.queryStep++ % root.queries.length]
    }
    FrameAnimation {
        id: frames
        onTriggered: {
            const now = Date.now();
            root.gaps.push(now - root.previous); root.previous = now;
            if (now - root.started < 4000) return;
            running = false; typing.stop();
            try {
                const current = root.findAll(root.page, item => item.bindings !== undefined && item.custom !== undefined);
                root.check(current.length === root.rows.length && current.every((row, index) => row === root.rows[index]), "Search recreated delegates");
                root.check(root.rows.filter(row => row.visible).length === root.page.resultCount, "Visible result count");
                const sorted = root.gaps.slice().sort((a, b) => a - b);
                console.log("NEXUS_CHECK_PASS " + JSON.stringify({frames: sorted.length, p95_ms: sorted[Math.floor(sorted.length * 0.95)], max_ms: sorted[sorted.length - 1]}));
            } catch (error) { console.error("NEXUS_CHECK_FAIL " + error); }
            Qt.quit();
        }
    }
}'''

subprocess.run(["hyprctl", "eval", 'return hl.window_rule({match={title="^Atom Shell verification$"},workspace="3 silent",float=true})'], check=True, capture_output=True)

handle, filename = tempfile.mkstemp(prefix="NexusCheck", suffix=".qml", dir=shell)
try:
    with os.fdopen(handle, "w") as stream:
        stream.write(qml)
    result = subprocess.run(["qs", "--no-color", "-p", filename], capture_output=True, text=True, timeout=25)
    output = result.stdout + result.stderr
    # Qt can log token teardown warnings after Qt.quit(); inspect the live test only.
    live = output.split("NEXUS_CHECK_PASS")[0]
    assert result.returncode == 0 and "NEXUS_CHECK_PASS" in output, output
    assert not any(error in live for error in ("NEXUS_CHECK_FAIL", "TypeError", "ReferenceError", "Binding loop", "Cannot assign", "Unable to assign", "is not a type")), output
    print(next(line.strip() for line in output.splitlines() if "NEXUS_CHECK_PASS" in line))
finally:
    Path(filename).unlink(missing_ok=True)
