pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var network: nState.pendingPasswordNetwork

    title: qsTr("Wi-Fi password")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        ConnectedRect {
            Layout.fillWidth: true
            first: true
            last: true
            implicitHeight: networkLayout.implicitHeight + Tokens.padding.large * 2

            RowLayout {
                id: networkLayout

                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.large

                MaterialIcon {
                    text: "wifi_lock"
                    fontStyle: Tokens.font.icon.extraLarge
                    color: Colours.palette.m3primary
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: root.network?.ssid ?? ""
                        font: Tokens.font.title.medium
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.network?.security || qsTr("Secured network")
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.small
                        elide: Text.ElideRight
                    }
                }
            }
        }

        WifiPasswordForm {
            Layout.fillWidth: true
            network: root.network
            onDismissed: {
                if (root.nState.subPageIdxStack[root.nState.subPageIdxStack.length - 1] === 7) {
                    root.nState.pendingPasswordNetwork = null;
                    root.nState.closeSubPage();
                }
            }
        }
    }
}
