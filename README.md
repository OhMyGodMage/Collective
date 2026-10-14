# Collective Bar v1

First-pass Quickshell replacement for the current Waybar configuration.

## Design target

- 32px top panel
- existing left/center/right module order retained
- Niri workspaces/window title from `niri msg --json event-stream`
- native Quickshell SystemTray
- native Quickshell PipeWire output/input volume
- 2-second CPU/GPU/RAM probe and 60-second root-storage probe
- power-profile status
- Quickshell power popup
- Waybar remains untouched during testing

## Install

Copy this entire directory to:

`~/.config/quickshell/collective-bar/`

Then launch:

`qs -c collective-bar`

## Stop test instance

`qs -c collective-bar kill`

If your `qs` build does not accept the config name with `kill`, use:

`qs kill -c collective-bar`

## Important

Do not change Niri startup or remove Waybar until the first-pass bar has been tested.

## v1.1 fixes

- Fix Theme object binding so all modules receive the intended colors, sizes, and fonts.
- Read the active power profile from `org.freedesktop.UPower.PowerProfiles` over the system D-Bus instead of requiring `powerprofilesctl`.
- Bar height remains 32px.

## v1.2 fixes

- Correct invalid QML quoting in the power-profile probe.
- Query Tuned's PPD-compatible `org.freedesktop.UPower.PowerProfiles`
  D-Bus interface directly with `busctl`.
- Does not require `power-profiles-daemon` or `powerprofilesctl`.
- Retains the v1.1 theme-binding fix and 32px bar height.

## v1.3 fixes

- Removes the separate Theme.qml object from the runtime path.
- Bar.qml now owns the shared palette, typography, radii, and dimensions directly.
- Child modules receive the Bar object itself as `barTheme`.
- Panel height and exclusive zone remain fixed at 32px.
- Keeps Tuned's PPD-compatible D-Bus profile read from v1.2.

## v1.4 changes

- Bar height increased from 32px to 34px.
- Visual palette returned to the original Waybar theme:
  dark plum module capsules, white text, original workspace states,
  and original popup/tooltip colors.
- Gold active power-profile highlight retained.
- Replaced in-panel Qt tooltips with real PopupWindow tooltips so they
  can render below the bar without being clipped.
- System tray right-click now uses QsMenuAnchor.
- Missing theme tray icons now fall back to a Nerd Font glyph; udiskie
  specifically falls back to the drive glyph instead of the purple/black
  missing-texture square.

## v1.5 changes

- Power-profile capsule now cycles Tuned's PPD-compatible profiles on left click.
- Mouse wheel on the profile capsule cycles forward/backward.
- Profile changes are written through the standard
  `org.freedesktop.UPower.PowerProfiles.ActiveProfile` D-Bus property.
- Tray right-click now uses `SystemTrayItem.display()` with coordinates mapped
  directly into the PanelWindow instead of QsMenuAnchor.
- Power menu restored toward the original Waybar dropdown style:
  compact rows, icons for every action, and `Logout` instead of `Exit Niri`.
- Existing original-Waybar palette, 34px bar height, tooltip fix, udiskie icon
  fallback, and gold power-profile state are retained.

## v1.6 changes

- Adds `//@ pragma UseQApplication` at the top of `shell.qml`, which is required
  for Quickshell to display native platform menus used by system-tray items.
- Retains the direct `SystemTrayItem.display()` right-click path from v1.5.
- Moves `Logout` above `Reboot` in the power dropdown.
- Fixes the remaining Clock and Audio tooltip warnings by assigning ids to
  their hover MouseAreas.
- All accepted v1.5 behavior, original-Waybar styling, 34px bar height,
  Tuned profile switching, tooltip popups, and udiskie icon fallback remain.
