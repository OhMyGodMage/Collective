# Collective Repository Agent Rules

- **Target Environment:** Arch Linux (`linux-zen`), Wayland, Hyprland (`hy3`) as the sole supported compositor target, and Quickshell as the presentation/control surface. Do not propose Niri, Sway, X11, or SDDM paths.
- **Performance Constraint:** Ryzen 7 7800X3D, RX 6800 XT (16 GB), 32 GB DDR5, 1080p 240 Hz display. Keep high-refresh gaming responsiveness and frame pacing in mind for daemons, shaders, and background workers.
- **Repository Structure:** Core QML lives in `qml/`, `Bar.qml`, `shell.qml`, `panels/`, `components/`, and `modules/`; C++ plugins live in `plugin/`; tooling and audit scripts live in `scripts/`. Keep compiled `.so` build artifacts out of git tracking.
- **Canonical Docs Boundary:** `gemini-library/01-collective/` (`workboard.md`, `research-context.md`, `decisions.md`, `notes/`) and GitHub (`OhMyGodMage/Collective`) are authoritative. Do not edit Drive canonical docs directly without explicit user approval.
