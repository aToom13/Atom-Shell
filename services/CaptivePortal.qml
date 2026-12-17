pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property string device: Nmcli.wirelessInterfaces.find(i => Nmcli.isConnectedState(i.state))?.device ?? ""
    readonly property bool connected: Nmcli.wifiEnabled && !!device
    property bool available
    property int revision

    function check(): void {
        const request = ++revision;
        if (!connected) {
            available = false;
            return;
        }
        // Global connectivity may be "full" over Ethernet while Wi-Fi needs login.
        Nmcli.executeCommand(["-g", "GENERAL.IP4-CONNECTIVITY,GENERAL.IP6-CONNECTIVITY", "device", "show", device], result => {
            if (request === revision)
                root.available = result.success && /^2\b/m.test(result.output);
        });
    }

    function openLogin(): void {
        // Only the browser follows redirects, including relative ones.
        if (connected)
            Quickshell.execDetached(["xdg-open", "http://network-test.debian.org/nm"]);
    }

    Component.onCompleted: check()

    Connections {
        target: Nmcli
        function onWirelessInterfacesChanged(): void { root.check(); }
        function onWifiEnabledChanged(): void { root.check(); }
        function onConnectivityChanged(): void { root.check(); }
    }
}
