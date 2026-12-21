-- DadPugs: which raid and boss we're on. Selection only: nothing here posts or marks.
local _, DP = ...
local M = {}
DP.detect = M

-- The raid for the current instance, matched by instance name. The instanceID is cached
-- once seen so a renamed or localized zone still matches next time.
function M.currentRaid()
  local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
  if instanceType ~= "raid" then return nil end
  local raid = DP.data.raidByName(name)
  if not raid and instanceID then
    for rname, id in pairs(DP.db.instanceIDs) do
      if id == instanceID then raid = DP.data.raidByName(rname) end
    end
  end
  if raid and instanceID then DP.db.instanceIDs[raid.name] = instanceID end
  return raid
end

function M.killed(raid, boss)
  local k = DP.db.kills[raid.name]
  return k ~= nil and k[boss.key] == true
end

-- First boss after index i (wrapping) that isn't dead yet; nil when all are dead.
function M.nextAlive(raid, i)
  local n = #raid.bosses
  for step = 1, n do
    local j = ((i - 1 + step) % n) + 1
    if not M.killed(raid, raid.bosses[j]) then return raid.bosses[j], j end
  end
end

function M.onEncounterStart(encounterID, encounterName)
  local raid = DP.state.raid
  local boss = raid and (DP.data.bossByKey(raid, DP.db.encounterIDs[encounterID])
    or DP.data.bossByName(raid, encounterName))
  if boss then
    DP.db.encounterIDs[encounterID] = boss.key
    DP.select(boss, "encounter")
  end
end

-- success == 1 is a kill. A kill selects the next boss and pulses Post. It never posts.
function M.onEncounterEnd(encounterID, encounterName, _, _, success)
  local raid = DP.state.raid
  if not raid or success ~= 1 then return end
  local boss = DP.data.bossByKey(raid, DP.db.encounterIDs[encounterID]) or DP.data.bossByName(raid, encounterName)
  if not boss then return end
  DP.db.kills[raid.name] = DP.db.kills[raid.name] or {}
  DP.db.kills[raid.name][boss.key] = true
  local _, i = DP.data.bossByKey(raid, boss.key)
  local nextBoss = M.nextAlive(raid, i)
  if nextBoss then
    DP.select(nextBoss, "kill")
    if DP.ui then DP.ui.pulsePost(true) end
  end
  if DP.ui then DP.ui.refresh() end
end

-- Targeting a boss (or a council member) selects it, unless the leader is mid-edit.
function M.onTargetChanged()
  local raid = DP.state.raid
  if not raid or not UnitExists("target") then return end
  local boss = DP.data.bossByName(raid, (UnitName("target")))
  if boss and boss ~= DP.state.boss and not (DP.ui and DP.ui.isEditing()) then
    DP.select(boss, "target")
  end
end

function M.resetKills(raid)
  if raid then DP.db.kills[raid.name] = nil end
end
