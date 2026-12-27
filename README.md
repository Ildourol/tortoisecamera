# TortoiseCamera

Standalone, capability-gated camera framework for **Turtle WoW 1.18.1 (build 7272)** — a modified Vanilla 1.12.1 client (`Interface: 11200`, Lua 5.0).

> **Status: `v0.1.0-r1` (Pre-release — R1 addon framework only)**
> No DLL or `.ini` is required or included yet. Native DLL work is planned for **R4**.
> Static Lua 5.0 checks and offline smoke tests pass, but live client testing on build 7272 is **not yet verified**.

## Download & Install

1. Download **`TortoiseCamera-v0.1.0-r1.zip`** from the [Releases page](https://github.com/Ildourol/tortoisecamera/releases).
2. Extract `TortoiseCamera/` into your WoW client's `Interface/AddOns/` folder so that:
   `Interface/AddOns/TortoiseCamera/TortoiseCamera.toc` exists.
3. Launch the game and enable **TortoiseCamera** on the AddOns screen.

No TortoiseCamera DLL is needed. Optional third-party DLLs (such as `UnitXP_SP3.dll`, `SuperWoWhook.dll`, `nampower.dll`, etc.) are **not bundled** — install them from their upstream releases if you use them.

## Minimap Button

TortoiseCamera adds a draggable minimap button with a custom emblem icon (`Media/Icon.tga`):

| Action | Result |
|---|---|
| **Left-click** | Open / close the settings panel |
| **Right-click** | Toggle TortoiseCamera ON / OFF |
| **Shift + Right-click** | Emergency disable (restore stock camera) |
| **Drag** | Reposition around the minimap ring (saved automatically) |

## Slash Commands

| Command | Action |
|---|---|
| `/tc` or `/tc help` | List available commands |
| `/tc panel` | Open / close the settings panel |
| `/tc on` / `/tc off` | Master enable / disable (restores owned camera changes) |
| `/tc disable` (alias `/tc panic`) | Emergency disable and restore stock camera |
| `/tc reset` | Reset to Classic (stock) defaults |
| `/tc preset classic` | Apply Classic preset (only preset in R1) |
| `/tc status` | Show backend and capability detection status |
| `/tc diag` | Print local diagnostics to chat (no telemetry) |
| `/tc trace on\|off` | Toggle in-memory trace ring buffer (off by default) |
| `/tc export` / `/tc import <text>` | Data-only settings export/import (`TC1:` format) |

Keybindings (**Key Bindings → TortoiseCamera**, unbound by default):
`TORTOISECAMERA_TOGGLE`, `TORTOISECAMERA_DISABLE`, `TORTOISECAMERA_PANEL`.

## What R1 Includes

- **Settings schema v1** (`SavedVariables: TortoiseCameraDB`): validation, clamping, finite checks, corrupt-data backup, migration hook, account defaults + per-character overrides, data-only `TC1:` import/export.
- **Minimap button & custom icon** (`Media/Icon.tga`, uncompressed 32-bit 64×64 TGA) with persisted position (`ui.minimapAngle`, `ui.showMinimap`).
- **Safety-first controls**: OFF by default, Classic reset, emergency disable, restore-only-owned changes on disable/logout/reload.
- **Legacy settings panel**: enable/disable, Apply Classic, emergency disable, zoom step (`0.25–5.0`), zoom smoothing (`0.02–1.0 s`), reduced-motion flag, restore owned changes, trace toggle, diagnostics, and capability readout.
- **Pure-Lua policy engine**: normalized context, priority arbitration with debounce, additive/exclusive blending, frame-rate independent exponential smoothing with `dt` clamping, ownership tokens, manual-input grace window.
- **Read-only capability detection**: probes stock zoom/yaw APIs plus `UnitXP_SP3`, `SuperWoW`, `Nampower`, `VanillaHelpers`, and `ComfyAtmosphere` via `pcall` (no UnitXP camera writes in R1).

> R1 defaults to **Classic (stock)** behavior and does **not** move the camera automatically yet. Automated offsets and situation profiles begin in **R2**.

## Roadmap

- **R2 (next):** Optional `UnitXP_SP3` adapter (shoulder/vertical/pitch/pin/smooth/follow) + situation profiles for verified events.
- **R3:** Clean-room dialogue camera, Motion Comfort preset, zone/instance/dungeon/death profiles.
- **R4:** Native DLL gap analysis & optional prototype (FOV, absolute zoom, collision).
- **R5–R7:** Advanced action camera features, performance/compatibility hardening, packaging & full release.

## Safety & Support

- No gameplay automation, hidden-unit tracking, collision bypass, network access, or telemetry. Diagnostics stay local.
- To revert immediately: run `/tc disable` or remove `Interface/AddOns/TortoiseCamera/`. The addon never modifies `WoW.exe`.
- Found an issue or Lua error? Report your client build, `dlls.txt` load order, addon list, and `/tc status` output on GitHub.

## License

MIT — see [LICENSE](LICENSE).
Third-party notes: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) (no third-party code or DLLs bundled).
