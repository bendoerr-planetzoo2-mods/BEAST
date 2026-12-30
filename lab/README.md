# Lab

Small mods for trying BEAST's features in the game. They aren't for players.

| Mod | Purpose |
|---|---|
| [`FailTest`](FailTest) | Fourteen mods that each fail in a different way, to show BEAST contains them |
| [`ThirdTest`](ThirdTest) | Labels on animal rows, beside another mod's |
| [`HookTest`](HookTest) | Two mods that hook the same game function |
| [`ErrorTest`](ErrorTest) | Log the game server's errors |
| [`PageTest`](PageTest) | Pages of a mod's own, in Trading & Storage and in a zoo, with settings |
| [`PanelHookTest`](PanelHookTest) | Add to one of the game's own panels, and change what another draws |
| [`ParkFetchTest`](ParkFetchTest) | Read the animals in a zoo |
| [`ParkTick`](ParkTick) | Run code only while a zoo is open |
| [`SettingsTest`](SettingsTest) | One setting of each type |
| [`ToolbarTest`](ToolbarTest) | Buttons in the zoo's toolbar, one of which always fails |
| [`FrameWatch`](FrameWatch) | Time the game's frames, with or without other mods. Runs without BEAST |

Build one from the repo root:

```
python tools/build_pack.py --cobra-tools DIR --src lab/PageTest --out build
```

`tests/` loads every one of these, so they also work as examples.

Some plans and reports in `docs` mention older packs, such as BEASTLab, and older folders, such as `lab/p4`. The last commit that has them is `7d74e35`.
