-- TortoiseCamera Backend.lua (R1, Lua 5.0 compatible)
-- Capability discovery (stock always; UnitXP/SuperWoW presence reported, NOT used for camera writes in R1),
-- stock backend zoom/yaw via verified vanilla Lua APIs only, ownership tokens, restore-only-owned semantics.
-- pcall(GetCVar, ...) everywhere because 1.18.1 GetCVar raises on unknown CVars.

if type(TortoiseCamera) ~= "table" then TortoiseCamera = {} end
local TC = TortoiseCamera
TC.Backend = {}
local B = TC.Backend

B.caps = {
  stockZoom = false,
  stockYaw = false,
  unitxp = false,
  unitxpVersion = nil,
  superwow = false,
  nampower = false,
  vanillahelpers = false,
  comfyatmosphere = false,
  backendSelected = "stock",
}

-- Owned state for restore-only-owned semantics
B.owned = {
  zoomDelta = 0,     -- cumulative steps we applied via CameraZoomIn/Out (positive = zoomed in)
  yawActive = false,
}

function B:ProbeCVar(name)
  if GetCVar == nil then return nil end
  local ok, value = pcall(GetCVar, name)
  if ok then return value end
  return nil
end

function B:Discover()
  -- Stock camera Lua evidence (see docs/audits/lua-api.md):
  -- CameraZoomIn/Out and MoveViewLeft/RightStart/Stop verified in Interface-11200 addons.
  B.caps.stockZoom = (type(CameraZoomIn) == "function" and type(CameraZoomOut) == "function")
  B.caps.stockYaw = (type(MoveViewLeftStart) == "function" and type(MoveViewLeftStop) == "function"
                     and type(MoveViewRightStart) == "function" and type(MoveViewRightStop) == "function")
  -- Read-only probes for other client mods (never used for camera writes in R1)
  B.caps.unitxp = false
  B.caps.unitxpVersion = nil
  if type(UnitXP) == "function" then
    local ok, res = pcall(UnitXP, "version", "version")
    if ok then
      B.caps.unitxp = true
      if type(res) == "string" or type(res) == "number" then B.caps.unitxpVersion = tostring(res) end
    else
      local ok2, res2 = pcall(UnitXP, "nop", "nop")
      if ok2 then B.caps.unitxp = true end
    end
  end
  B.caps.superwow = (B:ProbeCVar("superwow") ~= nil) or (type(GetCVar) == "function" and B:ProbeCVar("SUPERWOW_VERSION") ~= nil)
  B.caps.comfyatmosphere = (B:ProbeCVar("comfyAtmosphere") ~= nil)
  B.caps.nampower = (type(GetNampowerVersion) == "function")
  B.caps.vanillahelpers = (type(VANILLAHELPERS_VERSION) ~= "nil" or type(VANILLA_HELPERS_VERSION) ~= "nil")
  B.caps.backendSelected = "stock"
  TC:Trace("backend discover: stockZoom=" .. tostring(B.caps.stockZoom) .. " unitxp=" .. tostring(B.caps.unitxp))
end

function B:Capability(prop)
  if prop == "zoom" then
    return B.caps.stockZoom, (B.caps.stockZoom and "" or "CameraZoomIn/Out not available on this client")
  end
  if prop == "yaw" then
    return B.caps.stockYaw, (B.caps.stockYaw and "" or "MoveViewStart functions not available on this client")
  end
  return false, "not supported by the stock backend in R1"
end

function B:Describe()
  local out = {}
  table.insert(out, "backends: stock(zoom=" .. tostring(B.caps.stockZoom) .. ", yaw=" .. tostring(B.caps.stockYaw) .. ")")
  if B.caps.unitxp then
    table.insert(out, "detected UnitXP SP3" .. (B.caps.unitxpVersion and (" v" .. B.caps.unitxpVersion) or "") .. " (presence only; not used in R1)")
  else
    table.insert(out, "UnitXP SP3: not detected")
  end
  table.insert(out, "SuperWoW: " .. (B.caps.superwow and "detected" or "not detected") .. " (never required)")
  table.insert(out, "Nampower: " .. (B.caps.nampower and "detected" or "not detected") .. " | VanillaHelpers: " .. (B.caps.vanillahelpers and "detected" or "not detected") .. " | ComfyAtmosphere: " .. (B.caps.comfyatmosphere and "detected" or "not detected"))
  return out
end

-- Stock backend: apply a property value (only in stock mode; R1 never writes automatically unless
-- a profile effect exists; tests may call directly with an approved backend value).
function B:Apply(prop, value)
  if prop == "zoom" then
    return self:ApplyZoomDelta(value)
  elseif prop == "yaw" then
    return self:ApplyYaw(value)
  end
  return false, "E_UNSUPPORTED"
end

-- Apply an incremental zoom delta (in "steps"), only if capability exists.
-- Ownership: remembers cumulative delta so restore can reverse it.
function B:ApplyZoomDelta(steps)
  if not B.caps.stockZoom then return false, "E_UNSUPPORTED" end
  if type(steps) ~= "number" or steps ~= steps or (steps - steps) ~= 0 then return false, "E_NOT_FINITE" end
  local delta = steps - (B.owned.zoomDelta or 0)
  if delta == 0 then return true, "NO_CHANGE" end
  if delta > 0 then CameraZoomIn(delta) else CameraZoomOut(-delta) end
  B.owned.zoomDelta = steps
  return true, "OK"
end

function B:ApplyYaw(direction) -- direction: -1 left, +1 right, 0 stop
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
