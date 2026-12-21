# Status

## Now: v0.1.0 (2026-12-21), pre-release

First version. Barrow Deeps, 8 bosses (Umbrinoth skipped).
- Window: boss list with icons and kill state, auto-select by instance, pull, target and kill; the raid text editor (live byte counter, rule checks, Save, Reset to default); Post; Install macros (BD-1-Chillhowl to BD-8-Sonya); leader notes; ready check and pull timer; a role chip (LEAD / ASSIST / NO ASSIST / NOT IN RAID).
- SETUP strip under the window for Del'lynar (world triangle/diamond = Group 1/2), Ravus and Darlissa (raid icons triangle/diamond on the baiters) and Sonya (world triangle/diamond/circle = 75/50/25%).
- Tested only against the stub. Nothing has run in the real client yet.

## In-game checklist (v0.1.0)

Do these in order and send a screenshot of the window:
1. Full client restart (new addon folder), then `/dadpugs`. The window opens with no Lua errors.
2. Zone into Barrow Deeps with lead or assist: the window opens by itself and the header says The Barrow Deeps.
3. Icons: do they show? Are they the in-game portrait or the bundled image (`/dadpugs icons` flips between them)? If the portrait crop looks wrong, say so.
4. Install macros: 8 BD-N macros appear on the General tab of `/macro`.
5. In a raid with assist, click Post: a raid warning title and the `/ra` lines arrive, with the `{skull}` style markers rendering as icons.
6. Ready check and Pull 10s work.
7. Select Del'lynar: the SETUP strip appears under the window. Click triangle, then click the ground: a green triangle world marker appears (if it places a different marker, the numbering table is wrong). Right-click clears it.
8. Select Ravus and Darlissa, target a player, click triangle: the icon lands on them.
9. Kill a boss: the next boss is selected and Post pulses, and nothing is posted.
10. Edit a boss's text, Save, `/reload`: the edit and your notes are still there.

Once those pass, drop the pre-release flag.

## Open questions
- Exact instance and encounter names on Forever. Matching is by name ("The Barrow Deeps", boss names, council member names) and learns the instanceID and encounter IDs once seen. If a boss doesn't auto-select on pull, tell me what ENCOUNTER_START called it.
- Whether SendChatMessage to RAID_WARNING/RAID from an addon is blocked anywhere on Forever. The macros are the fallback.
