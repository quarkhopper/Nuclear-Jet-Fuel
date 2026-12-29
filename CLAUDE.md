# Nuclear Jet Fuel

A Teardown mod: explosions made of air. Read `DEVELOPERS.md` before changing the simulation.

## How it should be
- It's for cinematic videos, so the look comes first: strong black contrast, menacing, fire that reads as one burning mass. No flames that pulse or turn, and no little pops afterwards.
- What it does has to come out of the simulation. No code for one shape, room or preset. Settings belong to every bomb.
- The purer the simulation, the better. When something looks wrong, find the bug in the principle and don't hide it with a rule for small things, far things or certain places. Shortcuts for speed are fine when they apply to everything.
- The rain of small debris is part of the look.
- It has to be right inside of complex buildings too, until the last flame. No longer steps or larger cells to make it faster.
- Never skip or bake steps of the simulation, and don't limit how fast the air is.
- Trapped fire is out after about 4 seconds.

## Code
- Lua 5.1, plain functions and tables, no classes. Teardown's own functions are in `data/script_defs.lua` in the folder of the game.
- Watch the lines of code and the time each frame takes.
- Don't use keys that Teardown has itself (`data/input_settings.xml`): W A S D E F C, space, ctrl, shift, tab, esc, return, arrows, page up and down, 1 to 9, the mouse wheel, RMB.
- Keep the line endings that a file has.

## Working on it
- Check changes with the `check-explosions` skill, package with `release-mod`.
- Push only when Dan says so.
