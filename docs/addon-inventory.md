# Addon inventory

The addons in the test AddOns folder, sorted by what an XpieUI module would
do for them. Taken on 2026-11-29 from each addon's code (frames, backdrops,
fonts, templates, settings registration), not from playing with it, so a few
calls are marked uncertain. `XpieUI-Forever*` is skipped; sub-addons and
data or audio packs are listed under their parent.

**Treatment** means the addon draws its own windows, frames, fonts or art
that don't look like Blizzard's, so a module would restyle it. **Settings**
means it has a settings menu a module could move onto the settings kit.

| State | Meaning | Addons |
|---|---|---|
| A | Treatment, no settings | none |
| B | Treatment, has settings | Zygor\*, RestedXP\*, OneForAll, ForeverDungeonJournal, ForeverFishing, TheFishingLog, AllTheThings, Spoken (own windows), BtWQuests, RareScanner, Titan Panel, TomTom, SexyMap |
| C | No treatment, no settings | !BugGrabber, MacroAssistForever |
| D | No treatment, has settings | OpenMap, Auctionator, Baganator, Syndicator, BugSack, Prat-3.0, WhatsTraining, AdventureGuideForever, FieldGuideForever, LegacyForever, ShortestPathForever, SkillUpForever, TweaksForever, ForeverCore |

\* Already has a module.

## B: needs treatment, has settings

| Addon | What it is | Surfaces to treat | Settings | Notes |
|---|---|---|---|---|
| ZygorGuidesViewerForever | Leveling guides | Guide window, steps, menus, tooltips, fonts | AceConfig | XpieUI-Forever_Zygor |
| RXPGuides | RestedXP guides | Guide window, item/target buttons, menus, fonts | AceConfig | XpieUI-Forever_RestedXP |
| OneForAll | All-in-one companion (dungeons, loot, talents, books, professions, pets) | Big tabbed main window, popups, dungeon map, run tracker, info bar, minimap button, tooltips | Its own Settings tab in the main window | Builds on `BasicFrameTemplateWithInset`, then hides its NineSlice and draws its own skin; 48 `SetFont` |
| ForeverDungeonJournal | Dungeon boss/loot/quest journal | Journal window, quest-row menus, cards, tooltips | Blizzard Settings (canvas) | Dialog and tooltip backdrops throughout (645), own art |
| ForeverFishing | Fishing helper and journal | Hand-drawn windows: a 1148×768 settings window, journal, flyouts, catch recap | Its own custom options window (plus a Blizzard page that opens it) | A settings window to move onto the kit |
| TheFishingLog | Location fishing log | Journal and log windows, match/bounty frames, tooltips | Blizzard Settings (canvas) | 27 `BackdropTemplate` frames; one `PortraitFrameTemplate` (part native) |
| AllTheThings | Collection tracker | Main and mini list windows, edit boxes, tooltip model, minimap button | Blizzard Settings (canvas) | Windows on backdrops, no Blizzard frame templates |
| Spoken (+ Bosses, Places, Quests, Readables, audio packs) | Reads the game aloud | Dialogue-style player, minimal player, minimap and layout menus, profile window, Compendium, transcript | Its own panel inside Blizzard Settings; Spoken_Quests has an AceConfig dialog | The Quest module integrates Spoken's controls; its own windows aren't treated yet |
| BtWQuests | Quest-chain browser | Main window with its own metal frame art, dropdowns, tooltips | Options dropdown in its window | No Blizzard templates; BtWQuestsClassic is data only |
| RareScanner | Rare/treasure scanner | Alert button with model, Explorer window, loot bars | AceConfig | Explorer loot already uses NineSlice atlases |
| Titan Panel (+ plugins) | Info/launcher bars | Bars with Titan skins, plugin buttons, right-click menus, tooltips | AceConfig | TitanClassic and TitanRegen don't list Interface 16001 (likely don't load) |
| TomTom | Waypoints and arrow | The "crazy" arrow and the coordinate block only | Blizzard Settings | Everything else already native; low value |
| SexyMap | Minimap reskinner | Border presets, zone/clock buttons | AceConfig | Uncertain: it restyles the minimap by design; a module would add a native border preset |

## C: no treatment, no settings

| Addon | What it is | Notes |
|---|---|---|
| !BugGrabber | Error catcher (BugSack's backend) | Slash only |
| MacroAssistForever | Macro list and editor | `ButtonFrameTemplate` and friends; its monospace editor font is on purpose. Slash only |

## D: no treatment, has settings

| Addon | What it is | Settings | Notes |
|---|---|---|---|
| OpenMap | Seamless world map | Own map-style panel + Blizzard category | The settings kit's source |
| Auctionator | Auction House helper | Blizzard Settings | `ButtonFrameTemplate`, Dialog nine-slice |
| Baganator | Bags | Own customise dialog + Blizzard category | Default skin is Blizzard's; the optional dark skin is a choice |
| Syndicator | Item tracking, tooltip lines | Blizzard Settings | Search window on `ButtonFrameTemplate` |
| BugSack | Error viewer | Options tab in its window | `PortraitFrameTemplate`, `PanelTabButtonTemplate` |
| Prat-3.0 | Chat enhancement | AceConfig | Uncertain: a copy-chat popup on a backdrop |
| WhatsTraining | Trainer spell list | Own frame on `SettingsFrameTemplate` | Has a Forever-native layer |
| AdventureGuideForever, FieldGuideForever, LegacyForever, ShortestPathForever, SkillUpForever, TweaksForever | The Forever family | Blizzard Settings (via ForeverCore) | Built from Blizzard templates |
| ForeverCore | Shared library of the Forever family | Blizzard Settings | Not a user addon |

## Suggested module order

1. **OneForAll**: a big tabbed window opened often, its native frame art switched off on purpose.
2. **ForeverDungeonJournal**: a large journal built from dialog and tooltip backdrops.
3. **AllTheThings**: list windows open all the time while collecting.
4. **Spoken's own windows**: player, Compendium, menus; extends the Quest module's Spoken integration.
5. **ForeverFishing + TheFishingLog**: one fishing pass; ForeverFishing's settings window can move onto the kit.
6. **BtWQuests**: its own metal frame art.
7. **Titan Panel**: always on screen, small change (bar skin, menus, tooltips).
8. **RareScanner**: alert and Explorer window, seen when a rare appears.
9. **SexyMap**: a native border preset; uncertain value.
10. **TomTom**: arrow and coordinates only.
11. Last or never: the D and C addons (Prat's copy popup and Baganator's dark skin are the only possible touches).

For the settings kit, the Blizzard Settings and AceConfig pages of B-state
addons are candidates too, once each has a module.
