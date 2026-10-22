import QtQuick
import "../services/AttentionBus.js" as AttentionBus

// Nonvisual adapter: one context owner and one attention route per bar.
Item {
    id: root
    objectName: "collectiveRuntime"
    property var host: null
    property var settingsRef: null
    property var compositorRef: null
    property string subscriptionToken: ""
    property var lastEvent: ({})
    readonly property string currentScene: host ? host.sceneMode : "normal"
    readonly property var policy: settingsRef && settingsRef.effectiveAttentionPolicy ? settingsRef.effectiveAttentionPolicy : ({})
    readonly property var focusedWindow: {
        if (!compositorRef || !Array.isArray(compositorRef.windows)) return null
        const id = compositorRef.focusedWindowId
        return compositorRef.windows.find(win => win && (id !== undefined ? win.id === id : win.is_focused)) || null
    }
    readonly property string activeApp: focusedWindow ? String(focusedWindow.app_id || "") : ""
    readonly property string activeTitle: focusedWindow ? String(focusedWindow.title || "")
        : compositorRef && compositorRef.focusedTitle ? String(compositorRef.focusedTitle) : ""
    function publish(source, severity, title, detail, category, icon) {
        return AttentionBus.publish({source: source, severity: severity, title: title, detail: detail,
            category: category, icon: icon, screen: host ? host.screenName : ""})
    }
    function publishAssistant(stage, title, detail, severity) {
        const name = String(stage || "activity")
        return publish("assistant", severity || (name === "approval" ? "actionable" : name === "failure" ? "urgent" : "awareness"),
            title || "Collective Assistant", detail || name, name, "󰚩")
    }
    function publishOsd(kind, icon, label, value, originX) {
        const source = kind === "wifi" ? "network" : kind || "system"
        return AttentionBus.publish({source: source, category: kind || "status",
            severity: kind === "error" ? "actionable" : "informational", title: label,
            icon: icon, value: value, originX: originX, userInitiated: true,
            screen: host ? host.screenName : ""})
    }
    function receive(event) {
        if (!host || (event.screen && event.screen !== host.screenName)) return
        lastEvent = event
        host.activitySerial++
        const routed = AttentionBus.route(event, currentScene, policy)
        if (routed.frame) { host.attentionEvent = event; host.attentionSerial++ }
        if (routed.osd) {
            // Do not let a volume tick immediately overwrite an urgent event.
            const resolvesControlError = event.userInitiated && host.osdKind === "error"
                && host.osdPriority < 4 && event.originX === host.osdOriginX
            if (Date.now() < host.osdPriorityUntil && AttentionBus.severityRank(event.severity) < host.osdPriority && !resolvesControlError) return
            host.osdPriority = AttentionBus.severityRank(event.severity)
            host.osdPriorityUntil = Date.now() + routed.duration
            host.osdDuration = routed.duration
            host.osdSeverity = event.severity
            host.osdDetail = event.detail
            host.commitOsd(event.category, event.icon || (event.source === "assistant" ? "󰚩" : host.drawer.icons.warning),
                event.title, event.value, event.originX)
        }
    }
    Component.onCompleted: subscriptionToken = AttentionBus.subscribe(receive)
    Component.onDestruction: AttentionBus.unsubscribe(subscriptionToken)
}
