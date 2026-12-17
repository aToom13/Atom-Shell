pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

// Sub-page for manually adding a (typically hidden) Wi-Fi network. Reached from
// the "Add network" row on NetworkPage via nState.openSubPage.
PageBase {
    id: root

    // Security model: WPA2 Personal, WPA3 Personal and open.
    readonly property bool secured: securitySelect.active !== noneItem
    readonly property string securityMode: securitySelect.active === saeItem ? "sae" : secured ? "wpa-psk" : "none"
    readonly property bool connecting: !!Nmcli.pendingConnection
    property bool failed: false

    function submit(): void {
        if (root.connecting) return;
        const ssid = ssidField.text;
        if (ssid.length === 0) {
            ssidField.isError = true;
            ssidField.forceActiveFocus();
            return;
        }
        passwordField.errorText = NetworkConnection.passwordError(root.secured && root.securityMode === "sae" ? "SAE" : "WPA", passwordField.text);
        if (root.secured && passwordField.errorText) {
            passwordField.isError = true;
            passwordField.forceActiveFocus();
            return;
        }

        root.failed = false;

        Nmcli.addHiddenNetwork(ssid, root.secured ? passwordField.text : "", root.securityMode, hiddenToggle.checked, result => {
            if (!root?.visible || root.nState.subPageIdxStack[root.nState.subPageIdxStack.length - 1] !== 2) return;
            if (result && result.success) {
                root.nState.closeSubPage();
            } else {
                root.failed = true;
                if (root.secured) passwordField.forceActiveFocus();
            }
        });
        passwordField.clear();
    }

    title: qsTr("Add network")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large


        StyledTextField {
            id: ssidField

            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.extraSmall
            placeholderText: qsTr("Network name (SSID)")
            supportingText: qsTr("e.g. MyHiddenNetwork")
            leadingIcon: "wifi"
            errorText: qsTr("Network name is required")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText

            onAccepted: root.secured ? passwordField.forceActiveFocus() : root.submit()
        }

        ToggleRow {
            id: hiddenToggle

            first: true
            text: qsTr("Hidden network")
            subtext: qsTr("Actively probe for a network that doesn't broadcast its name")
            checked: true
        }

        SelectRow {
            id: securitySelect

            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing
            last: !root.secured
            label: qsTr("Security")
            fallbackText: qsTr("WPA/WPA2/WPA3 Personal")
            fallbackIcon: "lock"

            menuItems: [
                MenuItem {
                    icon: "lock"
                    text: qsTr("WPA/WPA2/WPA3 Personal")
                },
                MenuItem {
                    id: saeItem

                    icon: "shield_lock"
                    text: qsTr("WPA3 Personal (SAE)")
                },
                MenuItem {
                    id: noneItem

                    icon: "lock_open"
                    text: qsTr("None (open)")
                }
            ]

            Behavior on bottomLeftRadius {
                Anim {
                    type: Anim.DefaultEffects
                }
            }

            Behavior on bottomRightRadius {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.bottomMargin: root.secured ? 0 : -parent.spacing
            implicitHeight: root.secured ? passwordField.implicitHeight : 0
            opacity: root.secured ? 1 : 0

            Behavior on Layout.bottomMargin {
                Anim {
                    type: Anim.DefaultEffects
                }
            }

            Behavior on implicitHeight {
                Anim {
                    type: Anim.DefaultEffects
                }
            }

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }

            StyledTextField {
                id: passwordField

                anchors.left: parent.left
                anchors.right: parent.right

                enabled: root.secured && !root.connecting
                placeholderText: qsTr("Password")
                leadingIcon: "key"
                echoMode: TextInput.Password
                supportingText: root.securityMode === "sae" ? qsTr("Enter this network’s password") : qsTr("Personal Wi-Fi passwords are at least 8 characters")

                onAccepted: root.submit()
            }
        }

        StyledText {
            visible: root.failed
            text: qsTr("Connection failed. Check the network settings and try again.")
            color: Colours.palette.m3error
        }

        RowLayout {
            Layout.alignment: Qt.AlignRight
            Layout.topMargin: Tokens.spacing.extraSmall - parent.spacing
            spacing: Tokens.spacing.small

            TextButton {
                Layout.fillHeight: true
                isRound: true
                horizontalPadding: Tokens.padding.extraLarge
                type: TextButton.Tonal
                text: qsTr("Cancel")
                onClicked: root.nState.closeSubPage()
            }

            // Connect button — swaps to a loading spinner while connecting,
            // matching the Wi-Fi list connect animation.
            ButtonBase {
                id: connectBtn

                shapeMorph: true
                isRound: true
                inactiveColour: Colours.palette.m3primary
                inactiveOnColour: Colours.palette.m3onPrimary
                stateLayer.disabled: root.connecting || ssidField.text.trim().length === 0

                implicitWidth: connectMetrics.width + Tokens.padding.extraLarge * 2
                implicitHeight: connectMetrics.height + Tokens.padding.medium * 2

                onClicked: {
                    if (!root.connecting && ssidField.text.trim().length > 0)
                        root.submit();
                }

                TextMetrics {
                    id: connectMetrics

                    text: qsTr("Connect")
                    font: connectBtn.font
                }

                AnimLoader {
                    id: connectContent

                    anchors.centerIn: parent
                    sourceComp: root.connecting ? connectLoadingComp : connectTextComp
                    outAnimType: Anim.SlowEffects
                    inAnimType: Anim.SlowEffects
                }

                Component {
                    id: connectLoadingComp

                    LoadingIndicator {
                        implicitSize: Math.round(Tokens.font.body.medium.pointSize * 1.4)
                        color: connectBtn.onColour
                    }
                }

                Component {
                    id: connectTextComp

                    StyledText {
                        text: connectMetrics.text
                        font: connectBtn.font
                        color: connectBtn.onColour
                    }
                }
            }
        }
    }
}
