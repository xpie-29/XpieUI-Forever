# Settings kit

A shared set of settings components, so every XpieUI window (the shell's
settings, each compatibility module's page, and any module window like
Zygor's guide menu) looks and behaves the same. The look comes from OpenMap's
settings panel (`OpenMap/Map/Panel.lua`), which builds a native-looking panel
from Blizzard's own art. This doc lists what each part uses, how it maps onto
our current widgets (`Core/Widgets.lua`, `Core/Settings.lua`), and a plan.

We reuse Blizzard art names and layout ideas only, not OpenMap's code.

## The look, part by part

Colours OpenMap uses on top of Blizzard's art:

| Name | RGB | Used for |
|---|---|---|
| Bronze | 0.66, 0.49, 0.28 | rules (at 50%), tile edges |
| Lit | 1, 0.82, 0.30 | lit tile edges, tooltip titles |
| Head | 0.96, 0.80, 0.50 | section headings |
| Face | 0.08, 0.06, 0.04 at 92% | tile and scroll-track backgrounds |

| Part | Blizzard art / template | Details | Fallback |
|---|---|---|---|
| Window frame | `NineSlicePanelTemplate` with the `ButtonFrameTemplateNoPortrait` layout (the world map's metal border) | Has its own 21px title bar. Background: `Interface\FrameGeneral\UI-Background-Rock`, tiled, under a 45% black shade so small text reads. | `UI-DialogBox-Gold-Border` over `UI-DialogBox-Background-Dark`, with the `UI-DialogBox-Header` plate for the title |
| Title | `GameFontNormal` (gold) | Centred in the title bar, `TOP 0,-4`. Version after it in a muted tan (`|cff998866`). | On the header plate |
| Close | `UIPanelCloseButton` | `TOPRIGHT 1,0`, hit rect 4px larger all round, above everything. Escape closes. | - |
| Tabs | `MinimalTabTemplate` (Forever's own options tabs) | Width `max(84, text + 40)`, 2px apart, `SetSelected` on the open one, `IG_CHARACTER_INFO_TAB` sound. A 1px bronze rule under the row. | `UIPanelButtonTemplate`, the open one highlight-locked |
| Section heading | `GameFontNormal` in Head colour | A 1px bronze rule from the end of the text to the column's edge. 10px space above, 22px row. | - |
| Check box | atlases `checkbox-minimal` (normal, pushed; highlight at 25% ADD), `checkmark-minimal`, `checkmark-minimal-disabled` | 20px. The same box as Forever's own options. | `UICheckButtonTemplate` at 22px |
| Option row | box, 16px icon, `GameFontHighlight` label | Icon in the action-button frame (`UI-HUD-ActionBar-IconFrame` plus its `-Mask`), 4px from the box. Label wraps. An optional note, a second line in `GameFontNormalSmall` (gold). The whole row clicks the box and shows `UI-QuestTitleHighlight` (ADD) on hover. Row height 22. | Icon frame: `UI-Quickslot2` |
| Slider row | icon and label on one line, `MinimalSliderWithSteppersTemplate` under it | Steppers ‹ ›, the value right of it in gold (the template's Right label formatter), height 28. A slider that resizes its own window only saves on release. | Classic `UI-SliderBar` with a value text |
| Action tile | `BackdropTemplate` face + 1px edge | Face colour, Bronze edge (Lit while on). 26px framed icon at the top, `GameFontHighlightSmall` label under it. While on: `CheckButtonHilight` (ADD) glow. While off: icon desaturated at 55%. Hover: a 14% warm highlight. | - |
| Button | `UIPanelButtonTemplate` | e.g. Defaults, Reset size and place, 22px tall. | - |
| Scroll | plain `ScrollFrame`, slim `Slider` track | 10px track in Face colour, `UI-ScrollBar-Knob` thumb, mouse wheel 45px a step. Only the body scrolls; title, tiles and tabs stay put. | - |
| Footer hint | `GameFontDisableSmall` | One line at the bottom left, clear of the resize grip. | - |
| Tooltips | `GameTooltip` | Title in Lit, lines wrap; the key part of "Right-click: ..." lines in gold. | - |
| Layout | two columns | Whole sections split between the columns so they're as even as possible, measured after text wraps. The window can be resized and reflows. | - |

## How it maps onto ours

| Ours today | Kit |
|---|---|
| `DialogBorderTranslucentTemplate` window, "XpieUI Forever" title | Map-window nine-slice, rock background, title in its title bar |
| Red Game Menu buttons in a sidebar, one per module | Minimal tabs across the top (or keep a sidebar for modules, with tabs for each module's own sections; see open questions) |
| Inner `OptionsFrame` boxes around sidebar and page | No inner boxes; sections are marked by heading + rule |
| `Header` (gold text) | `Section`: Head-colour text and bronze rule |
| `Checkbox`: 32px `UI-CheckBox`, description text under every option | 20px minimal check box, icon, label; description moves to the tooltip, with an optional short note line |
| `CheckGrid` | Two-column layout does this for every section |
| `Slider`: label left, slider right | Icon and label above, slider with value under it |
| `Dropdown`, `TextInput`, `ColorChoice` | Same controls, row layout and spacing of the kit |
| Gamepad focus arrow, `bind` get/set, our own choice list | Kept as they are: every kit control still registers a focus stop |

## Proposed API

Built on the current page kit so modules change little:

```lua
local win  = XpieUI:NewWindow({ title = "XpieUI Forever", version = addon.version,
                                width = 700, resizable = true })
local tab  = win:Tab("Look")                 -- MinimalTabTemplate
tab:Section("Unexplored areas")              -- heading + bronze rule
tab:Check({ key = "darken", label = "Darken unexplored areas",
            icon = "INV_Misc_Map_01", note = "...", tip = "..." })
tab:Slider({ key = "zoom", label = "Deepest zoom", icon = "...",
             min = 1, max = 64, step = 1, format = "%dx", onRelease = false })
tab:Dropdown({ ... })  tab:TextInput({ ... })  tab:Color({ ... })
tab:Button("Defaults", onClick)
win:Tiles({ { label = "Find me", icon = "...", run = fn, lit = fn } })
win:Hint("A star puts that action on the map as a button of its own.")
```

- `XpieUI.Kit` also exposes the pieces on their own (`Kit.Frame(f)`,
  `Kit.Section(parent)`, `Kit.CheckBox(parent)`, `Kit.IconFrame(tex)`,
  `Kit.SliderRow(...)`, `Kit.Tile(...)`, `Kit.Tip(...)`). Module windows like
  the Zygor guide menu can then use them directly.
- Sections flow into two columns automatically; a page can ask for one.
- Every control registers its gamepad focus stop, as today.

## Plan

1. **Kit core** (`Core/Kit.lua`): the colours, `Frame`, `Section`, `CheckBox`,
   `IconFrame`, `SliderRow`, `Tile`, `Tip`, each with its fallback.
2. **Page layout**: two-column section flow, the option row (box, icon,
   label, note, whole-row hit and highlight), tooltips instead of
   description lines.
3. **Window**: nine-slice frame, title bar, close, tabs, scroll body, hint,
   resize. Gamepad zones carried over.
4. **Shell settings** moved onto it, then each module page (Quest, Zygor,
   RestedXP), picking an icon per option.
5. Optionally, module windows: e.g. the Zygor guide menu on the kit's frame
   in place of the Dialog border.

## Decisions (2026-11-29)

- **Modules:** a sidebar of modules (the red Game Menu buttons, kept), and
  tabs for each module's own sections.
- **Descriptions:** in the tooltip. With a controller, the focused option's
  explanation shows beside the window. A short gold note line under a check
  box where it matters (e.g. a module's status).
- **Icons:** every option has one, from Blizzard's `Interface\Icons`. Names
  this client lacks show the question mark and are listed by `/xui icons`.
- **Action tiles:** later.
- **Zygor guide menu:** on the kit too: `Kit.Frame` and title bar, `Kit.Tab`
  tabs on a bronze rule, columns and Home widgets on bronze-edged faces
  (the tile look), minimal check boxes in its options pages.
