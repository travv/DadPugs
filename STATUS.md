# Status

## Now: v0.2.0 (2026-12-21), pre-release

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
