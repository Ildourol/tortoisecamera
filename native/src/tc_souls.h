#pragma once
// TortoiseCamera Souls Combat Camera module (MIT)
// Clean-room C++17 port of combat camera math inspired by jackke88/wow-souls (MIT OR Apache-2.0):
//   1. Trauma^2 deterministic multi-sine hit shake (post-pose, zero RNG)
//   2. Split XZ / Y pivot damping with teleport snap
//   3. Target-size / boss rig ladder (smooth distance & pitch scaling)
//   4. Rate-capped lock-on yaw/pitch tracking
//   5. Capsule anti-occlusion sightline pitch solver

#include "tc_math.h"
#include <algorithm>
#include <cmath>

namespace tc {

// ---------------------------------------------------------------------------
// 1. Trauma^2 deterministic multi-sine combat shake
// ---------------------------------------------------------------------------
struct ShakeOutput {
    float yawRad = 0.0f;
    float pitchRad = 0.0f;
    float rollRad = 0.0f;
    float shiftX = 0.0f;
    float shiftY = 0.0f;
};

struct TraumaShake {
    float trauma = 0.0f;     // [0, 1]
    float time = 0.0f;       // wrapped phase accumulator
    static constexpr float kMaxTurnRad = 0.0209f; // ~1.2 deg
    static constexpr float kMaxShiftYd = 0.04f;

    void Add(float amount) {
        if (!std::isfinite(amount) || amount <= 0.0f) return;
        trauma = std::min(1.0f, trauma + amount);
    }

    void Clear() {
        trauma = 0.0f;
    }

    ShakeOutput Step(float dt, float decayPerSec, float userScale, bool reducedMotion) {
        ShakeOutput out;
        dt = ClampDt(dt);
        time += dt;
        if (time > 1000.0f) time = std::fmod(time, 1000.0f);

        const float decay = Sanitize(decayPerSec, 0.2f, 10.0f, 2.5f);
        trauma = std::max(0.0f, trauma - decay * dt);
        if (reducedMotion || userScale <= 0.0001f || trauma <= 0.0001f) return out;

        const float k = trauma * trauma * std::max(0.0f, std::min(1.0f, userScale));
        const float t = time;
        out.yawRad   = k * kMaxTurnRad * std::sin(kTwoPi * 17.0f * t + 0.3f);
        out.pitchRad = k * kMaxTurnRad * std::sin(kTwoPi * 23.0f * t + 1.7f);
        out.rollRad  = k * kMaxTurnRad * 0.5f * std::sin(kTwoPi * 13.0f * t + 2.9f);
        out.shiftX   = k * kMaxShiftYd * std::sin(kTwoPi * 19.0f * t + 0.9f);
        out.shiftY   = k * kMaxShiftYd * std::sin(kTwoPi * 29.0f * t + 2.2f);
        return out;
    }
};

// ---------------------------------------------------------------------------
// 2. Split XZ / Y pivot damping with teleport snap
// ---------------------------------------------------------------------------
struct SplitPivotDamping {
    Vec3 smoothed = {};
    bool init = false;

    void Reset() { init = false; }

    Vec3 Update(const Vec3& target, float dt, float rateXZ, float rateZ, float snapDist) {
        if (!init || !std::isfinite(smoothed.x) || !std::isfinite(smoothed.y) || !std::isfinite(smoothed.z)) {
            smoothed = target;
            init = true;
            return smoothed;
        }
        const float dx = target.x - smoothed.x;
        const float dy = target.y - smoothed.y;
        const float dz = target.z - smoothed.z;
        const float distSq = dx * dx + dy * dy + dz * dz;
        const float snap = std::max(1.0f, snapDist);
        if (distSq > snap * snap) {
            smoothed = target;
            return smoothed;
        }
        const float rXZ = Sanitize(rateXZ, 1.0f, 60.0f, 25.0f);
        const float rZ  = Sanitize(rateZ,  1.0f, 60.0f, 9.0f);
        const float eps = 0.0005f;
        smoothed.x = ExpSmooth(smoothed.x, target.x, rXZ, dt, eps);
        smoothed.y = ExpSmooth(smoothed.y, target.y, rXZ, dt, eps);
        smoothed.z = ExpSmooth(smoothed.z, target.z, rZ,  dt, eps);
        return smoothed;
    }
};

// ---------------------------------------------------------------------------
// 3. Target-size / boss rig ladder (smoothly zooms out for large/boss mobs)
// ---------------------------------------------------------------------------
struct BossRigLadder {
    float curDistBonus = 0.0f;
    float curPitchBonus = 0.0f;

    // targetHeightM: 1.8 (normal/human) -> 3.5 (large/elite) -> 6.0+ (huge/boss)
    void Step(float targetHeightM, float dt, float rigRate, float& outDistBonus, float& outPitchBonus) {
        const float h = Sanitize(targetHeightM, 1.0f, 12.0f, 1.8f);
        // Piecewise linear ladder (converted to yards ~1.135)
        float wantDist = 0.0f;
        float wantPitch = 0.0f;
        if (h <= 1.8f) {
            wantDist = 0.0f;
            wantPitch = 0.0f;
        } else if (h <= 3.5f) {
            const float u = (h - 1.8f) / (3.5f - 1.8f);
            wantDist = u * 1.14f;     // +1.0m (~1.14 yd)
            wantPitch = u * 0.08f;
        } else {
            const float u = std::min(1.0f, (h - 3.5f) / (6.0f - 3.5f));
            wantDist = 1.14f + u * 2.27f; // up to +3.41 yd for huge bosses
            wantPitch = 0.08f + u * 0.07f;
        }
        const float rate = Sanitize(rigRate, 0.5f, 15.0f, 3.0f);
        curDistBonus = ExpSmooth(curDistBonus, wantDist, rate, dt, 0.001f);
        curPitchBonus = ExpSmooth(curPitchBonus, wantPitch, rate, dt, 0.001f);
        outDistBonus = curDistBonus;
        outPitchBonus = curPitchBonus;
    }

    void Reset() {
        curDistBonus = 0.0f;
        curPitchBonus = 0.0f;
    }
};

// ---------------------------------------------------------------------------
// 4. Rate-capped lock-on yaw/pitch smoothing (prevents target-switch whip)
// ---------------------------------------------------------------------------
inline float RateCappedAngleStep(float cur, float target, float expRate, float maxSpeedRadPerSec, float dt) {
    dt = ClampDt(dt);
    const float delta = WrapAngle(target - cur);
    const float alpha = std::max(0.0f, std::min(1.0f, 1.0f - std::exp(-Sanitize(expRate, 0.5f, 30.0f, 10.0f) * dt)));
    float step = delta * alpha;
    const float maxStep = std::max(0.0f, maxSpeedRadPerSec) * dt;
    if (step > maxStep) step = maxStep;
    if (step < -maxStep) step = -maxStep;
    return cur + step;
}

// ---------------------------------------------------------------------------
// 5. Anti-occlusion sightline pitch solver (clears player capsule)
// ---------------------------------------------------------------------------
inline float SolveSightlinePitchBias(float basePitchRad, float targetDistYd, float playerCapsuleRadiusYd, float floorDeg) {
    const float dist = std::max(0.5f, targetDistYd);
    const float clearR = std::max(0.3f, playerCapsuleRadiusYd + 0.15f);
    // Only apply down-sweep when target is close in melee range
    if (dist > 8.0f) return basePitchRad;
    const float floorRad = Sanitize(floorDeg, -70.0f, -15.0f, -55.0f) * kDegToRad;
    const float stepRad = kDegToRad;
    float p = basePitchRad;
    // Simple 2D clearance check: ensure downward sightline offset exceeds capsule overhang ratio
    const float neededAngle = -std::atan2(clearR * (1.0f - std::min(1.0f, dist / 8.0f)), dist);
    while (p > neededAngle && p > floorRad) {
        p -= stepRad;
    }
    return std::max(p, floorRad);
}

} // namespace tc
