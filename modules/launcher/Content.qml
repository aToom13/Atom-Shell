pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.launcher.services

Item {
    id: root

    required property ScreenState screenState
    required property var panels
    required property real maxHeight

    readonly property int padding: Tokens.padding.large
    readonly property int rounding: Tokens.rounding.extraLarge
    property string openError

    implicitWidth: listWrapper.width + padding * 2
    implicitHeight: search.height + openStatus.height + listWrapper.height + padding + search.anchors.bottomMargin

    function openTarget(input: string): bool {
        if (/[\r\n\x00]/.test(input))
            return false;

        let path = input;
        if (input.startsWith("file:///")) {
            try {
                path = decodeURIComponent(input.slice(7));
            } catch (error) {
                return false;
            }
        } else if (input.startsWith("~/")) {
            path = Paths.home + input.slice(1);
        }
        if (!path.startsWith("/") || path.includes("\x00"))
            return false;

        if (!opener.running) {
            search.text = input;
            openError = "";
            opener.imagePaste = false;
            opener.submittedText = input;
            opener.exec(["sh", "-c", 'test -e "$1" || exit 3; exec gio open -- "$1"', "launcher-open", path]);
        }
        return true;
    }

    LinkActions {
        id: links

        input: search.text
        onDone: root.screenState.launcher = false
    }

    Process {
        id: opener

        property string submittedText
        property bool imagePaste

        onExited: (code, status) => {
            if (!root.screenState.launcher || search.text !== submittedText)
                return;
            if (status === 0 && code === 0) {
                root.screenState.launcher = false;
            } else if (!imagePaste || status !== 0 || code !== 2) {
                root.openError = imagePaste ? "Could not open clipboard image"
                    : code === 3 ? "File or folder not found" : "Could not open the file or folder";
            }
        }
    }

    Item {
        id: listWrapper

        implicitWidth: list.width
        implicitHeight: list.height + root.padding

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: openStatus.top
        anchors.bottomMargin: root.padding

        ContentList {
            id: list

            content: root
            screenState: root.screenState
            panels: root.panels
            maxHeight: root.maxHeight - search.implicitHeight - openStatus.height - root.padding * 3
            search: search
            linkActions: links
            padding: root.padding
            rounding: root.rounding
        }
    }

    StyledText {
        id: openStatus

        anchors.left: search.left
        anchors.right: search.right
        anchors.bottom: search.top
        height: root.openError ? contentHeight + Tokens.spacing.small : 0
        visible: root.openError !== ""
        text: root.openError ? I18n.t(root.openError) : ""
        color: Colours.palette.m3error
        font: Tokens.font.body.small
        Accessible.role: Accessible.StaticText
    }

    SearchBar {
        id: search

        objectName: "launcherSearch"

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: root.padding
        anchors.bottomMargin: CUtils.clamp(root.padding - Config.border.thickness, 0, root.padding)

        topPadding: Math.round((Tokens.padding.medium + Tokens.padding.large) / 2)
        bottomPadding: Math.round((Tokens.padding.medium + Tokens.padding.large) / 2)

        placeholderText: qsTr("Type \"%1\" for commands").arg(GlobalConfig.launcher.actionPrefix)

        onTextChanged: root.openError = ""

        onAccepted: {
            if (links.url) {
                links.activate(list.currentList?.currentItem?.modelData);
                return;
            }
            if (root.openTarget(text))
                return;

            const currentItem = list.currentList?.currentItem;
            if (currentItem) {
                if (list.showWallpapers) {
                    if (Colours.scheme === "dynamic" && currentItem.modelData.path !== Wallpapers.actualCurrent)
                        Wallpapers.previewColourLock = true;
                    Wallpapers.setWallpaper(currentItem.modelData.path);
                    root.screenState.launcher = false;
                } else if (text.startsWith(GlobalConfig.launcher.actionPrefix)) {
                    if (text.startsWith(`${GlobalConfig.launcher.actionPrefix}calc `))
                        currentItem.onClicked();
                    else
                        currentItem.modelData.onClicked(list.currentList);
                } else {
                    if (currentItem.modelData.isFolder)
                        list.currentList.toggleFolder(currentItem.modelData.id);
                    else {
                        Apps.launch(currentItem.modelData);
                        root.screenState.launcher = false;
                    }
                }
            }
        }

        Keys.onUpPressed: list.currentList?.decrementCurrentIndex()
        Keys.onDownPressed: list.currentList?.incrementCurrentIndex()

        Keys.onEscapePressed: {
            if (links.mode)
                links.mode = "";
            else
                root.screenState.launcher = false;
        }

        Keys.onPressed: event => {
            if (event.matches(StandardKey.Paste)) {
                if (event.isAutoRepeat) {
                    event.accepted = true;
                    return;
                }
                const input = Quickshell.clipboardText;
                const url = links.urlFor(input);
                if (url) {
                    links.mode = "";
                    search.text = url;
                    if (list.currentList)
                        list.currentList.currentIndex = 0;
                    event.accepted = true;
                } else if (root.openTarget(input)) {
                    event.accepted = true;
                } else if (!input && !opener.running) {
                    root.openError = "";
                    opener.imagePaste = true;
                    opener.submittedText = search.text;
                    opener.exec(["python3", `${Quickshell.shellDir}/utils/open_clipboard_image.py`]);
                    event.accepted = true;
                }
                return;
            }

            if (!GlobalConfig.launcher.vimKeybinds)
                return;

            if (event.modifiers & Qt.ControlModifier) {
                if (event.key === Qt.Key_J || event.key === Qt.Key_N) {
                    list.currentList?.incrementCurrentIndex();
                    event.accepted = true;
                } else if (event.key === Qt.Key_K || event.key === Qt.Key_P) {
                    list.currentList?.decrementCurrentIndex();
                    event.accepted = true;
                }
            } else if (event.key === Qt.Key_Tab) {
                list.currentList?.incrementCurrentIndex();
                event.accepted = true;
            } else if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                list.currentList?.decrementCurrentIndex();
                event.accepted = true;
            }
        }

        Component.onCompleted: forceActiveFocus()

        Connections {
            function onLauncherChanged(): void {
                if (!root.screenState.launcher)
                    search.text = "";
            }

            function onSessionChanged(): void {
                if (!root.screenState.session)
                    search.forceActiveFocus();
            }

            target: root.screenState
        }
    }
}
