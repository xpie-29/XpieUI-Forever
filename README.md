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
| Fishing (`XpieUI_Fishing`) | ForeverFishing and TheFishingLog, either or both: one module, one settings page each (`ForeverFishing.lua`, `FishingLog.lua`) and the Go Fishing hub (`GoFishing.lua`, the "Go Fishing" macro and `/xui fish`) | Go Fishing works; The Fishing Log's board shows Forever Fishing's rows; restyling the board is next |
| ForeverCore (`XpieUI_ForeverCore`) | cjber's addons built on ForeverCore: one ForeverCore settings page, a tab and a file per addon (`ForeverCore.lua` builds the page). Tweaks Forever (`TweaksForever.lua`, first tab): its range strip's offset under the swing timer, width, scale, segment height and unsquashed segment art (end cap width), and the band label above/below/hidden with its own offset and font size, plus the segment names' size. `/xui rangestrip` checks it | Range strip built, untested |

A module only runs when the addon it styles is loaded. Settings live in the shell's `XpieUIDB`, so a module keeps its settings while it's turned off.

Upgrading from 0.10 (one addon with built-in plugins): install all the folders and restart WoW (new addons need a restart, not a `/reload`). A plugin you had turned off in XpieUI's settings is turned off in the AddOns list instead, with a note in chat.

## Panels (core)

The **Panels** page of `/xui` makes free-standing art panels from Blizzard's own frame art: Action Bar (the frame behind action bar 1), Tooltip, Dialog, Quest Tracker or Window. Each panel has a name, look, opacity, X/Y position, width, height, layer (strata) and level. Unlock Panels (or `/xui panels`) shows a mover over each panel: drag to move, drag the corner grip to resize, click to pick it on the settings page. These panels don't anchor or snap to anything; panels that follow another addon's window belong to that module (`Core/AddonPanels.lua`).

## Develop and test

- Each addon is a folder at the repo root, named like its `.toc`: `XpieUI/` and `XpieUI_<Name>/`. A new module only needs a folder with `## Dependencies: XpieUI`, `## Group: XpieUI`, and a `RegisterPlugin` call with `module = addonName` (see `XpieUI-Forever/Core/Plugins.lua`). The rest of the repo (docs, tools) never ships.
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
