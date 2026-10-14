.pragma library

// One bounded event stream. Route before showing the existing Context OSD.
var _serial = 0;
var _nextSubscriber = 1;
var _subscribers = {};
var _history = [];
function severityRank(value) {
    var rank = ["ambient", "awareness", "informational", "actionable", "urgent"].indexOf(String(value || "informational").toLowerCase());
    return rank < 0 ? 2 : rank;
}
function publish(input) {
    var e = input || {};
    var event = {
        serial: ++_serial, timestamp: Date.now(),
        source: String(e.source || "system"), category: String(e.category || e.source || "system"),
        severity: ["ambient", "awareness", "informational", "actionable", "urgent"][severityRank(e.severity)],
        title: String(e.title || "Collective").slice(0, 240), detail: String(e.detail || "").slice(0, 500),
        icon: String(e.icon || ""), userInitiated: !!e.userInitiated,
        screen: String(e.screen || ""), value: isFinite(e.value) && e.value !== undefined ? Number(e.value) : -1,
        originX: isFinite(e.originX) && e.originX !== undefined ? Number(e.originX) : -1,
        repeatCount: 1
    };
    event.coalesceKey = String(e.coalesceKey || event.source + ":" + event.category) + ":" + event.screen;
    // Suppress exact repeats, but keep live volume/value updates responsive.
    for (var i = 0; i < _history.length; ++i) {
        var prior = _history[i];
        if (event.timestamp - prior.timestamp > 700) break;
        if (prior.coalesceKey === event.coalesceKey && prior.title === event.title
                && prior.detail === event.detail && prior.value === event.value
                && prior.severity === event.severity) {
            prior.repeatCount++;
            return prior;
        }
    }
    _history.unshift(event);
    if (_history.length > 32) _history.length = 32;
    for (var token in _subscribers) _subscribers[token](event);
    return event;
}
function subscribe(callback) { var token = String(_nextSubscriber++); _subscribers[token] = callback; return token; }
function unsubscribe(token) { delete _subscribers[String(token)]; }
function history() { return _history.slice(0); }
function route(event, scene, policy) {
    var rank = severityRank(event.severity);
    var quiet = scene === "focus" || scene === "gaming" || !!(policy && policy.suppressLowPriority);
    var important = rank >= 3;
    var reduced = scene === "gaming" || !!(policy && policy.reduceMotion);
    // A direct control still acknowledges the user. Scenes only quiet
    // background information, never urgent states or connectivity services.
    var osd = important || (rank >= 2 && (event.userInitiated || !quiet));
    var frame = important || (rank === 1 && !quiet);
    if (rank === 1) {
        for (var i = 0; i < _history.length; ++i) {
            var prior = _history[i];
            if (event.timestamp - prior.timestamp > 1800) break;
            if (prior.source === event.source && prior.userInitiated) { frame = false; break; }
        }
    }
    return {osd: osd, frame: frame, morph: frame && !reduced,
        duration: rank >= 4 ? 4200 : rank >= 3 ? 3200 : 1350, reducedMotion: reduced};
}
