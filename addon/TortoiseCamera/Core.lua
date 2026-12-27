-- TortoiseCamera Core.lua (R1, Lua 5.0 compatible, Interface 11200)
-- Namespace, lifecycle, event routing, slash commands, keybindings, diagnostics ring buffer.
-- No # operator, no goto, no table.unpack, no C_Timer, no hooksecurefunc, no modern Settings API.

if type(TortoiseCamera) ~= "table" then TortoiseCamera = {} end
local TC = TortoiseCamera

TC.VERSION = "0.1.0-r1"
TC.ADDON = "TortoiseCamera"
TC.SCHEMA_VERSION = 1

-- Runtime state (never persisted except where noted)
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

-- Safe call wrapper: never lets an error escape into the client's event handler.
-- Fixed arguments instead of Lua 5.1 '...' varargs (syntax error in Lua 5.0 / 1.12.1).
function TC:Safe(where, fn, a1, a2, a3, a4)
  local ok, err = pcall(fn, a1, a2, a3, a4)
  if not ok then
    TC:ReportError(where, err)
  end
  return ok, err
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------
function TC:Initialize()
  if TC.state.initialized then return end
  TC.state.initialized = true
  if TC.Settings and TC.Settings.Load then TC.Settings:Load() end
  if TC.Backend and TC.Backend.Discover then TC.Backend:Discover() end
  if TC.Engine and TC.Engine.Reset then TC.Engine:Reset() end
  TC.state.enabled = TC.Settings and TC.Settings:Get("enabled") or false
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
    "VARIABLES_LOADED",
  }
  local i
  for i = 1, table.getn(events) do
    f:RegisterEvent(events[i])
  end
end

function TC:OnEvent(event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 == TC.ADDON then
      TC:Safe("Initialize", TC.Initialize, TC)
    end
    return
  end
  if event == "VARIABLES_LOADED" then
    if not TC.state.initialized then TC:Safe("Initialize", TC.Initialize, TC) end
    return
  end
  if event == "PLAYER_ENTERING_WORLD" then
    TC.state.loaded = true
    TC.state.loadingUntil = (GetTime() or 0) + 2.0
    TC:Trace("PLAYER_ENTERING_WORLD")
    if TC.Engine and TC.Engine.OnWorldEnter then TC:Safe("Engine.OnWorldEnter", TC.Engine.OnWorldEnter, TC.Engine) end
    return
  end
  if event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" then
    TC:Trace(event)
    TC:Safe("restore", TC.RestoreOwned, TC)
    return
  end
  if event == "PLAYER_LOGIN" then
    TC.state.loaded = true
    TC:Trace("PLAYER_LOGIN")
    return
  end
  if event == "PLAYER_REGEN_DISABLED" then
    if TC.Engine and TC.Engine.SetContextFlag then TC.Engine:SetContextFlag("inCombat", true) end
    return
  end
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

---------------------------------------------------------------------------
-- Master enable / disable (emergency reset restores owned camera changes)
---------------------------------------------------------------------------
function TC:SetEnabled(flag)
  flag = flag and true or false
  if flag then
    TC.state.emergencyDisabled = false
  end
  TC.state.enabled = flag
  if TC.Settings and TC.Settings.Set then TC.Settings:Set("enabled", flag, true) end
  if not flag then
    TC:RestoreOwned()
  end
  TC:Trace("enabled=" .. tostring(flag))
end

function TC:EmergencyDisable()
  TC.state.emergencyDisabled = true
  TC.state.enabled = false
  if TC.Settings and TC.Settings.Set then TC.Settings:Set("enabled", false, true) end
  TC:RestoreOwned()
  TC:Trace("emergency disable")
  TC:Print("disabled (emergency). Camera restored to stock.")
end

function TC:ResetAll()
  TC:RestoreOwned()
  if TC.Settings and TC.Settings.ResetAll then TC.Settings:ResetAll() end
  TC.state.enabled = false
  TC.state.emergencyDisabled = false
  if TC.Engine and TC.Engine.Reset then TC.Engine:Reset() end
  TC:Trace("reset all")
  TC:Print("reset to Classic (stock defaults).")
end

---------------------------------------------------------------------------
-- Status / diagnostics
---------------------------------------------------------------------------
function TC:StatusLines()
  local lines = {}
  table.insert(lines, "TortoiseCamera " .. TC.VERSION .. " | enabled=" .. tostring(TC.state.enabled))
  if TC.Backend and TC.Backend.Describe then
    local b = TC.Backend:Describe()
    local i
    for i = 1, table.getn(b) do table.insert(lines, b[i]) end
  end
  if TC.Settings and TC.Settings.Get then
    table.insert(lines, "preset=" .. tostring(TC.Settings:Get("preset")) .. " backend=" .. tostring(TC.Settings:Get("backend")))
    table.insert(lines, "zoom.step=" .. tostring(TC.Settings:Get("zoom.step")) .. " zoom.smoothTauSec=" .. tostring(TC.Settings:Get("zoom.smoothTauSec")))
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

---------------------------------------------------------------------------
-- Slash command handler
---------------------------------------------------------------------------
function TC:HandleCommand(msg)
  msg = string.lower(string.gsub(tostring(msg or ""), "^%s+", ""))
  msg = string.gsub(msg, "%s+$", "")
  local _, _, c1, c2 = string.find(msg, "^(%S+)%s*(.*)$")
  local cmd = c1 and string.lower(c1) or ""
  local rest = c2 or ""

  if cmd == "" or cmd == "help" then
    TC:Print("commands: /tc panel | on | off | disable | reset | status | diag | trace on|off | preset classic | export | import <text>")
    return
  end
  if cmd == "panel" or cmd == "config" or cmd == "options" then
    if TC.UI and TC.UI.Toggle then TC.UI:Toggle() end
    return
  end
  if cmd == "on" then
    TC:SetEnabled(true); TC:Print("enabled. Defaults are stock behaviour; change settings in /tc panel."); return
  end
  if cmd == "off" then
    TC:SetEnabled(false); TC:Print("disabled. Camera restored."); return
  end
  if cmd == "disable" or cmd == "panic" then
    TC:EmergencyDisable(); return
  end
  if cmd == "reset" then
    TC:ResetAll(); return
  end
  if cmd == "status" then
    TC:PrintStatus(); return
  end
  if cmd == "diag" then
    TC:PrintDiag(); return
  end
  if cmd == "trace" then
    if rest == "on" then TC.state.trace = true; TC:Print("trace on (in-memory ring buffer only).")
    elseif rest == "off" then TC.state.trace = false; TC:Print("trace off.")
    else TC:Print("usage: /tc trace on|off") end
    return
  end
  if cmd == "preset" then
    if rest == "" then TC:Print("available preset: classic"); return end
    local ok, err = TC.Settings:ApplyPreset(rest)
    if ok then TC:Print("preset applied: " .. rest) else TC:Print("preset not available: " .. tostring(err)) end
    return
  end
  if cmd == "export" then
    TC:Print("export: " .. tostring(TC.Settings:Export()))
    return
  end
  if cmd == "import" then
    local ok, err = TC.Settings:Import(rest)
    if ok then TC:Print("imported " .. tostring(err) .. " setting(s).") else TC:Print("import rejected: " .. tostring(err)) end
    return
  end
  TC:Print("unknown command '" .. cmd .. "'. Try /tc help.")
end

---------------------------------------------------------------------------
-- Bootstrap frames
---------------------------------------------------------------------------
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

-- Keybindings (registered in Bindings.xml; default unbound)
BINDING_HEADER_TORTOISECAMERA = "TortoiseCamera"
BINDING_NAME_TORTOISECAMERA_TOGGLE = "Toggle TortoiseCamera on/off"
BINDING_NAME_TORTOISECAMERA_DISABLE = "Emergency disable (restore stock camera)"
BINDING_NAME_TORTOISECAMERA_PANEL = "Open settings panel"

function TortoiseCamera_Toggle()
  if TC.state.enabled then TC:SetEnabled(false) else TC:SetEnabled(true) end
end

function TortoiseCamera_EmergencyDisable()
  TC:EmergencyDisable()
end

function TortoiseCamera_OpenPanel()
  if TC.UI and TC.UI.Toggle then TC.UI:Toggle() end
end
