-- DadPugs: macro text (saved edits over defaults), validation, and the BD-N macros.
local _, DP = ...
local M = {}
DP.macros = M

M.LIMIT = 255 -- WoW macro limit, in bytes, newlines included

-- Forever has no MAX_ACCOUNT_MACROS global; Blizzard_MacroUI reads it from Constants.
local function maxAccount()
  local c = Constants and Constants.MacroConsts
  return c and c.MAX_ACCOUNT_MACROS or 120
end

local VALID_TAGS = { star = true, circle = true, diamond = true, triangle = true, moon = true,
                     square = true, cross = true, x = true, skull = true }

-- The text the raid will see for a boss: the saved edit, or the default.
function M.textFor(boss)
  local saved = DP.db and DP.db.texts[boss.key]
  return saved or boss.text
end

function M.isEdited(boss)
  return DP.db and DP.db.texts[boss.key] ~= nil
end

-- Returns ok, problems (list of plain-English strings), bytes.
function M.validate(text)
  text = text or ""
  local problems = {}
  local bytes = #text
  if bytes > M.LIMIT then
    problems[#problems + 1] = string.format("%d bytes over the %d limit", bytes - M.LIMIT, M.LIMIT)
  end
  local lines, rw = {}, 0
  for line in (text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
  for i, line in ipairs(lines) do
    if line:match("^/rw ") then
      rw = rw + 1
      if i ~= 1 then problems[#problems + 1] = "the /rw title must be the first line" end
    elseif not line:match("^/ra ") then
      problems[#problems + 1] = string.format("line %d must start with /rw or /ra", i)
    end
  end
  if rw ~= 1 then problems[#problems + 1] = "needs exactly one /rw line" end
  for tag in text:gmatch("{(%w+)}") do
    if not VALID_TAGS[tag:lower()] then
      problems[#problems + 1] = "unknown marker {" .. tag .. "}"
    end
  end
  return #problems == 0, problems, bytes
end

-- Save an edit. Saving the default text clears the edit. Returns ok, problems.
function M.save(boss, text)
  local ok, problems = M.validate(text)
  if not ok then return false, problems end
  DP.db.texts[boss.key] = (text ~= boss.text) and text or nil
  M.sync(boss)
  return true, {}
end

function M.reset(boss)
  DP.db.texts[boss.key] = nil
  M.sync(boss)
end

function M.installedIndex(boss)
  local idx = GetMacroIndexByName(boss.macroName)
  if idx and idx > 0 then return idx end
end

-- Update one installed macro to the current text. Not installed: nothing to do.
function M.sync(boss)
  local idx = M.installedIndex(boss)
  if not idx then return "absent" end
  if InCombatLockdown() then
    DP.pendingSync = true
    return "combat"
  end
  -- nil name/icon keeps what's there (the call Blizzard_MacroUI makes),
  -- so an icon picked in game survives.
  EditMacro(idx, nil, nil, M.textFor(boss))
  return "updated"
end

-- Create or update every boss macro for a raid as account-wide macros.
-- Returns created, updated, skipped, or nil + reason.
function M.installAll(raid)
  if InCombatLockdown() then return nil, "can't edit macros in combat" end
  local created, updated, skipped = 0, 0, 0
  for _, boss in ipairs(raid.bosses) do
    local idx = M.installedIndex(boss)
    if idx then
      EditMacro(idx, nil, nil, M.textFor(boss))
      updated = updated + 1
    elseif (GetNumMacros()) >= maxAccount() then
      skipped = skipped + 1
    else
      CreateMacro(boss.macroName, DP.data.MACRO_ICON, M.textFor(boss), nil)
      created = created + 1
    end
  end
  return created, updated, skipped
end

-- After combat, push any edits saved during combat.
function M.flushPending(raid)
  if not DP.pendingSync or InCombatLockdown() then return end
  DP.pendingSync = nil
  for _, boss in ipairs(raid and raid.bosses or {}) do M.sync(boss) end
end
