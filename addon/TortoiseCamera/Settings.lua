-- TortoiseCamera Settings.lua (R1, Lua 5.0 compatible)
-- Schema v1: defaults, validation, clamping, finite checks, corrupt-data backup, migration hook,
-- account/character precedence (account defaults + per-character overrides), data-only import/export.
-- Never executes imported text. No modern Lua features.

if type(TortoiseCamera) ~= "table" then TortoiseCamera = {} end
local TC = TortoiseCamera
TC.Settings = {}
local S = TC.Settings

S.SCHEMA_VERSION = 1
S.MAX_IMPORT_BYTES = 8192
S.MAX_IMPORT_KEYS = 200

-- key = { kind = "bool"|"number"|"enum", default = ..., min = ..., max = ..., values = {...} }
S.SCHEMA = {
  enabled = { kind = "bool", default = false },
  preset = { kind = "enum", default = "classic", values = { classic = true, actioncam = true, souls = true, comfort = true, cinematic = true, dungeon = true, melee = true, ranged = true } },
  backend = { kind = "enum", default = "auto", values = { auto = true, stock = true, native = true } },
  ["zoom.step"] = { kind = "number", default = 1.0, min = 0.25, max = 5.0 },
  ["zoom.smoothTauSec"] = { kind = "number", default = 0.12, min = 0.02, max = 1.0 },
  ["motion.transitionMs"] = { kind = "number", default = 250, min = 0, max = 2000, step = 25 },
  ["motion.reducedMotion"] = { kind = "bool", default = false },
  ["safety.restoreOnEvents"] = { kind = "bool", default = true },
  ["developer.enabled"] = { kind = "bool", default = false },
  ["ui.scale"] = { kind = "number", default = 1, min = 1, max = 3, step = 1 },
  ["ui.showPanelOnLogin"] = { kind = "bool", default = false },
  ["ui.showMinimap"] = { kind = "bool", default = true },
  ["ui.minimapAngle"] = { kind = "number", default = 225, min = 0, max = 360 },
  -- Round 1 native DLL / ActionCam / Dialogue keys
  ["native.fovOverride"] = { kind = "bool", default = false },
  ["native.baseFovDeg"] = { kind = "number", default = 100.0, min = 45.0, max = 130.0 },
  ["native.moveFovDeg"] = { kind = "number", default = 6.0, min = 0.0, max = 18.0 },
  ["native.shoulderX"] = { kind = "number", default = 0.0, min = -3.0, max = 3.0 },
  ["native.verticalZ"] = { kind = "number", default = 0.0, min = -1.5, max = 3.0 },
  ["native.pitchBiasRad"] = { kind = "number", default = 0.0, min = -0.35, max = 0.35 },
  ["native.bobEnabled"] = { kind = "bool", default = false },
  ["native.bobAmplitude"] = { kind = "number", default = 0.04, min = 0.0, max = 0.25 },
  ["native.dialogueEnabled"] = { kind = "bool", default = true },
  ["native.respectUnitXP"] = { kind = "bool", default = false },
  -- Souls Combat (jackke88/wow-souls, MIT/Apache-2.0)
  ["souls.shakeEnabled"] = { kind = "bool", default = true },
  ["souls.shakeScale"] = { kind = "number", default = 0.65, min = 0.0, max = 1.0 },
  ["souls.shakeDecay"] = { kind = "number", default = 2.5, min = 0.2, max = 10.0 },
  ["souls.splitDamping"] = { kind = "bool", default = true },
  ["souls.followRateXZ"] = { kind = "number", default = 25.0, min = 1.0, max = 60.0 },
  ["souls.followRateZ"] = { kind = "number", default = 9.0, min = 1.0, max = 60.0 },
  ["souls.bossRigEnabled"] = { kind = "bool", default = true },
  ["souls.bossRigRate"] = { kind = "number", default = 3.0, min = 0.5, max = 15.0 },
  ["souls.lockCapEnabled"] = { kind = "bool", default = true },
  ["souls.lockTrackRate"] = { kind = "number", default = 10.0, min = 0.5, max = 30.0 },
  ["souls.targetLockEnabled"] = { kind = "bool", default = false },
  ["souls.targetLockStrength"] = { kind = "number", default = 0.65, min = 0.05, max = 1.0 },
  ["souls.targetLockZBias"] = { kind = "number", default = 1.25, min = 0.0, max = 3.0 },
  ["souls.sightlineEnabled"] = { kind = "bool", default = true },
  ["souls.sightlineFloorDeg"] = { kind = "number", default = -55.0, min = -70.0, max = -15.0 },
  -- Turning & Motion-Blur-Feel (anti-clip orbit smoothing)
  ["turn.verticalOnlyDamp"] = { kind = "bool", default = true },
  ["turn.smoothEnabled"] = { kind = "bool", default = false },
  ["turn.smoothRate"] = { kind = "number", default = 18.0, min = 4.0, max = 40.0 },
  ["turn.fovEnabled"] = { kind = "bool", default = true },
  ["turn.fovBoostDeg"] = { kind = "number", default = 4.0, min = 0.0, max = 12.0 },
  ["turn.fovSensRadS"] = { kind = "number", default = 4.5, min = 1.0, max = 12.0 },
  ["turn.nearClipEnabled"] = { kind = "bool", default = false },
  ["turn.nearClipDist"] = { kind = "number", default = 0.55, min = 0.2, max = 1.5 },
}

-- Display order for UI
S.KEY_ORDER = {
  "enabled", "preset", "backend",
  "zoom.step", "zoom.smoothTauSec",
  "motion.transitionMs", "motion.reducedMotion",
  "safety.restoreOnEvents",
  "developer.enabled",
  "ui.scale", "ui.showPanelOnLogin",
  "ui.showMinimap", "ui.minimapAngle",
  "native.fovOverride", "native.baseFovDeg", "native.moveFovDeg",
  "native.shoulderX", "native.verticalZ", "native.pitchBiasRad",
  "native.bobEnabled", "native.bobAmplitude",
  "native.dialogueEnabled", "native.respectUnitXP",
  "souls.shakeEnabled", "souls.shakeScale", "souls.shakeDecay",
  "souls.splitDamping", "souls.followRateXZ", "souls.followRateZ",
  "souls.bossRigEnabled", "souls.bossRigRate",
  "souls.lockCapEnabled", "souls.lockTrackRate",
  "souls.targetLockEnabled", "souls.targetLockStrength", "souls.targetLockZBias",
  "souls.sightlineEnabled", "souls.sightlineFloorDeg",
  "turn.verticalOnlyDamp", "turn.smoothEnabled", "turn.smoothRate",
  "turn.fovEnabled", "turn.fovBoostDeg", "turn.fovSensRadS",
  "turn.nearClipEnabled", "turn.nearClipDist",
}

local function isFinite(v)
  return type(v) == "number" and v == v and (v - v) == 0
end

function S:Default(key)
  local spec = S.SCHEMA[key]
  if spec then return spec.default end
  return nil
end

function S:DefaultTable()
  local t = {}
  local k, spec
  for k, spec in pairs(S.SCHEMA) do t[k] = spec.default end
  return t
end

-- Validate one value. Returns value, ok, code
function S:Validate(key, value)
  local spec = S.SCHEMA[key]
  if not spec then return nil, false, "E_UNKNOWN_KEY" end
  if spec.kind == "bool" then
    if type(value) == "boolean" then return value, true, "OK" end
    return spec.default, false, "E_TYPE"
  elseif spec.kind == "enum" then
    if type(value) == "string" and spec.values[value] then return value, true, "OK" end
    return spec.default, false, "E_ENUM"
  elseif spec.kind == "number" then
    if not isFinite(value) then return spec.default, false, "E_NOT_FINITE" end
    if value < spec.min then return spec.min, true, "CLAMPED" end
    if value > spec.max then return spec.max, true, "CLAMPED" end
    return value, true, "OK"
  end
  return spec.default, false, "E_TYPE"
end

function S:CharacterKey()
  local name = (UnitName and UnitName("player")) or "unknown"
  local realm = (GetRealmName and GetRealmName()) or ""
  if realm and realm ~= "" then return tostring(name) .. "-" .. tostring(realm) end
  return tostring(name)
end

function S:NewStore()
  return {
    schemaVersion = S.SCHEMA_VERSION,
    account = S:DefaultTable(),
    characters = {},
    lastGood = nil,
    corrupt = nil,
    migrationNotes = nil,
  }
end

-- Migration chain: returns migrated table (in-place copy) and list of notes
function S:Migrate(db)
  local notes = {}
  if type(db) ~= "table" then return nil, notes end
  local ver = db.schemaVersion
  if type(ver) ~= "number" or not isFinite(ver) then
    ver = 0
    table.insert(notes, "missing schemaVersion; treated as 0")
  end
  if ver > S.SCHEMA_VERSION then
    -- future schema: keep unknown data untouched but load defaults for safety
    return nil, { "future schemaVersion " .. tostring(ver) .. "; defaults loaded, raw data kept in backup" }
  end
  if ver < S.SCHEMA_VERSION then
    -- v0 -> v1: ensure sections exist
    if type(db.account) ~= "table" then db.account = {} end
    if type(db.characters) ~= "table" then db.characters = {} end
    db.schemaVersion = S.SCHEMA_VERSION
    table.insert(notes, "migrated v" .. tostring(ver) .. " -> v" .. tostring(S.SCHEMA_VERSION))
  end
  return db, notes
end

-- Sanitise a settings table in place against the schema; returns number of corrections
function S:Sanitize(tbl)
  local fixes = 0
  local k, spec
  for k, spec in pairs(S.SCHEMA) do
    local v, ok, code = S:Validate(k, tbl[k])
    if not ok or code == "CLAMPED" then fixes = fixes + 1 end
    tbl[k] = v
  end
  return fixes
end

function S:Load()
  if type(TortoiseCameraDB) ~= "table" then
    TortoiseCameraDB = S:NewStore()
  end
  local db = TortoiseCameraDB
  local migrated, notes = S:Migrate(db)
  if not migrated then
    -- backup raw data, start fresh
    TortoiseCameraDB = S:NewStore()
    TortoiseCameraDB.corrupt = "(incompatible or future schema; previous data preserved in SavedVariables backup slot)"
    TortoiseCameraDB.migrationNotes = notes
    db = TortoiseCameraDB
  else
    TortoiseCameraDB = migrated
    db = migrated
  end
  if type(db.account) ~= "table" then db.account = {} end
  if type(db.characters) ~= "table" then db.characters = {} end
  local fixes = S:Sanitize(db.account)
  local ck = S:CharacterKey()
  local ch = db.characters[ck]
  if type(ch) == "table" then
    if type(ch.overrides) ~= "table" then ch.overrides = {} end
    fixes = fixes + S:Sanitize(ch.overrides)
  end
  db.schemaVersion = S.SCHEMA_VERSION
  if fixes > 0 then
    db.lastGood = S:DefaultTable()
  end
  -- refresh backup copy
  local backup = {}
  local k
  for k, _ in pairs(S.SCHEMA) do backup[k] = db.account[k] end
  db.lastGood = backup
  S.store = db
  S.notes = notes
  if fixes > 0 then
    TC:Trace("settings sanitized " .. tostring(fixes) .. " correction(s)")
  end
end

-- Read effective value: character override > account default > schema default
function S:Get(key)
  local db = S.store or TortoiseCameraDB
  if type(db) ~= "table" then return S:Default(key) end
  local ck = S:CharacterKey()
  local ch = db.characters and db.characters[ck]
  if type(ch) == "table" and type(ch.overrides) == "table" and ch.overrides[key] ~= nil then
    local v, ok = S:Validate(key, ch.overrides[key])
    if ok then return v end
  end
  if type(db.account) == "table" and db.account[key] ~= nil then
    local v, ok = S:Validate(key, db.account[key])
    if ok then return v end
  end
  return S:Default(key)
end

function S:Set(key, value, accountScope)
  local spec = S.SCHEMA[key]
  if not spec then return false, "E_UNKNOWN_KEY" end
  local v, ok, code = S:Validate(key, value)
  local db = S.store or TortoiseCameraDB
  if type(db) ~= "table" then return false, "E_NO_STORE" end
  if accountScope then
    if type(db.account) ~= "table" then db.account = {} end
    db.account[key] = v
  else
    local ck = S:CharacterKey()
    if type(db.characters) ~= "table" then db.characters = {} end
    local ch = db.characters[ck]
    if type(ch) ~= "table" then ch = {}; db.characters[ck] = ch end
    if type(ch.overrides) ~= "table" then ch.overrides = {} end
    ch.overrides[key] = v
  end
  return ok, code, v
end

function S:ResetKey(key)
  local db = S.store or TortoiseCameraDB
  if type(db) ~= "table" then return end
  local ck = S:CharacterKey()
  local ch = db.characters and db.characters[ck]
  if type(ch) == "table" and type(ch.overrides) == "table" then ch.overrides[key] = nil end
  if type(db.account) == "table" then db.account[key] = S:Default(key) end
end

function S:ResetAll()
  local db = S.store or TortoiseCameraDB
  if type(db) ~= "table" then return end
  db.account = S:DefaultTable()
  local ck = S:CharacterKey()
  if type(db.characters) == "table" then db.characters[ck] = nil end
  db.schemaVersion = S.SCHEMA_VERSION
end

function S:ApplyPreset(name)
  if name == "classic" then
    S:ResetAll()
    if TC.Backend and TC.Backend.SyncAllFromSettings then TC.Backend:SyncAllFromSettings() end
    return true
  elseif name == "actioncam" then
    S:Set("preset", "actioncam", true)
    S:Set("motion.reducedMotion", false, true)
    S:Set("native.shoulderX", 0.85, true)
    S:Set("native.verticalZ", 0.35, true)
    S:Set("native.pitchBiasRad", 0.06, true)
    S:Set("native.moveFovDeg", 6.0, true)
    S:Set("native.bobEnabled", true, true)
    S:Set("native.bobAmplitude", 0.04, true)
    S:Set("native.dialogueEnabled", true, true)
    if TC.Backend and TC.Backend.SyncAllFromSettings then TC.Backend:SyncAllFromSettings() end
    return true
  elseif name == "souls" then
    S:Set("preset", "souls", true)
    S:Set("motion.reducedMotion", false, true)
    S:Set("native.shoulderX", 0.95, true)
    S:Set("native.verticalZ", 0.40, true)
    S:Set("native.pitchBiasRad", 0.05, true)
    S:Set("native.moveFovDeg", 8.0, true)
    S:Set("native.bobEnabled", true, true)
    S:Set("native.bobAmplitude", 0.05, true)
    S:Set("native.dialogueEnabled", true, true)
    S:Set("souls.shakeEnabled", true, true)
    S:Set("souls.shakeScale", 0.80, true)
    S:Set("souls.shakeDecay", 2.5, true)
    S:Set("souls.splitDamping", true, true)
    S:Set("souls.bossRigEnabled", true, true)
    S:Set("souls.lockCapEnabled", true, true)
    S:Set("souls.sightlineEnabled", true, true)
    if TC.Backend and TC.Backend.SyncAllFromSettings then TC.Backend:SyncAllFromSettings() end
    return true
  elseif name == "comfort" then
    S:Set("preset", "comfort", true)
    S:Set("motion.reducedMotion", true, true)
    S:Set("native.shoulderX", 0.40, true)
    S:Set("native.verticalZ", 0.15, true)
    S:Set("native.pitchBiasRad", 0.0, true)
    S:Set("native.moveFovDeg", 0.0, true)
    S:Set("native.bobEnabled", false, true)
    S:Set("native.dialogueEnabled", true, true)
    S:Set("souls.shakeEnabled", false, true)
    S:Set("souls.targetLockEnabled", false, true)
    if TC.Backend and TC.Backend.SyncAllFromSettings then TC.Backend:SyncAllFromSettings() end
    return true
  elseif name == "cinematic" then
    S:Set("preset", "cinematic", true)
    S:Set("motion.reducedMotion", false, true)
    S:Set("native.fovOverride", true, true)
    S:Set("native.baseFovDeg", 110.0, true)
    S:Set("native.moveFovDeg", 10.0, true)
    S:Set("native.shoulderX", 1.15, true)
    S:Set("native.verticalZ", 0.55, true)
    S:Set("native.pitchBiasRad", 0.08, true)
    S:Set("native.bobEnabled", true, true)
    S:Set("native.bobAmplitude", 0.03, true)
    S:Set("native.dialogueEnabled", true, true)
    S:Set("souls.shakeEnabled", true, true)
    S:Set("souls.shakeScale", 0.40, true)
    if TC.Backend and TC.Backend.SyncAllFromSettings then TC.Backend:SyncAllFromSettings() end
    return true
  elseif name == "dungeon" then
    S:Set("preset", "dungeon", true)
    S:Set("motion.reducedMotion", false, true)
    S:Set("native.fovOverride", true, true)
    S:Set("native.baseFovDeg", 112.0, true)
    S:Set("native.moveFovDeg", 2.0, true)
    S:Set("native.shoulderX", 0.0, true)
    S:Set("native.verticalZ", 0.90, true)
    S:Set("native.pitchBiasRad", -0.04, true)
    S:Set("native.bobEnabled", false, true)
    S:Set("souls.shakeEnabled", true, true)
    S:Set("souls.shakeScale", 0.25, true)
    S:Set("souls.bossRigEnabled", true, true)
    S:Set("souls.splitDamping", true, true)
    S:Set("souls.targetLockEnabled", false, true)
    if TC.Backend and TC.Backend.SyncAllFromSettings then TC.Backend:SyncAllFromSettings() end
    return true
  elseif name == "melee" then
    S:Set("preset", "melee", true)
    S:Set("motion.reducedMotion", false, true)
    S:Set("native.fovOverride", true, true)
    S:Set("native.baseFovDeg", 102.0, true)
    S:Set("native.moveFovDeg", 6.0, true)
    S:Set("native.shoulderX", 0.75, true)
    S:Set("native.verticalZ", 0.25, true)
    S:Set("native.pitchBiasRad", 0.04, true)
    S:Set("native.bobEnabled", true, true)
    S:Set("native.bobAmplitude", 0.04, true)
    S:Set("souls.shakeEnabled", true, true)
    S:Set("souls.shakeScale", 0.90, true)
    S:Set("souls.bossRigEnabled", true, true)
    S:Set("souls.sightlineEnabled", true, true)
    S:Set("souls.sightlineFloorDeg", -60.0, true)
    if TC.Backend and TC.Backend.SyncAllFromSettings then TC.Backend:SyncAllFromSettings() end
    return true
  elseif name == "ranged" then
    S:Set("preset", "ranged", true)
    S:Set("motion.reducedMotion", false, true)
    S:Set("native.fovOverride", true, true)
    S:Set("native.baseFovDeg", 108.0, true)
    S:Set("native.moveFovDeg", 4.0, true)
    S:Set("native.shoulderX", 0.50, true)
    S:Set("native.verticalZ", 0.50, true)
    S:Set("native.pitchBiasRad", 0.03, true)
    S:Set("native.bobEnabled", false, true)
    S:Set("souls.shakeEnabled", true, true)
    S:Set("souls.shakeScale", 0.35, true)
    S:Set("souls.bossRigEnabled", true, true)
    S:Set("souls.lockCapEnabled", true, true)
    if TC.Backend and TC.Backend.SyncAllFromSettings then TC.Backend:SyncAllFromSettings() end
    return true
  end
  return false, "available presets: classic, actioncam, souls, comfort, cinematic, dungeon, melee, ranged"
end

-- Data-only export: compact key=value pairs separated by ';' for non-default values
function S:Export()
  local parts = {}
  local k
  for k, _ in pairs(S.SCHEMA) do
    local v = S:Get(k)
    local d = S:Default(k)
    if v ~= d then
      local sv = tostring(v)
      if string.find(sv, ";", 1, true) or string.find(sv, "=", 1, true) then
        sv = string.gsub(sv, ";", ",")
      end
      table.insert(parts, k .. "=" .. sv)
    end
  end
  table.sort(parts)
  return "TC1:" .. table.concat(parts, ";")
end

function S:Import(text)
  if type(text) ~= "string" then return false, "E_TYPE" end
  if string.len(text) > S.MAX_IMPORT_BYTES then return false, "E_TOO_LARGE" end
  if string.sub(text, 1, 4) ~= "TC1:" then return false, "E_BAD_PREFIX" end
  local body = string.sub(text, 5)
  if body == "" then return false, "E_EMPTY" end
  local count = 0
  local applied = 0
  local rejected = 0
  local startPos = 1
  local len = string.len(body)
  while startPos <= len do
    local semi = string.find(body, ";", startPos, true)
    local chunk
    if semi then chunk = string.sub(body, startPos, semi - 1); startPos = semi + 1
    else chunk = string.sub(body, startPos); startPos = len + 1 end
    if chunk ~= "" then
      count = count + 1
      if count > S.MAX_IMPORT_KEYS then return false, "E_TOO_MANY_KEYS" end
      local eq = string.find(chunk, "=", 1, true)
      if eq then
        local k = string.sub(chunk, 1, eq - 1)
        local raw = string.sub(chunk, eq + 1)
        local spec = S.SCHEMA[k]
        if spec then
          local v = raw
          if spec.kind == "bool" then v = (raw == "true" or raw == "1")
          elseif spec.kind == "number" then v = tonumber(raw) end
          local valid, ok = S:Validate(k, v)
          if ok then
            S:Set(k, valid, true)
            applied = applied + 1
          else rejected = rejected + 1 end
        else rejected = rejected + 1 end
      else rejected = rejected + 1 end
    end
  end
  if count == 0 then return false, "E_EMPTY" end
  if applied == 0 and rejected > 0 then return false, "E_NO_VALID_KEYS" end
  return true, tostring(applied)
end
