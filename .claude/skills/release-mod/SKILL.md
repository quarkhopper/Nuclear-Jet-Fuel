---
name: release-mod
description: Package or install Nuclear Jet Fuel without the tools. Use when Dan wants to install it in the game, make a zip, or upload it to the Workshop.
---

# Packaging the mod

1. `lua5.1 tools/test.lua` has to end with "All fine".
2. `python tools/package.py` makes `dist/Nuclear Jet Fuel/` and a zip. With `--install FOLDER` it also puts it in the folder of the mod in the game (`Documents/Teardown/mods/Nuclear Jet Fuel`). It stops when a file is missing.
3. New kinds of files have to be added to `MOD_FILES` in `package.py`, or they don't go along.
4. Dan has to go out to the main screen of the game and back in before he sees a change.
5. He uploads it himself, from the mod manager of the game. The `id.txt` in his mod folder is what makes that an update and not a new mod, so never delete or commit it.

Never upload from this repository: the tools would go along. Push to GitHub only when Dan says so.
