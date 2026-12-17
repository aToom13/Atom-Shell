import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    title: qsTr("Apps")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader {
            first: true
            text: qsTr("Default applications")
        }

        NavRow {
            first: true
            last: true
            icon: "app_registration"
            text: qsTr("Default applications")
            subtext: I18n.t("Terminal, browser, file manager, file types and links")
            onClicked: root.nState.openSubPage(4)
        }

        SectionHeader { text: qsTr("Library") }

        NavRow {
            first: true
            last: true
            icon: "apps"
            text: qsTr("All apps")
            subtext: qsTr("Browse installed apps, set favourites and hidden")
            onClicked: root.nState.openSubPage(1)
        }

        SectionHeader { text: qsTr("System integration") }

        NavRow {
            first: true
            last: true
            icon: "rocket_launch"
            text: qsTr("Autostart applications")
            subtext: qsTr("Choose which apps start with your session")
            onClicked: root.nState.openSubPage(3)
        }
    }
}
