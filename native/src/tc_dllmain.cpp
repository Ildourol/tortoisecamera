// TortoiseCamera.dll — clean-room MIT native camera plugin for Turtle WoW 1.18.1 (build 7272)
// Loaded via VanillaFixes.exe dlls.txt. Fingerprint-gated to verified WoW.exe SHA-256.
// Chained MinHook detours coexist cleanly with UnitXP_SP3.dll, SuperWoWhook.dll, nampower.dll, comfyatmos.dll.

#include <windows.h>
#include <MinHook.h>

#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>

#include "tc_config.h"
#include "tc_logger.h"
#include "tc_math.h"
#include "tc_sha256.h"
#include "tc_souls.h"

namespace {

constexpr const char* kVersion = "1.0.2";
constexpr const char* kAllowedSha256_7979 = "4cbd65ebf2f3f88dc1e52f76af783639b9dc17dda7314650d0ac3440a6b71ff1";
constexpr const char* kAllowedSha256_7272 = "23c3aa49675dd71e30ab759c1d88f574dfa2721134aae8002399ff6af0dcb577";
constexpr const char* kAllowedSha256_7272_Tweaked = "8a381bf87893638e988eaedcdfab788f2f1e46be6e64cab45379b3d67ab5927e";

// WoW 1.12.1 / 1.18.1 (build 7272) base VAs (verified against WoW.exe bytes on disk)
constexpr uint32_t kDefaultImageBase = 0x00400000u;
constexpr uint32_t kVA_CGCameraUpdate = 0x00511BC0u;
constexpr uint32_t kVA_LuaDispatch = 0x00517350u;
constexpr uint32_t kVA_MaxCamDistFloat = 0x008089A4u; // RVA 0x4089A4 (.rdata)
constexpr uint32_t kVA_UnitGUID = 0x00515970u;
constexpr uint32_t kVA_GetObjectByGUID = 0x00464870u;
constexpr uint32_t kVA_LuaGetTop = 0x006F3070u;
constexpr uint32_t kVA_LuaToString = 0x006F3690u;
constexpr uint32_t kVA_LuaToNumber = 0x006F3620u;
constexpr uint32_t kVA_LuaIsNumber = 0x006F34D0u;
constexpr uint32_t kVA_LuaToBoolean = 0x006F3660u;
constexpr uint32_t kVA_LuaPushNil = 0x006F37F0u;
constexpr uint32_t kVA_LuaPushBoolean = 0x006F39F0u;
constexpr uint32_t kVA_LuaPushNumber = 0x006F3810u;
constexpr uint32_t kVA_LuaPushString = 0x006F3890u;

// Camera object offsets (verified 1.12.1 CGCamera layout)
constexpr uint32_t kCamOff_Pos = 0x08u;            // Vec3
constexpr uint32_t kCamOff_Forward = 0x14u;        // Vec3
constexpr uint32_t kCamOff_Right = 0x20u;          // Vec3
constexpr uint32_t kCamOff_Up = 0x2Cu;             // Vec3
constexpr uint32_t kCamOff_NearClip = 0x38u;       // float
constexpr uint32_t kCamOff_Fov = 0x40u;            // float (radians)
constexpr uint32_t kCamOff_CurrentDist = 0xECu;    // float
constexpr uint32_t kCamOff_DesiredDist = 0x198u;   // float

// Expected x86 prologues verified against build 7272 WoW.exe
constexpr uint8_t kPrologue_CamUpdate[6] = { 0x56, 0x8B, 0xF2, 0x85, 0xF6, 0x57 };
constexpr uint8_t kPrologue_LuaDispatch[6] = { 0x55, 0x8B, 0xEC, 0x83, 0xEC, 0x08 };

// Calling conventions (verified against Vanilla 1.12.1 client)
using FnCameraUpdate = int(__fastcall*)(void* unknown1, uint32_t camera);
using FnLuaCFunction = int(__fastcall*)(void* L);
using FnLuaGetTop = int(__fastcall*)(void* L);
using FnLuaToString = const char* (__fastcall*)(void* L, int idx);
using FnLuaToNumber = double(__fastcall*)(void* L, int idx);
using FnLuaIsNumber = int(__fastcall*)(void* L, int idx);
using FnLuaToBoolean = int(__fastcall*)(void* L, int idx);
using FnLuaPushNil = void(__fastcall*)(void* L);
using FnLuaPushBoolean = void(__fastcall*)(void* L, int val);
using FnLuaPushNumber = void(__fastcall*)(void* L, double val);
using FnLuaPushString = void(__fastcall*)(void* L, const char* s);
using FnUnitGUID = uint64_t(__fastcall*)(const char* unitID);
using FnGetObjectByGUID = uint32_t(__fastcall*)(uint64_t guid);
using FnUnitGetPosition = tc::Vec3* (__thiscall*)(uint32_t self, tc::Vec3* outPos);

// Resolved function pointers
FnUnitGUID p_UnitGUID = nullptr;
FnGetObjectByGUID p_GetObjectByGUID = nullptr;
FnLuaGetTop p_lua_gettop = nullptr;
FnLuaToString p_lua_tostring = nullptr;
FnLuaToNumber p_lua_tonumber = nullptr;
FnLuaIsNumber p_lua_isnumber = nullptr;
FnLuaToBoolean p_lua_toboolean = nullptr;
FnLuaPushNil p_lua_pushnil = nullptr;
FnLuaPushBoolean p_lua_pushboolean = nullptr;
FnLuaPushNumber p_lua_pushnumber = nullptr;
FnLuaPushString p_lua_pushstring = nullptr;

FnCameraUpdate g_origCameraUpdate = nullptr;
FnLuaCFunction g_origLuaDispatch = nullptr;

// Module & runtime state
HMODULE g_self = nullptr;
uintptr_t g_baseSlide = 0;
wchar_t g_wowDir[MAX_PATH] = {};
wchar_t g_iniPath[MAX_PATH] = {};
tc::Logger g_log;
tc::Config g_cfg;

bool g_loadCalled = false;
bool g_active = false;
bool g_hasUnitXP = false;
bool g_hasSuperWoW = false;
bool g_hasNampower = false;
bool g_hasComfyAtmos = false;
bool g_minhookReady = false;

CRITICAL_SECTION g_stateLock;
bool g_stateLockInit = false;

// Live runtime targets (driven by INI + Lua bridge)
struct RuntimeState {
    float curShoulderX = 0.0f;
    float curVerticalZ = 0.0f;
    float curPitchRad = 0.0f;
    float curFovDeg = 0.0f;
    bool curFovInit = false;
    float curZoom = 0.0f;
    bool curZoomInit = false;

    float targetFovDeltaDeg = 0.0f;
    float targetHeightM = 1.8f;
    float targetDistYd = 10.0f;
    bool zoomActive = false;
    bool moving = false;
    float bobPhase = 0.0f;
    float curSpeedNorm = 0.0f;       // smoothly ramped 0..1 for movement FOV & bob
    float smoothDt = 0.016f;         // EMA-filtered frame delta (removes frame-time jitter)
    // Turning controller state
    float lastRawYaw = 0.0f;
    bool hasLastRawYaw = false;
    float turnVelNorm = 0.0f;        // smoothed angular turn speed [0..1]
    float curTurnYaw = 0.0f;
    float curTurnPitch = 0.0f;
    bool hasTurnAngles = false;

    tc::TraumaShake shake;
    tc::SplitPivotDamping pivotDamp;
    tc::BossRigLadder bossRig;

    float lastNativeFovRad = 0.0f;
    float lastNativeDist = 0.0f;
    LARGE_INTEGER qpcFreq = {};
    LARGE_INTEGER lastQpc = {};
    bool qpcInit = false;
};

RuntimeState g_rt;

uintptr_t Slide(uint32_t va) {
    return static_cast<uintptr_t>(va) + g_baseSlide;
}

bool CheckPrologueOrDetour(uintptr_t addr, const uint8_t* expected, size_t len, uint8_t outBytes[6], bool& outIsDetour) {
    outIsDetour = false;
    __try {
        std::memcpy(outBytes, reinterpret_cast<const void*>(addr), 6);
        if (std::memcmp(outBytes, expected, len) == 0) return true;
        // Accept an existing x86 JMP rel32 (0xE9) detour installed by a peer DLL (e.g. UnitXP_SP3.dll).
        // MinHook safely chains on top of an existing E9 trampoline!
        if (outBytes[0] == 0xE9) {
            outIsDetour = true;
            return true;
        }
        return false;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
}

void GetDirectoryOf(const wchar_t* fullPath, wchar_t* outDir, size_t cap) {
    wcscpy_s(outDir, cap, fullPath);
    wchar_t* slash = wcsrchr(outDir, L'\\');
    if (!slash) slash = wcsrchr(outDir, L'/');
    if (slash) *slash = L'\0';
}

bool PatchMaxCameraDistance(float dist) {
    const float clamped = tc::Sanitize(dist, 15.0f, 120.0f, 50.0f);
    if (std::fabs(clamped - 50.0f) < 0.01f) return true;
    auto* ptr = reinterpret_cast<float*>(Slide(kVA_MaxCamDistFloat));
    __try {
        float oldVal = *ptr;
        if (!std::isfinite(oldVal) || oldVal < 1.0f || oldVal > 500.0f) {
            g_log.Write("max_camera_distance skipped: unexpected value %.3f at 0x%p", oldVal, ptr);
            return false;
        }
        DWORD oldProt = 0;
        if (!VirtualProtect(ptr, sizeof(float), PAGE_READWRITE, &oldProt)) {
            g_log.Write("max_camera_distance VirtualProtect failed: %lu", GetLastError());
            return false;
        }
        *ptr = clamped;
        VirtualProtect(ptr, sizeof(float), oldProt, &oldProt);
        g_log.Write("max_camera_distance patched: %.2f -> %.2f", oldVal, clamped);
        return true;
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        g_log.Write("max_camera_distance exception during patch");
        return false;
    }
}

float ComputeFrameDt() {
    if (!g_rt.qpcInit) {
        QueryPerformanceFrequency(&g_rt.qpcFreq);
        QueryPerformanceCounter(&g_rt.lastQpc);
        g_rt.qpcInit = (g_rt.qpcFreq.QuadPart > 0);
        g_rt.smoothDt = 0.016f;
        return g_rt.smoothDt;
    }
    LARGE_INTEGER now = {};
    QueryPerformanceCounter(&now);
    const double rawD = static_cast<double>(now.QuadPart - g_rt.lastQpc.QuadPart) /
                        static_cast<double>(g_rt.qpcFreq.QuadPart);
    g_rt.lastQpc = now;
    // Clamp spikes (alt-tab/stutter) and apply gentle EMA filter to eliminate micro-chatter
    const float rawDt = tc::Sanitize(static_cast<float>(rawD), 0.0005f, 0.05f, g_rt.smoothDt);
    g_rt.smoothDt = g_rt.smoothDt + (rawDt - g_rt.smoothDt) * 0.25f;
    return g_rt.smoothDt;
}

bool TryGetUnitWorldPos(const char* unitId, tc::Vec3& outPos) {
    if (!p_UnitGUID || !p_GetObjectByGUID) return false;
    __try {
        const uint64_t guid = p_UnitGUID(unitId);
        if (guid == 0) return false;
        const uint32_t obj = p_GetObjectByGUID(guid);
        if (obj == 0 || (obj & 1u) != 0) return false;
        const uint32_t vtbl = *reinterpret_cast<const uint32_t*>(obj);
        if (vtbl == 0 || (vtbl & 1u) != 0) return false;
        const uint32_t fnPtr = *reinterpret_cast<const uint32_t*>(vtbl + 0x14u);
        if (fnPtr == 0 || (fnPtr & 1u) != 0) return false;
        auto fn = reinterpret_cast<FnUnitGetPosition>(fnPtr);
        fn(obj, &outPos);
        return std::isfinite(outPos.x) && std::isfinite(outPos.y) && std::isfinite(outPos.z);
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        return false;
    }
}

void ApplyCameraEffects(uint32_t camera, float dt) {
    if (camera == 0 || (camera & 1u) != 0) return;

    __try {
        const tc::Config cfg = g_cfg;
        if (!cfg.enabled) return;

        auto* pos = reinterpret_cast<tc::Vec3*>(camera + kCamOff_Pos);
        auto* fwd = reinterpret_cast<tc::Vec3*>(camera + kCamOff_Forward);
        auto* right = reinterpret_cast<tc::Vec3*>(camera + kCamOff_Right);
        auto* up = reinterpret_cast<tc::Vec3*>(camera + kCamOff_Up);
        auto* nearClipPtr = reinterpret_cast<float*>(camera + kCamOff_NearClip);
        auto* fovPtr = reinterpret_cast<float*>(camera + kCamOff_Fov);
        auto* curDistPtr = reinterpret_cast<float*>(camera + kCamOff_CurrentDist);
        auto* desDistPtr = reinterpret_cast<float*>(camera + kCamOff_DesiredDist);

        // Sanity-check camera pointers before touching anything
        const float nativeFovRad = *fovPtr;
        const float nativeDist = *curDistPtr;
        if (!std::isfinite(nativeFovRad) || nativeFovRad < 0.2f || nativeFovRad > 3.0f) return;
        if (!std::isfinite(nativeDist) || nativeDist < 0.0f || nativeDist > 200.0f) return;

        g_rt.lastNativeFovRad = nativeFovRad;
        g_rt.lastNativeDist = nativeDist;

        // Optional near-clip distance guard (prevents slicing character/close geometry)
        if (cfg.nearClipEnabled) {
            const float curNear = *nearClipPtr;
            if (std::isfinite(curNear) && curNear >= 0.05f && curNear <= 5.0f) {
                *nearClipPtr = tc::Sanitize(cfg.nearClipDist, 0.2f, 1.5f, curNear);
            }
        }

        // Measure live angular turn velocity for turn FOV blur pulse
        const float rawYaw = std::atan2(fwd->y, fwd->x);
        const float rawPitch = std::asin(tc::Sanitize(fwd->z, -0.99f, 0.99f, 0.0f));
        float wantTurnVel = 0.0f;
        if (g_rt.hasLastRawYaw && dt > 0.0005f) {
            const float dyaw = std::fabs(tc::WrapAngle(rawYaw - g_rt.lastRawYaw));
            const float radPerSec = dyaw / dt;
            wantTurnVel = std::max(0.0f, std::min(1.0f, radPerSec / tc::Sanitize(cfg.turnFovSensRadS, 1.0f, 12.0f, 4.5f)));
        }
        g_rt.lastRawYaw = rawYaw;
        g_rt.hasLastRawYaw = true;
        g_rt.turnVelNorm = tc::ExpSmooth(g_rt.turnVelNorm, wantTurnVel, 8.0f, dt, 0.001f);

        // Smoothly ramp movement intensity 0..1 so FOV boost & head-bob glide instead of popping
        const float targetSpd = g_rt.moving ? 1.0f : 0.0f;
        g_rt.curSpeedNorm = tc::ExpSmooth(g_rt.curSpeedNorm, targetSpd, 4.0f, dt, 0.0005f);

        // 1. Live FOV + dynamic movement FOV + turn FOV blur pulse (always safe; UnitXP does not touch FOV)
        const float turnFovAdd = (!cfg.reducedMotion && cfg.turnFovEnabled) ? (g_rt.turnVelNorm * tc::Sanitize(cfg.turnFovBoostDeg, 0.0f, 12.0f, 0.0f)) : 0.0f;
        const bool wantFov = cfg.fovOverride || (std::fabs(g_rt.targetFovDeltaDeg) > 0.01f) ||
                             (!cfg.reducedMotion && g_rt.curSpeedNorm > 0.001f && cfg.moveFovDeg > 0.01f) ||
                             (turnFovAdd > 0.01f);
        if (wantFov) {
            const float baseDeg = cfg.fovOverride ? cfg.baseFovDeg : (nativeFovRad * tc::kRadToDeg);
            float targetDeg = tc::Sanitize(baseDeg + g_rt.targetFovDeltaDeg + turnFovAdd, 45.0f, 130.0f, baseDeg);
            targetDeg = tc::ComputeTargetFovDeg(targetDeg, g_rt.curSpeedNorm, cfg.moveFovDeg, cfg.reducedMotion);
            if (!g_rt.curFovInit) {
                g_rt.curFovDeg = nativeFovRad * tc::kRadToDeg;
                g_rt.curFovInit = true;
            }
            g_rt.curFovDeg = tc::ExpSmooth(g_rt.curFovDeg, targetDeg, cfg.dampFov, dt, 0.005f);
            *fovPtr = tc::Sanitize(g_rt.curFovDeg * tc::kDegToRad, 0.785f, 2.35f, nativeFovRad);
        } else {
            g_rt.curFovInit = false;
        }

        // 2. Boss rig ladder distance bonus (jackke88/wow-souls #3)
        float rigDistBonus = 0.0f;
        float rigPitchBonus = 0.0f;
        if (cfg.bossRigEnabled) {
            g_rt.bossRig.Step(g_rt.targetHeightM, dt, cfg.bossRigRate, rigDistBonus, rigPitchBonus);
        } else {
            g_rt.bossRig.Reset();
        }

        // 3. Exact / absolute zoom target (+ boss rig zoom-out)
        if (g_rt.zoomActive || rigDistBonus > 0.01f) {
            const float baseZoom = g_rt.zoomActive ? cfg.zoomTarget : nativeDist;
            const float targetZoom = tc::Sanitize(baseZoom + rigDistBonus, 1.0f, cfg.maxCameraDistance, nativeDist);
            if (!g_rt.curZoomInit) {
                g_rt.curZoom = nativeDist;
                g_rt.curZoomInit = true;
            }
            g_rt.curZoom = tc::ExpSmooth(g_rt.curZoom, targetZoom, cfg.dampZoom, dt, cfg.snapEpsilon);
            *curDistPtr = g_rt.curZoom;
            *desDistPtr = g_rt.curZoom;
        } else {
            g_rt.curZoomInit = false;
        }

        // 4. First-person guard for positional offsets
        if (nativeDist < 0.5f) return;

        // 5. Split XZ / Y pivot damping + teleport snap (jackke88/wow-souls #2)
        // FIX: When verticalOnlyDamping is true (default), ONLY damp Z so horizontal turning
        // stays 100% locked to the circular orbit arc — zero chord-cutting / character clipping!
        if (cfg.splitDampingEnabled) {
            const float rawX = pos->x;
            const float rawY = pos->y;
            *pos = g_rt.pivotDamp.Update(*pos, dt, cfg.followRateXZ, cfg.followRateZ, cfg.followSnapDist);
            if (cfg.verticalOnlyDamping) {
                pos->x = rawX;
                pos->y = rawY;
                g_rt.pivotDamp.smoothed.x = rawX;
                g_rt.pivotDamp.smoothed.y = rawY;
            }
        } else {
            g_rt.pivotDamp.Reset();
        }

        // 5b. Optional angular orbit turn smoothing (spherical arc — never clips!)
        if (cfg.turnSmoothEnabled && !cfg.targetLockEnabled) {
            if (!g_rt.hasTurnAngles) {
                g_rt.curTurnYaw = rawYaw;
                g_rt.curTurnPitch = rawPitch;
                g_rt.hasTurnAngles = true;
            }
            const float tr = tc::Sanitize(cfg.turnSmoothRate, 4.0f, 40.0f, 18.0f);
            g_rt.curTurnYaw = tc::ExpSmoothAngle(g_rt.curTurnYaw, rawYaw, tr, dt, 0.0001f);
            g_rt.curTurnPitch = tc::ExpSmoothAngle(g_rt.curTurnPitch, rawPitch, tr, dt, 0.0001f);
            const float cp = std::cos(g_rt.curTurnPitch);
            tc::Vec3 tFwd = tc::VecNormalize({ cp * std::cos(g_rt.curTurnYaw), cp * std::sin(g_rt.curTurnYaw), std::sin(g_rt.curTurnPitch) }, *fwd);
            const tc::Vec3 worldUp = { 0.0f, 0.0f, 1.0f };
            tc::Vec3 tRight = tc::VecNormalize(tc::VecCross(tFwd, worldUp), *right);
            tc::Vec3 tUp = tc::VecNormalize(tc::VecCross(tRight, tFwd), *up);
            *fwd = tFwd;
            *right = tRight;
            *up = tUp;
        } else {
            g_rt.hasTurnAngles = false;
        }

        // 6. Head bobbing (smoothly ramped Z oscillation; suppressed on reduced_motion)
        float bobZ = 0.0f;
        if (cfg.bobEnabled && !cfg.reducedMotion && g_rt.curSpeedNorm > 0.001f && cfg.bobAmplitude > 0.0001f) {
            g_rt.bobPhase += tc::kTwoPi * cfg.bobFrequencyHz * dt;
            if (g_rt.bobPhase >= tc::kTwoPi) g_rt.bobPhase = std::fmod(g_rt.bobPhase, tc::kTwoPi);
            bobZ = tc::ComputeBobZ(g_rt.bobPhase, cfg.bobAmplitude * g_rt.curSpeedNorm, true, false);
        }

        // 7. ActionCam shoulder/vertical/pitch offsets (skip if respecting UnitXP_SP3.dll)
        const bool skipOffsets = g_hasUnitXP && cfg.respectUnitXPOffsets;
        if (!skipOffsets) {
            g_rt.curShoulderX = tc::ExpSmooth(g_rt.curShoulderX, cfg.shoulderX, cfg.dampOffset, dt, cfg.snapEpsilon);
            g_rt.curVerticalZ = tc::ExpSmooth(g_rt.curVerticalZ, cfg.verticalZ, cfg.dampOffset, dt, cfg.snapEpsilon);

            // Sightline anti-occlusion pitch solver (jackke88/wow-souls #5)
            float wantPitch = cfg.pitchBiasRad + rigPitchBonus;
            if (cfg.sightlineEnabled) {
                wantPitch = tc::SolveSightlinePitchBias(wantPitch, g_rt.targetDistYd, 0.55f, cfg.sightlineFloorDeg);
            }

            // Rate-capped lock-on pitch tracking with sub-pixel epsilon (jackke88/wow-souls #4)
            if (cfg.lockCapEnabled) {
                g_rt.curPitchRad = tc::RateCappedAngleStep(g_rt.curPitchRad, wantPitch, cfg.lockTrackRate, cfg.lockPitchSpeed, dt);
            } else {
                g_rt.curPitchRad = tc::ExpSmoothAngle(g_rt.curPitchRad, wantPitch, cfg.dampOffset, dt, 0.0001f);
            }

            if (std::fabs(g_rt.curShoulderX) > 0.0001f) {
                pos->x += right->x * g_rt.curShoulderX;
                pos->y += right->y * g_rt.curShoulderX;
                pos->z += right->z * g_rt.curShoulderX;
            }
            if (std::fabs(g_rt.curVerticalZ) > 0.0001f) {
                pos->z += g_rt.curVerticalZ;
            }
            if (std::fabs(g_rt.curPitchRad) > 0.0001f) {
                tc::Vec3 newFwd = { fwd->x, fwd->y, fwd->z + g_rt.curPitchRad };
                newFwd = tc::VecNormalize(newFwd, *fwd);
                const tc::Vec3 worldUp = { 0.0f, 0.0f, 1.0f };
                tc::Vec3 newRight = tc::VecNormalize(tc::VecCross(newFwd, worldUp), *right);
                tc::Vec3 newUp = tc::VecNormalize(tc::VecCross(newRight, newFwd), *up);
                *fwd = newFwd;
                *right = newRight;
                *up = newUp;
            }
        }

        if (std::fabs(bobZ) > 0.0001f) {
            pos->z += bobZ;
        }

        // 7b. Live 3D Target Lock (smoothly frames current target with rate-capped yaw/pitch)
        if (cfg.targetLockEnabled && cfg.targetLockStrength > 0.01f) {
            tc::Vec3 tgtPos = {};
            if (TryGetUnitWorldPos("target", tgtPos)) {
                tgtPos.z += cfg.targetLockZBias;
                tc::Vec3 toTgt = { tgtPos.x - pos->x, tgtPos.y - pos->y, tgtPos.z - pos->z };
                const float dist = tc::VecLen(toTgt);
                if (std::isfinite(dist) && dist >= 1.5f && dist <= 80.0f) {
                    const tc::Vec3 desired = tc::VecNormalize(toTgt, *fwd);
                    const float curYaw = std::atan2(fwd->y, fwd->x);
                    const float curPitch = std::asin(tc::Sanitize(fwd->z, -0.99f, 0.99f, 0.0f));
                    const float wantYaw = std::atan2(desired.y, desired.x);
                    const float wantPitch = std::asin(tc::Sanitize(desired.z, -0.95f, 0.95f, 0.0f));
                    const float rate = cfg.lockTrackRate * tc::Sanitize(cfg.targetLockStrength, 0.05f, 1.0f, 0.65f);
                    const float nextYaw = tc::RateCappedAngleStep(curYaw, wantYaw, rate, cfg.lockYawSpeed, dt);
                    const float nextPitch = tc::RateCappedAngleStep(curPitch, wantPitch, rate, cfg.lockPitchSpeed, dt);
                    const float cp = std::cos(nextPitch);
                    tc::Vec3 lFwd = tc::VecNormalize({ cp * std::cos(nextYaw), cp * std::sin(nextYaw), std::sin(nextPitch) }, *fwd);
                    const tc::Vec3 worldUp = { 0.0f, 0.0f, 1.0f };
                    tc::Vec3 lRight = tc::VecNormalize(tc::VecCross(lFwd, worldUp), *right);
                    tc::Vec3 lUp = tc::VecNormalize(tc::VecCross(lRight, lFwd), *up);
                    *fwd = lFwd;
                    *right = lRight;
                    *up = lUp;
                    g_rt.targetDistYd = dist;
                }
            }
        }

        // 8. Trauma^2 deterministic multi-sine combat shake (jackke88/wow-souls #1)
        // Applied strictly AFTER pose/tracking so shake never feeds back into smoothing!
        const tc::ShakeOutput sh = g_rt.shake.Step(dt, cfg.shakeDecay, cfg.shakeScale, !cfg.shakeEnabled || cfg.reducedMotion);
        if (std::fabs(sh.shiftX) > 0.00001f || std::fabs(sh.shiftY) > 0.00001f) {
            pos->x += right->x * sh.shiftX + up->x * sh.shiftY;
            pos->y += right->y * sh.shiftX + up->y * sh.shiftY;
            pos->z += right->z * sh.shiftX + up->z * sh.shiftY;
        }
        if (std::fabs(sh.yawRad) > 0.00001f || std::fabs(sh.pitchRad) > 0.00001f) {
            tc::Vec3 sFwd = {
                fwd->x + right->x * sh.yawRad + up->x * sh.pitchRad,
                fwd->y + right->y * sh.yawRad + up->y * sh.pitchRad,
                fwd->z + right->z * sh.yawRad + up->z * sh.pitchRad
            };
            sFwd = tc::VecNormalize(sFwd, *fwd);
            const tc::Vec3 worldUp = { 0.0f, 0.0f, 1.0f };
            tc::Vec3 sRight = tc::VecNormalize(tc::VecCross(sFwd, worldUp), *right);
            tc::Vec3 sUp = tc::VecNormalize(tc::VecCross(sRight, sFwd), *up);
            *fwd = sFwd;
            *right = sRight;
            *up = sUp;
        }
    } __except (EXCEPTION_EXECUTE_HANDLER) {
        // Never crash the game client on transient/invalid camera state.
    }
}

int __fastcall Hook_CGCameraUpdate(void* unknown1, uint32_t camera) {
    // Always call original first so UnitXP_SP3.dll (or other peers) complete normally.
    const int ret = g_origCameraUpdate ? g_origCameraUpdate(unknown1, camera) : 0;
    if (g_active && g_stateLockInit) {
        EnterCriticalSection(&g_stateLock);
        const float dt = ComputeFrameDt();
        ApplyCameraEffects(camera, dt);
        LeaveCriticalSection(&g_stateLock);
    }
    return ret;
}

bool HandleLuaSet(const char* key, void* L, int top) {
    if (!key || top < 3) return false;
    const bool hasNum = (p_lua_isnumber(L, 3) != 0);
    const float num = hasNum ? static_cast<float>(p_lua_tonumber(L, 3)) : 0.0f;
    const bool bval = hasNum ? (num != 0.0f) : (p_lua_toboolean(L, 3) != 0);

    if (std::strcmp(key, "enabled") == 0) { g_cfg.enabled = bval; return true; }
    if (std::strcmp(key, "reduced_motion") == 0) { g_cfg.reducedMotion = bval; return true; }
    if (std::strcmp(key, "fov_override") == 0) { g_cfg.fovOverride = bval; return true; }
    if (std::strcmp(key, "zoom_active") == 0) { g_rt.zoomActive = bval; return true; }
    if (std::strcmp(key, "bob_enabled") == 0) { g_cfg.bobEnabled = bval; return true; }
    if (std::strcmp(key, "moving") == 0) { g_rt.moving = bval; return true; }
    if (std::strcmp(key, "respect_unitxp_offsets") == 0) { g_cfg.respectUnitXPOffsets = bval; return true; }
    if (std::strcmp(key, "shake_enabled") == 0) { g_cfg.shakeEnabled = bval; return true; }
    if (std::strcmp(key, "split_damping_enabled") == 0) { g_cfg.splitDampingEnabled = bval; return true; }
    if (std::strcmp(key, "boss_rig_enabled") == 0) { g_cfg.bossRigEnabled = bval; return true; }
    if (std::strcmp(key, "lock_cap_enabled") == 0) { g_cfg.lockCapEnabled = bval; return true; }
    if (std::strcmp(key, "target_lock_enabled") == 0) { g_cfg.targetLockEnabled = bval; return true; }
    if (std::strcmp(key, "sightline_enabled") == 0) { g_cfg.sightlineEnabled = bval; return true; }
    // Turning & motion-blur-feel booleans
    if (std::strcmp(key, "vertical_only_damping") == 0) { g_cfg.verticalOnlyDamping = bval; return true; }
    if (std::strcmp(key, "turn_smooth_enabled") == 0) { g_cfg.turnSmoothEnabled = bval; return true; }
    if (std::strcmp(key, "turn_fov_enabled") == 0) { g_cfg.turnFovEnabled = bval; return true; }
    if (std::strcmp(key, "near_clip_enabled") == 0) { g_cfg.nearClipEnabled = bval; return true; }

    if (!hasNum || !std::isfinite(num)) return false;

    if (std::strcmp(key, "shoulder_x") == 0) { g_cfg.shoulderX = tc::Sanitize(num, -3.0f, 3.0f, g_cfg.shoulderX); return true; }
    if (std::strcmp(key, "vertical_z") == 0) { g_cfg.verticalZ = tc::Sanitize(num, -1.5f, 3.0f, g_cfg.verticalZ); return true; }
    if (std::strcmp(key, "pitch_bias_rad") == 0) { g_cfg.pitchBiasRad = tc::Sanitize(num, -0.35f, 0.35f, g_cfg.pitchBiasRad); return true; }
    if (std::strcmp(key, "base_fov_deg") == 0) { g_cfg.baseFovDeg = tc::Sanitize(num, 45.0f, 130.0f, g_cfg.baseFovDeg); return true; }
    if (std::strcmp(key, "fov_delta") == 0) { g_rt.targetFovDeltaDeg = tc::Sanitize(num, -25.0f, 25.0f, g_rt.targetFovDeltaDeg); return true; }
    if (std::strcmp(key, "move_fov_deg") == 0) { g_cfg.moveFovDeg = tc::Sanitize(num, 0.0f, 18.0f, g_cfg.moveFovDeg); return true; }
    if (std::strcmp(key, "zoom_target") == 0) { g_cfg.zoomTarget = tc::Sanitize(num, 1.0f, g_cfg.maxCameraDistance, g_cfg.zoomTarget); return true; }
    if (std::strcmp(key, "bob_amplitude") == 0) { g_cfg.bobAmplitude = tc::Sanitize(num, 0.0f, 0.25f, g_cfg.bobAmplitude); return true; }
    if (std::strcmp(key, "bob_frequency_hz") == 0) { g_cfg.bobFrequencyHz = tc::Sanitize(num, 0.2f, 4.0f, g_cfg.bobFrequencyHz); return true; }
    if (std::strcmp(key, "damp_offset") == 0) { g_cfg.dampOffset = tc::Sanitize(num, 0.5f, 30.0f, g_cfg.dampOffset); return true; }
    if (std::strcmp(key, "damp_fov") == 0) { g_cfg.dampFov = tc::Sanitize(num, 0.5f, 30.0f, g_cfg.dampFov); return true; }
    if (std::strcmp(key, "damp_zoom") == 0) { g_cfg.dampZoom = tc::Sanitize(num, 0.5f, 30.0f, g_cfg.dampZoom); return true; }
    // Souls combat setters
    if (std::strcmp(key, "shake_scale") == 0) { g_cfg.shakeScale = tc::Sanitize(num, 0.0f, 1.0f, g_cfg.shakeScale); return true; }
    if (std::strcmp(key, "shake_decay") == 0) { g_cfg.shakeDecay = tc::Sanitize(num, 0.2f, 10.0f, g_cfg.shakeDecay); return true; }
    if (std::strcmp(key, "follow_rate_xz") == 0) { g_cfg.followRateXZ = tc::Sanitize(num, 1.0f, 60.0f, g_cfg.followRateXZ); return true; }
    if (std::strcmp(key, "follow_rate_z") == 0) { g_cfg.followRateZ = tc::Sanitize(num, 1.0f, 60.0f, g_cfg.followRateZ); return true; }
    if (std::strcmp(key, "follow_snap_dist") == 0) { g_cfg.followSnapDist = tc::Sanitize(num, 2.0f, 40.0f, g_cfg.followSnapDist); return true; }
    if (std::strcmp(key, "boss_rig_rate") == 0) { g_cfg.bossRigRate = tc::Sanitize(num, 0.5f, 15.0f, g_cfg.bossRigRate); return true; }
    if (std::strcmp(key, "target_height_m") == 0) { g_rt.targetHeightM = tc::Sanitize(num, 1.0f, 12.0f, 1.8f); return true; }
    if (std::strcmp(key, "target_dist_yd") == 0) { g_rt.targetDistYd = tc::Sanitize(num, 0.5f, 80.0f, 10.0f); return true; }
    if (std::strcmp(key, "lock_track_rate") == 0) { g_cfg.lockTrackRate = tc::Sanitize(num, 0.5f, 30.0f, g_cfg.lockTrackRate); return true; }
    if (std::strcmp(key, "lock_yaw_speed") == 0) { g_cfg.lockYawSpeed = tc::Sanitize(num, 0.5f, 8.0f, g_cfg.lockYawSpeed); return true; }
    if (std::strcmp(key, "lock_pitch_speed") == 0) { g_cfg.lockPitchSpeed = tc::Sanitize(num, 0.5f, 6.0f, g_cfg.lockPitchSpeed); return true; }
    if (std::strcmp(key, "target_lock_strength") == 0) { g_cfg.targetLockStrength = tc::Sanitize(num, 0.05f, 1.0f, g_cfg.targetLockStrength); return true; }
    if (std::strcmp(key, "target_lock_z_bias") == 0) { g_cfg.targetLockZBias = tc::Sanitize(num, 0.0f, 3.0f, g_cfg.targetLockZBias); return true; }
    if (std::strcmp(key, "sightline_floor_deg") == 0) { g_cfg.sightlineFloorDeg = tc::Sanitize(num, -70.0f, -15.0f, g_cfg.sightlineFloorDeg); return true; }
    // Turning & motion-blur-feel floats
    if (std::strcmp(key, "turn_smooth_rate") == 0) { g_cfg.turnSmoothRate = tc::Sanitize(num, 4.0f, 40.0f, g_cfg.turnSmoothRate); return true; }
    if (std::strcmp(key, "turn_fov_boost_deg") == 0) { g_cfg.turnFovBoostDeg = tc::Sanitize(num, 0.0f, 12.0f, g_cfg.turnFovBoostDeg); return true; }
    if (std::strcmp(key, "turn_fov_sens_rads") == 0) { g_cfg.turnFovSensRadS = tc::Sanitize(num, 1.0f, 12.0f, g_cfg.turnFovSensRadS); return true; }
    if (std::strcmp(key, "near_clip_dist") == 0) { g_cfg.nearClipDist = tc::Sanitize(num, 0.2f, 1.5f, g_cfg.nearClipDist); return true; }
    return false;
}

void SaveCoreSettingsToIni() {
    wchar_t buf[64] = {};
    tc::SaveKeyToIni(g_iniPath, L"General", L"enabled", g_cfg.enabled ? L"true" : L"false");
    tc::SaveKeyToIni(g_iniPath, L"General", L"reduced_motion", g_cfg.reducedMotion ? L"true" : L"false");
    tc::SaveKeyToIni(g_iniPath, L"Offsets", L"fov_override", g_cfg.fovOverride ? L"true" : L"false");
    swprintf_s(buf, L"%.3f", g_cfg.shoulderX);
    tc::SaveKeyToIni(g_iniPath, L"Offsets", L"shoulder_x", buf);
    swprintf_s(buf, L"%.3f", g_cfg.verticalZ);
    tc::SaveKeyToIni(g_iniPath, L"Offsets", L"vertical_z", buf);
    swprintf_s(buf, L"%.4f", g_cfg.pitchBiasRad);
    tc::SaveKeyToIni(g_iniPath, L"Offsets", L"pitch_bias_rad", buf);
    swprintf_s(buf, L"%.2f", g_cfg.baseFovDeg);
    tc::SaveKeyToIni(g_iniPath, L"Offsets", L"base_fov_deg", buf);
    swprintf_s(buf, L"%.2f", g_cfg.zoomTarget);
    tc::SaveKeyToIni(g_iniPath, L"Offsets", L"zoom_target", buf);
    swprintf_s(buf, L"%.2f", g_cfg.moveFovDeg);
    tc::SaveKeyToIni(g_iniPath, L"Motion", L"move_fov_deg", buf);
    tc::SaveKeyToIni(g_iniPath, L"Motion", L"bob_enabled", g_cfg.bobEnabled ? L"true" : L"false");
    swprintf_s(buf, L"%.3f", g_cfg.bobAmplitude);
    tc::SaveKeyToIni(g_iniPath, L"Motion", L"bob_amplitude", buf);
    tc::SaveKeyToIni(g_iniPath, L"Compatibility", L"respect_unitxp_offsets", g_cfg.respectUnitXPOffsets ? L"true" : L"false");
    tc::SaveKeyToIni(g_iniPath, L"SoulsCombat", L"shake_enabled", g_cfg.shakeEnabled ? L"true" : L"false");
    swprintf_s(buf, L"%.2f", g_cfg.shakeScale);
    tc::SaveKeyToIni(g_iniPath, L"SoulsCombat", L"shake_scale", buf);
    swprintf_s(buf, L"%.2f", g_cfg.shakeDecay);
    tc::SaveKeyToIni(g_iniPath, L"SoulsCombat", L"shake_decay", buf);
    tc::SaveKeyToIni(g_iniPath, L"SoulsCombat", L"split_damping_enabled", g_cfg.splitDampingEnabled ? L"true" : L"false");
    swprintf_s(buf, L"%.1f", g_cfg.followRateXZ);
    tc::SaveKeyToIni(g_iniPath, L"SoulsCombat", L"follow_rate_xz", buf);
    swprintf_s(buf, L"%.1f", g_cfg.followRateZ);
    tc::SaveKeyToIni(g_iniPath, L"SoulsCombat", L"follow_rate_z", buf);
    tc::SaveKeyToIni(g_iniPath, L"SoulsCombat", L"boss_rig_enabled", g_cfg.bossRigEnabled ? L"true" : L"false");
    tc::SaveKeyToIni(g_iniPath, L"SoulsCombat", L"lock_cap_enabled", g_cfg.lockCapEnabled ? L"true" : L"false");
    tc::SaveKeyToIni(g_iniPath, L"SoulsCombat", L"target_lock_enabled", g_cfg.targetLockEnabled ? L"true" : L"false");
    swprintf_s(buf, L"%.2f", g_cfg.targetLockStrength);
    tc::SaveKeyToIni(g_iniPath, L"SoulsCombat", L"target_lock_strength", buf);
    swprintf_s(buf, L"%.2f", g_cfg.targetLockZBias);
    tc::SaveKeyToIni(g_iniPath, L"SoulsCombat", L"target_lock_z_bias", buf);
    tc::SaveKeyToIni(g_iniPath, L"SoulsCombat", L"sightline_enabled", g_cfg.sightlineEnabled ? L"true" : L"false");
    swprintf_s(buf, L"%.1f", g_cfg.sightlineFloorDeg);
    tc::SaveKeyToIni(g_iniPath, L"SoulsCombat", L"sightline_floor_deg", buf);
    tc::SaveKeyToIni(g_iniPath, L"Turning", L"vertical_only_damping", g_cfg.verticalOnlyDamping ? L"true" : L"false");
    tc::SaveKeyToIni(g_iniPath, L"Turning", L"turn_smooth_enabled", g_cfg.turnSmoothEnabled ? L"true" : L"false");
    swprintf_s(buf, L"%.1f", g_cfg.turnSmoothRate);
    tc::SaveKeyToIni(g_iniPath, L"Turning", L"turn_smooth_rate", buf);
    tc::SaveKeyToIni(g_iniPath, L"Turning", L"turn_fov_enabled", g_cfg.turnFovEnabled ? L"true" : L"false");
    swprintf_s(buf, L"%.1f", g_cfg.turnFovBoostDeg);
    tc::SaveKeyToIni(g_iniPath, L"Turning", L"turn_fov_boost_deg", buf);
    swprintf_s(buf, L"%.1f", g_cfg.turnFovSensRadS);
    tc::SaveKeyToIni(g_iniPath, L"Turning", L"turn_fov_sens_rads", buf);
    tc::SaveKeyToIni(g_iniPath, L"Turning", L"near_clip_enabled", g_cfg.nearClipEnabled ? L"true" : L"false");
    swprintf_s(buf, L"%.2f", g_cfg.nearClipDist);
    tc::SaveKeyToIni(g_iniPath, L"Turning", L"near_clip_dist", buf);
}

// Chained hook on UnitXP Lua dispatcher (0x00517350).
// Handles only "tc:*" commands; forwards everything else transparently to original/UnitXP_SP3.dll.
int __fastcall Hook_LuaDispatch(void* L) {
    if (g_active && p_lua_gettop && p_lua_tostring) {
        const int top = p_lua_gettop(L);
        if (top >= 1) {
            const char* cmd = p_lua_tostring(L, 1);
            if (cmd && std::strncmp(cmd, "tc:", 3) == 0) {
                const char* sub = cmd + 3;
                EnterCriticalSection(&g_stateLock);

                if (std::strcmp(sub, "version") == 0) {
                    LeaveCriticalSection(&g_stateLock);
                    p_lua_pushstring(L, kVersion);
                    return 1;
                }
                if (std::strcmp(sub, "caps") == 0) {
                    char buf[220] = {};
                    sprintf_s(buf, "fov=1;zoom=1;actioncam=%d;bob=1;shake=1;splitdamp=1;bossrig=1;lockcap=1;sightline=1;unitxp=%d;respect_unitxp=%d",
                              (g_hasUnitXP && g_cfg.respectUnitXPOffsets) ? 0 : 1,
                              g_hasUnitXP ? 1 : 0,
                              g_cfg.respectUnitXPOffsets ? 1 : 0);
                    LeaveCriticalSection(&g_stateLock);
                    p_lua_pushstring(L, buf);
                    return 1;
                }
                if (std::strcmp(sub, "shake") == 0) {
                    float amt = 0.45f;
                    if (top >= 2 && p_lua_isnumber(L, 2)) {
                        amt = tc::Sanitize(static_cast<float>(p_lua_tonumber(L, 2)), 0.0f, 1.0f, 0.45f);
                    }
                    g_rt.shake.Add(amt);
                    const float curT = g_rt.shake.trauma;
                    LeaveCriticalSection(&g_stateLock);
                    p_lua_pushnumber(L, curT);
                    return 1;
                }
                if (std::strcmp(sub, "status") == 0) {
                    char buf[256] = {};
                    sprintf_s(buf, "dll=%s active=1 enabled=%d unitxp=%d respect=%d fov=%.1f zoom=%.1f sx=%.2f vz=%.2f pitch=%.3f bob=%d",
                              kVersion, g_cfg.enabled ? 1 : 0, g_hasUnitXP ? 1 : 0,
                              g_cfg.respectUnitXPOffsets ? 1 : 0,
                              g_rt.lastNativeFovRad * tc::kRadToDeg,
                              g_rt.lastNativeDist,
                              g_cfg.shoulderX, g_cfg.verticalZ, g_cfg.pitchBiasRad,
                              g_cfg.bobEnabled ? 1 : 0);
                    LeaveCriticalSection(&g_stateLock);
                    p_lua_pushstring(L, buf);
                    return 1;
                }
                if (std::strcmp(sub, "set") == 0 && top >= 3) {
                    const char* key = p_lua_tostring(L, 2);
                    const bool ok = HandleLuaSet(key, L, top);
                    LeaveCriticalSection(&g_stateLock);
                    p_lua_pushboolean(L, ok ? 1 : 0);
                    return 1;
                }
                if (std::strcmp(sub, "get") == 0 && top >= 2) {
                    const char* key = p_lua_tostring(L, 2);
                    double val = 0.0;
                    bool found = true;
                    if (key) {
                        if (std::strcmp(key, "shoulder_x") == 0) val = g_cfg.shoulderX;
                        else if (std::strcmp(key, "vertical_z") == 0) val = g_cfg.verticalZ;
                        else if (std::strcmp(key, "pitch_bias_rad") == 0) val = g_cfg.pitchBiasRad;
                        else if (std::strcmp(key, "base_fov_deg") == 0) val = g_cfg.baseFovDeg;
                        else if (std::strcmp(key, "fov_deg") == 0) val = g_rt.lastNativeFovRad * tc::kRadToDeg;
                        else if (std::strcmp(key, "move_fov_deg") == 0) val = g_cfg.moveFovDeg;
                        else if (std::strcmp(key, "zoom_target") == 0) val = g_cfg.zoomTarget;
                        else if (std::strcmp(key, "zoom_current") == 0) val = g_rt.lastNativeDist;
                        else if (std::strcmp(key, "bob_amplitude") == 0) val = g_cfg.bobAmplitude;
                        else if (std::strcmp(key, "enabled") == 0) val = g_cfg.enabled ? 1.0 : 0.0;
                        else if (std::strcmp(key, "fov_override") == 0) val = g_cfg.fovOverride ? 1.0 : 0.0;
                        else if (std::strcmp(key, "bob_enabled") == 0) val = g_cfg.bobEnabled ? 1.0 : 0.0;
                        else if (std::strcmp(key, "reduced_motion") == 0) val = g_cfg.reducedMotion ? 1.0 : 0.0;
                        else if (std::strcmp(key, "respect_unitxp_offsets") == 0) val = g_cfg.respectUnitXPOffsets ? 1.0 : 0.0;
                        else found = false;
                    } else {
                        found = false;
                    }
                    LeaveCriticalSection(&g_stateLock);
                    if (found) p_lua_pushnumber(L, val); else p_lua_pushnil(L);
                    return 1;
                }
                if (std::strcmp(sub, "swap_shoulder") == 0) {
                    g_cfg.shoulderX = -g_cfg.shoulderX;
                    const float sx = g_cfg.shoulderX;
                    LeaveCriticalSection(&g_stateLock);
                    p_lua_pushnumber(L, sx);
                    return 1;
                }
                if (std::strcmp(sub, "toggle_lock") == 0) {
                    g_cfg.targetLockEnabled = !g_cfg.targetLockEnabled;
                    const bool st = g_cfg.targetLockEnabled;
                    LeaveCriticalSection(&g_stateLock);
                    p_lua_pushboolean(L, st ? 1 : 0);
                    return 1;
                }
                if (std::strcmp(sub, "reset") == 0) {
                    g_cfg.shoulderX = 0.0f;
                    g_cfg.verticalZ = 0.0f;
                    g_cfg.pitchBiasRad = 0.0f;
                    g_cfg.fovOverride = false;
                    g_cfg.bobEnabled = false;
                    g_rt.targetFovDeltaDeg = 0.0f;
                    g_rt.zoomActive = false;
                    g_rt.curShoulderX = 0.0f;
                    g_rt.curVerticalZ = 0.0f;
                    g_rt.curPitchRad = 0.0f;
                    g_rt.curFovInit = false;
                    g_rt.curZoomInit = false;
                    g_rt.targetHeightM = 1.8f;
                    g_rt.shake.Clear();
                    g_rt.pivotDamp.Reset();
                    g_rt.bossRig.Reset();
                    LeaveCriticalSection(&g_stateLock);
                    p_lua_pushboolean(L, 1);
                    return 1;
                }
                if (std::strcmp(sub, "save_ini") == 0) {
                    SaveCoreSettingsToIni();
                    LeaveCriticalSection(&g_stateLock);
                    p_lua_pushboolean(L, 1);
                    return 1;
                }

                LeaveCriticalSection(&g_stateLock);
                p_lua_pushnil(L);
                return 1;
            }
        }
    }
    return g_origLuaDispatch ? g_origLuaDispatch(L) : 0;
}

} // namespace

extern "C" __declspec(dllexport) const char* TC_GetVersion() {
    return kVersion;
}

extern "C" __declspec(dllexport) int TC_IsActive() {
    return g_active ? 1 : 0;
}

// VanillaFixes main-thread initialization hook (runs after all dlls.txt DLLs are mapped).
// Always returns 0 on recoverable skips so VanillaFixes never aborts WoW.exe.
extern "C" __declspec(dllexport) DWORD Load() {
    if (g_loadCalled) return 0;
    g_loadCalled = true;

    wchar_t exePath[MAX_PATH] = {};
    if (!GetModuleFileNameW(nullptr, exePath, MAX_PATH)) return 0;
    GetDirectoryOf(exePath, g_wowDir, MAX_PATH);
    g_log.Init(g_wowDir);
    g_log.Write("TortoiseCamera.dll %s Load() starting", kVersion);

    // Resolve TortoiseCamera.ini next to DLL, fallback to WoW.exe dir
    wchar_t dllPath[MAX_PATH] = {};
    wchar_t dllDir[MAX_PATH] = {};
    if (g_self && GetModuleFileNameW(g_self, dllPath, MAX_PATH)) {
        GetDirectoryOf(dllPath, dllDir, MAX_PATH);
        swprintf_s(g_iniPath, L"%s\\TortoiseCamera.ini", dllDir);
    }
    if (GetFileAttributesW(g_iniPath) == INVALID_FILE_ATTRIBUTES) {
        swprintf_s(g_iniPath, L"%s\\TortoiseCamera.ini", g_wowDir);
    }

    if (tc::LoadConfigFromIni(g_iniPath, g_cfg)) {
        g_log.Write("loaded INI: enabled=%d skipFix=%d reduced=%d sx=%.2f vz=%.2f pitch=%.3f fovOvr=%d baseFov=%.1f moveFov=%.1f bob=%d maxDist=%.1f respectUnitXP=%d",
                    g_cfg.enabled, g_cfg.cameraSkipFix, g_cfg.reducedMotion,
                    g_cfg.shoulderX, g_cfg.verticalZ, g_cfg.pitchBiasRad,
                    g_cfg.fovOverride, g_cfg.baseFovDeg, g_cfg.moveFovDeg,
                    g_cfg.bobEnabled, g_cfg.maxCameraDistance, g_cfg.respectUnitXPOffsets);
    } else {
        g_log.Write("no INI found; using safe defaults");
    }

    if (!g_cfg.enabled) {
        g_log.Write("disabled in INI; skipping hooks cleanly");
        return 0;
    }

    // SHA-256 fingerprint gate BEFORE touching any byte in WoW.exe
    std::string sha;
    if (!tc::ComputeFileSha256Hex(exePath, sha)) {
        g_log.Write("failed to compute WoW.exe SHA-256; skipping hooks cleanly");
        return 0;
    }
    g_log.Write("WoW.exe SHA-256: %s", sha.c_str());
    if (_stricmp(sha.c_str(), kAllowedSha256_7979) != 0 &&
        _stricmp(sha.c_str(), kAllowedSha256_7272) != 0 &&
        _stricmp(sha.c_str(), kAllowedSha256_7272_Tweaked) != 0) {
        g_log.Write("SHA-256 not in allowlist; skipping all patches/hooks safely");
        return 0;
    }

    // ASLR base slide
    g_baseSlide = reinterpret_cast<uintptr_t>(GetModuleHandleW(nullptr)) - kDefaultImageBase;

    // Peer coexistence detection
    g_hasUnitXP = (GetModuleHandleA("UnitXP_SP3.dll") != nullptr);
    g_hasSuperWoW = (GetModuleHandleA("SuperWoWhook.dll") != nullptr);
    g_hasNampower = (GetModuleHandleA("nampower.dll") != nullptr);
    g_hasComfyAtmos = (GetModuleHandleA("comfyatmos.dll") != nullptr);
    g_log.Write("peers: UnitXP_SP3=%d SuperWoW=%d nampower=%d comfyatmos=%d",
                g_hasUnitXP, g_hasSuperWoW, g_hasNampower, g_hasComfyAtmos);

    // Resolve Lua C API & Unit position functions
    p_UnitGUID = reinterpret_cast<FnUnitGUID>(Slide(kVA_UnitGUID));
    p_GetObjectByGUID = reinterpret_cast<FnGetObjectByGUID>(Slide(kVA_GetObjectByGUID));
    p_lua_gettop = reinterpret_cast<FnLuaGetTop>(Slide(kVA_LuaGetTop));
    p_lua_tostring = reinterpret_cast<FnLuaToString>(Slide(kVA_LuaToString));
    p_lua_tonumber = reinterpret_cast<FnLuaToNumber>(Slide(kVA_LuaToNumber));
    p_lua_isnumber = reinterpret_cast<FnLuaIsNumber>(Slide(kVA_LuaIsNumber));
    p_lua_toboolean = reinterpret_cast<FnLuaToBoolean>(Slide(kVA_LuaToBoolean));
    p_lua_pushnil = reinterpret_cast<FnLuaPushNil>(Slide(kVA_LuaPushNil));
    p_lua_pushboolean = reinterpret_cast<FnLuaPushBoolean>(Slide(kVA_LuaPushBoolean));
    p_lua_pushnumber = reinterpret_cast<FnLuaPushNumber>(Slide(kVA_LuaPushNumber));
    p_lua_pushstring = reinterpret_cast<FnLuaPushString>(Slide(kVA_LuaPushString));

    // Prologue check before hooking: accept original bytes OR an existing E9 peer detour (e.g. UnitXP_SP3.dll)
    const uintptr_t camAddr = Slide(kVA_CGCameraUpdate);
    const uintptr_t luaAddr = Slide(kVA_LuaDispatch);
    uint8_t camBytes[6] = {}, luaBytes[6] = {};
    bool camDetour = false, luaDetour = false;
    const bool camOk = CheckPrologueOrDetour(camAddr, kPrologue_CamUpdate, sizeof(kPrologue_CamUpdate), camBytes, camDetour);
    const bool luaOk = CheckPrologueOrDetour(luaAddr, kPrologue_LuaDispatch, sizeof(kPrologue_LuaDispatch), luaBytes, luaDetour);
    g_log.Write("prologue check: CGCameraUpdate=%d (detour=%d, 0x%08X: %02X %02X %02X %02X %02X %02X)",
                camOk, camDetour, static_cast<unsigned>(camAddr),
                camBytes[0], camBytes[1], camBytes[2], camBytes[3], camBytes[4], camBytes[5]);
    g_log.Write("prologue check: LuaDispatch=%d (detour=%d, 0x%08X: %02X %02X %02X %02X %02X %02X)",
                luaOk, luaDetour, static_cast<unsigned>(luaAddr),
                luaBytes[0], luaBytes[1], luaBytes[2], luaBytes[3], luaBytes[4], luaBytes[5]);

    if (!camOk) {
        g_log.Write("CGCameraUpdate prologue mismatch; skipping camera hook");
    }
    if (!luaOk) {
        g_log.Write("LuaDispatch prologue mismatch; skipping lua hook");
    }

    // Apply max_camera_distance float if changed
    PatchMaxCameraDistance(g_cfg.maxCameraDistance);

    // Install chained MinHook detours
    MH_STATUS st = MH_Initialize();
    if (st != MH_OK && st != MH_ERROR_ALREADY_INITIALIZED) {
        g_log.Write("MH_Initialize failed: %d", static_cast<int>(st));
        return 0;
    }
    g_minhookReady = true;

    int hooksInstalled = 0;
    if (camOk) {
        if (MH_CreateHook(reinterpret_cast<LPVOID>(camAddr), &Hook_CGCameraUpdate,
                          reinterpret_cast<LPVOID*>(&g_origCameraUpdate)) == MH_OK &&
            MH_EnableHook(reinterpret_cast<LPVOID>(camAddr)) == MH_OK) {
            ++hooksInstalled;
            g_log.Write("hooked CGCameraUpdate at 0x%08X", static_cast<unsigned>(camAddr));
        } else {
            g_log.Write("failed to hook CGCameraUpdate");
        }
    }
    if (luaOk) {
        if (MH_CreateHook(reinterpret_cast<LPVOID>(luaAddr), &Hook_LuaDispatch,
                          reinterpret_cast<LPVOID*>(&g_origLuaDispatch)) == MH_OK &&
            MH_EnableHook(reinterpret_cast<LPVOID>(luaAddr)) == MH_OK) {
            ++hooksInstalled;
            g_log.Write("hooked LuaDispatch (tc:*) at 0x%08X", static_cast<unsigned>(luaAddr));
        } else {
            g_log.Write("failed to hook LuaDispatch");
        }
    }

    g_active = (hooksInstalled > 0);
    g_log.Write("TortoiseCamera.dll %s ready: active=%d hooks=%d", kVersion, g_active, hooksInstalled);
    return 0;
}

BOOL APIENTRY DllMain(HMODULE hModule, DWORD reason, LPVOID lpvReserved) {
    switch (reason) {
    case DLL_PROCESS_ATTACH: {
        g_self = hModule;
        DisableThreadLibraryCalls(hModule);
        if (!g_stateLockInit) {
            InitializeCriticalSection(&g_stateLock);
            g_stateLockInit = true;
        }
        // Pin DLL so chained MinHook trampolines can never dangle
        HMODULE pinned = nullptr;
        GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_PIN | GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS,
                           reinterpret_cast<LPCWSTR>(&DllMain), &pinned);
        break;
    }
    case DLL_PROCESS_DETACH: {
        if (lpvReserved == nullptr) {
            g_active = false;
            if (g_minhookReady) {
                MH_DisableHook(MH_ALL_HOOKS);
                MH_Uninitialize();
                g_minhookReady = false;
            }
            g_log.Shutdown();
            if (g_stateLockInit) {
                DeleteCriticalSection(&g_stateLock);
                g_stateLockInit = false;
            }
        }
        break;
    }
    default:
        break;
    }
    return TRUE;
}
