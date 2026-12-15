# S31: the fix pass in the game, how fast the game fills an animal's values, and an injured animal (2026-12-11)

Status: one run, 2026-12-11 01:10–01:23 UTC, by the agent with computer use, on Halcyon Kalahari Cradle #3. Game build 1.0.14.1067620 (Steam 27123509). Nothing was listed, bought or sold.

| Item | Value |
|---|---|
| Packs | BEAST, BEAST Debug and BEAST Console from main `142610f`; Trade Center Master `ui9/actions-pane` `efeb98f` (TradeCenterMaster#38 to #41, the fix pass on UI list items 20–30; its `pack/` tree is byte-identical to #41 as merged, so the results describe TCM main `c2f44ee`); Gene Lens Master `738ad2a` and SearchFix `cc00bc7` stayed installed |
| Screen | Another program's window covered the full-screen capture, so the game was seen through its own window capture and driven with full-screen input |
| End | Quit cleanly (save and exit to desktop); no crash dump |

## 1. Bottom line

1.1. **The game fills an animal's values in the same frame as its selection.** On every select the recorder saw (four by click, two by TCM's check), the selected ID, the Trade and Quick values, and the listing limits all changed in one frame. No frame showed a new selection with the previous animal's values. TCM's check spends about 1.25 s an animal, about 0.9 s of it in fixed waits. PZ2QoL set them as caution ("the native may write it in parts"), not for a lag it saw, and none showed here (UI list item 31).

1.2. **The game itself refuses an injured animal everything.** Almira (Cheetah, "[Inj]" typed into her name) gets `tradeAllowed`, `quickTradeAllowed`, `quickReleaseAllowed` and `rehomeAllowed` all false, with the reason "Animal is injured" (`AnimalList_Problem_SeriouslyInjured`). Her Storage row carries no health field and no warning: it is known only after a check. S31 had no sick animal. The game's own sell and release lists also refuse an infected one, `[AnimalList_Problem_Infected]`, "- Animal is infected" (`g_tSellPreventers`, `g_tReleasePreventers`, `editors.animal.relocateanimalspopup.lua:32-34`), so a check can name it the same way; an infected animal in storage is not seen yet (UI list item 29).

1.3. **The fix pass works in the game:** titles with icons, the band, search as you type, the Filters pop-up, the tables, the tick boxes and the actions pane. One small defect: an "on" round button (Filters while open, Reset while a filter is set) draws as a blank white circle (TradeCenterMaster#43).

## 2. Results

| # | Check | Result |
|---|---|---|
| 2.1 | Page title (#38) | "TCM Sales Desk" with the hammer icon before it, in the plum header |
| 2.2 | The band (#39) | Refresh prices with the game's clipboard icon, the search field ("Search..." with the magnifier), the round Filters and Reset buttons, then "72 shown" at the right |
| 2.3 | Search as you type (#39) | "Almira" typed: the table showed "1 shown" with no Enter; the field turned pink while it held text; its X cleared it back to 72 shown |
| 2.4 | Filters pop-up (#39) | Header ("Filters", icon, X), the well with Sex, Age, Fertility, Genetic rating, Show, Pregnant, Storage tag, the Genes and V/L/F/I ranges, Past the best, Price; footer with Reset Filters and Apply. Apply closed it |
| 2.5 | Round buttons in their "on" state (#39) | **Defect.** Filters while its pop-up is open, and Reset while the search held "Almira", draw as a white circle with no icon. TCM's `.TradeCenterMaster_ledger .TradeCenterMaster_icon` sets a white background after BEAST's `.BEAST_round.BEAST_on` sets pink, with equal weight, so the icon (turned white for "on") is white on white |
| 2.6 | Table order and morph (#40) | Species, Name, sex, Maturity, medal, Genes, V L F I, colour morph, Price, Confidence, State. The morph icon's tooltip names the coat ("White fur coat with black mottling"); a common coat's icon is faint |
| 2.7 | Tick boxes (#40) | Each row's box sits outside the pill; a ticked row turns pink with the box filled pink. The heading box shows ticked when every shown row is ticked (Almira alone shown), unticked otherwise |
| 2.8 | Ticking checks at once (#41) | Panya and Abeje ticked: the well read "checking..." for Abeje, then both rows showed their values ($7,028.79 · 278 CC; $4,167.55 · 170 CC). List on market 2, Quick trade 2 $11,196.34, Quick release 2 448 CC; Rehome 0 greyed |
| 2.9 | The greyed button's reason (#41) | Rehome 0, hovered: "Nothing ticked that the game takes for this". The greyed button lights up pink on hover. So do the game's: `Button.js` sets `hover` whether or not a button is disabled, and `.Button_bg.hover` is pinkLight; the game adds a small shake (`ButtonHoverDisabled`) |
| 2.10 | List on market view (#41) | The five price rules (Recommended at -3 %, Suggested, Match cheapest, Undercut by 0 %, Fixed), Duration (Longest, Game default), If refused (Leave it, Quick trade $11,196.34, Release 448 CC), "2 with no price, left out", List 0 (no prices refreshed this run), Back to actions |
| 2.11 | Almira's row (BEAST Console, nothing selected) | `name` "6062 [Inj] Almira 5058" (a typed name), `warningTooltip` "", `warningTooltips` null, `disabled` null, `isPregnant` false. The row says nothing about health |
| 2.12 | Almira selected (by click, and from TCM's check) | Trade: not allowed, "[AnimalList_SelectionCannotTrade] [AnimalList_Problem_SeriouslyInjured]". Quick trade: not allowed (value $2,315.91). Quick release: not allowed, "[AnimalList_SelectionCannotRelease] [AnimalList_Problem_SeriouslyInjured]" (value 93 CC). Rehome: not allowed. Listing limit 9,000 |
| 2.13 | Almira ticked with four others (#41) | 5 ticked; List on market 4, Quick trade 4, Quick release 4: she is left out of every action, as the game's verdict says. Her Species and State cells looked empty: TCM had set State to "The game won't trade it", but a ticked row that is also blocked drew on the pale blocked fill with the ticked row's cream text (TradeCenterMaster#44) |
| 2.14 | Selects by click, recorded every frame (Storage tab) | Almira, Maseeh, Nestor, Almira: four changes recorded, each one line, selection and values together (frames 51, 191, 332, 470) |
| 2.15 | TCM's check of two animals, recorded every frame | See 3.1 |
| 2.16 | Listing caps seen in passing | Xiaofan 4,100 (as in S28b), Nabilah 3,600, Nestor 8,600, Almira 9,000, Maseeh 10,000 |

## 3. Timing of a check

3.1. Xiaofan and Nabilah ticked about 0.5 s apart, a recorder reading the game's data each frame:

| Time | Frame | The game's data |
|---|---|---|
| 0 ms | 1 | Almira selected (from before) |
| 1,148 ms | 52 | Nothing selected: TCM's clear. Values empty |
| 1,507 ms | 54 | Xiaofan selected, with her values and limits, in the same frame |
| 2,402 ms | 66 | Nothing selected: the next clear, 0.9 s later |
| 3,137 ms | 69 | Nabilah selected, with her values, in the same frame |
| 3,994 ms | 98 | Nothing selected: the run ends |

3.2. The 0.9 s between Xiaofan's select and the next clear is TCM's: the 0.6 s settle, the report's 100 ms cadence and the 0.15 s pace (`tcm.engine.lua`, `T.SETTLE`, `T.CHECK_PACE`; the watch's `WATCH_MS`). The 1.5 s "same as before" wait (`T.ACCEPT_SAME`) didn't fire here, as the two animals' values differed.

3.3. Frames ran slowly during the check (frames 52 to 69 took about 2 s, against about 44 a second before it). Cause not known; the recorder itself reads only a few values a frame.

## 4. Follow-ups

| # | Item | Proposal |
|---|---|---|
| 4.1 | UI list item 31 | A check takes the data as soon as the report shows the animal selected alone (the selected ID is the identity), without the settle and same-as-before waits (TradeCenterMaster#42). It keeps the same-as-before wait after a clear that never showed empty and waits for both quick flags. Owed to the next session: a check of 20 or more animals, and a first select after a load, recorded frame by frame |
| 4.2 | UI list item 29 | After a check, a row the game refuses everything shows the game's words for why in State ("Animal is injured"), and a ticked blocked row stays readable (TradeCenterMaster#44). An infected (sick) animal is refused and named the same way once checked; the Storage row carries neither. The ticking rule is unchanged: a blocked row can be ticked, and each action leaves it out where its verdict says no |
| 4.3 | 2.5 | The "on" round buttons get the pink fill (TradeCenterMaster#43) |
