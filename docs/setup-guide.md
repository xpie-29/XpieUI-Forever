# Setting up XpieUI (WoW Forever)

This guide builds the XpieUI setup step by step:
- the game's own interface, restyled to look like one piece;
- Zygor guides with Shortest Path Forever doing the routing;
- the Questie tracker and voiced quests (Spoken).

It takes about 30 minutes. Do the steps in order, since later steps assume the earlier addons are there.

> **Draft.** Lines marked **TODO** still need an answer or a screenshot.

---

## Part 1: Install the addons

### 1.1 Get the CurseForge app

1. Download the CurseForge app from curseforge.com/download and install it.
2. Open it, pick **World of Warcraft**, and point it at your WoW folder.
3. The Forever game version keeps its addons in `World of Warcraft\_forever_\Interface\AddOns`.

> **TODO:** confirm how the app lists Forever (its own tab, or a custom folder) and add a screenshot.

### 1.2 Install from CurseForge

Search for each addon and install it:

| Addon | What it's for |
|---|---|
| **Tweaks Forever** | Quality-of-life tweaks. XpieUI styles its range strip and quest XP. |
| **Shortest Path Forever** | Routing: the fastest way to each guide step, with flight paths and boats. |
| **ForeverCore** | Shared library for the two above (they carry a copy too). |
| **BugSack** | Catches Lua errors quietly instead of popping up a window (installs BugGrabber with it). |
| **Auctionator** | Optional: auction house. |

### 1.3 Install the rest

- **Zygor Guides (Forever):** from zygorguides.com, using Zygor's own client. It needs a Zygor subscription. Install the Forever version.
- **Questie** (with QuestieDB and QuestieTrace): **TODO:** where to get the Forever build.
- **Spoken** (with Spoken Quests, Places, Bosses, Readables and their audio packs): **TODO:** where to get it.
- **XpieUI:** copy the `XpieUI` folder and the `XpieUI_*` module folders into `_forever_\Interface\AddOns`. **TODO:** the release download link.

### 1.4 Turn them on

At the character select screen, open **AddOns** and make sure these are ticked:
- XpieUI and its modules: Zygor, Quest Windows, Questie, ForeverCore.
- Zygor, Shortest Path Forever, Tweaks Forever, ForeverCore.
- Questie (with QuestieDB and QuestieTrace).
- All the Spoken entries.
- BugSack and BugGrabber.

Leave **Prat** off: it breaks the party frames on this client. XpieUI's Chat tab does the chat changes instead.

Log in. After installing new addons, always restart the game; a `/reload` isn't enough.

---

## Part 2: The game's own settings

Open **Options** (Esc > Options):

- **Graphics > UI scale:** on, at about 0.79. Adjust to taste: everything in this guide is placed for 0.79 on a 1440p screen.
- **Accessibility > Text size:** one step up (1.14).
- **Accessibility > Quest text contrast:** the darkest (black parchment).
- **Interface:**
  - Tutorials off.
  - Target of target on.
  - Show free bag slots on.
  - Cooldown numbers on.
- **Action bars:** bars 2 and 3 on (XpieUI can also do this; see 3.3).
- **Combat:** swing timer on.
- **Nameplates:**
  - Enemy nameplates on, with pets, guardians and totems.
  - Friendly players: name only, in class colours.
- **Controls:** auto loot on.

### Edit Mode

**TODO:** paste the "XpieUI" layout's export string here. Then: Esc > Edit Mode > Import, paste it, and pick it as the active layout.

---

## Part 3: XpieUI

Type `/xui` to open the settings.

### 3.1 General > Tweaks
- **Folding bag bar:** on. The arrow folds it down to the backpack and keyring.
- **Addon button drawer:** on, 1 row x 5 columns, growing left and up.

### 3.2 General > Action Bars
- **Bar Art:** on for each bar you use.
- **Action Bar 3** (pet and tracking buttons): Mini Menu Look on, Icon Size 60, Blend Icons on, Bar Art Padding -8.
- **Action Bar 2:** Icon Size 51, Bar Art Padding -10.

### 3.3 General > Bar Stack
- **Cast bar:** on, with Blizzard's cast bar hidden.
- **XP and reputation bars:** custom size and position, text always shown.
- **Swing timers:** width 375.

**TODO:** exact numbers, or leave them to the import.

### 3.4 General > Chat
- Unclamp From Screen: on.
- Hide Chat Buttons: on.
- Edit Box Frame: on.

### 3.5 Panels
These are four art panels behind the bottom cluster: Range Timer, Bag Bar, Cluster BG and Bar Stack.

**TODO:** leave these to the import (they depend on screen size).

### 3.6 Modules
- **Zygor:** the XpieUI style, gold arrow, "Leveling Guide" header.
- **Quest Windows:**
  - Font size 110%.
  - Keyboard controls, speaker camera and Hide UI While Talking on.
  - Spoken Integration on.
- **Questie:** header on with the text "Quest Journal", Tooltip background at 40%, buttons outside, hide +/-.
- **ForeverCore (Tweaks Forever):** range strip and quest XP styling on.

---

## Part 4: Zygor

Open Zygor's options from the gear on its window.

- **Waypoint Arrow:** turn **Enable Waypoint Arrow off**, because Shortest Path Forever guides instead. Set the arrow style to **XpieUI**, in case you turn it back on.
- **Display:** Lock viewer on; minimap button off.
- **Step Display:**
  - Manual vertical step resizing on, height 100.
  - Show strategies for all roles off.
  - Sync & Share off.
- **Automation:** everything off (auto accept and turn-in, dialog options, sell greys, buy items).
- **Action Buttons:** Enable Action Bar off.
- **Maps:** everything off (ant trails, reveal map, markers, flight path highlight, dungeon map).
- **Notifications:** off.
- **Extras:** everything off (chat messages, quest chains, target markers, sparkles, guide rating, level-up announce).

---

## Part 5: Shortest Path Forever

Type `/path` to open its settings.

- **Guidance > Guides:** **Follow Zygor guides: on.** This is the link to Zygor. Leave Enable journeys on as well.
- **Turn on:** Show the compass.
- **Turn off:**
  - Show direction arrow (the compass and map lines are enough);
  - Show the journey tracker;
  - Let guides set TomTom waypoints;
  - Follow RestedXP, Guidelime and Mountbound guides;
  - Use Water Walking and Levitate;
  - What's new.

Shortest Path Forever only follows a step while Zygor's guide window is open.

---

## Part 6: Tweaks Forever

Type `/tweaks`.

- **Turn on:** Hide macro names.
- **Turn off:**
  - **Gear and bags:**
    - Sort gear into named groups;
    - Keep swapped weapons;
    - Gather grouped gear in bags;
    - Junk coin on grey items;
    - Reagent bag in combined bag.
  - **Vendors and loot:** Repair automatically, Repair with guild funds, Faster auto loot.
  - **Fishing:** Double right-click to fish, Put on a lure first, Warn about a missing lure.
  - **Camps:** Explain campsite benefits, Announce camp benefits.
  - **Maps:** Dungeon interior maps, Zone level ranges on the map.
  - **Quests:** Nearest quests first, Show quest levels, Abandon multiple quests.
  - **Spells:** Future spells in spellbook.
  - What's new.
- **Keep on:** the range strip (with names and label) and the quest XP bar. XpieUI styles both.

---

## Part 7: Questie

Open Questie's options (`/questie`). Make a new profile called **XpieUI**.

- **Tracker:**
  - Hide Tracker Sizer on.
  - Growth direction Down & Left.
  - Background and border on, black at about 40%.
  - Fonts: header 13, quest titles 12, objectives 12.
- **Icons:** Objective Icon Theme Blizzard; Objectives off.
- **General:**
  - Minimap button off, map coordinates off.
  - Questie ShutUp! on.
  - Low level quests: show all.

---

## Part 8: Spoken

Open Spoken's settings.

- **Narrator style:** pick **XpieUI**. Lines that no quest window shows then appear in XpieUI's small box.
- **Contribute & Report:** tick Hide Voice Feedback Invitation (stops the chat message at login).
- **Minimap button:** off.

Back in `/xui` > Quest Windows > Spoken:
1. Turn **Lock Spoken Box** off.
2. Drag the box where you want it, and size it with its corner.
3. Lock it again.

---

## Part 9: Keybinds and macros (optional)

- `;` opens Questie's Journey.
- The **Go Fishing** macro: `/xui fish`.

---

## Checking it works

- `/xui status` lists each XpieUI module and whether it found its addon.
- If anything errors, open **BugSack** (its button is in the addon drawer) and copy the error.
