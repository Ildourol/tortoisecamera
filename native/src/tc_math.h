#pragma once
// TortoiseCamera clean-room math utilities (MIT)

#include <algorithm>
#include <cmath>

namespace tc {

constexpr float kPi = 3.14159265358979323846f;
constexpr float kTwoPi = 6.28318530717958647692f;
constexpr float kDegToRad = kPi / 180.0f;
constexpr float kRadToDeg = 180.0f / kPi;

struct Vec3 {
    float x, y, z;
};

inline float Sanitize(float v, float lo, float hi, float fallback) {
    if (!std::isfinite(v)) return fallback;
    return std::max(lo, std::min(hi, v));
}

inline float ClampDt(float dt) {
    return Sanitize(dt, 0.0f, 0.1f, 0.0f);
}

inline float ExpSmooth(float cur, float target, float rate, float dt, float eps) {
    dt = ClampDt(dt);
    if (!std::isfinite(cur)) return target;
    if (!std::isfinite(target)) return cur;
    if (std::fabs(target - cur) <= eps) return target;
    const float alpha = std::max(0.0f, std::min(1.0f, 1.0f - std::exp(-std::max(0.0f, rate) * dt)));
    return cur + (target - cur) * alpha;
}

inline float WrapAngle(float a) {
    if (!std::isfinite(a)) return 0.0f;
    return std::atan2(std::sin(a), std::cos(a));
}

inline float ExpSmoothAngle(float cur, float target, float rate, float dt, float eps) {
    const float delta = WrapAngle(target - cur);
    if (std::fabs(delta) <= eps) return target;
    const float alpha = std::max(0.0f, std::min(1.0f, 1.0f - std::exp(-std::max(0.0f, rate) * ClampDt(dt))));
    return cur + delta * alpha;
}

inline float ComputeBobZ(float phase, float amp, bool moving, bool reducedMotion) {
    if (!moving || reducedMotion || amp <= 0.0f || !std::isfinite(phase)) return 0.0f;
    return amp * std::sin(phase);
}

inline float ComputeTargetFovDeg(float baseFovDeg, float speedNorm, float maxBoostDeg, bool reducedMotion) {
    const float base = Sanitize(baseFovDeg, 45.0f, 130.0f, 90.0f);
    if (reducedMotion) return base;
    const float spd = std::max(0.0f, std::min(1.0f, speedNorm));
    return Sanitize(base + spd * Sanitize(maxBoostDeg, 0.0f, 18.0f, 0.0f), 45.0f, 135.0f, base);
}

inline float VecLen(const Vec3& v) {
    return std::sqrt(v.x * v.x + v.y * v.y + v.z * v.z);
}

inline Vec3 VecNormalize(const Vec3& v, const Vec3& fallback) {
    const float len = VecLen(v);
    if (!std::isfinite(len) || len < 1e-5f) return fallback;
    const float inv = 1.0f / len;
    return { v.x * inv, v.y * inv, v.z * inv };
}

inline Vec3 VecCross(const Vec3& a, const Vec3& b) {
    return {
        a.y * b.z - a.z * b.y,
        a.z * b.x - a.x * b.z,
        a.x * b.y - a.y * b.x
    };
}

} // namespace tc
