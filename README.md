# Nuclear Jet Fuel - An explosive mod for Teardown
Explosions made of air. The air around a bomb is a grid of cells that have speed, pressure, heat and oxygen. The fuel is separate: thousands of bits that are carried along by the air, and burn where it's hot and there's oxygen left. Burning heats the air, and hot air needs more room and rises.

Everything you see comes from that. Nothing in the code knows about mushrooms, windows, chimneys or tunnels.

## How to use it
| Key | |
|---|---|
| LMB | Plant a bomb |
| X | Detonate |
| O | Open the menu |
| C | Next preset |
| M | Change how to plant: stick it to a surface, drop it in front of you, or turn an object into a bomb |
| B | Change how to detonate: all or one, oldest or newest first |
| N | Zero G mode, on and off |
| V | Clear all bombs and fire |

The keys can be changed in the options of the mod. A bomb that gets broken goes off too, so they set each other off. "Seconds between bombs" in the menu spaces them out when you detonate all of them, up to 20 seconds. At 0 they all go off together. Bombs use the preset that's active when they go off.

## Zero G mode
With this on, every bomb goes off like it does in space. The fire swells as a ball in all directions, slower and slower, and nothing rises. Debris, loose objects and you float too, within about 25 meters and until the smoke is gone. Good for films in space.

## Presets
- __Default__: a good, solid explosion
- __Gasoline__: hardly a bang, but a lot of dirty fire that needs air
- __Slow burn__: lazy fire that hangs around
- __Flash bang__: bright, violent and over in a blink
- __Small charge__: enough for a door
- __Incendiary__: white hot. Breaks nothing, but lights everything around it
- __Alien plasma__: violet, and stays hot for long
- __Light show__: blue fire that does no damage at all

Changes to a preset are remembered, and marked with a *. "Save as new preset" keeps them under a name of your own. Presets that were saved with version 7 keep their size and colors, the other options didn't mean the same.

## Options
Where 1 is the normal value, 2 is twice as much.
- __Fuel__: how much there is. This decides the size more than anything else.
- __Force__: how much gas comes out at once. Low is a whoosh, high is a bang.
- __How fast it burns__
- __Air it needs to burn__: with a lot, the fire suffocates in a closed room and burns where it gets out.
- __Heat__: hotter fire is brighter, needs more room and rises harder.
- __How fast it cools__
- __Soot__ and __how long smoke lasts__
- __Fire color__ and __smoke color__
- __How bright the fire is__, and the __light on everything around it__
- __How much it breaks__: how large the hole is that it blasts in to walls, and how much the heat eats away. More fuel makes that larger too, up to the most that Teardown can do.
- __How hard it throws things and you__
- __How many fires it starts__
- __How much flames hurt you__, and __from how far away__. Not through a wall.
- __Detail__: how many bits the fuel is divided in to. Lower is faster.

## Known limitations
- __Photo mode doesn't work properly.__ The flames are flat pictures that turn to the camera, but Teardown doesn't tell mods where the camera of photo mode is. As soon as you move it to another side, you see the flames on edge. Camera mods don't have this problem.

## For developers
How it all works, how to change it, and what went wrong before it worked is in [DEVELOPERS.md](DEVELOPERS.md).
