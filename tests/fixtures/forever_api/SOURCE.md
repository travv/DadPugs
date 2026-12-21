# Forever API cache

These files are DATA. The tests read them as text and never run them.

- `GlobalAPI.lua.txt`, `FrameXML.lua.txt`, `Events.lua.txt`, `LuaEnum.lua.txt`: the `forever` branch of Ketho/BlizzardInterfaceResources (fetched 2026-10-27).

What DadPugs relies on, checked against Gethe/wow-ui-source commit ca8368f2 (the Forever client), 2026-12-21:
- `Interface/AddOns/Blizzard_CompactRaidFrames/Mainline/Blizzard_CompactRaidFrameManager.lua`: `WORLD_RAID_MARKER_ORDER = { 8, 4, 1, 7, 2, 3, 6, 5 }` and `ReverseMarkerID(id) = 9 - id`, so the world marker for raid icon N is `WORLD_RAID_MARKER_ORDER[9 - N]`.
- `Interface/AddOns/Blizzard_FrameXMLBase/SecureTemplates.lua`: `SECURE_ACTIONS.worldmarker` reads the `marker` and `action` attributes (`set`, `clear`, `toggle`). `SecureActionButton_OnClick` acts on down when `ActionButtonUseKeyDown` (or `useOnKeyDown`) is set, otherwise on up.
- `Interface/AddOns/Blizzard_MacroUI/Blizzard_MacroIconSelector.lua`: `CreateMacro(text, iconTexture, nil, isCharacterMacro)` with a fileID icon; `Blizzard_MacroUI.lua` calls `EditMacro(index, nil, nil, body)` and reads `Constants.MacroConsts.MAX_ACCOUNT_MACROS`.
- `Interface/AddOns/Blizzard_EncounterJournal/Mainline/Blizzard_EncounterJournal.lua`: `EJ_GetInstanceByIndex(i, isRaid)` returns `instanceID, name, ...`; `EJ_GetEncounterInfoByIndex(index)` returns `name, description, bossID, ...`; the boss portrait is `select(5, EJ_GetCreatureInfo(1, bossID))`.
- `Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua`: `C_ChatInfo.SendChatMessage` is `HasRestrictions = true`.
- `RestrictedAPI.tsv`: every function marked `HasRestrictions = true` or `IsProtectedFunction = true` in `Interface/AddOns/Blizzard_APIDocumentationGenerated/*.lua` at ca8368f2 (all 643 files, fetched 2026-12-21), built by `tools/restricted_api.py`. `SetRaidTarget`, `PlaceRaidMarker` and `C_ChatInfo.SendChatMessage` are on it; so are `C_PartyInfo.DoReadyCheck` and `DoCountdown`, which still work from a click in game.
- `SECURE_ACTIONS.raidtarget` (SecureTemplates.lua) reads `unit` (default target), `marker` and `action` (`set`, `set-unmarked`, `clear`, `clear-all`, `toggle`).
