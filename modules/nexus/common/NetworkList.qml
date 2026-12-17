pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus

ItemList {
    id: root

    required property NexusState nState
    property int limit: 0 // 0 = show all
    property bool enableFilter

    function networkFilter(ap: Nmcli.AccessPoint): bool {
        return true;
    }

    showList: Nmcli.wifiEnabled
    placeholderIcon: Nmcli.wifiEnabled ? "wifi_find" : "signal_wifi_off"
    placeholderText: !Nmcli.wifiEnabled ? qsTr("Wi-Fi disabled") : Nmcli.scanning ? I18n.t("Scanning…") : qsTr("No networks found")

    model: ScriptModel {
        values: {
            const connecting = Nmcli.connectingSsid();
            // Lower rank sorts higher in the list
            const rank = n => n.active ? 0 : n.ssid === connecting ? 1 : Nmcli.hasSavedProfile(n.ssid) ? 2 : 3;
            const sorted = [...Nmcli.networks].sort((a, b) => rank(a) - rank(b) || b.strength - a.strength);
            if (root.limit > 0 && sorted.length > root.limit)
                sorted.length = root.limit;
            return root.enableFilter ? sorted.filter(root.networkFilter) : sorted;
        }
    }

    delegate: StateLayer {
        id: network

        required property int index
        required property var modelData
        readonly property bool joining: Nmcli.connectingSsid() === modelData.ssid
        readonly property string band: {
            const mhz = modelData.frequency;
            if (mhz >= 5925 && mhz <= 7125) return "6 GHz";
            if (mhz >= 4900 && mhz <= 5900) return "5 GHz";
            if (mhz >= 2400 && mhz <= 2500) return "2.4 GHz";
            return "";
        }
        property real textOpacity: disabled && !joining ? 0.5 : 1

        disabled: !!Nmcli.pendingConnection || joining
        activeFocusOnTab: enabled
        Accessible.role: Accessible.Button
        Accessible.name: modelData.ssid
        Accessible.onPressAction: if (enabled) clicked(null)
        Keys.onReturnPressed: clicked(null)
        Keys.onSpacePressed: clicked(null)
        manualHoverOverride: activeFocus

        anchors.left: root.list.contentItem.left
        anchors.right: root.list.contentItem.right
        implicitHeight: networkLayout.implicitHeight + networkLayout.anchors.margins * 2
        radius: Tokens.rounding.extraSmall
        bottomLeftRadius: root?.last && index === root.list.count - 1 ? Tokens.rounding.extraLarge : radius
        bottomRightRadius: root?.last && index === root.list.count - 1 ? Tokens.rounding.extraLarge : radius
        anchors.fill: undefined

        onClicked: {
            if (!modelData.active) {
                const state = root.nState;
                const page = state.currentPageIdx;
                const stack = state.subPageIdxStack.join();
                NetworkConnection.handleConnect(modelData, target => {
                    if (state && state.currentPageIdx === page && state.subPageIdxStack.join() === stack) {
                        state.pendingPasswordNetwork = target;
                        state.openSubPage(7);
                    }
                });
            } else {
                // Active network: open its detail/settings sub-page.
                root.nState.selectedNetworkSsid = modelData.ssid;
                root.nState.networkDetailsFromSaved = false;
                root.nState.openSubPage(3);
            }
        }

        Behavior on textOpacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Rectangle {
            anchors.fill: parent
            z: -1
            visible: network.modelData.active
            color: Qt.alpha(Colours.palette.m3primary, 0.12)
            radius: Tokens.rounding.extraSmall
        }

        RowLayout {
            id: networkLayout

            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            anchors.leftMargin: Tokens.padding.largeIncreased
            anchors.rightMargin: Tokens.padding.largeIncreased
            spacing: Tokens.spacing.medium

            MaterialIcon {
                text: Icons.getNetworkIcon(network.modelData.strength)
                color: network.modelData.active ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                fontStyle: Tokens.font.icon.medium
                opacity: network.textOpacity
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                opacity: network.textOpacity

                StyledText {
                    Layout.fillWidth: true
                    text: network.modelData.ssid
                    color: network.modelData.active ? Colours.palette.m3primary : Colours.palette.m3onSurface
                    font: network.modelData.active ? Tokens.font.title.small : Tokens.font.body.small
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: {
                        const status = network.joining ? I18n.t("Connecting...") : network.modelData.active ? I18n.t("Connected")
                            : Nmcli.hasSavedProfile(network.modelData.ssid) ? I18n.t("Saved") : "";
                        const security = network.modelData.security || (I18n.isTurkish ? "Açık ağ" : "Open network");
                        return [status, security, network.band].filter(Boolean).join(" · ");
                    }
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.small
                    elide: Text.ElideRight
                }
            }

            StyledText {
                visible: root.width >= 390
                text: I18n.isTurkish ? "%" + network.modelData.strength : network.modelData.strength + "%"
                color: network.modelData.active ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                font: Tokens.font.label.small
                opacity: network.textOpacity
            }

            AnimLoader {
                sourceComp: network.joining ? loadingComp : iconComp

                Component {
                    id: iconComp

                    MaterialIcon {
                        text: network.modelData.active ? "settings" : network.modelData.isSecure ? "lock" : "lock_open"
                        color: network.modelData.active ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                        fontStyle: Tokens.font.icon.medium
                        opacity: network.textOpacity
                    }
                }

                Component {
                    id: loadingComp

                    LoadingIndicator {
                        implicitSize: Math.round(Tokens.font.icon.medium.pointSize * 1.3)
                    }
                }
            }
        }
    }

    Loader {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        active: Nmcli.scanning && root.width > 0 && root.list.count > 0
        sourceComponent: StyledProgressBar { indeterminate: true }
    }
}
