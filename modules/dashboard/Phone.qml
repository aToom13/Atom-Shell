pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import QtQuick.Shapes
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root

    required property ScreenState screenState

    implicitWidth: Tokens.sizes.dashboard.mediaTabWidth
    implicitHeight: Tokens.sizes.dashboard.mediaTabHeight

    readonly property color outline: Qt.alpha(Colours.palette.m3outline, 0.38)
    readonly property color surface: Colours.tPalette.m3surfaceContainer
    readonly property color accentSurface: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.12))
    readonly property bool adbDisabled: PhoneService.busy || !PhoneService.hasAdbRoute

    RowLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.large

        StyledRect {
            Layout.preferredWidth: Math.min(320, root.width * 0.34)
            Layout.fillHeight: true
            radius: Tokens.rounding.extraLarge
            border.color: root.outline

            gradient: Gradient {
                GradientStop { position: 0; color: root.accentSurface }
                GradientStop { position: 1; color: Colours.palette.m3surfaceContainer }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.extraSmall

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    StyledRect {
                        implicitWidth: 32
                        implicitHeight: 32
                        radius: Tokens.rounding.medium
                        color: Colours.palette.m3primaryContainer

                        MaterialIcon {
                            anchors.centerIn: parent
                            text: "smartphone"
                            color: Colours.palette.m3onPrimaryContainer
                            fontStyle: Tokens.font.icon.medium
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: PhoneService.deviceName
                            font: Tokens.font.title.small
                            color: Colours.palette.m3onSurface
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: PhoneService.adbReady ? PhoneService.modeLabel + " · " + (PhoneService.battery < 0 ? "—" : I18n.t("%1%").arg(PhoneService.battery)) : I18n.t("No ADB connection")
                            font: Tokens.font.label.small
                            color: Colours.palette.m3onSurfaceVariant
                            elide: Text.ElideRight
                        }
                    }

                    ActionIcon {
                        visible: PhoneService.usbConnected && !PhoneService.localConnected && !PhoneService.tailscaleConnected
                        icon: "wifi_tethering"
                        labelText: I18n.t("Prepare wireless ADB")
                        disabled: PhoneService.busy
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        onClicked: PhoneService.runAction("prepare-wireless", I18n.t("Wireless ADB ready"))
                    }

                    ActionIcon {
                        icon: PhoneService.webcamCamera === "back" ? "camera_rear" : "camera_front"
                        labelText: I18n.t("Camera control")
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        onClicked: PhoneService.openCameraControl()
                    }

                    ActionIcon {
                        icon: "refresh"
                        labelText: I18n.t("Refresh")
                        disabled: PhoneService.refreshing
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        onClicked: PhoneService.refresh(true)
                    }

                    StyledRect {
                        implicitWidth: batteryRow.implicitWidth + Tokens.padding.small * 2
                        implicitHeight: 26
                        radius: Tokens.rounding.large
                        color: root.surface
                        border.color: root.outline

                        RowLayout {
                            id: batteryRow

                            anchors.centerIn: parent
                            spacing: Tokens.spacing.extraSmall

                            MaterialIcon {
                                text: PhoneService.charging ? "battery_charging_full" : PhoneService.battery >= 0 && PhoneService.battery < 20 ? "battery_alert" : "battery_full"
                                color: PhoneService.battery >= 0 && PhoneService.battery < 20 ? Colours.palette.m3error : Colours.palette.m3primary
                            }

                            StyledText {
                                text: PhoneService.battery < 0 ? "—" : I18n.t("%1%").arg(PhoneService.battery)
                                font: Tokens.font.label.small
                                color: Colours.palette.m3onSurface
                                Accessible.name: I18n.t("Battery") + " " + text + (PhoneService.charging ? ", " + I18n.t("Charging") : "")
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    RouteStatus {
                        label: PhoneService.adbReady ? PhoneService.modeLabel : "ADB"
                        connected: PhoneService.adbReady
                        available: PhoneService.hasAdbRoute
                        detail: PhoneService.adbError || PhoneService.error || PhoneService.statusText
                    }

                    RouteStatus {
                        label: "KDE"
                        connected: PhoneService.kdeReachable
                        available: PhoneService.kdePaired
                    }

                    RouteStatus {
                        label: "Wi-Fi"
                        connected: PhoneService.localConnected
                        available: PhoneService.localAvailable
                    }

                    RouteStatus {
                        label: "TS"
                        connected: PhoneService.tailscaleConnected
                        available: PhoneService.tailscaleAvailable
                    }
                }

                StyledRect {
                    Layout.fillWidth: true
                    Layout.topMargin: Tokens.spacing.extraSmall
                    implicitHeight: 1
                    color: root.outline
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall

                    ModeButton {
                        glyph: "screen_share"
                        title: "Yansıt"
                        subtitle: PhoneService.mirroring ? PhoneService.mirrorStatus : (PhoneService.modeLabel || I18n.t("No ADB connection"))
                        active: PhoneService.mirroring
                        available: PhoneService.hasAdbRoute
                        onActivated: {
                            if (PhoneService.mirroring) {
                                PhoneService.closeMirror();
                            } else {
                                root.screenState.dashboard = false;
                                PhoneService.openMirror();
                            }
                        }
                    }

                    ModeButton {
                        glyph: "desktop_windows"
                        title: "DeX"
                        subtitle: PhoneService.dexRecovering ? qsTr("Bağlantı yeniden kuruluyor…")
                            : PhoneService.dexActive ? I18n.t("Open · Super+X") : I18n.t("Desktop · 1920×1080")
                        active: PhoneService.dexActive || PhoneService.dexRecovering
                        available: PhoneService.hasAdbRoute
                        onActivated: active ? PhoneService.stopDex() : PhoneService.startDex()
                    }

                    ModeButton {
                        glyph: "devices"
                        title: I18n.t("Second screen")
                        subtitle: PhoneService.screenStatus
                        active: PhoneService.screenActive || PhoneService.screenRecovering || PhoneService.screenCleanupPending
                        available: PhoneService.hasAdbRoute
                        onActivated: active ? PhoneService.stopScreen() : PhoneService.startScreen()
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall

                    StyledText {
                        text: I18n.t("Audio")
                        font: Tokens.font.label.small
                        color: Colours.palette.m3onSurfaceVariant
                    }

                    AudioOption { mode: "phone"; text: I18n.t("Phone") }
                    AudioOption { mode: "pc"; text: I18n.t("Computer") }
                    AudioOption { mode: "both"; text: I18n.t("Both") }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall

                    StyledText {
                        text: I18n.t("Route")
                        font: Tokens.font.label.small
                        color: Colours.palette.m3onSurfaceVariant
                    }

                    RouteOption { mode: "auto"; text: I18n.t("Auto") }
                    RouteOption { mode: "usb"; text: "USB" }
                    RouteOption { mode: "local"; text: I18n.t("Wi-Fi") }
                    RouteOption { mode: "tailscale"; text: "TS" }
                }

            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Tokens.spacing.small

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                ActionTile { glyph: "screenshot_monitor"; title: I18n.t("Screenshot"); action: "screenshot"; done: I18n.t("Screenshot saved") }
                ActionTile { glyph: "content_paste_go"; title: I18n.t("Send clipboard"); action: "clipboard"; done: I18n.t("Clipboard sent to phone"); needsKde: true }
                ActionTile { glyph: "call"; title: I18n.t("Answer call"); action: "answer"; done: I18n.t("Call answered") }
                ActionTile { glyph: "notifications_active"; title: I18n.t("Ring"); action: "ring"; done: I18n.t("Phone is ringing"); needsKde: true }
                ActionTile { glyph: "notifications"; title: I18n.t("Notifications"); action: "notifications"; done: I18n.t("Notification panel opened") }
            }

            StyledRect {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                radius: Tokens.rounding.large
                color: root.surface
                border.color: root.outline

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.padding.medium
                    anchors.rightMargin: Tokens.padding.medium
                    spacing: Tokens.spacing.small

                    StyledText {
                        Layout.fillWidth: true
                        text: I18n.t("Audio & media")
                        font: Tokens.font.label.large
                        color: Colours.palette.m3onSurface
                        elide: Text.ElideRight
                    }

                    ActionIcon {
                        icon: "skip_previous"
                        labelText: I18n.t("Previous")
                        disabled: root.adbDisabled
                        onClicked: PhoneService.runAction("media-previous", I18n.t("Previous track"))
                    }

                    ActionIcon {
                        icon: PhoneService.mediaPlaying ? "pause" : "play_arrow"
                        type: IconButton.Filled
                        labelText: PhoneService.mediaPlaying ? I18n.t("Pause") : I18n.t("Play")
                        disabled: root.adbDisabled
                        onClicked: PhoneService.runAction("media-play-pause", I18n.t("Action completed"))
                    }

                    ActionIcon {
                        icon: "skip_next"
                        labelText: I18n.t("Next")
                        disabled: root.adbDisabled
                        onClicked: PhoneService.runAction("media-next", I18n.t("Next track"))
                    }

                    StyledRect {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 26
                        Layout.leftMargin: Tokens.spacing.extraSmall
                        color: root.outline
                    }

                    MaterialIcon {
                        text: PhoneService.mediaVolume > 0 ? "volume_up" : "volume_off"
                        color: Colours.palette.m3onSurfaceVariant
                    }

                    StyledSlider {
                        Layout.preferredWidth: Math.min(root.width * 0.13, 144)
                        implicitHeight: 10
                        enabled: PhoneService.adbReady
                        activeFocusOnTab: enabled
                        Accessible.name: I18n.t("Phone volume")
                        interactionOnMove: false
                        stepSize: 1 / Math.max(1, PhoneService.mediaMaxVolume)
                        value: PhoneService.mediaVolume
                        onInteraction: value => PhoneService.setMediaVolume(value)
                        onMoved: PhoneService.setMediaVolume(value)
                    }

                    StyledText {
                        Layout.preferredWidth: 36
                        horizontalAlignment: Text.AlignRight
                        text: PhoneService.adbReady ? I18n.t("%1%").arg(Math.round(PhoneService.mediaVolume * 100)) : "—"
                        font: Tokens.font.label.small
                        color: Colours.palette.m3onSurfaceVariant
                    }
                }
            }

            Item {
                id: transfer

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 104

                readonly property bool highlighted: fileDrop.containsDrag || PhoneService.fileDragActive
                readonly property real frameRadius: Tokens.rounding.large

                StyledRect {
                    anchors.fill: parent
                    radius: transfer.frameRadius
                    color: transfer.highlighted ? root.accentSurface : root.surface
                }

                Shape {
                    anchors.fill: parent

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: transfer.highlighted ? Colours.palette.m3primary : root.outline
                        strokeWidth: 1
                        strokeStyle: ShapePath.DashLine
                        dashPattern: [5, 5]

                        PathRectangle {
                            x: 0.5
                            y: 0.5
                            width: transfer.width - 1
                            height: transfer.height - 1
                            radius: transfer.frameRadius
                        }
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Tokens.padding.medium
                    spacing: Tokens.spacing.extraSmall

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.extraSmall

                        RouteChip { mode: "auto"; text: I18n.t("Auto") }
                        RouteChip { mode: "usb"; text: "USB" }
                        RouteChip { mode: "local"; text: "Wi-Fi · LocalSend" }
                        RouteChip { mode: "tailscale"; text: "Tailscale" }

                        Item { Layout.fillWidth: true }

                        TextButton {
                            text: PhoneService.verifyTransfers ? I18n.t("Verify") + " ✓" : I18n.t("Verify")
                            font: Tokens.font.label.small
                            type: PhoneService.verifyTransfers ? TextButton.Filled : TextButton.Text
                            Layout.preferredHeight: 24
                            onClicked: PhoneService.verifyTransfers = !PhoneService.verifyTransfers
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: Tokens.spacing.medium

                        StyledRect {
                            implicitWidth: 45
                            implicitHeight: 45
                            radius: Tokens.rounding.medium
                            color: Colours.palette.m3primaryContainer

                            MaterialIcon {
                                anchors.centerIn: parent
                                text: "upload"
                                fontStyle: Tokens.font.icon.large
                                color: Colours.palette.m3onPrimaryContainer
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: PhoneService.transferRunning ? I18n.t("Transferring…") : I18n.t("File transfer")
                                font: Tokens.font.title.small
                                color: Colours.palette.m3onSurface
                                elide: Text.ElideRight
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: !PhoneService.transferRunning ? I18n.t("Drop files here to send them to your phone") : PhoneService.pendingTransfers.length === 1 ? PhoneService.fileName(PhoneService.pendingTransfers[0]) : I18n.t("%1 files", PhoneService.pendingTransfers.length)
                                font: Tokens.font.body.small
                                color: Colours.palette.m3onSurfaceVariant
                                elide: Text.ElideMiddle
                            }
                        }

                        IconTextButton {
                            icon: "folder_open"
                            text: qsTr("Telefon dosyaları")
                            type: IconTextButton.Tonal
                            activeFocusOnTab: true
                            disabled: !PhoneService.kdeReachable || PhoneService.busy
                            Accessible.name: text
                            onClicked: PhoneService.runAction("browse", qsTr("Telefon dosyaları açıldı"))
                        }

                        IconTextButton {
                            icon: "move_to_inbox"
                            text: I18n.t("Receive files")
                            type: IconTextButton.Tonal
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: text
                            Accessible.onPressAction: clicked()
                            Keys.onReturnPressed: clicked()
                            Keys.onSpacePressed: clicked()
                            onClicked: {
                                root.screenState.dashboard = false;
                                PhoneService.openReceive();
                            }
                        }
                    }

                    StyledProgressBar {
                        Layout.fillWidth: true
                        visible: PhoneService.transferRunning
                        indeterminate: visible
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: PhoneService.transferHistory.length > 0
                        text: {
                            const entry = PhoneService.transferHistory[0];
                            if (!entry)
                                return "";
                            const mark = entry.success ? (entry.verified === "sha256" ? " · SHA-256 ✓" : " · ✓") : " · ✗";
                            return entry.name + mark + " · " + entry.time;
                        }
                        font: Tokens.font.label.small
                        color: Colours.palette.m3onSurfaceVariant
                        elide: Text.ElideMiddle
                    }
                }

                DropArea {
                    id: fileDrop

                    anchors.fill: parent
                    onEntered: drag => drag.accepted = drag.hasUrls
                    onDropped: drop => {
                        if (drop.hasUrls) {
                            PhoneService.sendFiles(drop.urls);
                            drop.acceptProposedAction();
                        }
                    }
                }
            }
        }
    }

    component RouteStatus: RowLayout {
        id: route

        required property string label
        required property bool connected
        required property bool available
        property string detail: ""
        readonly property string stateLabel: connected ? I18n.t("Connected") : available ? I18n.t("Available") : I18n.t("No connection")

        spacing: Tokens.spacing.extraSmall

        StyledRect {
            implicitWidth: 7
            implicitHeight: 7
            radius: width / 2
            color: route.connected ? Colours.palette.m3primary : route.available ? Colours.palette.m3secondary : Colours.palette.m3surfaceContainerHighest
            border.color: route.connected ? Colours.palette.m3primary : Colours.palette.m3outline
        }

        StyledText {
            text: route.label
            font: Tokens.font.label.small
            color: route.connected ? Colours.palette.m3onSurface : Colours.palette.m3onSurfaceVariant
            Accessible.name: route.label + ", " + route.stateLabel
        }

        HoverHandler { id: routeHover }
        Controls.ToolTip.visible: routeHover.hovered
        Controls.ToolTip.delay: 500
        Controls.ToolTip.text: detail || stateLabel
    }

    component RouteChip: TextButton {
        id: chip

        required property string mode

        Layout.preferredHeight: 24
        horizontalPadding: Tokens.padding.small
        verticalPadding: 0
        font: Tokens.font.label.small
        type: PhoneService.transferRoute === mode ? TextButton.Filled : TextButton.Text
        activeFocusOnTab: true
        Accessible.role: Accessible.RadioButton
        Accessible.name: text
        Accessible.checked: PhoneService.transferRoute === mode
        onClicked: PhoneService.transferRoute = mode
    }

    component RouteOption: TextButton {
        id: routeOption

        required property string mode

        Layout.preferredHeight: 20
        horizontalPadding: Tokens.padding.extraSmall
        verticalPadding: 0
        font: Tokens.font.label.small
        type: PhoneService.connectionRoute === mode ? TextButton.Filled : TextButton.Text
        onClicked: PhoneService.selectRoute(mode)
    }

    component ModeButton: ButtonBase {
        id: mode

        required property string glyph
        required property string title
        required property string subtitle
        required property bool active
        property bool available: true

        signal activated()

        Layout.fillWidth: true
        implicitWidth: 1
        implicitHeight: 34
        type: ButtonBase.Tonal
        checked: active
        disabled: (!available && !active) || PhoneService.featureBusy
        inactiveColour: root.surface
        inactiveOnColour: Colours.palette.m3onSurface
        activeColour: Qt.tint(root.surface, Qt.alpha(Colours.palette.m3primary, 0.16))
        activeOnColour: Colours.palette.m3onSurface
        border.color: active ? Colours.palette.m3primary : root.outline
        activeFocusOnTab: !disabled
        Accessible.role: Accessible.Button
        Accessible.name: title + ", " + subtitle
        Accessible.onPressAction: if (!disabled) activated()
        Keys.onReturnPressed: if (!disabled) activated()
        Keys.onSpacePressed: if (!disabled) activated()
        onClicked: activated()

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Tokens.padding.small
            anchors.rightMargin: Tokens.padding.small
            spacing: Tokens.spacing.small

            MaterialIcon {
                text: mode.glyph
                color: Colours.palette.m3primary
                fontStyle: Tokens.font.icon.medium
            }

            StyledText {
                Layout.fillWidth: true
                text: mode.title
                font: Tokens.font.label.large
                color: mode.onColour
                elide: Text.ElideRight
            }

            StyledText {
                text: mode.active ? I18n.t("Stop") : I18n.t("Start")
                font: Tokens.font.label.small
                color: mode.onColour
                opacity: 0.8
            }
        }
    }

    component AudioOption: TextButton {
        id: option

        required property string mode

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: 24
        horizontalPadding: Tokens.padding.extraSmall
        verticalPadding: 0
        font: Tokens.font.label.small
        type: PhoneService.mirrorAudio === mode ? TextButton.Filled : TextButton.Text
        disabled: PhoneService.mirroring
        activeFocusOnTab: !disabled
        Accessible.role: Accessible.RadioButton
        Accessible.name: text
        Accessible.checked: PhoneService.mirrorAudio === mode
        Accessible.onPressAction: if (!disabled) clicked()
        Keys.onReturnPressed: if (!disabled) clicked()
        Keys.onSpacePressed: if (!disabled) clicked()
        onClicked: PhoneService.mirrorAudio = mode
    }

    component ActionIcon: IconButton {
        id: button

        required property string labelText

        type: IconButton.Tonal
        padding: Tokens.padding.extraSmall
        activeFocusOnTab: !disabled
        Accessible.role: Accessible.Button
        Accessible.name: labelText
        Accessible.onPressAction: if (!disabled) clicked()
        Keys.onReturnPressed: if (!disabled) clicked()
        Keys.onSpacePressed: if (!disabled) clicked()
        Controls.ToolTip.visible: hovered
        Controls.ToolTip.delay: 500
        Controls.ToolTip.text: labelText
    }

    component ActionTile: ButtonBase {
        id: tile

        required property string glyph
        required property string title
        required property string action
        required property string done
        property bool needsKde: false

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.minimumWidth: 0
        implicitWidth: 102
        implicitHeight: 58
        type: ButtonBase.Tonal
        inactiveColour: root.surface
        inactiveOnColour: Colours.palette.m3onSurface
        border.color: activeFocus ? Colours.palette.m3primary : root.outline
        disabled: PhoneService.busy || (needsKde ? !PhoneService.kdeReachable : !PhoneService.hasAdbRoute)
        activeFocusOnTab: !disabled
        Accessible.role: Accessible.Button
        Accessible.name: title
        Accessible.onPressAction: if (!disabled) clicked()
        Keys.onReturnPressed: if (!disabled) clicked()
        Keys.onSpacePressed: if (!disabled) clicked()
        onClicked: PhoneService.runAction(action, done)

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Tokens.padding.extraSmall
            spacing: 0

            Item { Layout.fillHeight: true }

            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: tile.glyph
                color: tile.disabled ? tile.onColour : Colours.palette.m3primary
            }

            StyledText {
                Layout.fillWidth: true
                text: tile.title
                font: Tokens.font.label.small
                color: tile.onColour
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }

            Item { Layout.fillHeight: true }
        }
    }
}
