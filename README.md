# TortoiseCamera

Native, capability-gated camera enhancement (**`TortoiseCamera.dll` + `TortoiseCamera.ini` + Lua addon**) for **Turtle WoW 1.18.1 (build 7272)** — Interface `11200`, Lua 5.0.
Coexists safely with `VanillaFixes`, `UnitXP_SP3`, `SuperWoW`, `Nampower`, `ComfyAtmosphere`, and existing client mods with instant reset, reduced-motion support, and a draggable minimap button.

> **Status: `v1.0.0` (Official Release — Native DLL + INI + 6-Tab Classic UI)**
> Verified live on **Turtle WoW 1.18.1 (build 7272)** (`SHA-256: 4cbd65ebf2f3f88dc1e52f76af783639b9dc17dda7314650d0ac3440a6b71ff1`) with `VanillaFixes.exe`, `UnitXP_SP3.dll`, `SuperWoWhook.dll`, `nampower.dll`, `VanillaHelpers.dll`, `comfyatmos.dll`, `ClassicAPI.dll`, and DXVK.

## Download & Install

1. Download **`TortoiseCamera-v1.0.0.zip`** from the [Releases page](https://github.com/Ildourol/tortoisecamera/releases).
2. Copy **`TortoiseCamera.dll`** and **`TortoiseCamera.ini`** next to `WoW.exe`.
3. Add `TortoiseCamera.dll` at the **end** of your **`dlls.txt`** (after `UnitXP_SP3.dll` / `SuperWoWhook.dll` / `comfyatmos.dll`).
4. Extract **`TortoiseCamera/`** into `Interface/AddOns/` so that `Interface/AddOns/TortoiseCamera/TortoiseCamera.toc` exists.
5. Launch via **`VanillaFixes.exe`** and enable **TortoiseCamera** on the AddOns screen.

## Features (Round 1 + Souls Combat)

- **Native `TortoiseCamera.dll` (`v1.0.0`, x86, MIT, static CRT, MinHook 1.3.4):**
  - SHA-256 executable fingerprint gate + x86 prologue verification + SEH `__try`/`__except` protection
  - **Live FOV override** (`45°–130°`) + **dynamic movement FOV** (`+0°..+18°`)
  - **Exact / absolute zoom target** (`1.0–50.0` yd) with smooth exponential damping + **max camera distance** config
  - **Live Action Camera:** shoulder horizontal (`-3.0..3.0` yd), vertical (`-1.5..3.0` yd), pitch bias (`-0.35..0.35` rad), subtle **head-bobbing** with `reduced_motion` cutoff
  - **5 Souls Combat features** (ported clean-room from `jackke88/wow-souls`, MIT/Apache-2.0):
    1. **Trauma² Combat Hit-Shake** (deterministic multi-sine, post-pose, zero RNG, triggered by combat hits/crits)
    2. **Split XZ / Y Pivot Damping** (`25/s` horizontal, `9/s` vertical, `10 yd` teleport snap)
    3. **Target-Size / Boss Rig Ladder** (smooth zoom-out for elites & world bosses)
    4. **Rate-Capped Lock-On Tracking** (`π rad/s` yaw, `π/2 rad/s` pitch caps)
    5. **Anti-Occlusion Sightline Pitch Solver** (keeps close melee targets visible past player capsule)
  - Chained `tc:*` Lua bridge (shares `0x00517350` cleanly with `UnitXP_SP3.dll` — forwards all non-`tc:` calls untouched)
  - Crash-safe rotating log: `Logs\TortoiseCamera.log`
- **Addon (`v1.0.0`, Lua 5.0, Classic WoW 1.12.1 UI):**
  - **6-Tab Classic UI Panel:** `Presets` / `FOV & Zoom` / `ActionCam` / `Souls` / `Turning` / `Diag` (hidden on login by default, `UIPanelButtonTemplate` buttons, `OptionsSliderTemplate` sliders, `Reset This Page` on every tab, and `Master Reset` on `Presets`)
  - **8 One-Click Presets:** `Classic`, `ActionCam`, `Souls Combat`, `Comfort`, `Cinematic`, `Dungeon/Raid`, `Melee`, `Caster/Ranged`
  - **Live 3D Target Lock:** `/tc lock` + `TORTOISECAMERA_LOCK` keybind + strength & aim-height sliders
  - **Smooth Turning & Anti-Clip:** `Vertical-Only Damp` (zero chord-clipping while turning), optional `Orbit Smooth`, `Turn FOV Pulse` (speed-blur feel), `Near-Clip Guard`
  - **Situational profiles:** `DEFAULT`, `COMBAT`, `DIALOGUE` (`0.15s` close grace, combat/death/logout restore), `DEAD`
  - **Draggable minimap button** with custom emblem icon (`Media/Icon.tga`)

## Minimap Button

| Action | Result |
|---|---|
| **Left-click** | Open / close the settings panel |
| **Right-click** | Toggle TortoiseCamera ON / OFF |
| **Shift + Right-click** | Emergency disable (restore stock camera) |
| **Drag** | Move around the minimap ring (position saved) |

## Slash Commands

| Command | Action |
|---|---|
| `/tc` or `/tc help` | List commands |
| `/tc panel` | Open / close settings panel |
| `/tc on` / `/tc off` | Master enable / disable |
| `/tc disable` (alias `/tc panic`) | Emergency disable & restore camera |
| `/tc reset` | Reset to Classic defaults |
| `/tc preset classic\|actioncam\|comfort` | Apply preset |
| `/tc swap` | Swap ActionCam shoulder side |
| `/tc fov <45-130\|off>` | Set live FOV override |
| `/tc zoom <1-50\|off>` | Set exact zoom target |
| `/tc saveini` | Save current settings to `TortoiseCamera.ini` |
| `/tc status` / `/tc diag` | Show DLL & capability diagnostics |
| `/tc export` / `/tc import <text>` | Data-only settings export/import (`TC1:`) |

## Build From Source (Win32 x86)

Requires CMake 3.20+ and MSVC 2022 Build Tools (x86):
```powershell
cmake -S native -B build -G "Visual Studio 17 2022" -A Win32
cmake --build build --config Release
```

## License

MIT — see [LICENSE](LICENSE). Vendored MinHook 1.3.4 is BSD-2-Clause (`THIRD_PARTY_NOTICES.md`).
