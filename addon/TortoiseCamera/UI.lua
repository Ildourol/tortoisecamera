-- TortoiseCamera UI.lua (R1, legacy 1.12.1 / Interface 11200 API only)
-- Simple movable panel: master enable, Classic preset, zoom step / smoothing sliders, notify-only
-- toggles for R1 settings, status text, quick "Restore owned changes" button. No modern widgets,
-- no templates that may not exist on 1.12.1 (uses a basic Frame + FontString text lines and buttons).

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
  fs:SetWidth(width or 360)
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

function U:EnsureFrame()
  if U.built and U.frame then return end
  local f = CreateFrame("Frame", "TortoiseCameraPanel", UIParent)
  f:SetWidth(460)
  f:SetHeight(420)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() f:StartMoving() end)
  f:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    if f.SetBackdropColor then f:SetBackdropColor(0.05, 0.08, 0.06, 0.92) end
    if f.SetBackdropBorderColor then f:SetBackdropBorderColor(0.3, 0.6, 0.4, 1) end
  end
  f:SetFrameStrata("DIALOG")
  f:SetScript("OnShow", function() U:Refresh() end)
  -- Escape closes (UISpecialFrames is a plain Lua table or a userdata with tinsert in 1.12.1)
  if UISpecialFrames then
    local ok = pcall(table.insert, UISpecialFrames, "TortoiseCameraPanel")
    if not ok and tinsert then pcall(tinsert, UISpecialFrames, "TortoiseCameraPanel") end
  end
  local title = f:CreateFontString(nil, "OVERLAY")
  title:SetFontObject("GameFontNormal")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -10)
  title:SetText("TortoiseCamera " .. TC.VERSION)
  local close = NewButton(f, "Close", 390, -6, 56, 20, function() f:Hide() end)

  local y = -40
  U.header = MakeLabel(f, "", 14, y, 430)
  y = y - 26
  U.status = MakeLabel(f, "", 14, y, 430)
  y = y - 44
  U.enabledBtn = NewButton(f, "Enable / Disable", 14, y, 150, 22, function()
    if TC.state.enabled then TC:SetEnabled(false) else TC:SetEnabled(true) end
    U:Refresh()
  end)
  U.presetBtn = NewButton(f, "Apply Classic (stock)", 176, y, 170, 22, function()
    TC.Settings:ApplyPreset("classic")
    TC:SetEnabled(false)
    U:Refresh()
  end)
  U.panicBtn = NewButton(f, "Emergency Disable", 356, y, 100, 22, function()
    TC:EmergencyDisable()
    U:Refresh()
  end)
  y = y - 34

  -- Zoom step
  U.zoomValue = MakeLabel(f, "", 280, y, 160)
  local zl = MakeLabel(f, "Zoom step", 14, y, 120)
  U.zoomSlider = CreateFrame("Slider", nil, f)
  U.zoomSlider:SetWidth(160)
  U.zoomSlider:SetHeight(16)
  U.zoomSlider:SetPoint("TOPLEFT", f, "TOPLEFT", 110, y + 6)
  U.zoomSlider:SetOrientation("HORIZONTAL")
  U.zoomSlider:SetMinMaxValues(0.25, 5.0)
  U.zoomSlider:SetValueStep(0.25)
  U.zoomSlider:SetScript("OnValueChanged", function()
    local v = this:GetValue()
    if not v then return end
    TC.Settings:Set("zoom.step", v, true)
    U:Refresh()
  end)
  U.zoomSlider:SetValue(TC.Settings:Get("zoom.step"))
  y = y - 30

  -- Smoothing tau
  MakeLabel(f, "Zoom smoothing (s)", 14, y, 130)
  U.tauSlider = CreateFrame("Slider", nil, f)
  U.tauSlider:SetWidth(160)
  U.tauSlider:SetHeight(16)
  U.tauSlider:SetPoint("TOPLEFT", f, "TOPLEFT", 130, y + 6)
  U.tauSlider:SetOrientation("HORIZONTAL")
  U.tauSlider:SetMinMaxValues(0.02, 1.0)
  U.tauSlider:SetValueStep(0.02)
  U.tauSlider:SetScript("OnValueChanged", function()
    local v = this:GetValue()
    if not v then return end
    TC.Settings:Set("zoom.smoothTauSec", v, true)
    U:Refresh()
  end)
  U.tauSlider:SetValue(TC.Settings:Get("zoom.smoothTauSec"))
  y = y - 30

  -- Reduced motion (policy flag; R1 has no automatic motion)
  U.reducedBtn = NewButton(f, "Reduced motion: OFF", 14, y, 190, 22, function()
    local cur = TC.Settings:Get("motion.reducedMotion")
    TC.Settings:Set("motion.reducedMotion", not cur, true)
    U:Refresh()
  end)
  y = y - 30

  -- Restore owned changes
  U.restoreBtn = NewButton(f, "Restore owned camera changes", 14, y, 220, 22, function()
    TC:RestoreOwned()
    TC:Print("owned camera changes restored.")
    U:Refresh()
  end)
  y = y - 30

  -- Diagnostics
  U.traceBtn = NewButton(f, "Toggle trace (diagnostics)", 14, y, 190, 22, function()
    TC.state.trace = not TC.state.trace
    U:Refresh()
  end)
  U.diagBtn = NewButton(f, "Print diagnostics to chat", 210, y, 190, 22, function()
    TC:PrintDiag()
  end)
  y = y - 34

  -- Capability text
  U.caps = MakeLabel(f, "", 14, y, 430)
  y = y - 70

  -- Disabled-with-reason placeholders for R2/R3 features (honest, not clickable)
  U.unsupported = MakeLabel(f, "", 14, y, 430)

  U.frame = f
  U.built = true
end

function U:Refresh()
  if not U.frame or not U.unsupported or not U.zoomValue or not U.tauSlider then return end
  local enabled = TC.state.enabled and not TC.state.emergencyDisabled
  U.header:SetText("Enabled: " .. (enabled and "|cff33ff99ON|r" or "OFF") .. "   Preset: classic   Backend: stock (R1)")
  local lines = TC:StatusLines()
  U.status:SetText(table.concat(lines, "\n"))
  U.enabledBtn.label:SetText(enabled and "Disable" or "Enable")
  U.reducedBtn.label:SetText("Reduced motion: " .. (TC.Settings:Get("motion.reducedMotion") and "ON" or "OFF"))
  U.zoomValue:SetText(string.format("%.2f", TC.Settings:Get("zoom.step")))
  U.traceBtn.label:SetText(TC.state.trace and "Trace: ON" or "Trace: OFF")
  local caps = "R1 active: stock Lua only. Not available in R1 (planned later): shoulder/vertical/pitch offsets and smoothing toggle (R2, needs UnitXP SP3); dialogue camera and Motion Comfort preset (R3); FOV, collision, native (R4)."
  U.unsupported:SetText(caps)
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

  -- Custom TortoiseCamera emblem (uncompressed 32-bit 64x64 TGA)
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
  btn:SetScript("OnDragStart", function()
    dragging = true
  end)
  btn:SetScript("OnDragStop", function()
    dragging = false
  end)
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
