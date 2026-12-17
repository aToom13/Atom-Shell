pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services
import qs.utils

ColumnLayout {
    id: root

    required property var network
    signal dismissed()
    readonly property bool busy: !!Nmcli.pendingConnection

    spacing: Tokens.spacing.medium

    function submit(): void {
        const target = network;
        if (!target || busy)
            return;
        field.errorText = NetworkConnection.passwordError(target.security, field.text);
        field.isError = !!field.errorText;
        if (field.isError) {
            field.forceActiveFocus();
            return;
        }
        NetworkConnection.connectWithPassword(target, field.text, result => {
            if (!root || root.network !== target || !root.visible)
                return;
            if (result.success) {
                root.dismissed();
                return;
            }
            field.errorText = result.needsPassword ? qsTr("Check the password and try again") : qsTr("Could not connect. Try again.");
            field.isError = true;
            field.forceActiveFocus();
        });
        field.clear();
        field.echoMode = TextInput.Password;
    }

    onNetworkChanged: {
        field.clear();
        field.isError = false;
    }
    Keys.onEscapePressed: dismissed()

    StyledTextField {
        id: field

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        placeholderText: qsTr("Password")
        leadingIcon: "key"
        echoMode: TextInput.Password
        trailingIcon: echoMode === TextInput.Password ? "visibility" : "visibility_off"
        trailingIconClickable: true
        onTrailingIconClicked: echoMode = echoMode === TextInput.Password ? TextInput.Normal : TextInput.Password
        inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
        readOnly: root.busy
        supportingText: root.busy ? qsTr("Connecting…") : qsTr("Enter this network’s password")
        onAccepted: root.submit()
        Component.onCompleted: forceActiveFocus()
    }

    RowLayout {
        Layout.alignment: Qt.AlignRight
        spacing: Tokens.spacing.small
        TextButton {
            type: TextButton.Tonal
            text: root.busy ? qsTr("Close") : qsTr("Cancel")
            onClicked: root.dismissed()
        }
        TextButton {
            type: TextButton.Filled
            stateLayer.disabled: root.busy || !field.text.length
            text: qsTr("Connect")
            onClicked: root.submit()
        }
    }
}
