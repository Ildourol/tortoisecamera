#pragma once
// TortoiseCamera INI configuration schema & defaults (MIT, v0.3.0-r3)

#include <string>

namespace tc {

struct Config {
    // [General]
    bool enabled = true;
    bool cameraSkipFix = true;
    bool reducedMotion = false;
    bool instantRestore = true;

    // [Offsets]
    float shoulderX = 0.0f;          // [-3.0, 3.0] yd
    float verticalZ = 0.0f;          // [-1.5, 3.0] yd
    float pitchBiasRad = 0.0f;       // [-0.35, 0.35] rad
    bool fovOverride = false;
    float baseFovDeg = 100.0f;       // [45.0, 130.0] deg
    float zoomTarget = 12.0f;        // [1.0, 50.0] yd
    float maxCameraDistance = 50.0f; // [15.0, 120.0] yd

    // [Motion]
    float moveFovDeg = 6.0f;         // [0.0, 18.0] deg
    bool bobEnabled = false;
    float bobAmplitude = 0.04f;      // [0.0, 0.25] yd
    float bobFrequencyHz = 1.8f;     // [0.2, 4.0] Hz

    // [Smoothing]
    float dampOffset = 7.5f;         // [0.5, 30.0] 1/s (buttery default)
    float dampFov = 5.0f;            // [0.5, 30.0] 1/s
    float dampZoom = 6.5f;           // [0.5, 30.0] 1/s
    float snapEpsilon = 0.0002f;     // [0.00005, 0.05] (sub-pixel snap)

    // [SoulsCombat] (ported from jackke88/wow-souls, MIT/Apache-2.0)
    bool shakeEnabled = true;        // 1. Trauma^2 deterministic multi-sine hit shake
    float shakeScale = 0.65f;        // [0.0, 1.0]
    float shakeDecay = 2.5f;         // [0.2, 10.0] 1/s (gone in ~0.4s at 2.5)
    bool splitDampingEnabled = true; // 2. Split XZ / Y pivot damping + teleport snap
    float followRateXZ = 32.0f;      // [1.0, 60.0] 1/s (tight horizontal, zero rubberband)
    float followRateZ = 14.0f;       // [1.0, 60.0] 1/s (smooth vertical over stairs/slopes)
    float followSnapDist = 10.0f;    // [2.0, 40.0] yd
    bool bossRigEnabled = true;      // 3. Target-size / boss rig ladder
    float bossRigRate = 2.5f;        // [0.5, 15.0] 1/s
    bool lockCapEnabled = true;      // 4. Rate-capped lock-on tracking
    float lockTrackRate = 10.0f;     // [0.5, 30.0] 1/s
    float lockYawSpeed = 3.1416f;    // [0.5, 8.0] rad/s
    float lockPitchSpeed = 1.5708f;  // [0.5, 6.0] rad/s
    bool targetLockEnabled = false;  // Live 3D soft/hard target framing lock
    float targetLockStrength = 0.65f;// [0.05, 1.0]
    float targetLockZBias = 1.25f;   // [0.0, 3.0] yd (chest/head aim height)
    bool sightlineEnabled = true;    // 5. Anti-occlusion sightline pitch solver
    float sightlineFloorDeg = -55.0f;// [-70.0, -15.0] deg

    // [Turning] (anti-clip orbit smoothing & turn-velocity FOV blur feel)
    bool verticalOnlyDamping = true; // default true: prevents chord-cutting/clipping while turning!
    bool turnSmoothEnabled = false;  // optional angular orbit smoothing
    float turnSmoothRate = 18.0f;    // [4.0, 40.0] 1/s
    bool turnFovEnabled = true;      // subtle FOV widen on fast turns (motion-blur feel)
    float turnFovBoostDeg = 4.0f;    // [0.0, 12.0] deg
    float turnFovSensRadS = 4.5f;    // [1.0, 12.0] rad/s for full boost
    bool nearClipEnabled = false;    // optional camera near-clip distance override
    float nearClipDist = 0.55f;      // [0.2, 1.5] yd

    // [Compatibility]
    bool respectUnitXPOffsets = false;
};

bool LoadConfigFromIni(const wchar_t* iniPath, Config& cfg);
bool SaveKeyToIni(const wchar_t* iniPath, const wchar_t* section, const wchar_t* key, const wchar_t* value);

} // namespace tc
