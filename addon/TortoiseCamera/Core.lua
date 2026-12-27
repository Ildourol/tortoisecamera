-- TortoiseCamera Core.lua (v0.2.0-r2, Lua 5.0 compatible, Interface 11200)
-- Lifecycle, event routing (including dialogue/combat/death), slash commands, keybindings, diagnostics.

if type(TortoiseCamera) ~= "table" then TortoiseCamera = {} end
local TC = TortoiseCamera

TC.VERSION = "0.3.1-r4"
TC.ADDON = "TortoiseCamera"
TC.SCHEMA_VERSION = 1

TC.state = {
  initialized = false,
  loaded = false,
  enabled = false,
  emergencyDisabled = false,
  trace = false,
  traceRing = {},
  traceNext = 1,
  traceCount = 0,
  lastError = nil,
  lastUpdate = 0,
  loadingUntil = 0,
  frame = nil,
  eventFrame = nil,
}

TC.TRACE_MAX = 80

function TC:Print(msg)
  local text = "|cff33ff99TortoiseCamera|r: " .. tostring(msg)
  if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
    DEFAULT_CHAT_FRAME:AddMessage(text)
  end
end

function TC:Trace(msg)
  if not TC.state.trace then return end
  local ring = TC.state.traceRing
  local i = TC.state.traceNext
  ring[i] = msg
  local n = TC.state.traceCount
  if n < TC.TRACE_MAX then n = n + 1 end
  TC.state.traceCount = n
  i = i + 1
  if i > TC.TRACE_MAX then i = 1 end
  TC.state.traceNext = i
end

function TC:TraceDump()
  local out = {}
  local n = TC.state.traceCount
  local start = TC.state.traceNext - n
  if start < 1 then start = start + TC.TRACE_MAX end
  local idx = start
  local k
  for k = 1, n do
    local line = TC.state.traceRing[idx]
    if line then table.insert(out, line) end
    idx = idx + 1
    if idx > TC.TRACE_MAX then idx = 1 end
  end
  if table.getn(out) == 0 then return "(trace empty)" end
  return table.concat(out, "\n")
end

function TC:ReportError(where, err)
  local msg = tostring(where) .. ": " .. tostring(err)
  TC.state.lastError = msg
  self:Trace("ERROR " .. msg)
  self:Print("|cffff5555error|r " .. msg)
end

-- Fixed arguments instead of Lua 5.1 '...' varargs (syntax error in Lua 5.0 / 1.12.1).
function TC:Safe(where, fn, a1, a2, a3, a4)
  local ok, err = pcall(fn, a1, a2, a3, a4)
  if not ok then
    TC:ReportError(where, err)
  end
  return ok, err
end

function TC:Initialize()
  if TC.state.initialized then return end
  TC.state.initialized = true
  if TC.Settings and TC.Settings.Load then TC.Settings:Load() end
  if TC.Backend and TC.Backend.Discover then TC.Backend:Discover() end
  if TC.Engine and TC.Engine.Reset then TC.Engine:Reset() end
  TC.state.enabled = TC.Settings and TC.Settings:Get("enabled") or false
  if TC.Backend and TC.Backend.SyncAllFromSettings then TC.Backend:SyncAllFromSettings() end
  TC:RegisterEvents()
  if TC.UI and TC.UI.Build then TC:Safe("UI.Build", TC.UI.Build, TC.UI) end
  TC:Trace("initialized " .. TC.VERSION)
end

function TC:RegisterEvents()
  local f = TC.state.eventFrame
  if not f then return end
  local events = {
    "PLAYER_LOGIN",
    "PLAYER_ENTERING_WORLD",
    "PLAYER_LEAVING_WORLD",
    "PLAYER_LOGOUT",
    "ZONE_CHANGED",
    "ZONE_CHANGED_INDOORS",
    "ZONE_CHANGED_NEW_AREA",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "PLAYER_DEAD",
    "PLAYER_ALIVE",
    "PLAYER_UNGHOST",
    "GOSSIP_SHOW",
    "GOSSIP_CLOSED",
    "QUEST_DETAIL",
    "QUEST_PROGRESS",
    "QUEST_COMPLETE",
    "QUEST_FINISHED",
    "MERCHANT_SHOW",
    "MERCHANT_CLOSED",
    "TAXIMAP_OPENED",
    "TAXIMAP_CLOSED",
    "PLAYER_TARGET_CHANGED",
    "CHAT_MSG_COMBAT_SELF_HITS",
    "CHAT_MSG_SPELL_SELF_DAMAGE",
    "CHAT_MSG_COMBAT_CREATURE_VS_SELF_HITS",
    "CHAT_MSG_SPELL_CREATURE_VS_SELF_DAMAGE",
    "VARIABLES_LOADED",
  }
  local i
  for i = 1, table.getn(events) do
    f:RegisterEvent(events[i])
  end
end

function TC:OnEvent(event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 == TC.ADDON then TC:Safe("Initialize", TC.Initialize, TC) end
    return
  end
  if event == "VARIABLES_LOADED" then
    if not TC.state.initialized then TC:Safe("Initialize", TC.Initialize, TC) end
    return
  end
  if event == "PLAYER_ENTERING_WORLD" then
    TC.state.loaded = true
    TC.state.loadingUntil = (GetTime() or 0) + 2.0
    if TC.Engine and TC.Engine.OnWorldEnter then TC:Safe("Engine.OnWorldEnter", TC.Engine.OnWorldEnter, TC.Engine) end
    if TC.Backend and TC.Backend.SyncAllFromSettings then TC.Backend:SyncAllFromSettings() end
    return
  end
  if event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" then
    TC:Safe("restore", TC.RestoreOwned, TC)
    return
  end
  if event == "PLAYER_LOGIN" then
    TC.state.loaded = true
    return
  end
  if event == "PLAYER_REGEN_DISABLED" then
    if TC.Engine and TC.Engine.SetContextFlag then TC.Engine:SetContextFlag("inCombat", true) end
    return
  end
  if event == "PLAYER_REGEN_ENABLED" then
    if TC.Engine and TC.Engine.SetContextFlag then TC.Engine:SetContextFlag("inCombat", false) end
    return
  end
  if event == "PLAYER_DEAD" then
    if TC.Engine and TC.Engine.ClearDialogueImmediate then TC.Engine:ClearDialogueImmediate() end
    return
  end
  -- Target-size / boss rig ladder (jackke88/wow-souls #3)
  if event == "PLAYER_TARGET_CHANGED" then
    if TC.Backend and TC.Backend.caps.nativeDll and TC.Settings and TC.Settings:Get("souls.bossRigEnabled") then
      local h = 1.8
      if UnitExists and UnitExists("target") and UnitClassification then
        local ok, cls = pcall(UnitClassification, "target")
        if ok then
          if cls == "worldboss" then h = 6.0
          elseif cls == "rareelite" or cls == "elite" then h = 3.5 end
        end
      end
      TC.Backend:SetNative("target_height_m", h)
    end
    return
  end
  -- Trauma^2 combat hit shake (jackke88/wow-souls #1)
  if event == "CHAT_MSG_COMBAT_SELF_HITS" or event == "CHAT_MSG_SPELL_SELF_DAMAGE" then
    if TC.state.enabled and TC.Backend and TC.Backend.TriggerShake then
      local isCrit = (arg1 and string.find(string.lower(tostring(arg1)), "crit", 1, true) ~= nil)
      TC.Backend:TriggerShake(isCrit and 0.40 or 0.18)
    end
    return
  end
  if event == "CHAT_MSG_COMBAT_CREATURE_VS_SELF_HITS" or event == "CHAT_MSG_SPELL_CREATURE_VS_SELF_DAMAGE" then
    if TC.state.enabled and TC.Backend and TC.Backend.TriggerShake then
      local isCrit = (arg1 and string.find(string.lower(tostring(arg1)), "crit", 1, true) ~= nil)
      TC.Backend:TriggerShake(isCrit and 0.85 or 0.40)
    end
    return
  end
  -- Dialogue open/close events (0.15s close grace in Engine)
  if event == "GOSSIP_SHOW" then if TC.Engine then TC.Engine:OnDialogueOpen("gossip") end return end
  if event == "GOSSIP_CLOSED" then if TC.Engine then TC.Engine:OnDialogueClose("gossip") end return end
  if event == "QUEST_DETAIL" or event == "QUEST_PROGRESS" or event == "QUEST_COMPLETE" then
    if TC.Engine then TC.Engine:OnDialogueOpen("quest") end
    return
  end
  if event == "QUEST_FINISHED" then if TC.Engine then TC.Engine:OnDialogueClose("quest") end return end
  if event == "MERCHANT_SHOW" then if TC.Engine then TC.Engine:OnDialogueOpen("merchant") end return end
  if event == "MERCHANT_CLOSED" then if TC.Engine then TC.Engine:OnDialogueClose("merchant") end return end
  if event == "TAXIMAP_OPENED" then if TC.Engine then TC.Engine:OnDialogueOpen("taxi") end return end
  if event == "TAXIMAP_CLOSED" then if TC.Engine then TC.Engine:OnDialogueClose("taxi") end return end
  if event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" or event == "ZONE_CHANGED_NEW_AREA" then
    if TC.Engine and TC.Engine.OnZoneChanged then TC:Safe("Engine.OnZoneChanged", TC.Engine.OnZoneChanged, TC.Engine) end
    return
  end
end

function TC:OnUpdate(elapsed)
  if not TC.state.initialized then return end
  if TC.Engine and TC.Engine.Step then TC:Safe("Engine.Step", TC.Engine.Step, TC.Engine, elapsed) end
end

function TC:RestoreOwned()
  if TC.Engine and TC.Engine.ReleaseAll then TC:Safe("Engine.ReleaseAll", TC.Engine.ReleaseAll, TC.Engine) end
end

function TC:SetEnabled(flag)
  flag = flag and true or false
  if flag then TC.state.emergencyDisabled = false end
  TC.state.enabled = flag
  if TC.Settings and TC.Settings.Set then TC.Settings:Set("enabled", flag, true) end
  if TC.Backend and TC.Backend.SyncAllFromSettings then TC.Backend:SyncAllFromSettings() end
  if not flag then TC:RestoreOwned() end
  TC:Trace("enabled=" .. tostring(flag))
end

function TC:EmergencyDisable()
  TC.state.emergencyDisabled = true
  TC.state.enabled = false
  if TC.Settings and TC.Settings.Set then TC.Settings:Set("enabled", false, true) end
  TC:RestoreOwned()
  TC:Print("disabled (emergency). Camera restored to stock.")
end

function TC:ResetAll()
  TC:RestoreOwned()
  if TC.Settings and TC.Settings.ResetAll then TC.Settings:ResetAll() end
  TC.state.enabled = false
  TC.state.emergencyDisabled = false
  if TC.Engine and TC.Engine.Reset then TC.Engine:Reset() end
  if TC.Backend and TC.Backend.ResetNative then TC.Backend:ResetNative() end
  TC:Print("reset to Classic (stock defaults).")
end

function TC:StatusLines()
  local lines = {}
  table.insert(lines, "TortoiseCamera " .. TC.VERSION .. " | enabled=" .. tostring(TC.state.enabled) .. " | profile=" .. tostring(TC.Engine and TC.Engine.current or "?"))
  if TC.Backend and TC.Backend.Describe then
    local b = TC.Backend:Describe()
    local i
    for i = 1, table.getn(b) do table.insert(lines, b[i]) end
  end
  if TC.Settings and TC.Settings.Get then
    table.insert(lines, "preset=" .. tostring(TC.Settings:Get("preset")) .. " fovOvr=" .. tostring(TC.Settings:Get("native.fovOverride")) .. " fov=" .. tostring(TC.Settings:Get("native.baseFovDeg")) .. " sx=" .. tostring(TC.Settings:Get("native.shoulderX")) .. " vz=" .. tostring(TC.Settings:Get("native.verticalZ")))
  end
  if TC.state.lastError then table.insert(lines, "lastError=" .. tostring(TC.state.lastError)) end
  return lines
end

function TC:PrintStatus()
  local lines = TC:StatusLines()
  local i
  for i = 1, table.getn(lines) do TC:Print(lines[i]) end
end

function TC:PrintDiag()
  TC:Print("diagnostics (local only, no telemetry):")
  TC:PrintStatus()
  if TC.state.trace then
    TC:Print("trace (last entries):")
    TC:Print(TC:TraceDump())
  else
    TC:Print("trace is off (use /tc trace on).")
  end
end

function TC:HandleCommand(msg)
  msg = string.lower(string.gsub(tostring(msg or ""), "^%s+", ""))
  msg = string.gsub(msg, "%s+$", "")
  local _, _, c1, c2 = string.find(msg, "^(%S+)%s*(.*)$")
  local cmd = c1 and string.lower(c1) or ""
  local rest = c2 or ""

  if cmd == "" or cmd == "help" then
    TC:Print("commands: /tc panel | on | off | disable | reset | preset classic|actioncam|souls|comfort | swap | shake [0.1-1.0] | fov <45-130|off> | zoom <1-50|off> | saveini | status | diag | trace on|off | export | import <text>")
    return
  end
  if cmd == "panel" or cmd == "config" or cmd == "options" then
    if TC.UI and TC.UI.Toggle then TC.UI:Toggle() end
    return
  end
  if cmd == "on" then TC:SetEnabled(true); TC:Print("enabled."); return end
  if cmd == "off" then TC:SetEnabled(false); TC:Print("disabled. Camera restored."); return end
  if cmd == "disable" or cmd == "panic" then TC:EmergencyDisable(); return end
  if cmd == "reset" then TC:ResetAll(); return end
  if cmd == "status" then TC:PrintStatus(); return end
  if cmd == "diag" then TC:PrintDiag(); return end
  if cmd == "swap" then
    local sx = TC.Backend and TC.Backend:SwapShoulder()
    if sx then TC:Print("shoulder swapped -> " .. string.format("%.2f", sx))
    else TC:Print("swap requires TortoiseCamera.dll") end
    return
  end
  if cmd == "lock" then
    local st = TC.Backend and TC.Backend:ToggleLock()
    if st ~= nil then TC:Print("target lock: " .. (st and "|cff33ff99ON|r" or "OFF"))
    else TC:Print("target lock requires TortoiseCamera.dll") end
    return
  end
  if cmd == "fov" then
    if rest == "off" then
      TC.Settings:Set("native.fovOverride", false, true)
      if TC.Backend then TC.Backend:SetNative("fov_override", false) end
      TC:Print("FOV override OFF.")
      return
    end
    local n = tonumber(rest)
    if n then
      local v, ok = TC.Settings:Validate("native.baseFovDeg", n)
      if ok then
        TC.Settings:Set("native.baseFovDeg", v, true)
        TC.Settings:Set("native.fovOverride", true, true)
        if TC.Backend then TC.Backend:SetNative("base_fov_deg", v); TC.Backend:SetNative("fov_override", true) end
        TC:Print("FOV set to " .. string.format("%.1f", v) .. " deg (requires TortoiseCamera.dll).")
        return
      end
    end
    TC:Print("usage: /tc fov <45-130|off>")
    return
  end
  if cmd == "zoom" then
    if rest == "off" then
      if TC.Backend then TC.Backend:SetNative("zoom_active", false) end
      TC:Print("exact zoom override OFF.")
      return
    end
    local n = tonumber(rest)
    if n and n >= 1 and n <= 50 then
      if TC.Backend and TC.Backend.caps.nativeDll then
        TC.Backend:Apply("exactZoom", n)
        TC:Print("exact zoom target: " .. string.format("%.1f", n))
      else
        TC:Print("exact zoom requires TortoiseCamera.dll")
      end
      return
    end
    TC:Print("usage: /tc zoom <1-50|off>")
    return
  end
  if cmd == "saveini" then
    if TC.Backend and TC.Backend:SaveIni() then TC:Print("saved settings to TortoiseCamera.ini.")
    else TC:Print("saveini requires TortoiseCamera.dll.") end
    return
  end
  if cmd == "shake" then
    local n = tonumber(rest) or 0.65
    local t = TC.Backend and TC.Backend:TriggerShake(n)
    if t then TC:Print("hit shake triggered (trauma=" .. string.format("%.2f", t) .. ")")
    else TC:Print("shake skipped (requires TortoiseCamera.dll, shake enabled, reduced motion off)") end
    return
  end
  if cmd == "trace" then
    if rest == "on" then TC.state.trace = true; TC:Print("trace on.")
    elseif rest == "off" then TC.state.trace = false; TC:Print("trace off.")
    else TC:Print("usage: /tc trace on|off") end
    return
  end
  if cmd == "preset" then
    if rest == "" then TC:Print("presets: classic | actioncam | souls | comfort"); return end
    local ok, err = TC.Settings:ApplyPreset(rest)
    if ok then TC:Print("preset applied: " .. rest) else TC:Print("preset error: " .. tostring(err)) end
    return
  end
  if cmd == "export" then TC:Print("export: " .. tostring(TC.Settings:Export())); return end
  if cmd == "import" then
    local ok, err = TC.Settings:Import(rest)
    if ok then TC:Print("imported " .. tostring(err) .. " setting(s).") else TC:Print("import rejected: " .. tostring(err)) end
    return
  end
  TC:Print("unknown command '" .. cmd .. "'. Try /tc help.")
end

local boot = CreateFrame("Frame", "TortoiseCameraBootFrame", UIParent)
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function()
  TC:Safe("OnEvent", TC.OnEvent, TC, event, arg1)
end)

local ev = CreateFrame("Frame", "TortoiseCameraEventFrame", UIParent)
ev:RegisterEvent("VARIABLES_LOADED")
ev:SetScript("OnEvent", function()
  TC:Safe("OnEvent", TC.OnEvent, TC, event, arg1)
end)
TC.state.eventFrame = ev

local ticker = CreateFrame("Frame", "TortoiseCameraTicker", UIParent)
ticker:SetScript("OnUpdate", function()
  TC:OnUpdate(arg1 or 0)
end)
TC.state.frame = ticker

SLASH_TORTOISECAMERA1 = "/tc"
SLASH_TORTOISECAMERA2 = "/tortoisecamera"
SlashCmdList["TORTOISECAMERA"] = function(msg)
  TC:Safe("HandleCommand", TC.HandleCommand, TC, msg)
end

BINDING_HEADER_TORTOISECAMERA = "TortoiseCamera"
BINDING_NAME_TORTOISECAMERA_TOGGLE = "Toggle TortoiseCamera on/off"
BINDING_NAME_TORTOISECAMERA_DISABLE = "Emergency disable (restore stock camera)"
BINDING_NAME_TORTOISECAMERA_PANEL = "Open settings panel"
BINDING_NAME_TORTOISECAMERA_SWAP = "Swap ActionCam shoulder side"
BINDING_NAME_TORTOISECAMERA_LOCK = "Toggle 3D target lock"

function TortoiseCamera_Toggle()
  if TC.state.enabled then TC:SetEnabled(false) else TC:SetEnabled(true) end
end

function TortoiseCamera_EmergencyDisable()
  TC:EmergencyDisable()
end

function TortoiseCamera_OpenPanel()
  if TC.UI and TC.UI.Toggle then TC.UI:Toggle() end
end

function TortoiseCamera_SwapShoulder()
  if TC.Backend then TC.Backend:SwapShoulder() end
end

function TortoiseCamera_ToggleLock()
  if TC.Backend then
    local st = TC.Backend:ToggleLock()
    if st ~= nil then TC:Print("target lock: " .. (st and "|cff33ff99ON|r" or "OFF")) end
  end
end
