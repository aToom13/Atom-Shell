pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import qs.services
import qs.utils

Singleton {
    id: root

    readonly property string binDir: Quickshell.env("ATOM_BIN_DIR") || Quickshell.env("ATOM_SHELL_BIN_HOME") || Paths.home + "/.local/bin"
    readonly property string controlCommand: binDir + "/phone-control"

    property bool ready: false
    property bool adbReady: false
    property bool kdeReachable: false
    property bool kdePaired: false
    property string kdeAddress: ""
    property string kdeTransport: ""
    property bool charging: false
    property bool refreshing: false
    property bool fileDragActive: false
    property bool transferRunning: false
    property var pendingTransfers: []
    property var transferHistory: []
    property int battery: -1
    property string mode: "none"
    property string target: ""
    property string deviceName: I18n.t("Phone")
    property string error: ""
    property string adbError: ""
    property var transports: ({})
    property bool mediaAvailable: false
    property bool mediaPlaying: false
    property string mediaPackage: ""
    property string mediaTitle: ""
    property string mediaArtist: ""
    property string mediaAlbum: ""
    property string mediaArtUrl: ""
    readonly property string mediaTrack: mediaTitle ? JSON.stringify([mediaTitle, mediaArtist]) : ""
    property string requestedMediaTrack: ""
    property real mediaPosition: 0
    property real mediaDuration: 0
    property real mediaBpm: 0
    property int mediaVolumeIndex: 0
    property int mediaMaxVolume: 15
    property int pendingVolumeIndex: -1
    property int volumeRevision: 0
    property string mirrorAudio: "pc"
    property string connectionRoute: "auto"
    property string transferRoute: "auto"
    property bool verifyTransfers: true
    property var features: ({})
    readonly property bool dexActive: features.dex ? (features.dex.active ?? false) : false
    readonly property bool dexRecovering: features.dex?.recovering ?? false
    readonly property bool screenActive: features.screen ? (features.screen.active ?? false) : false
    readonly property bool screenRecovering: features.screen?.recovering ?? false
    readonly property string screenDataRoute: features.screen?.data_route ?? ""
    readonly property string screenStatus: screenRecovering ? qsTr("Bağlantı yeniden kuruluyor…")
        : screenDataRoute === "usb" ? "Moonlight · USB" : screenDataRoute === "local" ? "Moonlight · Wi-Fi"
        : screenDataRoute === "tailscale" ? "Moonlight · Tailscale" : "Sunshine · Moonlight"
    readonly property bool screenCleanupPending: features.screen?.cleanup_pending ?? false
    readonly property bool webcamActive: features.webcam ? (features.webcam.active ?? false) : false
    readonly property string webcamCamera: features.webcam ? (features.webcam.camera ?? "front") : "front"
    readonly property bool featureBusy: featureProc.running
    property string selectedMediaSource: "auto"
    readonly property bool mediaPanelOpen: Screens.screens.some(screen => ShellState.forScreen(screen)?.dashboard ?? false)

    onMediaPanelOpenChanged: {
        if (mediaPanelOpen) {
            refreshMedia();
            refreshMediaArt();
        }
    }

    onMediaTrackChanged: {
        mediaArtUrl = "";
        mediaBpm = 0;
        requestedMediaTrack = "";
    }

    readonly property real mediaVolume: mediaMaxVolume > 0 ? mediaVolumeIndex / mediaMaxVolume : 0

    readonly property bool usbConnected: transports.usb?.connected ?? false
    readonly property bool usbAvailable: transports.usb?.available ?? false
    readonly property bool localConnected: transports.local?.connected ?? false
    readonly property bool localAvailable: transports.local?.available ?? false
    readonly property bool tailscaleConnected: transports.tailscale?.connected ?? false
    readonly property bool tailscaleAvailable: transports.tailscale?.available ?? false
    readonly property bool kdeHasLocalIp: kdeReachable && kdeAddress !== "" && !/^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\./.test(kdeAddress)
    readonly property bool hasAdbRoute: adbReady || usbAvailable || localAvailable || tailscaleAvailable
    readonly property bool busy: actionProc.running || featureProc.running
    readonly property bool mirroring: mirrorProc.running
    property string mirrorRoute: ""
    readonly property string mirrorStatus: mirrorRoute === "reconnecting" ? qsTr("Bağlantı yeniden kuruluyor…")
        : mirrorRoute === "usb" ? "USB" : mirrorRoute === "local" ? I18n.t("Wi-Fi")
        : mirrorRoute === "tailscale" ? "Tailscale" : I18n.t("Mirroring")
    readonly property string modeLabel: mode === "usb" ? "USB" : mode === "local" ? I18n.t("Wi-Fi") : mode === "tailscale" ? "Tailscale" : ""
    readonly property string statusText: {
        if (adbReady)
            return I18n.t("%1 connected · mirror and call control ready", modeLabel);
        if (kdeReachable && adbError)
            return I18n.t("KDE Connect connected · ring and share ready") + "\n" + adbError;
        if (kdeReachable)
            return I18n.t("KDE Connect connected · ring and share ready");
        if (kdePaired)
            return I18n.t("Phone paired · searching connection routes");
        return error || I18n.t("Waiting for USB, Wi-Fi, Tailscale or Bluetooth connection");
    }

    property string actionTitle: ""
    property string featureTitle: ""
    property string featureDone: ""

    onTargetChanged: {
        pendingVolumeIndex = -1;
        volumeRevision++;
        mediaAvailable = false;
        mediaPlaying = false;
        mediaTitle = "";
        mediaVolumeIndex = 0;
    }

    function refresh(details: bool): void {
        if (statusProc.running)
            return;
        refreshing = true;
        statusProc.command = details ? [controlCommand, "status", "--features"] : [controlCommand, "status", "--quick", "--features"];
        statusProc.running = true;
    }

    function applyStatus(data: var): void {
        adbReady = data.adb_ready ?? false;
        kdeReachable = data.kdeconnect_reachable ?? false;
        kdePaired = data.kdeconnect_paired ?? false;
        kdeAddress = data.kdeconnect_address ?? "";
        kdeTransport = data.kdeconnect_transport ?? "";
        charging = data.charging ?? false;
        battery = data.battery ?? -1;
        mode = data.mode ?? "none";
        target = data.target ?? "";
        deviceName = data.device_name || qsTr("Telefon");
        error = data.error ?? "";
        transports = data.transports ?? ({});
        features = data.features ?? ({});
        ready = adbReady || kdeReachable;
        if (adbReady)
            adbError = "";
        if (target)
            refreshMedia();
        else
            mediaAvailable = false;
    }

    function refreshMedia(): void {
        if (!target || mediaStatusProc.running)
            return;
        mediaStatusProc.volumeRevision = volumeRevision;
        mediaStatusProc.command = [controlCommand, "media-status", target];
        mediaStatusProc.running = true;
    }

    function applyMedia(data: var, revision: int): void {
        mediaAvailable = data.available ?? false;
        mediaPlaying = data.playing ?? false;
        mediaPackage = data.package ?? "";
        mediaTitle = data.title ?? "";
        mediaArtist = data.artist ?? "";
        mediaAlbum = data.album ?? "";
        mediaPosition = data.position ?? 0;
        mediaDuration = data.duration ?? 0;
        if (revision === volumeRevision && !mediaVolumeProc.running)
            mediaVolumeIndex = data.volume ?? 0;
        mediaMaxVolume = data.max_volume ?? 15;
        refreshMediaArt();
    }

    function refreshMediaArt(): void {
        if (!mediaPanelOpen || !mediaTrack || requestedMediaTrack === mediaTrack || mediaArtProc.running)
            return;
        requestedMediaTrack = mediaTrack;
        mediaArtProc.track = mediaTrack;
        mediaArtProc.command = [controlCommand, "media-art", "--", mediaTitle, mediaArtist];
        mediaArtProc.running = true;
    }

    function setMediaVolume(value: real): void {
        if (!target)
            return;
        mediaVolumeIndex = Math.round(Math.max(0, Math.min(1, value)) * mediaMaxVolume);
        pendingVolumeIndex = mediaVolumeIndex;
        volumeRevision++;
        sendMediaVolume();
    }

    function sendMediaVolume(): void {
        if (!target || pendingVolumeIndex < 0 || mediaVolumeProc.running)
            return;
        mediaVolumeProc.command = [controlCommand, "media-volume", pendingVolumeIndex.toString(), target];
        pendingVolumeIndex = -1;
        mediaVolumeProc.running = true;
    }

    function controlMedia(action: string): void {
        if (!target || mediaActionProc.running)
            return;
        mediaActionProc.command = [controlCommand, "media-action", action, target];
        mediaActionProc.running = true;
    }

    function seekMedia(position: real): void {
        if (!target || mediaActionProc.running || mediaDuration <= 0)
            return;
        mediaPosition = Math.max(0, Math.min(mediaDuration, position));
        mediaActionProc.command = [controlCommand, "media-seek", mediaPosition.toString(), target];
        mediaActionProc.running = true;
    }

    function runAction(name: string, title: string): void {
        if (actionProc.running) {
            Toaster.toast(qsTr("Telefon işlemi sürüyor"), actionTitle, "hourglass_top");
            return;
        }
        actionTitle = title;
        actionProc.command = [controlCommand, "action", name];
        actionProc.running = true;
    }

    function selectRoute(mode: string): void {
        connectionRoute = mode;
    }

    function closeMirror(): void {
        if (mirrorProc.running)
            mirrorProc.running = false;
    }

    function runFeature(args: var, title: string, done: string): void {
        if (featureProc.running) {
            Toaster.toast(qsTr("Telefon işlemi sürüyor"), title, "hourglass_top");
            return;
        }
        featureTitle = title;
        featureDone = done;
        featureProc.command = [controlCommand].concat(args);
        featureProc.running = true;
    }

    function startDex(): void {
        const audio = mirrorAudio === "both" ? "both" : mirrorAudio === "phone" ? "phone" : "pc";
        runFeature(["dex", "start", "--route", connectionRoute, "--audio", audio], qsTr("DeX başlatılıyor"), qsTr("DeX açıldı"));
    }

    function stopDex(): void {
        runFeature(["dex", "stop"], qsTr("DeX kapatılıyor"), qsTr("DeX kapatıldı"));
    }

    function openCameraControl(): void {
        Quickshell.execDetached([binDir + "/phone-camera-control"]);
    }

    function startScreen(): void {
        runFeature(["screen", "start", "--backend", "sunshine", "--route", connectionRoute], qsTr("İkinci ekran başlatılıyor"), qsTr("İkinci ekran açıldı"));
    }

    function stopScreen(): void {
        runFeature(["screen", "stop"], qsTr("İkinci ekran kapatılıyor"), qsTr("İkinci ekran kapatıldı"));
    }

    function openReceive(): void {
        Quickshell.execDetached([
            "bash", "-lc",
            "command -v localsend-cli >/dev/null 2>&1 && exec foot -e localsend-cli || exec localsend"
        ]);
        Toaster.toast(qsTr("Dosya alımı açılıyor"), qsTr("Telefondan bu bilgisayarı seçin"), "download");
    }

    function openMirror(): void {
        if (mirrorProc.running)
            return;
        mirrorRoute = "";
        mirrorProc.command = [binDir + "/phone-mirror", "--route", connectionRoute, "--reconnect"];
        if (mirrorAudio === "phone")
            mirrorProc.command = mirrorProc.command.concat(["--no-audio"]);
        else if (mirrorAudio === "both")
            mirrorProc.command = mirrorProc.command.concat(["--audio-source=playback", "--audio-dup"]);
        else
            mirrorProc.command = mirrorProc.command.concat(["--audio-source=output"]);
        mirrorProc.running = true;
    }

    function sendFiles(urls: var): void {
        if (actionProc.running) {
            Toaster.toast(qsTr("Telefon işlemi sürüyor"), actionTitle, "hourglass_top");
            return;
        }

        const paths = [];
        for (const url of urls) {
            const path = Paths.toLocalFile(url);
            if (path)
                paths.push(path);
        }
        if (!paths.length) {
            Toaster.toast(qsTr("Dosya gönderilemedi"), qsTr("Geçerli bir yerel dosya bırakın"), "error");
            return;
        }

        actionTitle = paths.length === 1 ? qsTr("Dosya telefona gönderildi") : qsTr("Dosyalar telefona gönderildi");
        pendingTransfers = paths;
        transferRunning = true;
        actionProc.command = [
            controlCommand, "transfer", "send",
            "--route", transferRoute,
            "--verify", verifyTransfers ? "sha256" : "size"
        ].concat(paths);
        actionProc.running = true;
    }

    function fileName(path: string): string {
        return path.substring(path.lastIndexOf("/") + 1) || path;
    }

    function openContainingFolder(path: string): void {
        const separator = path.lastIndexOf("/");
        Quickshell.execDetached(["xdg-open", separator > 0 ? path.substring(0, separator) : path]);
    }

    function openLocalSend(): void {
        Quickshell.execDetached(["localsend"]);
        Toaster.toast(qsTr("LocalSend açılıyor"), qsTr("Telefondan bu bilgisayarı seçip dosyayı gönderin"), "send_to_mobile");
    }

    Process {
        id: statusProc

        stdout: StdioCollector { id: statusOutput }
        stderr: StdioCollector { id: statusError }
        onExited: code => {
            root.refreshing = false;
            if (code !== 0) {
                root.error = I18n.t("Could not read phone status");
                if (statusError.text.trim())
                    console.warn("PhoneService status failed:", statusError.text.trim());
                return;
            }
            try {
                root.applyStatus(JSON.parse(statusOutput.text.trim()));
            } catch (error) {
                root.error = I18n.t("Phone status output is invalid");
                console.warn("PhoneService status parse failed:", error);
            }
        }
    }

    Process {
        id: actionProc

        stdout: StdioCollector { id: actionOutput }
        stderr: StdioCollector { id: actionError }
        onExited: code => {
            let output = (code === 0 ? actionOutput.text : actionError.text).trim();
            const wasTransfer = root.transferRunning;
            if (root.transferRunning) {
                let rows = [];
                try {
                    const results = JSON.parse(actionOutput.text.trim());
                    if (Array.isArray(results) && results.length === root.pendingTransfers.length)
                        rows = results;
                } catch (error) {
                    console.warn("PhoneService transfer results unavailable:", error);
                }
                const finished = root.pendingTransfers.map((path, index) => ({
                    path: path,
                    name: root.fileName(path),
                    success: rows[index]?.ok ?? (code === 0),
                    verified: rows[index]?.verified ?? "",
                    time: Qt.formatDateTime(new Date(), "HH:mm")
                }));
                if (code !== 0 && rows.length) {
                    const sent = rows.filter(result => result.ok).length;
                    output = qsTr("%1 / %2 dosya gönderildi").arg(sent).arg(rows.length);
                    const failed = rows.find(result => !result.ok);
                    if (failed?.error)
                        output += "\n" + failed.file + " · " + failed.error;
                }
                root.transferHistory = finished.concat(root.transferHistory).slice(0, 6);
                root.pendingTransfers = [];
                root.transferRunning = false;
            }
            Toaster.toast(
                code === 0 ? root.actionTitle : I18n.t("Phone action failed"),
                wasTransfer && code === 0 ? I18n.t("Action completed") : (output || (code === 0 ? I18n.t("Action completed") : I18n.t("Check phone connection"))),
                code === 0 ? "phonelink" : "error"
            );
            root.refresh(true);
        }
    }

    Process {
        id: mirrorProc

        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("MIRROR_ROUTE="))
                    root.mirrorRoute = line.slice("MIRROR_ROUTE=".length);
            }
        }
        stderr: StdioCollector { id: mirrorError }
        onExited: code => {
            root.mirrorRoute = "";
            if (code !== 0)
                Toaster.toast(qsTr("Telefon ekranı açılamadı"), mirrorError.text.trim() || I18n.t("Check phone connection"), "error");
        }
    }

    Process {
        id: featureProc

        stdout: StdioCollector { id: featureOutput }
        stderr: StdioCollector { id: featureError }
        onExited: code => {
            const detail = (code === 0 ? featureOutput.text : featureError.text).trim();
            Toaster.toast(
                code === 0 ? root.featureDone : I18n.t("Phone action failed"),
                code === 0 ? I18n.t("Action completed") : (detail || I18n.t("Check phone connection")),
                code === 0 ? "phonelink" : "error"
            );
            root.refresh(true);
        }
    }

    Process {
        id: autoConnectProc

        command: [root.controlCommand, "action", "connect-wireless"]
        stderr: StdioCollector { id: autoConnectError }
        onExited: code => {
            if (code === 0)
                root.refresh(true);
            else if (!root.adbReady)
                root.adbError = autoConnectError.text.trim().split("\n").pop() || I18n.t("Check phone connection");
        }
    }

    Process {
        id: kdeRefreshProc

        command: ["timeout", "10s", root.binDir + "/kdeconnect-tailscale-start"]
        onExited: code => {
            if (code === 0)
                root.refresh(false);
        }
    }

    Process {
        id: mediaStatusProc

        property int volumeRevision

        stdout: StdioCollector { id: mediaStatusOutput }
        onExited: code => {
            if (command[2] !== root.target) {
                root.refreshMedia();
                return;
            }
            if (code !== 0) {
                if (volumeRevision !== root.volumeRevision)
                    root.refreshMedia();
                return;
            }
            try {
                root.applyMedia(JSON.parse(mediaStatusOutput.text.trim()), volumeRevision);
            } catch (error) {
                console.warn("PhoneService media parse failed:", error);
            }
            if (volumeRevision !== root.volumeRevision && !mediaVolumeProc.running)
                root.refreshMedia();
        }
    }

    Process {
        id: mediaArtProc

        property string track: ""
        stdout: StdioCollector { id: mediaArtOutput }
        onExited: code => {
            if (code === 0 && track === root.mediaTrack) {
                try {
                    const art = JSON.parse(mediaArtOutput.text.trim());
                    root.mediaArtUrl = art.art_url ?? "";
                    root.mediaBpm = art.bpm ?? 0;
                } catch (error) {
                    console.warn("PhoneService media artwork parse failed:", error);
                }
            }
            root.refreshMediaArt();
        }
    }

    Process {
        id: mediaVolumeProc
        onExited: code => {
            const failed = code !== 0 && command[3] === root.target && root.pendingVolumeIndex < 0;
            root.sendMediaVolume();
            if (!running)
                root.refreshMedia();
            if (failed)
                Toaster.toast(I18n.t("Phone action failed"), I18n.t("Check phone connection"), "error");
        }
    }

    Process {
        id: mediaActionProc
        onExited: root.refreshMedia()
    }

    Timer {
        interval: root.mediaPanelOpen ? 3000 : 20000
        running: true
        repeat: true
        onTriggered: root.refresh(false)
    }

    Timer {
        interval: 15000
        running: !root.adbReady && (root.localAvailable || root.tailscaleAvailable || root.kdeReachable)
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!autoConnectProc.running)
                autoConnectProc.running = true;
        }
    }

    Timer {
        interval: 60000
        running: root.mode === "tailscale" && (root.localAvailable || root.kdeHasLocalIp) && !root.localConnected && !root.mirroring && !root.dexActive && !root.dexRecovering && !root.webcamActive && !root.screenActive && !root.screenRecovering && !root.busy
        repeat: true
        onTriggered: {
            if (!autoConnectProc.running)
                autoConnectProc.running = true;
        }
    }

    Timer {
        interval: 30000
        running: root.kdePaired && !root.kdeReachable
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!kdeRefreshProc.running)
                kdeRefreshProc.running = true;
        }
    }

    Timer {
        interval: 3000
        running: root.adbReady && root.mediaPanelOpen
        repeat: true
        onTriggered: root.refreshMedia()
    }

    Timer {
        interval: 1000
        running: root.mediaPlaying && root.mediaDuration > 0
        repeat: true
        onTriggered: root.mediaPosition = Math.min(root.mediaDuration, root.mediaPosition + 1)
    }

    Component.onCompleted: refresh(true)
}
