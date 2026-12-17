pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Caelestia
import qs.utils
import qs.services

Singleton {
    id: root

    property var state: ({ sessions: [], tools: [], settings: {}, events: [], active: null, total: 0 })
    property string day: localDay(new Date())
    property bool followToday: true
    property real now: Date.now() / 1000
    property bool ready: false
    property string error
    property var queue: []
    property var current: null
    property var result: null
    property var displayedEvents: new Set()
    readonly property bool busy: (!!current && current.action !== "sync" && current.action !== "ack") || queue.some(p => p.action !== "sync" && p.action !== "ack")
    readonly property var active: state.active
    readonly property bool showWorkTab: state.settings.showWorkTab ?? true
    readonly property bool focusActive: !!active && active.status === "running" && active.phase === "work"
    readonly property bool muteNotifications: focusActive && !!state.settings.muteNotifications
    readonly property bool muteToasts: focusActive && !!state.settings.muteToasts
    readonly property bool keepAwake: focusActive && !!state.settings.keepAwake
    readonly property real liveDelta: active?.status === "running" ? Math.min(10, Math.max(0, now - (state.now ?? now))) : 0
    readonly property real phaseSeconds: (active?.phase_seconds ?? 0) + liveDelta
    readonly property string helper: Quickshell.shellPath("utils/work_sessions.py")

    signal noteSaved(string noteId, string body)

    function localDay(date: date): string {
        return Qt.formatDate(date, "yyyy-MM-dd");
    }

    function duration(seconds: real): string {
        const value = Math.max(0, Math.floor(seconds));
        const h = Math.floor(value / 3600);
        return (h ? String(h).padStart(2, "0") + ":" : "") + String(Math.floor(value / 60) % 60).padStart(2, "0") + ":" + String(value % 60).padStart(2, "0");
    }

    function clock(timestamp: real): string {
        return Qt.formatDateTime(new Date(timestamp * 1000), "HH:mm");
    }

    function uid(): string {
        return Date.now().toString(36) + Math.random().toString(36).slice(2);
    }

    function request(action: string, payload = {}): void {
        if (action === "sync" && (current || worker.running || queue.length))
            return;
        const item = Object.assign({}, payload, { action, day: root.day });
        if (action === "note")
            queue = queue.filter(p => p.action !== "note" || p.id !== item.id);
        queue = [...queue, item];
        dispatch();
    }

    function dispatch(): void {
        if (current || worker.running || !queue.length)
            return;
        current = queue[0];
        queue = queue.slice(1);
        result = null;
        const command = ["python3", helper, JSON.stringify(current)];
        // ponytail: isolated verification store; production uses the standard XDG state path.
        const testState = Quickshell.env("ATOM_WORK_TEST_STATE");
        worker.exec(testState ? ["env", "XDG_STATE_HOME=" + testState, ...command] : command);
    }

    function setOption(key: string, value: bool): void {
        const settings = {};
        settings[key] = value;
        request("settings", { settings });
    }

    function selectDay(value: string): void {
        followToday = value === localDay(new Date());
        day = value;
        request("sync");
    }

    function notifyEvents(): void {
        const ids = [];
        for (const event of state.events) {
            ids.push(event.id);
            if (displayedEvents.has(event.id))
                continue;
            displayedEvents.add(event.id);
            if (state.settings.remindersBypass || (!Notifs.dnd && !muteToasts && !GameMode.muteToasts))
                Toaster.toast("Çalışma", event.message.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"), "timer");
        }
        if (ids.length)
            request("ack", { ids });
    }

    Component.onCompleted: request("sync")

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            root.now = Date.now() / 1000;
            if (root.followToday && root.day !== root.localDay(new Date()))
                root.selectDay(root.localDay(new Date()));
        }
    }

    Timer {
        interval: root.active || root.state.tools.some(t => t.status === "running") ? 3000 : 15000
        running: true
        repeat: true
        onTriggered: root.request("sync")
    }

    Process {
        id: worker
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.result = JSON.parse(text); }
                catch (failure) { root.result = { ok: false, error: String(failure) }; }
            }
        }
        stderr: StdioCollector {}
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0 && root.result?.ok) {
                root.state = root.result;
                root.ready = true;
                if (root.current.action !== "sync" && root.current.action !== "ack")
                    root.error = "";
                if (root.current.action === "note")
                    root.noteSaved(root.current.id, root.current.body);
                if (root.state.day !== root.day)
                    root.queue = [...root.queue, { action: "sync", day: root.day }];
                root.notifyEvents();
            } else {
                root.error = root.result?.error || "Çalışma kayıtlarına erişilemiyor (" + exitCode + ").";
            }
            root.current = null;
            Qt.callLater(root.dispatch);
        }
    }

    IpcHandler {
        target: "work"
        function status(): string { return JSON.stringify({ ready: root.ready, error: root.error, busy: root.busy, state: root.state }); }
        function policies(): string {
            return JSON.stringify({ muted: root.muteNotifications, toastsMuted: root.muteToasts,
                keepAwake: root.keepAwake, dnd: Notifs.dnd, popup: Notifs.shouldShowPopup(),
                criticalPopup: Notifs.shouldShowPopup(NotificationUrgency.Critical),
                effectiveIdle: IdleInhibitor.effectiveEnabled, manualIdle: IdleInhibitor.enabled, gameMode: GameMode.enabled });
        }
        function action(request: string): void {
            try {
                const payload = JSON.parse(request);
                if (payload.action)
                    root.request(payload.action, payload);
            } catch (failure) { root.error = "Geçersiz çalışma isteği."; }
        }
    }
}
