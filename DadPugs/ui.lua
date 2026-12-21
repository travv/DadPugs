-- DadPugs: the raid leader's window, plus the marker strip under it.
-- Dark mode per the Dracula spec (draculatheme.com/spec): Background Dark body, Background
-- Darker chrome and inputs, Floating (#343746) controls, Selection for the selected row,
-- Current Line for subtle borders and hover, functional colors for borders and indicators
-- only, classic accents for text. Every text/background pair is in TEXT_PAIRS and the
-- tests hold each to the spec's 4.5:1 contrast minimum.
--
-- The marker buttons are secure (SecureActionButtonTemplate, types "worldmarker" and
-- "raidtarget"), so they live on their own strip parented to UIParent, NOT inside the main
-- window. That keeps the main window an ordinary frame you can close in combat. A state
-- driver hides the strip in combat; it's re-laid out (and re-scaled) only out of combat.
local _, DP = ...
local M = {}
DP.ui = M

local MEDIA = "Interface\\AddOns\\DadPugs\\media\\"
local FONT = MEDIA .. "Geist-Regular.ttf"
local FONT_BOLD = MEDIA .. "Geist-SemiBold.ttf"
local FONT_MONO = MEDIA .. "GeistMono-Regular.ttf"
local BOSS_ICONS = MEDIA .. "bosses\\"
local RAID_ICON = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"

-- Dracula Classic, exact spec values (github.com/dracula/dracula-theme, MIT).
local function hex(h) return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, h = h } end
local C = {
  -- backgrounds
  bg = hex("282A36"), dark = hex("21222C"), darker = hex("191A21"),
  floating = hex("343746"), lighter = hex("424450"), selection = hex("44475A"),
  currentLine = hex("6272A4"),
  -- text and accents
  fg = hex("F8F8F2"), comment = hex("6272A4"),
  cyan = hex("8BE9FD"), green = hex("50FA7B"), orange = hex("FFB86C"), pink = hex("FF79C6"),
  purple = hex("BD93F9"), red = hex("FF5555"), yellow = hex("F1FA8C"),
  -- functional (UI only: borders and indicators)
  fRed = hex("DE5735"), fOrange = hex("A39514"), fGreen = hex("089108"), fCyan = hex("0081D6"), fPurple = hex("815CD6"),
}
M.C = C
local MUTED = 0.65   -- secondary text = Foreground at 65% (Comment fails 4.5:1 on every background)
local SUBTLE = 0.5   -- subtle borders = Current Line at 50%
local HOVER = 0.18   -- hover = Current Line as a translucent overlay, as the spec describes
M.MUTED = MUTED

-- Every text color on every surface it's drawn on: { text, alpha, background }.
M.TEXT_PAIRS = {
  { "fg", 1, "dark" }, { "fg", 1, "darker" }, { "fg", 1, "floating" }, { "fg", 1, "lighter" }, { "fg", 1, "selection" },
  { "fg", MUTED, "dark" }, { "fg", MUTED, "darker" }, { "fg", MUTED, "floating" }, { "fg", MUTED, "selection" },
  { "purple", 1, "darker" }, { "darker", 1, "purple" },
  { "green", 1, "dark" }, { "green", 1, "darker" }, { "green", 1, "floating" }, { "green", 1, "selection" },
  { "orange", 1, "dark" }, { "orange", 1, "floating" }, { "red", 1, "dark" }, { "cyan", 1, "floating" },
}

local W, H = 640, 410
local HEADER, FOOTER, LEFT = 32, 38, 200
local PAD = 12
local RIGHT_W = W - LEFT - PAD * 2
local ROW_H = 40
local MAX_ROWS = 10
local SCALE_MIN, SCALE_MAX, SCALE_STEP = 0.6, 1.6, 0.1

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

-- 1px outline; returns its edges so the color can change (focus, error).
local function outline(frame, color, a)
  local c, al = color or C.currentLine, a or SUBTLE
  local e = {}
  e[1] = tex(frame, c, "BORDER", al) e[1]:SetPoint("TOPLEFT") e[1]:SetPoint("TOPRIGHT") e[1]:SetHeight(1)
  e[2] = tex(frame, c, "BORDER", al) e[2]:SetPoint("BOTTOMLEFT") e[2]:SetPoint("BOTTOMRIGHT") e[2]:SetHeight(1)
  e[3] = tex(frame, c, "BORDER", al) e[3]:SetPoint("TOPLEFT") e[3]:SetPoint("BOTTOMLEFT") e[3]:SetWidth(1)
  e[4] = tex(frame, c, "BORDER", al) e[4]:SetPoint("TOPRIGHT") e[4]:SetPoint("BOTTOMRIGHT") e[4]:SetWidth(1)
  frame.edges = e
  return e
end

local function setOutline(frame, color, a)
  for _, t in ipairs(frame.edges) do t:SetColorTexture(color[1], color[2], color[3], a or 1) end
  frame.outlineColor = color
end

local function divider(frame, side)
  local t = tex(frame, C.currentLine, "BORDER", SUBTLE)
  if side == "bottom" then t:SetPoint("BOTTOMLEFT") t:SetPoint("BOTTOMRIGHT") t:SetHeight(1)
  elseif side == "top" then t:SetPoint("TOPLEFT") t:SetPoint("TOPRIGHT") t:SetHeight(1)
  else t:SetPoint("TOPRIGHT") t:SetPoint("BOTTOMRIGHT") t:SetWidth(1) end
end

local function text(parent, font, size, color, alpha, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  fs:SetFont(font, size, "")
  fs:SetTextColor(color[1], color[2], color[3], alpha or 1)
  fs:SetJustifyH("LEFT")
  return fs
end

local function setColor(fs, color, alpha) fs:SetTextColor(color[1], color[2], color[3], alpha or 1) end

local function tip(frame, title, body)
  frame:SetScript("OnEnter", function(self)
    if type(self.hover) == "table" and self:IsEnabled() then self.hover:Show() end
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

-- Buttons. "primary" = the one filled button (Post: Purple fill, Background Darker text).
-- Others sit on the Floating surface with Foreground text; a role adds a functional
-- border and a matching classic-accent label (ready check = info/cyan, pull = orange).
local ROLES = {
  neutral = { border = C.currentLine, borderA = SUBTLE, label = C.fg },
  info = { border = C.fCyan, borderA = 1, label = C.cyan },
  warn = { border = C.fOrange, borderA = 1, label = C.orange },
}

local function button(parent, label, w, h, role, title, body)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  b.role = role or "neutral"
  b.bg = tex(b, b.role == "primary" and C.purple or C.floating, "BACKGROUND")
  b.bg:SetAllPoints()
  outline(b, b.role == "primary" and C.purple or ROLES[b.role].border, b.role == "primary" and 1 or ROLES[b.role].borderA)
  b.hover = tex(b, C.currentLine, "ARTWORK", HOVER)
  b.hover:SetAllPoints()
  b.hover:Hide()
  b.label = text(b, FONT_BOLD, 11, b.role == "primary" and C.darker or ROLES[b.role].label)
  b.label:SetPoint("CENTER")
  b.label:SetJustifyH("CENTER")
  b.label:SetText(label)
  tip(b, title, body)
  return b
end

-- Disabled = Comment (the spec's "disabled") on the Floating surface, subtle border.
local function setEnabled(b, on)
  b:SetEnabled(on)
  if on then
    if b.role == "primary" then
      b.bg:SetColorTexture(C.purple[1], C.purple[2], C.purple[3], 1)
      setOutline(b, C.purple, 1)
      setColor(b.label, C.darker)
    else
      b.bg:SetColorTexture(C.floating[1], C.floating[2], C.floating[3], 1)
      setOutline(b, ROLES[b.role].border, ROLES[b.role].borderA)
      setColor(b.label, ROLES[b.role].label)
    end
  else
    b.bg:SetColorTexture(C.floating[1], C.floating[2], C.floating[3], 1)
    setOutline(b, C.currentLine, SUBTLE)
    setColor(b.label, C.comment)
    b.hover:Hide()
  end
end

-- A recessed multi-line edit box (Background Darker), focus ring in Functional Purple.
local function editor(parent, w, h, font, size, onChange)
  local box = CreateFrame("Frame", nil, parent)
  box:SetSize(w, h)
  local bg = tex(box, C.darker) bg:SetAllPoints()
  outline(box)
  local e = CreateFrame("EditBox", nil, box)
  e:SetMultiLine(true)
  e:SetAutoFocus(false)
  e:SetFont(font, size, "")
  e:SetTextColor(C.fg[1], C.fg[2], C.fg[3], 1)
  e:SetPoint("TOPLEFT", 7, -7)
  e:SetPoint("BOTTOMRIGHT", -7, 7)
  e:SetWidth(w - 14)
  e:SetMaxBytes(0)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnTextChanged", function(self, userInput) if userInput then onChange(self:GetText()) end end)
  e:SetScript("OnEditFocusGained", function() box.focused = true M.refreshOutlines() end)
  e:SetScript("OnEditFocusLost", function() box.focused = false M.refreshOutlines() end)
  box.focused = false
  box.invalid = false
  box:EnableMouse(true)
  box:SetScript("OnMouseDown", function() e:SetFocus() end)
  box.edit = e
  return box
end

-- Error ring beats focus ring beats subtle border.
local function boxOutline(box)
  if box.invalid then setOutline(box, C.fRed, 1)
  elseif box.focused then setOutline(box, C.fPurple, 1)
  else setOutline(box, C.currentLine, SUBTLE) end
end

function M.refreshOutlines()
  if not f then return end
  boxOutline(f.edit)
  boxOutline(f.notes)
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

local function editorText(b) return drafts[b.key] or DP.text.textFor(b) end
local function isDirty(b) return drafts[b.key] ~= nil and drafts[b.key] ~= DP.text.textFor(b) end

function M.isEditing()
  local b = boss()
  if not f or not b then return false end
  return isDirty(b) or (f.edit.edit:HasFocus() == true)
end

-- ---------------------------------------------------------------- scale

local function clampScale(s)
  s = math.floor(s * 10 + 0.5) / 10
  if s < SCALE_MIN then s = SCALE_MIN elseif s > SCALE_MAX then s = SCALE_MAX end
  return s
end

-- Resize around the window's center so it doesn't jump. The strip follows out of combat.
function M.setScale(s)
  if not f then return end
  s = clampScale(s)
  local old = f:GetScale() or 1
  local cx, cy = f:GetCenter()
  f:SetScale(s)
  if cx and cy then
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx * old / s, cy * old / s)
    local p, _, rp, x, y = f:GetPoint()
    DP.db.pos = { p, rp, x, y }
  end
  DP.db.scale = s
  M.refresh()
end

-- ---------------------------------------------------------------- build

local function buildHeader()
  local hd = CreateFrame("Frame", nil, f)
  hd:SetPoint("TOPLEFT") hd:SetPoint("TOPRIGHT") hd:SetHeight(HEADER)
  local bg = tex(hd, C.darker) bg:SetAllPoints()
  divider(hd, "bottom")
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
  f.raidName = text(hd, FONT, 12, C.fg, MUTED)
  f.raidName:SetPoint("LEFT", f.title, "RIGHT", 10, 0)

  f.close = button(hd, "X", 24, 20, nil, "Close", "Esc also closes it. /dp opens it again.")
  f.close:SetPoint("RIGHT", -6, 0)
  f.close:SetScript("OnClick", function() M.hide() end)

  f.chip = CreateFrame("Frame", nil, hd)
  f.chip:SetSize(92, 20)
  f.chip:SetPoint("RIGHT", f.close, "LEFT", -8, 0)
  f.chip.bg = tex(f.chip, C.floating) f.chip.bg:SetAllPoints()
  outline(f.chip)
  f.chip.label = text(f.chip, FONT_BOLD, 10, C.fg)
  f.chip.label:SetPoint("CENTER")
  f.chip.label:SetJustifyH("CENTER")
  f.chip:EnableMouse(true)
  tip(f.chip, "Your raid role", "Raid warnings, ready checks, pull timers and markers need lead or assist. Without it, Post sends the title as plain raid chat.")

  local function pct() return math.floor((DP.db.scale or 1) * 100 + 0.5) .. "%" end
  f.bigger = button(hd, "+", 22, 20, nil, "Bigger window", function()
    return "Window size " .. pct() .. ". Each click adds 10% (up to 160%). This is on top of the game's UI scale. /dp scale 1.2 sets it exactly."
  end)
  f.bigger:SetPoint("RIGHT", f.chip, "LEFT", -10, 0)
  f.bigger:SetScript("OnClick", function() M.setScale((DP.db.scale or 1) + SCALE_STEP) end)
  f.smaller = button(hd, "-", 22, 20, nil, "Smaller window", function()
    return "Window size " .. pct() .. ". Each click takes off 10% (down to 60%). /dp scale 0.8 sets it exactly."
  end)
  f.smaller:SetPoint("RIGHT", f.bigger, "LEFT", -4, 0)
  f.smaller:SetScript("OnClick", function() M.setScale((DP.db.scale or 1) - SCALE_STEP) end)
  f.scaleLabel = text(hd, FONT_MONO, 10, C.fg, MUTED)
  f.scaleLabel:SetPoint("RIGHT", f.smaller, "LEFT", -6, 0)
  f.scaleLabel:SetJustifyH("RIGHT")
end

local function buildList()
  local col = CreateFrame("Frame", nil, f)
  col:SetPoint("TOPLEFT", 0, -HEADER)
  col:SetPoint("BOTTOMLEFT", 0, FOOTER)
  col:SetWidth(LEFT)
  local bg = tex(col, C.darker) bg:SetAllPoints()
  divider(col, "right")
  for i = 1, MAX_ROWS do
    local r = CreateFrame("Button", nil, col)
    r:SetSize(LEFT - 1, ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r.sel = tex(r, C.selection) r.sel:SetAllPoints() r.sel:Hide()
    r.bar = tex(r, C.purple, "ARTWORK") r.bar:SetPoint("TOPLEFT") r.bar:SetPoint("BOTTOMLEFT") r.bar:SetWidth(3) r.bar:Hide()
    r.hover = tex(r, C.currentLine, "ARTWORK", HOVER) r.hover:SetAllPoints() r.hover:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(30, 30)
    r.icon:SetPoint("LEFT", 10, 0)
    r.num = text(r, FONT_MONO, 10, C.fg, MUTED)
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
  f.bossSub = text(f, FONT, 10, C.fg, MUTED)
  f.bossSub:SetPoint("BOTTOMLEFT", f.bossIcon, "BOTTOMRIGHT", 10, 2)

  local top = HEADER + PAD + 40 + 12
  f.textLabel = text(f, FONT_BOLD, 9, C.fg, MUTED)
  f.textLabel:SetPoint("TOPLEFT", x, -top)
  f.textLabel:SetText("RAID TEXT  (what pugs see)")
  f.counter = text(f, FONT_MONO, 10, C.fg, MUTED)
  f.counter:SetPoint("TOPRIGHT", -PAD, -top)
  f.counter:SetJustifyH("RIGHT")

  f.edit = editor(f, RIGHT_W, 100, FONT_MONO, 10, function(t)
    local b = boss()
    if b then drafts[b.key] = t end
    M.refreshEditor()
  end)
  f.edit:SetPoint("TOPLEFT", x, -(top + 14))

  f.status = text(f, FONT, 10, C.fg, MUTED)
  f.status:SetPoint("TOPLEFT", f.edit, "BOTTOMLEFT", 0, -5)
  f.status:SetWidth(RIGHT_W)
  f.status:SetWordWrap(true)

  local by = top + 14 + 100 + 24
  f.post = button(f, "Post", 96, 24, "primary", "Post to raid",
    "Sends this boss's saved text to raid chat: the title as a raid warning, the rest as /ra. Save any edit first. Off in combat, so post before the pull.")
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

  f.save = button(f, "Save", 72, 24, nil, "Save the edit",
    "Saves this text for this boss. It has to pass the checks first.")
  f.save:SetPoint("LEFT", f.post, "RIGHT", 6, 0)
  f.save:SetScript("OnClick", function()
    local b = boss()
    if not b then return end
    local ok, problems = DP.text.save(b, f.edit.edit:GetText())
    if ok then
      drafts[b.key] = nil
      f.edit.edit:ClearFocus()
    else
      DP.say("not saved: " .. table.concat(problems, "; ") .. ".")
    end
    M.refresh()
  end)

  f.reset = button(f, "Reset to default", 124, 24, nil, "Reset to default",
    "Throws away your edit for this boss and goes back to the built-in text.")
  f.reset:SetPoint("LEFT", f.save, "RIGHT", 6, 0)
  f.reset:SetScript("OnClick", function()
    local b = boss()
    if not b then return end
    drafts[b.key] = nil
    DP.text.reset(b)
    f.edit.edit:ClearFocus()
    M.refresh()
  end)

  local ny = by + 24 + 14
  f.notesLabel = text(f, FONT_BOLD, 9, C.fg, MUTED)
  f.notesLabel:SetPoint("TOPLEFT", x, -ny)
  f.notesLabel:SetText("LEADER NOTES  (only you see these)")
  f.notes = editor(f, RIGHT_W, 80, FONT, 11, function(t)
    local b = boss()
    if b then DP.db.notes[b.key] = t end
  end)
  f.notes:SetPoint("TOPLEFT", x, -(ny + 14))
  f.notes.edit:SetTextColor(C.fg[1], C.fg[2], C.fg[3], MUTED)
end

local function buildFooter()
  local ft = CreateFrame("Frame", nil, f)
  ft:SetPoint("BOTTOMLEFT") ft:SetPoint("BOTTOMRIGHT") ft:SetHeight(FOOTER)
  local bg = tex(ft, C.darker) bg:SetAllPoints()
  divider(ft, "top")

  f.ready = button(ft, "Ready check", 104, 24, "info", "Ready check", "Starts a ready check. Needs lead or assist.")
  f.ready:SetPoint("LEFT", PAD, 0)
  f.ready:SetScript("OnClick", function() C_PartyInfo.DoReadyCheck() end)

  f.pull = button(ft, "Pull 10s", 88, 24, "warn", "Pull timer", "Starts the game's 10 second pull countdown for the raid. Needs lead or assist.")
  f.pull:SetPoint("LEFT", f.ready, "RIGHT", 6, 0)
  f.pull:SetScript("OnClick", function() C_PartyInfo.DoCountdown(10) end)

  f.resetKills = button(ft, "Reset kills", 96, 24, nil, "Reset kills",
    "Marks every boss in this raid alive again. Kills are tracked from boss deaths while you're in the raid.")
  f.resetKills:SetPoint("RIGHT", -PAD, 0)
  f.resetKills:SetScript("OnClick", function()
    DP.detect.resetKills(raid())
    M.refresh()
  end)
end

-- The marker strip, under the window: one row per marker, a secure button plus a note on
-- where it goes. Both kinds are secure: SetRaidTarget and PlaceRaidMarker are protected
-- for addons on Forever, so they go through Blizzard's own secure actions ("raidtarget"
-- and "worldmarker"), never a direct call. Secure buttons anchor only to frames, never to
-- a FontString or Texture ("Cannot anchor protected frames to regions").
local STRIP_ROW, STRIP_TOP, CHIP_W = 26, 30, 118

local function chip(name, kind)
  local b = CreateFrame("Button", "DadPugs" .. (kind == "world" and "World" or "Icon") .. name, strip, "SecureActionButtonTemplate")
  b:SetSize(CHIP_W, 22)
  b:RegisterForClicks("AnyUp", "AnyDown")
  b.bg = tex(b, C.floating) b.bg:SetAllPoints()
  outline(b)
  b.hover = tex(b, C.currentLine, "ARTWORK", HOVER) b.hover:SetAllPoints() b.hover:Hide()
  b.icon = b:CreateTexture(nil, "OVERLAY")
  b.icon:SetSize(16, 16)
  b.icon:SetPoint("LEFT", 6, 0)
  b.icon:SetTexture(RAID_ICON .. DP.data.ICON[name])
  b.label = text(b, FONT_BOLD, 10, C.fg)
  b.label:SetPoint("LEFT", b.icon, "RIGHT", 5, 0)
  b.label:SetWidth(CHIP_W - 32)
  b.label:SetWordWrap(false)
  b.note = text(strip, FONT, 10, C.fg, MUTED)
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
  local bg = tex(strip, C.darker) bg:SetAllPoints()
  outline(strip)
  strip.label = text(strip, FONT_BOLD, 9, C.fg, MUTED)
  strip.label:SetPoint("TOPLEFT", PAD, -10)
  strip.label:SetText("SETUP")
  strip.hint = text(strip, FONT, 10, C.fg, MUTED)
  strip.hint:SetPoint("LEFT", strip.label, "RIGHT", 12, 0)
  strip.hint:SetWidth(W - PAD * 2 - 44 - 120)
  strip.hint:SetWordWrap(false)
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
  clear:SetSize(116, 20)
  clear:RegisterForClicks("AnyUp", "AnyDown")
  clear:SetAttribute("type", "worldmarker")
  clear:SetAttribute("action", "clear")
  clear.bg = tex(clear, C.floating) clear.bg:SetAllPoints()
  outline(clear)
  clear.hover = tex(clear, C.currentLine, "ARTWORK", HOVER) clear.hover:SetAllPoints() clear.hover:Hide()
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
  f:SetScale(clampScale(DP.db and DP.db.scale or 1))
  local pos = DP.db and DP.db.pos
  if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER", 0, 60) end
  local bg = tex(f, C.dark) bg:SetAllPoints()
  outline(f)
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
  local ok, problems, bytes = DP.text.validate(t)
  f.counter:SetText(string.format("%d/%d", bytes, DP.text.LIMIT))
  if bytes > DP.text.LIMIT then setColor(f.counter, C.red)
  elseif bytes > DP.text.LIMIT - 10 then setColor(f.counter, C.orange)
  else setColor(f.counter, C.fg, MUTED) end
  local dirty = isDirty(b)
  if not ok then
    f.status:SetText(table.concat(problems, ". ") .. ".")
    setColor(f.status, C.red)
  elseif dirty then
    f.status:SetText("Unsaved changes. Save to post them.")
    setColor(f.status, C.orange)
  elseif DP.text.isEdited(b) then
    f.status:SetText("Your edit. Ready to post.")
    setColor(f.status, C.green)
  else
    f.status:SetText("Default text. Ready to post.")
    setColor(f.status, C.green)
  end
  f.edit.invalid = not ok
  M.refreshOutlines()
  local combat = InCombatLockdown()
  setEnabled(f.post, ok and not dirty and not combat)
  setEnabled(f.save, ok and dirty)
  setEnabled(f.reset, DP.text.isEdited(b) or dirty)
end

function M.refreshStrip()
  -- Secure frames can't be created, moved, resized or re-scaled in combat; build late if we
  -- loaded in combat.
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
  if hasWorld then hint[#hint + 1] = "World: click, then the ground." end
  if hasIcon then hint[#hint + 1] = "Icon: target, then click." end
  hint[#hint + 1] = "Right-click removes."
  strip.hint:SetText(table.concat(hint, "  "))
  strip:SetHeight(STRIP_TOP + #markers * STRIP_ROW + 6)
  -- Same scale as the window, positioned in screen coordinates (not anchored to it) so the
  -- window stays an ordinary frame. Re-done on every drag stop, resize and refresh.
  strip:SetScale(f:GetScale() or 1)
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

-- Role chip: classic accent label on Floating, functional border (the spec's indicators).
local function roleChip()
  local label, textC, borderC
  if not IsInRaid() then
    label, textC, borderC = "NOT IN RAID", nil, C.currentLine
  elseif UnitIsGroupLeader("player") then
    label, textC, borderC = "LEAD", C.green, C.fGreen
  elseif UnitIsGroupAssistant("player") or IsEveryoneAssistant() then
    label, textC, borderC = "ASSIST", C.cyan, C.fCyan
  else
    label, textC, borderC = "NO ASSIST", C.orange, C.fOrange
  end
  f.chip.label:SetText(label)
  if textC then setColor(f.chip.label, textC) else setColor(f.chip.label, C.fg, MUTED) end
  setOutline(f.chip, borderC, textC and 1 or SUBTLE)
end

function M.refresh()
  if not f then return end
  if not f:IsShown() then M.refreshStrip() return end
  local r, b = raid(), boss()
  if not r then return end
  if not ejScanned and not InCombatLockdown() then scanEJ() end
  f.raidName:SetText(r.name .. (DP.state.inRaidName == r.name and "" or "  (not inside)"))
  f.scaleLabel:SetText(math.floor((DP.db.scale or 1) * 100 + 0.5) .. "%")
  setEnabled(f.smaller, (DP.db.scale or 1) > SCALE_MIN + 0.001)
  setEnabled(f.bigger, (DP.db.scale or 1) < SCALE_MAX - 0.001)
  roleChip()
  for i, row in ipairs(rows) do
    local rb = r.bosses[i]
    row.boss = rb
    if rb then
      setIcon(row.icon, rb)
      row.num:SetText("BOSS " .. i)
      row.name:SetText(rb.name)
      local dead = DP.detect.killed(r, rb)
      if dead then setColor(row.name, C.fg, MUTED) row.killed:Show() else setColor(row.name, C.fg) row.killed:Hide() end
      if rb == b then row.sel:Show() row.bar:Show() else row.sel:Hide() row.bar:Hide() end
      row:Show()
    else
      row:Hide()
    end
  end
  if b then
    setIcon(f.bossIcon, b)
    f.bossName:SetText(b.name)
    local _, i = DP.data.bossByKey(r, b.key)
    local n = b.markers and #b.markers or 0
    f.bossSub:SetText(string.format("Boss %d of %d%s", i, #r.bosses,
      n > 0 and string.format("  |  %d marker%s in SETUP below", n, n == 1 and "" or "s") or ""))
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

-- After combat: re-lay out the strip (it may have missed a boss change or a resize).
function M.afterCombat() M.refresh() end

function M.pulsePost(on)
  if not f then return end
  if on then f.glow:Show() f.glowAnim:Play() else f.glowAnim:Stop() f.glow:Hide() end
end

function M.show() if f then f:Show() end end
function M.hide() if f then f:Hide() end end
function M.toggle() if f then if f:IsShown() then f:Hide() else f:Show() end end end

M.rows, M.drafts, M.worldButtons, M.iconButtons = rows, drafts, worldButtons, iconButtons
function M.strip() return strip end
