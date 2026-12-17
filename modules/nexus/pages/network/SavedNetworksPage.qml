pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root

    title: qsTr("Saved networks")
    isSubPage: true

    property list<var> savedWifiProfiles: []
    property string expandedUuid
    property string pendingForgetUuid

    function refreshStatus(): void {
        Nmcli.loadSavedConnections(null);
        savedWifiProc.running = true;
    }

    function parseSavedWifi(text: string): list<var> {
        return text.split("\n").map(line => Nmcli.fields(line))
            .filter(row => row[2] === "802-11-wireless" || row[2] === "wifi")
            .map(row => ({name: row[0], uuid: row[1], type: row[2]}))
            .sort((a, b) => a.name.localeCompare(b.name));
    }

    function connectProfile(uuid: string, ssid: string): void {
        const state = nState;
        const security = Nmcli.savedSecurityFor(ssid);
        Nmcli.connectWireless(ssid, "", "", result => {
            if (result.needsPassword && state && root?.visible && state.subPageIdxStack[state.subPageIdxStack.length - 1] === 6) {
                state.pendingPasswordNetwork = {ssid, security, uuid, bssid: ""};
                state.openSubPage(7);
            }
        }, uuid);
    }

    function shareProfile(profile: var, reveal: bool): void {
        nState.selectedSavedWifiProfile = profile;
        nState.revealSavedWifiPassword = reveal;
        nState.openSubPage(9);
    }

    Component.onCompleted: refreshStatus()
    onVisibleChanged: {
        if (visible && savedWifiProc && !savedWifiProc.running)
            refreshStatus();
        if (!visible)
            pendingForgetUuid = "";
    }

    property Process savedWifiProcess: Process {
        id: savedWifiProc
        command: ["nmcli", "-t", "-f", "NAME,UUID,TYPE", "connection", "show"]
        stdout: StdioCollector { onStreamFinished: root.savedWifiProfiles = root.parseSavedWifi(text) }
    }

    property Process forgetProcess: Process {
        id: forgetProc
        stdout: StdioCollector { id: forgetOutput }
        stderr: StdioCollector { id: forgetError }
        onExited: code => {
            Toaster.toast(code === 0 ? I18n.t("Saved network removed") : I18n.t("Network error"),
                (code === 0 ? forgetOutput.text : forgetError.text).trim() || I18n.t("Connection profile updated"), code === 0 ? "delete" : "error");
            root.pendingForgetUuid = "";
            root.refreshStatus();
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        InfoRow {
            visible: !savedWifiProc.running && !root.savedWifiProfiles.length
            first: true
            last: true
            icon: "bookmark_border"
            label: qsTr("No saved networks")
        }

        Repeater {
            model: root.savedWifiProfiles

            delegate: ConnectedRect {
                id: saved

                required property var modelData
                required property int index
                readonly property string ssid: Nmcli.savedConnectionSsids.find(name => Nmcli.savedProfiles[name] === modelData.uuid) ?? ""
                readonly property var ap: ssid ? Nmcli.findNetwork(ssid) : null
                readonly property bool isActive: !!ap?.active || Nmcli.wirelessInterfaces.some(i => i.connection === modelData.name && Nmcli.isConnectedState(i.state))
                readonly property bool expanded: root.expandedUuid === modelData.uuid

                first: index === 0
                last: index === root.savedWifiProfiles.length - 1
                Layout.fillWidth: true
                implicitHeight: body.implicitHeight + Tokens.padding.medium * 2

                ColumnLayout {
                    id: body

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.medium
                    anchors.leftMargin: Tokens.padding.largeIncreased
                    spacing: Tokens.spacing.small

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.medium

                        MaterialIcon {
                            text: saved.ap ? Icons.getNetworkIcon(saved.ap.strength) : "bookmark"
                            color: saved.isActive ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                            fontStyle: Tokens.font.icon.medium
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: saved.modelData.name
                                font: Tokens.font.body.small
                                elide: Text.ElideRight
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: [saved.isActive ? I18n.t("Connected") : "", saved.ssid !== saved.modelData.name ? saved.ssid : "",
                                    saved.ssid ? Nmcli.securityLabel(Nmcli.savedSecurityFor(saved.ssid)) : I18n.t("Saved profile")].filter(Boolean).join("  ·  ")
                                color: saved.isActive ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                                font: Tokens.font.label.small
                                elide: Text.ElideRight
                            }

                            TapHandler {
                                onTapped: saved.ssid ? settings.clicked() : more.clicked()
                            }
                        }

                        IconButton {
                            id: settings
                            visible: !!saved.ssid
                            icon: "settings"
                            type: IconButton.Text
                            Accessible.name: I18n.t("Settings")
                            onClicked: {
                                root.nState.selectedNetworkSsid = saved.ssid;
                                root.nState.networkDetailsFromSaved = true;
                                root.nState.openSubPage(3);
                            }
                        }

                        IconButton {
                            id: more
                            icon: saved.expanded ? "expand_less" : "expand_more"
                            type: IconButton.Tonal
                            Accessible.name: I18n.t("Details")
                            onClicked: {
                                root.pendingForgetUuid = "";
                                root.expandedUuid = saved.expanded ? "" : saved.modelData.uuid;
                            }
                        }
                    }

                    RowLayout {
                        visible: saved.expanded && !root.pendingForgetUuid
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

                        IconButton {
                            icon: "link"
                            visible: !saved.isActive
                            disabled: !!Nmcli.pendingConnection || !Nmcli.wifiEnabled
                            Accessible.name: I18n.t("Connect")
                            onClicked: root.connectProfile(saved.modelData.uuid, saved.ssid || saved.modelData.name)
                        }
                        IconButton {
                            icon: "visibility"
                            type: IconButton.Tonal
                            Accessible.name: I18n.t("Password")
                            onClicked: root.shareProfile(saved.modelData, true)
                        }
                        IconButton {
                            icon: "qr_code_2"
                            type: IconButton.Tonal
                            Accessible.name: I18n.t("QR code")
                            onClicked: root.shareProfile(saved.modelData, false)
                        }
                        IconButton {
                            icon: "edit"
                            type: IconButton.Tonal
                            Accessible.name: I18n.t("Edit network profile")
                            onClicked: Quickshell.execDetached(["python3", `${Quickshell.shellDir}/utils/default_apps.py`, "launch", "Terminal", "--", "nmcli", "connection", "edit", "uuid", saved.modelData.uuid])
                        }
                        Item { Layout.fillWidth: true }
                        IconButton {
                            icon: "delete"
                            type: IconButton.Text
                            disabled: saved.isActive || forgetProc.running
                            Accessible.name: I18n.t("Forget")
                            onClicked: root.pendingForgetUuid = saved.modelData.uuid
                        }
                    }

                    StyledText {
                        visible: saved.expanded && root.pendingForgetUuid === saved.modelData.uuid
                        Layout.fillWidth: true
                        text: I18n.t("Forget saved network %1?", saved.modelData.name)
                        wrapMode: Text.Wrap
                    }

                    RowLayout {
                        visible: saved.expanded && root.pendingForgetUuid === saved.modelData.uuid
                        Layout.alignment: Qt.AlignRight
                        TextButton {
                            type: TextButton.Text
                            text: I18n.t("Cancel")
                            onClicked: root.pendingForgetUuid = ""
                        }
                        TextButton {
                            text: I18n.t("Forget")
                            disabled: saved.isActive || forgetProc.running
                            onClicked: {
                                forgetProc.command = ["nmcli", "connection", "delete", "uuid", saved.modelData.uuid];
                                forgetProc.running = true;
                            }
                        }
                    }
                }
            }
        }
    }
}
