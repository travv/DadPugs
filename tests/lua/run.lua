-- luajit tests for DadPugs. ADDON_DIR points at the DadPugs/ addon folder.
local dir = os.getenv("ADDON_DIR") or "DadPugs"
local expectDir = os.getenv("EXPECT_DIR") -- optional: <macroName>.txt files to byte-compare defaults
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
  local seen = {}
  for i, b in ipairs(raid.bosses) do
    local ok, problems, bytes = DP.macros.validate(b.text)
    check(ok, b.key .. " default passes validate: " .. table.concat(problems, "; "))
    check(bytes <= 255, b.key .. " default is " .. bytes .. " bytes")
    check(#b.macroName <= 16, b.macroName .. " fits the 16-char macro name box")
    check(b.macroName:match("^BD%-" .. i .. "%-") ~= nil, b.macroName .. " has the BD-" .. i .. "- prefix")
    check(not seen[b.macroName], "unique macro name " .. b.macroName)
    seen[b.macroName] = true
    check(io.open(dir .. "/media/bosses/" .. b.icon .. ".tga", "rb") ~= nil, b.key .. " has a fallback TGA")
    if expectDir then
      local fh = io.open(expectDir .. "/" .. b.macroName .. ".txt", "rb")
      if fh then eq(b.text, fh:read("*a"), b.key .. " default text matches macros.md byte for byte") fh:close() end
    end
  end
  eq(raid.bosses[1].macroName, "BD-1-Chillhowl", "first macro name")
  eq(raid.bosses[6].macroName, "BD-6-Del'lynar", "Del'lynar macro name")

  local ok, problems = DP.macros.validate(string.rep("x", 10))
  check(not ok, "plain text fails")
  ok, problems = DP.macros.validate("/ra hi\n/rw {skull} TITLE")
  check(not ok, "/rw not first fails")
  ok = DP.macros.validate("/rw {skull} A\n/rw B")
  check(not ok, "two /rw lines fail")
  ok, problems = DP.macros.validate("/rw {skull} A {banana}")
  check(not ok and table.concat(problems):find("banana") ~= nil, "unknown marker named")
  ok, problems = DP.macros.validate("/rw {skull} A\n/ra " .. string.rep("x", 260))
  check(not ok and table.concat(problems):find("over the 255 limit") ~= nil, "over 255 bytes fails")
  check(DP.macros.validate("/rw {Skull} A\n/ra {MOON} DISPEL: x"), "marker tags are case-insensitive")

  -- Marker numbering: world markers are NOT raid icon numbers (Blizzard_CompactRaidFrameManager).
  local ORDER = { 8, 4, 1, 7, 2, 3, 6, 5 } -- WORLD_RAID_MARKER_ORDER on Forever
  for name, icon in pairs(DP.data.ICON) do
    eq(DP.data.WORLD[name], ORDER[9 - icon], name .. " world marker = WORLD_RAID_MARKER_ORDER[9 - icon]")
  end
  eq(DP.data.WORLD.triangle, 2, "triangle world marker")
  eq(DP.data.ICON.triangle, 4, "triangle raid icon")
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

  -- a renamed instance still matches by cached ID
  S.instance = { name = "Barrow Deeps (Heroic)", type = "raid", id = 2950 }
  check(DP.detect.currentRaid() ~= nil, "cached instanceID matches a renamed zone")

  -- target a council member selects the boss
  S.units.target = { name = "Broodweaver Arrax" }
  S.fire("PLAYER_TARGET_CHANGED")
  eq(DP.state.boss.key, "khalith", "targeting Arrax selects Khalith")

  -- ENCOUNTER_START selects, ENCOUNTER_END kill advances without posting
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
  check(DP.detect.killed(DP.state.raid, DP.data.bossByKey(DP.state.raid, "wellofsorrow")), "kill recorded")
  -- close in combat works: the main window is not a protected frame
  local okClose = pcall(function() S.click(f.close) end)
  check(okClose, "closing the window in combat is not blocked")
  eq(f:IsShown(), false, "closed")
  S.combat = false
  S.fire("PLAYER_REGEN_ENABLED")
  eq(DP.ui.strip():IsShown(), false, "strip stays hidden after combat when the window is closed")
  SlashCmdList.DADPUGS("")
  eq(f:IsShown(), true, "/dadpugs reopens")

  -- killed bosses are skipped when advancing
  S.fire("ENCOUNTER_END", 3005, "Amethrax", 14, 10, 1)
  eq(DP.state.boss.key, "dellynar", "Amethrax kill advances to Del'lynar")
  S.click(f.resetKills)
  check(not DP.detect.killed(DP.state.raid, DP.data.bossByKey(DP.state.raid, "amethrax")), "Reset kills clears them")

  -- clicking a row selects it and stops the pulse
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
  local raid = DP.state.raid
  local chill = DP.data.bossByKey(raid, "chillhowl")

  -- not in a raid: preview only
  S.click(f.post)
  eq(#S.chat, 0, "not in a raid: nothing sent")
  check(S.printedText():find("preview") ~= nil, "preview printed")

  inRaid(S, "assist")
  S.click(f.post)
  eq(#S.chat, 5, "5 lines sent for Chillhowl")
  eq(S.chat[1][2], "RAID_WARNING", "title is a raid warning")
  eq(S.chat[1][1], "{skull} CHILLHOWL - READ RAID CHAT {skull}", "title text without /rw")
  eq(S.chat[2][2], "RAID", "rest is raid chat")
  eq(S.chat[2][1], "{square} TANK SWAP: at 15-20 stacks of Bitter Cold", "swap line")
  local sent = {}
  for _, c in ipairs(S.chat) do sent[#sent + 1] = (c[2] == "RAID_WARNING" and "/rw " or "/ra ") .. c[1] end
  eq(table.concat(sent, "\n"), chill.text, "posted lines rebuild the macro text exactly")

  -- no assist: title goes to /ra
  S.chat = {}
  inRaid(S, "none")
  eq(f.chip.label:GetText(), "NO ASSIST", "role chip without assist")
  S.click(f.post)
  eq(S.chat[1][2], "RAID", "no assist: title sent as raid chat")
  check(S.printedText():find("lead or assist") ~= nil, "explains why")

  -- combat: Post disabled and refuses
  S.chat = {}
  inRaid(S, "lead")
  S.combat = true
  S.fire("PLAYER_REGEN_DISABLED")
  eq(f.post:IsEnabled(), false, "Post disabled in combat")
  SlashCmdList.DADPUGS("post")
  eq(#S.chat, 0, "/dadpugs post refuses in combat")
  check(S.printedText():find("BD%-1%-Chillhowl macro") ~= nil, "points at the macro in combat")
  S.combat = false
  S.fire("PLAYER_REGEN_ENABLED")
  eq(f.post:IsEnabled(), true, "Post back after combat")

  -- ready check + pull
  S.click(f.ready)
  eq(S.readyChecks, 1, "ready check button")
  S.click(f.pull)
  eq(S.countdowns[1], 10, "pull button starts a 10s countdown")
end

-- ================================================================ editor + macros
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

  -- install all
  S.click(f.install)
  eq(#S.macros, 8, "Install creates 8 macros")
  eq(S.macros[1].name, "BD-1-Chillhowl", "first macro")
  eq(S.macros[1].body, chill.text, "macro body is the text")
  eq(S.macros[1].icon, 134400, "question-mark icon fileID")
  eq(f.macroState:GetText(), "macro installed", "pane shows installed")
  S.macros[1].icon = 999 -- picked in game
  S.click(f.install)
  eq(#S.macros, 8, "re-install never duplicates")
  eq(S.macros[1].icon, 999, "re-install keeps a hand-picked icon")

  -- typing: counter + dirty + Post disabled
  local e = f.edit.edit
  local edited = chill.text:gsub("15%-20", "12")
  S.type(e, edited)
  eq(f.counter:GetText(), #edited .. "/255", "counter follows typing")
  eq(f.status:GetText(), "Unsaved changes. Save to post them and update the macro.", "dirty status")
  eq(f.post:IsEnabled(), false, "Post off while there are unsaved changes")
  eq(f.save:IsEnabled(), true, "Save on")
  check(DP.ui.isEditing(), "editing blocks target auto-select")
  enterBD(S)
  S.units.target = { name = "Amethrax" }
  S.fire("PLAYER_TARGET_CHANGED")
  eq(DP.state.boss.key, "chillhowl", "targeting a boss mid-edit doesn't switch")

  -- over the limit: red, can't save
  S.type(e, edited .. "\n/ra " .. string.rep("y", 60))
  check(f.status:GetText():find("over the 255 limit") ~= nil, "over-limit message")
  eq(f.save:IsEnabled(), false, "can't save over the limit")
  check(f.counter._tc[1] > 0.9 and f.counter._tc[2] < 0.5, "counter red over the limit")

  -- save a valid edit: stored, macro updated
  S.type(e, edited)
  S.click(f.save)
  eq(DadPugsDB.texts.chillhowl, edited, "edit saved")
  eq(S.macros[1].body, edited, "saving updates the installed macro")
  eq(f.status:GetText(), "Your edit. Ready to post.", "edited status")
  eq(f.post:IsEnabled(), true, "Post back on after save")

  -- drafts survive switching bosses
  S.type(e, edited .. " draft")
  S.click(DP.ui.rows[2])
  eq(e:GetText(), DP.data.bossByKey(raid, "tangleclaw").text, "other boss shows its own text")
  S.click(DP.ui.rows[1])
  eq(e:GetText(), edited .. " draft", "draft is still there on return")

  -- reset
  S.click(f.reset)
  eq(DadPugsDB.texts.chillhowl, nil, "reset clears the edit")
  eq(e:GetText(), chill.text, "editor back to default")
  eq(S.macros[1].body, chill.text, "reset updates the macro")

  -- saving the default text stores nothing
  S.type(e, chill.text .. " ")
  S.type(e, chill.text)
  eq(f.save:IsEnabled(), false, "typing back to the saved text is not dirty")

  -- a save in combat is held until combat ends
  S.type(e, edited)
  S.combat = true
  S.click(f.save)
  eq(S.macros[1].body, chill.text, "no EditMacro in combat")
  S.combat = false
  S.fire("PLAYER_REGEN_ENABLED")
  eq(S.macros[1].body, edited, "held edit pushed after combat")

  -- notes
  check(f.notes.edit:GetText():find("Bitter Cold") ~= nil, "default leader notes shown")
  S.type(f.notes.edit, "Tanks: Dadtank and Momtank")
  eq(DadPugsDB.notes.chillhowl, "Tanks: Dadtank and Momtank", "notes saved as typed")

  -- saved variables survive a reload
  local saved = DadPugsDB
  local S2, DP2 = boot(saved)
  login(S2)
  eq(DP2.macros.textFor(DP2.data.bossByKey(DP2.state.raid, "chillhowl")), edited, "edit survives reload")
  DP2.ui.show()
  eq(DP2.ui.frame.notes.edit:GetText(), "Tanks: Dadtank and Momtank", "notes survive reload")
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
  local f = DP.ui.frame
  local raid = DP.state.raid
  eq(DP.ui.rows[1].icon:GetTexture(), 4242, "EJ portrait used when the journal has one")
  check(DP.ui.rows[2].icon:GetTexture():find("bosses\\tangleclaw.tga", 1, true) ~= nil, "fallback TGA without a portrait")
  eq(S.ejTier, 1, "journal tier restored")
  DadPugsDB.iconSource = "bundled"
  DP.ui.refresh()
  check(DP.ui.rows[1].icon:GetTexture():find("chillhowl.tga", 1, true) ~= nil, "bundled mode ignores EJ")

  -- no markers: strip hidden
  local strip = DP.ui.strip()
  eq(strip:IsShown(), false, "Chillhowl has no setup strip")
  -- every marker button is a secure button anchored to the strip frame (never a region)
  for name, b in pairs(DP.ui.worldButtons) do
    eq(b._template, "SecureActionButtonTemplate", name .. " world button is secure")
  end
  for name, b in pairs(DP.ui.iconButtons) do
    eq(b._template, "SecureActionButtonTemplate", name .. " icon button is secure")
    eq(b:GetAttribute("type"), "raidtarget", name .. " icon button uses the secure raidtarget action")
  end

  -- Del'lynar: world triangle + diamond, with the WORLD numbering and placement notes
  local ok, err = pcall(function() DP.select(DP.data.bossByKey(raid, "dellynar"), "click") end)
  check(ok, "selecting Del'lynar lays out the strip without errors: " .. tostring(err))
  eq(strip:IsShown(), true, "Del'lynar shows the setup strip")
  eq(S.stateDrivers[strip], "[combat] hide; show", "strip hides itself in combat")
  local tri = DP.ui.worldButtons.triangle
  eq(tri:IsShown(), true, "triangle world button shown")
  eq(tri._point[2], strip, "anchored to the strip frame")
  eq(tri:GetAttribute("type"), "worldmarker", "secure worldmarker action")
  eq(tri.label:GetText(), "Group 1", "labelled Group 1")
  check((tri.note:GetText() or ""):find("side wall") ~= nil, "triangle has a placement note")
  eq(tri.note:IsShown(), true, "note shown")
  eq(strip.clear:IsShown(), true, "Clear markers shown on a world-marker boss")
  S.click(tri)
  eq(S.worldMarkers[1][1], "set", "left click places")
  eq(S.worldMarkers[1][2], 2, "triangle places world marker 2")
  S.click(tri, "RightButton")
  eq(S.worldMarkers[2][1], "clear", "right click clears")
  eq(S.worldMarkers[2][2], 2, "and clears that marker")
  S.click(DP.ui.worldButtons.diamond)
  eq(S.worldMarkers[3][2], 3, "diamond places world marker 3")
  S.click(strip.clear)
  eq(S.worldMarkers[4][1], "clear", "Clear markers clears")
  eq(S.worldMarkers[4][2], nil, "every marker (no number)")
  eq(DP.ui.worldButtons.circle:IsShown(), false, "circle not used on Del'lynar")
  eq(DP.ui.worldButtons.triangle._parent, strip, "secure buttons live on the strip, not the window")

  -- Sonya: three world markers
  DP.select(DP.data.bossByKey(raid, "sonya"), "click")
  S.click(DP.ui.worldButtons.circle)
  eq(S.worldMarkers[#S.worldMarkers][2], 6, "circle places world marker 6")
  eq(DP.ui.worldButtons.circle.label:GetText(), "25% stack", "circle = 25% stack")
  eq(strip._h, 30 + 3 * 26 + 6, "strip sized for three rows")

  -- Ravus: world markers AND raid icons in the same colors
  DP.select(DP.data.bossByKey(raid, "ravus"), "click")
  eq(DP.ui.worldButtons.triangle:IsShown(), true, "Ravus has a triangle world marker")
  eq(DP.ui.worldButtons.diamond:IsShown(), true, "and a diamond one")
  eq(DP.ui.worldButtons.triangle.label:GetText(), "Ravus end", "triangle = Ravus end")
  local ib = DP.ui.iconButtons.triangle
  eq(ib:IsShown(), true, "triangle icon button")
  eq(ib.label:GetText(), "Baiter 1", "Baiter 1")
  eq(strip._h, 30 + 4 * 26 + 6, "strip sized for four rows")
  S.units.target = nil
  local okClick, clickErr = pcall(function() S.click(ib) end)
  check(okClick, "clicking a Baiter button never calls a protected function: " .. tostring(clickErr))
  eq(#S.raidTargets, 0, "no target: nothing marked")
  check(S.printedText():find("target the player first") ~= nil, "asks for a target")
  S.units.target = { name = "Baity Mcbait" }
  S.click(ib)
  eq(S.raidTargets[1][1], "target", "marks the target")
  eq(S.raidTargets[1][2], 4, "triangle raid icon 4")
  S.click(DP.ui.iconButtons.diamond)
  eq(S.raidTargets[2][2], 3, "diamond raid icon 3")
  S.click(DP.ui.iconButtons.diamond, "RightButton")
  eq(S.raidTargets[3][2], 0, "right click clears the icon")

  -- combat: selecting another boss never touches the secure strip
  S.combat = true
  local ok, err = pcall(function() DP.select(DP.data.bossByKey(raid, "dellynar"), "click") end)
  check(ok, "selecting in combat doesn't touch secure frames: " .. tostring(err))
  S.combat = false
  S.fire("PLAYER_REGEN_ENABLED")
  eq(DP.ui.worldButtons.triangle:IsShown(), true, "strip re-laid out after combat")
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
  SlashCmdList.DADPUGS("install")
  eq(#S.macros, 8, "/dadpugs install")
  check(S.printedText():find("8 created, 0 updated") ~= nil, "install summary")
  SlashCmdList.DADPUGS("list")
  check(S.printedText():find("BD%-8%-Sonya %(installed%)") ~= nil, "/dadpugs list")
  SlashCmdList.DADPUGS("auto")
  eq(DadPugsDB.autoShow, false, "/dadpugs auto toggles")
  SlashCmdList.DADPUGS("icons")
  eq(DadPugsDB.iconSource, "bundled", "/dadpugs icons toggles")
  eq(SLASH_DADPUGS2, "/dp", "/dp is an alias")
  local okHelp = pcall(SlashCmdList.DADPUGS, "help")
  check(okHelp, "help runs")
  SlashCmdList.DADPUGS("help")
  check(S.printedText():find("/dp or /dadpugs") ~= nil, "help mentions /dp")
  check(S.printedText():find("/dadpugs post") ~= nil, "help lists commands")
  S.combat = true
  SlashCmdList.DADPUGS("install")
  check(S.printedText():find("can't edit macros in combat") ~= nil, "install refuses in combat")
end

print(string.format("%d passed, %d failed", passed, failures))
os.exit(failures == 0 and 0 or 1)
