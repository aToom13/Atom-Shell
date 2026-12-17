import QtQuick

QtObject {
    property string currentName
    property bool hasCurrent
    property var passwordNetwork: null

    onCurrentNameChanged: {
        if (currentName !== "wirelesspassword")
            passwordNetwork = null;
    }
    onHasCurrentChanged: {
        if (!hasCurrent)
            passwordNetwork = null;
    }

    signal detachRequested(mode: string)
}
