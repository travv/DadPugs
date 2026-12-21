-- DadPugs: each boss's raid text (saved edits over defaults) and its rules.
local _, DP = ...
local M = {}
DP.text = M

M.LIMIT = 255 -- bytes, newlines included: Travis's rule for a pug-readable post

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
  return true, {}
end

function M.reset(boss)
  DP.db.texts[boss.key] = nil
end
