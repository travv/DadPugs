# DadPugs

A WoW: Forever addon for the raid leader of a pug: per-boss instructions posted as `/rw` + `/ra`, an editor for that text, BD-N boss macros, marker setup (secure world markers and raid icons, with placement notes), ready check and pull timer, private leader notes. Opens with `/dp` (alias `/dadpugs`). Raiders never need the addon. Public repo, github.com/travv/DadPugs.

## Red lines
- Chat goes out ONLY through `chat.lua`'s local `send` (one `C_ChatInfo.SendChatMessage`), ONLY from `M.post`, which runs ONLY from the Post button's OnClick or the typed `/dp post` (`/dadpugs post`). Every line is sent synchronously inside that click (SendChatMessage is `HasRestrictions` on Forever).
- `C_PartyInfo.DoReadyCheck` and `C_PartyInfo.DoCountdown` are OnClick-only.
- Raid icons and world markers go ONLY through secure buttons (`raidtarget` / `worldmarker` actions). Never call `SetRaidTarget`, `PlaceRaidMarker` or `ClearRaidMarker`, and never `SetScript("OnClick")` on a secure button (`HookScript` only).
- Nothing reachable from an event handler (`handlers.*`, `detect.on*`) posts or marks. A kill only selects the next boss and pulses Post.
- No `C_Timer` and no `OnUpdate` at all. No whispers, invites, addon messages or keypress piggyback.
- Any function in `tests/fixtures/forever_api/RestrictedAPI.tsv` (HasRestrictions / IsProtectedFunction in Blizzard's API docs) is banned unless it's in `RedLines.DIRECT_OK` with what we know from the real client. Add to that list only after an in-game check.
- `tests/test_addon.py` RedLines enforces all of this. Extend it, don't loosen it.
- Public repo: no personal details and no real player names in code, docs or fixtures.

## Forever facts (checked against Blizzard's Forever source, Gethe/wow-ui-source `ca8368f2`)
- Modern API, `## Interface: 16001`. Check every new name against `tests/fixtures/forever_api/` (ApiContract does this).
- **`SetRaidTarget` is protected for addons** (ADDON_ACTION_FORBIDDEN, seen in game in v0.1.0). Use the secure `raidtarget` action (`unit`, `marker`, `action` = set/clear). `C_PartyInfo.DoReadyCheck`/`DoCountdown` are also `HasRestrictions` but work from a click (checked in game), so `HasRestrictions` alone doesn't mean blocked: check in game before trusting either way.
- **Protected frames can't be anchored to regions** ("Cannot anchor protected frames to regions", seen in game in v0.1.0). Anchor secure buttons to frames (the strip), never to a FontString or Texture. The stub enforces this.
- **World marker numbers are not raid icon numbers.** `world = WORLD_RAID_MARKER_ORDER[9 - icon]` from `Blizzard_CompactRaidFrameManager`: triangle is icon 4 but world 2, circle is icon 2 but world 6. `data.lua` holds both tables, and the tests pin them.
- `SECURE_ACTIONS.worldmarker` reads `marker` and `action` (`set`/`clear`/`toggle`). Buttons register `AnyUp` and `AnyDown` so they fire once whatever `ActionButtonUseKeyDown` is.
- A frame with a secure child is protected: no Show/Hide/SetPoint in combat. So the secure marker buttons live on `DadPugsMarkerStrip` (parented to UIParent, positioned in screen coordinates under the window, hidden in combat by a state driver), and the main window stays an ordinary frame you can close in combat. Secure frames can't be created in combat either, so a /reload in combat builds the strip after combat.
- **No `MAX_ACCOUNT_MACROS` global.** Blizzard_MacroUI reads `Constants.MacroConsts.MAX_ACCOUNT_MACROS` (120). `CreateMacro` takes an icon fileID (134400 = question mark). `EditMacro(i, nil, nil, body)` keeps name and icon. Macro names fit 16 characters.
- Encounter Journal: `EJ_GetInstanceByIndex(i, true)` returns `instanceID, name`; `EJ_GetEncounterInfoByIndex(j, instanceID)` returns `name, description, encounterID`; `select(5, EJ_GetCreatureInfo(1, encounterID))` is the portrait (Blizzard's default is `UI-EJ-BOSS-Default`). The scan restores the journal's tier. Portraits are cropped to the middle square; check in game that it looks right.
- Combat log is restricted on Forever. Don't build on CLEU. `ENCOUNTER_START`/`ENCOUNTER_END` are regular events.
- New addon folders need a full client restart; `/reload` only re-reads existing files.
- SavedVariables are written at reload/logout. Read-back was flaky in the beta, so confirm in game.

## Data
- `data.lua` is the source of the default text. Each default passes `macros.validate`, and with `DADPUGS_MACROS_MD` set the tests byte-compare it against the author's notes.
- Adding a raid: a new entry in `M.RAIDS` with the exact in-game instance name, bosses in kill order, `unitNames` for every unit you can target, a fallback TGA in `media/bosses/` (`tools/fetch_icons.py` shows the conversion: square crop, 64x64, uncompressed 32-bit TGA, since WoW can't load JPG).

## Style
- Flat dark look shared with Dreadsteeders: solid Dracula panels (`#282a36` body, `#21222c` header/list/cards, `#44475a` 1px borders), purple `#bd93f9` as the accent (title, Post, selected row bar). Cyan = ready check and ASSIST, orange = pull timer and warnings, green = OK/LEAD/KILLED, red = over the limit. Geist / Geist SemiBold / Geist Mono from `media/` (OFL). No Blizzard frame templates except SecureActionButtonTemplate. GameTooltip stays stock.
- The stub returns a function for any missing field, so initialize optional fields (`false`, not nil) or guard with `type(x) == "table"`.
- Plain-English labels and a tooltip on every control.
- No em-dashes (U+2014) anywhere, code comments included. US spelling. Times in Central Time.
- No libraries.

## Tests
`python3 -m unittest discover tests` (needs `luajit`). Scenarios live in `tests/lua/run.lua` against `tests/lua/stub.lua`. The stub raises on protected calls (`SetRaidTarget`, `PlaceRaidMarker`), on anchoring a secure frame to a region, and on Show/Hide/SetPoint/SetHeight of protected frames in combat; it emulates the secure `worldmarker`/`raidtarget` click actions so tests see which marker lands. Rebuild `RestrictedAPI.tsv` with `tools/restricted_api.py <dir of Blizzard_APIDocumentationGenerated>`. Set `DADPUGS_MACROS_MD` to the author's local `macros.md` to also byte-compare every default against it (8 extra checks); the path stays out of the repo.

## Releases
Bump `## Version:` in the TOC, commit, then `tools/release.sh X.Y.Z "notes"` (add `pre` for a pre-release). The script gates on tests and on the extracted zip. Never publish around it. Update `STATUS.md` every session.
