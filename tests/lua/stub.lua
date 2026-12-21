-- Minimal WoW client stub so DadPugs loads and runs under plain luajit.
-- Only what the addon touches. Frames are inert objects that record a few properties.

local S = {
  printed = {},
  chat = {},            -- every C_ChatInfo.SendChatMessage: { msg, chatType }
  readyChecks = 0,
  countdowns = {},
  raidTargets = {},     -- every SetRaidTarget: { unit, index }
  macros = {},          -- account macros, in order: { name, icon, body }
  combat = false,
  instance = { name = "Stormwind City", type = "none", id = 0 },
  group = { raid = false, group = false, leader = false, assist = false, everyone = false },
  units = {},           -- [unit] = { name }
  stateDrivers = {},    -- [frame] = condition
  ej = nil,             -- { tiers = { { raids = { { id, name, encounters = { { name, id, image } } } } } } }
  ejTier = 1,
  ejInstance = nil,
}
STUB = S

Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }

function InCombatLockdown() return S.combat end
function GetInstanceInfo()
  local i = S.instance
  -- name, instanceType, difficultyID, difficultyName, maxPlayers, dynamicDifficulty, isDynamic, instanceID
  return i.name, i.type, 0, "", 10, 0, false, i.id
end
function IsInRaid() return S.group.raid end
function IsInGroup() return S.group.group or S.group.raid end
function UnitIsGroupLeader(unit) return unit == "player" and S.group.leader end
function UnitIsGroupAssistant(unit) return unit == "player" and S.group.assist end
function IsEveryoneAssistant() return S.group.everyone end
function UnitExists(unit) return S.units[unit] ~= nil end
function UnitName(unit) if S.units[unit] then return S.units[unit].name end end
-- Protected on Forever (ADDON_ACTION_FORBIDDEN from addon code, seen in game 2026-12-21).
-- Only the secure button emulation below may set icons or place markers.
function SetRaidTarget() error("ADDON_ACTION_FORBIDDEN: AddOn tried to call the protected function 'SetRaidTarget()'") end
function PlaceRaidMarker() error("ADDON_ACTION_FORBIDDEN: PlaceRaidMarker") end
function ClearRaidMarker() error("ADDON_ACTION_FORBIDDEN: ClearRaidMarker") end
S.worldMarkers = {}   -- every secure worldmarker action: { action, marker }

C_ChatInfo = { SendChatMessage = function(msg, chatType) table.insert(S.chat, { msg, chatType }) end }
C_PartyInfo = {
  DoReadyCheck = function() S.readyChecks = S.readyChecks + 1 end,
  DoCountdown = function(n) table.insert(S.countdowns, n) end,
}

-- Macros: account macros only (index 1..120), the way the addon uses them.
function GetNumMacros() return #S.macros, 0 end
function GetMacroIndexByName(name)
  for i, m in ipairs(S.macros) do if m.name == name then return i end end
  return 0
end
function CreateMacro(name, icon, body, perCharacter)
  assert(type(icon) == "number", "macro icon must be a fileID")
  assert(perCharacter == nil, "macros must be account-wide")
  assert(#name <= 16, "macro name over 16: " .. name)
  assert(#body <= 255, "macro body over 255: " .. name)
  assert(not S.combat, "CreateMacro in combat")
  table.insert(S.macros, { name = name, icon = icon, body = body })
  return #S.macros
end
function EditMacro(i, name, icon, body)
  assert(not S.combat, "EditMacro in combat")
  local m = S.macros[i]
  S.macros[i] = { name = name or m.name, icon = icon or m.icon, body = body or m.body }
  return i
end

-- Encounter Journal.
local function ejRaids() return S.ej and S.ej.tiers[S.ejTier] and S.ej.tiers[S.ejTier].raids or {} end
function EJ_GetNumTiers() return S.ej and #S.ej.tiers or 0 end
function EJ_GetCurrentTier() return S.ejTier end
function EJ_SelectTier(t) S.ejTier = t end
function EJ_GetInstanceByIndex(i, isRaid)
  local r = isRaid and ejRaids()[i]
  if r then return r.id, r.name end
end
function EJ_SelectInstance(id) S.ejInstance = id end
local function ejEncounters(instanceID)
  for _, tier in ipairs(S.ej and S.ej.tiers or {}) do
    for _, r in ipairs(tier.raids) do if r.id == instanceID then return r.encounters end end
  end
  return {}
end
function EJ_GetEncounterInfoByIndex(j, instanceID)
  local e = ejEncounters(instanceID or S.ejInstance)[j]
  if e then return e.name, "", e.id end
end
function EJ_GetCreatureInfo(i, encounterID)
  for _, tier in ipairs(S.ej and S.ej.tiers or {}) do
    for _, r in ipairs(tier.raids) do
      for _, e in ipairs(r.encounters) do
        if e.id == encounterID and i == 1 then return 1, e.name, "", 0, e.image end
      end
    end
  end
end

function RegisterStateDriver(frame, attr, cond) S.stateDrivers[frame] = cond end
function UnregisterStateDriver(frame) S.stateDrivers[frame] = nil end

-- ---------------------------------------------------------------- frames

local Widget = {}
Widget.__index = function(self, k)
  local v = rawget(Widget, k)
  if v ~= nil then return v end
  return function() return self end
end
function Widget:Show()
  if rawget(self, "_secure") and S.combat then error("ADDON_ACTION_BLOCKED: Show on a secure frame in combat") end
  rawset(self, "_shown", true)
  local s = rawget(self, "_scripts").OnShow if s then s(self) end
end
function Widget:Hide()
  if rawget(self, "_secure") and S.combat then error("ADDON_ACTION_BLOCKED: Hide on a secure frame in combat") end
  local was = rawget(self, "_shown")
  rawset(self, "_shown", false)
  local s = rawget(self, "_scripts").OnHide if s and was then s(self) end
end
function Widget:IsShown() return rawget(self, "_shown") == true end
function Widget:SetText(t)
  rawset(self, "_text", t)
  local s = rawget(self, "_scripts").OnTextChanged if s then s(self, false) end
end
function Widget:GetText() return rawget(self, "_text") end
function Widget:HasFocus() return rawget(self, "_focus") == true end
function Widget:SetFocus() rawset(self, "_focus", true) end
function Widget:ClearFocus() rawset(self, "_focus", false) end
function Widget:GetPoint() return "CENTER", nil, "CENTER", 10, 60 end
function Widget:GetLeft() return 400 end
function Widget:GetBottom() return 300 end
function Widget:SetScript(name, fn) rawget(self, "_scripts")[name] = fn end
function Widget:GetScript(name) return rawget(self, "_scripts")[name] end
function Widget:RegisterEvent(name) rawget(self, "_events")[name] = true end
function Widget:UnregisterEvent(name) rawget(self, "_events")[name] = nil end
function Widget:SetColorTexture(r, g, b, a) rawset(self, "_color", { r, g, b, a }) end
function Widget:SetTexture(t) rawset(self, "_tex", t) end
function Widget:GetTexture() return rawget(self, "_tex") end
function Widget:SetTexCoord(...) rawset(self, "_coord", { ... }) end
function Widget:SetTextColor(r, g, b, a) rawset(self, "_tc", { r, g, b, a }) end
function Widget:SetEnabled(v) rawset(self, "_enabled", v and true or false) end
function Widget:IsEnabled() return rawget(self, "_enabled") ~= false end
function Widget:IsPlaying() return rawget(self, "_playing") == true end
function Widget:Play() rawset(self, "_playing", true) end
function Widget:Stop() rawset(self, "_playing", false) end
function Widget:SetAttribute(k, v) rawget(self, "_attr")[k] = v end
function Widget:GetAttribute(k) return rawget(self, "_attr")[k] end
function Widget:SetPoint(point, rel, ...)
  if rawget(self, "_secure") and S.combat then error("ADDON_ACTION_BLOCKED: SetPoint on a secure frame in combat") end
  -- Seen in game 2026-12-21: "Cannot anchor protected frames to regions".
  if rawget(self, "_secure") and type(rel) == "table" then
    local k = rawget(rel, "_kind")
    if k == "FontString" or k == "Texture" then error("Action[SetPoint] failed because[Cannot anchor protected frames to regions]") end
  end
  rawset(self, "_point", { point, rel, ... })
end
function Widget:SetHeight(h)
  if rawget(self, "_secure") and S.combat then error("ADDON_ACTION_BLOCKED: SetHeight on a protected frame in combat") end
  rawset(self, "_h", h)
end
function Widget:HookScript(name, fn)
  local hooks = rawget(self, "_hooks")
  hooks[name] = hooks[name] or {}
  table.insert(hooks[name], fn)
end
local function newWidget(kind)
  return setmetatable({ _kind = kind, _scripts = {}, _events = {}, _attr = {}, _hooks = {} }, Widget)
end
function Widget:CreateFontString() return newWidget("FontString") end
function Widget:CreateTexture() return newWidget("Texture") end
function Widget:CreateAnimationGroup() return newWidget("AnimationGroup") end
function Widget:CreateAnimation() return newWidget("Animation") end

S.frames = {}
function CreateFrame(kind, name, parent, template)
  if template == "SecureActionButtonTemplate" and S.combat then error("ADDON_ACTION_BLOCKED: secure frame created in combat") end
  local f = newWidget(kind)
  rawset(f, "_template", template)
  rawset(f, "_parent", parent)
  if template == "SecureActionButtonTemplate" then
    rawset(f, "_secure", true)
    -- A frame with a protected child is protected too: no Show/Hide/SetPoint in combat.
    if parent and parent ~= UIParent then rawset(parent, "_secure", true) end
  end
  table.insert(S.frames, f)
  if name then _G[name] = f end
  return f
end
UIParent = newWidget("Frame")
GameTooltip = newWidget("GameTooltip")
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) table.insert(S.printed, msg) end }
SlashCmdList = {}
UISpecialFrames = {}

-- Fire an event at every frame that registered it.
function S.fire(event, ...)
  for _, f in ipairs(S.frames) do
    if f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
  end
end

-- The parts of SECURE_ACTIONS (Blizzard_FrameXMLBase/SecureTemplates.lua) the addon uses.
-- Attributes with a "2" suffix apply to the right button, as SecureButton_GetModifiedAttribute does.
local function attr(b, name, button)
  local v = button == "RightButton" and b._attr[name .. "2"] or nil
  if v == nil then v = b._attr[name] end
  return v
end
local function secureClick(b, button)
  local kind = attr(b, "type", button)
  local action = attr(b, "action", button)
  local marker = tonumber(attr(b, "marker", button))
  if kind == "worldmarker" then
    table.insert(S.worldMarkers, { action or "toggle", marker })
  elseif kind == "raidtarget" then
    local unit = attr(b, "unit", button) or "target"
    if not S.units[unit] then return end
    if action == "clear" then table.insert(S.raidTargets, { unit, 0 })
    else table.insert(S.raidTargets, { unit, marker or 1 }) end
  end
end

function S.click(b, button)
  button = button or "LeftButton"
  if b._secure and b._template == "SecureActionButtonTemplate" then
    assert(b._scripts.OnClick == nil, "never replace a secure button's OnClick (use HookScript)")
    secureClick(b, button)
  else
    b._scripts.OnClick(b, button)
  end
  for _, h in ipairs(b._hooks.OnClick or {}) do h(b, button) end
end
function S.type(editbox, text)
  rawset(editbox, "_text", text)
  editbox._scripts.OnTextChanged(editbox, true)
end
function S.printedText() return table.concat(S.printed, "\n") end

return S
