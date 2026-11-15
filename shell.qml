//@ pragma UseQApplication
//@ pragma DefaultEnv QML_IMPORT_PATH = /home/Samson/.config/quickshell/collective/qml
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "services"
import "components"

ShellRoot {
    id: root

    QtObject {
        id: wallpaperPickerController
        property bool open: false
        property string targetScreenName: ""

        function toggle() {
            if (wallpaperPickerController.open) {
                wallpaperPickerController.open = false
                return
            }

            const wantedOutput = stageControllerObject.focusedOutput()
            const screens = Quickshell.screens
            let target = null
            for (let i = 0; i < screens.length; ++i) {
                const candidate = screens[i]
                if (candidate && String(candidate.name || "") === String(wantedOutput || "")) {
                    target = candidate
                    break
                }
            }
            if (!target && screens.length > 0)
                target = screens[0]

            wallpaperPickerController.targetScreenName = target ? String(target.name || "") : ""
            wallpaperPickerController.open = wallpaperPickerController.targetScreenName.length > 0
        }

        function close() {
            wallpaperPickerController.open = false
        }
    }

    IpcHandler {
        target: "wallpaper-picker"
        function toggle() { wallpaperPickerController.toggle() }
        function close() { wallpaperPickerController.close() }
    }

    CompositorState { id: compositorState }
    // Keep the object id distinct from ShellSurface.stageController. QML scope
    // resolution otherwise lets `stageController: stageController` self-bind,
    // leaving the surface disconnected from the real controller.
    StageController { id: stageControllerObject; compositor: compositorState; settings: globalSettings; notificationSource: notificationBridge }

    WindowSwitcherController {
        id: windowSwitcherController
        compositor: compositorState
        stageController: stageControllerObject
        wallpaperPicker: wallpaperPickerController
    }
    IpcHandler {
        target: "window-switcher"
        function toggle() { windowSwitcherController.toggle() }
        function open() { windowSwitcherController.openOverview() }
        function close() { windowSwitcherController.close() }
    }
    IpcHandler {
        target: "stage"
        function toggle() {
            if (!stageControllerObject.visible) stageControllerObject.setOrigin("shell", ({}))
            stageControllerObject.toggle()
        }
        function close() { stageControllerObject.close() }
        function music() { stageControllerObject.setOrigin("shell", ({})); if (stageControllerObject.open("")) stageControllerObject.showExperience("music") }
        function diorama() { stageControllerObject.setOrigin("shell", ({})); if (stageControllerObject.open("")) stageControllerObject.showExperience("diorama") }
        function game() { stageControllerObject.setOrigin("shell", ({})); if (stageControllerObject.open("")) stageControllerObject.showExperience("game") }
        function timeline() { stageControllerObject.setOrigin("shell", ({})); if (stageControllerObject.open("")) stageControllerObject.showExperience("timeline") }
        function recorder() { stageControllerObject.setOrigin("shell", ({})); if (stageControllerObject.open("")) stageControllerObject.showExperience("recorder") }
        function observatory() { stageControllerObject.setOrigin("shell", ({})); if (stageControllerObject.open("")) stageControllerObject.showExperience("observatory") }
    }
    Connections {
        target: Quickshell
        function onScreensChanged() {
            if (stageControllerObject.visible && !stageControllerObject.outputExists(stageControllerObject.outputName)) stageControllerObject.close()
            let switcherOutputExists = false
            for (let i = 0; i < Quickshell.screens.length; ++i) {
                const screen = Quickshell.screens[i]
                if (screen && String(screen.name || "") === windowSwitcherController.targetScreenName) {
                    switcherOutputExists = true
                    break
                }
            }
            if (windowSwitcherController.open && !switcherOutputExists)
                windowSwitcherController.close()
        }
    }

    // Global settings remain the authority for global services such as the
    // shared system-stat polling cadence. Each screen gets a second Settings
    // instance below so monitor-specific visual/layout overrides can layer on
    // top without duplicating system services.
    Settings {
        id: globalSettings
        useMonitorOverride: false
    }
    SystemStats { id: systemStats; settings: globalSettings }

    NotificationBridge {
        id: notificationBridge
        controller: stageControllerObject
        settings: globalSettings
    }

    QuickSettingsState { id: quickSettingsState }

    Variants {
        model: Quickshell.screens

        Scope {
            id: screenScope
            property var modelData

            Settings {
                id: screenSettings
                globalSettingsOwner: globalSettings
                screenName: screenScope.modelData ? screenScope.modelData.name : ""
                useMonitorOverride: true
            }

            ShellSurface {
                id: shellSurface
                screenTarget: screenScope.modelData
                compositor: compositorState
                stageController: stageControllerObject
                stageOverlayActive: stageSurface.stageOwnsInput
                windowSwitcherActive: windowSwitcherController.open
                    && windowSwitcherController.targetScreenName === String(screenScope.modelData ? screenScope.modelData.name || "" : "")
                stageTransitionProgress: stageSurface.transitionProgress
                stats: systemStats
                quickSettings: quickSettingsState
                settings: screenSettings
                screenName: screenScope.modelData ? screenScope.modelData.name : ""
            }

            Dock {
                screenTarget: screenScope.modelData
                compositor: compositorState
                settings: globalSettings
                theme: shellSurface.stageTheme
                screenName: screenScope.modelData ? String(screenScope.modelData.name || "") : ""
                suppressed: shellSurface.dockSuppressed
                    || (windowSwitcherController.open
                        && windowSwitcherController.targetScreenName === String(screenScope.modelData ? screenScope.modelData.name || "" : ""))
                    || (wallpaperPickerController.open
                        && wallpaperPickerController.targetScreenName === String(screenScope.modelData ? screenScope.modelData.name || "" : ""))
            }

            StageSurface {
                id: stageSurface
                screenTarget: screenScope.modelData
                compositor: compositorState
                stageController: stageControllerObject
                theme: shellSurface.stageTheme
                settings: screenSettings
                screenName: screenScope.modelData ? screenScope.modelData.name : ""
            }
            WallpaperPickerOverlay {
                screenTarget: screenScope.modelData
                screenName: screenScope.modelData ? String(screenScope.modelData.name || "") : ""
                controller: wallpaperPickerController
                theme: shellSurface.stageTheme
            }
            WindowSwitcherOverlay {
                screenTarget: screenScope.modelData
                screenName: screenScope.modelData ? String(screenScope.modelData.name || "") : ""
                controller: windowSwitcherController
                theme: shellSurface.stageTheme
            }
            WindowSwitcherHandoffOverlay {
                screenTarget: screenScope.modelData
                screenName: screenScope.modelData ? String(screenScope.modelData.name || "") : ""
                controller: windowSwitcherController
            }
        }
    }
}
