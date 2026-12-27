-- TortoiseCamera UI.lua (v0.3.0-r3, legacy 1.12.1 / Interface 11200 API only)
-- Full 5-tab control panel exposing EVERY TortoiseCamera.dll + Souls Combat feature,
-- plus draggable minimap button with custom emblem icon.

if type(TortoiseCamera) ~= "table" then TortoiseCamera = {} end
local TC = TortoiseCamera
TC.UI = {}
local U = TC.UI

U.frame = nil
U.minimapBtn = nil
U.built = false
U.activeTab = 1
U.tabs = {}
U.tabButtons = {}
U.controls = {}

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
  MakeLabel(parent, labelText, x, y, 145)
  local s = CreateFrame("Slider", nil, parent)
  s:SetWidth(175)
  s:SetHeight(16)
  s:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 150, y + 6)
  s:SetOrientation("HORIZONTAL")
  s:SetMinMaxValues(minV, maxV)
  s:SetValueStep(stepV)
  local valLabel = MakeLabel(parent, "", x + 335, y, 80)
  s._valLabel = valLabel
  s:SetScript("OnValueChanged", function()
    local v = this:GetValue()
    if not v then return end
    if onChange then onChange(v) end
  end)
  return s
end

local function NewTabPage(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, -88)
  p:SetWidth(476)
  p:SetHeight(350)
  p:Hide()
  return p
end

function U:SelectTab(idx)
  U.activeTab = idx
  local i
  for i = 1, table.getn(U.tabs) do
    if i == idx then U.tabs[i]:Show() else U.tabs[i]:Hide() end
    local tb = U.tabButtons[i]
    if tb and tb.label then
      if i == idx then tb.label:SetText("|cff33ff99[" .. tb._title .. "]|r")
      else tb.label:SetText(tb._title) end
    end
  end
  U:Refresh()
end

function U:EnsureFrame()
  if U.built and U.frame then return end
  local f = CreateFrame("Frame", "TortoiseCameraPanel", UIParent)
  f:SetWidth(500)
  f:SetHeight(460)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() f:StartMoving() end)
  f:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    if f.SetBackdropColor then f:SetBackdropColor(0.05, 0.08, 0.06, 0.95) end
    if f.SetBackdropBorderColor then f:SetBackdropBorderColor(0.3, 0.65, 0.45, 1) end
  end
  f:SetFrameStrata("DIALOG")
  f:SetScript("OnShow", function() U:Refresh() end)
  if UISpecialFrames then
    local ok = pcall(table.insert, UISpecialFrames, "TortoiseCameraPanel")
    if not ok and tinsert then pcall(tinsert, UISpecialFrames, "TortoiseCameraPanel") end
  end

  MakeLabel(f, "TortoiseCamera " .. TC.VERSION .. "  (DLL + Souls Combat)", 14, -10, 410)
  NewButton(f, "Close", 430, -6, 56, 20, function() f:Hide() end)
  U.header = MakeLabel(f, "", 14, -30, 470)

  -- Tab bar (5 tabs)
  local tabNames = { "Presets", "FOV & Zoom", "ActionCam", "Souls Combat", "Diagnostics" }
  local i
  for i = 1, table.getn(tabNames) do
    local idx = i
    local tb = NewButton(f, tabNames[i], 14 + (i - 1) * 94, -56, 90, 22, function() U:SelectTab(idx) end)
    tb._title = tabNames[i]
    U.tabButtons[i] = tb
  end

  local C = U.controls

  -- =======================================================================
  -- TAB 1: Presets & Master Controls
  -- =======================================================================
  local t1 = NewTabPage(f)
  U.tabs[1] = t1
  C.status = MakeLabel(t1, "", 6, -4, 460)
  C.enabledBtn = NewButton(t1, "Enable / Disable", 6, -86, 145, 24, function()
    TC:SetEnabled(not TC.state.enabled); U:Refresh()
  end)
  NewButton(t1, "Swap Shoulder", 160, -86, 145, 24, function()
    if TC.Backend then TC.Backend:SwapShoulder() end; U:Refresh()
  end)
  NewButton(t1, "Emergency Disable", 314, -86, 150, 24, function()
    TC:EmergencyDisable(); U:Refresh()
  end)

  MakeLabel(t1, "One-click Presets:", 6, -126, 200)
  NewButton(t1, "Classic (Stock)", 6, -150, 110, 24, function()
    TC.Settings:ApplyPreset("classic"); U:Refresh()
  end)
  NewButton(t1, "ActionCam", 122, -150, 110, 24, function()
    TC.Settings:ApplyPreset("actioncam"); TC:SetEnabled(true); U:Refresh()
  end)
  NewButton(t1, "Souls Combat", 238, -150, 115, 24, function()
    TC.Settings:ApplyPreset("souls"); TC:SetEnabled(true); U:Refresh()
  end)
  NewButton(t1, "Comfort", 359, -150, 105, 24, function()
    TC.Settings:ApplyPreset("comfort"); TC:SetEnabled(true); U:Refresh()
  end)

  NewButton(t1, "Save Settings to INI", 6, -196, 180, 24, function()
    if TC.Backend and TC.Backend:SaveIni() then TC:Print("saved TortoiseCamera.ini")
    else TC:Print("saveini requires TortoiseCamera.dll") end
  end)
  NewButton(t1, "Restore Camera", 196, -196, 130, 24, function()
    TC:RestoreOwned(); TC:Print("camera restored."); U:Refresh()
  end)
  NewButton(t1, "Test Hit Shake", 336, -196, 128, 24, function()
    if TC.Backend then TC.Backend:TriggerShake(0.75) end
  end)

  MakeLabel(t1, "All 5 wow-souls combat features + FOV + exact zoom + ActionCam + dialogue camera are live when TortoiseCamera.dll is loaded.", 6, -244, 460)

  -- =======================================================================
  -- TAB 2: FOV & Zoom
  -- =======================================================================
  local t2 = NewTabPage(f)
  U.tabs[2] = t2
  C.fovOvrBtn = NewButton(t2, "FOV Override: OFF", 6, -8, 175, 22, function()
    local nv = not TC.Settings:Get("native.fovOverride")
    TC.Settings:Set("native.fovOverride", nv, true)
    if TC.Backend then TC.Backend:SetNative("fov_override", nv) end
    U:Refresh()
  end)
  C.fovSlider = NewSlider(t2, "Base FOV (deg)", 6, -46, 45, 130, 1, function(v)
    TC.Settings:Set("native.baseFovDeg", v, true)
    TC.Settings:Set("native.fovOverride", true, true)
    if TC.Backend then TC.Backend:SetNative("base_fov_deg", v); TC.Backend:SetNative("fov_override", true) end
    U:Refresh()
  end)
  C.moveFovSlider = NewSlider(t2, "Move FOV Boost (deg)", 6, -82, 0, 18, 0.5, function(v)
    TC.Settings:Set("native.moveFovDeg", v, true)
    if TC.Backend then TC.Backend:SetNative("move_fov_deg", v) end
    U:Refresh()
  end)
  C.exactZoomSlider = NewSlider(t2, "Exact Zoom Target", 6, -124, 1, 50, 0.5, function(v)
    if TC.Backend then TC.Backend:Apply("exactZoom", v) end
    U:Refresh()
  end)
  NewButton(t2, "Release Exact Zoom", 6, -156, 175, 22, function()
    if TC.Backend then TC.Backend:SetNative("zoom_active", false) end
    TC:Print("exact zoom released.")
  end)
  C.zoomSlider = NewSlider(t2, "Zoom Step", 6, -198, 0.25, 5.0, 0.25, function(v)
    TC.Settings:Set("zoom.step", v, true); U:Refresh()
  end)
  C.tauSlider = NewSlider(t2, "Zoom Smooth (s)", 6, -234, 0.02, 1.0, 0.02, function(v)
    TC.Settings:Set("zoom.smoothTauSec", v, true); U:Refresh()
  end)

  -- =======================================================================
  -- TAB 3: ActionCam & Offsets
  -- =======================================================================
  local t3 = NewTabPage(f)
  U.tabs[3] = t3
  C.sxSlider = NewSlider(t3, "Shoulder X (yd)", 6, -14, -3.0, 3.0, 0.05, function(v)
    TC.Settings:Set("native.shoulderX", v, true)
    if TC.Backend then TC.Backend:SetNative("shoulder_x", v) end
    U:Refresh()
  end)
  C.vzSlider = NewSlider(t3, "Vertical Z (yd)", 6, -50, -1.5, 3.0, 0.05, function(v)
    TC.Settings:Set("native.verticalZ", v, true)
    if TC.Backend then TC.Backend:SetNative("vertical_z", v) end
    U:Refresh()
  end)
  C.pitchSlider = NewSlider(t3, "Pitch Bias (rad)", 6, -86, -0.35, 0.35, 0.01, function(v)
    TC.Settings:Set("native.pitchBiasRad", v, true)
    if TC.Backend then TC.Backend:SetNative("pitch_bias_rad", v) end
    U:Refresh()
  end)
  C.bobAmpSlider = NewSlider(t3, "Head-Bob Amp (yd)", 6, -122, 0.0, 0.25, 0.01, function(v)
    TC.Settings:Set("native.bobAmplitude", v, true)
    if TC.Backend then TC.Backend:SetNative("bob_amplitude", v) end
    U:Refresh()
  end)
  C.bobBtn = NewButton(t3, "Head-Bob: OFF", 6, -164, 150, 22, function()
    local nv = not TC.Settings:Get("native.bobEnabled")
    TC.Settings:Set("native.bobEnabled", nv, true)
    if TC.Backend then TC.Backend:SetNative("bob_enabled", nv) end
    U:Refresh()
  end)
  C.dlgBtn = NewButton(t3, "Dialogue Cam: ON", 162, -164, 150, 22, function()
    TC.Settings:Set("native.dialogueEnabled", not TC.Settings:Get("native.dialogueEnabled"), true)
    U:Refresh()
  end)
  C.reducedBtn = NewButton(t3, "Reduced Motion: OFF", 318, -164, 148, 22, function()
    local nv = not TC.Settings:Get("motion.reducedMotion")
    TC.Settings:Set("motion.reducedMotion", nv, true)
    if TC.Backend then TC.Backend:SetNative("reduced_motion", nv) end
    U:Refresh()
  end)
  C.unitxpBtn = NewButton(t3, "Respect UnitXP Offsets: ON", 6, -198, 225, 22, function()
    local nv = not TC.Settings:Get("native.respectUnitXP")
    TC.Settings:Set("native.respectUnitXP", nv, true)
    if TC.Backend then TC.Backend:SetNative("respect_unitxp_offsets", nv) end
    U:Refresh()
  end)
  MakeLabel(t3, "Tip: Disable 'Respect UnitXP Offsets' if you want TortoiseCamera.dll (instead of UnitXP_SP3.dll) to drive Shoulder X, Vertical Z, and Pitch.", 6, -236, 460)

  -- =======================================================================
  -- TAB 4: Souls Combat (ALL 5 jackke88/wow-souls features)
  -- =======================================================================
  local t4 = NewTabPage(f)
  U.tabs[4] = t4
  C.shakeBtn = NewButton(t4, "1. Hit-Shake: ON", 6, -8, 155, 22, function()
    local nv = not TC.Settings:Get("souls.shakeEnabled")
    TC.Settings:Set("souls.shakeEnabled", nv, true)
    if TC.Backend then TC.Backend:SetNative("shake_enabled", nv) end
    U:Refresh()
  end)
  NewButton(t4, "Test Hit Shake", 170, -8, 120, 22, function()
    if TC.Backend then TC.Backend:TriggerShake(0.8) end
  end)
  C.shakeScaleSlider = NewSlider(t4, "Shake Scale", 6, -40, 0.0, 1.0, 0.05, function(v)
    TC.Settings:Set("souls.shakeScale", v, true)
    if TC.Backend then TC.Backend:SetNative("shake_scale", v) end
    U:Refresh()
  end)
  C.shakeDecaySlider = NewSlider(t4, "Shake Decay (/s)", 6, -70, 0.5, 6.0, 0.25, function(v)
    TC.Settings:Set("souls.shakeDecay", v, true)
    if TC.Backend then TC.Backend:SetNative("shake_decay", v) end
    U:Refresh()
  end)

  C.splitBtn = NewButton(t4, "2. Split XZ/Y Damp: ON", 6, -104, 185, 22, function()
    local nv = not TC.Settings:Get("souls.splitDamping")
    TC.Settings:Set("souls.splitDamping", nv, true)
    if TC.Backend then TC.Backend:SetNative("split_damping_enabled", nv) end
    U:Refresh()
  end)
  C.xzRateSlider = NewSlider(t4, "Follow XZ Rate", 6, -136, 5.0, 50.0, 1.0, function(v)
    TC.Settings:Set("souls.followRateXZ", v, true)
    if TC.Backend then TC.Backend:SetNative("follow_rate_xz", v) end
    U:Refresh()
  end)
  C.zRateSlider = NewSlider(t4, "Follow Z Rate", 6, -166, 2.0, 30.0, 1.0, function(v)
    TC.Settings:Set("souls.followRateZ", v, true)
    if TC.Backend then TC.Backend:SetNative("follow_rate_z", v) end
    U:Refresh()
  end)

  C.bossRigBtn = NewButton(t4, "3. Boss Rig Ladder: ON", 6, -200, 185, 22, function()
    local nv = not TC.Settings:Get("souls.bossRigEnabled")
    TC.Settings:Set("souls.bossRigEnabled", nv, true)
    if TC.Backend then TC.Backend:SetNative("boss_rig_enabled", nv) end
    U:Refresh()
  end)
  C.lockCapBtn = NewButton(t4, "4. Lock-On Rate Cap: ON", 198, -200, 190, 22, function()
    local nv = not TC.Settings:Get("souls.lockCapEnabled")
    TC.Settings:Set("souls.lockCapEnabled", nv, true)
    if TC.Backend then TC.Backend:SetNative("lock_cap_enabled", nv) end
    U:Refresh()
  end)
  C.sightBtn = NewButton(t4, "5. Sightline Pitch: ON", 6, -230, 185, 22, function()
    local nv = not TC.Settings:Get("souls.sightlineEnabled")
    TC.Settings:Set("souls.sightlineEnabled", nv, true)
    if TC.Backend then TC.Backend:SetNative("sightline_enabled", nv) end
    U:Refresh()
  end)
  C.sightSlider = NewSlider(t4, "Sightline Floor (deg)", 6, -264, -70, -15, 1, function(v)
    TC.Settings:Set("souls.sightlineFloorDeg", v, true)
    if TC.Backend then TC.Backend:SetNative("sightline_floor_deg", v) end
    U:Refresh()
  end)

  -- =======================================================================
  -- TAB 5: Diagnostics
  -- =======================================================================
  local t5 = NewTabPage(f)
  U.tabs[5] = t5
  C.diagText = MakeLabel(t5, "", 6, -6, 460)
  C.traceBtn = NewButton(t5, "Trace: OFF", 6, -150, 140, 22, function()
    TC.state.trace = not TC.state.trace; U:Refresh()
  end)
  NewButton(t5, "Print Diagnostics", 156, -150, 150, 22, function() TC:PrintDiag() end)
  NewButton(t5, "Reset All (Classic)", 316, -150, 148, 22, function()
    TC:ResetAll(); U:Refresh()
  end)
  MakeLabel(t5, "Slash commands: /tc fov <45-130|off>  /tc zoom <1-50|off>  /tc swap  /tc shake [0.1-1]  /tc preset classic|actioncam|souls|comfort  /tc saveini", 6, -196, 460)

  -- Seed initial slider values safely
  C.fovSlider:SetValue(TC.Settings:Get("native.baseFovDeg"))
  C.moveFovSlider:SetValue(TC.Settings:Get("native.moveFovDeg"))
  C.exactZoomSlider:SetValue(12)
  C.zoomSlider:SetValue(TC.Settings:Get("zoom.step"))
  C.tauSlider:SetValue(TC.Settings:Get("zoom.smoothTauSec"))
  C.sxSlider:SetValue(TC.Settings:Get("native.shoulderX"))
  C.vzSlider:SetValue(TC.Settings:Get("native.verticalZ"))
  C.pitchSlider:SetValue(TC.Settings:Get("native.pitchBiasRad"))
  C.bobAmpSlider:SetValue(TC.Settings:Get("native.bobAmplitude"))
  C.shakeScaleSlider:SetValue(TC.Settings:Get("souls.shakeScale"))
  C.shakeDecaySlider:SetValue(TC.Settings:Get("souls.shakeDecay"))
  C.xzRateSlider:SetValue(TC.Settings:Get("souls.followRateXZ"))
  C.zRateSlider:SetValue(TC.Settings:Get("souls.followRateZ"))
  C.sightSlider:SetValue(TC.Settings:Get("souls.sightlineFloorDeg"))

  U.frame = f
  U.built = true
  U:SelectTab(1)
end

function U:Refresh()
  if not U.frame or not U.controls.status then return end
  local C = U.controls
  local S = TC.Settings
  local enabled = TC.state.enabled and not TC.state.emergencyDisabled
  local dllTag = (TC.Backend and TC.Backend.caps.nativeDll) and ("DLL v" .. tostring(TC.Backend.caps.nativeVersion)) or "Stock Lua"
  U.header:SetText("Enabled: " .. (enabled and "|cff33ff99ON|r" or "OFF") .. "   Preset: " .. tostring(S:Get("preset")) .. "   Backend: " .. dllTag)
  local statusTxt = table.concat(TC:StatusLines(), "\n")
  C.status:SetText(statusTxt)
  C.diagText:SetText(statusTxt)

  C.enabledBtn.label:SetText(enabled and "Disable" or "Enable")
  C.fovOvrBtn.label:SetText("FOV Override: " .. (S:Get("native.fovOverride") and "ON" or "OFF"))
  C.bobBtn.label:SetText("Head-Bob: " .. (S:Get("native.bobEnabled") and "ON" or "OFF"))
  C.dlgBtn.label:SetText("Dialogue Cam: " .. (S:Get("native.dialogueEnabled") and "ON" or "OFF"))
  C.reducedBtn.label:SetText("Reduced Motion: " .. (S:Get("motion.reducedMotion") and "ON" or "OFF"))
  C.unitxpBtn.label:SetText("Respect UnitXP Offsets: " .. (S:Get("native.respectUnitXP") and "ON" or "OFF"))
  C.shakeBtn.label:SetText("1. Hit-Shake: " .. (S:Get("souls.shakeEnabled") and "ON" or "OFF"))
  C.splitBtn.label:SetText("2. Split XZ/Y Damp: " .. (S:Get("souls.splitDamping") and "ON" or "OFF"))
  C.bossRigBtn.label:SetText("3. Boss Rig Ladder: " .. (S:Get("souls.bossRigEnabled") and "ON" or "OFF"))
  C.lockCapBtn.label:SetText("4. Lock-On Rate Cap: " .. (S:Get("souls.lockCapEnabled") and "ON" or "OFF"))
  C.sightBtn.label:SetText("5. Sightline Pitch: " .. (S:Get("souls.sightlineEnabled") and "ON" or "OFF"))
  C.traceBtn.label:SetText(TC.state.trace and "Trace: ON" or "Trace: OFF")

  C.fovSlider._valLabel:SetText(string.format("%.0f deg", S:Get("native.baseFovDeg")))
  C.moveFovSlider._valLabel:SetText(string.format("+%.1f deg", S:Get("native.moveFovDeg")))
  C.exactZoomSlider._valLabel:SetText(string.format("%.1f yd", C.exactZoomSlider:GetValue() or 12))
  C.zoomSlider._valLabel:SetText(string.format("%.2f", S:Get("zoom.step")))
  C.tauSlider._valLabel:SetText(string.format("%.2fs", S:Get("zoom.smoothTauSec")))
  C.sxSlider._valLabel:SetText(string.format("%.2f", S:Get("native.shoulderX")))
  C.vzSlider._valLabel:SetText(string.format("%.2f", S:Get("native.verticalZ")))
  C.pitchSlider._valLabel:SetText(string.format("%.2f", S:Get("native.pitchBiasRad")))
  C.bobAmpSlider._valLabel:SetText(string.format("%.2f", S:Get("native.bobAmplitude")))
  C.shakeScaleSlider._valLabel:SetText(string.format("%.2f", S:Get("souls.shakeScale")))
  C.shakeDecaySlider._valLabel:SetText(string.format("%.2f", S:Get("souls.shakeDecay")))
  C.xzRateSlider._valLabel:SetText(string.format("%.0f", S:Get("souls.followRateXZ")))
  C.zRateSlider._valLabel:SetText(string.format("%.0f", S:Get("souls.followRateZ")))
  C.sightSlider._valLabel:SetText(string.format("%.0f deg", S:Get("souls.sightlineFloorDeg")))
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
      if IsShiftKeyDown and IsShiftKeyDown() then TC:EmergencyDisable()
      else TC:SetEnabled(not TC.state.enabled) end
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
      GameTooltip:AddLine("Left-click: Open / close 5-tab panel", 0.8, 0.8, 0.8)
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
  if TC.Settings and TC.Settings:Get("ui.showMinimap") == false then btn:Hide() else btn:Show() end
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
