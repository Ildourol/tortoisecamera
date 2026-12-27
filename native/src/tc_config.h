#pragma once
// TortoiseCamera INI configuration schema & defaults (MIT)

#include <string>

namespace tc {

struct Config {
    // [General]
    bool enabled = true;
    bool cameraSkipFix = true;
    bool reducedMotion = false;
    bool instantRestore = true;

    // [Offsets]
    float shoulderX = 0.0f;       // [-3.0, 3.0] yd (0.0 classic safe default)
    float verticalZ = 0.0f;       // [-1.5, 3.0] yd
    float pitchBiasRad = 0.0f;    // [-0.35, 0.35] rad
    float baseFovDeg = 100.0f;    // [45.0, 130.0] deg (applied when fovOverride=true)
    bool fovOverride = false;     // keep client's current FOV unless user enables override
    float zoomTarget = 12.0f;     // [1.0, 50.0] yd (used when Lua drives exact zoom)
    float maxCameraDistance = 50.0f; // [15.0, 120.0] yd

    // [Motion]
    float moveFovDeg = 6.0f;      // [0.0, 18.0] deg additive on movement
    bool bobEnabled = false;
    float bobAmplitude = 0.04f;   // [0.0, 0.25] yd
    float bobFrequencyHz = 1.8f;  // [0.2, 4.0] Hz

    // [Smoothing]
    float dampOffset = 10.0f;     // [0.5, 30.0] 1/s
    float dampFov = 6.0f;         // [0.5, 30.0] 1/s
    float dampZoom = 8.0f;        // [0.5, 30.0] 1/s
    float snapEpsilon = 0.001f;   // [0.0001, 0.05]

    // [TargetLock]
    bool targetLockEnabled = false;
    float enemyYawStrength = 0.35f;
    float enemyPitchStrength = 0.25f;
    float interactYawStrength = 0.20f;
    float interactPitchStrength = 0.15f;
    float minDistance = 2.0f;
    float maxDistance = 40.0f;
    float mouseTimeoutSec = 0.35f;

    // [Compatibility]
    bool respectUnitXPOffsets = true; // avoid double-shifting if UnitXP_SP3.dll is mapped
};

bool LoadConfigFromIni(const wchar_t* iniPath, Config& cfg);
bool SaveKeyToIni(const wchar_t* iniPath, const wchar_t* section, const wchar_t* key, const wchar_t* value);

} // namespace tc
