# DadPugs

A WoW: Forever addon for leading pug raids. Only the raid leader needs it. Everyone else gets plain raid chat, so a pug who has never seen a boss still knows what to do.

Raids so far: **The Barrow Deeps** (8 bosses; Umbrinoth isn't included).

## What it does

- **Knows where you are.** Type `/dp` to open it any time. It also opens on its own when you zone into a raid it knows and you have lead or assist. Pulling a boss or targeting one (council members too, like Broodweaver Arrax) selects that boss. A kill marks the boss done, moves to the next one and makes the Post button pulse. It never posts by itself.
- **One-click instructions.** Post sends the selected boss's text: a raid warning title (`{skull} CHILLHOWL - READ RAID CHAT {skull}`), then short action-first lines in raid chat. Without lead or assist, the title goes to raid chat instead. Posting is off in combat, so post before the pull.
- **Editable text with the limits built in.** Each boss's text is 255 bytes max, with one `/rw` title line first and the rest `/ra`. The editor counts bytes live, says what's wrong, and won't save text that breaks a rule. Reset to default puts the built-in text back. No macros needed.
- **Marker setup.** Bosses with assigned spots get a SETUP strip under the window, one row per marker with a short note on where it goes:
  - Del'lynar Songwood: circle on the boss's spawn, square toward the door, triangle and diamond 8 yards to either side for the two soak groups, plus the matching raid icons for each group's tank.
  - Ravus and Darlissa: world triangle and diamond at each boss's end of the room, plus the same two raid icons for the charm baiters (any DPS, never a tank or healer).
  - Sonya Darkhallow: world triangle, diamond and circle, the tank spot for each phase and where the raid stacks for that phase's Darkness (75%, 50%, 25%).
  World markers: click, then click the ground; right-click removes one, and Clear markers removes them all. Raid icons: target the player, then click; right-click removes it. The strip hides in combat.
- **Pull tools.** Ready check and a 10 second pull timer.
- **Window size.** The `-` and `+` buttons in the header (or `/dp scale 0.8`) size the window from 60% to 160%, on top of the game's UI scale. The setup strip follows.
- **Leader notes.** A private notes box per boss, prefilled with setup reminders. Only you see it.
- **Boss icons.** The game's own Encounter Journal portrait when the client has one, otherwise a bundled image.

## Commands

`/dp` (or `/dadpugs`) opens or closes the window. `/dp help` lists the rest: `post`, `scale 0.6-1.6` (window size), `reset` (kills), `auto` (auto-open on/off), `icons` (in-game portraits or bundled images). If another addon also claims `/dp`, `/dadpugs` always works.

## What it never does

It only sends raid chat, ready checks, pull timers and markers, and only when you click a button or type a command. Nothing fires from a timer or a boss event. No whispers, invites, addon messages or automated input.

## Install

Download the zip from Releases, extract the `DadPugs` folder into your Forever client's `Interface/AddOns/` folder, then fully restart the game.

## Credits

- Fallback boss images: [Method.gg](https://www.method.gg/wow-forever/raids/the-barrow-deeps/) Barrow Deeps guides, resized to 64x64. The fight write-ups there were also the starting point for the default text.
- Fonts: [Geist](https://vercel.com/font) (SIL Open Font License, `media/OFL.txt`).
- Colors: [Dracula](https://draculatheme.com/spec) (MIT), dark mode per the spec: Background Dark and Darker surfaces, functional colors for borders and indicators, and every text color at 4.5:1 contrast or better.
