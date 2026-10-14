import QtQuick

QtObject {
    id: root

    property var settings

    readonly property bool enabled: settings ? settings.animationsEnabled : true

    // Effects (opacity/color) should finish before large spatial motion does.
    // Keeping those timings separate is what makes a morph feel intentional
    // rather than like several unrelated animations started at once.
    readonly property int fast: enabled ? (settings ? settings.animationFast : 110) : 0
    readonly property int effects: enabled ? (settings ? settings.animationEffects : 140) : 0
    readonly property int standard: enabled ? (settings ? settings.animationStandard : 180) : 0
    readonly property int emphasized: enabled ? (settings ? settings.animationEmphasized : 260) : 0
    readonly property int spatial: enabled ? (settings ? settings.animationSpatial : 320) : 0
    readonly property int slow: enabled ? 420 : 0

    readonly property int easeStandard: Easing.OutCubic
    readonly property int easeEmphasized: Easing.OutQuint
    readonly property int easeSpatial: Easing.OutQuart
    readonly property int easeSoft: Easing.InOutCubic
}
