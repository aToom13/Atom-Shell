import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Item {
    id: root

    required property string input
    readonly property string url: urlFor(input)
    readonly property string helper: Qt.resolvedUrl("../../utils/launcher_download.py").toString().replace("file://", "")

    property string mode
    property string loadedUrl
    property var formats: ({})
    property string metadataError
    signal done()

    function urlFor(input: string): string {
        const value = input.trim();
        if (/[\s\x00-\x1f\x7f]/.test(value))
            return "";
        if (/^https?:\/\/[^/?#]+/i.test(value))
            return value;

        const host = value.match(/^([a-z0-9.-]+)(?::\d{1,5})?(?:[/?#].*)?$/i)?.[1]?.toLowerCase();
        if (!host)
            return "";
        // ponytail: common bare domains only. An explicit scheme handles any host.
        const suffix = host.split(".").pop();
        const domain = /^(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z][a-z0-9-]+$/.test(host);
        const common = /^(com|org|net|edu|gov|mil|info|biz|name|pro|dev|app|xyz|online|site|tech|cloud|store|shop|blog|news|wiki|media|live|social|world|email|ai|io|mobi|museum|travel|link|page|chat|jobs|academy|software|digital|network|games|design)$/.test(suffix);
        const country = /^[a-z]{2}$/.test(suffix) && !/^(js|ts|py|md|sh|gz|xz|go|rs|so|cc|ps|cs|rb)$/.test(suffix);
        if (host === "localhost" && /^localhost:\d/i.test(value))
            return `http://${value}`;
        const ipv4 = /^(?:\d{1,3}\.){3}\d{1,3}$/.test(host) && host.split(".").every(octet => Number(octet) <= 255);
        return ipv4 || (domain && (common || country || host.startsWith("www.") || suffix.startsWith("xn--"))) ? `https://${value}` : "";
    }

    function isYouTubeVideo(link: string): bool {
        const match = link.match(/^https?:\/\/([^/:?#]+)(?::\d+)?([^?#]*)(?:\?([^#]*))?/i);
        if (!match)
            return false;
        const host = match[1].toLowerCase();
        const path = match[2];
        if (host === "youtu.be")
            return /^\/[\w-]{11}\/?$/.test(path);
        return (host === "youtube.com" || host.endsWith(".youtube.com"))
            && (/^\/(shorts|live|embed)\/[\w-]{11}\/?$/.test(path)
                || (path === "/watch" && /(?:^|&)v=[\w-]{11}(?:&|$)/.test(match[3] ?? "")));
    }

    function open(): void {
        Quickshell.execDetached(["flatpak", "run", "app.zen_browser.zen", "--new-tab", url]);
        done();
    }

    function activate(row: var): void {
        if (row?.url === url && row.mode === mode)
            row.onClicked();
        else if (!mode)
            open();
    }

    function rows(input: string): var {
        const link = urlFor(input);
        const currentMode = mode;
        const row = (name, desc, icon, onClicked) => ({ name, desc, icon, onClicked, url: link, mode: currentMode });
        if (!currentMode || link !== url) {
            const actions = [row(I18n.t("Open in Zen"), link, "open_in_new", () => open())];
            if (isYouTubeVideo(link)) {
                actions.push(row(I18n.t("Download video"), "YouTube", "video_library", () => selectMode("video")),
                    row(I18n.t("Download audio"), "YouTube", "music_note", () => selectMode("audio")));
            }
            actions.push(row(I18n.t("Copy link"), link, "content_copy", () => {
                Quickshell.clipboardText = link;
                done();
            }));
            return actions;
        }

        const back = row(I18n.t("Back"), "", "arrow_back", () => mode = "");
        if (metadataError)
            return [row(I18n.t("Could not load qualities"), metadataError, "error", () => selectMode(currentMode)), back];
        if (loadedUrl !== link)
            return [row(I18n.t("Loading qualities..."), "", "hourglass_top", () => {}), back];
        const options = formats[currentMode] ?? [];
        if (!options.length)
            return [row(I18n.t("No available qualities"), "", "info", () => {}), back];
        return [...options.map(option => row(option.name, option.detail, "download", () => download(link, currentMode, option.selector))), back];
    }

    function selectMode(kind: string): void {
        mode = kind;
        metadataError = "";
        if (loadedUrl === url || probe.running)
            return;
        probe.requestUrl = url;
        probe.exec(["python3", helper, "formats", url]);
    }

    function download(link: string, kind: string, selector: string): void {
        Quickshell.execDetached(["python3", helper, "download", link, kind, selector,
            I18n.t("Download complete"), I18n.t("Download failed"), I18n.t("Open folder"),
            I18n.t("Downloading"), I18n.t("Preparing download...")]);
        done();
    }

    onUrlChanged: {
        mode = "";
        loadedUrl = "";
        metadataError = "";
    }

    Process {
        id: probe

        property string requestUrl

        stdout: StdioCollector { id: output }
        stderr: StdioCollector { id: errors }

        onExited: (code, status) => {
            if (requestUrl !== root.url) {
                if (root.mode)
                    Qt.callLater(() => { if (root.mode) root.selectMode(root.mode); });
                return;
            }
            if (code === 0 && status === 0) {
                try {
                    root.formats = JSON.parse(output.text);
                    root.loadedUrl = requestUrl;
                    return;
                } catch (error) {}
            }
            root.metadataError = errors.text.trim().split("\n").pop()?.slice(0, 250) || I18n.t("Try again");
        }
    }
}
