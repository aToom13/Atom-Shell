pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Components
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

// Add or edit a VPN provider. editingVpnIndex (-1 = add) is read from NexusState.
PageBase {
    id: root

    readonly property int editIndex: nState.editingVpnIndex
    readonly property bool editing: editIndex >= 0
    readonly property VPN.Provider existing: editing ? (VPN.providers[editIndex] ?? null) : null
    readonly property list<string> providerNames: ["wireguard", "warp", "tailscale", "netbird", "proton", ""]
    readonly property list<MenuItem> providerItems: [
        MenuItem { text: "WireGuard" },
        MenuItem { text: "Cloudflare WARP" },
        MenuItem { text: "Tailscale" },
        MenuItem { text: "NetBird" },
        MenuItem { text: "Proton VPN" },
        MenuItem { text: qsTr("Custom") }
    ]

    function splitCmd(arr: var): string {
        if (!arr?.length) return "";
        if (arr.length === 3 && arr[0] === "sh" && arr[1] === "-c") return arr[2];
        return arr.map(arg => "'" + arg.replace(/'/g, "'\\''") + "'").join(" ");
    }

    function joinCmd(str: string): var {
        const t = str.trim();
        return t.length > 0 ? ["sh", "-c", t] : [];
    }

    function submit(): void {
        if (VPN.connecting || VPN.disconnecting)
            return;
        const name = nameField.text.trim();
        if (name.length === 0) {
            nameField.isError = true;
            nameField.forceActiveFocus();
            return;
        }

        const data = {
            name: name,
            displayName: displayField.text.trim() || name,
            interface: interfaceField.text.trim(),
            connectCmd: joinCmd(connectField.text),
            disconnectCmd: joinCmd(disconnectField.text)
        };

        if (editing) {
            VPN.updateProvider(editIndex, data);
        } else {
            VPN.addProvider(data);
        }

        nState.closeSubPage();
    }

    title: editing ? qsTr("Edit VPN provider") : qsTr("Add VPN provider")
    isSubPage: true

    Component.onCompleted: {
        if (existing) {
            nameField.text = existing.name;
            displayField.text = existing.displayName;
            interfaceField.text = existing.iface;
            connectField.text = splitCmd(existing.connectCmd);
            disconnectField.text = splitCmd(existing.disconnectCmd);
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        SelectRow {
            first: true
            last: true
            label: qsTr("Provider")
            menuItems: root.providerItems
            active: root.providerItems[root.providerNames.indexOf(nameField.text.trim())] ?? root.providerItems[5]
            onSelected: item => {
                const index = root.providerItems.indexOf(item);
                nameField.text = root.providerNames[index];
                displayField.text = root.providerNames[index] ? item.text : "";
                interfaceField.text = index === 0 ? "wg0" : "";
                connectField.clear();
                disconnectField.clear();
            }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            text: qsTr("Built-in names (wireguard, warp, tailscale, netbird, proton) auto-fill their commands. For others, provide the connect/disconnect commands.")
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.WordWrap
        }

        StyledTextField {
            id: nameField

            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            placeholderText: qsTr("Provider name")
            leadingIcon: "vpn_key"
            supportingText: qsTr("Built-in id or a custom name")
            errorText: qsTr("Provider name is required")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText

            onAccepted: displayField.forceActiveFocus()
        }

        StyledTextField {
            id: displayField

            Layout.fillWidth: true
            placeholderText: qsTr("Display name")
            supportingText: qsTr("Shown in the list")
            leadingIcon: "label"
            inputMethodHints: Qt.ImhNoPredictiveText

            onAccepted: interfaceField.forceActiveFocus()
        }

        StyledTextField {
            id: interfaceField

            Layout.fillWidth: true
            placeholderText: qsTr("Interface")
            leadingIcon: "lan"
            supportingText: qsTr("Network interface (for WireGuard / status checks)")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText

            onAccepted: connectField.forceActiveFocus()
        }

        SectionHeader {
            text: qsTr("Custom commands (optional)")
        }

        StyledTextField {
            id: connectField

            Layout.fillWidth: true
            placeholderText: qsTr("Connect command")
            leadingIcon: "play_arrow"
            supportingText: qsTr("Leave empty to use the built-in default")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText

            onAccepted: disconnectField.forceActiveFocus()
        }

        StyledTextField {
            id: disconnectField

            Layout.fillWidth: true
            placeholderText: qsTr("Disconnect command")
            leadingIcon: "stop"
            supportingText: qsTr("Leave empty to use the built-in default")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText

            onAccepted: root.submit()
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: (root.editing ? Tokens.spacing.medium : Tokens.spacing.extraSmall) - parent.spacing
            spacing: Tokens.spacing.small

            IconTextButton {
                visible: root.editing
                isRound: true
                horizontalPadding: Tokens.padding.extraLarge
                verticalPadding: Tokens.padding.medium
                inactiveColour: Colours.palette.m3errorContainer
                inactiveOnColour: Colours.palette.m3onErrorContainer
                iconLabel.fill: 1
                iconLabel.grade: 25
                icon: "delete_forever"
                text: qsTr("Delete")
                disabled: VPN.connecting || VPN.disconnecting
                onClicked: {
                    if (root.existing.providerId === VPN.selectedProvider && VPN.connected)
                        VPN.disconnect();
                    VPN.deleteProvider(root.existing.index);
                    root.nState.closeSubPage();
                }
            }

            Item {
                Layout.fillWidth: true
            }

            ButtonRow {
                spacing: parent.spacing

                TextButton {
                    isRound: true
                    shapeMorph: true
                    horizontalPadding: Tokens.padding.extraLarge
                    verticalPadding: Tokens.padding.medium
                    type: TextButton.Tonal
                    text: qsTr("Cancel")
                    onClicked: root.nState.closeSubPage()
                }

                TextButton {
                    isRound: true
                    shapeMorph: true
                    horizontalPadding: Tokens.padding.extraLarge
                    verticalPadding: Tokens.padding.medium
                    text: root.editing ? qsTr("Save") : qsTr("Add")
                    disabled: !nameField.text.trim() || VPN.connecting || VPN.disconnecting
                    onClicked: root.submit()
                }
            }
        }
    }
}
