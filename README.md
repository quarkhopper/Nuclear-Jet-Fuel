# Nuclear Jet Fuel - An explosive mod for Teardown
Explosions made of air. The air around a bomb is a grid of cells that have speed, pressure, heat and oxygen. The fuel is separate: thousands of bits that are carried along by the air, and burn where it's hot and there's oxygen left. Burning heats the air, and hot air needs more room and rises.

Everything you see comes from that. Nothing in the code knows about mushrooms, windows, chimneys or tunnels.

## How to use it
| Key | |
|---|---|
| O | Open the menu |
| LMB | Plant a bomb, or fire a rocket |
| X | Detonate |
| M | Change how to plant: stick it to a surface, drop it in front of you, turn an object into a bomb, or fire a rocket |
| B | Change how to detonate: all or one, oldest or newest first |
| N | Scatter bombs around the map |
| V | Clear all bombs and fire |

The keys can be changed in the options of the mod. A bomb that gets broken goes off too, so they set each other off. "Seconds between bombs" in the menu spaces them out when you detonate all of them, up to 20 seconds. At 0 they all go off together. Bombs use the preset that's active when they go off.

## Rockets
Choose "Fire a rocket" with M or in the menu, and LMB fires one. It flies straight to where you aim, and brings a bomb with the active preset. It goes off by itself, X isn't needed. The slider "Rockets: meters into the target" in the menu is the fuse:
- __0__: on impact.
- __Above 0__: it drills that far into the target first, up to 10 meters, and makes a hole through everything on its way. So with 3 it goes through the wall and explodes in the room behind it. What can't be broken stops it, and then it goes off a meter in front of that.
- __Below 0__: that many meters before it gets there, up to 20. When the target is already closer than that, it goes off right in front of you.

Glass and leaves count as a target too. A rocket that something else breaks goes off where it is, and one that hits nothing is gone after 300 meters.

## Scattering bombs
N sticks 10 bombs to random places around the map, on floors, walls and ceilings, indoors and outdoors. They're always within reach of a place where you can stand. "Bombs to scatter around the map at once" in the menu changes how many, up to 50. They're the same as the ones you plant yourself: X detonates them and V clears them. Only a few explosions fit at the same time, so with a lot of them the rest wait for their turn.

## Zero G mode
You can turn this on in the menu, with "Gravity". With it, every bomb goes off like it does in space. The fire swells as a ball in all directions, slower and slower, and nothing rises. Debris, loose objects and you float too, within about 25 meters (more for large explosions) and until the smoke is gone. Good for films in space.

## The shock wave
You can see it as a dome of white fog that races ahead of the fire, as far as it has any force. It breaks windows, sets off fuel tanks, and shoves loose things and you. It bounces off the ground and walls, and gets weaker with distance like it was measured for real explosions. More fuel and more force make it stronger and go further. The fog is condensation, see below. Without it the wave is still there.

## Condensation
The air around the explosion is damp. Where the fire pulls it up or sucks it thin it cools down, and you see white fog: caps on top, rings around it and a collar around the stem, like on a nuclear cloud. It's worked out from how the air moves, so it's different each time. "Humidity" in the menu sets how damp the air is, for this and for the fog of the shock wave. The normal value is 75%, that's air as damp as it can really be. Above that is overdrive. In dry air there's hardly any, and at 0 there's none. It's only for the looks, and the same for all presets.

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
- __How much it breaks__: how large the hole is that it blasts into walls, and how much the heat eats away. More fuel makes that larger too, up to the most that Teardown can do.
- __How hard it throws things and you__
- __How many fires it starts__
- __How much flames hurt you__, and __from how far away__. Not through a wall.
- __Detail__: how many bits the fuel is divided into. Lower is faster.

## Known limitations
- __Very large bombs see buildings less exactly.__ The cells of the air are 1 meter for a normal bomb, and up to 2.5 meters for the largest. Narrow corridors and doors get blurry then. In a gap that's narrower than a cell, the fire can come out of the nearest opening instead of from the bomb itself.
- __Photo mode doesn't work properly.__ The flames are flat pictures that turn to the camera, but Teardown doesn't tell mods where the camera of photo mode is. As soon as you move it to another side, you see the flames on edge. Camera mods don't have this problem.

## For developers
How it all works, how to change it, and what went wrong before it worked is in [DEVELOPERS.md](DEVELOPERS.md).
