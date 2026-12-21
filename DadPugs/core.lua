-- DadPugs: saved variables, events and the /dadpugs command. Loaded last.
local ADDON, DP = ...
DP.state = { raid = nil, boss = nil }

local DEFAULTS = {
  version = 1,
  texts = {},        -- [bossKey] = edited raid text (nil = default)
  notes = {},        -- [bossKey] = leader notes (nil = default)
  kills = {},        -- [raidName] = { [bossKey] = true }
  selected = {},     -- [raidName] = bossKey
  instanceIDs = {},  -- [raidName] = instanceID, cached once seen
  encounterIDs = {}, -- [encounterID] = bossKey, learned from ENCOUNTER_START
  autoShow = true,
  lastRaid = nil,
  pos = nil,
  iconSource = "auto", -- "auto" = in-game portrait first, "bundled" = always the Method image
}

function DP.say(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffbd93f9DadPugs:|r " .. msg)
end

local function initDB()
  DadPugsDB = type(DadPugsDB) == "table" and DadPugsDB or {}
  for k, v in pairs(DEFAULTS) do
    if DadPugsDB[k] == nil then
      DadPugsDB[k] = type(v) == "table" and {} or v
    end
  end
  DP.db = DadPugsDB
end

-- Select a boss. why: "click", "encounter", "target", "kill", "load".
function DP.select(boss, why)
  local raid = DP.state.raid
  if not raid or not boss then return end
  DP.state.boss = boss
  DP.db.selected[raid.name] = boss.key
  if DP.ui then
    if why ~= "kill" then DP.ui.pulsePost(false) end
    DP.ui.refresh()
  end
end

local function setRaid(raid)
  if not raid then return end
  DP.state.raid = raid
  DP.db.lastRaid = raid.name
  local boss = DP.data.bossByKey(raid, DP.db.selected[raid.name])
  if not boss then boss = DP.detect.nextAlive(raid, #raid.bosses) or raid.bosses[1] end
  DP.state.boss = boss
end

-- Where are we? Inside a known raid that raid wins; outside, keep the last one used.
local function locate()
  local raid = DP.detect.currentRaid()
  if raid then
    local entering = DP.state.inRaidName ~= raid.name
    DP.state.inRaidName = raid.name
    if entering or DP.state.raid ~= raid then setRaid(raid) end
    if entering and DP.db.autoShow and DP.ui and (DP.chat.canWarn() or not IsInGroup()) then
      DP.ui.show()
    end
  else
    DP.state.inRaidName = nil
    if not DP.state.raid then
      setRaid(DP.data.raidByName(DP.db.lastRaid) or DP.data.RAIDS[1])
    end
  end
  if DP.ui then DP.ui.refresh() end
end

local handlers = {}

function handlers.ADDON_LOADED(name)
  if name ~= ADDON then return end
  initDB()
  setRaid(DP.data.raidByName(DP.db.lastRaid) or DP.data.RAIDS[1])
end

function handlers.PLAYER_LOGIN()
  if DP.ui then DP.ui.build() end
  locate()
end

function handlers.PLAYER_ENTERING_WORLD() locate() end
function handlers.ZONE_CHANGED_NEW_AREA() locate() end

function handlers.ENCOUNTER_START(encounterID, encounterName)
  DP.detect.onEncounterStart(encounterID, encounterName)
end

function handlers.ENCOUNTER_END(encounterID, encounterName, difficultyID, groupSize, success)
  DP.detect.onEncounterEnd(encounterID, encounterName, difficultyID, groupSize, success)
end

function handlers.PLAYER_TARGET_CHANGED() DP.detect.onTargetChanged() end

function handlers.GROUP_ROSTER_UPDATE() if DP.ui then DP.ui.refresh() end end
function handlers.PARTY_LEADER_CHANGED() if DP.ui then DP.ui.refresh() end end
function handlers.PLAYER_REGEN_DISABLED() if DP.ui then DP.ui.refresh() end end

function handlers.PLAYER_REGEN_ENABLED()
  DP.macros.flushPending(DP.state.raid)
  if DP.ui then DP.ui.refresh() end
end

local events = CreateFrame("Frame")
for event in pairs(handlers) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
DP.handlers = handlers

local HELP = {
  "/dp or /dadpugs: open or close the window (every command below works with /dp too)",
  "/dadpugs post: post the selected boss to raid chat",
  "/dadpugs install: create or update every boss macro (BD-1-Chillhowl and so on)",
  "/dadpugs list: show which boss macros are installed",
  "/dadpugs reset: clear this raid's kills",
  "/dadpugs auto: turn auto-open on entering the raid on or off",
  "/dadpugs icons: switch between in-game portraits and the bundled images",
}

SLASH_DADPUGS1 = "/dadpugs"
SLASH_DADPUGS2 = "/dp"
SlashCmdList["DADPUGS"] = function(arg)
  local cmd = ((arg or ""):lower():match("^%s*(%S*)")) or ""
  local raid, boss = DP.state.raid, DP.state.boss
  if cmd == "" then
    if DP.ui then DP.ui.toggle() end
  elseif cmd == "post" then
    if boss then DP.chat.post(boss) end
  elseif cmd == "install" then
    local c, u, s = DP.macros.installAll(raid)
    if c then
      DP.say(string.format("%d created, %d updated, %d skipped (no free account macro slots). Open /macro to drag them to your bars.", c, u, s))
    else
      DP.say(u .. ".")
    end
    if DP.ui then DP.ui.refresh() end
  elseif cmd == "list" then
    for _, b in ipairs(raid.bosses) do
      DP.say(b.macroName .. (DP.macros.installedIndex(b) and " (installed)" or " (not installed)")
        .. (DP.macros.isEdited(b) and ", edited" or ""))
    end
  elseif cmd == "reset" then
    DP.detect.resetKills(raid)
    DP.say("kills cleared for " .. raid.name .. ".")
    if DP.ui then DP.ui.refresh() end
  elseif cmd == "auto" then
    DP.db.autoShow = not DP.db.autoShow
    DP.say("auto-open is " .. (DP.db.autoShow and "on" or "off") .. ".")
  elseif cmd == "icons" then
    DP.db.iconSource = DP.db.iconSource == "auto" and "bundled" or "auto"
    DP.say("boss icons: " .. (DP.db.iconSource == "auto" and "in-game portrait first" or "bundled images") .. ".")
    if DP.ui then DP.ui.refresh() end
  else
    for _, line in ipairs(HELP) do DP.say(line) end
  end
end
