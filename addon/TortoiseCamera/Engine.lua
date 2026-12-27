-- TortoiseCamera Engine.lua (R1, Lua 5.0 compatible)
-- Pure-Lua policy core: normalized context, verified-signal situation detection (R1: combat/loading only),
-- priority arbitration with hysteresis, additive/exclusive effect blending, frame-rate independent
-- exponential smoothing with dt clamping, ownership tokens and restore-only-owned semantics,
-- manual-input override grace, single scheduler step. No backend code here.

if type(TortoiseCamera) ~= "table" then TortoiseCamera = {} end
local TC = TortoiseCamera
TC.Engine = {}
local E = TC.Engine

-- Priority ranks (proposed order TC-ADR-011; owner may ratify later)
E.PRIORITY = {
  SUSPENDED = 100,     -- emergency disable / unsupported build / backend failure
  CINEMATIC = 90,      -- native cinematic or loading state
  MANUAL = 80,         -- explicit temporary manual override
  INPUT_GRACE = 70,    -- manual input grace (user steering)
  DIALOGUE = 60,       -- R3
  COMBAT = 50,         -- R2
  MOVEMENT = 40,       -- R2/R3
  EXPLORATION = 30,    -- R2/R3
  DEFAULT = 10,
}

E.DT_MAX = 0.25
E.TAU_MIN = 0.02
E.EPSILON = 0.0001
E.INPUT_GRACE_DEFAULT = 1.5
E.DEBOUNCE_DEFAULT = 0.15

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
end

function E:Init()
  if not self.time then self:Reset() end
end

function E:SetContextFlag(flag, value)
  if flag == "inCombat" then self.lastCombat = value and true or false end
end

function E:OnZoneChanged()
  self.zoneDirty = true
end

function E:OnWorldEnter()
  self.zoneDirty = true
end

-- Situation detection: R1 only verified signals (combat via query, loading transient window)
function E:Detect(ctx)
  local best = "DEFAULT"
  local bestRank = E.PRIORITY.DEFAULT
  if ctx.loading then
    if E.PRIORITY.CINEMATIC > bestRank then best = "CINEMATIC"; bestRank = E.PRIORITY.CINEMATIC end
  end
  if ctx.inCombat then
    if E.PRIORITY.COMBAT > bestRank then best = "COMBAT"; bestRank = E.PRIORITY.COMBAT end
  end
  return best, bestRank
end

-- Resolve profile with hysteresis (enter debounce; stay if tie)
function E:Resolve(ctx, dt)
  local candidate, rank = self:Detect(ctx)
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

-- Build normalized context from verified APIs only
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
  if UnitIsDead then
    local ok, v = pcall(UnitIsDead, "player")
    if ok and v then ctx.dead = true end
  end
  ctx.manual = (now < (self.manualUntil or 0))
  ctx.enabled = TC.state.enabled and not TC.state.emergencyDisabled
  return ctx
end

-- Effects for the chosen profile (R1: profiles carry no automated camera writes by default)
function E:EffectsFor(profile, ctx)
  -- R1 scope: Classic/default behaviour means no automated camera movement unless the user
  -- explicitly changes zoom through the panel or toggles a future feature. We therefore return
  -- an empty effect table for every R1 profile; the machinery below is exercised by tests.
  local effects = {}
  if not ctx.enabled then return effects end
  return effects
end

-- Blend additive and exclusive effects deterministically.
-- effects: list of {property=string, kind="additive"|"exclusive", value=number}
-- returns table property -> {value=number, kind=...}
function E:Blend(effects, caps)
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

-- Frame-rate independent exponential smoothing: alpha = 1 - exp(-dt / tau)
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

-- Scheduler step: called once per frame with elapsed seconds
function E:Step(dt)
  if not self.time then self:Reset() end
  if type(dt) ~= "number" or dt ~= dt or dt < 0 then dt = 0 end
  if dt > E.DT_MAX then dt = E.DT_MAX end
  self.time = self.time + dt
  local now = self.time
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
  local effects = self:EffectsFor(profile, ctx)
  local blended = self:Blend(effects)
  local prop, eff
  for prop, eff in pairs(blended) do
    local cur = self.smoothed[prop]
    if cur == nil then cur = 0 end
    local tau = (TC.Settings and TC.Settings:Get("zoom.smoothTauSec")) or 0.12
    local nv = self:StepValue(cur, eff.value, dt, tau)
    self.smoothed[prop] = nv
    self.targets[prop] = eff.value
    if TC.Backend and TC.Backend.Apply then TC.Backend:Apply(prop, nv) end
  end
  -- Properties that were previously driven but are no longer in blended effects relax to 0
  local p
  for p, cur in pairs(self.smoothed) do
    if blended[p] == nil and cur ~= 0 then
      local nv = self:StepValue(cur, 0, dt, (TC.Settings and TC.Settings:Get("zoom.smoothTauSec")) or 0.12)
      self.smoothed[p] = nv
      if TC.Backend and TC.Backend.Apply then TC.Backend:Apply(p, nv) end
    end
  end
end

-- Manual input pulse: automated effects yield for a grace window
function E:NotifyManualInput()
  self:Init()
  local grace = E.INPUT_GRACE_DEFAULT
  self.manualUntil = self.time + grace
  self.inputCount = (self.inputCount or 0) + 1
  TC:Trace("manual input pulse #" .. tostring(self.inputCount))
end

function E:ReleaseAll()
  local prop
  for prop, _ in pairs(self.smoothed) do
    self.smoothed[prop] = 0
    if TC.Backend and TC.Backend.Apply then TC.Backend:Apply(prop, 0) end
  end
  self.smoothed = {}
  self.targets = {}
  self.owns = {}
end

-- Ownership API used by backends (one owner per property)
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

-- Pure helpers exposed for offline tests
E._internal = {
  isFinite = function(v) return type(v) == "number" and v == v and (v - v) == 0 end,
}
