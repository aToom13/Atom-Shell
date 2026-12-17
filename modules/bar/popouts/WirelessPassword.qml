pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls

ColumnLayout {
    id: root

    required property PopoutState popouts

    implicitWidth: 400
    spacing: Tokens.spacing.large
    enabled: popouts.currentName === "wirelesspassword"

    StyledText {
        Layout.fillWidth: true
        text: root.popouts.passwordNetwork?.ssid ?? ""
        font: Tokens.font.title.medium
        elide: Text.ElideRight
    }

    WifiPasswordForm {
        Layout.fillWidth: true
        network: root.popouts.passwordNetwork
        onDismissed: root.popouts.currentName = "network"
    }
}
