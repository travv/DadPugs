"""Checks for DadPugs.

    python3 -m unittest discover tests -v

1. The luajit scenario tests in tests/lua/run.lua pass, and every file compiles. With
   DADPUGS_MACROS_MD pointing at the author's macros.md notes, every default text is also
   byte-compared against them.
2. API contract: every WoW API the addon calls, and every event it registers, exists in the
   cached Forever API (tests/fixtures/forever_api/).
3. Red lines (CLAUDE.md): the addon only talks to raid chat, and only from a click or a typed
   slash command. Ready check, pull timer and raid icons are click-only too. No timers at all,
   no whispers, invites, addon messages or keypress piggyback. World markers go through the
   secure template only.
4. The TOC loads every .lua file (data.lua first, core.lua last), the media ships, and there's
   no em-dash anywhere we write.
"""

import os
import re
import shutil
import struct
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
ADDON = REPO / "DadPugs"
CACHE = REPO / "tests" / "fixtures" / "forever_api"
EMDASH = "\u2014"
# Optional: path to the author's macros.md notes; defaults are byte-compared to it when set.
MACROS_MD = Path(os.environ.get("DADPUGS_MACROS_MD", "/nonexistent"))

LUA_BUILTINS = {"assert", "error", "ipairs", "pairs", "pcall", "print", "select", "setmetatable",
                "tonumber", "tostring", "type", "unpack", "next", "rawget", "rawset", "date", "time"}


def lua_without_comments(text):
    text = re.sub(r"--\[\[.*?\]\]", "", text, flags=re.S)
    return re.sub(r"--[^\n]*", "", text)


def lua_without_strings(text):
    text = re.sub(r"\[\[.*?\]\]", '""', text, flags=re.S)
    return re.sub(r'"(?:\\.|[^"\\])*"', '""', text)


def names_in(cache_file):
    return set(re.findall(r'"([A-Za-z_][\w.]*)"', (CACHE / cache_file).read_text()))


def our_lua():
    return sorted(ADDON.glob("*.lua"))


def code_of(path):
    return lua_without_strings(lua_without_comments(path.read_text()))


def function_bodies(code):
    """Map 'function NAME(' headers to their body text (up to the next top-level function)."""
    out = {}
    for p in re.split(r"(?m)^(?=function |local function )", code):
        m = re.match(r"(?:local )?function ([\w.:]+)\s*\(", p)
        if m:
            end = re.search(r"(?m)^end\b", p)  # top-level function ends at a column-0 'end'
            out[m.group(1)] = p[:end.end()] if end else p
    return out


def macro_blocks(md):
    """(macro name, body) per boss section of macros.md."""
    out = []
    for sec in re.split(r"^## ", md.read_text(), flags=re.M)[1:]:
        name = re.search(r"^Macro name: `([^`]+)`", sec, flags=re.M)
        block = re.search(r"```\n(.*?)\n```", sec, flags=re.S)
        if name and block:
            out.append((name.group(1), block.group(1)))
    return out


class LuaTests(unittest.TestCase):
    def setUp(self):
        self.luajit = shutil.which("luajit")
        if not self.luajit:
            self.skipTest("luajit not installed (brew install luajit)")

    def test_scenarios(self):
        env = {"ADDON_DIR": str(ADDON), "PATH": "/usr/bin:/bin"}
        with tempfile.TemporaryDirectory() as expect:
            if MACROS_MD.exists():
                blocks = macro_blocks(MACROS_MD)
                self.assertEqual(len(blocks), 8, "macros.md has 8 boss macros")
                for name, body in blocks:
                    (Path(expect) / f"{name}.txt").write_bytes(body.encode("utf-8"))
                env["EXPECT_DIR"] = expect
            r = subprocess.run([self.luajit, str(REPO / "tests" / "lua" / "run.lua")],
                               env=env, capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn(" 0 failed", r.stdout)

    def test_every_file_compiles(self):
        for f in our_lua():
            r = subprocess.run([self.luajit, "-bl", str(f)], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, f"{f.name}: {r.stderr}")


class ApiContract(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.api = names_in("GlobalAPI.lua.txt") | names_in("FrameXML.lua.txt")
        cls.events = names_in("Events.lua.txt")
        cls.code = {f.name: code_of(f) for f in our_lua()}

    def test_global_calls_exist_on_forever(self):
        missing = set()
        for name, code in self.code.items():
            defined = set(re.findall(r"\bfunction\s+([A-Za-z_]\w*)\s*\(", code))
            defined |= set(re.findall(r"\blocal\s+([A-Za-z_]\w*)\s*=", code))
            for call in re.findall(r"(?<![\w.:])([A-Z]\w*)\s*\(", code):
                if call in LUA_BUILTINS or call in defined:
                    continue
                if call not in self.api:
                    missing.add(f"{name}: {call}")
            for ns_call in re.findall(r"\b((?:C_\w+|\w+Util)\.\w+)\s*\(", code):
                if ns_call not in self.api:
                    missing.add(f"{name}: {ns_call}")
        self.assertEqual(sorted(missing), [], "not in the Forever API cache")

    def test_events_exist_on_forever(self):
        events = set(re.findall(r"\bhandlers\.([A-Z_]+)\b", self.code["core.lua"]))
        self.assertTrue({"ADDON_LOADED", "PLAYER_LOGIN", "ENCOUNTER_START", "ENCOUNTER_END",
                         "PLAYER_REGEN_ENABLED"} <= events)
        self.assertEqual(sorted(e for e in events if e not in self.events), [])

    def test_macro_limits_come_from_constants(self):
        # Forever has no MAX_ACCOUNT_MACROS global; Blizzard_MacroUI reads Constants.MacroConsts.
        enum = (CACHE / "LuaEnum.lua.txt").read_text()
        self.assertRegex(enum, r"MacroConsts = \{[^}]*MAX_ACCOUNT_MACROS = 120")
        for name, code in self.code.items():
            self.assertNotRegex(code, r"(?<!\.)\bMAX_ACCOUNT_MACROS\b", f"{name} uses a bare MAX_ACCOUNT_MACROS")

    def test_names_this_design_depends_on(self):
        for n in ("C_ChatInfo.SendChatMessage", "C_PartyInfo.DoReadyCheck", "C_PartyInfo.DoCountdown",
                  "SetRaidTarget", "RegisterStateDriver", "UnregisterStateDriver", "GetInstanceInfo",
                  "EJ_GetInstanceByIndex", "EJ_GetEncounterInfoByIndex", "EJ_GetCreatureInfo",
                  "EJ_SelectTier", "EJ_GetCurrentTier", "CreateMacro", "EditMacro", "GetMacroIndexByName"):
            self.assertIn(n, self.api, n)


class RedLines(unittest.TestCase):
    BANNED = ["SendAddonMessage", "C_BattleNet", "C_Club", "InviteUnit", "SetPropagateKeyboardInput",
              "EnableKeyboard", "OnKeyDown", "RunMacro", "CastSpell", "UseAction", ":Click(",
              "InteractUnit", "SendMail", "C_Mail", "WHISPER", "C_Timer", "OnUpdate",
              "PlaceRaidMarker", "ClearRaidMarker", "SetRaidTarget(", "RemoveRaidTargets",
              "ChatEdit_SendText", "hooksecurefunc",
              "DeleteMacro", "PickupMacro"]

    def test_banned_names(self):
        for f in our_lua():
            code = lua_without_comments(f.read_text())
            for b in self.BANNED:
                self.assertNotIn(b, code, f"{f.name} uses {b}")

    def test_one_chat_send(self):
        hits = {f.name: len(re.findall(r"SendChatMessage\s*\(", code_of(f))) for f in our_lua()}
        self.assertEqual({k: v for k, v in hits.items() if v}, {"chat.lua": 1})
        send = function_bodies(code_of(ADDON / "chat.lua"))["send"]
        self.assertIn("C_ChatInfo.SendChatMessage(msg, chatType)", send)

    def _calls_only_from_clicks(self, pattern, allow_slash=None):
        for f in our_lua():
            code = lua_without_comments(f.read_text())
            for m in re.finditer(pattern, code):
                line_start = code.rfind("\n", 0, m.start()) + 1
                stmt = code[line_start:code.find("\n", m.end())]
                if stmt.lstrip().startswith(("function ", "local function ")):
                    continue
                ctx = code[max(0, m.start() - 400):m.start()]
                last_script = ctx.rfind("SetScript(")
                in_click = last_script >= 0 and ctx[last_script:].startswith('SetScript("OnClick"')
                in_slash = bool(allow_slash) and allow_slash in code[max(0, m.start() - 120):m.start()]
                self.assertTrue(in_click or in_slash,
                                f"{f.name}: {m.group(0)} outside a click or slash path: {stmt.strip()}")

    def test_post_only_from_click_or_slash(self):
        self._calls_only_from_clicks(r"\bDP\.chat\.post\s*\(", allow_slash='elseif cmd == "post" then')
        # chat.send is only used inside chat.post
        for f in our_lua():
            if f.name != "chat.lua":
                self.assertNotRegex(code_of(f), r"\bchat\.send\b|\bsend\s*\(", f.name)
        post = function_bodies(code_of(ADDON / "chat.lua"))["M.post"]
        self.assertIn("send(chatType, l[2])", post)

    def test_ready_pull_only_from_clicks(self):
        self._calls_only_from_clicks(r"C_PartyInfo\.DoReadyCheck\s*\(")
        self._calls_only_from_clicks(r"C_PartyInfo\.DoCountdown\s*\(")

    # Restricted/protected functions we call directly, and what we know about each from the
    # real client. Anything else in RestrictedAPI.tsv must go through a secure action.
    DIRECT_OK = {
        "C_PartyInfo.DoReadyCheck": "works from a button click (in game, 2026-12-21)",
        "C_PartyInfo.DoCountdown": "works from a button click (in game, 2026-12-21)",
        "C_ChatInfo.SendChatMessage": "from a click; raid posting NOT yet confirmed in game",
    }

    def test_restricted_api_only_where_known_to_work(self):
        restricted = {}
        for line in (CACHE / "RestrictedAPI.tsv").read_text().splitlines():
            if line and not line.startswith("#"):
                name, flags, _ = line.split("\t")
                restricted[name] = flags
        self.assertIn("SetRaidTarget", restricted, "SetRaidTarget is protected (ADDON_ACTION_FORBIDDEN in game)")
        self.assertIn("PlaceRaidMarker", restricted)
        used = set()
        for f in our_lua():
            code = code_of(f)
            for name in restricted:
                if re.search(r"(?<![\w.:])" + re.escape(name) + r"\s*\(", code):
                    used.add(name)
        self.assertEqual(sorted(used - set(self.DIRECT_OK)), [],
                         "restricted functions called directly; use a secure action instead")

    def test_events_never_post_or_mark(self):
        bodies = {}
        for f in ("core.lua", "detect.lua"):
            bodies.update(function_bodies(code_of(ADDON / f)))
        for name, body in bodies.items():
            if name.startswith(("handlers.", "M.on")):
                self.assertNotRegex(body, r"chat\.post|SendChatMessage|DoReadyCheck|DoCountdown|SetRaidTarget",
                                    f"{name} reaches a send")

    def test_world_markers_are_secure_only(self):
        ui = (ADDON / "ui.lua").read_text()
        self.assertIn('"SecureActionButtonTemplate"', ui)
        self.assertIn('SetAttribute("type", "worldmarker")', ui)
        self.assertIn('SetAttribute("type", "raidtarget")', ui)
        self.assertIn('RegisterStateDriver(strip, "visibility", "[combat] hide; show")', ui)
        # secure buttons hang off the strip (parented to UIParent), never the main window
        for m in re.finditer(r'CreateFrame\("Button", [^,]+, (\w+), "SecureActionButtonTemplate"\)', ui):
            self.assertEqual(m.group(1), "strip", m.group(0))
        self.assertIn('strip = CreateFrame("Frame", "DadPugsMarkerStrip", UIParent)', ui)
        # never replace a secure button's OnClick
        self.assertNotRegex(ui, r'SecureActionButtonTemplate"\)[^\n]*\n(?:[^\n]*\n){0,30}?\s*b:SetScript\("OnClick"')

    def test_no_emdash(self):
        paths = our_lua() + [ADDON / "DadPugs.toc", REPO / "README.md", REPO / "CLAUDE.md", REPO / "STATUS.md"]
        paths += list((REPO / "tests").glob("*.py")) + list((REPO / "tests" / "lua").glob("*.lua"))
        paths += [REPO / "tools" / "release.sh", REPO / "tools" / "fetch_icons.py"]
        for p in paths:
            if p.exists():
                self.assertNotIn(EMDASH, p.read_text(), str(p))

    def test_us_spelling(self):
        brit = re.compile(r"\b(colour|centre|organis|behaviour|favourite|recognis|analys(e|ing)|licence|catalogue|practis)\w*", re.I)
        for p in our_lua() + [REPO / "README.md", REPO / "CLAUDE.md", REPO / "STATUS.md"]:
            if p.exists():
                self.assertIsNone(brit.search(p.read_text()), str(p))


class Manifest(unittest.TestCase):
    def test_toc(self):
        toc = (ADDON / "DadPugs.toc").read_text()
        self.assertIn("## Interface: 16001", toc)
        self.assertIn("## SavedVariables: DadPugsDB", toc)
        self.assertRegex(toc, r"## Version: \d+\.\d+\.\d+")
        listed = re.findall(r"^(\w+\.lua)\s*$", toc, flags=re.M)
        self.assertEqual(sorted(listed), sorted(p.name for p in our_lua()))
        self.assertEqual(listed[0], "data.lua")
        self.assertEqual(listed[-1], "core.lua")

    def test_fonts_shipped(self):
        ui = (ADDON / "ui.lua").read_text()
        for n in ("Geist-Regular.ttf", "Geist-SemiBold.ttf", "GeistMono-Regular.ttf"):
            self.assertTrue((ADDON / "media" / n).stat().st_size > 10000, n)
            self.assertIn(f'"{n}"', ui, f"ui.lua references {n}")
        self.assertIn("SIL Open Font License", (ADDON / "media" / "OFL.txt").read_text())

    def test_boss_icons_are_loadable_tga(self):
        icons = re.findall(r'icon = "(\w+)"', (ADDON / "data.lua").read_text())
        self.assertEqual(len(icons), 8)
        for key in icons:
            d = (ADDON / "media" / "bosses" / f"{key}.tga").read_bytes()
            idlen, cmap, kind, _, _, _, _, _, w, h, bpp, desc = struct.unpack_from("<BBBHHBHHHHBB", d, 0)
            self.assertEqual((kind, w, h, bpp), (2, 64, 64, 32), f"{key}.tga: uncompressed 64x64 32-bit")
            self.assertEqual(len(d), 18 + 64 * 64 * 4, f"{key}.tga size")


if __name__ == "__main__":
    unittest.main()
