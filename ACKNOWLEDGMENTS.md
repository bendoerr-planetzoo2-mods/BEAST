# Acknowledgments

| Who | What | How BEAST uses it |
|---|---|---|
| Mike's Studios | Mike's QoL Toolbox for Planet Zoo 2 (PZ2QoL) | How a UI mod reaches the game's pages: loading the mod's UI overlay, the probe page, the page swap, unmapping at shutdown. BEAST's first code is taken from or rewritten after PZ2QoL. BEAST's row-badge helper and field kit are ported from PZ2QoL's score badges (`badges.js`, `pz2qol.css`, fork commit 4b1a3b4). |
| Mike's Studios | Planet Zoo 2 Modding Kit (MIT, © 2026 Mike's Studios) | Build tools, the mod template and the modding guide. Files copied from the kit keep its MIT notice. |
| OpenNaja and contributors | cobra-tools | Reading and building the game's archives (OVL files). |
| OpenNaja (Inaki) and contributors | ACSE, the Advanced Cobra Script Extender (Planet Zoo, Planet Coaster, Jurassic World Evolution 1 and 2) | The design: one shared mod; mods register through named functions collected from every installed mod; shared patch points for game code; a version check; a separate debug pack; loading a DLL from Lua with `package.loadlib` (BEAST Genes). Ideas only: ACSE is GPL-3.0 and none of its code is copied. |

Planet Zoo 2 is a game by Frontier Developments. BEAST is unofficial and not affiliated with Frontier.
