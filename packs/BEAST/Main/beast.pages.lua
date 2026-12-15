-----------------------------------------------------------------------
--  BEAST.Pages: the pages BEAST serves and every game module it hooks or
--  depends on (spec 4.3, 4.19; phase 1 plan 5a). Data only.
--
--  BEAST's Lua swaps and hooks from these lists, and the game-update
--  check (tools/check_game_update.py, plan step 10) reads this file to
--  know which game files to compare, so the two can't drift. Keep the
--  format: one entry per line, string values only.
--  A page's files are paths in a game source pack; a module's file is
--  found there as lua/*/<module in lower case>.lua.
-----------------------------------------------------------------------
local global = _G

local Pages = module(...)

-- game launcher -> BEAST launcher (4.3). sViewName: the view's identity
-- (its tInitSettings.sViewName), which another page-swapping mod doesn't
-- change (4.5, step 6). sController: the page's controller class, which
-- copies ViewWrapper.Load when created (2.52)
Pages.tPages = {
	{ sWhere = "hub", sViewName = "FrontEnd", sAddress = "coui://UIGameface/Frontend.html", sLauncher = "coui://UIGameface/BEASTFrontend.html", sController = "UI.Controllers.FrontEndUI", sGameFile = "ui/Frontend.html", sEntryScript = "ui/js/project/apps/Frontend.js" },
	{ sWhere = "park", sViewName = "HUD", sAddress = "coui://UIGameface/HUD.html", sLauncher = "coui://UIGameface/BEASTHUD.html", sController = "UI.Controllers.HUDUI", sGameFile = "ui/HUD.html", sEntryScript = "ui/js/project/apps/HUDApp.js" },
}

-- every game function BEAST hooks through its dispatcher
Pages.tHooks = {
	{ sModule = "UI2.ViewWrapper", sFunc = "Load" },
	{ sModule = "UI.Controllers.FrontEndUI", sFunc = "Load" },
	{ sModule = "UI.Controllers.HUDUI", sFunc = "Load" },
	{ sModule = "Game.GameScript", sFunc = "OnPrepareToShutdown" },
	{ sModule = "Game.GameScript", sFunc = "OnAdvance" },
	{ sModule = "Game.GameScript", sFunc = "TransitionToNewWorld" },
	{ sModule = "Environment.Environment", sFunc = "_LoadManagerModule" },
	{ sModule = "GameHelpers.ModeHelper", sFunc = "SetModes" },
	-- the park guard (phase 4 plan 3.12): missing, park ticks don't run
	{ sModule = "Managers.HeatMapManager", sFunc = "Advance" },
	{ sModule = "StartScreen.Shared.StartScreenHUD", sFunc = "Activate" },
	{ sModule = "StartScreen.Shared.StartScreenHUD", sFunc = "Deactivate" },
}

-- game modules BEAST relies on without hooking them
Pages.tDepends = {
	{ sModule = "Database.Main", sWhy = "InitContentToCall passes every pack the same list; CallOnContent (4.1)" },
	{ sModule = "Common.Object", sWhy = "subclasses copy their parent's functions when created (2.52)" },
	{ sModule = "Game.BaseGame", sWhy = "TransitionToNewWorld, which GameScript copies (2.52): world events' closes (phase 2 step 3)" },
	{ sModule = "Windows.MainHUD", sWhy = "Trading & Storage from a park activates StartScreenGlobe without a world change (phase 2 step 3)" },
	{ sModule = "Database.GameDatabase", sWhy = "calls LoadPlayer, SavePlayer and RemovePlayer on every pack; RemovePlayer comes before a profile loads again: the store (phase 2 step 4)" },
	{ sModule = "Database.MainPlayer", sWhy = "LoadPlayer puts the loader's Data in tPlayer.tData; SavePlayer gives the saver that same table: the store (phase 2 step 4)" },
	{ sModule = "API.GameSave", sWhy = "api.save.RequestSaveMainPlayer only sets a save wanted (2.30): the store's paced saves (phase 2 step 4)" },
	{ sModule = "Interfaces.IDialogStack", sWhy = "the fail-safe notice's priorities (3.13)" },
	{ sModule = "Managers.DialogStackManager", sWhy = "the fail-safe notice: ShowDialog's data (3.13)" },
}

-- game page files BEAST's page code relies on (paths in a game source pack)
Pages.tPageFiles = {
	{ sFile = "ui/js/common/lib/preact.js", sWhy = "options.afterUpdate: the row helper's re-attach (4.7)" },
	{ sFile = "ui/js/common/core/DataStore.js", sWhy = "getValue: the row helper's reads (4.7); getValues, getContextChildrenListener and releaseListener (it throws on an unknown id): the data layer (phase 2 step 5)" },
	{ sFile = "ui/js/project/utils/ContextUtil.js", sWhy = "the Market and Storage list contexts the data layer listens to (hubAnimalsData/animalMarketData|animalStorageData; phase 2 step 5)" },
	{ sFile = "ui/js/project/data/Schemas/AnimalMarketAndStorageSchema.js", sWhy = "a row's fields: the data layer's key (species, name, gender, genes, colormorphLabel, auctionSource / source) and `id` being the slot (step 6 survey; plan 9.8 a)" },
	{ sFile = "ui/js/project/modules/AnimalMarket/Components/MarketAnimalListItem.js", sWhy = "the row class the row helper finds, and the columns' container classes, the anchors of the named places (4.7; step 6 survey 3.6)" },
	{ sFile = "ui/css/project/components/AnimalMarket/Components/MarketAnimalListItem.css", sWhy = "the columns' container classes and their layout, where named places sit (step 6 survey 3.6)" },
	{ sFile = "ui/js/project/modules/ListItems/ListItem.js", sWhy = "ListItem_labelContainer: the row helper's host, the row's name column (4.7)" },
	{ sFile = "ui/css/project/components/ListItems/ListItem.css", sWhy = "ListItem_labelContainer is position: relative, so BEAST's badge box sits in it (4.7)" },
	{ sFile = "ui/js/project/modules/Frontend/FrontendModule.js", sWhy = "the Build label the loaded-mods line sits above (4.6)" },
	{ sFile = "ui/js/project/modules/AnimalMarket/AnimalMarketModule.js", sWhy = "mods' pages close with the trade centre: its root, AnimalMarketModule_root, takes 'hidden' when it closes (E1, pages.js)" },
	{ sFile = "ui/js/project/modules/HUB/Components/HUBSubMenu.js", sWhy = "puts the trade centre's rootClassName and modifiers on its root element (E1, pages.js)" },
	{ sFile = "ui/js/common/core/Input.js", sWhy = "onShouldBlockInput: a listener returning true stops an input; a page's Esc (E1, pages.js). Its document wheel listener cancels the wheel's default; a page cancels it too, so the hub page behind doesn't scroll (TCM UI list item 5)" },
	{ sFile = "ui/js/common/core/Signal.js", sWhy = "dispatch returns true when any listener does: how onShouldBlockInput blocks (E1, pages.js)" },
	{ sFile = "ui/js/common/core/InputTypes.js", sWhy = "InputName.Cancel is UI_Cancel, Esc's input (E1, pages.js)" },
	{ sFile = "ui/js/project/utils/ProjectInput.js", sWhy = "ProjectInput.PauseMenu is UI_PauseMenu, Esc's input in a zoo (E1 park pages, pages.js; S37a)" },
	{ sFile = "ui/js/common/components/ButtonBehaviour.js", sWhy = "buttons act on their input's press, so blocking the press is enough (E1, pages.js); 'down' from a left press to its release or the mouse leaving, as the toolbar dock's buttons (toolbarcore.js)" },
	{ sFile = "ui/css/project/Shared.css", sWhy = "the colour variables, their triplets and filters that the field kit's page frame and Ledger classes read (DESIGN.md)" },
	{ sFile = "ui/css/project/components/Container.css", sWhy = "the page header's icon (.Container_headerIcon: its size, white filter and gap), copied by the field kit's .BEAST_pageIcon" },
	{ sFile = "ui/js/project/modules/HUD/Components/ToolsBar.js", sWhy = "the zoo's tools column, ToolsBar_root ('hidden' while hidden), and its buttons' box, ToolsBar_buttons: BEAST's toolbar dock sits above it, across on its buttons; its tool buttons take wildArea in a Release-to-Wild area, as the dock's do (E8 in the zoo, toolbarcore.js)" },
	{ sFile = "ui/css/project/components/HUD/ToolsBar.css", sWhy = "the tools column's place, the root's left padding and ToolsBar_bigButton's bottom margin (the gap between buttons), which the toolbar dock follows (toolbarcore.js)" },
	{ sFile = "ui/js/project/components/Button.js", sWhy = "the round tool button's parts in order and their modifiers (Button_root, Button_bg, Button_bgPattern, ButtonOutline_root, Button_content, Icon_root Button_icon; round secondary horizontalHover, hover, down, toggled, wildArea) the toolbar dock draws (toolbarcore.js)" },
	{ sFile = "ui/js/project/components/ButtonOutline.js", sWhy = "the button's outline part, one div ButtonOutline_root carrying the button's modifiers, which the toolbar dock's buttons build (toolbarcore.js)" },
	{ sFile = "ui/css/project/components/Button.css", sWhy = "draws the toolbar dock's round tool buttons: the background's colours (wildArea's), the icon's filters for hover, toggled and down (toolbarcore.js)" },
	{ sFile = "ui/css/project/components/ButtonOutline.css", sWhy = "draws the toolbar dock's buttons' ring: secondary's light outline, fainter on hover, gone while down (toolbarcore.js)" },
	{ sFile = "ui/js/project/modules/HUD/HUDModule.js", sWhy = "HUD_root takes 'RTW' in a Release-to-Wild area, when the toolbar dock's buttons take wildArea (toolbarcore.js)" },
	{ sFile = "ui/js/common/components/Layer.js", sWhy = "the pause menu, dialogs and pop-ups are layers in one LayerCollection, kept last in the body: the toolbar dock goes before it, so they cover it (toolbarcore.js; S37b)" },
	{ sFile = "ui/js/project/modules/Zoopedia/ZoopediaModule.js", sWhy = "ZoopediaModule_root, 'hidden' while shut: it covers the tools column without hiding it, so the toolbar dock hides while it shows (toolbarcore.js)" },
	{ sFile = "ui/js/project/modules/HUB/HUBModule.js", sWhy = "the trade centre ignores PauseMenu on a keyboard, so one Esc reaches pages.js as PauseMenu, then as Cancel, its Back (E1, pages.js; S37b)" },
	{ sFile = "ui/js/project/modules/Notifications/NotificationsModule.js", sWhy = "the alert buttons' root, NotificationsModule_buttons, that the toolbar dock keeps clear of (toolbarcore.js)" },
}
