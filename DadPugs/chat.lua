-- DadPugs: posting a boss's text to raid chat.
-- The ONLY chat send in the addon is M.send. M.post runs only from the Post button's
-- OnClick or the typed /dadpugs post, never from an event or a timer (tests enforce this).
-- Everything goes out synchronously inside that click, so the hardware event carries
-- through to every line.
local _, DP = ...
local M = {}
DP.chat = M

-- Split macro text into { chatType, message } pairs.
function M.lines(text)
  local out = {}
  for line in ((text or "") .. "\n"):gmatch("(.-)\n") do
    local cmd, msg = line:match("^/(r[wa]) (.+)$")
    if cmd == "rw" then
      out[#out + 1] = { "RAID_WARNING", msg }
    elseif cmd == "ra" then
      out[#out + 1] = { "RAID", msg }
    end
  end
  return out
end

-- Raid warnings need lead or assist (or everyone-is-assistant).
function M.canWarn()
  return UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") or IsEveryoneAssistant()
end

local function send(chatType, msg)
  C_ChatInfo.SendChatMessage(msg, chatType)
end
M.send = send

-- Returns a status string: "posted", "posted-ra" (no assist, title went to /ra),
-- "preview" (not in a raid), "combat" or "invalid".
function M.post(boss)
  local text = DP.macros.textFor(boss)
  if not DP.macros.validate(text) then
    DP.say("this text doesn't pass the checks. Fix it in the editor first.")
    return "invalid"
  end
  if InCombatLockdown() then
    DP.say("posting is off in combat. Press the " .. boss.macroName .. " macro instead.")
    return "combat"
  end
  local lines = M.lines(text)
  if not IsInRaid() then
    DP.say("not in a raid, so here's a preview:")
    for _, l in ipairs(lines) do DP.say("  [" .. (l[1] == "RAID_WARNING" and "RW" or "RA") .. "] " .. l[2]) end
    return "preview"
  end
  local warn = M.canWarn()
  for _, l in ipairs(lines) do
    local chatType = l[1]
    if chatType == "RAID_WARNING" and not warn then chatType = "RAID" end
    send(chatType, l[2])
  end
  if not warn then
    DP.say("you don't have lead or assist, so the title went to raid chat instead of a raid warning.")
    return "posted-ra"
  end
  return "posted"
end
