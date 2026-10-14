# Collective v4.1.0-r4 — Stage live stabilization + wallpaper-context polish

This revision incorporates the first successful live Stage validation on Collective and fixes the issues found after the v4.1.0-r3 install.

## Confirmed activation fix

The real StageController was healthy in r3, but `shell.qml` used the same identifier for the outer controller object and the `ShellSurface.stageController` property. QML scope resolution allowed `stageController: stageController` to resolve as a self-binding on the surface, so Stage could open internally without ever activating the owning ShellSurface or StageCanvas.

r4 permanently names the outer object `stageControllerObject`, passes it explicitly into each ShellSurface, and adds release-audit/test guards that reject the ambiguous binding. This is the same scope fix that was live-tested successfully before packaging r4.

## Stage keyboard routing

Home (`H`) and Music (`M`) worked in live testing, while `D` did not reliably open Diorama. r4 keeps the Qt key-code checks and adds a normalized `event.text` fallback for H/D/M. The fallback remains local to the Stage FocusScope, so text-entry controls can continue to own normal typing while focused.

## Music Room composition

The redundant current-workspace / Diorama dock has been removed from Music Room. Home remains the spatial hub with its centered Workspace Well and Workspace Diorama portal; the dedicated Diorama experience remains unchanged. Music Room now receives the full Stage body width.

## YouTube result actions

Selecting a YouTube result no longer immediately opens the URL. The selected result expands to expose:

- **Browser** — opens the video with the desktop URL handler.
- **Play mpv** — launches the selected URL in mpv when mpv is installed.
- **Queue** — adds the result to a bounded in-memory Music Room queue.

The queue is capped at 24 entries. **Play queue** launches the current bounded queue as an mpv playlist; **Clear** resets it. Media launching goes through `scripts/media-action.py`, which accepts only HTTPS YouTube/youtu.be URLs, never uses shell execution, and reports a visible error when `mpv` or `xdg-open` is unavailable.

The queue intentionally remains session-local for this stabilization release. Closing/unloading Music Room discards it rather than creating new persistent state before the interaction has been validated.

## Wallpaper-context integration

The first live screenshot showed that Stage's large fixed plum surfaces were visually disconnected from Collective's existing wallpaper-aware shell. r4 changes Stage structural material and frame colors to consume the same spatial palette already exposed by Bar:

- `wallpaperHubMaterial` / `wallpaperCenterMaterial` / `wallpaperStatusMaterial`
- `wallpaperHubFrame` / `wallpaperCenterFrame` / new `wallpaperStatusFrame`
- `wallpaperMaterialAt(t)` / new `wallpaperFrameAt(t)`

This matters especially for neutral wallpapers. Collective's WallpaperPalette already suppresses brand tint for monochrome/near-monochrome sources, so a grayscale wallpaper remains a dark gray/neutral shell rather than being forced toward purple, blue, or gold. Small playback/action accents retain restrained Collective gold where useful; the large Stage structure follows wallpaper context.

Each ShellSurface now passes its exact `screenName` into Bar's passive WallpaperPalette bridge, so Stage follows the palette for the output it actually owns instead of relying on the first-screen fallback.

## Performance boundaries preserved

- Stage still lazy-loads only while open.
- StageController still has no Process, Timer, polling or capture loop.
- YouTube search remains opt-in per query.
- The media action helper runs only after an explicit Browser/mpv action.
- No continuous window capture was introduced.
- Native Niri Overview remains separate on Mod+Tab.

## Validation before packaging

- Stage static audit: 73 QML files passed delimiter/source-contract checks.
- Stage regression suite: 16/16 tests passed.
- Python helpers compiled successfully.
- Media launcher rejects non-YouTube URLs and returns a bounded missing-mpv error when mpv is unavailable.
- Installer candidate/check transaction is validated separately against the exact r3 + confirmed scope-fix baseline used for this release.

Live validation is still required for Qt's full QML parser/runtime, final grayscale wallpaper rendering, `D` routing, YouTube action buttons, and mpv behavior on Collective itself.
