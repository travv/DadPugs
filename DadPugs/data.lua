-- DadPugs: raid data. One entry per raid, bosses in kill order.
-- Each boss's default text is a macro: one /rw title line, then /ra lines, 255 bytes max.
-- Raiders don't need the addon; everything they see is plain raid chat.
local _, DP = ...
local M = {}
DP.data = M

-- Raid target icon index, as used by SetRaidTarget and {name} chat tags.
M.ICON = { star = 1, circle = 2, diamond = 3, triangle = 4, moon = 5, square = 6, cross = 7, skull = 8 }

-- World marker index, as used by PlaceRaidMarker and the secure "worldmarker" action.
-- NOT the same numbering as raid icons. From Blizzard_CompactRaidFrameManager on the
-- Forever client: world = WORLD_RAID_MARKER_ORDER[9 - icon].
M.WORLD = { square = 1, triangle = 2, diamond = 3, cross = 4, star = 5, circle = 6, moon = 7, skull = 8 }

M.MACRO_ICON = 134400 -- INV_Misc_QuestionMark: Blizzard_MacroUI passes a fileID

M.RAIDS = {
  {
    name = "The Barrow Deeps",
    short = "BD",
    bosses = {
      {
        key = "chillhowl", name = "Chillhowl", macroName = "BD-1-Chillhowl", icon = "chillhowl",
        unitNames = { "Chillhowl" },
        text = [[
/rw {skull} CHILLHOWL - READ RAID CHAT {skull}
/ra {square} TANK SWAP: at 15-20 stacks of Bitter Cold
/ra SPREAD 5yd. Snowball on you: move 5yd.
/ra Pulled in: run out, be 20yd+ away when it ends.
/ra Tanks: move boss to the edge after each Smash.]],
        notes = "Bitter Cold never falls off, so the swap just keeps the two tanks even. Tanks drag him to the room's edge after every Furious Smash so the puddles stay out of the middle.",
      },
      {
        key = "tangleclaw", name = "Elder Tangleclaw", macroName = "BD-2-Tangleclaw", icon = "tangleclaw",
        unitNames = { "Elder Tangleclaw" },
        text = [[
/rw {skull} ELDER TANGLECLAW - READ RAID CHAT {skull}
/ra SPREAD 5yd for Chain Lightning. Totems: single-target only.
/ra KILL: BUBBLES > FIRE > WATER > WIND > EARTH > boss
/ra 30%: all 4 totems at once. SAVE CDs.]],
        notes = "Single tank, so there's no swap line. The tank picks up the Raging Rumblers from the Earth totem.",
      },
      {
        key = "khalith", name = "Khalith the Dreadspinner", macroName = "BD-3-Khalith", icon = "khalith",
        unitNames = { "Khalith the Dreadspinner", "Broodweaver Arrax" },
        text = [[
/rw {skull} KHALITH + ARRAX - READ RAID CHAT {skull}
/ra {moon} POISON CLEANSE: Ruinous Blight, lowest HP first.
/ra Fixated? Kite Khalith around Arrax. KEEP HER HAMSTRUNG.
/ra Break cocoons fast. Kill both bosses together.]],
        notes = "One tank, on Arrax. Before the pull, assign a warrior to keep Hamstring on Khalith. Killing one boss enrages the other, so balance damage.",
      },
      {
        key = "wellofsorrow", name = "Well of Sorrow", macroName = "BD-4-WellSorrow", icon = "wellofsorrow",
        unitNames = { "Well of Sorrow" },
        text = [[
/rw {skull} WELL OF SORROW - READ RAID CHAT {skull}
/ra SPREAD 8yd. Power Overwhelming = free DPS, keep it.
/ra At 20+ stacks: step in ONE poison pool to clear.
/ra Warrior kites Tears apart. Kill them SPREAD, never stacked.
/ra DPS race, 4min enrage.]],
        notes = "Power Overwhelming lands about 10s in, then on 3 players about every 30s, stacking every 3s. A warrior kites the Corrupted Tears apart so their pools land spread out; one player can eat several pools by accident. Guides disagree on a 4 or 5 minute enrage.",
      },
      {
        key = "amethrax", name = "Amethrax", macroName = "BD-5-Amethrax", icon = "amethrax",
        unitNames = { "Amethrax" },
        text = [[
/rw {skull} AMETHRAX - READ RAID CHAT {skull}
/ra {square} TANK SWAP: after Crystal Breaker. Taunt instantly.
/ra Everyone stays BEHIND the boss.
/ra New big crystal: move CLOCKWISE with the tank.]],
        notes = "Tank A takes Breakers 1 and 3, Tank B takes 2. Breaker wipes threat, so the taunt has to be instant. Tank with your back to the wall.",
      },
      {
        key = "dellynar", name = "Del'lynar Songwood", macroName = "BD-6-Del'lynar", icon = "dellynar",
        unitNames = { "Del'lynar Songwood" },
        markers = {
          { kind = "world", mark = "triangle", label = "Group 1",
            where = "Middle of one side wall. Group 1 (Tank A) stands here to soak its orbs." },
          { kind = "world", mark = "diamond", label = "Group 2",
            where = "Middle of the opposite wall. Group 2 (Tank B) stands here to soak its orbs." },
        },
        text = [[
/rw {skull} DEL'LYNAR SONGWOOD - READ RAID CHAT {skull}
/ra {square} TANK SWAP: after Arcane Orb
/ra G1 {triangle} G2 {diamond}: soak your tank's orb
/ra Boss to wall: run OPPOSITE. Images teleport: ALL back to DOOR in groups
/ra Tempest on you: 5yd out]],
        notes = "Group 1 = Tank A, a healer and 3 DPS at triangle. Group 2 = Tank B, a healer and 3 DPS at diamond. The tanks alternate, so the groups alternate orb soaks. When the images teleport, everyone goes back to the door with their group.",
      },
      {
        key = "ravus", name = "Ravus and Darlissa", macroName = "BD-7-Ravus", icon = "ravus",
        unitNames = { "Ravus", "Darlissa" },
        markers = {
          { kind = "world", mark = "triangle", label = "Ravus end",
            where = "Far end of the room behind Ravus: his tank holds him here, Baiter 1 stands behind." },
          { kind = "world", mark = "diamond", label = "Darlissa end",
            where = "The opposite end, behind Darlissa: her tank holds her here, Baiter 2 stands behind." },
          { kind = "icon", mark = "triangle", label = "Baiter 1",
            where = "Target the melee baiting Ravus (stands at the triangle marker), then click." },
          { kind = "icon", mark = "diamond", label = "Baiter 2",
            where = "Target the melee baiting Darlissa (stands at the diamond marker), then click." },
        },
        text = [[
/rw {skull} RAVUS + DARLISSA - READ RAID CHAT {skull}
/ra Bosses at opposite ends, NEVER together. Ranged/heals center.
/ra Pink orb: drop it at the wall, keep middle clear.
/ra {triangle}{diamond} bait charm. Charmed? CC + dmg to 50%, NO DOTS.]],
        notes = "Charm-bait fight. Put the triangle and diamond world markers at each end, then target each baiting melee DPS and give them the matching icon: triangle behind Ravus, diamond behind Darlissa. Each boss keeps its own tank, so there's no swap.",
      },
      {
        key = "sonya", name = "Sonya Darkhallow", macroName = "BD-8-Sonya", icon = "sonya",
        unitNames = { "Sonya Darkhallow" },
        markers = {
          { kind = "world", mark = "triangle", label = "75% stack",
            where = "Outer edge of the room, on clean floor: the first intermission stack spot." },
          { kind = "world", mark = "diamond", label = "50% stack",
            where = "Outer edge, about a third of the way around counter-clockwise from triangle." },
          { kind = "world", mark = "circle", label = "25% stack",
            where = "Outer edge, another third counter-clockwise, away from the old pools." },
        },
        text = [[
/rw {skull} SONYA DARKHALLOW - READ RAID CHAT {skull}
/ra {square} TANK SWAP: after Shadow Strike
/ra Ranged SPREAD 12yd. Beam on you: kite away from raid.
/ra 75/50/25%: stack {triangle}>{diamond}>{circle}, dodge traps, go CCW
/ra 25%: ALL on Avatar add.]],
        notes = "Put the three markers on the room's outer edge: the stack spots for the 75%, 50% and 25% intermissions. Players move counter-clockwise away from each Shadow Barrage. Pools last all fight, so each phase needs fresh floor.",
      },
    },
  },
}

local function lower(s) return (s or ""):lower() end

function M.raidByName(name)
  for _, r in ipairs(M.RAIDS) do
    if lower(r.name) == lower(name) then return r end
  end
end

-- Match an encounter or unit name to a boss: the boss name or any of its unitNames.
function M.bossByName(raid, name)
  if not raid or not name then return end
  local n = lower(name)
  for _, b in ipairs(raid.bosses) do
    if lower(b.name) == n then return b end
    for _, u in ipairs(b.unitNames or {}) do
      if lower(u) == n then return b end
    end
  end
end

function M.bossByKey(raid, key)
  for i, b in ipairs(raid and raid.bosses or {}) do
    if b.key == key then return b, i end
  end
end
