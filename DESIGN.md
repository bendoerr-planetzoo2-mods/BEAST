---
name: BEAST mods
description: Planet Zoo 2's own look, packed denser, visibly a mod
colors:
  rose-pink: "#E77C98"
  rose-pink-dark: "#AE6074"
  blush: "#FFC5C5"
  fern-green: "#596943"
  moss-dark: "#3C472E"
  meadow: "#899751"
  slate-blue: "#546A8C"
  slate-blue-dark: "#3A4C68"
  workshop-plum: "#6D5168"
  workshop-plum-dark: "#584254"
  cream-paper: "#FFF2DD"
  paper-shade-1: "#F1E3CE"
  paper-shade-2: "#E3D4C0"
  paper-shade-3: "#D5C5B1"
  paper-disabled: "#F7E9D4"
  ink-brown: "#725B4A"
  ink-soft: "rgba(114, 91, 74, 0.72)"
  ink-faint: "rgba(114, 91, 74, 0.45)"
  ink-line: "rgba(114, 91, 74, 0.14)"
  outline-dark: "#4E5B3C"
  outline-light: "#C7B5A3"
  pebble-grey: "#878D7E"
  state-positive: "#589690"
  state-warning: "#F09000"
  state-negative: "#E55454"
  medal-bronze: "#D4AF92"
  medal-silver: "#ABD5D9"
  medal-gold: "#E29741"
  sex-male: "#666584"
  sex-female: "#C27B84"
typography:
  page-title:
    fontFamily: "StandardFont"
    fontSize: "1.3333333333em"
    fontWeight: 700
  title:
    fontFamily: "StandardFont"
    fontSize: "1.1111111111em"
    fontWeight: 700
  body:
    fontFamily: "StandardFont"
    fontSize: "1em"
    fontWeight: 400
  body-strong:
    fontFamily: "StandardFont"
    fontSize: "1em"
    fontWeight: 700
  label:
    fontFamily: "StandardFont"
    fontSize: "0.8888888889em"
    fontWeight: 700
rounded:
  sm: "0.2777777778rem"
  pill: "5.5rem"
spacing:
  xs: "0.2777777778rem"
  sm: "0.5555555556rem"
  md: "1.1111111111rem"
components:
  page-header:
    backgroundColor: "{colors.workshop-plum}"
    textColor: "{colors.cream-paper}"
  row:
    backgroundColor: "{colors.cream-paper}"
    textColor: "{colors.ink-brown}"
    rounded: "{rounded.pill}"
    height: "1.9rem"
  row-selected:
    backgroundColor: "{colors.rose-pink}"
    textColor: "{colors.cream-paper}"
    rounded: "{rounded.pill}"
  toggle-selected:
    backgroundColor: "{colors.rose-pink}"
    textColor: "{colors.cream-paper}"
    rounded: "{rounded.pill}"
  button-action:
    backgroundColor: "{colors.fern-green}"
    textColor: "{colors.cream-paper}"
    rounded: "{rounded.pill}"
    height: "2.2222222222rem"
  button-round:
    backgroundColor: "{colors.cream-paper}"
    textColor: "{colors.ink-brown}"
    rounded: "{rounded.pill}"
    size: "1.7777777778rem"
---

# Design System: BEAST mods

## Overview

**Creative North Star: "The Keeper's Ledger"**

A zoo keeper's working record, kept inside Planet Zoo 2. It is written on the game's cream paper in the game's brown ink, uses the game's icons and words, and keeps its colour for meaning: the player's own good, warning and bad colours, medals, sexes, and the pink of whatever is selected. Where the game spends a whole row on three facts, the ledger fits a dozen and still reads at a glance.

The ledger is flat. Panels are tones of paper, not cards floating over each other. The only sense of height is the one the game itself uses: a slightly darker bottom edge on rows and buttons, like a thick paper tab. Every size is measured in the game's own units, so a mod screen grows and shrinks with the player's screen, UI scale and font size exactly as the game's screens do.

Where the game does something one way, the mods do it the same way. A mod departs from the game only where the owner has approved the departure; review advice is not approval. Every approved departure is listed here:

| Departure | The game | The mods |
|---|---|---|
| Density | List text 1.1111111111em; list rows 2.7777777778rem (Management) to 4.8333333333rem (Trading) | Body text 1em, values bold as the game's; rows about 1.9rem |
| Quieter ink | Brown at 20% and 30% for lines and fills, rarely 65% or 80% for text | Brown at 72% for secondary facts, 45% for hints and units, 14% for dividers |
| Mod page header | No mod pages | Workshop Plum, the colour the game gives player-made Workshop content |

**Key Characteristics:**
- The game's palette, read live from the game's colour variables.
- Denser than the game: rows about two thirds of the game's, body text one step under the game's list text.
- Flat paper tones; a darker bottom edge is the only lift.
- The game's icons for sex, medal, maturity and genes; the game's words for everything.
- Colour carries meaning, never decoration.

## Colors

The game's own palette: warm cream paper, brown ink, a rose pink for selection, olive greens for actions, slate blue in the trade centre, workshop plum for mod pages, and a player-set traffic light for good and bad.

### Primary
- **Rose Pink** (`--pink`): what is selected: a row, a tab, a toggled option; the sorted column at 20%. The game's own selection colour.
- **Rose Pink Dark** (`--pinkDark`): selected and sorted at once; the selected row's sorted cell at 20%.
- **Blush** (`--pinkLight`): the one tint that marks structure rather than meaning: the soft band behind a row's key column, as the game tints Species and Sex.

### Secondary
- **Fern Green** (`--green`): action buttons; the header band of the park's Management window.
- **Moss Dark** (`--greenDark`): pressed and hover state of Fern Green.
- **Meadow** (`--land`): the game's default panel header; secondary actions that keep an animal in play (the game's Rehome family).

### Tertiary
- **Slate Blue** (`--blue`): the trade centre's toolbar band; actions that send an animal to storage.
- **Slate Blue Dark** (`--blueDark`): its pressed state.
- **Workshop Plum** (`--workshop`): the header band of a mod's own page. The game uses it for player-made Workshop content.
- **Workshop Plum Dark** (`--workshopDark`): its edge and pressed state.

### Neutral
- **Cream Paper** (`--white`): every page and row surface; text on dark fills.
- **Paper Shades** (`--whiteBrown10`, `--whiteBrown20`, `--whiteBrown30`): one step darker for a group box, a pane, a header row, a bottom bar. Depth is these steps, nothing else.
- **Paper Disabled** (`--whiteDisabled`): a surface that can't be used now.
- **Ink Brown** (`--brown`): all text and line work. Its quieter forms are the same ink with alpha: Ink Soft (72%) for secondary facts, Ink Faint (45%) for hints and units, Ink Line (14%) for dividers.
- **Outline Dark** (`--outlineDark`) and **Outline Light** (`--outlineLight`): the game's button outline, the darker bottom edge; Outline Light only on round coloured buttons.
- **Pebble Grey** (`--grey`): unavailable states the game greys out.

### State, medals and sexes
- **Positive, Warning, Negative** (`--positive`, `--warning`, `--negative`): the game's traffic light. The player picks each colour in the game's options; the game's first choices are teal, orange and red.
- **Bronze, Silver, Gold** (`--bronze`, `--silver`, `--gold`, with `--bronzeDark`, `--silverDark`, `--goldDark` for their ink): medals, always as the game's medal icon.
- **Male, Female** (`--maleGroup`, `--femaleGroup`): sex marks, always as the game's sex icons.

The game's colour-blind modes change only its heatmap colours (`--heatmap-positive`, `--heatmap-negative`). A mod that needs a colour-blind-safe pair uses those.

### Named Rules
**The Game's Variables Rule.** Colours come from the game's CSS variables, never from copied hex values; the hex values above are reference only. Variables carry the player's chosen positive, warning and negative colours; hex does not. A colour with alpha uses the variable's triplet, as the game does: `rgba(var(--brown-triplet), 0.72)`. An icon is recoloured with the variable's filter, as the game does: `filter: var(--positive-filter)`.

**The Traffic Light Rule.** Good, borderline and bad are shown only with `--positive`, `--warning` and `--negative`, at the thresholds the game uses for the same value: for genes, below 0.33 is negative and from 0.66 positive (the game's Animal database, `editors.park.animaldatabasetab.lua`). The game sets the three through classes on the page's body from the player's options (`.positiveColor0` and on, `Shared.css`); write plain `var(--positive)`, as the game does.

**The One Pink Rule.** Pink means selected or sorted. It is not a highlight, an alert or a decoration.

## Typography

**Body Font:** StandardFont, the font stack the game engine supplies, with its fallbacks for other languages.

**Character:** One family, two weights. Bold for what the eye should land on, regular for everything else, ink alpha for what can wait.

### Hierarchy
- **Page title** (700, 1.3333333333em): the page's name in its header band; the game's window header size (`Container.css` `.Container_header`).
- **Title** (700, 1.1111111111em): a pane or group heading; the game's list text size.
- **Body** (400, 1em): supporting text: species, colour morph, notes.
- **Body strong** (700, 1em): names and values (age, genes, prices), bold as the game sets its list values.
- **Label** (700, 0.8888888889em): column headings, filter group names, units. In the game's words, sentence case as the game writes them.

`em` carries the player's Font Size setting, as the game's text does (100% by default, 60% to 100%). The first build at 0.76em read too small and thin at 3440×1440; these sizes put body text one step under the game's list text.

**The PZ2QoL Floor Rule.** No mod text is smaller than PZ2QoL's at the game's default Font Size: its desk rows were 0.82rem and its labels 0.66rem to 0.72rem (`pz2qol_marketdesk.css`). At 100%, `1em` is `1rem`, so body text at 1em and labels at 0.8888888889em clear it; a lower Font Size shrinks them as it shrinks the game's own text.

### Named Rules
**The Scale-With-The-Game Rule.** The game sets two bases. `rem` is 18px × the smaller of width ÷ 1920 and height ÷ 1080 × the player's UI scale. Body text is that × the player's Font Size setting, so `em` carries Font Size too. Text sizes must be in `em`, as the game's are; boxes (rows, buttons, radii, spacing) are in `rem`. `em` compounds: set text sizes on the elements that hold text, under a parent still at the body's size. Never `px`.

**The Quiet Ink Rule.** Secondary facts get quieter by ink alpha (72%, then 45%), not by shrinking below Label size.

## Layout

The game scales its whole interface by the smaller of width ÷ 1920 and height ÷ 1080, so a 3440×1440 ultrawide gets the 1440p scale with extra width to spare. Mod pages lay out for 1920×1080 first and give extra width to content, never to padding.

- **Spacing** steps are the game's: 0.2777777778rem, 0.5555555556rem, 1.1111111111rem. Dense screens use the two smaller steps.
- **Toolbars:** mod buttons in a game toolbar sit at its right end, before the game's own right-side controls.
- **Gameface:** flex items never shrink below their content and `min-width: 0` does nothing; give flexible areas `flex: 1`.
- **Gameface CSS:** no `var()` fallbacks, and no variable inside a shorthand such as `border-color` or `border`: write the per-side longhands (`border-top-color`), as the game does (Coherent's supported-features tables; the game uses neither form once in its 724 stylesheets).
- **Scrolling:** a mod page cancels the wheel's default, as the game cancels it on the whole document (`Input.js`), so a scroll area on a mod page scrolls by script, as the game's `ScrollPane` does; a plain `overflow: auto` box doesn't scroll there.

### Where mods sit

The hub shows the game's windows, such as Animal Trading & Storage; there too, selecting an animal opens its details on the right. The park's HUD (`HUDModule`) has four areas:

| Area | What opens there |
|---|---|
| **Left edge, top buttons** | Zoo Alerts and Conservation Projects open a panel in the top-left corner; Zoopedia opens a window over the zoo. Notifications appear beside these buttons |
| **Left edge, bottom buttons** (`ToolsBar`) | Each tool opens its panel attached to the left edge (`ToolsPanelModule`): Paths, Demolish, multi-select. The brush tool is the exception: it opens the bottom browser |
| **Right** (`InfoPanelModule`) | Details of the selected thing: an animal, a habitat, a building |
| **Bottom** (`TaskBar`) | Habitats through Blueprints open the building browser above the task bar (`Browser`). Management opens over the left, taking the whole left area (`ManagementModule`). Hire Staff opens a small panel floating at the left. Trading & Storage and Research open full screens |

### Named Rules
**The Width Goes To Data Rule.** On a wider screen, more columns or wider columns, never wider margins.

**The Same Place Rule.** A mod's panel opens where the game opens that kind of thing: details of one selected thing on the right, in the park and the hub alike; a tool's panel on the left edge, building in the bottom browser, management over the left area.

## Elevation & Depth

Flat. Surfaces are tones of paper, one step darker for each level of grouping (`--whiteBrown10` to `--whiteBrown30`). Rows and buttons carry the game's darker bottom edge, the one sense of height in the system. No drop shadows inside a page; the page itself may keep the shadow the game gives its windows.

### Named Rules
**The Bottom Edge Rule.** Height is the game's button outline, never a shadow: 0.1111111111rem on the top and sides and 0.2222222222rem at the bottom, in Outline Dark at 90% opacity, as `ButtonOutline.css` draws it. Round 24 buttons keep a 0.1111111111rem bottom; round coloured buttons use Outline Light.

## Shapes

The game's forms: rows and buttons are full pills (5.5rem radius), small tiles and boxes have softly rounded corners (0.2777777778rem), round buttons are circles. Group boxes are paper-tone rectangles; sections inside a pane are divided by a dashed line, as seen in the game's Genealogy panel.

## Components

Targets for the mods' screens, built from the game's own controls; each is confirmed in its first build.

### Buttons
- **Round toolbar button:** the game's light circle with a brown icon (1.7777777778rem), as on the trade centre's toolbar; a tooltip names it.
- **Action button:** a full pill (2.2222222222rem high) with icon and label, coloured by what it does, as the park's Animals panel colours Rehome, Quick Release, Quick Trade and Send to storage.
- **Disabled:** the whole button at 50% opacity, label and icon unchanged, as the game's buttons.

### Filters and toggles
- **Filters:** the game's way: a filter pop-up with the game's toggles, pink when on.
- **Ranges:** the game's own min-max slider, labelled with the full word.
- **Choices:** the game's segmented toggle; the chosen option is Rose Pink with cream text.

### Tables
- **Column heading:** the game's icon where the game has one (sex, medal, maturity, each gene), otherwise the game's name for it, in Label style. The sorted column is tinted Rose Pink at 20%.
- **Row:** a cream pill with the darker bottom edge, about 1.9rem high; selected rows turn Rose Pink with cream text.
- **Cells:** the game's icon wherever the game shows a value as an icon; values with a good or bad reading in the traffic light; supporting facts in quieter ink.

### Pages
- **Frame:** the game's window, with a Workshop Plum header band, the page's icon and title in cream and a close button at the right. The icon is one of the game's, the same one as the page's toolbar button, drawn as the game's card header draws its icon (`Container.css` `.Container_headerIcon`). Titles are short: "TCM Sales Desk", not the mod's full name. The window is 92% of the screen wide, or at most the width its page declares, centred: a rem grows with the screen's shorter side, so on a wide screen a full-width window stretches its columns past what they were made for.
- **Body:** Cream Paper with Paper Shade panes.

### Tooltips
The game's own tooltip. A tooltip names or adds a number; it never explains.

## Do's and Don'ts

### Do:
- **Do** read every colour from the game's variables, alpha through the variable's triplet.
- **Do** size text in `em` and boxes in `rem`.
- **Do** use the game's icons for sex, medals, maturity and genes, and the game's words for its columns and actions.
- **Do** quiet secondary facts with ink alpha.
- **Do** colour gene values with the game's traffic light.
- **Do** keep pages flat: paper tones and the darker bottom edge.
- **Do** follow the game wherever this file names no departure.

### Don't:
- **Don't** copy hex values into a mod's CSS.
- **Don't** write a `var()` fallback or a variable inside a CSS shorthand: Gameface doesn't support either.
- **Don't** use `px` sizes.
- **Don't** add drop shadows inside a page, or float cards over each other.
- **Don't** put explanations or narration on screen.
- **Don't** use pink for anything but selection and sorting.
