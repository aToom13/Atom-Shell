pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services

Scope {
    id: root

    required property bool locked
    property bool opened
    property ShellScreen output
    property var entries: []
    property var preview: ({})
    property string query
    property string filter
    property string notice
    property int selection
    property int generation

    readonly property string script: `${Quickshell.shellDir}/utils/clipboard.py`
    readonly property var filtered: {
        const search = normalize(query).split(/\s+/).filter(Boolean);
        return entries.filter(item => (!filter || item.kind === filter)
            && search.every(term => normalize(item.title).includes(term)));
    }
    readonly property var selected: filtered[selection] ?? null

    function normalize(value: string): string {
        return value.toLowerCase().replace(/ı/g, "i").normalize("NFD").replace(/[\u0300-\u036f]/g, "");
    }

    function readResult(text: string, kind: string): var {
        try {
            const value = JSON.parse(text);
            if (kind === "list" && Array.isArray(value) && value.every(item =>
                    typeof item?.id === "string" && typeof item.title === "string" && typeof item.kind === "string"))
                return value;
            if (kind === "pin" && typeof value?.id === "string")
                return value;
            if (kind === "preview" && typeof value?.pinned === "boolean"
                    && typeof (value.text ?? "") === "string" && typeof (value.image ?? "") === "string")
                return value;
        } catch (error) {}
        notice = "Pano yanıtı okunamadı.";
        return null;
    }

    function closePanel(): void {
        opened = false;
        generation++;
        entries = [];
        preview = {};
    }

    onLockedChanged: if (locked && opened) closePanel()
    onSelectedChanged: {
        preview = {};
        if (selected && opened)
            previewDelay.restart();
    }

    function toggle(): bool {
        if (locked)
            return true;
        if (opened) {
            closePanel();
            return true;
        }
        output = Quickshell.screens.find(screen => Hypr.monitorFor(screen) === Hypr.focusedMonitor)
            ?? Quickshell.screens[0] ?? null;
        if (!output)
            return false;
        query = "";
        filter = "";
        notice = "";
        selection = 0;
        opened = true;
        refresh();
        panelLoader.item?.focusSearch();
        return true;
    }

    function refresh(preferred = ""): void {
        listing.preferred = preferred;
        if (!listing.running) {
            listing.session = generation;
            listing.exec(["python3", script, "list"]);
        }
    }

    function perform(action: string, key = selected?.id ?? ""): void {
        if (!opened || !key || actionProcess.running)
            return;
        notice = "";
        actionProcess.operation = action;
        actionProcess.session = generation;
        actionProcess.exec(["python3", script, action, key]);
    }

    IpcHandler {
        target: "clipboard"
        function toggle(): bool { return root.toggle(); }
        function status(): string { return root.opened ? "history" : "closed"; }
    }

    Process {
        id: listing
        property int session
        property string preferred
        stdout: StdioCollector { id: listOutput }
        onExited: code => {
            if (!root.opened)
                return;
            if (session !== root.generation) {
                root.refresh(preferred);
                return;
            }
            if (code !== 0) {
                root.notice = "Pano geçmişi okunamadı.";
                return;
            }
            root.entries = root.readResult(listOutput.text, "list") ?? [];
            const index = root.filtered.findIndex(item => item.id === preferred);
            root.selection = index >= 0 ? index : Math.max(0, Math.min(root.selection, root.filtered.length - 1));
        }
    }

    Timer {
        id: previewDelay
        interval: 70
        onTriggered: {
            if (root.opened && root.selected && !previewProcess.running) {
                previewProcess.key = root.selected.id;
                previewProcess.session = root.generation;
                previewProcess.exec(["python3", root.script, "preview", previewProcess.key]);
            }
        }
    }

    Process {
        id: previewProcess
        property int session
        property string key
        stdout: StdioCollector { id: previewOutput }
        onExited: code => {
            if (!root.opened || !root.selected)
                return;
            if (session !== root.generation || root.selected.id !== key)
                previewDelay.restart();
            else
                root.preview = (code === 0 ? root.readResult(previewOutput.text, "preview") : null) ?? {unavailable: true};
        }
    }

    Process {
        id: actionProcess
        property string operation
        property int session
        stdout: StdioCollector { id: actionOutput }
        stderr: StdioCollector { id: actionError }
        onExited: code => {
            if (!root.opened || session !== root.generation)
                return;
            if (code !== 0) {
                root.notice = actionError.text.trim() || "Pano işlemi tamamlanamadı.";
            } else if (operation === "copy") {
                root.closePanel();
            } else if (operation === "ocr") {
                root.notice = "Görseldeki metin panoya alındı.";
            } else {
                root.refresh(operation === "pin" ? (root.readResult(actionOutput.text, "pin")?.id ?? "") : "");
            }
        }
    }

    StyledWindow {
        id: win
        name: "clipboard"
        screen: root.output ?? Quickshell.screens[0] ?? null
        visible: root.opened && !root.locked
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true

        Loader {
            id: panelLoader
            anchors.fill: parent
            active: win.visible
            onLoaded: item.focusSearch()

            sourceComponent: Item {
                id: overlay
                function focusSearch(): void { search.forceActiveFocus(); }

                Rectangle {
                    anchors.fill: parent
                    color: Qt.alpha(Colours.palette.m3scrim, 0.56)
                    TapHandler { onTapped: root.closePanel() }
                }

                Rectangle {
                    id: card

                    readonly property bool wide: width >= 660
                    anchors.centerIn: parent
                    width: Math.min(880, parent.width - 32)
                    height: Math.min(wide ? 630 : 730, parent.height - 32)
                    color: Colours.palette.m3surface
                    radius: Tokens.rounding.large
                    border.width: 1
                    border.color: Colours.palette.m3outlineVariant
                    clip: true

                    Keys.onPressed: event => {
                        switch (event.key) {
                        case Qt.Key_Escape:
                            root.closePanel();
                            break;
                        case Qt.Key_Up:
                        case Qt.Key_Down:
                            root.selection = Math.max(0, Math.min(root.selection + (event.key === Qt.Key_Down ? 1 : -1), root.filtered.length - 1));
                            break;
                        case Qt.Key_Return:
                        case Qt.Key_Enter:
                            if (!event.isAutoRepeat && !(event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
                                root.perform("copy");
                            break;
                        default:
                            return;
                        }
                        event.accepted = true;
                    }
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: card.wide ? 20 : 14
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            MaterialIcon {
                                text: "content_paste"
                                color: Colours.palette.m3primary
                                fontStyle: Tokens.font.icon.medium
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: "Pano geçmişi"
                                font: Tokens.font.title.large
                            }
                            ActionButton { text: "Kapat"; onClicked: root.closePanel() }
                        }

                        SearchBar {
                            id: search
                            Layout.fillWidth: true
                            placeholderText: "Panoda ara…"
                            Accessible.name: placeholderText
                            Keys.forwardTo: [card]
                            text: root.query
                            onTextEdited: {
                                root.query = text;
                                root.selection = 0;
                            }
                            onTextChanged: if (!text && root.query) { root.query = ""; root.selection = 0; }
                        }

                        Flow {
                            Layout.fillWidth: true
                            Layout.preferredHeight: implicitHeight
                            spacing: 6
                            Repeater {
                                model: [{key: "", title: "Tümü"}, {key: "text", title: "Metin"},
                                    {key: "link", title: "Bağlantı"}, {key: "image", title: "Görsel"}]
                                ActionButton {
                                    required property var modelData
                                    text: modelData.title
                                    highlighted: root.filter === modelData.key
                                    onClicked: {
                                        root.filter = modelData.key;
                                        root.selection = 0;
                                        overlay.focusSearch();
                                    }
                                }
                            }
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            columns: card.wide ? 2 : 1
                            columnSpacing: 12
                            rowSpacing: 10

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.preferredWidth: 365
                                Layout.verticalStretchFactor: 1
                                color: Colours.palette.m3surfaceContainerLow
                                radius: Tokens.rounding.medium

                                ListView {
                                    id: list
                                    anchors.fill: parent
                                    anchors.margins: 7
                                    clip: true
                                    spacing: 3
                                    model: root.filtered
                                    currentIndex: root.selected ? root.selection : -1
                                    onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
                                    Controls.ScrollBar.vertical: Controls.ScrollBar {}
                                    Accessible.role: Accessible.List
                                    Accessible.name: "Pano kayıtları"

                                    delegate: ColumnLayout {
                                        id: row
                                        required property int index
                                        required property var modelData
                                        width: list.width - 8
                                        spacing: 4

                                        StyledText {
                                            Layout.fillWidth: true
                                            Layout.leftMargin: 9
                                            Layout.topMargin: 5
                                            visible: row.index === 0 || root.filtered[row.index - 1]?.pinned !== row.modelData.pinned
                                            text: row.modelData.pinned ? "Sabitlenenler" : "Son kopyalananlar"
                                            color: Colours.palette.m3onSurfaceVariant
                                            font: Tokens.font.label.medium
                                        }
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 48
                                            radius: Tokens.rounding.small
                                            color: row.index === root.selection ? Colours.palette.m3secondaryContainer
                                                : hover.hovered ? Colours.palette.m3surfaceContainerHigh : "transparent"
                                            Accessible.role: Accessible.ListItem
                                            Accessible.name: row.modelData.title
                                            Accessible.selected: row.index === root.selection
                                            Accessible.onPressAction: root.selection = row.index
                                            HoverHandler { id: hover }
                                            TapHandler {
                                                onTapped: { root.selection = row.index; overlay.focusSearch(); }
                                                onDoubleTapped: root.perform("copy", row.modelData.id)
                                            }
                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 10
                                                MaterialIcon {
                                                    text: ({text: "text_snippet", link: "link", image: "image"})[row.modelData.kind] ?? "draft"
                                                    color: Colours.palette.m3primary
                                                    fontStyle: Tokens.font.icon.medium
                                                }
                                                StyledText {
                                                    Layout.fillWidth: true
                                                    text: row.modelData.title
                                                    color: row.index === root.selection ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                                                    wrapMode: Text.Wrap
                                                    maximumLineCount: 2
                                                    elide: Text.ElideRight
                                                }
                                                MaterialIcon {
                                                    visible: row.modelData.pinned
                                                    text: "push_pin"
                                                    color: Colours.palette.m3onSurfaceVariant
                                                    fontStyle: Tokens.font.icon.small
                                                }
                                            }
                                        }
                                    }
                                }

                                StyledText {
                                    anchors.centerIn: parent
                                    visible: !root.filtered.length
                                    text: listing.running ? "Geçmiş okunuyor…" : root.query || root.filter ? "Eşleşme bulunamadı." : "Pano geçmişi boş."
                                    color: Colours.palette.m3onSurfaceVariant
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.preferredWidth: 440
                                Layout.verticalStretchFactor: card.wide ? 1 : 2
                                color: Colours.palette.m3surfaceContainer
                                radius: Tokens.rounding.medium

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 6

                                    StyledText { text: "Önizleme"; font: Tokens.font.label.large }

                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        Controls.ScrollView {
                                            anchors.fill: parent
                                            visible: root.preview.text !== undefined
                                            contentWidth: availableWidth
                                            clip: true
                                            Controls.TextArea {
                                                text: root.preview.text ?? ""
                                                textFormat: TextEdit.PlainText
                                                readOnly: true
                                                selectByMouse: true
                                                wrapMode: TextEdit.Wrap
                                                color: Colours.palette.m3onSurface
                                                font: Tokens.font.mono.medium
                                                padding: 2
                                                background: null
                                                Accessible.name: "Seçili kaydın metni"
                                            }
                                        }

                                        Image {
                                            id: imagePreview
                                            anchors.fill: parent
                                            visible: status === Image.Ready
                                            source: root.preview.image ?? ""
                                            cache: false
                                            fillMode: Image.PreserveAspectFit
                                            Accessible.name: "Seçili pano görseli"
                                        }

                                        StyledText {
                                            anchors.centerIn: parent
                                            width: parent.width
                                            horizontalAlignment: Text.AlignHCenter
                                            wrapMode: Text.Wrap
                                            visible: root.preview.text === undefined && !imagePreview.visible
                                            color: Colours.palette.m3onSurfaceVariant
                                            text: !root.selected ? "Bir kayıt seç." : previewProcess.running || previewDelay.running
                                                ? "Önizleme hazırlanıyor…" : "Önizleme kullanılamıyor."
                                        }
                                    }

                                    Flow {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: implicitHeight
                                        spacing: 6
                                        visible: !!root.selected

                                        ActionButton {
                                            text: "Panoya al"
                                            highlighted: true
                                            enabled: !actionProcess.running
                                            onClicked: root.perform("copy")
                                        }
                                        ActionButton {
                                            text: root.selected?.pinned || root.preview.pinned ? "Sabitlemeyi kaldır" : "Sabitle"
                                            enabled: !actionProcess.running && root.preview.pinned !== undefined
                                            onClicked: root.perform("pin")
                                        }
                                        ActionButton {
                                            text: "Sil"
                                            visible: !root.selected?.pinned
                                            enabled: !actionProcess.running
                                            onClicked: root.perform("delete")
                                        }
                                        ActionButton {
                                            text: "Metni çıkar"
                                            visible: root.selected?.kind === "image"
                                            enabled: !actionProcess.running && imagePreview.status === Image.Ready
                                            onClicked: root.perform("ocr")
                                        }
                                    }
                                }
                            }
                        }

                        StyledText {
                            Layout.fillWidth: true
                            color: Colours.palette.m3onSurfaceVariant
                            wrapMode: Text.Wrap
                            Accessible.role: Accessible.StatusBar
                            text: root.notice || (actionProcess.running ? "Pano işlemi sürüyor…" : "↑↓ Seç   ·   Enter Panoya al   ·   Esc Kapat")
                        }
                    }
                }
            }
        }
    }

    component ActionButton: Controls.Button {
        id: button
        implicitHeight: 32
        leftPadding: 11
        rightPadding: 11
        font: Tokens.font.label.medium
        background: Rectangle {
            radius: Tokens.rounding.full
            color: button.highlighted ? Colours.palette.m3primaryContainer
                : button.hovered || button.down ? Colours.palette.m3surfaceContainerHighest : Colours.palette.m3surfaceContainerHigh
            border.width: button.visualFocus ? 2 : 0
            border.color: Colours.palette.m3primary
        }
        contentItem: StyledText {
            text: button.text
            font: button.font
            color: button.highlighted ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
            opacity: button.enabled ? 1 : 0.45
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
}
