pragma Singleton

import QtQuick
import Quickshell
import qs.services

QtObject {
    // A scan can destroy or replace the AccessPoint while the user is typing.
    function handleConnect(network, onPasswordNeeded): void {
        if (!network || Nmcli.pendingConnection)
            return;
        const {ssid, bssid, security} = network;
        const target = {ssid, bssid, security};
        const protectedNetwork = network.isSecure && !/^(owe(?:-?tm)?|enhanced\s*open)$/i.test(security);
        const prompt = () => {
            if (/802\.1x|enterprise|eap/i.test(security))
                Quickshell.execDetached(["python3", Quickshell.shellDir + "/utils/default_apps.py", "launch", "Terminal", "--", "nmtui", "edit"]);
            else
                onPasswordNeeded(target);
        };
        if (protectedNetwork && !Nmcli.hasSavedProfile(ssid)) {
            prompt();
            return;
        }
        Nmcli.connectWireless(ssid, "", bssid, result => {
            if (result.needsPassword && protectedNetwork)
                prompt();
        });
    }

    function passwordError(security, password): string {
        if (!password || /[\r\n\0]/.test(password))
            return qsTr("Enter a valid password");
        if (/WPA/i.test(security) && !/^(WPA3|SAE)$/i.test(security)
                && (password.length < 8 || (password.length > 63 && !/^[a-f0-9]{64}$/i.test(password))))
            return qsTr("Use 8–63 characters or 64 hexadecimal digits");
        return "";
    }

    function connectWithPassword(network, password, onResult): void {
        const current = Nmcli.findNetwork(network.ssid);
        const bssid = current && current.security === network.security ? current.bssid : network.bssid;
        Nmcli.connectWireless(network.ssid, password, bssid, onResult, network.uuid || "");
    }
}
