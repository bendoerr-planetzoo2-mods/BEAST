-- BEAST.Pages: the game's pages, functions and files that BEAST relies on. Data only.
--
-- tools/check_game_update.py reads this file to find out which game files to compare after
-- a game update, so write each value as a plain string in double quotes.
-- sGameFile, sEntryScript and sFile are paths in a game source pack. A module's file there
-- is lua/*/<module in lower case>.lua.

local global = _G

local Pages = module(...)

-- The game's pages, and the BEAST pages that replace them.
-- sViewName    identifies the view, even when another mod has changed its address
-- sController  the page's controller, which copies ViewWrapper.Load when it is created
Pages.tPages = {
	{ sWhere = "hub", sViewName = "FrontEnd", sAddress = "coui://UIGameface/Frontend.html", sLauncher = "coui://UIGameface/BEASTFrontend.html", sController = "UI.Controllers.FrontEndUI", sGameFile = "ui/Frontend.html", sEntryScript = "ui/js/project/apps/Frontend.js" },
	{ sWhere = "park", sViewName = "HUD", sAddress = "coui://UIGameface/HUD.html", sLauncher = "coui://UIGameface/BEASTHUD.html", sController = "UI.Controllers.HUDUI", sGameFile = "ui/HUD.html", sEntryScript = "ui/js/project/apps/HUDApp.js" },
}

-- Every game function BEAST hooks
Pages.tHooks = {
	{ sModule = "UI2.ViewWrapper", sFunc = "Load" },
	{ sModule = "UI.Controllers.FrontEndUI", sFunc = "Load" },
	{ sModule = "UI.Controllers.HUDUI", sFunc = "Load" },
	{ sModule = "Game.GameScript", sFunc = "OnPrepareToShutdown" },
	{ sModule = "Game.GameScript", sFunc = "OnAdvance" },
	{ sModule = "Game.GameScript", sFunc = "TransitionToNewWorld" },
	{ sModule = "Environment.Environment", sFunc = "_LoadManagerModule" },
	{ sModule = "GameHelpers.ModeHelper", sFunc = "SetModes" },
	-- For BEAST.World.ParkSafe: without all three, park ticks don't run
	{ sModule = "Managers.HeatMapManager", sFunc = "Advance" },
	{ sModule = "StartScreen.Shared.StartScreenHUD", sFunc = "Activate" },
	{ sModule = "StartScreen.Shared.StartScreenHUD", sFunc = "Deactivate" },
}

-- Game modules BEAST relies on but doesn't hook
Pages.tDepends = {
	{ sModule = "Database.Main", sWhy = "InitContentToCall gives every pack the same list, and CallOnContent goes through it" },
	{ sModule = "Common.Object", sWhy = "subclasses copy their parent's functions when they are created" },
	{ sModule = "Game.BaseGame", sWhy = "TransitionToNewWorld, which GameScript copies: BEAST.World sends the close events before it runs" },
	{ sModule = "Windows.MainHUD", sWhy = "Trading & Storage opened from a park activates StartScreenGlobe without a world change" },
	{ sModule = "Database.GameDatabase", sWhy = "calls LoadPlayer, SavePlayer and RemovePlayer on every pack, and RemovePlayer before a profile loads again: BEAST.Store" },
	{ sModule = "Database.MainPlayer", sWhy = "LoadPlayer puts the loader's Data in tPlayer.tData, and SavePlayer gives the saver that same table: BEAST.Store" },
	{ sModule = "API.GameSave", sWhy = "api.save.RequestSaveMainPlayer only notes that a save is wanted: BEAST.Store's saves" },
	{ sModule = "Interfaces.IDialogStack", sWhy = "the priorities of dialogs: the fail-safe's notice" },
	{ sModule = "Managers.DialogStackManager", sWhy = "the data ShowDialog takes: the fail-safe's notice" },
}

-- Game page files that BEAST's page code relies on
Pages.tPageFiles = {
	{ sFile = "ui/js/common/lib/preact.js", sWhy = "options.afterUpdate: putting the row badges back after the game updates a row" },
	{ sFile = "ui/js/common/core/DataStore.js", sWhy = "getValue: what the row badges read; getValues, getContextChildrenListener and releaseListener (which throws on an unknown id): the animal data" },
	{ sFile = "ui/js/project/utils/ContextUtil.js", sWhy = "the contexts of the Market and Storage lists, which the animal data listens to (hubAnimalsData/animalMarketData|animalStorageData)" },
	{ sFile = "ui/js/project/data/Schemas/AnimalMarketAndStorageSchema.js", sWhy = "a row's fields: the animal data's key (species, name, gender, genes, colormorphLabel, auctionSource / source), and `id`, which is the slot" },
	{ sFile = "ui/js/project/modules/AnimalMarket/Components/MarketAnimalListItem.js", sWhy = "the class that the row badges find rows by, and the classes of the columns that badges can be placed in" },
	{ sFile = "ui/css/project/components/AnimalMarket/Components/MarketAnimalListItem.css", sWhy = "the layout of the columns that badges can be placed in" },
	{ sFile = "ui/js/project/modules/ListItems/ListItem.js", sWhy = "ListItem_labelContainer: the row's name column, which holds BEAST's badge box" },
	{ sFile = "ui/css/project/components/ListItems/ListItem.css", sWhy = "ListItem_labelContainer is position: relative, so BEAST's badge box sits in it" },
	{ sFile = "ui/js/project/modules/Frontend/FrontendModule.js", sWhy = "the Build label, which the line of loaded mods sits above" },
	{ sFile = "ui/js/project/modules/AnimalMarket/AnimalMarketModule.js", sWhy = "mods' pages close with the trade centre: its root, AnimalMarketModule_root, takes 'hidden' when it closes (pages.js)" },
	{ sFile = "ui/js/project/modules/HUB/Components/HUBSubMenu.js", sWhy = "puts the trade centre's rootClassName and modifiers on its root element (pages.js)" },
	{ sFile = "ui/js/common/core/Input.js", sWhy = "onShouldBlockInput: a listener returning true stops an input; a page's Esc (pages.js). Its document wheel listener cancels the wheel's default; a page cancels it too, so the hub page behind doesn't scroll" },
	{ sFile = "ui/js/common/core/Signal.js", sWhy = "dispatch returns true when any listener does: how onShouldBlockInput blocks (pages.js)" },
	{ sFile = "ui/js/common/core/InputTypes.js", sWhy = "InputName.Cancel is UI_Cancel, Esc's input (pages.js)" },
	{ sFile = "ui/js/project/utils/ProjectInput.js", sWhy = "ProjectInput.PauseMenu is UI_PauseMenu, Esc's input in a zoo (pages.js)" },
	{ sFile = "ui/js/common/components/ButtonBehaviour.js", sWhy = "buttons act on their input's press, so blocking the press is enough (pages.js); a button is 'down' from a left press until its release or the mouse leaves, as the toolbar dock's are (toolbarcore.js)" },
	{ sFile = "ui/css/project/Shared.css", sWhy = "the colour variables, their triplets and filters that the field kit's page frame and Ledger classes read (DESIGN.md)" },
	{ sFile = "ui/css/project/components/Container.css", sWhy = "the page header's icon (.Container_headerIcon: its size, white filter and gap), copied by the field kit's .BEAST_pageIcon" },
	{ sFile = "ui/js/project/modules/HUD/Components/ToolsBar.js", sWhy = "the zoo's tools column, ToolsBar_root ('hidden' while hidden), and its buttons' box, ToolsBar_buttons: BEAST's toolbar dock sits above it, lined up with its buttons; its tool buttons take wildArea in a Release-to-Wild area, as the dock's do (toolbarcore.js)" },
	{ sFile = "ui/css/project/components/HUD/ToolsBar.css", sWhy = "the tools column's place, the root's left padding and ToolsBar_bigButton's bottom margin (the gap between buttons), which the toolbar dock follows (toolbarcore.js)" },
	{ sFile = "ui/js/project/components/Button.js", sWhy = "the round tool button's parts in order and their modifiers (Button_root, Button_bg, Button_bgPattern, ButtonOutline_root, Button_content, Icon_root Button_icon; round secondary horizontalHover, hover, down, toggled, wildArea) the toolbar dock draws (toolbarcore.js)" },
	{ sFile = "ui/js/project/components/ButtonOutline.js", sWhy = "the button's outline part, one div ButtonOutline_root carrying the button's modifiers, which the toolbar dock's buttons build (toolbarcore.js)" },
	{ sFile = "ui/css/project/components/Button.css", sWhy = "draws the toolbar dock's round tool buttons: the background's colours (wildArea's), the icon's filters for hover, toggled and down (toolbarcore.js)" },
	{ sFile = "ui/css/project/components/ButtonOutline.css", sWhy = "draws the toolbar dock's buttons' ring: secondary's light outline, fainter on hover, gone while down (toolbarcore.js)" },
	{ sFile = "ui/js/project/modules/HUD/HUDModule.js", sWhy = "HUD_root takes 'RTW' in a Release-to-Wild area, when the toolbar dock's buttons take wildArea (toolbarcore.js)" },
	{ sFile = "ui/js/common/components/Layer.js", sWhy = "the pause menu, dialogs and pop-ups are layers in one LayerCollection, kept last in the body: the toolbar dock goes before it, so they cover it (toolbarcore.js)" },
	{ sFile = "ui/js/project/modules/Zoopedia/ZoopediaModule.js", sWhy = "ZoopediaModule_root, 'hidden' while shut: it covers the tools column without hiding it, so the toolbar dock hides while it shows (toolbarcore.js)" },
	{ sFile = "ui/js/project/modules/HUB/HUBModule.js", sWhy = "the trade centre ignores PauseMenu on a keyboard, so one Esc reaches pages.js twice: as PauseMenu, then as Cancel, the trade centre's Back" },
	{ sFile = "ui/js/project/modules/Notifications/NotificationsModule.js", sWhy = "the alert buttons' root, NotificationsModule_buttons, that the toolbar dock keeps clear of (toolbarcore.js)" },
}
