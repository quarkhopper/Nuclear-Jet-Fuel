---
name: check-explosions
description: Test or look at a change to Nuclear Jet Fuel without the game. Use after any change to the Lua code, before installing it, and when Dan reports something that looks or acts wrong in an explosion.
---

# Checking explosions without the game

Run everything from the root of the repository. It needs `lua5.1`; pictures also need `pip install numpy opencv-python`.

- `lua5.1 tools/test.lua` checks everything, in about 4 minutes. One test: `lua5.1 tools/test.lua debris` (also `crowd`, `menu`, `bombs`, `scatter`, `rockets`, `fire`, `condensation`, `shock wave`).
- `python tools/preview.py out.png --set fuel=5000 --meters 100` draws one. See `--help` for worlds, presets, night, and comparing two versions. Look at the picture yourself.
- `MOD=../other-copy lua5.1 tools/test.lua` tests another copy.

## When something is reported

1. **Make it happen here first.** Set up a case like the one in the report, and write down numbers for it (`newGame`, `addObject`, `plantBombs`, `frame` in `tools/game.lua`). Run it on the old code too: if the old code passes, the case isn't the one from the report.
2. **Find out what the air does at that moment**: speed, pressure and openness (`share`, `openX`) of the cells around it. Debris that jumped turned out to be air that was forgotten while it still had pressure, and not something about debris.
3. **Fix the cause for every place.** No rule for one kind of room.
4. **Add it to `tools/test.lua`** when it's something that could come back.

## What it can't show

`tools/game.lua` is a stand-in. Loose objects are cubes that don't turn or hit each other, breaking is rough, and there's no light on the surroundings. Its times only mean something compared to another version. So say what was only tested here, and let Dan try it in the game.
