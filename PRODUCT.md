# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Runtime

`web` above is only the nearest of impeccable's four platform values. The mods run in **Coherent Gameface**, the HTML, CSS and JavaScript engine inside Planet Zoo 2, not in a browser:

- desktop only, mouse and keyboard; no touch, no mobile, no browser window or tabs;
- the game sets the viewport at its own resolution (1920×1080 to 3440×1440 ultrawide);
- no URLs, links, routing, SEO or network fetches; pages open from the game's own screens;
- a CSS subset: flex items never shrink below their content and `min-width: 0` does nothing, so use `flex: 1` (BEAST S27c); check the game's own stylesheets before relying on any other feature;
- the game's own fonts and icons, loaded from the game's files.

## Users

- **Now:** the owner, a Planet Zoo 2 Franchise player with several zoos in one hub. They breed for genetics (Vitality, Longevity, Fertility, Immunity) while avoiding inbreeding, and trade surplus animals on the online Animal Market for conservation credits (CC). Medals follow good genes; young animals with all four genes at 100% sell for far more.
- **Later:** other Planet Zoo 2 players, if the mods are published (owner, 2026-12-10). Screens are built for the owner's workflow first and must still make sense to a player who knows the game but not the owner's habits.

## Product Purpose

BEAST (Bendo's Extension And Script Toolkit) lets several Planet Zoo 2 mods share the game's pages and the game code they hook. Its mods give the player tools the game lacks:

| Mod | Job | State |
|---|---|---|
| Trade Center Master | Sell storage animals in bulk (Sales Desk), watch and reprice own listings (Trades Desk), list one animal at the default price (Quick List), read a species' market and find bargains (Market Insights) | Release 1 built; UI being reworked (2026-12-10) |
| Zoo Breeding Master | Breeding programme, species board, kinship checks | Next; spec to be written with the owner |
| Gene Lens Master | Gene score badges on the game's Trading and Storage rows | 0.2 in development |
| SearchFix | The game's search boxes stay usable while a list reloads | 0.1 |

Success: the owner's daily play runs on BEAST and its mods, and PZ2QoL and PZ2Guardian are retired (phase 4 plan, P1).

## Positioning

The mods live inside the game's own Animal Trading & Storage screen and act through the game's own calls, so a task that takes dozens of clicks in the game (pricing and listing many animals, rechecking stale listings) takes one. BEAST lets them sit side by side where game UI mods otherwise overwrite each other.

## Operating Context

- Played in the Franchise hub: Animal Trading & Storage, tabs Trading, Storage, Release Groups, History, Gifts.
- Mods add their own pages over the hub page (BEAST pages): all game input is blocked while a page shows; Esc closes the top page; a page closes with the trade centre.
- Server actions are slow and one at a time; the Market returns at most 120 listings (10 pages of 12) per query.
- Screens: the owner plays at 3440×1440 (ultrawide). Other players' screens must work too: 16:9 at 1920×1080 and 2560×1440 at least (owner, 2026-12-10). In-game tests also run over Remote Desktop.

## Capabilities and Constraints

- **Engine:** Coherent Gameface for screens (see Runtime), plus the game's Lua for game calls.
- **Packaging:** each mod is a folder in the game's `ovldata`, built from source; installs only with the game closed.
- **Safety:** one server action at a time; spending actions (Buy) need a second click to confirm; a mod leaves the game's own UI as it found it; if BEAST can't start, the game's own pages stay.
- **Game facts:** every listing is held to the animal's own maximum price (at most 10,000 CC); a Market animal's maximum is unknown until it is bought.
- **Terms:** the game's own words: Vitality, Longevity, Fertility, Immunity; Genetic Rating and medals (None, Bronze, Silver, Gold); Quick trade, Quick release, Rehome; trade centre; CC.
- **Undecided:** Zoo Breeding Master's scope and screens; whether the mods are published, and where.

## Brand Commitments

- Names: BEAST, Trade Center Master, Zoo Breeding Master, Gene Lens Master, SearchFix.
- **Match the game** (owner, 2026-12-10, binding): mod screens use the game's colours, button styles, icons and column names (the trade screen's headings, sex icons, maturity clock, medal icons), and panels look like the game's own trade and storage right bar. This replaces TCM spec 1.3's "mod pages may use custom or minimal styles".
- No explanations or narration on screen: labels, numbers and tooltips only (TCM spec 1.3).

## Evidence on Hand

- The game's UI source, unpacked from Steam build 27123509: 724 stylesheets with scripts and icons (local cache, not committed; game files).
- The owner's first-use UI list, 18 items with marked-up screenshots (2026-12-10, session notes).
- In-game session reports: `docs/experiments/` (S1–S28b).
- No published users, reviews or download figures exist; do not invent them.

## Product Principles

1. **Belong in the game.** A mod screen should read as part of Planet Zoo 2: its look, its words, its icons.
2. **Lead with what the task decides on.** Each screen puts first the few facts its job turns on and lets the rest recede; no fixed weighting across screens. Trading: name, genes and price. Breeding: genes, colour morph and kinship; price doesn't matter (owner, 2026-12-10).
3. **Never harm the zoo.** One action at a time, spends confirmed, the game's UI left as found, failures safe.
4. **One click for a chore.** A mod earns its place by turning a repeated multi-click task into one action.
5. **The game is the source of truth.** Prices, limits and rules come from the game's data, checked in the game, never guessed.
