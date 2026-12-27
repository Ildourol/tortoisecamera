# TortoiseCamera

Standalone, capability-gated camera framework for **Turtle WoW 1.18.1 (build 7272)** — a modified Vanilla 1.12.1 client (Interface 11200, client Lua 5.0).

**Status: R1 — stock-Lua addon framework only.** No DLL, no native hooks, no automatic camera movement. Features outside R1 (shoulder/vertical/pitch offsets, smoothing toggle, dialogue camera, comfort preset, situation profiles, FOV, collision, native backend) are shown as "not available in R1" and are not implemented here. No runtime verification on the real client has been recorded yet: treat R1 as untested until the owner's test report.

## Install (manual, by the owner)
Copy the folder `addon/TortoiseCamera/` into `<client>/Interface/AddOns/` so that
`Interface/AddOns/TortoiseCamera/TortoiseCamera.toc` exists. Enable "TortoiseCamera" on the AddOns screen (or set
`tortoisecamera` to enabled in `Interface/AddOns/addons.txt`). No DLL is required or shipped.

## Commands
| Command | Action |
|---|---|
| `/tc` or `/tc help` | list commands |
| `/tc panel` | open/close the settings panel |
| `/tc on` / `/tc off` | master enable / disable (restores owned camera changes) |
| `/tc disable` (alias `/tc panic`) | emergency disable and restore stock camera |
| `/tc reset` | Classic (stock) defaults; restores owned camera changes |
| `/tc preset classic` | apply Classic preset (R1: only preset) |
| `/tc status` | backend and capability status |
| `/tc diag` | local diagnostics to chat (no telemetry) |
| `/tc trace on|off` | in-memory trace ring buffer (off by default) |
| `/tc export` / `/tc import <text>` | data-only settings export/import (`TC1:` format) |

Keybindings (bind in the client's Key Bindings → TortoiseCamera; unbound by default):
`TORTOISECAMERA_TOGGLE`, `TORTOISECAMERA_DISABLE` (emergency), `TORTOISECAMERA_PANEL`.

## What R1 does
- Settings schema v1 (`SavedVariables: TortoiseCameraDB`): validation, clamping, finite checks, corrupt-data backup,
  schema migration hook, account defaults + per-character overrides, data-only import/export.
- Master enable (OFF by default), Classic reset, emergency disable, restore of owned changes on disable/logout/reload.
- Legacy settings panel: enable/disable, Apply Classic, emergency disable, zoom step (0.25–5.0), zoom smoothing
  (0.02–1.0 s), reduced-motion flag, restore owned changes, trace toggle, diagnostics, capability text.
- Pure-Lua policy engine: verified-signal context (combat via `UnitAffectingCombat`, loading window), priority
  resolver with debounce, additive/exclusive blending, frame-rate independent exponential smoothing with dt clamp,
  ownership tokens, manual-input grace timer.
- Stock backend: capability discovery for zoom/yaw functions; pcall-probed detection (read-only) of UnitXP SP3,
  SuperWoW, Nampower, VanillaHelpers, ComfyAtmosphere; zoom delta application and restore (`CameraZoomIn/Out`);
  yaw start/stop (`MoveViewLeft/RightStart/Stop`).
- The R1 default is **Classic (stock)**: the engine produces no automated camera writes unless the user opts into a
  future effect. Zoom/yaw backend calls exist for R2 features and offline tests only.

## Not in R1 (planned)
R2: optional UnitXP SP3 adapter (shoulder/vertical/pitch/pin/smooth/follow — only if verified on 7272), situation
profiles. R3: dialogue camera (clean-room), Motion Comfort preset, zone/death profiles. R4: native gap analysis
(FOV, absolute zoom, etc.) — blocked until a reviewed fingerprint allowlist decision.

## Safety & support
- No gameplay automation, hidden-unit tracking, collision bypass, network or telemetry. Diagnostics stay local.
- If something goes wrong: `/tc disable` or remove the folder; the addon never modifies the client executable.
- Crashing? Record executable SHA-256, `dlls.txt` order, addon list, settings, steps (see workspace `tests/CRASH_REPRO_TEMPLATE.md`).

## Licence
MIT — see `LICENSE`. Third-party notes: `THIRD_PARTY_NOTICES.md` (no third-party code bundled).
