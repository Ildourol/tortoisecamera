-- TortoiseCamera UI.lua (v0.2.0-r2, legacy 1.12.1 / Interface 11200 API only)
-- Movable panel + draggable minimap button with custom TortoiseCamera emblem icon.

if type(TortoiseCamera) ~= "table" then TortoiseCamera = {} end
local TC = TortoiseCamera
TC.UI = {}
local U = TC.UI

U.frame = nil
U.minimapBtn = nil
U.built = false
U.values = {}

local function MakeLabel(parent, text, x, y, width)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFontObject("GameFontNormal")
  fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  fs:SetText(text)
  fs:SetWidth(width or 420)
  fs:SetJustifyH("LEFT")
  return fs
end

local function NewButton(parent, text, x, y, width, height, onClick)
  local btn = CreateFrame("Button", nil, parent)
  btn:SetWidth(width or 120)
  btn:SetHeight(height or 20)
  btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  local label = btn:CreateFontString(nil, "OVERLAY")
  label:SetFontObject("GameFontNormalSmall")
  label:SetPoint("CENTER", btn, "CENTER", 0, 0)
  label:SetText(text)
  btn.label = label
  btn:SetScript("OnClick", function()
    if onClick then onClick() end
  end)
  return btn
end

local function NewSlider(parent, labelText, x, y, minV, maxV, stepV, onChange)
  MakeLabel(parent, labelText, x, y, 130)
  local s = CreateFrame("Slider", nil, parent)
  s:SetWidth(160)
  s:SetHeight(16)
  s:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 135, y + 6)
  s:SetOrientation("HORIZONTAL")
  s:SetMinMaxValues(minV, maxV)
  s:SetValueStep(stepV)
  local valLabel = MakeLabel(parent, "", x + 305, y, 80)
  s._valLabel = valLabel
  s:SetScript("OnValueChanged", function()
    local v = this:GetValue()
    if not v then return end
    if onChange then onChange(v) end
  end)
  return s
end

function U:EnsureFrame()
  if U.built and U.frame then return end
  local f = CreateFrame("Frame", "TortoiseCameraPanel", UIParent)
  f:SetWidth(470)
  f:SetHeight(480)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() f:StartMoving() end)
  f:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    if f.SetBackdropColor then f:SetBackdropColor(0.05, 0.08, 0.06, 0.94) end
    if f.SetBackdropBorderColor then f:SetBackdropBorderColor(0.3, 0.65, 0.45, 1) end
  end
  f:SetFrameStrata("DIALOG")
  f:SetScript("OnShow", function() U:Refresh() end)
  if UISpecialFrames then
    local ok = pcall(table.insert, UISpecialFrames, "TortoiseCameraPanel")
    if not ok and tinsert then pcall(tinsert, UISpecialFrames, "TortoiseCameraPanel") end
  end

  MakeLabel(f, "TortoiseCamera " .. TC.VERSION, 14, -10, 340)
  NewButton(f, "Close", 400, -6, 56, 20, function() f:Hide() end)

  local y = -34
  U.header = MakeLabel(f, "", 14, y, 440)
  y = y - 22
  U.status = MakeLabel(f, "", 14, y, 440)
  y = y - 58

  U.enabledBtn = NewButton(f, "Enable / Disable", 14, y, 130, 22, function()
    TC:SetEnabled(not TC.state.enabled)
    U:Refresh()
  end)
  U.swapBtn = NewButton(f, "Swap Shoulder", 154, y, 120, 22, function()
    if TC.Backend then TC.Backend:SwapShoulder() end
    U:Refresh()
  end)
  U.panicBtn = NewButton(f, "Emergency Disable", 284, y, 170, 22, function()
    TC:EmergencyDisable()
    U:Refresh()
  end)
  y = y - 28

  -- Presets row
  NewButton(f, "Classic", 14, y, 110, 22, function()
    TC.Settings:ApplyPreset("classic"); U:Refresh()
  end)
  NewButton(f, "ActionCam", 132, y, 110, 22, function()
    TC.Settings:ApplyPreset("actioncam"); TC:SetEnabled(true); U:Refresh()
  end)
  NewButton(f, "Comfort", 250, y, 110, 22, function()
    TC.Settings:ApplyPreset("comfort"); TC:SetEnabled(true); U:Refresh()
  end)
  NewButton(f, "Save INI", 368, y, 86, 22, function()
    if TC.Backend and TC.Backend:SaveIni() then TC:Print("saved TortoiseCamera.ini")
    else TC:Print("saveini requires TortoiseCamera.dll") end
  end)
  y = y - 34

  -- Sliders
  U.fovSlider = NewSlider(f, "Base FOV (deg)", 14, y, 60, 125, 1, function(v)
    TC.Settings:Set("native.baseFovDeg", v, true)
    TC.Settings:Set("native.fovOverride", true, true)
    if TC.Backend then TC.Backend:SetNative("base_fov_deg", v); TC.Backend:SetNative("fov_override", true) end
    U:Refresh()
  end)
  U.fovSlider:SetValue(TC.Settings:Get("native.baseFovDeg"))
  y = y - 28

  U.sxSlider = NewSlider(f, "Shoulder X (yd)", 14, y, -2.5, 2.5, 0.05, function(v)
    TC.Settings:Set("native.shoulderX", v, true)
    if TC.Backend then TC.Backend:SetNative("shoulder_x", v) end
    U:Refresh()
  end)
  U.sxSlider:SetValue(TC.Settings:Get("native.shoulderX"))
  y = y - 28

  U.vzSlider = NewSlider(f, "Vertical Z (yd)", 14, y, -1.0, 2.0, 0.05, function(v)
    TC.Settings:Set("native.verticalZ", v, true)
    if TC.Backend then TC.Backend:SetNative("vertical_z", v) end
    U:Refresh()
  end)
  U.vzSlider:SetValue(TC.Settings:Get("native.verticalZ"))
  y = y - 28

  U.zoomSlider = NewSlider(f, "Zoom step", 14, y, 0.25, 5.0, 0.25, function(v)
    TC.Settings:Set("zoom.step", v, true)
    U:Refresh()
  end)
  U.zoomSlider:SetValue(TC.Settings:Get("zoom.step"))
  y = y - 28

  U.tauSlider = NewSlider(f, "Zoom smooth (s)", 14, y, 0.02, 1.0, 0.02, function(v)
    TC.Settings:Set("zoom.smoothTauSec", v, true)
    U:Refresh()
  end)
  U.tauSlider:SetValue(TC.Settings:Get("zoom.smoothTauSec"))
  y = y - 30

  -- Toggles row 1
  U.bobBtn = NewButton(f, "Head-Bob: OFF", 14, y, 145, 22, function()
    local nv = not TC.Settings:Get("native.bobEnabled")
    TC.Settings:Set("native.bobEnabled", nv, true)
    if TC.Backend then TC.Backend:SetNative("bob_enabled", nv) end
    U:Refresh()
  end)
  U.dlgBtn = NewButton(f, "Dialogue Cam: ON", 165, y, 145, 22, function()
    local nv = not TC.Settings:Get("native.dialogueEnabled")
    TC.Settings:Set("native.dialogueEnabled", nv, true)
    U:Refresh()
  end)
  U.reducedBtn = NewButton(f, "Reduced Motion: OFF", 316, y, 140, 22, function()
    local nv = not TC.Settings:Get("motion.reducedMotion")
    TC.Settings:Set("motion.reducedMotion", nv, true)
    if TC.Backend then TC.Backend:SetNative("reduced_motion", nv) end
    U:Refresh()
  end)
  y = y - 28

  -- Toggles row 2
  U.restoreBtn = NewButton(f, "Restore Camera", 14, y, 145, 22, function()
    TC:RestoreOwned()
    TC:Print("owned camera changes restored.")
    U:Refresh()
  end)
  U.traceBtn = NewButton(f, "Trace: OFF", 165, y, 145, 22, function()
    TC.state.trace = not TC.state.trace
    U:Refresh()
  end)
  U.diagBtn = NewButton(f, "Print Diagnostics", 316, y, 140, 22, function()
    TC:PrintDiag()
  end)
  y = y - 34

  U.unsupported = MakeLabel(f, "", 14, y, 440)

  U.frame = f
  U.built = true
end

function U:Refresh()
  if not U.frame or not U.unsupported or not U.zoomSlider or not U.tauSlider then return end
  local enabled = TC.state.enabled and not TC.state.emergencyDisabled
  local preset = tostring(TC.Settings:Get("preset"))
  local dllTag = (TC.Backend and TC.Backend.caps.nativeDll) and ("DLL v" .. tostring(TC.Backend.caps.nativeVersion)) or "Stock Lua"
  U.header:SetText("Enabled: " .. (enabled and "|cff33ff99ON|r" or "OFF") .. "   Preset: " .. preset .. "   Backend: " .. dllTag)
  U.status:SetText(table.concat(TC:StatusLines(), "\n"))
  U.enabledBtn.label:SetText(enabled and "Disable" or "Enable")
  U.bobBtn.label:SetText("Head-Bob: " .. (TC.Settings:Get("native.bobEnabled") and "ON" or "OFF"))
  U.dlgBtn.label:SetText("Dialogue Cam: " .. (TC.Settings:Get("native.dialogueEnabled") and "ON" or "OFF"))
  U.reducedBtn.label:SetText("Reduced Motion: " .. (TC.Settings:Get("motion.reducedMotion") and "ON" or "OFF"))
  U.traceBtn.label:SetText(TC.state.trace and "Trace: ON" or "Trace: OFF")
  U.fovSlider._valLabel:SetText(string.format("%.0f°", TC.Settings:Get("native.baseFovDeg")))
  U.sxSlider._valLabel:SetText(string.format("%.2f", TC.Settings:Get("native.shoulderX")))
  U.vzSlider._valLabel:SetText(string.format("%.2f", TC.Settings:Get("native.verticalZ")))
  U.zoomSlider._valLabel:SetText(string.format("%.2f", TC.Settings:Get("zoom.step")))
  U.tauSlider._valLabel:SetText(string.format("%.2fs", TC.Settings:Get("zoom.smoothTauSec")))
  U.unsupported:SetText("Tip: /tc fov <60-125>, /tc zoom <1-50|off>, /tc swap, /tc preset actioncam|comfort|classic, /tc saveini.")
end

function U:UpdateMinimapPosition()
  if not U.minimapBtn or not Minimap then return end
  local angle = (TC.Settings and TC.Settings:Get("ui.minimapAngle")) or 225
  local rad = math.rad(angle)
  local x = math.cos(rad) * 80
  local y = math.sin(rad) * 80
  if U.minimapBtn.ClearAllPoints then U.minimapBtn:ClearAllPoints() end
  U.minimapBtn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function U:EnsureMinimapButton()
  if U.minimapBtn or not Minimap then return end
  local btn = CreateFrame("Button", "TortoiseCameraMinimapButton", Minimap)
  btn:SetWidth(32)
  btn:SetHeight(32)
  if btn.SetFrameStrata then btn:SetFrameStrata("MEDIUM") end
  if btn.SetFrameLevel then btn:SetFrameLevel(8) end
  if btn.RegisterForClicks then btn:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  if btn.RegisterForDrag then btn:RegisterForDrag("LeftButton") end

  if btn.CreateTexture then
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    if bg then
      bg:SetTexture("Interface\\AddOns\\TortoiseCamera\\Media\\Icon")
      bg:SetWidth(20)
      bg:SetHeight(20)
      bg:SetPoint("CENTER", btn, "CENTER", 0, 1)
    end
    local border = btn:CreateTexture(nil, "OVERLAY")
    if border then
      border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
      border:SetWidth(52)
      border:SetHeight(52)
      border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    end
  end
  if btn.SetHighlightTexture then
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  end

  local dragging = false
  btn:SetScript("OnDragStart", function() dragging = true end)
  btn:SetScript("OnDragStop", function() dragging = false end)
  btn:SetScript("OnUpdate", function()
    if not dragging then return end
    if not GetCursorPosition or not Minimap or not Minimap.GetCenter then return end
    local cx, cy = GetCursorPosition()
    local mx, my = Minimap:GetCenter()
    if not cx or not cy or not mx or not my then return end
    local scale = (Minimap.GetEffectiveScale and Minimap:GetEffectiveScale()) or 1
    if scale == 0 then scale = 1 end
    local angle = math.deg(math.atan2((cy / scale) - my, (cx / scale) - mx))
    if angle < 0 then angle = angle + 360 end
    if TC.Settings then TC.Settings:Set("ui.minimapAngle", angle, true) end
    U:UpdateMinimapPosition()
  end)

  btn:SetScript("OnClick", function()
    if arg1 == "RightButton" then
      if IsShiftKeyDown and IsShiftKeyDown() then
        TC:EmergencyDisable()
      else
        TC:SetEnabled(not TC.state.enabled)
      end
      U:Refresh()
    else
      U:Toggle()
    end
  end)

  btn:SetScript("OnEnter", function()
    if GameTooltip and GameTooltip.SetOwner then
      GameTooltip:SetOwner(this, "ANCHOR_LEFT")
      GameTooltip:SetText("TortoiseCamera " .. TC.VERSION)
      local enabled = TC.state.enabled and not TC.state.emergencyDisabled
      GameTooltip:AddLine("Status: " .. (enabled and "|cff33ff99ON|r" or "OFF"), 1, 1, 1)
      GameTooltip:AddLine("Left-click: Open / close panel", 0.8, 0.8, 0.8)
      GameTooltip:AddLine("Right-click: Enable / disable", 0.8, 0.8, 0.8)
      GameTooltip:AddLine("Shift+Right-click: Emergency disable", 0.8, 0.8, 0.8)
      GameTooltip:AddLine("Drag: Move button", 0.8, 0.8, 0.8)
      GameTooltip:Show()
    end
  end)
  btn:SetScript("OnLeave", function()
    if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
  end)

  U.minimapBtn = btn
  U:UpdateMinimapPosition()
  if TC.Settings and TC.Settings:Get("ui.showMinimap") == false then
    btn:Hide()
  else
    btn:Show()
  end
end

function U:Build()
  U:EnsureMinimapButton()
  U:EnsureFrame()
  U:Refresh()
end

function U:Show()
  U:EnsureFrame()
  U.frame:Show()
  U:Refresh()
end

function U:Hide()
  if U.frame then U.frame:Hide() end
end

function U:Toggle()
  U:EnsureFrame()
  if not U.frame then return end
  if U.frame:IsShown() then U.frame:Hide() else U.frame:Show(); U:Refresh() end
end
