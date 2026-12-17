pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root
    property list<var> associations: []
    property string selectedKey
    property string errorText
    property var candidateIds: []
    property string candidateKey
    property bool showAllApps: false
    readonly property bool busy: listing.running || writer.running || choices.running
    readonly property list<string> helper: ["python3", Paths.toLocalFile(Qt.resolvedUrl("../../../../utils/default_apps.py"))]
    title: qsTr("Default applications")
    isSubPage: true
    Component.onCompleted: listing.running = true
    StackView.onActivated: { if (!listing.running) listing.running = true; }
    onSelectedKeyChanged: {
        showAllApps = false;
        search.clear();
        candidateIds = [];
        errorText = "";
        refreshCandidates();
        if (selectedKey) Qt.callLater(() => root.flickable.contentY = Math.max(-root.flickable.topMargin,
                root.flickable.contentHeight + root.flickable.bottomMargin - root.flickable.height));
    }

    function refreshCandidates(): void {
        if (!selectedKey || choices.running) return;
        candidateKey = selectedKey;
        candidateIds = [];
        choices.command = [...helper, "candidates", selectedKey];
        choices.running = true;
    }

    function appStatus(association: var): string {
        if (association.current) return appName(association.current);
        const command = association.command ?? [];
        const app = DesktopEntries.applications.values.find(entry => JSON.stringify(entry.command) === JSON.stringify(command));
        return app?.name || command.join(" ") || qsTr("Not set");
    }

    property Process choiceProcess: Process {
        id: choices
        stdout: StdioCollector { id: choiceOutput }
        stderr: StdioCollector { id: choiceError }
        onExited: code => {
            if (root.candidateKey !== root.selectedKey) {
                root.refreshCandidates();
                return;
            }
            try {
                const ids = code === 0 ? JSON.parse(choiceOutput.text) : null;
                if (!Array.isArray(ids) || !ids.every(id => typeof id === "string")) throw new Error();
                root.candidateIds = ids;
            } catch (error) {
                root.candidateIds = [];
                root.errorText = choiceError.text.trim() || qsTr("Could not read default applications");
            }
        }
    }

    function appName(id: string): string {
        return DesktopEntries.applications.values.find(app => app.id + ".desktop" === id)?.name || id || qsTr("Not set");
    }

    property Process listProcess: Process {
        id: listing
        command: [...root.helper, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const items = JSON.parse(text);
                    if (!Array.isArray(items) || !items.every(item => item && typeof item.key === "string"
                            && (item.command === undefined || Array.isArray(item.command)))) throw new Error();
                    root.associations = items;
                } catch (error) { root.errorText = qsTr("Could not read default applications"); }
            }
        }
        stderr: StdioCollector { id: listError }
        onExited: code => { if (code) root.errorText = listError.text.trim() || qsTr("Could not read default applications"); }
    }
    property Process writeProcess: Process {
        id: writer
        stderr: StdioCollector { id: writeError }
        onExited: code => {
            if (code) root.errorText = writeError.text.trim() || qsTr("Could not set the default application");
            else { root.errorText = ""; root.selectedKey = ""; listing.running = true; }
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2
        StyledText {
            Layout.fillWidth: true
            text: I18n.t("Defaults apply to files, links, shell actions and keyboard shortcuts.")
            font: Tokens.font.body.small
            color: Colours.palette.m3onSurfaceVariant
            wrapMode: Text.WordWrap
        }
        StyledText { Layout.fillWidth: true; visible: root.errorText !== ""; text: root.errorText; color: Colours.palette.m3error; wrapMode: Text.WordWrap }
        SectionHeader { text: qsTr("File types and links") }
        Repeater {
            model: root.associations
            NavRow {
                required property var modelData
                required property int index
                first: index === 0
                last: index === root.associations.length - 1
                text: I18n.t(modelData.key)
                subtext: root.appStatus(modelData) + (modelData.mixed ? qsTr(" • Other file types use different apps") : "")
                icon: "app_registration"
                disabled: root.busy
                onClicked: root.selectedKey = modelData.key
            }
        }
        SectionHeader { text: qsTr("Another file type or link") }
        RowLayout {
            Layout.fillWidth: true
            StyledTextField {
                id: customMime
                Layout.fillWidth: true
                placeholderText: qsTr("File type")
                supportingText: qsTr("Example: application/zip or x-scheme-handler/tg")
            }
            TextButton { text: qsTr("Choose app"); disabled: root.busy || !customMime.text.trim(); onClicked: root.selectedKey = customMime.text.trim() }
        }
        SectionHeader { visible: root.selectedKey !== ""; text: qsTr("Choose app for %1").arg(I18n.t(root.selectedKey)) }
        ConnectedRect {
            Layout.fillWidth: true
            visible: root.selectedKey !== ""
            first: true
            last: true
            implicitHeight: picker.implicitHeight + Tokens.padding.medium * 2
            ColumnLayout {
                id: picker
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.small
                StyledTextField { id: search; Layout.fillWidth: true; placeholderText: qsTr("Search apps"); leadingIcon: "search" }
                VerticalFadeListView {
                    id: apps
                    SettingsScroll { view: apps }
                    Layout.fillWidth: true
                    Layout.preferredHeight: 240
                    clip: true
                    model: [...DesktopEntries.applications.values].filter(app => (root.showAllApps || root.candidateIds.includes(app.id + ".desktop")) && `${app.name} ${app.genericName} ${app.id}`.toLocaleLowerCase().includes(search.text.trim().toLocaleLowerCase())).sort((a, b) => a.name.localeCompare(b.name))
                    delegate: StateLayer {
                        id: appItem
                        required property DesktopEntry modelData
                        anchors.fill: undefined
                        disabled: root.busy
                        width: apps.width
                        implicitHeight: label.implicitHeight + Tokens.padding.medium * 2
                        onClicked: {
                            if (root.busy) return;
                            writer.command = [...root.helper, "set", root.selectedKey, modelData.id + ".desktop", JSON.stringify(modelData.command)];
                            writer.running = true;
                        }
                        StyledText { id: label; anchors.fill: parent; anchors.margins: Tokens.padding.medium; text: appItem.modelData.name; elide: Text.ElideRight; font: Tokens.font.body.small }
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: apps.count === 0 && !choices.running
                    text: I18n.t("No compatible apps found. You can show all apps.")
                    wrapMode: Text.WordWrap
                    color: Colours.palette.m3onSurfaceVariant
                }
                RowLayout {
                    Layout.fillWidth: true
                    TextButton {
                        text: root.showAllApps ? I18n.t("Compatible apps") : I18n.t("Show all apps")
                        type: TextButton.Text
                        disabled: root.busy
                        onClicked: root.showAllApps = !root.showAllApps
                    }
                    Item { Layout.fillWidth: true }
                    TextButton { text: qsTr("Cancel"); type: TextButton.Text; disabled: root.busy; onClicked: root.selectedKey = "" }
                }
            }
        }
    }
}
