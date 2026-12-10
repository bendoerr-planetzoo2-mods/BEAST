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
  cream-paper: "#FFF2DD"
  paper-shade-1: "#F1E3CE"
  paper-shade-2: "#E3D4C0"
  paper-shade-3: "#D5C5B1"
  paper-disabled: "#F7E9D4"
  ink-brown: "#725B4A"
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
    fontSize: "1.1111rem"
    fontWeight: 700
  title:
    fontFamily: "StandardFont"
    fontSize: "0.86rem"
    fontWeight: 700
  body:
    fontFamily: "StandardFont"
    fontSize: "0.76rem"
    fontWeight: 400
  body-strong:
    fontFamily: "StandardFont"
    fontSize: "0.76rem"
    fontWeight: 700
  label:
    fontFamily: "StandardFont"
    fontSize: "0.68rem"
    fontWeight: 700
rounded:
  sm: "0.2778rem"
  pill: "5.5rem"
spacing:
  xs: "0.2778rem"
  sm: "0.5556rem"
  md: "1.1111rem"
components:
  row:
    backgroundColor: "{colors.cream-paper}"
    textColor: "{colors.ink-brown}"
    rounded: "{rounded.pill}"
    height: "1.9rem"
  row-selected:
    backgroundColor: "{colors.rose-pink}"
    textColor: "{colors.cream-paper}"
    rounded: "{rounded.pill}"
  chip:
    textColor: "{colors.ink-brown}"
    rounded: "{rounded.pill}"
    padding: "0 0.55rem"
  chip-selected:
    backgroundColor: "{colors.fern-green}"
    textColor: "{colors.cream-paper}"
    rounded: "{rounded.pill}"
    padding: "0 0.55rem"
  button-action:
    backgroundColor: "{colors.fern-green}"
    textColor: "{colors.cream-paper}"
    rounded: "{rounded.pill}"
    height: "2.2222rem"
  button-disabled:
    backgroundColor: "{colors.paper-disabled}"
    textColor: "{colors.ink-brown}"
    rounded: "{rounded.pill}"
    height: "2.2222rem"
  button-round:
    backgroundColor: "{colors.cream-paper}"
    textColor: "{colors.ink-brown}"
    rounded: "{rounded.pill}"
    size: "1.7778rem"
---

# Design System: BEAST mods

## Overview

**Creative North Star: "The Keeper's Ledger"**

A zoo keeper's working record, kept inside Planet Zoo 2. It is written on the game's cream paper in the game's brown ink, uses the game's icons and words, and keeps its colour for meaning: the player's own good, warning and bad colours, medals, sexes, and the pink of whatever is selected. Where the game spends a whole row on three facts, the ledger fits a dozen and still reads at a glance.

The ledger is flat. Panels are tones of paper, not cards floating over each other. The only sense of height is the one the game itself uses: a slightly darker bottom edge on rows and buttons, like a thick paper tab. Every size is measured in the game's own units, so a mod screen grows and shrinks with the player's screen, UI scale and font size exactly as the game's screens do.

A mod screen should be recognisable as Planet Zoo 2 at a glance and recognisable as a mod on a second look: denser, sharper, more numbers.

**Key Characteristics:**
- The game's palette, read live from the game's colour variables.
- Denser than the game: body text about two thirds of the game's list text.
- Flat paper tones; a darker bottom edge is the only lift.
- The game's icons for sex, medal, maturity and genes; the game's words for everything.
- Colour carries meaning, never decoration.

## Colors

The game's own palette: warm cream paper, brown ink, a rose pink for selection, olive greens for actions, slate blue in the trade centre, and a player-set traffic light for good and bad.

### Primary
- **Rose Pink** (`--pink`): what is selected, the active tab, the sorted column (at 20%). The game's own selection colour.
- **Rose Pink Dark** (`--pinkDark`): selected and sorted at once; the selected row's sorted cell (at 20%).
- **Blush** (`--pinkLight`): the soft tint behind a row's key column, as the game tints Species and Sex.

### Secondary
- **Fern Green** (`--green`): action buttons and selected filter chips; the header band of park windows.
- **Moss Dark** (`--greenDark`): pressed and hover state of Fern Green.
- **Meadow** (`--land`): secondary actions that keep an animal in play (the game's Rehome family).

### Tertiary
- **Slate Blue** (`--blue`): the trade centre's toolbar band; actions that send an animal to storage.
- **Slate Blue Dark** (`--blueDark`): its pressed state.

### Neutral
- **Cream Paper** (`--white`): every page and row surface; text on dark fills.
- **Paper Shades** (`--whiteBrown10`, `--whiteBrown20`, `--whiteBrown30`): one step darker for a group box, a pane, a header row, a bottom bar. Depth is these steps, nothing else.
- **Paper Disabled** (`--whiteDisabled`): a button or chip that can't be used now.
- **Ink Brown** (`--brown`): all text and line work. Its quieter forms are opacities of the same ink: 72% for secondary facts, 45% for hints and units, 14% for dividers, 8% for chip fills.
- **Pebble Grey** (`--grey`): unavailable states the game greys out.

### State, medals and sexes
- **Positive, Warning, Negative** (`--positive`, `--warning`, `--negative`): the game's traffic light. Defaults are teal, orange and red, but the player can change each one and pick a colour-blind mode.
- **Bronze, Silver, Gold** (`--bronze`, `--silver`, `--gold`, with `--bronzeDark`, `--silverDark`, `--goldDark` for their ink): medals, always as the game's medal icon.
- **Male, Female** (`--maleGroup`, `--femaleGroup`): sex marks, always as the game's sex icons.

### Named Rules
**The Game's Variables Rule.** Colours come from the game's CSS variables (`var(--brown)`, `var(--positive)`), never from copied hex values. The hex values above are reference only. Variables carry the player's colour-blind mode and chosen state colours; hex does not.

**The Traffic Light Rule.** Good, borderline and bad are shown only with `--positive`, `--warning` and `--negative`, at the thresholds the game uses for the same value. A mod never invents its own red or green.

**The One Pink Rule.** Pink means selected or sorted. It is not a highlight, an alert or a decoration.

## Typography

**Body Font:** StandardFont, the game's font stack (Noto Sans in English, with the game's fallbacks for other languages).

**Character:** One family, two weights. Bold for what the eye should land on, regular for everything else, ink opacity for what can wait.

### Hierarchy
- **Page title** (700, 1.1111rem): the page's name in its header band. The game's own list-text size.
- **Title** (700, 0.86rem): a pane or group heading.
- **Body** (400, 0.76rem): table cells and controls.
- **Body strong** (700, 0.76rem): the facts a screen is built around.
- **Label** (700, 0.68rem): column headings, filter group names, units. In the game's words, sentence case as the game writes them.

These are starting values at PZ2QoL's density; the first build confirms them at 1920×1080 and 3440×1440.

### Named Rules
**The Scale-With-The-Game Rule.** Sizes are in `rem`, the game's base unit (18px at 1920×1080, scaled by screen height and the player's UI-scale setting). Text sizes may use `em` so the player's font-size setting applies too. Never `px`.

**The Quiet Ink Rule.** Secondary facts get quieter by ink opacity (72%, then 45%), not by shrinking below Label size.

## Layout

The game scales its whole interface by the smaller of width ÷ 1920 and height ÷ 1080, so a 3440×1440 ultrawide gets the 1440p scale with extra width to spare. Mod pages lay out for 1920×1080 first and give extra width to content, never to padding.

- **Spacing** steps are the game's: 0.2778rem, 0.5556rem, 1.1111rem. Dense screens use the two smaller steps.
- **Toolbars:** mod buttons in a game toolbar sit at its right end, before the game's own right-side controls.
- **Gameface:** flex items never shrink below their content and `min-width: 0` does nothing; give flexible areas `flex: 1`.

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
**The Bottom Edge Rule.** Height is a darker bottom edge on a row or button, never a shadow.

## Shapes

The game's forms: rows and buttons are full pills (5.5rem radius), small tiles and boxes have softly rounded corners (0.2778rem), round buttons are circles. Group boxes are paper-tone rectangles; sections inside a pane are divided by a dashed ink line at 14%, as the game's Genealogy panel does.

## Components

Targets for the mods' screens, built from the game's own controls; each is confirmed in its first build.

### Buttons
- **Round toolbar button:** the game's light circle with a brown icon (1.7778rem), as on the trade centre's toolbar; a tooltip names it.
- **Action button:** a full pill (2.2222rem high) with icon and label, coloured by what it does, as the park's Animals panel colours Rehome, Quick Release, Quick Trade and Send to storage.
- **Disabled:** Paper Disabled fill, ink at 45%.

### Chips and filters
- **Filter group:** a Label-style group name, then its options as text chips; the selected chip is a Fern Green pill with cream text.
- **Ranges:** the game's own min-max slider, labelled with the full word.

### Tables
- **Column heading:** the game's icon where the game has one (sex, medal, maturity, each gene), otherwise the game's name for it, in Label style. The sorted column is tinted Rose Pink at 20%.
- **Row:** a cream pill with the darker bottom edge, about 1.9rem high; selected rows turn Rose Pink with cream text.
- **Cells:** the game's icon wherever the game shows a value as an icon; values with a good or bad reading in the traffic light; supporting facts in quieter ink.

### Pages
- **Frame:** the game's window: a coloured header band, the page title in cream, a close button at the right.
- **Body:** Cream Paper with Paper Shade panes.

### Tooltips
The game's own tooltip. A tooltip names or adds a number; it never explains.

## Do's and Don'ts

### Do:
- **Do** read every colour from the game's variables.
- **Do** size everything in `rem` or `em`.
- **Do** use the game's icons for sex, medals, maturity and genes, and the game's words for its columns and actions.
- **Do** quiet secondary facts with ink opacity.
- **Do** colour gene values with the game's traffic light.
- **Do** keep pages flat: paper tones and the darker bottom edge.

### Don't:
- **Don't** copy hex values into a mod's CSS.
- **Don't** use `px` sizes.
- **Don't** add drop shadows inside a page, or float cards over each other.
- **Don't** put explanations or narration on screen.
- **Don't** use pink for anything but selection and sorting.
