-- TortoiseCamera Engine.lua (v0.2.0-r2, Lua 5.0 compatible)
-- Pure-Lua policy core: verified-signal situation detection (DEAD, DIALOGUE, COMBAT, DEFAULT),
-- 0.15s dialogue close grace with snapshot/restore, priority arbitration with hysteresis,
-- additive/exclusive effect blending, frame-rate independent exponential smoothing, ownership tokens.

if type(TortoiseCamera) ~= "table" then TortoiseCamera = {} end
local TC = TortoiseCamera
TC.Engine = {}
local E = TC.Engine

E.PRIORITY = {
  SUSPENDED = 100,
  DEAD = 95,
  CINEMATIC = 90,
  MANUAL = 80,
  DIALOGUE = 75,
  INPUT_GRACE = 70,
  COMBAT = 50,
  MOVEMENT = 40,
  EXPLORATION = 30,
  DEFAULT = 10,
}

E.DT_MAX = 0.25
E.TAU_MIN = 0.02
E.EPSILON = 0.0001
E.INPUT_GRACE_DEFAULT = 1.5
E.DEBOUNCE_DEFAULT = 0.15
E.DIALOGUE_GRACE = 0.15

-- Clean-room target deltas (actioncam baseline; comfort/classic scale these)
E.SITUATIONS = {
  DEFAULT  = { fovDelta =  0, shoulderBias =  0.00 },
  COMBAT   = { fovDelta =  4, shoulderBias =  0.15 },
  DIALOGUE = { fovDelta = -6, shoulderBias = -0.35 },
  DEAD     = { fovDelta =  0, shoulderBias =  0.00 },
}

function E:Reset()
  self.time = 0
  self.current = "DEFAULT"
  self.pending = nil
  self.pendingSince = 0
  self.manualUntil = 0
  self.effects = {}
  self.smoothed = {}
  self.targets = {}
  self.lastCombat = false
  self.zoneDirty = false
  self.owns = {}
  self.inputCount = 0
  self.dialogueWindow = nil
  self.dialogueCloseAt = nil
  self.lastSentFovDelta = nil
end

function E:Init()
  if not self.time then self:Reset() end
end

function E:SetContextFlag(flag, value)
  if flag == "inCombat" then
    self.lastCombat = value and true or false
    if self.lastCombat and self.dialogueWindow then
      -- Combat interrupts dialogue camera immediately
      self.dialogueWindow = nil
      self.dialogueCloseAt = nil
      TC:Trace("dialogue interrupted by combat")
    end
  end
end

function E:OnDialogueOpen(group)
  self:Init()
  if TC.Settings and TC.Settings:Get("native.dialogueEnabled") == false then return end
  self.dialogueCloseAt = nil
  self.dialogueWindow = group
  TC:Trace("dialogue open: " .. tostring(group))
end

function E:OnDialogueClose(group)
  self:Init()
  if self.dialogueWindow == group then
    self.dialogueCloseAt = (self.time or 0) + E.DIALOGUE_GRACE
    TC:Trace("dialogue close grace: " .. tostring(group))
  end
end

function E:ClearDialogueImmediate()
  self.dialogueWindow = nil
  self.dialogueCloseAt = nil
end

function E:OnZoneChanged()
  self.zoneDirty = true
end

function E:OnWorldEnter()
  self.zoneDirty = true
  self:ClearDialogueImmediate()
end

function E:Detect(ctx)
  local best = "DEFAULT"
  local bestRank = E.PRIORITY.DEFAULT
  if ctx.dead then
    return "DEAD", E.PRIORITY.DEAD
  end
  if ctx.loading then
    if E.PRIORITY.CINEMATIC > bestRank then best = "CINEMATIC"; bestRank = E.PRIORITY.CINEMATIC end
  end
  if ctx.dialogue and E.PRIORITY.DIALOGUE > bestRank then
    best = "DIALOGUE"; bestRank = E.PRIORITY.DIALOGUE
  end
  if ctx.inCombat and E.PRIORITY.COMBAT > bestRank then
    best = "COMBAT"; bestRank = E.PRIORITY.COMBAT
  end
  return best, bestRank
end

function E:Resolve(ctx, dt)
  local candidate = self:Detect(ctx)
  if candidate == self.current then
    self.pending = nil
    return self.current
  end
  if self.pending ~= candidate then
    self.pending = candidate
    self.pendingSince = self.time
  end
  if self.time - self.pendingSince >= (self.debounce or E.DEBOUNCE_DEFAULT) then
    self.current = candidate
    self.pending = nil
  end
  return self.current
end

function E:BuildContext(now)
  local ctx = {}
  ctx.now = now
  ctx.inCombat = self.lastCombat
  if UnitAffectingCombat then
    local ok, v = pcall(UnitAffectingCombat, "player")
    if ok and v then ctx.inCombat = true end
  end
  ctx.loading = (now < (TC.state.loadingUntil or 0))
  ctx.dead = false
  if UnitIsDeadOrGhost then
    local ok, v = pcall(UnitIsDeadOrGhost, "player")
    if ok and v then ctx.dead = true end
  elseif UnitIsDead then
    local ok, v = pcall(UnitIsDead, "player")
    if ok and v then ctx.dead = true end
  end
  ctx.dialogue = (self.dialogueWindow ~= nil)
  ctx.manual = (now < (self.manualUntil or 0))
  ctx.enabled = TC.state.enabled and not TC.state.emergencyDisabled
  return ctx
end

function E:EffectsFor(profile, ctx)
  local effects = {}
  if not ctx.enabled then return effects end
  if not TC.Backend or not TC.Backend.caps or not TC.Backend.caps.nativeDll then
    return effects
  end
  local preset = (TC.Settings and TC.Settings:Get("preset")) or "classic"
  if preset == "classic" then return effects end
  local sit = E.SITUATIONS[profile] or E.SITUATIONS.DEFAULT
  local fovScale = (preset == "comfort") and 0.4 or 1.0
  if sit.fovDelta ~= 0 then
    table.insert(effects, { property = "fovDelta", kind = "exclusive", value = sit.fovDelta * fovScale })
  end
  return effects
end

function E:Blend(effects)
  local out = {}
  local exclusive = {}
  local additive = {}
  local i, eff
  for i = 1, table.getn(effects) do
    eff = effects[i]
    if eff and eff.property and type(eff.value) == "number" and eff.value == eff.value and (eff.value - eff.value) == 0 then
      if eff.kind == "exclusive" then
        exclusive[eff.property] = eff.value
      else
        if additive[eff.property] == nil then additive[eff.property] = 0 end
        additive[eff.property] = additive[eff.property] + eff.value
      end
    end
  end
  local prop, v
  for prop, v in pairs(additive) do
    if exclusive[prop] == nil then out[prop] = { value = v, kind = "additive" } end
  end
  for prop, v in pairs(exclusive) do
    out[prop] = { value = v, kind = "exclusive" }
  end
  return out
end

function E:StepValue(current, target, dt, tau)
  if tau == nil or tau <= 0 then return target end
  if tau < E.TAU_MIN then tau = E.TAU_MIN end
  if dt < 0 then dt = 0 end
  if dt > E.DT_MAX then dt = E.DT_MAX end
  if dt == 0 then return current end
  local alpha = 1 - math.exp(-dt / tau)
  local nextValue = current + (target - current) * alpha
  if math.abs(target - nextValue) < E.EPSILON then nextValue = target end
  return nextValue
end

function E:Step(dt)
  if not self.time then self:Reset() end
  if type(dt) ~= "number" or dt ~= dt or dt < 0 then dt = 0 end
  if dt > E.DT_MAX then dt = E.DT_MAX end
  self.time = self.time + dt
  local now = self.time

  -- Resolve 0.15s dialogue close grace timer
  if self.dialogueCloseAt and now >= self.dialogueCloseAt then
    self.dialogueCloseAt = nil
    self.dialogueWindow = nil
    TC:Trace("dialogue closed after grace")
  end

  local ctx = self:BuildContext(now)
  if not ctx.enabled then
    if self.current ~= "SUSPENDED" then
      self.current = "SUSPENDED"
      self.pending = nil
      self:ReleaseAll()
    end
    return
  end
  if self.current == "SUSPENDED" then self.current = "DEFAULT" end
  local profile = self:Resolve(ctx, dt)

  -- Push live movement state to TortoiseCamera.dll (only when API exists)
  if TC.Backend and TC.Backend.caps and TC.Backend.caps.nativeDll and GetUnitSpeed then
    local ok, spd = pcall(GetUnitSpeed, "player")
    if ok and type(spd) == "number" then
      TC.Backend:SetNative("moving", spd > 0.1)
    end
  end

  local effects = self:EffectsFor(profile, ctx)
  local blended = self:Blend(effects)
  local fovEff = blended["fovDelta"]
  local targetFov = fovEff and fovEff.value or 0
  if TC.Backend and TC.Backend.caps and TC.Backend.caps.nativeDll then
    if self.lastSentFovDelta ~= targetFov then
      self.lastSentFovDelta = targetFov
      TC.Backend:SetNative("fov_delta", targetFov)
    end
  end
end

function E:NotifyManualInput()
  self:Init()
  self.manualUntil = self.time + E.INPUT_GRACE_DEFAULT
  self.inputCount = (self.inputCount or 0) + 1
  TC:Trace("manual input pulse #" .. tostring(self.inputCount))
end

function E:ReleaseAll()
  self:ClearDialogueImmediate()
  self.lastSentFovDelta = nil
  self.smoothed = {}
  self.targets = {}
  self.owns = {}
  if TC.Backend and TC.Backend.ReleaseAll then TC.Backend:ReleaseAll() end
end

function E:Acquire(prop, owner)
  if self.owns[prop] == nil or self.owns[prop] == owner then
    self.owns[prop] = owner
    return true
  end
  return false
end

function E:IsOwner(prop, owner)
  return self.owns[prop] == owner
end

function E:Release(prop, owner)
  if self.owns[prop] == owner then self.owns[prop] = nil end
end

E._internal = {
  isFinite = function(v) return type(v) == "number" and v == v and (v - v) == 0 end,
}
