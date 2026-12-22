-- DadPugs: raid data. One entry per raid, bosses in kill order.
-- Each boss's default text: one /rw title line, then /ra lines, 255 bytes max (Travis's
-- rule: short enough for a pug to read at a glance).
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

M.RAIDS = {
  {
    name = "The Barrow Deeps",
    short = "BD",
    bosses = {
      {
        key = "chillhowl", name = "Chillhowl", icon = "chillhowl",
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
        key = "tangleclaw", name = "Elder Tangleclaw", icon = "tangleclaw",
        unitNames = { "Elder Tangleclaw" },
        text = [[
/rw {skull} ELDER TANGLECLAW - READ RAID CHAT {skull}
/ra SPREAD 5yd for Chain Lightning. Totems: single-target only.
/ra KILL: BUBBLES > FIRE > WATER > WIND > EARTH > boss
/ra 30%: all 4 totems at once. SAVE CDs.]],
        notes = "Single tank, so there's no swap line. The tank picks up the Raging Rumblers from the Earth totem.",
      },
      {
        key = "khalith", name = "Khalith the Dreadspinner", icon = "khalith",
        unitNames = { "Khalith the Dreadspinner", "Broodweaver Arrax" },
        text = [[
/rw {skull} KHALITH + ARRAX - READ RAID CHAT {skull}
/ra {moon} POISON CLEANSE: Ruinous Blight, lowest HP first.
/ra Fixated? Kite Khalith around Arrax. KEEP HER HAMSTRUNG.
/ra Break cocoons fast. Kill both bosses together.]],
        notes = "One tank, on Arrax. Before the pull, assign a warrior to keep Hamstring on Khalith. Killing one boss enrages the other, so balance damage.",
      },
      {
        key = "wellofsorrow", name = "Well of Sorrow", icon = "wellofsorrow",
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
        key = "amethrax", name = "Amethrax", icon = "amethrax",
        unitNames = { "Amethrax" },
        text = [[
/rw {skull} AMETHRAX - READ RAID CHAT {skull}
/ra {square} TANK SWAP: after Crystal Breaker. Taunt instantly.
/ra Everyone stays BEHIND the boss.
/ra New big crystal: move CLOCKWISE with the tank.]],
        notes = "Tank A takes Breakers 1 and 3, Tank B takes 2. Breaker wipes threat, so the taunt has to be instant. Tank with your back to the wall.",
      },
      {
        key = "dellynar", name = "Del'lynar Songwood", icon = "dellynar",
        unitNames = { "Del'lynar Songwood" },
        markers = {
          { kind = "world", mark = "circle", label = "Boss spawn",
            where = "On the boss's spawn point, the center. The raid comes back here when the images follow it to the door." },
          { kind = "world", mark = "square", label = "Door",
            where = "Toward the door: the raid runs here when the images first teleport." },
          { kind = "world", mark = "triangle", label = "Group 1",
            where = "8 yards to one side of the boss. Group 1 stands here; Tank A backs into it for the orb." },
          { kind = "world", mark = "diamond", label = "Group 2",
            where = "8 yards to the other side. Group 2 stands here; Tank B backs into it for the orb." },
          { kind = "icon", mark = "triangle", label = "Tank A",
            where = "Target Group 1's tank (backs into the triangle group for the orb), then click." },
          { kind = "icon", mark = "diamond", label = "Tank B",
            where = "Target Group 2's tank (backs into the diamond group for the orb), then click." },
        },
        text = [[
/rw {skull} DEL'LYNAR SONGWOOD - READ RAID CHAT {skull}
/ra {square} TANK SWAP: after Arcane Orb
/ra G1 {triangle} G2 {diamond}: your tank backs in, soak the orb
/ra Images teleport: go to DOOR. Again: back to CENTER {circle}
/ra Tempest on you: 5yd out]],
        notes = "Group 1 = Tank A, a healer and 3 DPS at triangle. Group 2 = Tank B, a healer and 3 DPS at diamond, each 8 yards to a side of the boss. Tank A wears the triangle icon and Tank B the diamond, so each group can see its tank. The targeted tank backs up through their own group so the group soaks the orb; tanks don't run to the walls. The tanks alternate, so the groups alternate soaks. When the images first teleport, everyone runs to the door (square). They teleport to the raid again, so everyone goes back to the center (circle).",
      },
      {
        key = "ravus", name = "Ravus and Darlissa", icon = "ravus",
        unitNames = { "Ravus", "Darlissa" },
        markers = {
          { kind = "world", mark = "triangle", label = "Ravus end",
            where = "Far end of the room behind Ravus: his tank holds him here, Baiter 1 stands behind." },
          { kind = "world", mark = "diamond", label = "Darlissa end",
            where = "The opposite end, behind Darlissa: her tank holds her here, Baiter 2 stands behind." },
          { kind = "icon", mark = "triangle", label = "Baiter 1",
            where = "Target the DPS baiting Ravus (melee or ranged, never a tank or healer), then click." },
          { kind = "icon", mark = "diamond", label = "Baiter 2",
            where = "Target the DPS baiting Darlissa (melee or ranged, never a tank or healer), then click." },
        },
        text = [[
/rw {skull} RAVUS + DARLISSA - READ RAID CHAT {skull}
/ra Bosses at opposite ends, NEVER together. Ranged/heals center.
/ra Pink orb: drop it at the wall, keep middle clear.
/ra {triangle}{diamond} bait charm. Charmed? CC + dmg to 50%, NO DOTS.]],
        notes = "Charm-bait fight. Put the triangle and diamond world markers at each end, then target each baiting DPS (melee or ranged, never a tank or healer) and give them the matching icon: triangle behind Ravus, diamond behind Darlissa. Each boss keeps its own tank, so there's no swap.",
      },
      {
        key = "sonya", name = "Sonya Darkhallow", icon = "sonya",
        unitNames = { "Sonya Darkhallow" },
        markers = {
          { kind = "world", mark = "triangle", label = "Phase 1",
            where = "Tank spot from the pull to 75%, and where all 10 stack for the 75% Darkness." },
          { kind = "world", mark = "diamond", label = "Phase 2",
            where = "Tank spot from 75% to 50%, and where all 10 stack for the 50% Darkness. Fresh floor, away from old pools." },
          { kind = "world", mark = "circle", label = "Phase 3",
            where = "Tank spot from 50% to 25%, and where all 10 stack for the 25% Darkness. Fresh floor, away from old pools." },
        },
        text = [[
/rw {skull} SONYA DARKHALLOW - READ RAID CHAT {skull}
/ra {square} TANK SWAP: after Shadow Strike
/ra Stack BEHIND. 2 ranged baiters 12yd apart
/ra Tank {triangle}>{diamond}>{circle}. Darkness: stack on it
/ra Nova: run CCW, regroup x3. 25%: ALL on Avatar]],
        notes = "Everyone stacks in melee range behind the boss except two ranged DPS, who bait Fan of Knives and stay 12 yards from each other. Tank her at triangle, then diamond, then circle, one marker per phase. In each Darkness (75%, 50%, 25%) all 10 stack on that phase's marker. She teleports to the raid: run counter-clockwise away from her nova, stop and regroup, 3 times per Darkness. Shamans in the tank group drop Grounding Totem right after Forceful Kick to eat the Shadow Strike. Pools last all fight, so each phase needs fresh floor.",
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
