import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "modules" as Modules
import qs.services

ShellRoot {
    id: root

    property alias hibernation: hibernation

    Modules.HibernationController {
        id: hibernation

        armed: false
        policyEnabled: false
        powerCommand: ["/usr/bin/false"]
        onDialogActionPreviewed: stage => console.log("HIBERNATION_PREVIEW_ACTION " + stage)
    }

    IpcHandler {
        target: "hibernationPreview"
        function prompt(): void { hibernation.previewDialog("prompt"); }
        function reserve(): void { hibernation.previewDialog("reserve"); }
        function close(): void { hibernation.closeDialog(); }
        function status(): string { return JSON.stringify({visible: hibernation.dialogVisible, stage: hibernation.dialogStage, countdown: hibernation.dialogCountdown, previewOnly: hibernation.dialogPreviewOnly}); }
    }

    PanelWindow {
        id: preview

        screen: Quickshell.screens[0]
        visible: hibernation.dialogVisible
        color: "transparent"
        WlrLayershell.namespace: "caelestia-hibernation-dialog"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        mask: visible ? null : emptyMask
        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true

        Region { id: emptyMask }

        Modules.HibernationDialog {
            hibernation: root.hibernation
            screenState: ShellState.forScreen(preview.screen)
        }
    }

    Component.onCompleted: hibernation.previewDialog("prompt")
}
