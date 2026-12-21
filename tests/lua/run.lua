-- luajit tests for DadPugs. ADDON_DIR points at the DadPugs/ addon folder.
local dir = os.getenv("ADDON_DIR") or "DadPugs"
local expectDir = os.getenv("EXPECT_DIR") -- optional: <boss number>.txt files to byte-compare defaults
package.path = (arg[0]:match("(.*/)") or "./") .. "?.lua;" .. package.path

local failures, passed = 0, 0
local function check(cond, msg)
  if cond then passed = passed + 1 else failures = failures + 1 print("FAIL: " .. msg) end
end
local function eq(a, b, msg) check(a == b, string.format("%s: expected %s, got %s", msg, tostring(b), tostring(a))) end

-- Load a fresh addon instance (fresh stub, fresh namespace) the way the client does.
local function boot(savedDB)
  package.loaded.stub = nil
  local S = require("stub")
  DadPugsDB = savedDB
  local DP = {}
  local toc = io.open(dir .. "/DadPugs.toc"):read("*a")
  for file in toc:gmatch("\n([%w_]+%.lua)") do
    local chunk = assert(loadfile(dir .. "/" .. file))
    chunk("DadPugs", DP)
  end
  return S, DP
end

local function login(S)
  S.fire("ADDON_LOADED", "DadPugs")
  S.fire("PLAYER_LOGIN")
end

local function enterBD(S, id)
  S.instance = { name = "The Barrow Deeps", type = "raid", id = id or 2950 }
  S.fire("PLAYER_ENTERING_WORLD")
end

local function inRaid(S, role)
  S.group.raid, S.group.group = true, true
  S.group.leader = role == "lead"
  S.group.assist = role == "assist"
  S.fire("GROUP_ROSTER_UPDATE")
end

local BD = "The Barrow Deeps"

-- ================================================================ data + validation
do
  local _, DP = boot(nil)
  local raid = DP.data.raidByName(BD)
  check(raid ~= nil, "Barrow Deeps is in the data")
  eq(#raid.bosses, 8, "8 bosses (Umbrinoth skipped)")
  for i, b in ipairs(raid.bosses) do
    local ok, problems, bytes = DP.text.validate(b.text)
    check(ok, b.key .. " default passes validate: " .. table.concat(problems, "; "))
    check(bytes <= 255, b.key .. " default is " .. bytes .. " bytes")
    eq(b.macroName, nil, b.key .. " has no macro name (no macros since v0.3.0)")
    check(io.open(dir .. "/media/bosses/" .. b.icon .. ".tga", "rb") ~= nil, b.key .. " has a fallback TGA")
    for _, m in ipairs(b.markers or {}) do
      check(type(m.where) == "string" and #m.where > 10, b.key .. " " .. m.mark .. " has a placement note")
      check(#m.where <= 110, b.key .. " " .. m.mark .. " note fits two lines (" .. #m.where .. " chars)")
      check(DP.data.ICON[m.mark] ~= nil, b.key .. " marker " .. m.mark .. " is a real marker")
    end
    if expectDir then
      local fh = io.open(expectDir .. "/" .. i .. ".txt", "rb")
      check(fh ~= nil, "expected text for boss " .. i)
      if fh then eq(b.text, fh:read("*a"), b.key .. " default text matches macros.md byte for byte") fh:close() end
    end
  end

  -- Del'lynar: circle on spawn, square toward the door, triangle/diamond 20 yards to each side
  local del = DP.data.bossByKey(raid, "dellynar")
  local marks, icons = {}, {}
  for _, m in ipairs(del.markers) do if m.kind == "world" then marks[m.mark] = m else icons[m.mark] = m end end
  check(marks.circle and marks.circle.where:find("spawn") ~= nil, "Del'lynar circle on the boss spawn")
  check(marks.square and marks.square.where:find("door") ~= nil, "Del'lynar square toward the door")
  check(marks.triangle.where:find("^8 yards") ~= nil, "Del'lynar triangle 8 yards to a side")
  check(marks.diamond.where:find("^8 yards") ~= nil, "Del'lynar diamond 8 yards to a side")
  check(not del.notes:find("20 yards"), "Del'lynar notes no longer say 20 yards")
  eq(icons.triangle and icons.triangle.label, "Tank A", "Del'lynar triangle raid icon on Tank A")
  eq(icons.diamond and icons.diamond.label, "Tank B", "Del'lynar diamond raid icon on Tank B")
  check(not del.text:find("OPPOSITE"), "Del'lynar text no longer sends the raid to the opposite wall")
  check(del.text:find("DOOR") and del.text:find("CENTER {circle}"), "Del'lynar text: door, then back to center")
  check(not del.text:find("{square}", 1 + #"/rw {skull} DEL'LYNAR SONGWOOD - READ RAID CHAT {skull}\n/ra {square}"),
    "{square} in chat only means TANK SWAP")
  -- Ravus: baiters are any DPS
  local ravus = DP.data.bossByKey(raid, "ravus")
  for _, m in ipairs(ravus.markers) do
    check(not m.where:find("the melee"), "Ravus " .. m.label .. " doesn't limit baiting to melee")
    if m.kind == "icon" then check(m.where:find("DPS") ~= nil, "Ravus " .. m.label .. " says DPS") end
  end
  check(not ravus.notes:find("melee DPS"), "Ravus notes don't limit baiting to melee")

  local ok, problems = DP.text.validate(string.rep("x", 10))
  check(not ok, "plain text fails")
  ok = DP.text.validate("/ra hi\n/rw {skull} TITLE")
  check(not ok, "/rw not first fails")
  ok = DP.text.validate("/rw {skull} A\n/rw B")
  check(not ok, "two /rw lines fail")
  ok, problems = DP.text.validate("/rw {skull} A {banana}")
  check(not ok and table.concat(problems):find("banana") ~= nil, "unknown marker named")
  ok, problems = DP.text.validate("/rw {skull} A\n/ra " .. string.rep("x", 260))
  check(not ok and table.concat(problems):find("over the 255 limit") ~= nil, "over 255 bytes fails")
  check(DP.text.validate("/rw {Skull} A\n/ra {MOON} DISPEL: x"), "marker tags are case-insensitive")

  -- Marker numbering: world markers are NOT raid icon numbers (Blizzard_CompactRaidFrameManager).
  local ORDER = { 8, 4, 1, 7, 2, 3, 6, 5 } -- WORLD_RAID_MARKER_ORDER on Forever
  for name, icon in pairs(DP.data.ICON) do
    eq(DP.data.WORLD[name], ORDER[9 - icon], name .. " world marker = WORLD_RAID_MARKER_ORDER[9 - icon]")
  end
end

-- ================================================================ theme: Dracula spec, 4.5:1
do
  local _, DP = boot(nil)
  local C = DP.ui.C
  local SPEC = {
    bg = "282A36", dark = "21222C", darker = "191A21", floating = "343746", lighter = "424450",
    selection = "44475A", currentLine = "6272A4", fg = "F8F8F2", comment = "6272A4",
    red = "FF5555", orange = "FFB86C", yellow = "F1FA8C", green = "50FA7B", cyan = "8BE9FD",
    purple = "BD93F9", pink = "FF79C6",
    fRed = "DE5735", fOrange = "A39514", fGreen = "089108", fCyan = "0081D6", fPurple = "815CD6",
  }
  for k, h in pairs(SPEC) do eq(C[k] and C[k].h, h, "palette " .. k .. " is the spec value") end
  local function lum(c)
    local function ch(x) return x <= 0.03928 and x / 12.92 or ((x + 0.055) / 1.055) ^ 2.4 end
    return 0.2126 * ch(c[1]) + 0.7152 * ch(c[2]) + 0.0722 * ch(c[3])
  end
  local function over(t, a, b) return { t[1] * a + b[1] * (1 - a), t[2] * a + b[2] * (1 - a), t[3] * a + b[3] * (1 - a) } end
  for _, p in ipairs(DP.ui.TEXT_PAIRS) do
    local t, a, b = C[p[1]], p[2], C[p[3]]
    local l1, l2 = lum(over(t, a, b)), lum(b)
    local ratio = (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05)
    check(ratio >= 4.5, string.format("%s@%.2f on %s is %.2f:1 (spec minimum 4.5)", p[1], a, p[3], ratio))
  end
end

-- ================================================================ instance + boss selection
do
  local S, DP = boot(nil)
  login(S)
  local f = DP.ui.frame
  eq(f:IsShown(), false, "window starts hidden outside the raid")
  eq(DP.state.raid.name, BD, "falls back to the first raid outside an instance")
  inRaid(S, "assist")
  enterBD(S)
  eq(f:IsShown(), true, "auto-opens on entering Barrow Deeps with assist")
  eq(DP.state.inRaidName, BD, "detected the instance")
  eq(DadPugsDB.instanceIDs[BD], 2950, "instanceID cached")
  eq(DP.state.boss.key, "chillhowl", "first boss selected")
  eq(f.raidName:GetText(), BD, "header shows the raid")
  eq(f.chip.label:GetText(), "ASSIST", "role chip")
  eq(f.bossSub:GetText(), "Boss 1 of 8", "pane subtitle")
  eq(DP.ui.rows[1].num:GetText(), "BOSS 1", "row label")

  S.instance = { name = "Barrow Deeps (Heroic)", type = "raid", id = 2950 }
  check(DP.detect.currentRaid() ~= nil, "cached instanceID matches a renamed zone")

  S.units.target = { name = "Broodweaver Arrax" }
  S.fire("PLAYER_TARGET_CHANGED")
  eq(DP.state.boss.key, "khalith", "targeting Arrax selects Khalith")

  S.fire("ENCOUNTER_START", 3001, "Well of Sorrow", 14, 10)
  eq(DP.state.boss.key, "wellofsorrow", "pull selects the boss")
  eq(DadPugsDB.encounterIDs[3001], "wellofsorrow", "encounter ID learned")
  S.combat = true
  S.fire("PLAYER_REGEN_DISABLED")
  S.fire("ENCOUNTER_END", 3001, "Well of Sorrow", 14, 10, 0)
  eq(DP.state.boss.key, "wellofsorrow", "a wipe does not advance")
  S.fire("ENCOUNTER_END", 3001, "Well of Sorrow", 14, 10, 1)
  eq(DP.state.boss.key, "amethrax", "a kill advances to the next boss")
  eq(#S.chat, 0, "a kill never posts")
  eq(f.glowAnim:IsPlaying(), true, "Post pulses after a kill")
  local okClose = pcall(function() S.click(f.close) end)
  check(okClose, "closing the window in combat is not blocked")
  eq(f:IsShown(), false, "closed")
  S.combat = false
  S.fire("PLAYER_REGEN_ENABLED")
  eq(DP.ui.strip():IsShown(), false, "strip stays hidden after combat when the window is closed")
  SlashCmdList.DADPUGS("")
  eq(f:IsShown(), true, "/dp reopens")

  S.fire("ENCOUNTER_END", 3005, "Amethrax", 14, 10, 1)
  eq(DP.state.boss.key, "dellynar", "Amethrax kill advances to Del'lynar")
  S.click(f.resetKills)
  check(not DP.detect.killed(DP.state.raid, DP.data.bossByKey(DP.state.raid, "amethrax")), "Reset kills clears them")

  S.click(DP.ui.rows[2])
  eq(DP.state.boss.key, "tangleclaw", "row click selects")
  eq(f.glowAnim:IsPlaying(), false, "manual select stops the pulse")
  eq(DP.ui.rows[2].sel:IsShown(), true, "selected row highlighted")
  eq(DP.ui.rows[1].sel:IsShown(), false, "others not")
end

-- ================================================================ posting
do
  local S, DP = boot(nil)
  login(S)
  enterBD(S)
  local f = DP.ui.frame
  DP.ui.show()
  local chill = DP.data.bossByKey(DP.state.raid, "chillhowl")

  S.click(f.post)
  eq(#S.chat, 0, "not in a raid: nothing sent")
  check(S.printedText():find("preview") ~= nil, "preview printed")

  inRaid(S, "assist")
  S.click(f.post)
  eq(#S.chat, 5, "5 lines sent for Chillhowl")
  eq(S.chat[1][2], "RAID_WARNING", "title is a raid warning")
  eq(S.chat[1][1], "{skull} CHILLHOWL - READ RAID CHAT {skull}", "title text without /rw")
  eq(S.chat[2][2], "RAID", "rest is raid chat")
  local sent = {}
  for _, c in ipairs(S.chat) do sent[#sent + 1] = (c[2] == "RAID_WARNING" and "/rw " or "/ra ") .. c[1] end
  eq(table.concat(sent, "\n"), chill.text, "posted lines rebuild the text exactly")

  S.chat = {}
  inRaid(S, "none")
  eq(f.chip.label:GetText(), "NO ASSIST", "role chip without assist")
  S.click(f.post)
  eq(S.chat[1][2], "RAID", "no assist: title sent as raid chat")
  check(S.printedText():find("lead or assist") ~= nil, "explains why")

  S.chat = {}
  inRaid(S, "lead")
  S.combat = true
  S.fire("PLAYER_REGEN_DISABLED")
  eq(f.post:IsEnabled(), false, "Post disabled in combat")
  SlashCmdList.DADPUGS("post")
  eq(#S.chat, 0, "/dp post refuses in combat")
  check(S.printedText():find("Post before the pull") ~= nil, "says to post before the pull")
  S.combat = false
  S.fire("PLAYER_REGEN_ENABLED")
  eq(f.post:IsEnabled(), true, "Post back after combat")

  S.click(f.ready)
  eq(S.readyChecks, 1, "ready check button")
  S.click(f.pull)
  eq(S.countdowns[1], 10, "pull button starts a 10s countdown")
end

-- ================================================================ editor
do
  local S, DP = boot(nil)
  login(S)
  DP.ui.show()
  local f = DP.ui.frame
  local raid = DP.state.raid
  local chill = DP.data.bossByKey(raid, "chillhowl")
  eq(f.counter:GetText(), #chill.text .. "/255", "counter shows the default's bytes")
  eq(f.status:GetText(), "Default text. Ready to post.", "default status")
  eq(f.reset:IsEnabled(), false, "nothing to reset")
  eq(rawget(f, "install"), nil, "no Install macros button")

  local e = f.edit.edit
  e:SetFocus()
  eq(f.edit.outlineColor, DP.ui.C.fPurple, "focused editor gets the Functional Purple focus ring")
  local edited = chill.text:gsub("15%-20", "12")
  S.type(e, edited)
  eq(f.counter:GetText(), #edited .. "/255", "counter follows typing")
  eq(f.status:GetText(), "Unsaved changes. Save to post them.", "dirty status")
  eq(f.post:IsEnabled(), false, "Post off while there are unsaved changes")
  eq(f.save:IsEnabled(), true, "Save on")
  check(DP.ui.isEditing(), "editing blocks target auto-select")
  enterBD(S)
  S.units.target = { name = "Amethrax" }
  S.fire("PLAYER_TARGET_CHANGED")
  eq(DP.state.boss.key, "chillhowl", "targeting a boss mid-edit doesn't switch")

  S.type(e, edited .. "\n/ra " .. string.rep("y", 60))
  check(f.status:GetText():find("over the 255 limit") ~= nil, "over-limit message")
  eq(f.save:IsEnabled(), false, "can't save over the limit")
  eq(f.counter._tc[1], DP.ui.C.red[1], "counter red over the limit")
  eq(f.edit.outlineColor, DP.ui.C.fRed, "invalid text gets the Functional Red ring")

  S.type(e, edited)
  S.click(f.save)
  eq(DadPugsDB.texts.chillhowl, edited, "edit saved")
  eq(f.status:GetText(), "Your edit. Ready to post.", "edited status")
  eq(f.post:IsEnabled(), true, "Post back on after save")
  eq(f.edit.outlineColor, DP.ui.C.currentLine, "unfocused, valid: subtle Current Line border")

  S.type(e, edited .. " draft")
  S.click(DP.ui.rows[2])
  eq(e:GetText(), DP.data.bossByKey(raid, "tangleclaw").text, "other boss shows its own text")
  S.click(DP.ui.rows[1])
  eq(e:GetText(), edited .. " draft", "draft is still there on return")

  S.click(f.reset)
  eq(DadPugsDB.texts.chillhowl, nil, "reset clears the edit")
  eq(e:GetText(), chill.text, "editor back to default")

  S.type(e, chill.text .. " ")
  S.type(e, chill.text)
  eq(f.save:IsEnabled(), false, "typing back to the saved text is not dirty")

  check(f.notes.edit:GetText():find("Bitter Cold") ~= nil, "default leader notes shown")
  S.type(f.notes.edit, "Tanks: Dadtank and Momtank")
  eq(DadPugsDB.notes.chillhowl, "Tanks: Dadtank and Momtank", "notes saved as typed")

  S.type(e, edited)
  S.click(f.save)
  local S2, DP2 = boot(DadPugsDB)
  login(S2)
  eq(DP2.text.textFor(DP2.data.bossByKey(DP2.state.raid, "chillhowl")), edited, "edit survives reload")
  DP2.ui.show()
  eq(DP2.ui.frame.notes.edit:GetText(), "Tanks: Dadtank and Momtank", "notes survive reload")
end

-- ================================================================ window scale
do
  local S, DP = boot(nil)
  login(S)
  DP.ui.show()
  local f = DP.ui.frame
  eq(f:GetScale(), 1, "default scale 100%")
  eq(f.scaleLabel:GetText(), "100%", "scale label")
  S.click(f.bigger)
  eq(f:GetScale(), 1.1, "+ grows 10%")
  eq(DadPugsDB.scale, 1.1, "scale saved")
  eq(f.scaleLabel:GetText(), "110%", "label follows")
  for _ = 1, 10 do S.click(f.bigger) end
  eq(f:GetScale(), 1.6, "capped at 160%")
  eq(f.bigger:IsEnabled(), false, "+ off at the cap")
  SlashCmdList.DADPUGS("scale 0.3")
  eq(f:GetScale(), 0.6, "/dp scale clamps to 60%")
  eq(f.smaller:IsEnabled(), false, "- off at the floor")
  SlashCmdList.DADPUGS("scale 0.85")
  eq(f:GetScale(), 0.9, "/dp scale rounds to 10% steps")
  eq(f._point[1], "CENTER", "resized around the window center")
  -- the strip follows the window's scale, out of combat only
  DP.select(DP.data.bossByKey(DP.state.raid, "sonya"), "click")
  eq(DP.ui.strip():GetScale(), 0.9, "strip matches the window scale")
  S.combat = true
  local ok, err = pcall(function() S.click(f.bigger) end)
  check(ok, "resizing in combat doesn't touch the protected strip: " .. tostring(err))
  eq(f:GetScale(), 1.0, "window resizes in combat")
  eq(DP.ui.strip():GetScale(), 0.9, "strip waits")
  S.combat = false
  S.fire("PLAYER_REGEN_ENABLED")
  eq(DP.ui.strip():GetScale(), 1.0, "strip catches up after combat")
  -- saved scale applies on the next login
  local S2, DP2 = boot(DadPugsDB)
  login(S2)
  eq(DP2.ui.frame:GetScale(), 1.0, "scale restored")
end

-- ================================================================ markers + icons
do
  local S, DP = boot(nil)
  S.ej = { tiers = { { raids = { { id = 77, name = BD, encounters = {
    { name = "Chillhowl", id = 501, image = 4242 },
    { name = "Elder Tangleclaw", id = 502, image = nil },
  } } } } } }
  login(S)
  DP.ui.show()
  local raid = DP.state.raid
  eq(DP.ui.rows[1].icon:GetTexture(), 4242, "EJ portrait used when the journal has one")
  check(DP.ui.rows[2].icon:GetTexture():find("bosses\\tangleclaw.tga", 1, true) ~= nil, "fallback TGA without a portrait")
  eq(S.ejTier, 1, "journal tier restored")
  DadPugsDB.iconSource = "bundled"
  DP.ui.refresh()
  check(DP.ui.rows[1].icon:GetTexture():find("chillhowl.tga", 1, true) ~= nil, "bundled mode ignores EJ")

  local strip = DP.ui.strip()
  eq(strip:IsShown(), false, "Chillhowl has no setup strip")
  for name, b in pairs(DP.ui.worldButtons) do
    eq(b._template, "SecureActionButtonTemplate", name .. " world button is secure")
  end
  for name, b in pairs(DP.ui.iconButtons) do
    eq(b._template, "SecureActionButtonTemplate", name .. " icon button is secure")
    eq(b:GetAttribute("type"), "raidtarget", name .. " icon button uses the secure raidtarget action")
  end

  -- Del'lynar: circle spawn, square door, triangle/diamond groups
  local ok, err = pcall(function() DP.select(DP.data.bossByKey(raid, "dellynar"), "click") end)
  check(ok, "selecting Del'lynar lays out the strip without errors: " .. tostring(err))
  eq(strip:IsShown(), true, "Del'lynar shows the setup strip")
  eq(S.stateDrivers[strip], "[combat] hide; show", "strip hides itself in combat")
  eq(strip._h, 30 + 6 * 26 + 6, "strip sized for six rows")
  eq(DP.ui.iconButtons.triangle:IsShown(), true, "Tank A icon button")
  eq(DP.ui.iconButtons.triangle.label:GetText(), "Tank A", "labelled Tank A")
  eq(DP.ui.iconButtons.diamond.label:GetText(), "Tank B", "labelled Tank B")
  eq(DP.ui.iconButtons.triangle._point[5], -(30 + 4 * 26), "tank icons come after the four world markers")
  S.units.target = { name = "Tanky Mctank" }
  S.click(DP.ui.iconButtons.triangle)
  eq(S.raidTargets[#S.raidTargets][2], 4, "Tank A gets the triangle raid icon")
  S.units.target = nil
  S.raidTargets = {}
  for _, mark in ipairs({ "circle", "square", "triangle", "diamond" }) do
    eq(DP.ui.worldButtons[mark]:IsShown(), true, "Del'lynar " .. mark .. " world button")
    eq(DP.ui.worldButtons[mark]._point[2], strip, mark .. " anchored to the strip frame")
  end
  eq(DP.ui.worldButtons.circle.label:GetText(), "Boss spawn", "circle = Boss spawn")
  eq(DP.ui.worldButtons.square.label:GetText(), "Door", "square = Door")
  S.click(DP.ui.worldButtons.circle)
  eq(S.worldMarkers[1][2], 6, "circle places world marker 6")
  S.click(DP.ui.worldButtons.square)
  eq(S.worldMarkers[2][2], 1, "square places world marker 1")
  S.click(DP.ui.worldButtons.triangle)
  eq(S.worldMarkers[3][1], "set", "left click places")
  eq(S.worldMarkers[3][2], 2, "triangle places world marker 2")
  S.click(DP.ui.worldButtons.triangle, "RightButton")
  eq(S.worldMarkers[4][1], "clear", "right click clears")
  S.click(strip.clear)
  eq(S.worldMarkers[5][1], "clear", "Clear markers clears")
  eq(S.worldMarkers[5][2], nil, "every marker (no number)")

  -- Sonya: three world markers
  DP.select(DP.data.bossByKey(raid, "sonya"), "click")
  eq(DP.ui.worldButtons.square:IsShown(), false, "Del'lynar's square hidden on Sonya")
  S.click(DP.ui.worldButtons.circle)
  eq(S.worldMarkers[#S.worldMarkers][2], 6, "circle places world marker 6")
  eq(DP.ui.worldButtons.circle.label:GetText(), "25% stack", "circle = 25% stack")
  eq(strip._h, 30 + 3 * 26 + 6, "strip sized for three rows")

  -- Ravus: world markers AND raid icons in the same colors
  DP.select(DP.data.bossByKey(raid, "ravus"), "click")
  eq(DP.ui.worldButtons.triangle.label:GetText(), "Ravus end", "triangle = Ravus end")
  local ib = DP.ui.iconButtons.triangle
  eq(ib.label:GetText(), "Baiter 1", "Baiter 1")
  check(ib.note:GetText():find("Target the DPS") ~= nil, "Baiter note says target the DPS")
  S.units.target = nil
  local okClick, clickErr = pcall(function() S.click(ib) end)
  check(okClick, "clicking a Baiter button never calls a protected function: " .. tostring(clickErr))
  eq(#S.raidTargets, 0, "no target: nothing marked")
  check(S.printedText():find("target the player first") ~= nil, "asks for a target")
  S.units.target = { name = "Baity Mcbait" }
  S.click(ib)
  eq(S.raidTargets[1][2], 4, "triangle raid icon 4")
  S.click(DP.ui.iconButtons.diamond)
  eq(S.raidTargets[2][2], 3, "diamond raid icon 3")
  S.click(DP.ui.iconButtons.diamond, "RightButton")
  eq(S.raidTargets[3][2], 0, "right click clears the icon")

  S.combat = true
  local okSel, errSel = pcall(function() DP.select(DP.data.bossByKey(raid, "dellynar"), "click") end)
  check(okSel, "selecting in combat doesn't touch secure frames: " .. tostring(errSel))
  S.combat = false
  S.fire("PLAYER_REGEN_ENABLED")
  eq(DP.ui.worldButtons.square:IsShown(), true, "strip re-laid out after combat")
end

-- ================================================================ loading in combat
do
  local S, DP = boot(nil)
  S.combat = true
  local ok, err = pcall(function() login(S) end)
  check(ok, "a /reload in combat loads without secure-frame errors: " .. tostring(err))
  check(DP.ui.strip() == nil, "strip waits for combat to end")
  S.combat = false
  S.fire("PLAYER_REGEN_ENABLED")
  check(DP.ui.strip() ~= nil, "strip built after combat")
end

-- ================================================================ slash
do
  local S, DP = boot(nil)
  login(S)
  eq(SLASH_DADPUGS1, "/dadpugs", "/dadpugs")
  eq(SLASH_DADPUGS2, "/dp", "/dp is an alias")
  local okInstall = pcall(SlashCmdList.DADPUGS, "install")
  check(okInstall, "old /dp install just shows help")
  check(S.printedText():find("/dp or /dadpugs") ~= nil, "help mentions /dp")
  check(not S.printedText():find("install"), "help no longer offers install")
  SlashCmdList.DADPUGS("auto")
  eq(DadPugsDB.autoShow, false, "/dp auto toggles")
  SlashCmdList.DADPUGS("icons")
  eq(DadPugsDB.iconSource, "bundled", "/dp icons toggles")
  SlashCmdList.DADPUGS("scale")
  check(S.printedText():find("window size is 100%%") ~= nil, "/dp scale with no number reports the size")
end

print(string.format("%d passed, %d failed", passed, failures))
os.exit(failures == 0 and 0 or 1)
