.pragma library

// Schema only. Settings.qml owns persistence; there is no second state store.
function defaults() {
    return {suppressLowPriority: false, reduceMotion: false,
        gamingPowerProfileIntent: false, gamingVrrIntent: false, gamingSuspendAiIntent: false};
}
function copy(value) {
    var result = defaults();
    for (var key in result) if (value && typeof value[key] === "boolean") result[key] = value[key];
    return result;
}
function equal(a, b) { return JSON.stringify(copy(a)) === JSON.stringify(copy(b)); }
