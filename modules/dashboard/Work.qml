pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Templates as T
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root
    required property ScreenState screenState
    property bool toolsVisible: false
    property string selectedId: ""
    property string noteId: ""
    property string noteSession: ""
    property string savedBody: ""
    property string nameDraft: ""
    property string saveStatus: ""
    property bool loadingNote: false
    property string mode: "free"
    readonly property var selected: WorkService.state.sessions.find(s => s.id === selectedId) ?? null
    readonly property bool compact: width < 820
    readonly property bool editing: titleField.activeFocus || noteEditor.activeFocus || toolTitle.activeFocus || renameField.activeFocus || minutesField.activeFocus || restField.activeFocus || toolMinutes.activeFocus || reminderTime.activeFocus
    onSelectedChanged: if (!renameField.activeFocus) nameDraft = selected?.title ?? ""

    objectName: "workDashboard"
    implicitWidth: Math.max(320, Math.min(1080 * Config.appearance.font.scale, (screenState.modelData?.width ?? 1920) - 120))
    implicitHeight: Math.max(380, Math.min(640 * Config.appearance.font.scale, (screenState.modelData?.height ?? 1080) - 240))

    function selectSession(id: string): void {
        flushNote();
        selectedId = id;
        newNote();
    }

    function newNote(): void {
        loadingNote = true;
        noteId = WorkService.uid();
        noteSession = selectedId;
        noteEditor.text = "";
        savedBody = "";
        saveStatus = "";
        loadingNote = false;
    }

    function editNote(note): void {
        flushNote();
        loadingNote = true;
        noteId = note.id;
        noteSession = selectedId;
        noteEditor.text = note.body;
        savedBody = note.body;
        saveStatus = "Kaydedildi";
        loadingNote = false;
        noteEditor.forceActiveFocus();
    }

    function flushNote(): void {
        saveTimer.stop();
        if (noteSession && noteEditor.text.trim() && noteEditor.text !== savedBody) {
            saveStatus = "Kaydediliyor…";
            WorkService.request("note", { session: noteSession, id: noteId, body: noteEditor.text });
        }
    }

    function moveDay(offset: int): void {
        flushNote();
        const date = new Date(WorkService.day + "T12:00:00");
        date.setDate(date.getDate() + offset);
        WorkService.selectDay(WorkService.localDay(date));
    }

    onVisibleChanged: if (!visible) flushNote()
    Connections {
        target: root.screenState
        function onDashboardChanged(): void { if (!root.screenState.dashboard) root.flushNote(); }
    }
    Connections {
        target: WorkService
        function onStateChanged(): void {
            if (!root.selected) {
                root.selectedId = WorkService.state.sessions.find(s => s.id === WorkService.active?.id)?.id ?? WorkService.state.sessions[0]?.id ?? "";
                root.newNote();
            }
        }
        function onNoteSaved(id: string, body: string): void {
            if (id === root.noteId) {
                root.savedBody = body;
                root.saveStatus = noteEditor.text === body ? "Kaydedildi" : "Kaydedilmemiş değişiklik";
            }
        }
    }
    Timer { id: saveTimer; interval: 500; onTriggered: root.flushNote() }
    Shortcut {
        sequence: "Escape"
        enabled: root.visible && root.screenState.dashboard
        onActivated: { root.flushNote(); root.screenState.dashboard = false; }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small
            IconButton { icon: "chevron_left"; type: IconButton.Text; Accessible.name: "Önceki gün"; onClicked: root.moveDay(-1) }
            StyledText {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: new Date(WorkService.day + "T12:00:00").toLocaleDateString(Qt.locale("tr_TR"), "d MMMM yyyy · dddd")
                font: Tokens.font.title.medium
                elide: Text.ElideRight
            }
            IconButton { icon: "chevron_right"; type: IconButton.Text; Accessible.name: "Sonraki gün"; onClicked: root.moveDay(1) }
            TextButton { text: "Bugün"; type: ButtonBase.Text; onClicked: WorkService.selectDay(WorkService.localDay(new Date())) }
            StyledText { visible: !root.compact; text: "Toplam  " + WorkService.duration(WorkService.state.total); color: Colours.palette.m3primary; font: Tokens.font.title.small }
        }

        StyledText { visible: root.compact; text: "Toplam  " + WorkService.duration(WorkService.state.total); color: Colours.palette.m3primary }

        RowLayout {
            TextButton { text: "Günlük"; type: ButtonBase.Tonal; checked: !root.toolsVisible; onClicked: root.toolsVisible = false }
            TextButton { text: "Zaman araçları"; type: ButtonBase.Tonal; checked: root.toolsVisible; onClicked: { root.flushNote(); root.toolsVisible = true; } }
            Item { Layout.fillWidth: true }
            StyledText { text: !WorkService.ready ? "Kayıtlar yükleniyor…" : WorkService.busy ? "Kaydediliyor…" : "Yerel kayıt"; color: Colours.palette.m3onSurfaceVariant; font: Tokens.font.body.small }
            IconButton { icon: "close"; type: IconButton.Text; Accessible.name: "Çalışma panelini kapat"; onClicked: { root.flushNote(); root.screenState.dashboard = false; } }
        }

        StyledText {
            Layout.fillWidth: true
            visible: !!WorkService.error
            text: WorkService.error
            color: Colours.palette.m3error
            wrapMode: Text.Wrap
            Accessible.role: Accessible.AlertMessage
        }

        Flickable {
            id: bodyFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: body.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: StyledScrollBar { flickable: bodyFlick }

            GridLayout {
                id: body
                width: parent.width
                columns: root.compact ? 1 : 2
                columnSpacing: Tokens.spacing.medium
                rowSpacing: Tokens.spacing.medium

                Panel {
                    Layout.preferredWidth: root.compact ? body.width : 270 * Config.appearance.font.scale
                    Layout.fillWidth: root.compact
                    Layout.alignment: Qt.AlignTop
                    implicitHeight: sessionControls.implicitHeight + Tokens.padding.large * 2
                    visible: !root.toolsVisible

                    ColumnLayout {
                        id: sessionControls
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.large
                        spacing: Tokens.spacing.small

                        SectionLabel { text: "ÇALIŞMA OTURUMU" }
                        StyledTextField {
                            id: titleField
                            objectName: "workTitle"
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            visible: !WorkService.active
                            placeholderText: "Ne üzerine çalışıyorsun?"
                            maximumLength: 200
                            Accessible.name: "Çalışma adı"
                            onAccepted: startButton.clicked()
                        }
                        StyledText {
                            Layout.fillWidth: true
                            visible: !!WorkService.active
                            text: WorkService.active?.title ?? ""
                            font: Tokens.font.title.large
                            wrapMode: Text.Wrap
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.extraSmall
                            visible: !WorkService.active
                            Repeater {
                                model: [{ id: "free", label: "Serbest" }, { id: "focus", label: "Hedef" }, { id: "pomodoro", label: "Pomodoro" }]
                                TextButton {
                                    required property var modelData
                                    text: modelData.label
                                    type: ButtonBase.Tonal
                                    horizontalPadding: Tokens.padding.extraSmall
                                    font: Tokens.font.label.medium
                                    checked: root.mode === modelData.id
                                    onClicked: root.mode = modelData.id
                                }
                            }
                        }
                        RowLayout {
                            visible: !WorkService.active && root.mode !== "free"
                            Layout.fillWidth: true
                            StyledTextField {
                                id: minutesField
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                text: "25"
                                placeholderText: "Odak dk"
                                Accessible.name: "Odak süresi, dakika"
                                validator: IntValidator { bottom: 1; top: 1440 }
                                inputMethodHints: Qt.ImhDigitsOnly
                            }
                            StyledTextField {
                                id: restField
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                visible: root.mode === "pomodoro"
                                text: "5"
                                placeholderText: "Mola dk"
                                Accessible.name: "Mola süresi, dakika"
                                validator: IntValidator { bottom: 1; top: 120 }
                                inputMethodHints: Qt.ImhDigitsOnly
                            }
                        }
                        RowLayout {
                            visible: !WorkService.active && root.mode !== "free"
                            TextButton { text: "25 / 5"; type: ButtonBase.Text; onClicked: { minutesField.text = "25"; restField.text = "5"; } }
                            TextButton { text: "50 / 10"; type: ButtonBase.Text; onClicked: { minutesField.text = "50"; restField.text = "10"; } }
                        }
                        StyledText {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: {
                                const a = WorkService.active;
                                if (!a) return "00:00";
                                const limit = a.phase === "break" ? a.rest : a.target;
                                return WorkService.duration(a.mode === "free" ? WorkService.phaseSeconds : Math.max(0, limit - WorkService.phaseSeconds));
                            }
                            font: Tokens.font.headline.large
                            color: Colours.palette.m3primary
                            Accessible.name: "Oturum süresi " + text
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: !WorkService.active ? "Hazır olduğunda başlat" : (WorkService.active.phase === "break" ? "Mola" : "Odak") + (WorkService.active.status === "paused" ? " · Duraklatıldı" : " · Sürüyor")
                            horizontalAlignment: Text.AlignHCenter
                            color: Colours.palette.m3onSurfaceVariant
                        }
                        StyledText {
                            Layout.fillWidth: true
                            visible: !!WorkService.active?.reason
                            text: WorkService.active?.reason ?? ""
                            wrapMode: Text.Wrap
                            color: Colours.palette.m3onSurfaceVariant
                        }
                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            IconTextButton {
                                id: startButton
                                objectName: "workStartPause"
                                text: !WorkService.active ? "Başlat" : WorkService.active.status === "running" ? "Duraklat" : "Devam et"
                                icon: WorkService.active?.status === "running" ? "pause" : "play_arrow"
                                disabled: !WorkService.ready || WorkService.busy || (!WorkService.active && (!titleField.text.trim() || (root.mode !== "free" && (!minutesField.acceptableInput || !restField.acceptableInput))))
                                onClicked: {
                                    if (disabled) return;
                                    if (WorkService.active) WorkService.request(WorkService.active.status === "running" ? "pause" : "resume");
                                    else {
                                        root.flushNote();
                                        WorkService.day = WorkService.localDay(new Date());
                                        root.selectedId = "";
                                        WorkService.request("start", { title: titleField.text, mode: root.mode, minutes: Number(minutesField.text), rest: Number(restField.text) });
                                    }
                                }
                            }
                            IconButton {
                                objectName: "workFinish"
                                visible: !!WorkService.active
                                icon: "stop"
                                type: IconButton.Tonal
                                disabled: WorkService.busy
                                Accessible.name: "Oturumu bitir"
                                onClicked: { root.flushNote(); WorkService.request("finish"); }
                            }
                        }
                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Colours.palette.m3outlineVariant }
                        Repeater {
                            model: [{ key: "muteNotifications", label: "Bildirimleri sustur" }, { key: "muteToasts", label: "Shell mesajlarını sustur" }, { key: "keepAwake", label: "Ekranı açık tut" }, { key: "remindersBypass", label: "Hatırlatıcıları yine göster" }]
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                StyledText { Layout.fillWidth: true; text: parent.modelData.label; font: Tokens.font.body.small; wrapMode: Text.Wrap }
                                StyledSwitch {
                                    checked: !!WorkService.state.settings[parent.modelData.key]
                                    disabled: !WorkService.ready
                                    Accessible.name: parent.modelData.label
                                    onToggled: WorkService.setOption(parent.modelData.key, checked)
                                }
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.alignment: Qt.AlignTop
                    spacing: Tokens.spacing.medium
                    visible: !root.toolsVisible

                    Panel {
                        Layout.fillWidth: true
                        implicitHeight: timelineContent.implicitHeight + Tokens.padding.large * 2
                        ColumnLayout {
                            id: timelineContent
                            anchors.fill: parent
                            anchors.margins: Tokens.padding.large
                            spacing: Tokens.spacing.small
                            SectionLabel { text: "24 SAATLİK ÇALIŞMA ÇİZELGESİ" }
                            RowLayout {
                                Layout.fillWidth: true
                                Item { Layout.preferredWidth: 112 * Config.appearance.font.scale }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Repeater {
                                        model: 7
                                        StyledText {
                                            required property int index
                                            Layout.fillWidth: index !== 6
                                            text: String(index * 4).padStart(2, "0")
                                            font: Tokens.font.body.small
                                            color: Colours.palette.m3onSurfaceVariant
                                        }
                                    }
                                }
                            }
                            Flickable {
                                id: timeline
                                Layout.fillWidth: true
                                implicitHeight: Math.min(190 * Config.appearance.font.scale, Math.max(46 * Config.appearance.font.scale, timelineRows.implicitHeight))
                                contentWidth: width
                                contentHeight: timelineRows.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                ScrollBar.vertical: StyledScrollBar { flickable: timeline }
                                ColumnLayout {
                                    id: timelineRows
                                    width: timeline.width
                                    spacing: Tokens.spacing.small
                                    Repeater {
                                        model: ScriptModel { values: WorkService.state.sessions.map(s => s.id) }
                                        RowLayout {
                                            id: sessionRow
                                            objectName: "workSessionRow"
                                            required property var modelData
                                            readonly property var record: WorkService.state.sessions.find(s => s.id === modelData) ?? ({id: "", title: "", daySeconds: 0, segments: [], started: 0})
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 46 * Config.appearance.font.scale
                                            Layout.minimumHeight: 46 * Config.appearance.font.scale
                                            spacing: Tokens.spacing.small
                                            Item {
                                                Layout.preferredWidth: 112 * Config.appearance.font.scale
                                                Layout.fillHeight: true
                                                Column {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width
                                                    StyledText { width: parent.width; text: sessionRow.record.title; elide: Text.ElideRight; color: root.selectedId === sessionRow.record.id ? Colours.palette.m3primary : Colours.palette.m3onSurface }
                                                    StyledText { text: WorkService.duration(sessionRow.record.daySeconds); font: Tokens.font.body.small; color: Colours.palette.m3onSurfaceVariant }
                                                }
                                                StateLayer { radius: Tokens.rounding.small; onClicked: root.selectSession(sessionRow.record.id) }
                                            }
                                            StyledRect {
                                                id: track
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                color: Colours.palette.m3surfaceContainerHigh
                                                radius: Tokens.rounding.small
                                                Repeater {
                                                    model: 5
                                                    Rectangle {
                                                        required property int index
                                                        x: track.width * (index + 1) / 6
                                                        width: 1
                                                        height: track.height
                                                        color: Qt.alpha(Colours.palette.m3outlineVariant, 0.4)
                                                    }
                                                }
                                                Repeater {
                                                    model: ScriptModel { values: sessionRow.record.segments.map(s => s.id) }
                                                    StyledRect {
                                                        required property var modelData
                                                        readonly property var segment: sessionRow.record.segments.find(s => s.id === modelData) ?? ({left: 0, right: 0, kind: "work"})
                                                        x: track.width * segment.left / 24
                                                        y: Tokens.padding.extraSmall
                                                        width: Math.min(track.width - x, Math.max(3, track.width * Math.max(0, segment.right - segment.left) / 24))
                                                        height: track.height - y * 2
                                                        radius: Tokens.rounding.extraSmall
                                                        color: segment.kind === "break" ? Colours.palette.m3secondaryContainer : root.selectedId === sessionRow.record.id ? Colours.palette.m3primary : Colours.palette.m3primaryContainer
                                                    }
                                                }
                                                Rectangle {
                                                    visible: WorkService.day === WorkService.localDay(new Date())
                                                    x: track.width * (new Date(WorkService.now * 1000).getHours() + new Date(WorkService.now * 1000).getMinutes() / 60) / 24
                                                    width: 1
                                                    height: track.height
                                                    color: Colours.palette.m3tertiary
                                                }
                                                StateLayer {
                                                    radius: Tokens.rounding.small
                                                    onClicked: root.selectSession(sessionRow.record.id)
                                                    Accessible.name: sessionRow.record.title + " " + WorkService.clock(sessionRow.record.started)
                                                }
                                            }
                                        }
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        visible: !WorkService.state.sessions.length
                                        text: "Bu gün için çalışma kaydı yok.\nBir oturum başlattığında burada görünecek."
                                        wrapMode: Text.Wrap
                                        color: Colours.palette.m3onSurfaceVariant
                                        Layout.topMargin: Tokens.padding.medium
                                    }
                                }
                            }
                            StyledText { text: "Bloklar çalışma ve mola aralıklarını gösterir."; font: Tokens.font.body.small; color: Colours.palette.m3onSurfaceVariant }
                        }
                    }

                    Panel {
                        Layout.fillWidth: true
                        implicitHeight: details.implicitHeight + Tokens.padding.large * 2
                        ColumnLayout {
                            id: details
                            anchors.fill: parent
                            anchors.margins: Tokens.padding.large
                            spacing: Tokens.spacing.small
                            SectionLabel { text: "OTURUM NOTLARI" }
                            StyledText {
                                Layout.fillWidth: true
                                text: root.selected ? WorkService.clock(root.selected.started) + " – " + (root.selected.ended ? WorkService.clock(root.selected.ended) : root.selected.status === "running" ? "devam ediyor" : "duraklatıldı") + "  ·  Net " + WorkService.duration(root.selected.workSeconds) : "Ayrıntıları görmek için bir oturum seç."
                                wrapMode: Text.Wrap
                                color: Colours.palette.m3onSurfaceVariant
                            }
                            StyledTextField {
                                id: renameField
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                visible: !!root.selected
                                text: root.nameDraft
                                maximumLength: 200
                                Accessible.name: "Seçilen oturumun adı"
                                onTextEdited: root.nameDraft = text
                                onEditingFinished: if (root.selected && text.trim() && text !== root.selected.title) WorkService.request("rename", { session: root.selected.id, title: text })
                            }
                            Flickable {
                                id: notesFlick
                                Layout.fillWidth: true
                                implicitHeight: Math.min(100 * Config.appearance.font.scale, notesColumn.implicitHeight)
                                visible: !!root.selected?.notes.length
                                contentHeight: notesColumn.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                ScrollBar.vertical: StyledScrollBar { flickable: notesFlick }
                                ColumnLayout {
                                    id: notesColumn
                                    width: parent.width
                                    spacing: Tokens.spacing.small
                                    Repeater {
                                        model: ScriptModel { values: (root.selected?.notes ?? []).map(n => n.id) }
                                        Item {
                                            id: noteRow
                                            objectName: "workNoteRow"
                                            required property var modelData
                                            readonly property var note: root.selected?.notes.find(n => n.id === modelData) ?? ({id: "", created: 0, body: ""})
                                            Layout.fillWidth: true
                                            implicitHeight: noteLabel.implicitHeight + Tokens.padding.small * 2
                                            StyledText {
                                                id: noteLabel
                                                anchors.fill: parent
                                                anchors.margins: Tokens.padding.small
                                                text: WorkService.clock(noteRow.note.created) + "  " + noteRow.note.body
                                                wrapMode: Text.Wrap
                                                textFormat: Text.PlainText
                                                color: noteRow.note.id === root.noteId ? Colours.palette.m3primary : Colours.palette.m3onSurface
                                            }
                                            StateLayer { radius: Tokens.rounding.small; onClicked: root.editNote(noteRow.note) }
                                        }
                                    }
                                }
                            }
                            ScrollView {
                                id: noteScroll
                                Layout.fillWidth: true
                                Layout.preferredHeight: 90 * Config.appearance.font.scale
                                visible: !!root.selected
                                clip: true
                                contentWidth: availableWidth
                                ScrollBar.vertical: StyledScrollBar { flickable: noteScroll.contentItem as Flickable }
                            T.TextArea {
                                id: noteEditor
                                objectName: "workNote"
                                implicitWidth: 0
                                width: noteScroll.availableWidth
                                height: Math.max(noteScroll.availableHeight, contentHeight + topPadding + bottomPadding)
                                placeholderText: "Bu oturum için not ekle…"
                                wrapMode: TextEdit.Wrap
                                selectByMouse: true
                                font: Tokens.font.body.medium
                                color: Colours.palette.m3onSurface
                                placeholderTextColor: Colours.palette.m3onSurfaceVariant
                                selectionColor: Colours.palette.m3primaryContainer
                                selectedTextColor: Colours.palette.m3onPrimaryContainer
                                padding: Tokens.padding.medium
                                Accessible.name: "Oturum notu"
                                background: StyledRect { radius: Tokens.rounding.medium; color: Colours.palette.m3surfaceContainerHigh }
                                StyledText {
                                    x: noteEditor.leftPadding
                                    y: noteEditor.topPadding
                                    width: Math.max(0, noteEditor.width - noteEditor.leftPadding - noteEditor.rightPadding)
                                    visible: !noteEditor.text
                                    text: noteEditor.placeholderText
                                    color: Colours.palette.m3onSurfaceVariant
                                    font: noteEditor.font
                                    wrapMode: Text.Wrap
                                }
                                onTextChanged: {
                                    if (root.loadingNote) return;
                                    if (text.length > 10000) { text = text.slice(0, 10000); return; }
                                    root.saveStatus = text === root.savedBody ? (text ? "Kaydedildi" : "") : "Kaydedilmemiş değişiklik";
                                    if (text.trim()) saveTimer.restart();
                                }
                                onActiveFocusChanged: if (!activeFocus) root.flushNote()
                            }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                visible: !!root.selected
                                StyledText { Layout.fillWidth: true; text: root.saveStatus; font: Tokens.font.body.small; color: Colours.palette.m3onSurfaceVariant }
                                TextButton { text: "Yeni not"; type: ButtonBase.Text; onClicked: { root.flushNote(); root.newNote(); noteEditor.forceActiveFocus(); } }
                            }
                        }
                    }
                }

                Panel {
                    Layout.columnSpan: root.compact ? 1 : 2
                    Layout.fillWidth: true
                    visible: root.toolsVisible
                    implicitHeight: toolControls.implicitHeight + Tokens.padding.large * 2
                    ColumnLayout {
                        id: toolControls
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.large
                        spacing: Tokens.spacing.medium
                        SectionLabel { text: "BAĞIMSIZ ZAMAN ARAÇLARI" }
                        StyledTextField {
                            id: toolTitle
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            placeholderText: "Etiket · Örneğin: Çayı kontrol et"
                            maximumLength: 200
                            Accessible.name: "Zaman aracı etiketi"
                        }
                        Flow {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.small
                            IconTextButton {
                                text: "Kronometre"
                                icon: "timer"
                                disabled: !WorkService.ready || WorkService.busy
                                onClicked: WorkService.request("tool_start", { kind: "stopwatch", title: toolTitle.text.trim() || "Kronometre" })
                            }
                            StyledTextField {
                                id: toolMinutes
                                width: 100 * Config.appearance.font.scale
                                text: "5"
                                placeholderText: "Dakika"
                                validator: IntValidator { bottom: 1; top: 1440 }
                                Accessible.name: "Zamanlayıcı süresi, dakika"
                            }
                            TextButton {
                                text: "Geri sayım"
                                type: ButtonBase.Tonal
                                disabled: !WorkService.ready || WorkService.busy || !toolMinutes.acceptableInput
                                onClicked: WorkService.request("tool_start", { kind: "timer", title: toolTitle.text.trim() || "Zamanlayıcı", minutes: Number(toolMinutes.text) })
                            }
                            StyledTextField {
                                id: reminderTime
                                width: 110 * Config.appearance.font.scale
                                placeholderText: "HH:mm"
                                maximumLength: 5
                                validator: RegularExpressionValidator { regularExpression: /^([01]\d|2[0-3]):[0-5]\d$/ }
                                Accessible.name: "Hatırlatma saati"
                            }
                            TextButton {
                                text: "Hatırlat"
                                type: ButtonBase.Tonal
                                disabled: !WorkService.ready || WorkService.busy || !reminderTime.acceptableInput
                                onClicked: {
                                    const date = new Date(WorkService.day + "T" + reminderTime.text + ":00");
                                    if (date.getTime() <= Date.now()) {
                                        WorkService.error = "Hatırlatma için gelecekte bir gün ve saat seç.";
                                        return;
                                    }
                                    WorkService.request("tool_start", { kind: "reminder", title: toolTitle.text.trim() || "Hatırlatıcı", due: date.getTime() / 1000 });
                                }
                            }
                        }
                        StyledText { Layout.fillWidth: true; text: "Hatırlatma günü: " + WorkService.day + " · Araçlar çalışma geçmişine eklenmez."; wrapMode: Text.Wrap; color: Colours.palette.m3onSurfaceVariant }
                        Repeater {
                            model: ScriptModel { values: WorkService.state.tools.map(t => t.id) }
                            RowLayout {
                                id: toolRow
                                objectName: "workToolRow"
                                required property var modelData
                                readonly property var tool: WorkService.state.tools.find(t => t.id === modelData) ?? ({kind: "stopwatch", status: "done", title: "", id: ""})
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.medium
                                MaterialIcon { text: toolRow.tool.kind === "reminder" ? "notifications_active" : "timer"; color: Colours.palette.m3primary }
                                StyledText { Layout.fillWidth: true; text: toolRow.tool.title; wrapMode: Text.Wrap }
                                StyledText {
                                    text: {
                                        const t = toolRow.tool;
                                        const elapsed = t.status === "running" ? Math.min(10, Math.max(0, WorkService.now - WorkService.state.now)) : 0;
                                        if (t.status === "done") return "Tamamlandı";
                                        if (t.kind === "reminder") return Qt.formatDateTime(new Date(t.due * 1000), "dd.MM HH:mm");
                                        return WorkService.duration(t.kind === "stopwatch" ? t.seconds + elapsed : t.status === "running" ? Math.max(0, t.due - WorkService.now) : t.seconds) + (t.status === "paused" ? " · Duraklatıldı" : "");
                                    }
                                    color: Colours.palette.m3primary
                                }
                                IconButton {
                                    visible: toolRow.tool.kind !== "reminder" && toolRow.tool.status !== "done"
                                    icon: toolRow.tool.status === "running" ? "pause" : "play_arrow"
                                    type: IconButton.Text
                                    Accessible.name: "Aracı duraklat veya sürdür"
                                    disabled: WorkService.busy
                                    onClicked: WorkService.request(toolRow.tool.status === "running" ? "tool_pause" : "tool_resume", { id: toolRow.tool.id })
                                }
                                IconButton {
                                    icon: "close"
                                    type: IconButton.Text
                                    Accessible.name: "Zaman aracını kaldır"
                                    disabled: WorkService.busy
                                    onClicked: WorkService.request("tool_remove", { id: toolRow.tool.id })
                                }
                            }
                        }
                        StyledText { visible: !WorkService.state.tools.length; text: "Henüz zaman aracı yok."; color: Colours.palette.m3onSurfaceVariant }
                    }
                }
            }
        }
    }

    component Panel: StyledRect {
        color: Colours.tPalette.m3surfaceContainer
        radius: Tokens.rounding.large
    }
    component SectionLabel: StyledText {
        font: Tokens.font.label.medium
        color: Colours.palette.m3primary
    }
}
