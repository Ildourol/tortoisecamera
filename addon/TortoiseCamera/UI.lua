-- TortoiseCamera UI.lua (v0.3.1, legacy WoW 1.12.1 / Interface 11200, Lua 5.0)
-- Authentic Blizzard Classic UI layout matching standard 1.12.1 addons:
--   - UI-DialogBox border + header ribbon + UIPanelCloseButton
--   - Real clickable UIPanelButtonTemplate buttons (with backdrop fallback)
--   - Real draggable OptionsSliderTemplate sliders with visible knob, rail, min/max & live value
--   - 5 tabs: Presets | FOV & Zoom | ActionCam | Souls Combat | Diagnostics
--   - Draggable minimap button with custom emblem icon (Media/Icon.tga)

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
U._sliderSeq = 0

local function GetGlobal(name)
  if getglobal then return getglobal(name) end
  return nil
end

local function SetSliderText(slider, labelText, minV, maxV)
  local sName = slider.GetName and slider:GetName()
  if sName then
    local lo = GetGlobal(sName .. "Low")
    local hi = GetGlobal(sName .. "High")
    local tx = GetGlobal(sName .. "Text")
    if lo and lo.SetText then lo:SetText(tostring(minV)) end
    if hi and hi.SetText then hi:SetText(tostring(maxV)) end
    if tx and tx.SetText then tx:SetText(labelText) end
  end
end

local function MakeLabel(parent, text, x, y, width, fontObj)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFontObject(fontObj or "GameFontNormal")
  fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  fs:SetText(text)
  fs:SetWidth(width or 440)
  fs:SetJustifyH("LEFT")
  return fs
end

local function MakeSectionTitle(parent, text, x, y, width)
  local fs = MakeLabel(parent, "|cffffd200" .. text .. "|r", x, y, width or 440, "GameFontNormal")
  return fs
end

local function StyleButtonFallback(btn, text)
  if btn.SetBackdrop then
    btn:SetBackdrop({
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    if btn.SetBackdropColor then btn:SetBackdropColor(0.22, 0.08, 0.08, 0.92) end
    if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(0.75, 0.62, 0.25, 1) end
  end
  local label = btn:CreateFontString(nil, "OVERLAY")
  label:SetFontObject("GameFontNormalSmall")
  label:SetPoint("CENTER", btn, "CENTER", 0, 0)
  label:SetText(text)
  btn.label = label
end

-- Real clickable WoW Classic button (UIPanelButtonTemplate with safe fallback)
local function NewButton(parent, text, x, y, width, height, onClick)
  local btn = nil
  local ok, created = pcall(CreateFrame, "Button", nil, parent, "UIPanelButtonTemplate")
  if ok and created then
    btn = created
    if btn.SetText then btn:SetText(text) end
    -- Expose unified label setter so callers can use btn:SetLabelText / btn.label
    btn._isTemplate = true
  else
    btn = CreateFrame("Button", nil, parent)
    StyleButtonFallback(btn, text)
  end
  btn:SetWidth(width or 120)
  btn:SetHeight(height or 22)
  btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  btn:SetScript("OnClick", function()
    if onClick then onClick() end
  end)
  return btn
end

local function SetBtnText(btn, text)
  if not btn then return end
  if btn._isTemplate and btn.SetText then
    btn:SetText(text)
  elseif btn.label and btn.label.SetText then
    btn.label:SetText(text)
  elseif btn.SetText then
    btn:SetText(text)
  end
end

local function SetToggleText(btn, label, isOn)
  if isOn then
    SetBtnText(btn, "|cff33ff99ON|r  " .. label)
  else
    SetBtnText(btn, "|cff999999OFF|r  " .. label)
  end
end

-- Real draggable WoW Classic slider (OptionsSliderTemplate with unique name & fallback)
local function NewSlider(parent, labelText, x, y, width, minV, maxV, stepV, onChange)
  U._sliderSeq = U._sliderSeq + 1
  local name = "TortoiseCameraSlider" .. tostring(U._sliderSeq)
  local s = nil
  local ok, created = pcall(CreateFrame, "Slider", name, parent, "OptionsSliderTemplate")
  if ok and created then
    s = created
    s._isTemplate = true
  else
    s = CreateFrame("Slider", name, parent)
    if s.SetBackdrop then
      s:SetBackdrop({
        bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        tile = true, tileSize = 8, edgeSize = 8,
        insets = { left = 3, right = 3, top = 6, bottom = 6 },
      })
    end
  end
  s:SetWidth(width or 190)
  s:SetHeight(17)
  s:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  s:SetOrientation("HORIZONTAL")
  s:SetMinMaxValues(minV, maxV)
  s:SetValueStep(stepV)
  SetSliderText(s, labelText, minV, maxV)

  -- Live value label positioned cleanly to the right of the slider rail
  local valLabel = parent:CreateFontString(nil, "OVERLAY")
  valLabel:SetFontObject("GameFontHighlightSmall")
  valLabel:SetPoint("LEFT", s, "RIGHT", 8, 0)
  valLabel:SetWidth(75)
  valLabel:SetJustifyH("LEFT")
  s._valLabel = valLabel

  -- Fallback title label when OptionsSliderTemplate wasn't used
  if not s._isTemplate then
    local tl = MakeLabel(parent, labelText, x, y + 14, width or 190, "GameFontNormalSmall")
    s._titleLabel = tl
  end

  s._baseLabel = labelText
  s._suppress = false
  s:SetScript("OnValueChanged", function()
    if this._suppress then return end
    local v = this:GetValue()
    if not v then return end
    if onChange then onChange(v) end
  end)
  return s
end

local function SetSliderQuiet(slider, value)
  if not slider then return end
  slider._suppress = true
  slider:SetValue(value)
  slider._suppress = false
end

local function NewTabPage(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, -96)
  p:SetWidth(504)
  p:SetHeight(346)
  if p.SetBackdrop then
    p:SetBackdrop({
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 12,
      insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    if p.SetBackdropColor then p:SetBackdropColor(0.03, 0.04, 0.04, 0.72) end
    if p.SetBackdropBorderColor then p:SetBackdropBorderColor(0.45, 0.42, 0.30, 0.9) end
  end
  p:Hide()
  return p
end

function U:ResetPage(idx)
  local S = TC.Settings
  if not S then return end
  if idx == 1 then
    TC:ResetAll()
    U:Refresh()
    return
  elseif idx == 2 then
    local keys = { "native.fovOverride", "native.baseFovDeg", "native.moveFovDeg", "zoom.step", "zoom.smoothTauSec" }
    local i
    for i = 1, table.getn(keys) do S:ResetKey(keys[i]) end
    if TC.Backend then
      TC.Backend:SetNative("zoom_active", false)
      TC.Backend:SyncAllFromSettings()
    end
    TC:Print("reset FOV & Zoom page to defaults.")
  elseif idx == 3 then
    local keys = { "native.shoulderX", "native.verticalZ", "native.pitchBiasRad", "native.bobEnabled", "native.bobAmplitude", "native.dialogueEnabled", "motion.reducedMotion", "native.respectUnitXP" }
    local i
    for i = 1, table.getn(keys) do S:ResetKey(keys[i]) end
    if TC.Backend then TC.Backend:SyncAllFromSettings() end
    TC:Print("reset ActionCam page to defaults.")
  elseif idx == 4 then
    local keys = {
      "souls.shakeEnabled", "souls.shakeScale", "souls.shakeDecay",
      "souls.splitDamping", "souls.followRateXZ", "souls.followRateZ",
      "souls.bossRigEnabled", "souls.bossRigRate",
      "souls.lockCapEnabled", "souls.lockTrackRate",
      "souls.targetLockEnabled", "souls.targetLockStrength", "souls.targetLockZBias",
      "souls.sightlineEnabled", "souls.sightlineFloorDeg",
    }
    local i
    for i = 1, table.getn(keys) do S:ResetKey(keys[i]) end
    if TC.Backend then TC.Backend:SyncAllFromSettings() end
    TC:Print("reset Souls Combat page to defaults.")
  elseif idx == 5 then
    local keys = {
      "turn.verticalOnlyDamp", "turn.smoothEnabled", "turn.smoothRate",
      "turn.fovEnabled", "turn.fovBoostDeg", "turn.fovSensRadS",
      "turn.nearClipEnabled", "turn.nearClipDist",
    }
    local i
    for i = 1, table.getn(keys) do S:ResetKey(keys[i]) end
    if TC.Backend then TC.Backend:SyncAllFromSettings() end
    TC:Print("reset Turning page to defaults.")
  elseif idx == 6 then
    TC.state.trace = false
    TC.state.traceRing = {}
    TC.state.traceNext = 1
    TC.state.traceCount = 0
    TC.state.lastError = nil
    TC:Print("cleared Diagnostics trace & last error.")
  end
  U:Refresh()
end

function U:SelectTab(idx)
  U.activeTab = idx
  local i
  for i = 1, table.getn(U.tabs) do
    if i == idx then U.tabs[i]:Show() else U.tabs[i]:Hide() end
    local tb = U.tabButtons[i]
    if tb then
      if i == idx then
        SetBtnText(tb, "|cff33ff99" .. tb._title .. "|r")
      else
        SetBtnText(tb, tb._title)
      end
    end
  end
  U:Refresh()
end

function U:EnsureFrame()
  if U.built and U.frame then return end

  local f = CreateFrame("Frame", "TortoiseCameraPanel", UIParent)
  f:SetWidth(586)
  f:SetHeight(466)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() f:StartMoving() end)
  f:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
  if f.SetBackdrop then
    f:SetBackdrop({
      bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
      edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
      tile = true, tileSize = 32, edgeSize = 32,
      insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    if f.SetBackdropColor then f:SetBackdropColor(0.04, 0.06, 0.05, 0.96) end
  end
  f:SetFrameStrata("DIALOG")
  f:SetScript("OnShow", function() U:Refresh() end)

  if UISpecialFrames then
    local ok = pcall(table.insert, UISpecialFrames, "TortoiseCameraPanel")
    if not ok and tinsert then pcall(tinsert, UISpecialFrames, "TortoiseCameraPanel") end
  end

  -- Classic Blizzard header ribbon
  if f.CreateTexture then
    local hdr = f:CreateTexture(nil, "ARTWORK")
    if hdr then
      hdr:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
      hdr:SetWidth(300)
      hdr:SetHeight(64)
      hdr:SetPoint("TOP", f, "TOP", 0, 12)
    end
  end
  local title = f:CreateFontString(nil, "OVERLAY")
  title:SetFontObject("GameFontNormal")
  title:SetPoint("TOP", f, "TOP", 0, -3)
  title:SetText("TortoiseCamera " .. TC.VERSION)

  -- Authentic red X close button
  local closeOk, closeBtn = pcall(CreateFrame, "Button", nil, f, "UIPanelCloseButton")
  if closeOk and closeBtn then
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
  else
    NewButton(f, "X", 500, -14, 24, 22, function() f:Hide() end)
  end

  U.header = MakeLabel(f, "", 20, -38, 500, "GameFontHighlightSmall")

  -- 6 clean horizontal tab buttons
  local tabNames = { "Presets", "FOV & Zoom", "ActionCam", "Souls", "Turning", "Diag" }
  local i
  for i = 1, table.getn(tabNames) do
    local idx = i
    local tb = NewButton(f, tabNames[i], 18 + (i - 1) * 92, -64, 89, 24, function() U:SelectTab(idx) end)
    tb._title = tabNames[i]
    U.tabButtons[i] = tb
  end

  local C = U.controls

  -- =======================================================================
  -- TAB 1: Presets & Master Controls
  -- =======================================================================
  local t1 = NewTabPage(f)
  U.tabs[1] = t1
  MakeSectionTitle(t1, "Live Status", 14, -12, 470)
  C.status = MakeLabel(t1, "", 14, -32, 470, "GameFontHighlightSmall")

  MakeSectionTitle(t1, "Master Controls", 14, -108, 470)
  C.enabledBtn = NewButton(t1, "Enable", 14, -128, 152, 26, function()
    TC:SetEnabled(not TC.state.enabled); U:Refresh()
  end)
  NewButton(t1, "Swap Shoulder", 174, -128, 152, 26, function()
    if TC.Backend then TC.Backend:SwapShoulder() end; U:Refresh()
  end)
  NewButton(t1, "Emergency Disable", 334, -128, 152, 26, function()
    TC:EmergencyDisable(); U:Refresh()
  end)

  MakeSectionTitle(t1, "One-Click Presets (8)", 14, -164, 470)
  NewButton(t1, "Classic", 14, -184, 112, 24, function()
    TC.Settings:ApplyPreset("classic"); U:Refresh()
  end)
  NewButton(t1, "ActionCam", 132, -184, 112, 24, function()
    TC.Settings:ApplyPreset("actioncam"); TC:SetEnabled(true); U:Refresh()
  end)
  NewButton(t1, "Souls Combat", 250, -184, 116, 24, function()
    TC.Settings:ApplyPreset("souls"); TC:SetEnabled(true); U:Refresh()
  end)
  NewButton(t1, "Comfort", 372, -184, 114, 24, function()
    TC.Settings:ApplyPreset("comfort"); TC:SetEnabled(true); U:Refresh()
  end)
  NewButton(t1, "Cinematic", 14, -214, 112, 24, function()
    TC.Settings:ApplyPreset("cinematic"); TC:SetEnabled(true); U:Refresh()
  end)
  NewButton(t1, "Dungeon/Raid", 132, -214, 112, 24, function()
    TC.Settings:ApplyPreset("dungeon"); TC:SetEnabled(true); U:Refresh()
  end)
  NewButton(t1, "Melee", 250, -214, 116, 24, function()
    TC.Settings:ApplyPreset("melee"); TC:SetEnabled(true); U:Refresh()
  end)
  NewButton(t1, "Caster/Ranged", 372, -214, 114, 24, function()
    TC.Settings:ApplyPreset("ranged"); TC:SetEnabled(true); U:Refresh()
  end)

  MakeSectionTitle(t1, "Quick Actions", 14, -248, 470)
  NewButton(t1, "Save to INI", 14, -268, 114, 24, function()
    if TC.Backend and TC.Backend:SaveIni() then TC:Print("saved TortoiseCamera.ini")
    else TC:Print("saveini requires TortoiseCamera.dll") end
  end)
  NewButton(t1, "Restore Camera", 134, -268, 116, 24, function()
    TC:RestoreOwned(); TC:Print("camera restored."); U:Refresh()
  end)
  NewButton(t1, "Test Hit Shake", 256, -268, 112, 24, function()
    if TC.Backend then TC.Backend:TriggerShake(0.75) end
  end)
  C.quickLockBtn = NewButton(t1, "Target Lock", 374, -268, 112, 24, function()
    if TC.Backend then TC.Backend:ToggleLock() end; U:Refresh()
  end)

  MakeLabel(t1, "Tip: Right-click minimap icon to toggle ON/OFF | Shift+Right-click = Emergency Disable.", 14, -304, 338, "GameFontNormalSmall")
  NewButton(t1, "Master Reset", 362, -310, 128, 22, function()
    TC:ResetAll()
    if TC.Backend and TC.Backend.ResetNative then TC.Backend:ResetNative() end
    if TC.Backend and TC.Backend.SaveIni then TC.Backend:SaveIni() end
    TC:Print("master reset complete (addon + DLL + INI restored to Classic).")
    U:Refresh()
  end)

  -- =======================================================================
  -- TAB 2: FOV & Zoom (all sliders!)
  -- =======================================================================
  local t2 = NewTabPage(f)
  U.tabs[2] = t2
  MakeSectionTitle(t2, "Field of View (Native DLL)", 14, -12, 470)
  C.fovOvrBtn = NewButton(t2, "FOV Override", 14, -34, 180, 24, function()
    local nv = not TC.Settings:Get("native.fovOverride")
    TC.Settings:Set("native.fovOverride", nv, true)
    if TC.Backend then TC.Backend:SetNative("fov_override", nv) end
    U:Refresh()
  end)
  C.fovSlider = NewSlider(t2, "Base FOV (deg)", 14, -84, 360, 45, 130, 1, function(v)
    TC.Settings:Set("native.baseFovDeg", v, true)
    TC.Settings:Set("native.fovOverride", true, true)
    if TC.Backend then TC.Backend:SetNative("base_fov_deg", v); TC.Backend:SetNative("fov_override", true) end
    U:Refresh()
  end)
  C.moveFovSlider = NewSlider(t2, "Movement FOV Boost (deg)", 14, -134, 360, 0, 18, 0.5, function(v)
    TC.Settings:Set("native.moveFovDeg", v, true)
    if TC.Backend then TC.Backend:SetNative("move_fov_deg", v) end
    U:Refresh()
  end)

  MakeSectionTitle(t2, "Exact & Smooth Zoom", 14, -172, 470)
  C.exactZoomSlider = NewSlider(t2, "Exact Zoom Target (yd)", 14, -206, 260, 1, 50, 0.5, function(v)
    if TC.Backend then TC.Backend:Apply("exactZoom", v) end
    U:Refresh()
  end)
  NewButton(t2, "Release Zoom", 362, -202, 124, 24, function()
    if TC.Backend then TC.Backend:SetNative("zoom_active", false) end
    TC:Print("exact zoom released.")
  end)
  C.zoomSlider = NewSlider(t2, "Zoom Step", 14, -258, 260, 0.25, 5.0, 0.25, function(v)
    TC.Settings:Set("zoom.step", v, true); U:Refresh()
  end)
  C.tauSlider = NewSlider(t2, "Zoom Smoothing (s)", 14, -306, 260, 0.02, 1.0, 0.02, function(v)
    TC.Settings:Set("zoom.smoothTauSec", v, true); U:Refresh()
  end)
  NewButton(t2, "Reset This Page", 362, -310, 128, 22, function() U:ResetPage(2) end)

  -- =======================================================================
  -- TAB 3: ActionCam & Offsets
  -- =======================================================================
  local t3 = NewTabPage(f)
  U.tabs[3] = t3
  MakeSectionTitle(t3, "Over-the-Shoulder Framing", 14, -12, 470)
  C.sxSlider = NewSlider(t3, "Shoulder Horizontal X (yd)", 14, -50, 360, -3.0, 3.0, 0.05, function(v)
    TC.Settings:Set("native.shoulderX", v, true)
    if TC.Backend then TC.Backend:SetNative("shoulder_x", v) end
    U:Refresh()
  end)
  C.vzSlider = NewSlider(t3, "Vertical Offset Z (yd)", 14, -98, 360, -1.5, 3.0, 0.05, function(v)
    TC.Settings:Set("native.verticalZ", v, true)
    if TC.Backend then TC.Backend:SetNative("vertical_z", v) end
    U:Refresh()
  end)
  C.pitchSlider = NewSlider(t3, "Pitch Bias (rad)", 14, -146, 360, -0.35, 0.35, 0.01, function(v)
    TC.Settings:Set("native.pitchBiasRad", v, true)
    if TC.Backend then TC.Backend:SetNative("pitch_bias_rad", v) end
    U:Refresh()
  end)
  C.bobAmpSlider = NewSlider(t3, "Head-Bob Amplitude (yd)", 14, -194, 360, 0.0, 0.25, 0.01, function(v)
    TC.Settings:Set("native.bobAmplitude", v, true)
    if TC.Backend then TC.Backend:SetNative("bob_amplitude", v) end
    U:Refresh()
  end)

  MakeSectionTitle(t3, "Modes & Compatibility", 14, -230, 470)
  C.bobBtn = NewButton(t3, "Head-Bob", 14, -252, 152, 24, function()
    local nv = not TC.Settings:Get("native.bobEnabled")
    TC.Settings:Set("native.bobEnabled", nv, true)
    if TC.Backend then TC.Backend:SetNative("bob_enabled", nv) end
    U:Refresh()
  end)
  C.dlgBtn = NewButton(t3, "Dialogue Cam", 174, -252, 152, 24, function()
    TC.Settings:Set("native.dialogueEnabled", not TC.Settings:Get("native.dialogueEnabled"), true)
    U:Refresh()
  end)
  C.reducedBtn = NewButton(t3, "Reduced Motion", 334, -252, 152, 24, function()
    local nv = not TC.Settings:Get("motion.reducedMotion")
    TC.Settings:Set("motion.reducedMotion", nv, true)
    if TC.Backend then TC.Backend:SetNative("reduced_motion", nv) end
    U:Refresh()
  end)
  C.unitxpBtn = NewButton(t3, "Respect UnitXP Offsets", 14, -286, 232, 24, function()
    local nv = not TC.Settings:Get("native.respectUnitXP")
    TC.Settings:Set("native.respectUnitXP", nv, true)
    if TC.Backend then TC.Backend:SetNative("respect_unitxp_offsets", nv) end
    U:Refresh()
  end)
  NewButton(t3, "Swap Shoulder", 254, -286, 120, 24, function()
    if TC.Backend then TC.Backend:SwapShoulder() end; U:Refresh()
  end)
  NewButton(t3, "Zero Offsets", 382, -286, 104, 24, function()
    TC.Settings:Set("native.shoulderX", 0, true)
    TC.Settings:Set("native.verticalZ", 0, true)
    TC.Settings:Set("native.pitchBiasRad", 0, true)
    if TC.Backend then
      TC.Backend:SetNative("shoulder_x", 0)
      TC.Backend:SetNative("vertical_z", 0)
      TC.Backend:SetNative("pitch_bias_rad", 0)
    end
    U:Refresh()
  end)

  NewButton(t3, "Reset This Page", 362, -316, 128, 22, function() U:ResetPage(3) end)

  -- =======================================================================
  -- TAB 4: Souls Combat (ALL 5 jackke88/wow-souls features!)
  -- =======================================================================
  local t4 = NewTabPage(f)
  U.tabs[4] = t4
  C.shakeBtn = NewButton(t4, "1. Hit-Shake", 14, -14, 154, 22, function()
    local nv = not TC.Settings:Get("souls.shakeEnabled")
    TC.Settings:Set("souls.shakeEnabled", nv, true)
    if TC.Backend then TC.Backend:SetNative("shake_enabled", nv) end
    U:Refresh()
  end)
  C.splitBtn = NewButton(t4, "2. Split Damp", 174, -14, 154, 22, function()
    local nv = not TC.Settings:Get("souls.splitDamping")
    TC.Settings:Set("souls.splitDamping", nv, true)
    if TC.Backend then TC.Backend:SetNative("split_damping_enabled", nv) end
    U:Refresh()
  end)
  NewButton(t4, "Test Hit Shake", 334, -14, 152, 22, function()
    if TC.Backend then TC.Backend:TriggerShake(0.8) end
  end)

  C.bossRigBtn = NewButton(t4, "3. Boss Rig", 14, -40, 154, 22, function()
    local nv = not TC.Settings:Get("souls.bossRigEnabled")
    TC.Settings:Set("souls.bossRigEnabled", nv, true)
    if TC.Backend then TC.Backend:SetNative("boss_rig_enabled", nv) end
    U:Refresh()
  end)
  C.lockCapBtn = NewButton(t4, "4. Lock Cap", 174, -40, 154, 22, function()
    local nv = not TC.Settings:Get("souls.lockCapEnabled")
    TC.Settings:Set("souls.lockCapEnabled", nv, true)
    if TC.Backend then TC.Backend:SetNative("lock_cap_enabled", nv) end
    U:Refresh()
  end)
  C.sightBtn = NewButton(t4, "5. Sightline", 334, -40, 152, 22, function()
    local nv = not TC.Settings:Get("souls.sightlineEnabled")
    TC.Settings:Set("souls.sightlineEnabled", nv, true)
    if TC.Backend then TC.Backend:SetNative("sightline_enabled", nv) end
    U:Refresh()
  end)
  C.lockBtn = NewButton(t4, "Target Lock", 14, -66, 232, 22, function()
    local nv = not TC.Settings:Get("souls.targetLockEnabled")
    TC.Settings:Set("souls.targetLockEnabled", nv, true)
    if TC.Backend then TC.Backend:SetNative("target_lock_enabled", nv) end
    U:Refresh()
  end)
  NewButton(t4, "Toggle Lock (/tc lock)", 254, -66, 232, 22, function()
    if TC.Backend then TC.Backend:ToggleLock() end; U:Refresh()
  end)

  -- Sliders for all 5 Souls Combat features + 3D Target Lock
  C.shakeScaleSlider = NewSlider(t4, "Shake Scale", 14, -108, 360, 0.0, 1.0, 0.05, function(v)
    TC.Settings:Set("souls.shakeScale", v, true)
    if TC.Backend then TC.Backend:SetNative("shake_scale", v) end
    U:Refresh()
  end)
  C.shakeDecaySlider = NewSlider(t4, "Shake Decay (/s)", 14, -148, 360, 0.5, 6.0, 0.25, function(v)
    TC.Settings:Set("souls.shakeDecay", v, true)
    if TC.Backend then TC.Backend:SetNative("shake_decay", v) end
    U:Refresh()
  end)
  C.lockStrengthSlider = NewSlider(t4, "Target Lock Strength", 14, -188, 360, 0.05, 1.0, 0.05, function(v)
    TC.Settings:Set("souls.targetLockStrength", v, true)
    if TC.Backend then TC.Backend:SetNative("target_lock_strength", v) end
    U:Refresh()
  end)
  C.lockZSlider = NewSlider(t4, "Target Lock Aim Height (yd)", 14, -228, 360, 0.0, 3.0, 0.1, function(v)
    TC.Settings:Set("souls.targetLockZBias", v, true)
    if TC.Backend then TC.Backend:SetNative("target_lock_z_bias", v) end
    U:Refresh()
  end)
  C.lockRateSlider = NewSlider(t4, "Lock-On Track Rate", 14, -268, 360, 2.0, 20.0, 1.0, function(v)
    TC.Settings:Set("souls.lockTrackRate", v, true)
    if TC.Backend then TC.Backend:SetNative("lock_track_rate", v) end
    U:Refresh()
  end)
  C.sightSlider = NewSlider(t4, "Sightline Floor (deg)", 14, -308, 250, -70, -15, 1, function(v)
    TC.Settings:Set("souls.sightlineFloorDeg", v, true)
    if TC.Backend then TC.Backend:SetNative("sightline_floor_deg", v) end
    U:Refresh()
  end)
  NewButton(t4, "Reset This Page", 362, -310, 128, 22, function() U:ResetPage(4) end)

  -- =======================================================================
  -- TAB 5: Turning & Speed-Blur Feel (anti-clip orbit smoothing)
  -- =======================================================================
  local tTurn = NewTabPage(f)
  U.tabs[5] = tTurn
  MakeSectionTitle(tTurn, "Smooth Turning & Anti-Clip", 14, -12, 470)
  C.vertOnlyBtn = NewButton(tTurn, "Vertical-Only Damp", 14, -34, 154, 24, function()
    local nv = not TC.Settings:Get("turn.verticalOnlyDamp")
    TC.Settings:Set("turn.verticalOnlyDamp", nv, true)
    if TC.Backend then TC.Backend:SetNative("vertical_only_damping", nv) end
    U:Refresh()
  end)
  C.turnSmoothBtn = NewButton(tTurn, "Orbit Smooth", 174, -34, 154, 24, function()
    local nv = not TC.Settings:Get("turn.smoothEnabled")
    TC.Settings:Set("turn.smoothEnabled", nv, true)
    if TC.Backend then TC.Backend:SetNative("turn_smooth_enabled", nv) end
    U:Refresh()
  end)
  C.turnFovBtn = NewButton(tTurn, "Turn FOV Pulse", 334, -34, 152, 24, function()
    local nv = not TC.Settings:Get("turn.fovEnabled")
    TC.Settings:Set("turn.fovEnabled", nv, true)
    if TC.Backend then TC.Backend:SetNative("turn_fov_enabled", nv) end
    U:Refresh()
  end)
  C.turnRateSlider = NewSlider(tTurn, "Turn Smooth Rate (/s)", 14, -84, 360, 4.0, 40.0, 1.0, function(v)
    TC.Settings:Set("turn.smoothRate", v, true)
    if TC.Backend then TC.Backend:SetNative("turn_smooth_rate", v) end
    U:Refresh()
  end)
  C.turnFovBoostSlider = NewSlider(tTurn, "Turn FOV Boost / Blur Feel (deg)", 14, -128, 360, 0.0, 12.0, 0.5, function(v)
    TC.Settings:Set("turn.fovBoostDeg", v, true)
    if TC.Backend then TC.Backend:SetNative("turn_fov_boost_deg", v) end
    U:Refresh()
  end)
  C.turnSensSlider = NewSlider(tTurn, "Turn Speed Sensitivity (rad/s)", 14, -172, 360, 1.0, 12.0, 0.5, function(v)
    TC.Settings:Set("turn.fovSensRadS", v, true)
    if TC.Backend then TC.Backend:SetNative("turn_fov_sens_rads", v) end
    U:Refresh()
  end)
  C.nearClipBtn = NewButton(tTurn, "Near-Clip Guard", 14, -214, 170, 24, function()
    local nv = not TC.Settings:Get("turn.nearClipEnabled")
    TC.Settings:Set("turn.nearClipEnabled", nv, true)
    if TC.Backend then TC.Backend:SetNative("near_clip_enabled", nv) end
    U:Refresh()
  end)
  C.nearClipSlider = NewSlider(tTurn, "Near-Clip Distance (yd)", 14, -258, 360, 0.2, 1.5, 0.05, function(v)
    TC.Settings:Set("turn.nearClipDist", v, true)
    if TC.Backend then TC.Backend:SetNative("near_clip_dist", v) end
    U:Refresh()
  end)
  MakeLabel(tTurn, "Vertical-Only Damp prevents world-space chord clipping while turning. True pixel motion blur needs a separate D3D9 shader hook (not bundled to avoid DXVK/comfyatmos conflicts).", 14, -296, 338, "GameFontNormalSmall")
  NewButton(tTurn, "Reset This Page", 362, -310, 128, 22, function() U:ResetPage(5) end)

  -- =======================================================================
  -- TAB 6: Diagnostics
  -- =======================================================================
  local t5 = NewTabPage(f)
  U.tabs[6] = t5
  MakeSectionTitle(t5, "DLL, Peers & Capabilities", 14, -12, 470)
  C.diagText = MakeLabel(t5, "", 14, -34, 470, "GameFontHighlightSmall")
  C.traceBtn = NewButton(t5, "Trace", 14, -154, 152, 26, function()
    TC.state.trace = not TC.state.trace; U:Refresh()
  end)
  NewButton(t5, "Print Diagnostics", 174, -154, 152, 26, function() TC:PrintDiag() end)
  NewButton(t5, "Reset All (Classic)", 334, -154, 152, 26, function()
    TC:ResetAll(); U:Refresh()
  end)
  MakeSectionTitle(t5, "Slash Commands", 14, -200, 470)
  MakeLabel(t5, "/tc fov <45-130|off>   /tc zoom <1-50|off>   /tc swap\n/tc shake [0.1-1.0]    /tc preset classic|actioncam|souls|comfort\n/tc saveini   /tc status   /tc diag   /tc reset", 14, -222, 470, "GameFontHighlightSmall")
  NewButton(t5, "Reset This Page", 362, -310, 128, 22, function() U:ResetPage(6) end)

  U.frame = f
  U.built = true
  U:SelectTab(1)
  if not (TC.Settings and TC.Settings:Get("ui.showPanelOnLogin") == true) then
    f:Hide()
  end
end

function U:Refresh()
  if not U.frame or not U.controls.status then return end
  local C = U.controls
  local S = TC.Settings
  local enabled = TC.state.enabled and not TC.state.emergencyDisabled
  local dllTag = (TC.Backend and TC.Backend.caps.nativeDll) and ("|cff33ff99DLL v" .. tostring(TC.Backend.caps.nativeVersion) .. "|r") or "|cffffaa33Stock Lua|r"
  U.header:SetText("Status: " .. (enabled and "|cff33ff99ON|r" or "|cff999999OFF|r") .. "   Preset: |cffffd200" .. tostring(S:Get("preset")) .. "|r   Backend: " .. dllTag)
  local statusTxt = table.concat(TC:StatusLines(), "\n")
  C.status:SetText(statusTxt)
  C.diagText:SetText(statusTxt)

  SetBtnText(C.enabledBtn, enabled and "Disable Addon" or "Enable Addon")
  SetToggleText(C.fovOvrBtn, "FOV Override", S:Get("native.fovOverride"))
  SetToggleText(C.bobBtn, "Head-Bob", S:Get("native.bobEnabled"))
  SetToggleText(C.dlgBtn, "Dialogue Cam", S:Get("native.dialogueEnabled"))
  SetToggleText(C.reducedBtn, "Reduced Motion", S:Get("motion.reducedMotion"))
  SetToggleText(C.unitxpBtn, "Respect UnitXP", S:Get("native.respectUnitXP"))
  SetToggleText(C.shakeBtn, "1. Hit-Shake", S:Get("souls.shakeEnabled"))
  SetToggleText(C.splitBtn, "2. Split Damp", S:Get("souls.splitDamping"))
  SetToggleText(C.bossRigBtn, "3. Boss Rig", S:Get("souls.bossRigEnabled"))
  SetToggleText(C.lockCapBtn, "4. Lock Cap", S:Get("souls.lockCapEnabled"))
  SetToggleText(C.lockBtn, "3D Target Lock", S:Get("souls.targetLockEnabled"))
  SetToggleText(C.quickLockBtn, "Lock", S:Get("souls.targetLockEnabled"))
  SetToggleText(C.sightBtn, "5. Sightline", S:Get("souls.sightlineEnabled"))
  SetToggleText(C.vertOnlyBtn, "Vertical-Only", S:Get("turn.verticalOnlyDamp"))
  SetToggleText(C.turnSmoothBtn, "Orbit Smooth", S:Get("turn.smoothEnabled"))
  SetToggleText(C.turnFovBtn, "Turn FOV", S:Get("turn.fovEnabled"))
  SetToggleText(C.nearClipBtn, "Near-Clip Guard", S:Get("turn.nearClipEnabled"))
  SetToggleText(C.traceBtn, "Trace", TC.state.trace)

  -- Sync slider positions quietly (prevents feedback loop into OnValueChanged)
  SetSliderQuiet(C.fovSlider, S:Get("native.baseFovDeg"))
  SetSliderQuiet(C.moveFovSlider, S:Get("native.moveFovDeg"))
  SetSliderQuiet(C.zoomSlider, S:Get("zoom.step"))
  SetSliderQuiet(C.tauSlider, S:Get("zoom.smoothTauSec"))
  SetSliderQuiet(C.sxSlider, S:Get("native.shoulderX"))
  SetSliderQuiet(C.vzSlider, S:Get("native.verticalZ"))
  SetSliderQuiet(C.pitchSlider, S:Get("native.pitchBiasRad"))
  SetSliderQuiet(C.bobAmpSlider, S:Get("native.bobAmplitude"))
  SetSliderQuiet(C.shakeScaleSlider, S:Get("souls.shakeScale"))
  SetSliderQuiet(C.shakeDecaySlider, S:Get("souls.shakeDecay"))
  SetSliderQuiet(C.lockStrengthSlider, S:Get("souls.targetLockStrength"))
  SetSliderQuiet(C.lockZSlider, S:Get("souls.targetLockZBias"))
  SetSliderQuiet(C.lockRateSlider, S:Get("souls.lockTrackRate"))
  SetSliderQuiet(C.sightSlider, S:Get("souls.sightlineFloorDeg"))
  SetSliderQuiet(C.turnRateSlider, S:Get("turn.smoothRate"))
  SetSliderQuiet(C.turnFovBoostSlider, S:Get("turn.fovBoostDeg"))
  SetSliderQuiet(C.turnSensSlider, S:Get("turn.fovSensRadS"))
  SetSliderQuiet(C.nearClipSlider, S:Get("turn.nearClipDist"))

  -- Crisp live value readouts
  C.fovSlider._valLabel:SetText(string.format("%.0f deg", S:Get("native.baseFovDeg")))
  C.moveFovSlider._valLabel:SetText(string.format("+%.1f deg", S:Get("native.moveFovDeg")))
  C.exactZoomSlider._valLabel:SetText(string.format("%.1f yd", C.exactZoomSlider:GetValue() or 12))
  C.zoomSlider._valLabel:SetText(string.format("%.2f", S:Get("zoom.step")))
  C.tauSlider._valLabel:SetText(string.format("%.2fs", S:Get("zoom.smoothTauSec")))
  C.sxSlider._valLabel:SetText(string.format("%.2f yd", S:Get("native.shoulderX")))
  C.vzSlider._valLabel:SetText(string.format("%.2f yd", S:Get("native.verticalZ")))
  C.pitchSlider._valLabel:SetText(string.format("%.2f rad", S:Get("native.pitchBiasRad")))
  C.bobAmpSlider._valLabel:SetText(string.format("%.2f yd", S:Get("native.bobAmplitude")))
  C.shakeScaleSlider._valLabel:SetText(string.format("%.2f", S:Get("souls.shakeScale")))
  C.shakeDecaySlider._valLabel:SetText(string.format("%.2f/s", S:Get("souls.shakeDecay")))
  C.lockStrengthSlider._valLabel:SetText(string.format("%.2f", S:Get("souls.targetLockStrength")))
  C.lockZSlider._valLabel:SetText(string.format("%.2f yd", S:Get("souls.targetLockZBias")))
  C.lockRateSlider._valLabel:SetText(string.format("%.0f/s", S:Get("souls.lockTrackRate")))
  C.sightSlider._valLabel:SetText(string.format("%.0f deg", S:Get("souls.sightlineFloorDeg")))
  C.turnRateSlider._valLabel:SetText(string.format("%.0f/s", S:Get("turn.smoothRate")))
  C.turnFovBoostSlider._valLabel:SetText(string.format("+%.1f deg", S:Get("turn.fovBoostDeg")))
  C.turnSensSlider._valLabel:SetText(string.format("%.1f rad/s", S:Get("turn.fovSensRadS")))
  C.nearClipSlider._valLabel:SetText(string.format("%.2f yd", S:Get("turn.nearClipDist")))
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
