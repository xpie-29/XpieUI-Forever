# Setup snapshot (2026-12-14)

Source material for the setup guide: every setting in the reference install that differs from an addon's defaults, read from `WTF` and the AddOns folder. Not shipped.

## Addons enabled

| Addon | Version | Where to get it |
|---|---|---|
| XpieUI + XpieUI_Zygor, XpieUI_Quest, XpieUI_Questie, XpieUI_ForeverCore | 0.13.0 | (ours) |
| Zygor Guide Viewer (Forever) | 1.6 | zygorguides.com (Zygor's own client, not CurseForge) |
| Shortest Path Forever | 1.59.3 | CurseForge 1708599 (cjber) |
| Tweaks Forever | 2.9.35 | CurseForge 1708506 (cjber) |
| ForeverCore | 1.18.10 | CurseForge 1796337 (cjber; also embedded in the two above) |
| Questie, QuestieDB, QuestieTrace | DB 1.1.14, Trace 1.15.0 | ? (Questie's title says "game client not supported") |
| Spoken + Spoken_Quests/Places/Bosses/Readables, the audio packs, SpokenContributions | 3.14.0 | ? (no CurseForge ID in its toc) |
| Auctionator | 359 | CurseForge (defaults) |
| BugSack + !BugGrabber | 12.1.13 | CurseForge 6273 (defaults) |

Off: Prat-3.0 (tainted the party frames; XpieUI's Chat tab replaces it), RestedXP, Fishing modules.

## XpieUI (`/xui`)

- **Tweaks**
  - Folding bag bar: on, folded, in front.
  - Addon drawer: on, 1 row x 5 columns, grows left and up, locked.
- **Action Bars**
  - Bar Art is on for every bar 2-8.
  - Bar 2: Icon Size 51, Art Padding -10.
  - Bar 3: Mini Menu Look, Icon Size 60, Blend Icons, Art Padding -8.
- **Bar Stack**
  - Cast bar: on, 736x16 at (1, -399), cap 2, background 100, text size 9, Blizzard's cast bar hidden, layer "game".
  - XP and reputation bars: 289x19 at (146, -458) and (146, -475), text always shown, size 10, white at 90%.
  - Swing timers: width 375; time text X -12, Y -1, size 9; label text X -6, Y -1, size 9.
- **Chat**
  - Unclamp: on.
  - Hide Chat Buttons: on.
  - Edit Box Frame: on, look Tooltip, opacity 100.
  - Custom Width: off.
- **Panels**

  | Panel | Look | Size | Position | Layer | Level |
  |---|---|---|---|---|---|
  | Range Timer | Action Bar | 299x44 | 146, -467 | BACKGROUND | 5 |
  | Bag Bar | Action Bar | 89x44 | 337, -466 | BACKGROUND | 5 |
  | Cluster BG | Tooltip | 749x88 | 6, -448 | BACKGROUND | 1 |
  | Bar Stack | Action Bar | 387x46 | 190, -427 | BACKGROUND | 10 |

- **Zygor module**
  - Style xpieui, gold arrow.
  - Panel: Quest Tracker look, opacity 0, border on, padding 6, header "Leveling Guide".
  - List opacity 40, list border 40, step alpha 40, tab glow 20.
- **Quest Windows**
  - Font size 110%.
  - Keyboard controls, speaker camera and Hide UI While Talking: on.
  - Spoken: on, highlights white / gold, box unlocked (bottom left).
- **Questie module**
  - Header on, text "Quest Journal".
  - Background Tooltip at 40%, buttons outside.
  - Bigger buttons +9, hide +/-, icon X offset 10, spacing 2.
- **ForeverCore module**
  - Range strip: Y 37, scale 110, cap width 8, segment art fixed.
  - Band label below, size 9.
  - Names size 9, always shown, "No Target" as text.
  - Quest XP bright, colour a335ee.

## Zygor (non-default)

- **Waypoint Arrow:** Enable Waypoint Arrow off (Shortest Path Forever guides); Arrow style XpieUI.
- **Display:** Lock viewer on; minimap button off.
- **Step Display:**
  - Manual vertical step resizing on, height 100.
  - Show strategies for all roles off.
  - Sync & Share off, Sync party progress off.
- **Automation:** all off: auto accept/turn-in, auto gossip, auto sell greys, Sell Grays button, auto buy.
- **Action Buttons:** Action Bar off, with all four buttons off; raid marker on click off.
- **Maps:** all off: ant trails, reveal map, map markers, highlight flight paths, Zygor dungeon map.
- **Notification:** Notification system off; Hide Notifications When Viewer is Closed off.
- **Extras:** all off: chat messages, quest chains (beta), mouse-over target markers, sparkles, guide rating, level-up announce.
- **Travel System:** left at its default (on, Advanced).

## Shortest Path Forever (`/path`, non-default)

- Turned on: Follow Zygor guides and Show the compass (needs Enable journeys, which is on by default).
- Turned off:
  - Show direction arrow;
  - Show the journey tracker;
  - Let guides set TomTom waypoints;
  - Follow RestedXP, Guidelime and Mountbound guides;
  - Use Water Walking and Levitate;
  - What's new.
- Guidance: Zygor's arrow and SPF's arrow are both off. The compass and the map and minimap lines guide.

## Tweaks Forever (`/tweaks`, non-default)

- Turned on: Hide macro names.
- Turned off, in four groups:
  - Gear and bags:
    - Sort gear into named groups;
    - Keep swapped weapons;
    - Junk coin on grey items;
    - Reagent bag in combined bag;
    - Gather grouped gear in bags.
  - Vendors and loot: Repair automatically, Repair with guild funds, Faster auto loot.
  - Fishing and camps:
    - Double right-click to fish, Put on a lure first, Warn about a missing lure;
    - Explain campsite benefits, Announce camp benefits.
  - Maps, quests and spells:
    - Dungeon interior maps, Zone level ranges on the map;
    - Nearest quests first, Show quest levels (and in dialogs), Abandon multiple quests;
    - Future spells in spellbook;
    - What's new.
- On (the range strip and quest XP that XpieUI styles): range strip with names and label, quest XP bar, quiet errors, move windows, camera zoom, map coords, Questie pins.

## Questie (profile "XpieUI")

- **Tracker**
  - Hide Tracker Sizer on; growth Down & Left; manual size 273x458; anchored top right.
  - Background and border on, black at 39%.
  - Fonts: header 13, titles 12, objectives 12.
- **Icons:** Objective Icon Theme Blizzard; Objectives off.
- **General:**
  - Minimap button off, map coordinates off, ShutUp on.
  - Low level quests: show all.

## Spoken

- Narrator style: XpieUI.
- Minimap button hidden.
- Places autoplay on explored subzones; Readables: read whole book, autoplay.
- Quest tracker play button off.

## Game settings (CVars)

- **Display:** UI scale 0.79; text size 1.14; quest text contrast 4 (dark).
- **Interface:**
  - Tutorials off, loading tips off, all toasts off, guild member notify off.
  - Free bag slots, target of target, swing timer and cooldown numbers on.
  - Proc glow opacity 0.4; local time.
- **Loot:** auto loot on.
- **Names:** NPC names off (interactive, hostile, special); own surname off.
- **Nameplates:**
  - Enemies, friendly players (name only, class coloured), and enemy pets, guardians and totems.
- **Camera and combat:** max zoom 2.6; floating combat text on; soft target interact range 30.
- **Action bars:** bars 2 and 3 on.
- **Raid frames:** class colours and power bars on.

## Edit Mode

Two layouts, "XpieUI" and "XpieUI Gamepad". The guide should ship the export strings (Edit Mode > Copy to Clipboard).

## Bindings and macros

- **Bindings:**
  - Q/E strafe, A/D turn; mouse 4 map, mouse 5 autorun; B all bags.
  - `;` Questie Journey.
  - Ctrl-1..5 for action buttons 6-10; Alt-1..5 and Shift-1..5 for bar 2.
- **Macros:** Go Fishing (`/xui fish`), ForeverFish Cast and Lure, Attack (mouseover Hunter's Mark and pet attack).
