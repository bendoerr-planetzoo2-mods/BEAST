# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Runtime

`web` above is only the nearest of impeccable's four platform values. The mods run in **Coherent Gameface**, the HTML, CSS and JavaScript engine inside Planet Zoo 2, not in a browser:

- desktop only, mouse and keyboard; no touch, no mobile, no browser window or tabs;
- the game sets the viewport at its own resolution (1920×1080 to 3440×1440 ultrawide);
- no URLs, links, routing, SEO or network fetches; pages open from the game's own screens;
- a CSS subset: flex items never shrink below their content and `min-width: 0` does nothing, so use `flex: 1`; check the game's own stylesheets before relying on any other feature;
- the game's own fonts and icons, loaded from the game's files.

## Users

- **Planet Zoo 2 players** who manage their animals closely: breeding for genetics, trading on the Animal Market. The mods are built to be released and supported for them, as the rewrite of PZ2QoL was.
- **The owner** is the first player and tester: several Franchise zoos in one hub. They breed for genetics (Vitality, Longevity, Fertility, Immunity) while avoiding inbreeding, and trade surplus animals on the online Animal Market for conservation credits (CC). Medals follow good genes; young animals with all four genes at 100% sell for far more.

## Product Purpose

BEAST (Bendo's Extension And Script Toolkit) lets several Planet Zoo 2 mods share the game's pages and the game code they hook. Its mods give the player tools the game lacks, each where its job happens:

| Mod | Job | State |
|---|---|---|
| Trade Center Master | In the trade centre: sell storage animals in bulk, watch and reprice own listings, list one animal at the default price, read a species' market and find bargains | Release 1 built; UI being reworked |
| Zoo Breeding Master | In the zoo: breeding programme, species board, kinship checks | Next; spec to be written with the owner |
| Gene Lens Master | Animal genetics shown wherever the game shows animals and hides their genes | 0.2 in development, on the Trading and Storage rows so far |
| SearchFix | The game's search boxes stay usable while a list reloads | 0.1 |

Success: the mods are released and supported for other players, and the owner's daily play runs on them, with PZ2QoL and PZ2Guardian retired.

## Positioning

The mods work in the game's own screens, where the player already is, and act through the game's own calls, so a chore that takes many clicks in the game takes one. BEAST lets several mods share the same game screens and code, where game UI mods otherwise overwrite each other.

## Operating Context

- Franchise play spans the hub (Animal Trading & Storage, the online Market) and the zoos themselves. A mod works in the hub, the zoos, or both.
- Mods can add their own pages over a game screen: all game input is blocked while a page shows, and Esc closes the top page.
- Server actions are slow and one at a time.
- Screens: the owner plays at 3440×1440 (ultrawide). Other players' screens must work too: 16:9 at 1920×1080 and 2560×1440 at least. In-game tests also run over Remote Desktop.

## Capabilities and Constraints

- **Engine:** Coherent Gameface for screens (see Runtime), plus the game's Lua for game calls.
- **Packaging:** each mod is a folder in the game's `ovldata`, built from source; installs only with the game closed.
- **Safety:** one server action at a time; a mod leaves the game's own UI as it found it; if BEAST can't start, the game's own pages stay.
- **Terms:** the game's own words for its screens, actions and animals: Vitality, Longevity, Fertility, Immunity; Genetic Rating and medals (None, Bronze, Silver, Gold).
- **Undecided:** Zoo Breeding Master's scope and screens; where and how the mods are released.

## Brand Commitments

- Names: BEAST, Trade Center Master, Zoo Breeding Master, Gene Lens Master, SearchFix.
- **Belongs in the game, reads as a mod:** mod screens use the game's colours, controls, icons and names, so they sit naturally in Planet Zoo 2, but they are visibly a mod and denser than the game's own screens, which waste space. The look is not a 100% match.
- No explanations or narration on screen: labels, numbers and tooltips only.

## Evidence on Hand

- The game's UI source, unpacked from Steam build 27123509: 724 stylesheets with scripts and icons (local cache, not committed; game files).
- The owner's first-use UI list for Trade Center Master, with marked-up screenshots (session notes).
- In-game session reports: `docs/experiments/` (S1–S28b).
- No published users, reviews or download figures exist; do not invent them.

## Product Principles

1. **Belong in the game, show more.** A mod screen uses Planet Zoo 2's look, words and icons, and fits more of what the player needs on one screen than the game does.
2. **Never harm the zoo.** One action at a time, the game's UI left as found, failures safe.
3. **One click for a chore.** A mod earns its place by turning a repeated multi-click task into one action.
4. **The game is the source of truth.** Numbers, limits and rules come from the game's data, checked in the game, never guessed.
