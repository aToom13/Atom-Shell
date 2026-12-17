#!/usr/bin/env python3
"""Exercise the real QML controls against a disposable journal in a Wayland session."""
import os
from pathlib import Path
import subprocess
import tempfile


QML = r'''import QtQuick
import Quickshell
import Caelestia
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.dashboard as Dashboard

ShellRoot {
    id: test
    settings.watchFiles: false
    property int stage: 0
    property var work: null
    property int checkedTab: 0
    property string sessionId
    property string savedNoteId
    property int ticks: 0
    property var cachedSessionRow
    property var cachedNoteRow
    property real pollStarted: 0
    property int pollFrames: 0
    property bool reminderChecked: false
    function check(value, message) { if (!value) throw new Error(message); }
    function find(item, name) {
        if (item.objectName === name) return item;
        for (const child of item.children ?? []) { const result = find(child, name); if (result) return result; }
        return null;
    }
    function scan(item) {
        check(Number.isFinite(item.width) && Number.isFinite(item.height), "Invalid geometry " + item);
        for (const child of item.children ?? []) scan(child);
    }
    function step() {
        try {
            if (++ticks > 100) throw new Error("UI test timed out: " + stage + " " + WorkService.error);
            if (!WorkService.ready || WorkService.busy) return;
            check(!WorkService.error, WorkService.error);
            if (!work) {
                work = find(window.contentItem, "workDashboard");
                if (!work || dashboard.workTabIndex < 0) return;
                dashboard.screenState.dashboardTab = dashboard.workTabIndex;
                return;
            }
            check(dashboard.width > 300 && dashboard.height > 100, "Dashboard collapsed");
            const title = find(work, "workTitle"), button = find(work, "workStartPause"), note = find(work, "workNote");
            check(title && button && note, "Missing controls");
            if (stage === 0) {
                check(!WorkService.active && button.disabled, "Empty title must disable start");
                title.text = "Java UI verification";
                stage++;
            } else if (stage === 1) {
                check(!button.disabled, "Start must be enabled for valid title");
                button.clicked(); stage++;
            } else if (stage === 2) {
                check(WorkService.active?.status === "running", "Start button failed");
                check(WorkService.muteNotifications && WorkService.muteToasts, "Focus policies inactive");
                sessionId = WorkService.active.id;
                work.selectSession(sessionId);
                note.forceActiveFocus();
                note.text = "Türkçe not: ArrayList <T>\nException soruları.";
                stage++;
            } else if (stage === 3) {
                if (work.saveStatus !== "Kaydedildi") return;
                check(work.selected.notes.length === 1, "Autosaved note missing");
                if (!pollStarted) {
                    cachedSessionRow = find(work, "workSessionRow");
                    cachedNoteRow = find(work, "workNoteRow");
                    pollStarted = Date.now();
                    return;
                }
                if (Date.now() - pollStarted < 4500) return;
                check(find(work, "workSessionRow") === cachedSessionRow && find(work, "workNoteRow") === cachedNoteRow, "Polling recreated rows");
                check(pollFrames > 0, "No polling frames inspected");
                savedNoteId = work.selected.notes[0].id;
                button.clicked(); stage++;
            } else if (stage === 4) {
                check(WorkService.active.status === "paused", "Pause button failed");
                check(!WorkService.muteNotifications && !WorkService.keepAwake, "Pause did not release focus policies");
                work.editNote(work.selected.notes[0]);
                note.text = "Düzenlenmiş not\n" + "Uzun not satırı.\n".repeat(25);
                work.flushNote();
                stage++;
            } else if (stage === 5) {
                check(work.selected.notes.length === 1 && work.selected.notes[0].id === savedNoteId, "Editing duplicated note");
                check(work.selected.notes[0].body.startsWith("Düzenlenmiş"), "Note edit failed");
                button.clicked(); stage++;
            } else if (stage === 6) {
                check(WorkService.active.status === "running", "Resume button failed");
                find(work, "workFinish").clicked(); stage++;
            } else if (stage === 7) {
                check(!WorkService.active && work.selected.status === "finished", "Finish button failed");
                check(work.selected.segments.length === 2, "Pause gap lost");
                work.toolsVisible = true;
                WorkService.request("tool_start", {kind:"stopwatch",title:"UI stopwatch"}); stage++;
            } else if (stage === 8) {
                check(WorkService.state.tools.length === 1, "Tool missing");
                WorkService.request("tool_pause", {id:WorkService.state.tools[0].id}); stage++;
            } else if (stage === 9) {
                check(WorkService.state.tools[0].status === "paused", "Tool pause failed");
                WorkService.request("tool_resume", {id:WorkService.state.tools[0].id}); stage++;
            } else if (stage === 10) {
                WorkService.request("tool_remove", {id:WorkService.state.tools[0].id}); stage++;
            } else if (stage === 11) {
                if (!reminderChecked) {
                    if (!WorkService.state.tools.length) {
                        WorkService.request("tool_start", {kind:"reminder",title:"UI reminder",due:Date.now()/1000+2});
                        return;
                    }
                    if (WorkService.state.tools[0].status !== "done" || WorkService.state.events.length) return;
                    check(Toaster.toasts.some(t => t.title === "Çalışma" && t.message.indexOf("UI reminder") >= 0), "Reminder did not reach toaster");
                    WorkService.request("tool_remove", {id:WorkService.state.tools[0].id});
                    reminderChecked = true;
                    return;
                }
                check(!WorkService.state.tools.length, "Tool remove failed");
                work.toolsVisible = false;
                work.width = 600;
                stage++;
            } else if (stage === 12) {
                check(work.compact, "Narrow layout failed");
                scan(work);
                work.moveDay(-1); stage++;
            } else if (stage === 13) {
                check(!WorkService.state.sessions.length && !work.selected, "Previous day selection failed");
                work.moveDay(1); stage++;
            } else if (stage === 14) {
                check(work.selected?.notes[0].body.startsWith("Düzenlenmiş"), "Restored daily note missing");
                dashboard.screenState.dashboardTab = checkedTab++; stage++;
            } else {
                if (checkedTab <= dashboard.workTabIndex) {
                    dashboard.screenState.dashboardTab = checkedTab++; return;
                }
                check(dashboard.workSelected, "Work tab did not restore");
                console.log("WORK_UI_PASS: start, pause, resume, finish, autosave, edit, long notes, policies, tools, narrow layout, day navigation, all dashboard tabs, stable polling");
                Qt.quit();
            }
        } catch (error) { console.error("WORK_UI_FAIL " + error); Qt.quit(); }
    }
    FrameAnimation {
        running: test.stage === 3 && test.pollStarted > 0
        onTriggered: {
            if (WorkService.current?.action === "sync") {
                test.pollFrames++;
                if (WorkService.busy || test.find(work, "workStartPause").disabled || test.find(work, "workFinish").disabled) {
                    console.error("WORK_UI_FAIL Polling flickered action buttons");
                    Qt.quit();
                }
            }
        }
    }
    FloatingWindow {
        id: window
        visible: true
        title: "Atom Work verification"
        implicitWidth: 1140
        implicitHeight: 820
        color: Colours.palette.m3surface
        contentItem.Config.screen: screen?.name ?? ""
        contentItem.Tokens.screen: screen?.name ?? ""
        Dashboard.Wrapper {
            id: dashboard
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            screenState: ScreenState { modelData: window.screen; dashboard: true }
        }
    }
    Timer { interval: 250; repeat: true; running: true; onTriggered: test.step() }
}'''


def main():
    shell = Path(__file__).resolve().parent.parent
    with tempfile.TemporaryDirectory(prefix="atom-work-ui-") as state:
        handle, filename = tempfile.mkstemp(prefix="WorkCheck", suffix=".qml", dir=shell)
        try:
            with os.fdopen(handle, "w") as stream:
                stream.write(QML)
            result = subprocess.run(["qs", "--no-color", "-p", filename], env=os.environ | {"ATOM_WORK_TEST_STATE": state},
                                    capture_output=True, text=True, timeout=40)
            output = result.stdout + result.stderr
            live = output.split("WORK_UI_PASS")[0]
            assert result.returncode == 0 and "WORK_UI_PASS" in output, output
            assert not any(error in live for error in ("WORK_UI_FAIL", "TypeError", "ReferenceError", "Binding loop", "Cannot assign", "Unable to assign", "is not a type", "Failed to load", "Required property")), output
            print(next(line.strip() for line in output.splitlines() if "WORK_UI_PASS" in line))
        finally:
            Path(filename).unlink(missing_ok=True)


if __name__ == "__main__":
    main()
