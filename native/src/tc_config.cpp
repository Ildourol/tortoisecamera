#include "tc_config.h"
#include "tc_math.h"

#include <windows.h>
#include <cstdlib>
#include <cwchar>

namespace tc {

namespace {

void StripComment(wchar_t* buf) {
    if (!buf) return;
    wchar_t* semi = wcschr(buf, L';');
    if (semi) *semi = L'\0';
    size_t len = wcslen(buf);
    while (len > 0 && (buf[len - 1] == L' ' || buf[len - 1] == L'\t' || buf[len - 1] == L'\r' || buf[len - 1] == L'\n')) {
        buf[--len] = L'\0';
    }
}

bool ReadBool(const wchar_t* ini, const wchar_t* sec, const wchar_t* key, bool def) {
    wchar_t buf[64] = {};
    DWORD n = GetPrivateProfileStringW(sec, key, def ? L"true" : L"false", buf, 64, ini);
    if (n == 0) return def;
    StripComment(buf);
    if (_wcsicmp(buf, L"true") == 0 || _wcsicmp(buf, L"1") == 0 || _wcsicmp(buf, L"yes") == 0) return true;
    if (_wcsicmp(buf, L"false") == 0 || _wcsicmp(buf, L"0") == 0 || _wcsicmp(buf, L"no") == 0) return false;
    return def;
}

float ReadFloat(const wchar_t* ini, const wchar_t* sec, const wchar_t* key, float def, float lo, float hi) {
    wchar_t defStr[64] = {};
    swprintf_s(defStr, L"%.6f", def);
    wchar_t buf[64] = {};
    DWORD n = GetPrivateProfileStringW(sec, key, defStr, buf, 64, ini);
    if (n == 0) return def;
    StripComment(buf);
    wchar_t* end = nullptr;
    float v = static_cast<float>(wcstod(buf, &end));
    if (end == buf) return def;
    return Sanitize(v, lo, hi, def);
}

} // namespace

bool LoadConfigFromIni(const wchar_t* iniPath, Config& cfg) {
    if (!iniPath) return false;
    DWORD attr = GetFileAttributesW(iniPath);
    if (attr == INVALID_FILE_ATTRIBUTES) return false;

    // [General]
    cfg.enabled = ReadBool(iniPath, L"General", L"enabled", cfg.enabled);
    cfg.cameraSkipFix = ReadBool(iniPath, L"General", L"camera_skip_fix", cfg.cameraSkipFix);
    cfg.reducedMotion = ReadBool(iniPath, L"General", L"reduced_motion", cfg.reducedMotion);
    cfg.instantRestore = ReadBool(iniPath, L"General", L"instant_restore", cfg.instantRestore);

    // [Offsets]
    cfg.shoulderX = ReadFloat(iniPath, L"Offsets", L"shoulder_x", cfg.shoulderX, -3.0f, 3.0f);
    cfg.verticalZ = ReadFloat(iniPath, L"Offsets", L"vertical_z", cfg.verticalZ, -1.5f, 3.0f);
    cfg.pitchBiasRad = ReadFloat(iniPath, L"Offsets", L"pitch_bias_rad", cfg.pitchBiasRad, -0.35f, 0.35f);
    cfg.fovOverride = ReadBool(iniPath, L"Offsets", L"fov_override", cfg.fovOverride);
    cfg.baseFovDeg = ReadFloat(iniPath, L"Offsets", L"base_fov_deg", cfg.baseFovDeg, 45.0f, 130.0f);
    cfg.zoomTarget = ReadFloat(iniPath, L"Offsets", L"zoom_target", cfg.zoomTarget, 1.0f, 50.0f);
    cfg.maxCameraDistance = ReadFloat(iniPath, L"Offsets", L"max_camera_distance", cfg.maxCameraDistance, 15.0f, 120.0f);

    // [Motion]
    cfg.moveFovDeg = ReadFloat(iniPath, L"Motion", L"move_fov_deg", cfg.moveFovDeg, 0.0f, 18.0f);
    cfg.bobEnabled = ReadBool(iniPath, L"Motion", L"bob_enabled", cfg.bobEnabled);
    cfg.bobAmplitude = ReadFloat(iniPath, L"Motion", L"bob_amplitude", cfg.bobAmplitude, 0.0f, 0.25f);
    cfg.bobFrequencyHz = ReadFloat(iniPath, L"Motion", L"bob_frequency_hz", cfg.bobFrequencyHz, 0.2f, 4.0f);

    // [Smoothing]
    cfg.dampOffset = ReadFloat(iniPath, L"Smoothing", L"damp_offset", cfg.dampOffset, 0.5f, 30.0f);
    cfg.dampFov = ReadFloat(iniPath, L"Smoothing", L"damp_fov", cfg.dampFov, 0.5f, 30.0f);
    cfg.dampZoom = ReadFloat(iniPath, L"Smoothing", L"damp_zoom", cfg.dampZoom, 0.5f, 30.0f);
    cfg.snapEpsilon = ReadFloat(iniPath, L"Smoothing", L"snap_epsilon", cfg.snapEpsilon, 0.0001f, 0.05f);

    // [SoulsCombat]
    cfg.shakeEnabled = ReadBool(iniPath, L"SoulsCombat", L"shake_enabled", cfg.shakeEnabled);
    cfg.shakeScale = ReadFloat(iniPath, L"SoulsCombat", L"shake_scale", cfg.shakeScale, 0.0f, 1.0f);
    cfg.shakeDecay = ReadFloat(iniPath, L"SoulsCombat", L"shake_decay", cfg.shakeDecay, 0.2f, 10.0f);
    cfg.splitDampingEnabled = ReadBool(iniPath, L"SoulsCombat", L"split_damping_enabled", cfg.splitDampingEnabled);
    cfg.followRateXZ = ReadFloat(iniPath, L"SoulsCombat", L"follow_rate_xz", cfg.followRateXZ, 1.0f, 60.0f);
    cfg.followRateZ = ReadFloat(iniPath, L"SoulsCombat", L"follow_rate_z", cfg.followRateZ, 1.0f, 60.0f);
    cfg.followSnapDist = ReadFloat(iniPath, L"SoulsCombat", L"follow_snap_dist", cfg.followSnapDist, 2.0f, 40.0f);
    cfg.bossRigEnabled = ReadBool(iniPath, L"SoulsCombat", L"boss_rig_enabled", cfg.bossRigEnabled);
    cfg.bossRigRate = ReadFloat(iniPath, L"SoulsCombat", L"boss_rig_rate", cfg.bossRigRate, 0.5f, 15.0f);
    cfg.lockCapEnabled = ReadBool(iniPath, L"SoulsCombat", L"lock_cap_enabled", cfg.lockCapEnabled);
    cfg.lockTrackRate = ReadFloat(iniPath, L"SoulsCombat", L"lock_track_rate", cfg.lockTrackRate, 0.5f, 30.0f);
    cfg.lockYawSpeed = ReadFloat(iniPath, L"SoulsCombat", L"lock_yaw_speed", cfg.lockYawSpeed, 0.5f, 8.0f);
    cfg.lockPitchSpeed = ReadFloat(iniPath, L"SoulsCombat", L"lock_pitch_speed", cfg.lockPitchSpeed, 0.5f, 6.0f);
    cfg.targetLockEnabled = ReadBool(iniPath, L"SoulsCombat", L"target_lock_enabled", cfg.targetLockEnabled);
    cfg.targetLockStrength = ReadFloat(iniPath, L"SoulsCombat", L"target_lock_strength", cfg.targetLockStrength, 0.05f, 1.0f);
    cfg.targetLockZBias = ReadFloat(iniPath, L"SoulsCombat", L"target_lock_z_bias", cfg.targetLockZBias, 0.0f, 3.0f);
    cfg.sightlineEnabled = ReadBool(iniPath, L"SoulsCombat", L"sightline_enabled", cfg.sightlineEnabled);
    cfg.sightlineFloorDeg = ReadFloat(iniPath, L"SoulsCombat", L"sightline_floor_deg", cfg.sightlineFloorDeg, -70.0f, -15.0f);

    // [Turning]
    cfg.verticalOnlyDamping = ReadBool(iniPath, L"Turning", L"vertical_only_damping", cfg.verticalOnlyDamping);
    cfg.turnSmoothEnabled = ReadBool(iniPath, L"Turning", L"turn_smooth_enabled", cfg.turnSmoothEnabled);
    cfg.turnSmoothRate = ReadFloat(iniPath, L"Turning", L"turn_smooth_rate", cfg.turnSmoothRate, 4.0f, 40.0f);
    cfg.turnFovEnabled = ReadBool(iniPath, L"Turning", L"turn_fov_enabled", cfg.turnFovEnabled);
    cfg.turnFovBoostDeg = ReadFloat(iniPath, L"Turning", L"turn_fov_boost_deg", cfg.turnFovBoostDeg, 0.0f, 12.0f);
    cfg.turnFovSensRadS = ReadFloat(iniPath, L"Turning", L"turn_fov_sens_rads", cfg.turnFovSensRadS, 1.0f, 12.0f);
    cfg.nearClipEnabled = ReadBool(iniPath, L"Turning", L"near_clip_enabled", cfg.nearClipEnabled);
    cfg.nearClipDist = ReadFloat(iniPath, L"Turning", L"near_clip_dist", cfg.nearClipDist, 0.2f, 1.5f);

    // [Compatibility]
    cfg.respectUnitXPOffsets = ReadBool(iniPath, L"Compatibility", L"respect_unitxp_offsets", cfg.respectUnitXPOffsets);
    return true;
}

bool SaveKeyToIni(const wchar_t* iniPath, const wchar_t* section, const wchar_t* key, const wchar_t* value) {
    if (!iniPath || !section || !key || !value) return false;
    return WritePrivateProfileStringW(section, key, value, iniPath) != FALSE;
}

} // namespace tc
