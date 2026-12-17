import QtQuick

WheelHandler {
    required property Flickable view
    parent: view
    target: null
    enabled: !!view && view.interactive
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    acceptedModifiers: Qt.NoModifier

    onWheel: event => {
        event.accepted = false;
        // Wayland may report a touchpad as a mouse with pixel deltas.
        const pixels = event.pixelDelta;
        const touch = pixels.y || event.phase !== Qt.NoScrollPhase || event.device?.type === PointerDevice.TouchPad;
        const delta = touch ? 3 * (pixels.y || event.angleDelta.y / 2) : event.angleDelta.y * 0.6;
        if (!delta || Math.abs(pixels.x) > Math.abs(pixels.y))
            return;
        const top = view.originY - view.topMargin;
        const bottom = view.originY + view.contentHeight + view.bottomMargin - view.height;
        if (bottom <= top)
            return;
        const y = Math.max(top, Math.min(bottom, view.contentY - delta));
        if (y === view.contentY)
            return;
        view.cancelFlick();
        view.contentY = y;
        event.accepted = true;
    }
}
