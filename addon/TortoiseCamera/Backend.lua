-- TortoiseCamera Backend.lua (v0.2.0-r2, Lua 5.0 compatible)
-- Capability discovery for stock Lua, TortoiseCamera.dll ("tc:*" chained bridge), and peer DLLs.
-- All calls are pcall-guarded so missing DLLs never cause Lua errors.

if type(TortoiseCamera) ~= "table" then TortoiseCamera = {} end
local TC = TortoiseCamera
TC.Backend = {}
local B = TC.Backend

B.caps = {
  stockZoom = false,
  stockYaw = false,
  nativeDll = false,
  nativeVersion = nil,
  nativeFov = false,
  nativeZoom = false,
  nativeActionCam = false,
  nativeBob = false,
  nativeShake = false,
  nativeSplitDamp = false,
  nativeBossRig = false,
  nativeLockCap = false,
  nativeSightline = false,
  unitxp = false,
  unitxpVersion = nil,
  superwow = false,
  nampower = false,
  vanillahelpers = false,
  comfyatmosphere = false,
  backendSelected = "stock",
}

B.owned = {
  zoomDelta = 0,
  yawActive = false,
}

function B:ProbeCVar(name)
  if GetCVar == nil then return nil end
  local ok, value = pcall(GetCVar, name)
  if ok then return value end
  return nil
end

function B:NativeCall(cmd, a1, a2)
  if type(UnitXP) ~= "function" then return false, nil end
  local ok, res = pcall(UnitXP, cmd, a1, a2)
  if ok then return true, res end
  return false, nil
end

function B:Discover()
  B.caps.stockZoom = (type(CameraZoomIn) == "function" and type(CameraZoomOut) == "function")
  B.caps.stockYaw = (type(MoveViewLeftStart) == "function" and type(MoveViewLeftStop) == "function"
                     and type(MoveViewRightStart) == "function" and type(MoveViewRightStop) == "function")

  -- Detect TortoiseCamera.dll via chained "tc:*" dispatcher
  B.caps.nativeDll = false
  B.caps.nativeVersion = nil
  B.caps.nativeFov = false
  B.caps.nativeZoom = false
  B.caps.nativeActionCam = false
  B.caps.nativeBob = false
  if type(UnitXP) == "function" then
    local ok, ver = B:NativeCall("tc:version")
    if ok and type(ver) == "string" and ver ~= "" then
      B.caps.nativeDll = true
      B.caps.nativeVersion = ver
      local okc, caps = B:NativeCall("tc:caps")
      if okc and type(caps) == "string" then
        B.caps.nativeFov = (string.find(caps, "fov=1", 1, true) ~= nil)
        B.caps.nativeZoom = (string.find(caps, "zoom=1", 1, true) ~= nil)
        B.caps.nativeActionCam = (string.find(caps, "actioncam=1", 1, true) ~= nil)
        B.caps.nativeBob = (string.find(caps, "bob=1", 1, true) ~= nil)
        B.caps.nativeShake = (string.find(caps, "shake=1", 1, true) ~= nil)
        B.caps.nativeSplitDamp = (string.find(caps, "splitdamp=1", 1, true) ~= nil)
        B.caps.nativeBossRig = (string.find(caps, "bossrig=1", 1, true) ~= nil)
        B.caps.nativeLockCap = (string.find(caps, "lockcap=1", 1, true) ~= nil)
        B.caps.nativeSightline = (string.find(caps, "sightline=1", 1, true) ~= nil)
      end
    end
  end

  -- Peer detection (read-only)
  B.caps.unitxp = false
  B.caps.unitxpVersion = nil
  if type(UnitXP) == "function" then
    local ok, res = pcall(UnitXP, "version", "version")
    if ok and type(res) ~= "nil" then
      B.caps.unitxp = true
      if type(res) == "string" or type(res) == "number" then B.caps.unitxpVersion = tostring(res) end
    else
      local ok2 = pcall(UnitXP, "nop", "nop")
      if ok2 then B.caps.unitxp = true end
    end
  end
  B.caps.superwow = (B:ProbeCVar("superwow") ~= nil) or (type(GetCVar) == "function" and B:ProbeCVar("SUPERWOW_VERSION") ~= nil)
  B.caps.comfyatmosphere = (B:ProbeCVar("comfyAtmosphere") ~= nil)
  B.caps.nampower = (type(GetNampowerVersion) == "function")
  B.caps.vanillahelpers = (type(VANILLAHELPERS_VERSION) ~= "nil" or type(VANILLA_HELPERS_VERSION) ~= "nil")
  B.caps.backendSelected = B.caps.nativeDll and "native" or "stock"
  TC:Trace("backend discover: nativeDll=" .. tostring(B.caps.nativeDll) .. " unitxp=" .. tostring(B.caps.unitxp))
end

function B:SetNative(key, value)
  if not B.caps.nativeDll then return false, "E_NO_DLL" end
  local ok, res = B:NativeCall("tc:set", key, value)
  return ok and res and true or false, res
end

function B:GetNative(key)
  if not B.caps.nativeDll then return nil end
  local ok, res = B:NativeCall("tc:get", key)
  if ok then return res end
  return nil
end

function B:SwapShoulder()
  if not B.caps.nativeDll then return nil end
  local ok, res = B:NativeCall("tc:swap_shoulder")
  if ok and type(res) == "number" then
    if TC.Settings then TC.Settings:Set("native.shoulderX", res, true) end
    return res
  end
  return nil
end

function B:ResetNative()
  if not B.caps.nativeDll then return false end
  local ok = B:NativeCall("tc:reset")
  return ok
end

function B:SaveIni()
  if not B.caps.nativeDll then return false end
  local ok, res = B:NativeCall("tc:save_ini")
  return ok and res and true or false
end

function B:TriggerShake(amount)
  if not B.caps.nativeDll then return nil end
  if TC.Settings and (TC.Settings:Get("souls.shakeEnabled") == false or TC.Settings:Get("motion.reducedMotion") == true) then
    return nil
  end
  local ok, res = B:NativeCall("tc:shake", amount or 0.45)
  if ok then return res end
  return nil
end

function B:ToggleLock()
  if not B.caps.nativeDll then return nil end
  local ok, res = B:NativeCall("tc:toggle_lock")
  if ok then
    if TC.Settings then TC.Settings:Set("souls.targetLockEnabled", res and true or false, true) end
    return res and true or false
  end
  return nil
end

function B:SyncAllFromSettings()
  if not B.caps.nativeDll or not TC.Settings then return end
  local S = TC.Settings
  B:SetNative("enabled", TC.state.enabled and not TC.state.emergencyDisabled)
  B:SetNative("reduced_motion", S:Get("motion.reducedMotion"))
  B:SetNative("respect_unitxp_offsets", S:Get("native.respectUnitXP"))
  B:SetNative("fov_override", S:Get("native.fovOverride"))
  B:SetNative("base_fov_deg", S:Get("native.baseFovDeg"))
  B:SetNative("move_fov_deg", S:Get("native.moveFovDeg"))
  B:SetNative("shoulder_x", S:Get("native.shoulderX"))
  B:SetNative("vertical_z", S:Get("native.verticalZ"))
  B:SetNative("pitch_bias_rad", S:Get("native.pitchBiasRad"))
  B:SetNative("bob_enabled", S:Get("native.bobEnabled"))
  B:SetNative("bob_amplitude", S:Get("native.bobAmplitude"))
  -- Souls Combat
  B:SetNative("shake_enabled", S:Get("souls.shakeEnabled"))
  B:SetNative("shake_scale", S:Get("souls.shakeScale"))
  B:SetNative("shake_decay", S:Get("souls.shakeDecay"))
  B:SetNative("split_damping_enabled", S:Get("souls.splitDamping"))
  B:SetNative("follow_rate_xz", S:Get("souls.followRateXZ"))
  B:SetNative("follow_rate_z", S:Get("souls.followRateZ"))
  B:SetNative("boss_rig_enabled", S:Get("souls.bossRigEnabled"))
  B:SetNative("boss_rig_rate", S:Get("souls.bossRigRate"))
  B:SetNative("lock_cap_enabled", S:Get("souls.lockCapEnabled"))
  B:SetNative("lock_track_rate", S:Get("souls.lockTrackRate"))
  B:SetNative("target_lock_enabled", S:Get("souls.targetLockEnabled"))
  B:SetNative("target_lock_strength", S:Get("souls.targetLockStrength"))
  B:SetNative("target_lock_z_bias", S:Get("souls.targetLockZBias"))
  B:SetNative("sightline_enabled", S:Get("souls.sightlineEnabled"))
  B:SetNative("sightline_floor_deg", S:Get("souls.sightlineFloorDeg"))
  -- Turning & Motion-Blur-Feel
  B:SetNative("vertical_only_damping", S:Get("turn.verticalOnlyDamp"))
  B:SetNative("turn_smooth_enabled", S:Get("turn.smoothEnabled"))
  B:SetNative("turn_smooth_rate", S:Get("turn.smoothRate"))
  B:SetNative("turn_fov_enabled", S:Get("turn.fovEnabled"))
  B:SetNative("turn_fov_boost_deg", S:Get("turn.fovBoostDeg"))
  B:SetNative("turn_fov_sens_rads", S:Get("turn.fovSensRadS"))
  B:SetNative("near_clip_enabled", S:Get("turn.nearClipEnabled"))
  B:SetNative("near_clip_dist", S:Get("turn.nearClipDist"))
end

function B:Capability(prop)
  if prop == "fov" then return B.caps.nativeFov, B.caps.nativeFov and "" or "requires TortoiseCamera.dll" end
  if prop == "exactZoom" then return B.caps.nativeZoom, B.caps.nativeZoom and "" or "requires TortoiseCamera.dll" end
  if prop == "actioncam" then return B.caps.nativeActionCam, B.caps.nativeActionCam and "" or "skipped when UnitXP_SP3 offsets respected" end
  if prop == "zoom" then return B.caps.stockZoom, B.caps.stockZoom and "" or "CameraZoomIn/Out not available" end
  if prop == "yaw" then return B.caps.stockYaw, B.caps.stockYaw and "" or "MoveViewStart not available" end
  return false, "not supported"
end

function B:Describe()
  local out = {}
  if B.caps.nativeDll then
    table.insert(out, "TortoiseCamera.dll v" .. tostring(B.caps.nativeVersion) .. " ACTIVE (fov=" .. tostring(B.caps.nativeFov) .. " zoom=" .. tostring(B.caps.nativeZoom) .. " actioncam=" .. tostring(B.caps.nativeActionCam) .. ")")
  else
    table.insert(out, "TortoiseCamera.dll: NOT loaded (stock Lua fallback)")
  end
  table.insert(out, "backends: stock(zoom=" .. tostring(B.caps.stockZoom) .. ", yaw=" .. tostring(B.caps.stockYaw) .. ")")
  if B.caps.unitxp then
    table.insert(out, "UnitXP SP3: detected" .. (B.caps.unitxpVersion and (" v" .. B.caps.unitxpVersion) or ""))
  else
    table.insert(out, "UnitXP SP3: not detected")
  end
  table.insert(out, "SuperWoW: " .. (B.caps.superwow and "detected" or "not detected") .. " | Nampower: " .. (B.caps.nampower and "detected" or "not detected") .. " | ComfyAtmosphere: " .. (B.caps.comfyatmosphere and "detected" or "not detected"))
  return out
end

function B:Apply(prop, value)
  if prop == "zoom" then return self:ApplyZoomDelta(value)
  elseif prop == "yaw" then return self:ApplyYaw(value)
  elseif prop == "fovDelta" then return self:SetNative("fov_delta", value)
  elseif prop == "exactZoom" then
    self:SetNative("zoom_target", value)
    return self:SetNative("zoom_active", true)
  end
  return false, "E_UNSUPPORTED"
end

function B:ApplyZoomDelta(steps)
  if not B.caps.stockZoom then return false, "E_UNSUPPORTED" end
  if type(steps) ~= "number" or steps ~= steps or (steps - steps) ~= 0 then return false, "E_NOT_FINITE" end
  local delta = steps - (B.owned.zoomDelta or 0)
  if delta == 0 then return true, "NO_CHANGE" end
  if delta > 0 then CameraZoomIn(delta) else CameraZoomOut(-delta) end
  B.owned.zoomDelta = steps
  return true, "OK"
end

function B:ApplyYaw(direction)
  if not B.caps.stockYaw then return false, "E_UNSUPPORTED" end
  if B.owned.yawActive then
    MoveViewLeftStop(); MoveViewRightStop()
    B.owned.yawActive = false
  end
  if direction and direction ~= 0 then
    if direction < 0 then MoveViewLeftStart(0.1) else MoveViewRightStart(0.1) end
    B.owned.yawActive = true
  end
  return true, "OK"
end

function B:ReleaseAll()
  if B.caps.nativeDll then
    B:SetNative("fov_delta", 0)
    B:SetNative("zoom_active", false)
    if not TC.state.enabled or TC.state.emergencyDisabled then
      B:ResetNative()
    end
  end
  if B.caps.stockZoom and (B.owned.zoomDelta or 0) ~= 0 then
    local z = B.owned.zoomDelta
    if z > 0 then CameraZoomOut(z) else CameraZoomIn(-z) end
    B.owned.zoomDelta = 0
  end
  if B.owned.yawActive and B.caps.stockYaw then
    MoveViewLeftStop(); MoveViewRightStop()
    B.owned.yawActive = false
  end
end
