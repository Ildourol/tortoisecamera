# Third-party notices — TortoiseCamera

The R1 addon (`addon/TortoiseCamera/`) is original code written clean-room for this project; no third-party code has
been copied into it. Behaviour was informed only by public observations documented in the workspace audits.

## Runtime interactions (not bundled)
- **UnitXP SP3** (optional, user-installed separately): detected read-only via `pcall(UnitXP, ...)` in R1; no UnitXP
  Lua camera command is called in R1. Not distributed with TortoiseCamera.
- **SuperWoW / Nampower / VanillaHelpers / ComfyAtmosphere / ClassicAPI**: detected by presence only; not required,
  not bundled, no code imported.

## Future use
If any permissively licensed code is later adapted (e.g. MIT-licensed notes from vanilla-tweaks or DynamicCam),
add an entry here with repository, pinned commit, file paths and licence text. Do not copy code from repos without
a licence file (UnitXP konaka/brues/ERitzman, ImmersiveDialogUI, Lux-Shoulder-Cam) or from proprietary repos
(SuperWoW, CameraReforged).
