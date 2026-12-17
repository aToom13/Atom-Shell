import QtQuick
import Quickshell.Services.UPower
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root

    required property color colour

    readonly property bool hasBattery: UPower.displayDevice.isLaptopBattery
    readonly property bool charging: [UPowerDeviceState.Charging, UPowerDeviceState.FullyCharged, UPowerDeviceState.PendingCharge].includes(UPower.displayDevice.state)
    readonly property real level: BatteryEstimator.displayPercentage
    readonly property color batteryColour: UPower.onBattery && level <= 0.2 ? Colours.palette.m3error : colour

    implicitWidth: profileIcon.implicitWidth
    implicitHeight: profileIcon.implicitHeight

    Accessible.role: Accessible.Indicator
    Accessible.name: hasBattery ? `${I18n.t("Battery")} ${BatteryEstimator.displayPercent}%` : I18n.t("Power profile: %1", PowerProfile.toString(PowerProfiles.profile))
    Accessible.description: UPower.displayDevice.state === UPowerDeviceState.Charging ? I18n.t("Charging") : ""

    MaterialIcon {
        id: profileIcon

        anchors.centerIn: parent
        visible: !root.hasBattery
        animate: true
        text: {
            if (PowerProfiles.profile === PowerProfile.PowerSaver)
                return "energy_savings_leaf";
            if (PowerProfiles.profile === PowerProfile.Performance)
                return "rocket_launch";
            return "balance";
        }
        color: root.colour
        fill: 1
    }

    Rectangle {
        id: battery

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: root.charging ? -3 : 0
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        visible: root.hasBattery
        width: Math.round(root.width * 0.56)
        height: Math.round(root.height * 0.82)
        radius: 3
        color: "transparent"
        border.color: root.batteryColour

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            width: Math.round(parent.width * 0.45)
            height: 2
            radius: 1
            color: root.batteryColour
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 2
            height: (parent.height - 4) * root.level
            radius: 1
            color: root.batteryColour

            Behavior on height {
                Anim {}
            }
        }
    }

    MaterialIcon {
        anchors.left: battery.right
        anchors.leftMargin: -2
        anchors.verticalCenter: battery.verticalCenter
        visible: root.hasBattery && root.charging
        text: "bolt"
        fontStyle: Tokens.font.icon.size(profileIcon.fontStyle.pointSize * 0.65).build()
        color: root.batteryColour
        fill: 1
    }
}
