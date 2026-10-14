import QtQuick

// Shared visual vocabulary for Collective drawer content. The enclosing SDF
// material remains owned by ShellSurface; these fills only distinguish controls.
QtObject {
    property var theme

    readonly property color text: theme ? theme.text : "#ffffff"
    readonly property color muted: theme ? theme.withAlpha(theme.text, 0.66) : "#a8a8ad"

    // Gold is semantic: selected/current/important state and live metric fill.
    // Neutral actions/icons stay white; purple remains hover/navigation surface
    // language. This prevents the accent from becoming decorative wallpaper.
    readonly property color accent: theme ? theme.goldLight : "#c1a36a"
    readonly property color accentStrong: theme ? theme.gold : "#a88a55"
    readonly property color accentSoft: theme ? theme.goldSoft : "#2ea88a55"

    readonly property color surface: theme ? theme.withAlpha(theme.text, 0.055) : "#0effffff"
    readonly property color hover: theme ? theme.withAlpha(theme.moduleBgHover, 0.94) : "#28102b"
    readonly property color selected: accentSoft
    readonly property color outline: theme ? theme.withAlpha(theme.border, 0.22) : "#38ffffff"
    readonly property color track: theme ? theme.withAlpha(theme.border, 0.13) : "#21ffffff"
    readonly property color danger: theme ? theme.urgent : "#ed9aab"

    readonly property int gap: 12
    readonly property int smallGap: 8
    readonly property int padding: 16
    readonly property int radius: 10
    readonly property int headingSize: 17
    readonly property int bodySize: 12
    readonly property int captionSize: 11
    readonly property string labelFont: "sans-serif"
    readonly property string iconFont: theme ? theme.fontFamily : "HeavyData Nerd Font"
    readonly property int duration: theme && theme.motion ? theme.motion.fast : 110

    readonly property var icons: ({
        hub: "", storage: "", cpu: "", gpu: "", ram: "",
        used: "", free: "", total: "", audio: "", mute: "",
        mic: "", micMuted: "", calendar: "", lock: "",
        suspend: "", logout: "", reboot: "", shutdown: "",
        search: "", settings: "", performance: "󰖙",
        balanced: "󰖛", saver: "󰖚", check: "", close: "",
        chevronDown: "", chevronUp: "", bell: "", dnd: "",
        media: "", previous: "", play: "", pause: "", next: "",
        shuffle: "", repeat: "", focus: "", clock: "", route: "", stop: "", rewind: "", forward: "",
        animations: "󰔎", blobs: "󰇙", frame: "󰍹", device: "󰓃", spotlight: "", normal: "", gaming: "",
        network: "󰈀", wifi: "󰖩", bluetooth: "", vpn: "󰦝", brightness: "󰃠", warning: "",
        window: "󰖲", fullscreen: "󰊓", floating: "󰉈", workspace: "󰖯", activity: "󰋼",
        pin: "", unpin: "󰐃", preview: "", privacy: "󰒃"
    })

    function profileLabel(profile) {
        return profile === "performance" ? "Performance"
            : profile === "power-saver" ? "Power saver"
            : profile === "balanced" ? "Balanced" : "Unavailable"
    }
}
