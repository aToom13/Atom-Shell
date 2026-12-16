pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.components
import qs.services

Variants {
    model: Screens.screens

    Scope {
        id: scope

        required property ShellScreen modelData
        readonly property alias screenState: state

        Exclusions {
            screen: scope.modelData
            bar: content.bar
        }

        ContentWindow {
            id: content

            screen: scope.modelData
            screenState: state
        }

        // Keep state alive until the windows in this scope are destroyed.
        ScreenState {
            id: state

            modelData: scope.modelData
        }
    }
}
