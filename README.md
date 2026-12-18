# XpieUI

An addon family for every version of WoW: a settings shell plus modules that make popular addons look like part of Blizzard's native interface. Ported from XpieHUD.

## Game versions

The shell's one toc, `XpieUI.toc`, lists every game version on its Interface line: Forever 16001, Retail 120107, Classic Era 11509, TBC Anniversary 20506, Mists Classic 50504. No per-version tocs (`XpieUI_Vanilla.toc` etc.): WoW Forever picks one up and marks the addon incompatible. Code checks `XpieUI.GAME` / `IS_RETAIL` / `IS_FOREVER` / `IS_CLASSIC` (Core.lua); `/xui status` shows which game it found. So far only Forever is tested, and the modules have only a Forever toc until each is checked on another version.

Upgrading from 0.12 (`XpieUI-Forever` folders): the folders are now `XpieUI` and `XpieUI_<Name>`, and settings are saved as `XpieUIDB`, so 0.13 starts with default settings. Delete the old `XpieUI-Forever*` folders (Tools/deploy.sh does) and restart WoW.

## Addons

`XpieUI` is the shell: the settings window (`/xui`), the shared saved settings, and the native panels and widgets the modules use. Each module is its own addon that depends on the shell, so you can pick which ones load in the AddOns list (they're grouped under XpieUI). The General page of `/xui` has the same on/off switches. Either way, it takes a `/reload`.

| Module (folder) | Styles | Status |
|---|---|---|
| Zygor Guides (`XpieUI_Zygor`) | ZygorGuidesViewerForever | Deliveries 1–3 done |
| RestedXP Guides (`XpieUI_RestedXP`) | RXPGuides (its standard guide window, both step anchors; the V2 beta window keeps its own look) | Native panel, section headers for the guide name and step labels, tooltip-style step list (background and border opacity), text-only step boxes, Zygor-style scrollbar, Zygor step colour, gold waypoint arrow, Active Targets and Active Items windows as label rows over tooltip boxes |
| Quest Windows (`XpieUI_Quest`) | Blizzard's quest, gossip and book windows (not compatible with quest-window replacements such as DialogueUI or Immersion: you choose one at login, and picking the other addon turns this module off) | Deliveries 1–6 done: module choice, shared window position, font size, hide UI while talking, keyboard controls, speaker camera, Spoken integration (controls on the windows, highlighted words, a small box for a line that outlasts its window) ([plan](docs/quest-plan.md)) |
| Fishing (`XpieUI_Fishing`) | The Fishing Log only (`FishingLog.lua`): its on-screen window's frame style and opacity, background colour and opacity, a plain icon frame, frenzy glow on or off | Reworked 2026-12-14 (Forever Fishing and Go Fishing dropped); untested |
| ForeverCore (`XpieUI_ForeverCore`) | cjber's addons built on ForeverCore: one ForeverCore settings page, a tab and a file per addon (`ForeverCore.lua` builds the page). Tweaks Forever (`TweaksForever.lua`, first tab): its range strip's offset under the swing timer, width, scale, segment height and unsquashed segment art (end cap width), and the band label above/below/hidden with its own offset and font size, plus the segment names' size, always shown with "No Target" when idle; its quest XP on the XP bar kept under the bar's border and dividers, in a bright colour of your choice. `/xui rangestrip` and `/xui questxp` check them | Range strip and quest XP done (confirmed in game) |
| Questie (`XpieUI_Questie`) | Questie's quest tracker: the quest tracker's gold header bar with your own text, Questie's options as the settings gear at its left end and a minimise button at its right (folded, the header keeps its place and width); a background of your choice (Tooltip, Dialog, Quest Tracker, Window, Action Bar or none) in place of Questie's, starting just left of the quest titles, so the quest focus, play and +/- icons sit outside it, laid out from the title leftwards (bigger than Questie's; +/- can be hidden). `/xui questie` checks it | Done (confirmed in game) |

A module only runs when the addon it styles is loaded. Settings live in the shell's `XpieUIDB`, so a module keeps its settings while it's turned off.

Upgrading from 0.10 (one addon with built-in plugins): install all the folders and restart WoW (new addons need a restart, not a `/reload`). A plugin you had turned off in XpieUI's settings is turned off in the AddOns list instead, with a note in chat.

## Panels (core)

The **Panels** page of `/xui` makes free-standing art panels from Blizzard's own frame art: Action Bar (the frame behind action bar 1), Tooltip, Dialog, Quest Tracker or Window. Each panel has a name, look, opacity, X/Y position, width, height, layer (strata) and level. Unlock Panels (or `/xui panels`) shows a mover over each panel: drag to move, drag the corner grip to resize, click to pick it on the settings page. These panels don't anchor or snap to anything; panels that follow another addon's window belong to that module (`Core/AddonPanels.lua`).

## Tweaks and Bar Stack (core)

The General page of `/xui` has three more tabs for the game's own HUD:

- **Tweaks** (`Core/XpieuiTweaks.lua`): the folding bag bar (no bar art, an arrow folds it to backpack and keyring, follows Edit Mode's Direction, and sits in front of action bar 1's gryphons); the addon button drawer (`Core/AddonBar.lua`).
- **Action Bars** (`Core/ActionBars.lua`, the only place action bar settings live): a section per action bar from 2 up: Show Bar (the game's own setting), Bar Art (action bar 1's frame, drawn by XpieuiTweaks.lua) and its opacity, and Mini Menu Look (each button on the micro menu's button background, the icon inside, its built-in border trimmed): Icon Size, Blend Icons (the icons' black shows the frame through), Bar Art Padding (the micro menu's own panel, ending at the last shown button) and Scale (1% steps on top of Edit Mode's size). Button count stays Edit Mode's. Done (confirmed in game).
- **Bar Stack** (`Core/BarStack.lua`), one column, top to bottom: our own **cast bar** (always shown on a solid black background, the game's cast bar art while casting, name and time inside the bar; Blizzard's cast bar faded out), then the **XP bar** (Edit Mode's Status Bar 2) and the **reputation bar** (Status Bar 1). Each bar has its size in pixels, then its own X/Y from the screen's centre (never anchored to another bar), then its text: always shown, X/Y offset, font size, colour and opacity. One Stack Layer setting for all three. Then the game's **swing timers** (Forever): their width (Tweaks Forever's range strip follows it), and their time and label texts' X/Y offset and font size.

## Develop and test

- Each addon is a folder at the repo root, named like its `.toc`: `XpieUI/` and `XpieUI_<Name>/`. A new module only needs a folder with `## Dependencies: XpieUI`, `## Group: XpieUI`, and a `RegisterPlugin` call with `module = addonName` (see `XpieUI/Core/Plugins.lua`). The rest of the repo (docs, tools) never ships.
- `Tools/deploy.sh` copies every addon folder into `/Applications/World of Warcraft/_forever_/Interface/AddOns/` (or the first Windows path it finds; set `WOW_FOREVER_ADDONS` to use another AddOns folder). Then `/reload` in game, or restart WoW if files or addons were added.
- Build plan: [docs/plan.md](docs/plan.md).

## Slash commands

| Command | |
|---|---|
| `/xui`, `/xpieui` | Open or close the settings window (also reachable from Options > AddOns > XpieUI) |
| `/xui status` | Each module's state |
| `/xui panels` | Unlock or lock the art panels for dragging |
| `/xui reset` | Reset all settings (type twice) |
| `/xui rxp` | Check the RestedXP module can see RestedXP (testing) |
| `/xui zygor` | Check the Zygor module can see Zygor (testing) |
| `/xui zygorpos` | Report Zygor's window position and clamping (testing) |
| `/xui drawer` | List the addon button drawer's buttons and the compartment entries it skipped as already there (testing) |
| `/xui arrowdebug` | Report Zygor arrow state changes in chat (troubleshooting) |
| `/xui icons` | List settings icons this client hasn't got |
| `/xui fishinglog` | Check the Fishing module can see The Fishing Log's window (testing) |
| `/xui follow zygor` / `rxp` | Shortest Path Forever: follow Zygor's / RestedXP's guide on or off (the "Follow Zygor" / "Follow RXP" macros; Make Macros on the ForeverCore page's Shortest Path tab) |
| `/xui forever` | List the Forever box under the quest list (testing) |
| `/xui rangestrip` | Check the ForeverCore module can see Tweaks Forever's range strip, with the art's sizes (testing) |
| `/xui questxp` | Check Tweaks Forever's quest XP overlay and the status bars' layers (testing) |
| `/xui swing` | List the swing timers' sizes and texts (testing) |
| `/xui questie` | Check the Questie module can see Questie's tracker (testing) |
