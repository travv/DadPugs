# Status

## Now: v1.0.1 (2026-12-22)

Sonya Darkhallow strat rewrite, at Travis's call:
- Everyone stacks in melee range behind the boss except 2 ranged DPS baiting Fan of Knives, 12 yards apart.
- She's tanked at triangle, then diamond, then circle (one marker per phase). Each Darkness (75/50/25%), all 10 stack on that phase's marker; when she teleports to the raid, run counter-clockwise from her nova and regroup, 3 times per Darkness.
- Markers are now labeled Phase 1/2/3, with notes saying they're tank spots and Darkness stack spots (were outer-edge intermission stacks).
- New text is exactly 255 bytes. The shaman Grounding Totem note (right after Forceful Kick, to eat Shadow Strike) didn't fit, so it's in the leader notes.
- Anyone who edited Sonya's text in game keeps their edit: click Reset to default to pick up the new text.
- The player-facing Discord quick reference lives in the vault (raidwarnings/barrow-deeps/quickref/), not this repo.

Still not confirmed in a real raid: the v1.0.0 list below.

## v1.0.0 (2026-12-21), full release

From Travis's v0.3.0 run, where every button worked:
- Del'lynar's triangle and diamond world markers now go 8 yards to either side of the boss (was 20).
- Del'lynar now has raid icon buttons: triangle for Tank A and diamond for Tank B, matching their groups. The setup strip shows 6 rows.
- Released as 1.0.0 at Travis's call.

### Not yet confirmed in a real raid
These are covered by the tests but not by an in-game run:
- Post inside a raid with assist (SendChatMessage is HasRestrictions, though ready check and pull, which are too, work).
- Auto-select on pull and on entering the instance (matching is by name, and learns the IDs once seen).
- Moving to the next boss after a kill.
- Edits and notes surviving `/reload`.

If any of these misbehave on raid night, note what happened (for a missed pull, what ENCOUNTER_START called the boss) and it becomes 1.0.1.

## v0.3.0 (2026-12-21), pre-release

From Travis's v0.2.0 run: the Ravus and Darlissa buttons (world markers and raid icons) work.
- **Ravus baiter notes say "Target the DPS"**, melee or ranged, never a tank or healer.
- **Del'lynar strat:**
  - New markers: circle on the boss's spawn, square toward the door, triangle and diamond 20 yards to either side of the boss.
  - Tanks back up through their own group to soak the orb, instead of running to the walls.
  - New text: `/ra G1 {triangle} G2 {diamond}: your tank backs in, soak the orb` and `/ra Images teleport: go to DOOR. Again: back to CENTER {circle}`. The "run OPPOSITE" line is gone, and the text is 253 bytes. In chat the door is "DOOR", not `{square}`, because square means TANK SWAP.
- **Window size:** `-` and `+` in the header, or `/dp scale 0.6-1.6`. It's on top of the game's UI scale, and the strip follows.
- **No macros:** Install macros, the macro labels and `/dp install`/`list` are gone. The rows say BOSS 1 to 8. Post is still off in combat, so post before the pull.
- **Dark mode per the Dracula spec:**
  - darker surfaces, and the spec's functional colors for borders, the focus ring (purple) and the error ring (red)
  - Comment purple only on disabled controls, because it fails 4.5:1 as text
  - every text color tested at 4.5:1 or better

## In-game checklist (v0.3.0)

1. Screenshot the new look. Is it dark enough, and readable?
2. Click `-` and `+`. The window shrinks and grows around its center, and the setup strip follows.
3. Del'lynar shows 4 setup rows (circle spawn, square door, triangle and diamond groups), and each one places the right color.
4. Still unconfirmed: Post inside a real raid (with assist), auto-select on pull, kill advance, and edits surviving `/reload`.

## v0.2.0 (2026-12-21), pre-release

From Travis's first in-game run of v0.1.0: the window, icons, Post preview, ready check and pull timer worked. Two errors (BugGrabber logs):
- **Baiter buttons: `ADDON_ACTION_FORBIDDEN ... SetRaidTarget()`.** SetRaidTarget is protected for addons on Forever. Raid icon buttons are now secure `raidtarget` buttons (Blizzard's own action), so the call runs untainted.
- **Del'lynar/Sonya world-marker buttons never showed (16x `Cannot anchor protected frames to regions`).** v0.1.0 anchored each secure button to the SETUP text. Every secure button now anchors to the strip frame.
- The test stub now raises on both, exactly like the client, and the tests check every call against Blizzard's list of restricted functions (`tests/fixtures/forever_api/RestrictedAPI.tsv`). The v0.1.0 code fails the new stub.

New:
- **Setup strip, one row per marker, with a note on where it goes.** Del'lynar: triangle/diamond for the two soak groups. Ravus and Darlissa: world triangle/diamond at each boss's end AND the triangle/diamond raid icons for the baiters. Sonya: triangle/diamond/circle for the 75/50/25% stacks. Right-click removes a marker or icon; Clear markers removes every world marker.
- **`/dp` opens the window** (`/dadpugs` still works; every subcommand works on both).

## In-game checklist (v0.2.0)

1. `/dp` opens the window.
2. Select Ravus and Darlissa: the strip shows 4 rows (2 world markers, 2 raid icons) with notes. Target a player, click Baiter 1: triangle lands on them, no error. Right-click removes it.
3. Click the Ravus end triangle, then click the ground: a green triangle world marker. Right-click removes it. Clear markers removes all.
4. Select Del'lynar and Sonya: their rows show and place the right colors (Sonya's circle should be orange).
5. Still unconfirmed from v0.1.0: Post inside a real raid (with assist), Install macros, auto-select on pull, kill advance, and edits surviving `/reload`. (The v0.1.0 screenshots show the bundled Method images, so the in-game Encounter Journal apparently has no Barrow Deeps portraits, or names them differently.)

Once those pass, drop the pre-release flag.

## Open questions
- Exact instance and encounter names on Forever. Matching is by name and learns the instanceID and encounter IDs once seen. If a boss doesn't auto-select on pull, tell me what ENCOUNTER_START called it.
- Whether SendChatMessage to RAID_WARNING/RAID from an addon click is blocked anywhere on Forever (it's HasRestrictions, like the ready check that works). The macros are the fallback.
- Whether another addon on Travis's setup also uses `/dp`. If so, the last one loaded wins and `/dadpugs` still works.

## v0.1.0 (2026-12-21), pre-release

First version: window, Post, editor, BD-N macros, setup strip, ready check, pull timer, leader notes, EJ portraits with bundled fallbacks.
