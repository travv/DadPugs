-- DadPugs: the raid leader's window, plus the marker strip under it.
-- Flat dark style: solid Dracula panels, 1px borders, one purple accent, Geist type.
--
-- The marker buttons are secure (SecureActionButtonTemplate, types "worldmarker" and
-- "raidtarget"), so they live on their own strip parented to UIParent, NOT inside the main window.
-- That keeps the main window an ordinary frame you can close in combat. A state driver
-- hides the strip in combat; it's re-laid out only out of combat.
local _, DP = ...
local M = {}
DP.ui = M

local MEDIA = "Interface\\AddOns\\DadPugs\\media\\"
local FONT = MEDIA .. "Geist-Regular.ttf"
local FONT_BOLD = MEDIA .. "Geist-SemiBold.ttf"
local FONT_MONO = MEDIA .. "GeistMono-Regular.ttf"
local BOSS_ICONS = MEDIA .. "bosses\\"
local RAID_ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"

-- Dracula (github.com/dracula/dracula-theme, MIT), plus two darker panel shades.
local function hex(h) return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 } end
local C = {
  bg = hex("282a36"), panel = hex("21222c"), line = hex("44475a"), dim = hex("343746"),
  fg = hex("f8f8f2"), comment = hex("6272a4"), muted = hex("a4a9c4"),
  cyan = hex("8be9fd"), green = hex("50fa7b"), orange = hex("ffb86c"), pink = hex("ff79c6"),
  purple = hex("bd93f9"), red = hex("ff5555"), yellow = hex("f1fa8c"),
}
M.C = C

local W, H = 640, 446
local HEADER, FOOTER, LEFT = 32, 38, 200
local PAD = 12
local RIGHT_W = W - LEFT - PAD * 2
local ROW_H = 40
local MAX_ROWS = 10

local f, strip           -- main window, marker strip
local rows = {}
local drafts = {}        -- [bossKey] = unsaved editor text
local portraits = {}     -- [bossKey] = EJ iconImage fileID
local ejScanned = false
local worldButtons, iconButtons = {}, {}

-- ---------------------------------------------------------------- small builders

local function tex(parent, color, layer, a)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND")
  t:SetColorTexture(color[1], color[2], color[3], a or 1)
  return t
end

local function border(frame, color)
  local c = color or C.line
  local top = tex(frame, c, "BORDER") top:SetPoint("TOPLEFT") top:SetPoint("TOPRIGHT") top:SetHeight(1)
  local bot = tex(frame, c, "BORDER") bot:SetPoint("BOTTOMLEFT") bot:SetPoint("BOTTOMRIGHT") bot:SetHeight(1)
  local l = tex(frame, c, "BORDER") l:SetPoint("TOPLEFT") l:SetPoint("BOTTOMLEFT") l:SetWidth(1)
  local r = tex(frame, c, "BORDER") r:SetPoint("TOPRIGHT") r:SetPoint("BOTTOMRIGHT") r:SetWidth(1)
end

local function text(parent, font, size, color, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  fs:SetFont(font, size, "")
  fs:SetTextColor(color[1], color[2], color[3], 1)
  fs:SetJustifyH("LEFT")
  return fs
end

local function setColor(fs, color) fs:SetTextColor(color[1], color[2], color[3], 1) end

local function tip(frame, title, body)
  frame:SetScript("OnEnter", function(self)
    if type(self.hover) == "table" then self.hover:Show() end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(title, 1, 1, 1)
    local b = type(body) == "function" and body() or body
    if b then GameTooltip:AddLine(b, nil, nil, nil, true) end
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function(self)
    if type(self.hover) == "table" then self.hover:Hide() end
    GameTooltip:Hide()
  end)
end

-- A flat button. accent = background color when enabled (nil = neutral panel).
local function button(parent, label, w, h, accent, title, body)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  b.bg = tex(b, accent or C.dim, "BACKGROUND")
  b.bg:SetAllPoints()
  b.hover = tex(b, C.fg, "ARTWORK", 0.08)
  b.hover:SetAllPoints()
  b.hover:Hide()
  b.label = text(b, FONT_BOLD, 11, accent and C.bg or C.fg)
  b.label:SetPoint("CENTER")
  b.label:SetJustifyH("CENTER")
  b.label:SetText(label)
  b.accent = accent or false
  tip(b, title, body)
  return b
end

local function setEnabled(b, on)
  b:SetEnabled(on)
  if on then
    local c = b.accent or C.dim
    b.bg:SetColorTexture(c[1], c[2], c[3], 1)
    setColor(b.label, b.accent and C.bg or C.fg)
  else
    b.bg:SetColorTexture(C.dim[1], C.dim[2], C.dim[3], 1)
    setColor(b.label, C.comment)
  end
end

-- A bordered multi-line edit box.
local function editor(parent, w, h, font, size, onChange)
  local box = CreateFrame("Frame", nil, parent)
  box:SetSize(w, h)
  local bg = tex(box, C.panel) bg:SetAllPoints()
  border(box)
  local e = CreateFrame("EditBox", nil, box)
  e:SetMultiLine(true)
  e:SetAutoFocus(false)
  e:SetFont(font, size, "")
  e:SetTextColor(C.fg[1], C.fg[2], C.fg[3], 1)
  e:SetPoint("TOPLEFT", 6, -6)
  e:SetPoint("BOTTOMRIGHT", -6, 6)
  e:SetWidth(w - 12)
  e:SetMaxBytes(0)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnTextChanged", function(self, userInput) if userInput then onChange(self:GetText()) end end)
  box:EnableMouse(true)
  box:SetScript("OnMouseDown", function() e:SetFocus() end)
  box.edit = e
  return box
end

-- ---------------------------------------------------------------- boss icons

-- Look up in-game Encounter Journal portraits once. Restores the journal's tier after.
local function scanEJ()
  if ejScanned then return end
  ejScanned = true
  local ok = pcall(function()
    local before = EJ_GetCurrentTier()
    for tier = 1, EJ_GetNumTiers() do
      EJ_SelectTier(tier)
      local i = 1
      while true do
        local instanceID, name = EJ_GetInstanceByIndex(i, true)
        if not instanceID then break end
        local raid = DP.data.raidByName(name)
        if raid then
          EJ_SelectInstance(instanceID)
          local j = 1
          while true do
            local encName, _, encounterID = EJ_GetEncounterInfoByIndex(j, instanceID)
            if not encName then break end
            local boss = DP.data.bossByName(raid, encName)
            local image = select(5, EJ_GetCreatureInfo(1, encounterID))
            if boss and image then portraits[boss.key] = image end
            j = j + 1
          end
        end
        i = i + 1
      end
    end
    if before then EJ_SelectTier(before) end
  end)
  M.ejOK = ok
end

-- Returns texture, left, right, top, bottom texcoords.
function M.iconFor(boss)
  local p = DP.db.iconSource ~= "bundled" and portraits[boss.key]
  if p then
    -- EJ portraits are 128x64 with the face in the middle: crop to a square.
    return p, 0.25, 0.75, 0, 1
  end
  return BOSS_ICONS .. boss.icon .. ".tga", 0, 1, 0, 1
end

local function setIcon(t, boss)
  local file, l, r, top, bot = M.iconFor(boss)
  t:SetTexture(file)
  t:SetTexCoord(l, r, top, bot)
end

-- ---------------------------------------------------------------- state helpers

local function raid() return DP.state.raid end
local function boss() return DP.state.boss end

local function editorText(b) return drafts[b.key] or DP.macros.textFor(b) end
local function isDirty(b) return drafts[b.key] ~= nil and drafts[b.key] ~= DP.macros.textFor(b) end

function M.isEditing()
  local b = boss()
  if not f or not b then return false end
  return isDirty(b) or (f.edit.edit:HasFocus() == true)
end

-- ---------------------------------------------------------------- build

local function buildHeader()
  local hd = CreateFrame("Frame", nil, f)
  hd:SetPoint("TOPLEFT") hd:SetPoint("TOPRIGHT") hd:SetHeight(HEADER)
  local bg = tex(hd, C.panel) bg:SetAllPoints()
  local line = tex(hd, C.line, "BORDER") line:SetPoint("BOTTOMLEFT") line:SetPoint("BOTTOMRIGHT") line:SetHeight(1)
  hd:EnableMouse(true)
  hd:RegisterForDrag("LeftButton")
  hd:SetScript("OnDragStart", function()
    f:StartMoving()
    if strip and not InCombatLockdown() then UnregisterStateDriver(strip, "visibility") strip:Hide() end
  end)
  hd:SetScript("OnDragStop", function()
    f:StopMovingOrSizing()
    local p, _, rp, x, y = f:GetPoint()
    DP.db.pos = { p, rp, x, y }
    M.refreshStrip()
  end)

  f.title = text(hd, FONT_BOLD, 14, C.purple)
  f.title:SetPoint("LEFT", PAD, 0)
  f.title:SetText("DadPugs")
  f.raidName = text(hd, FONT, 12, C.muted)
  f.raidName:SetPoint("LEFT", f.title, "RIGHT", 10, 0)

  f.close = button(hd, "X", 24, 20, nil, "Close", "Esc also closes it. /dadpugs opens it again.")
  f.close:SetPoint("RIGHT", -6, 0)
  f.close:SetScript("OnClick", function() M.hide() end)

  f.chip = CreateFrame("Frame", nil, hd)
  f.chip:SetSize(84, 18)
  f.chip:SetPoint("RIGHT", f.close, "LEFT", -8, 0)
  f.chip.bg = tex(f.chip, C.dim) f.chip.bg:SetAllPoints()
  f.chip.label = text(f.chip, FONT_BOLD, 10, C.bg)
  f.chip.label:SetPoint("CENTER")
  f.chip.label:SetJustifyH("CENTER")
  f.chip:EnableMouse(true)
  tip(f.chip, "Your raid role", function()
    return "Raid warnings, ready checks and pull timers need lead or assist. Without it, Post sends the title as plain raid chat."
  end)
end

local function buildList()
  local col = CreateFrame("Frame", nil, f)
  col:SetPoint("TOPLEFT", 0, -HEADER)
  col:SetPoint("BOTTOMLEFT", 0, FOOTER)
  col:SetWidth(LEFT)
  local bg = tex(col, C.panel) bg:SetAllPoints()
  local line = tex(col, C.line, "BORDER") line:SetPoint("TOPRIGHT") line:SetPoint("BOTTOMRIGHT") line:SetWidth(1)
  for i = 1, MAX_ROWS do
    local r = CreateFrame("Button", nil, col)
    r:SetSize(LEFT - 1, ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r.sel = tex(r, C.dim) r.sel:SetAllPoints() r.sel:Hide()
    r.bar = tex(r, C.purple, "ARTWORK") r.bar:SetPoint("TOPLEFT") r.bar:SetPoint("BOTTOMLEFT") r.bar:SetWidth(3) r.bar:Hide()
    r.hover = tex(r, C.fg, "ARTWORK", 0.05) r.hover:SetAllPoints() r.hover:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(30, 30)
    r.icon:SetPoint("LEFT", 10, 0)
    r.num = text(r, FONT_MONO, 10, C.comment)
    r.num:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, -1)
    r.name = text(r, FONT_BOLD, 11, C.fg)
    r.name:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, 1)
    r.name:SetWidth(LEFT - 56)
    r.name:SetWordWrap(false)
    r.killed = text(r, FONT_BOLD, 9, C.green)
    r.killed:SetPoint("TOPRIGHT", -8, -6)
    r.killed:SetText("KILLED")
    r:SetScript("OnClick", function(self) if self.boss then DP.select(self.boss, "click") end end)
    tip(r, "Select this boss", function()
      local b = r.boss
      if not b then return end
      return b.name .. (DP.detect.killed(raid(), b) and " (killed this session)." or ".")
        .. " Pulling or targeting a boss also selects it."
    end)
    rows[i] = r
  end
end

local function buildPane()
  local x = LEFT + PAD
  f.bossIcon = f:CreateTexture(nil, "ARTWORK")
  f.bossIcon:SetSize(40, 40)
  f.bossIcon:SetPoint("TOPLEFT", x, -(HEADER + PAD))
  f.bossName = text(f, FONT_BOLD, 15, C.fg)
  f.bossName:SetPoint("TOPLEFT", f.bossIcon, "TOPRIGHT", 10, -2)
  f.macroName = text(f, FONT_MONO, 10, C.comment)
  f.macroName:SetPoint("BOTTOMLEFT", f.bossIcon, "BOTTOMRIGHT", 10, 2)
  f.macroState = text(f, FONT, 10, C.comment)
  f.macroState:SetPoint("LEFT", f.macroName, "RIGHT", 8, 0)

  local top = HEADER + PAD + 40 + 12
  f.textLabel = text(f, FONT_BOLD, 9, C.comment)
  f.textLabel:SetPoint("TOPLEFT", x, -top)
  f.textLabel:SetText("RAID TEXT  (what pugs see)")
  f.counter = text(f, FONT_MONO, 10, C.comment)
  f.counter:SetPoint("TOPRIGHT", -PAD, -top)
  f.counter:SetJustifyH("RIGHT")

  f.edit = editor(f, RIGHT_W, 100, FONT_MONO, 10, function(t)
    local b = boss()
    if b then drafts[b.key] = t end
    M.refreshEditor()
  end)
  f.edit:SetPoint("TOPLEFT", x, -(top + 14))

  f.status = text(f, FONT, 10, C.comment)
  f.status:SetPoint("TOPLEFT", f.edit, "BOTTOMLEFT", 0, -5)
  f.status:SetWidth(RIGHT_W)
  f.status:SetWordWrap(true)

  local by = top + 14 + 100 + 24
  f.post = button(f, "Post", 86, 24, C.purple, "Post to raid",
    "Sends this boss's saved text to raid chat: the title as a raid warning, the rest as /ra. Save any edit first. Off in combat; press the boss macro then.")
  f.post:SetPoint("TOPLEFT", x, -by)
  f.post:SetScript("OnClick", function()
    M.pulsePost(false)
    local b = boss()
    if b then DP.chat.post(b) end
  end)
  f.glow = tex(f.post, C.fg, "OVERLAY", 0.35)
  f.glow:SetAllPoints()
  f.glow:Hide()
  local ag = f.glow:CreateAnimationGroup()
  ag:SetLooping("BOUNCE")
  local a = ag:CreateAnimation("Alpha")
  a:SetFromAlpha(0) a:SetToAlpha(1) a:SetDuration(0.6)
  f.glowAnim = ag

  f.save = button(f, "Save", 70, 24, nil, "Save the edit",
    "Saves this text for this boss and updates its macro if it's installed. It has to pass the checks first.")
  f.save:SetPoint("LEFT", f.post, "RIGHT", 6, 0)
  f.save:SetScript("OnClick", function()
    local b = boss()
    if not b then return end
    local ok, problems = DP.macros.save(b, f.edit.edit:GetText())
    if ok then
      drafts[b.key] = nil
      f.edit.edit:ClearFocus()
    else
      DP.say("not saved: " .. table.concat(problems, "; ") .. ".")
    end
    M.refresh()
  end)

  f.reset = button(f, "Reset to default", 118, 24, nil, "Reset to default",
    "Throws away your edit for this boss and goes back to the built-in text. Updates its macro if it's installed.")
  f.reset:SetPoint("LEFT", f.save, "RIGHT", 6, 0)
  f.reset:SetScript("OnClick", function()
    local b = boss()
    if not b then return end
    drafts[b.key] = nil
    DP.macros.reset(b)
    f.edit.edit:ClearFocus()
    M.refresh()
  end)

  f.install = button(f, "Install macros", 112, 24, nil, "Install all boss macros",
    "Creates or updates one account-wide macro per boss (BD-1-Chillhowl and so on) with the saved text. Drag them from /macro to your bars. Running it again never makes duplicates.")
  f.install:SetPoint("TOPRIGHT", -PAD, -by)
  f.install:SetScript("OnClick", function()
    local c, u, s = DP.macros.installAll(raid())
    if c then
      DP.say(string.format("%d created, %d updated, %d skipped (no free account macro slots). Open /macro to drag them to your bars.", c, u, s))
    else
      DP.say(u .. ".")
    end
    M.refresh()
  end)

  local ny = by + 24 + 14
  f.notesLabel = text(f, FONT_BOLD, 9, C.comment)
  f.notesLabel:SetPoint("TOPLEFT", x, -ny)
  f.notesLabel:SetText("LEADER NOTES  (only you see these)")
  f.notes = editor(f, RIGHT_W, 70, FONT, 11, function(t)
    local b = boss()
    if b then DP.db.notes[b.key] = t end
  end)
  f.notes:SetPoint("TOPLEFT", x, -(ny + 14))
  f.notes.edit:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)
end

local function buildFooter()
  local ft = CreateFrame("Frame", nil, f)
  ft:SetPoint("BOTTOMLEFT") ft:SetPoint("BOTTOMRIGHT") ft:SetHeight(FOOTER)
  local bg = tex(ft, C.panel) bg:SetAllPoints()
  local line = tex(ft, C.line, "BORDER") line:SetPoint("TOPLEFT") line:SetPoint("TOPRIGHT") line:SetHeight(1)

  f.ready = button(ft, "Ready check", 100, 24, C.cyan, "Ready check", "Starts a ready check. Needs lead or assist.")
  f.ready:SetPoint("LEFT", PAD, 0)
  f.ready:SetScript("OnClick", function() C_PartyInfo.DoReadyCheck() end)

  f.pull = button(ft, "Pull 10s", 84, 24, C.orange, "Pull timer", "Starts the game's 10 second pull countdown for the raid. Needs lead or assist.")
  f.pull:SetPoint("LEFT", f.ready, "RIGHT", 6, 0)
  f.pull:SetScript("OnClick", function() C_PartyInfo.DoCountdown(10) end)

  f.resetKills = button(ft, "Reset kills", 92, 24, nil, "Reset kills",
    "Marks every boss in this raid alive again. Kills are tracked from boss deaths while you're in the raid.")
  f.resetKills:SetPoint("RIGHT", -PAD, 0)
  f.resetKills:SetScript("OnClick", function()
    DP.detect.resetKills(raid())
    M.refresh()
  end)
end

-- The marker strip, under the window: one row per marker, a secure button plus a note on
-- where it goes. Both kinds are secure: SetRaidTarget and PlaceRaidMarker are
-- HasRestrictions on Forever, so they go through Blizzard's own secure actions
-- ("raidtarget" and "worldmarker"), never a direct call.
local STRIP_ROW, STRIP_TOP, CHIP_W = 26, 30, 118

local function chip(name, kind)
  local b = CreateFrame("Button", "DadPugs" .. (kind == "world" and "World" or "Icon") .. name, strip, "SecureActionButtonTemplate")
  b:SetSize(CHIP_W, 22)
  b:RegisterForClicks("AnyUp", "AnyDown")
  b.bg = tex(b, C.dim) b.bg:SetAllPoints()
  b.hover = tex(b, C.fg, "ARTWORK", 0.08) b.hover:SetAllPoints() b.hover:Hide()
  b.icon = b:CreateTexture(nil, "OVERLAY")
  b.icon:SetSize(16, 16)
  b.icon:SetPoint("LEFT", 6, 0)
  b.icon:SetTexture(RAID_ICON .. DP.data.ICON[name])
  b.label = text(b, FONT_BOLD, 10, C.fg)
  b.label:SetPoint("LEFT", b.icon, "RIGHT", 5, 0)
  b.label:SetWidth(CHIP_W - 32)
  b.label:SetWordWrap(false)
  b.note = text(strip, FONT, 10, C.muted)
  b.note:SetPoint("LEFT", b, "RIGHT", 10, 0)
  b.note:SetWidth(W - PAD * 2 - CHIP_W - 10)
  b.note:SetHeight(STRIP_ROW - 2)
  b.note:SetWordWrap(true)
  b.note:SetJustifyV("MIDDLE")
  b.kind, b.mark, b.forLabel = kind, name, false
  b:Hide()
  b.note:Hide()
  return b
end

local function buildStrip()
  strip = CreateFrame("Frame", "DadPugsMarkerStrip", UIParent)
  strip:SetSize(W, 34)
  strip:SetFrameStrata("MEDIUM")
  local bg = tex(strip, C.panel) bg:SetAllPoints()
  border(strip)
  strip.label = text(strip, FONT_BOLD, 9, C.comment)
  strip.label:SetPoint("TOPLEFT", PAD, -10)
  strip.label:SetText("SETUP")
  strip.hint = text(strip, FONT, 10, C.comment)
  strip.hint:SetPoint("LEFT", strip.label, "RIGHT", 12, 0)
  strip:Hide()

  for name, wm in pairs(DP.data.WORLD) do
    local b = chip(name, "world")
    b:SetAttribute("type", "worldmarker")
    b:SetAttribute("marker", wm)
    b:SetAttribute("action", "set")
    b:SetAttribute("type2", "worldmarker")
    b:SetAttribute("action2", "clear")
    tip(b, "World marker: " .. name, function()
      return "Click, then click the ground to place it" .. (b.forLabel and (" for " .. b.forLabel) or "")
        .. ". Right-click removes it. Needs lead or assist."
    end)
    worldButtons[name] = b
  end

  for name, idx in pairs(DP.data.ICON) do
    local b = chip(name, "icon")
    b:SetAttribute("type", "raidtarget")
    b:SetAttribute("unit", "target")
    b:SetAttribute("marker", idx)
    b:SetAttribute("action", "set")
    b:SetAttribute("type2", "raidtarget")
    b:SetAttribute("action2", "clear")
    -- Runs after the secure action; only explains a click with nothing targeted.
    b:HookScript("OnClick", function()
      if not UnitExists("target") then DP.say("target the player first, then click the icon.") end
    end)
    tip(b, "Raid icon: " .. name, function()
      return "Target the player, then click to put " .. name .. " on them" .. (b.forLabel and (" (" .. b.forLabel .. ")") or "")
        .. ". Right-click removes it from your target."
    end)
    iconButtons[name] = b
  end

  -- Clear every world marker: the worldmarker action with "clear" and no marker number.
  local clear = CreateFrame("Button", "DadPugsWorldClearAll", strip, "SecureActionButtonTemplate")
  clear:SetSize(110, 20)
  clear:RegisterForClicks("AnyUp", "AnyDown")
  clear:SetAttribute("type", "worldmarker")
  clear:SetAttribute("action", "clear")
  clear.bg = tex(clear, C.dim) clear.bg:SetAllPoints()
  clear.hover = tex(clear, C.fg, "ARTWORK", 0.08) clear.hover:SetAllPoints() clear.hover:Hide()
  clear.label = text(clear, FONT_BOLD, 10, C.fg)
  clear.label:SetPoint("CENTER")
  clear.label:SetJustifyH("CENTER")
  clear.label:SetText("Clear markers")
  clear:SetPoint("TOPRIGHT", -PAD, -5)
  tip(clear, "Clear all world markers", "Removes every world marker on the ground. Needs lead or assist.")
  clear:Hide()
  strip.clear = clear
end

function M.build()
  if f then return end
  f = CreateFrame("Frame", "DadPugsFrame", UIParent)
  M.frame = f
  f:SetSize(W, H)
  f:SetFrameStrata("MEDIUM")
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  local pos = DP.db and DP.db.pos
  if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER", 0, 60) end
  local bg = tex(f, C.bg) bg:SetAllPoints()
  border(f)
  table.insert(UISpecialFrames, "DadPugsFrame")
  f:SetScript("OnShow", function() M.refresh() end)
  f:SetScript("OnHide", function() M.refreshStrip() end)
  buildHeader()
  buildList()
  buildPane()
  buildFooter()
  if not InCombatLockdown() then buildStrip() end
  f:Hide()
end

-- ---------------------------------------------------------------- refresh

function M.refreshEditor()
  local b = boss()
  if not f or not b then return end
  local t = f.edit.edit:GetText() or ""
  local ok, problems, bytes = DP.macros.validate(t)
  f.counter:SetText(string.format("%d/%d", bytes, DP.macros.LIMIT))
  setColor(f.counter, bytes > DP.macros.LIMIT and C.red or (bytes > DP.macros.LIMIT - 10 and C.orange or C.comment))
  local dirty = isDirty(b)
  if not ok then
    f.status:SetText(table.concat(problems, ". ") .. ".")
    setColor(f.status, C.red)
  elseif dirty then
    f.status:SetText("Unsaved changes. Save to post them and update the macro.")
    setColor(f.status, C.orange)
  elseif DP.macros.isEdited(b) then
    f.status:SetText("Your edit. Ready to post.")
    setColor(f.status, C.green)
  else
    f.status:SetText("Default text. Ready to post.")
    setColor(f.status, C.green)
  end
  local combat = InCombatLockdown()
  setEnabled(f.post, ok and not dirty and not combat)
  setEnabled(f.save, ok and dirty)
  setEnabled(f.reset, DP.macros.isEdited(b) or dirty)
  setEnabled(f.install, not combat)
end

function M.refreshStrip()
  -- Secure frames can't be created, moved or resized in combat; build late if we loaded in combat.
  if not f or InCombatLockdown() then return end
  if not strip then buildStrip() end
  local b = boss()
  local markers = b and b.markers
  for _, btn in pairs(worldButtons) do btn:Hide() btn.note:Hide() end
  for _, btn in pairs(iconButtons) do btn:Hide() btn.note:Hide() end
  strip.clear:Hide()
  if not (f and f:IsShown() and markers and #markers > 0) then
    UnregisterStateDriver(strip, "visibility")
    strip:Hide()
    return
  end
  local hasWorld, hasIcon = false, false
  for i, m in ipairs(markers) do
    local btn = (m.kind == "world" and worldButtons or iconButtons)[m.mark]
    btn.forLabel = m.label
    btn.label:SetText(m.label)
    btn.note:SetText(m.where or "")
    btn:ClearAllPoints()
    btn:SetPoint("TOPLEFT", strip, "TOPLEFT", PAD, -(STRIP_TOP + (i - 1) * STRIP_ROW))
    btn:Show()
    btn.note:Show()
    if m.kind == "world" then hasWorld = true else hasIcon = true end
  end
  if hasWorld then strip.clear:Show() end
  local hint = {}
  if hasWorld then hint[#hint + 1] = "World marker: click, then click the ground. Right-click removes." end
  if hasIcon then hint[#hint + 1] = "Raid icon: target the player, then click." end
  strip.hint:SetText(table.concat(hint, "  "))
  strip:SetHeight(STRIP_TOP + #markers * STRIP_ROW + 6)
  -- Positioned in screen coordinates (not anchored to the window) so the window stays
  -- an ordinary frame. Re-done on every drag stop and refresh.
  strip:ClearAllPoints()
  local left, bottom = f:GetLeft(), f:GetBottom()
  if left and bottom then
    strip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, bottom - 4)
  else
    strip:SetPoint("TOP", UIParent, "CENTER", 0, -170)
  end
  strip:Show()
  RegisterStateDriver(strip, "visibility", "[combat] hide; show")
end

local function roleChip()
  local label, color
  if not IsInRaid() then
    label, color = "NOT IN RAID", C.comment
  elseif UnitIsGroupLeader("player") then
    label, color = "LEAD", C.green
  elseif UnitIsGroupAssistant("player") or IsEveryoneAssistant() then
    label, color = "ASSIST", C.cyan
  else
    label, color = "NO ASSIST", C.orange
  end
  f.chip.label:SetText(label)
  f.chip.bg:SetColorTexture(color[1], color[2], color[3], 1)
end

function M.refresh()
  if not f then return end
  if not f:IsShown() then M.refreshStrip() return end
  local r, b = raid(), boss()
  if not r then return end
  if not ejScanned and not InCombatLockdown() then scanEJ() end
  f.raidName:SetText(r.name .. (DP.state.inRaidName == r.name and "" or "  (not inside)"))
  roleChip()
  for i, row in ipairs(rows) do
    local rb = r.bosses[i]
    row.boss = rb
    if rb then
      setIcon(row.icon, rb)
      row.num:SetText(string.format("%d  %s", i, rb.macroName))
      row.name:SetText(rb.name)
      local dead = DP.detect.killed(r, rb)
      setColor(row.name, dead and C.comment or C.fg)
      if dead then row.killed:Show() else row.killed:Hide() end
      if rb == b then row.sel:Show() row.bar:Show() else row.sel:Hide() row.bar:Hide() end
      row:Show()
    else
      row:Hide()
    end
  end
  if b then
    setIcon(f.bossIcon, b)
    f.bossName:SetText(b.name)
    f.macroName:SetText(b.macroName)
    local installed = DP.macros.installedIndex(b) ~= nil
    f.macroState:SetText(installed and "macro installed" or "macro not installed")
    setColor(f.macroState, installed and C.green or C.comment)
    local want = editorText(b)
    if f.edit.edit:GetText() ~= want then f.edit.edit:SetText(want) end
    local notes = DP.db.notes[b.key] or b.notes or ""
    if f.notes.edit:GetText() ~= notes and not f.notes.edit:HasFocus() then f.notes.edit:SetText(notes) end
  end
  setEnabled(f.ready, IsInGroup())
  setEnabled(f.pull, IsInGroup())
  M.refreshEditor()
  M.refreshStrip()
end

function M.pulsePost(on)
  if not f then return end
  if on then f.glow:Show() f.glowAnim:Play() else f.glowAnim:Stop() f.glow:Hide() end
end

function M.show() if f then f:Show() end end
function M.hide() if f then f:Hide() end end
function M.toggle() if f then if f:IsShown() then f:Hide() else f:Show() end end end

M.rows, M.drafts, M.worldButtons, M.iconButtons = rows, drafts, worldButtons, iconButtons
function M.strip() return strip end
