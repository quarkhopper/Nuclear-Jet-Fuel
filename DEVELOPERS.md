# Nuclear Jet Fuel for developers

- [The idea](#the-idea)
- [Files](#files)
- [What happens when](#what-happens-when)
- [The grid](#the-grid)
- [One step](#one-step)
- [Walls](#walls)
- [Bits of fuel](#bits-of-fuel)
- [Damage](#damage)
- [Drawing](#drawing)
- [Values for each explosion](#values-for-each-explosion)
- [Size](#size)
- [How to...](#how-to)
- [Speed](#speed)
- [Things that went wrong before](#things-that-went-wrong-before)
- [Scattering](#scattering)
- [Rockets](#rockets)
- [What's saved](#whats-saved)
- [Publishing](#publishing)

## The idea
There are two things in the simulation: __air__, that does all the moving, and __fuel__, that gets carried along. The air is a grid of cells with speed, pressure, heat and oxygen. The fuel is a few thousand bits.

A bomb puts hot gas in to a few cells and drops bits of fuel there. The gas pushes the air away. The bits burn where it's hot and there's oxygen, that heats the air, and hot air needs more room and rises. Hot air that rises through cold air rolls up in to a ring, and that's a mushroom cloud.

__Everything has to come from that.__ There's no code for mushrooms, windows, chimneys, tunnels or doors, and none for one kind of bomb. When something looks wrong in a certain place, find out what the air does wrong there, and don't add a rule for that place. A fix that only works for one kind of room makes the next room worse.

## Files
| File | What's in it |
|---|---|
| `main.lua` | Where it starts: `init` and `tick`, and the modes |
| `input.lua` | Keys, planting |
| `ui.lua` | The legend and the menu |
| `options.lua` | The screen where keys can be changed. Teardown opens this one from the mod manager, so the name is fixed |
| `script/Air.lua` | The simulation and drawing it. All its numbers are in `AIR` at the top |
| `script/AirDamage.lua` | What the air does to walls, objects and the player |
| `script/Waves.lua` | The shock wave: points that go straight on and bounce, apart from the air. It breaks windows, sets off fuel tanks, pushes things, and you can see it as fog. Its numbers are in `WAVE` |
| `script/Vapor.lua` | Condensation: parcels of damp air that go along with the air in `Air.lua`, and turn to fog when they're lifted or the pressure is low. Only for the looks. How damp the air is comes from the `humidity` slider: 75 is as damp as real air can be, more is overdrive (`dampness`). The rest is in `VAPOR` |
| `script/Bombs.lua` | Bombs, detonating them, and `bombValues`: what the options mean for the air |
| `script/Scatter.lua` | Finds places around the map for bombs. Its numbers are in `SCATTER` |
| `script/Rockets.lua` | Rockets, from when they are fired until they are a bomb that goes off. Its numbers are in `ROCKET` |
| `script/Fires.lua` | Fires that Teardown spreads |
| `script/OptionSet.lua` | The list of options, and saving them |
| `script/Presets.lua` | Presets that come with the mod, and the ones that users save |
| `script/Defs.lua` | Version, registry keys, key bindings, modes |
| `script/HSVRGB.lua`, `script/Utils.lua` | Helpers |
| `img/fire1-8.png`, `img/smoke1-8.png`, `img/fog.png` | Pictures of flames, smoke and fog |
| `prefab/`, `vox/`, `snd/` | The models of the bomb and the rocket, and the sounds |

It's all plain functions and tables, without objects that have methods. Teardown can save and load the state of a script in the middle of the game, and that only works with plain data.

## What happens when
Every `tick`:
1. `handleInput`
2. `scatterTick`: sticks a few bombs to random places, when there are some to come
3. `scanBrokenTick`: bombs that got broken go off too
4. `rocketTick`: moves the rockets. One that has to go off is put in front of the other bombs
5. `waveTick`: moves the shock waves, and does what they do to things
6. `detonationTick`: sets off the bombs whose turn it is
7. `airTick`: for each explosion, `stepAir` when it's time for that, and always `drawAir`. The half of the shock waves behind it is drawn before that, and the half in front after it (`drawWaves`)
8. `lightFiresTick`: starts a few of the fires that the explosion asked for

`detonate` in `Bombs.lua` calls `explodeAir(pos, fuel, values, look, others, out, blasted)`. That finds air that's already there (`findAir`) or makes new air (`createAir`), and adds a source of gas and the bits. Then `startWave` starts the shock wave.

- `airs` is the list of explosions that are going on. Bombs within `TOGETHER` cells share one, so they really push on each other. There can be `MOST` of them, then bombs wait. `makeAirRoom` lets the smoke of an old one go away faster for that.
- `air` is the one that's being worked out right now. Nearly every function starts with `local a = air`.
- When only 1% of the bits is left the explosion is over. Its lists go to `emptyAirs` and are used again, because making new ones takes long.

The simulation has a fixed step of 1/30 second. It never skips one. When the computer can't keep up, the explosion gets slower. `dt` is never more than 1/30, so between steps `drawAir` moves the bits on a bit, from `a.ahead`.

## The grid
Up to `WIDE` x `HIGH` x `WIDE` cells (49 x 67 x 49). Everything is in flat lists:

```lua
i = x + (y - 1) * wide + (z - 1) * wide * high   -- x, y and z start at 1
```

So the neighbors of cell `i` are `i - 1` and `i + 1`, `i - wide` and `i + wide`, `i - layer` and `i + layer`. In world coordinates the middle of a cell is at `a.x + x * AIR.CELL`, and the same for y and z.

| List | What it is |
|---|---|
| `u`, `v`, `w` | Speed in m/s through the __low side__ of the cell, in x, y and z. The high side is the low side of the next cell |
| `midU`, `midV`, `midW` | Speed in the middle, the average of both sides |
| `pressure` | In m2/s2, which is Pascal divided by the density |
| `heat` | 0 is cold, about 1 is the hottest fire. Not degrees |
| `oxygen` | 1 is fresh air |
| `growth` | How much the air in it expands, per second |
| `swirl` | The part of it that mixes with each neighbor |
| `openX`, `openY`, `openZ` | How much of the low side is open, 0 to 1 |
| `around`, `share` | Those of all six sides added up, and one divided by that |
| `walls` | If there's something solid nearby. If not, the fast version of the code can be used |
| `u2`, `v2`, `heat2`, ... | Where the next values go. `swapAir` swaps them |

Speeds on the sides and pressure in the middle is called a staggered (MAC) grid. With everything in the middle of the cells, the pressure of neighbors gets out of step like a checkerboard.

__Only a part is worked out.__ There are two levels:
- `x0`..`x1`, `y0`..`y1`, `z0`..`z1` is the box that's in use. It grows by `AIR_BLOCK` cells when something happens near its edge.
- In that box, every row of cells along x has a part from `from[n]` to `to[n]`, with `n = (z - 1) * high + y`. That's where it's hot or faster than `BUSY`, and `MARGIN` cells around it. `chooseAirRows` works that out every step, and puts everything outside of it at rest. The part gets smaller by only one cell each step. `innerFrom` and `innerTo` is the part where all neighbors are in it too.

## One step
`stepAir` does this, in this order:

1. __`burnAir`__: adds up how much fuel is in each cell. When it's hotter than `IGNITE` a part of it burns, as far as there's oxygen. That gives heat. Heat is lost by glowing (`SHINE`, with the third power of the heat), by `COOLING`, and to `WALLS`. What gets hotter expands, that goes in `growth`. The sources of gas add a lot to that.
2. __`pushAir`__: first `LIFT` pushes hot air up. Then it finds the pressure that makes as much air go out of each cell as it should: what flows out has to be the same as `growth`. That's solved with `ROUNDS` rounds of red-black successive over-relaxation (factor 1.6), starting from the pressure of the last step. Last, the difference in pressure between cells changes the speeds. `STIFFNESS` lets air be squeezed a bit, so few rounds are enough.
3. __`damageTick`__: see [Damage](#damage).
4. __`stirAir`__: works out the speeds in the middle, finds what's busy, and mixes the air where it's sheared, for the swirls that are smaller than a cell (Smagorinsky). `SWIRL` is how much.
5. __`moveAirBits`__: see [Bits of fuel](#bits-of-fuel).
6. __`moveVapor`__: takes the parcels of damp air along, and works out how much fog is in them. It changes nothing else.
7. __`carryAir`__: the air takes itself along. For each cell it looks back to where that air was one step ago, and takes the values from there (semi-Lagrangian). Near walls it goes back one cell at a time, so it can't come from behind a wall. `DRAG` and `CALM` slow it down.

After that the box grows if it has to, and `chooseAirRows` finds the part for the next step.

After `LATE` seconds everything cools faster and faster (`LATE_COOLING`). Without that, trapped fire burns on forever.

## Walls
`findBlockWalls` looks at blocks of 4 x 4 x 4 cells. If `QueryClosestPoint` finds something near, it finds out how open each side of its cells is, with four rays for each. A ray goes through a whole row of cells at once, and starts again behind what it hits (`findOpen`). How many of the four get through is how open that side is.

- It only counts what's `large`, so debris doesn't stop the air. `airRay` and `airNear` do that. Use those, and not `QueryRaycast`.
- Blocks are looked at once. After that only the ones that changed: `wallChanged` puts them in a list, for holes and for large objects that moved. `lookAgain` does up to `LOOK_AGAIN` of them each step. One other wall gets a turn too, because parts of a building can come down later.
- The grid is lined up with the ground or wall next to the bomb (`airMiddle`), see [below](#things-that-went-wrong-before).

## Bits of fuel
A bit has a place, how much `fuel` is left, `heat` (just the heat of the air where it is), `age` since it went out, and `shade`, `size`, `picture` and `turn` for the looks. How much fuel it was is in `amount`, so with fewer bits there's the same fire.

`moveAirBits` lets it follow the air about one cell at a time, up to 12 times each step. When there's a wall near, `slideAirBit` looks ahead and lets it glance off. When its fuel is gone it's smoke, that lasts for `SMOKE_LIFE`.

The bits don't push on the air. They only burn in it.

## Damage
- __Walls__: `detonate` in `Bombs.lua` sets off one `Explosion` of Teardown itself, in the same place as the bomb. That's what breaks things in to loose pieces. `BLAST_SIZE` is how large it is, that goes with the third root of the fuel. Teardown can't do more than 4, that's a bomb with 5000 fuel. The air finds out about the hole a moment later (`changedAround`), and gets in. A bomb that's shut in on nearly all sides (`isShutIn`), like in a hole that a rocket drilled, waits for that hole. If not, the gas has nowhere to go and there's no fire, or it all shoots out of a narrow hole.
- __No duds__: the gas comes out of the cells around the bomb (`airSource`). In a place that's narrower than a cell they can all be closed. Then the bomb waits for its hole too, and if that doesn't help the gas comes out of the nearest opening (`openCell`). Both that and `openSpot` prefer the side that the bomb came from, so it's not on the other side of a floor.
- __`breakWindows`__: for closed sides it takes the pressure on one side minus the other. A ray finds what's there. If that's glass or foliage and the push is more than its `AIR_STRENGTH`, it makes a hole. There are at most `HOLES` of those each step. The gas gets out where it broke, so the pressure goes down by itself.
- __The shock wave__ (`Waves.lua`) is a field of its own, because a front that sharp doesn't fit in the cells of the air. `wavePressure` has how much pressure there is at a distance, from the energy of the bomb, with the law that was measured for real blasts on the ground (Sadovsky). That one pressure decides everything: where there's fog, which glass breaks (`shockWindow`), which fuel tanks go off, and how fast things and the player get (`shockSpeed`, by their size and mass, with the same `WIND` and `LIFTS` as the air). It passes only once, so nothing that it gets to may be left out. `shockThings` finds what the front got to since the last tick and that nothing is in front of. The humidity only changes if you can see it.
- __`blowObjects`__ and __`blowPlayer`__: `airPush` looks at the air on all six sides of something. The wind takes it along, and it goes to where there's less pressure. It gets a part of what the air does and never more, or light debris zigzags. Only places that are open to each other are compared: in a closed room the pressure stays high, and what lies next to a wall would jump. What closes an opening itself, like a door, gets the push that the air there would get (`pushClosed`). Wind gets under things that lie on something (`LIFTS`). With a lot of debris they take turns, and what's worked out is spread over the steps until the next turn. All at once, one thing would jump while the ones next to it stay. `limitPush` keeps it from getting too fast. With zero G, `weightless` takes gravity away from everything that moves.
- __`heatSurfaces`__: fire doesn't have to touch something to do something to it. `RAYS` rays each step go from random flames in random directions. The first `HOT` of those light what can burn. All of them can eat away what they hit, a small hole each time (`BITE`), larger the hotter the flame is, and burned black around it (`BITE_BURN`). Further away that happens less often (`BITE_RANGE`), and not more than `BITES` times each step. Counting what flames really touch didn't work: it happens all the time in a room, and hardly ever on a wall in the open.
- __`hurtPlayer`__: all flames within `HURT_RANGE` add up, unless there's a wall in between.

Teardown only allows a number of fires, and puts out old ones when there are more. `Fires.lua` lights a few at a time that aren't too close together, and tries them again later, because the explosion often breaks what was just burning.

## Drawing
`drawAir` draws every bit with one `DrawSprite`, that always faces the camera. They're sorted in `LAYERS` layers, from back to front, and the fog of `Vapor.lua` is in the same layers.

- How bright and what color a flame is only depends on the heat. `makeLook` makes a list of colors from the fire color.
- `shade` makes some patches darker. Bits that start next to each other have about the same shade, so the air rolls the patches up in to folds. Dark patches turn to soot first (`VEINS`).
- In the first `FLASH` seconds it's all bright, without smoke.
- There's one `PointLight` for every 5 meters of fire.

__Photo mode__: flames are flat pictures that `drawAir` turns to the camera. In photo mode the camera moves without that, so from another side they're seen on edge. There's nothing to do about it from a script: sprites that were drawn from `tick`, `draw` and `render` with `GetCameraTransform` all stayed where the camera of the player was. Camera mods do work, because they move the camera that `GetCameraTransform` returns. Particles of Teardown do turn along, but can't have pictures of their own, and look grainy when there are a lot of them on top of each other.

These don't work, all of them were tried: turning or wobbling sprites (it shimmers), flames that change size (it pulses), pictures of torn flames, and lots of tiny ones (popcorn).

## Values for each explosion
All numbers are in `AIR`, and those are for a normal explosion. Each explosion can have its own instead, in `a.values`. `useAir(a)` puts those in `AIR` before it's worked out, and `useAir(nil)` puts the normal ones back. So the simulation just reads `AIR.LIFT`, and doesn't know there's more than one kind.

`bombValues` makes that list, in three layers:
1. What the options of the preset mean
2. What the size changes
3. What the gravity mode changes, from `GRAVITY_MODES` in `Defs.lua`

That's why zero G works with every preset. It's only a list of values, there's no code for it.

## Size
`size` in `bombValues` is 1 for the default, and goes with the third root of the fuel. Larger explosions have:
- __larger cells__ (`CELL`), so there are about as many of them. They take about as long, and see walls less exactly. 2.5 meters is the most, so doors don't disappear.
- __slower cooling__. A large fireball has less outside for all that's inside. It has to stay hot long enough to roll up in to a ring.
- __a more even start__ (`ROUGH`) and __less of a bang__ for the same fuel (`GAS`), or that blows the ring apart.

Smaller explosions than the default have normal cells, and are choppier. That's on purpose.

## How to...
__Change the looks or the behavior__: change a number in `AIR`. Try it with a large explosion on open ground, in a small room, and next to a wall. Those go wrong in different ways.

__Add a preset__: add it to `SUGGESTED_PRESETS` in `Presets.lua`, with only the options that aren't normal. Don't change the `id` of one that exists, changes of users are saved with that.

__Add an option__: add it to `OPTIONS` in `OptionSet.lua`, then use `TOOL.yourKey.value` in `bombValues`. The menu, saving and presets work by themselves.

__Add a gravity mode__: add it to `GRAVITY_MODES`. `values` replace numbers from `AIR`, `scales` multiply them. A third one for the moon would be `values = {LIFT = 5, GRAVITY = 0.17}`.

__Let the shock wave break another material__: `AIR_STRENGTH` in `AirDamage.lua`. It only makes holes, so that's for things like windows.

__Set something off from other code__: `explodeAir(pos, fuel, bombValues(), makeLook(fireColor, smokeColor), 0)`, with colors as HSV.

## Speed
Nearly all time goes to the Lua code. For a large explosion about 60% of it is `pushAir`, `carryAir` and `stirAir`, and that depends on the number of cells that are worked out. Moving the bits and drawing them is about 25%.

- __The first second takes longest__, because the blast makes a lot of cold air fast. `BUSY` is the most important number for that. Too high and the wind stops close to the fire. Three things keep that from making gusts out of nothing: calm air that still has a lot of pressure or suction isn't forgotten, the part that's worked out gets smaller by one cell each step (`chooseAirRows`), and something solid that gets a hole fills up with the air next to it (`shareAir`).
- __It has to stay right inside of a complex building, until the last flame.__ So no longer steps and no larger cells to make it faster: those miss doors and thin walls.
- These were tried and didn't help enough: skipping cells at rest inside of a row (nearly all of them are needed), remembering how far walls are for the bits (1%), a list of rows without walls (3% for 31 lines), and not drawing what's deep inside of the fire. Smoke and fire have holes that show what's behind, so either there are bright specks in the black, or hardly anything is left out and finding that takes as long as it saves.
- `ROUNDS`: with fewer, the pressure is less exact.
- `BITS`: fewer is faster and shows gaps. That's the "Detail" option.
- The inner loops have copies of the same code for cells with and without walls, and read lists in to local variables first. That's ugly and a lot faster.
- To measure it, use `GetFps()`. `dt` and `GetTime()` don't show it, since they never go faster than 30 steps a second when it's slow, and `os.clock` isn't there. Compare explosions in the same place, with recording on or off for both.

## Things that went wrong before
- __It leans to one side, always the same one.__ There were two reasons. The rays that look for walls skimmed 5 cm over the ground, and any bump on one side was a wall. That's why `airMiddle` lines up the grid. The other one was a fixed random seed for testing, which was just the same explosion over and over.
- __Walls that don't break in to loose pieces.__ `MakeHole` only takes voxels away. Cutting cracks with `DrawShapeLine` and material 0 works and looks good, but Teardown doesn't notice what came loose. `SplitShape` finds some of that, and some of it stays floating, and it takes too long for something large. `Explosion` does all of it at once. One of those wherever the air pushed too hard worked too, but some went off seconds later and far away from the fire. So now it's just one.
- __It goes to the nearest edge of the grid.__ The box has to be as large to all sides.
- __It drifts sideways, or swirls for no reason.__ Speeds were taken along half a cell off. That's why `carryAir` moves the speeds in the middle, and adds only the change to the sides.
- __Burning bits far away on their own.__ They went a whole step in a straight line through air that's only fast in one spot. They have to follow it a cell at a time.
- __Fire that keeps burning in a corner.__ Bits got stuck in nooks. That's why they glance off a bit more than they should.
- __Fire goes up without gravity.__ The blast bounces off the ground and keeps going. That's what `DRAG` in the zero G mode is for.
- __Black smoke in front of the fire at the start.__ `IGNITE` begins at 0 and takes `BLAST` seconds to get to its normal value, and `FLASH` hides the rest.
- __It crashes for a bomb inside of something solid.__ There's no air to go off in. `openSpot` looks for some, and if there's none `explodeAir` returns false.

## Scattering
`scatterBombs` sets how many are to come. `scatterTick` does `TRIES` tries in each tick, until they're all there or nothing was found `GIVE_UP` times in a row. One try is:
1. `findStandingPlace`: a random point in the map, and from there down to a floor with enough room to stand on it. Every other bomb first looks for a point with something above it, or nearly all of them would be outdoors.
2. `findSurface`: from the eyes of somebody who stands there it looks in random directions. What's within `REACH` gets the bomb. That's why you can always get to them, and none are inside of a wall.

## Rockets
`moveRocket` looks along the path as far as the rocket goes in this tick, and further when the fuse is below 0. When something is there, it puts the rocket exactly where it has to go off, so that doesn't depend on the frame rate. With a fuse above 0 `drillRocket` takes over from the point of impact. It goes on in steps of `DRILL` meters and makes a hole wherever there's something. It stops at `ROCKET_STOPS`, or when a ray still hits something where it just drilled (that `MakeHole` cuts something says nothing, it can be the grass on an unbreakable floor). Then it goes off `BACK` meters in front of that. `pos` is the nose, and the model is behind that, or it would break on its own holes.

## What's saved
In the registry, below `savegame.mod.tool.jetfuel.quarkhopper`. That's the name of the mod this started as, and changing it would lose everything that users saved:
- `keybind.*`, and `plantmode`, `detonatemode`, `gravitymode`, `spacing`, `scatter`, `depth` (the fuse of rockets), `damp` (the humidity slider)
- `active`: the id of the preset in use
- `edits.<id>`: changes to a preset, only the options that differ
- `preset.<slot>.name`, `.base` and `.options`: presets of the user

A set of options is one text: the version, then `type;value;key;name` for each option, with `|` in between. If the number before the dot in `CURRENT_VERSION` changes, older saves are ignored. Only change that when the same values don't mean the same thing anymore. From version 7 the size and the colors are still read (`apply_saved_options`).

## Publishing
- When a mod is uploaded for the first time, Teardown puts an `id.txt` in the folder, with the key it got. With that file there it's an update of that mod, and not a new one. It's in `.gitignore`, so a copy from GitHub never has somebody else's key. Keep a backup of yours.
- The text in the workshop is `description` in `info.txt`. The mod menu of the game shows it too, and doesn't know the tags of Steam like `[h1]`, so leave those out.

## Tools
These are in the repository, and not in the mod that players get. They need Lua 5.1, and the ones in Python need Python 3.

| Command | |
|---|---|
| `lua5.1 tools/test.lua` | Checks the mod without the game, in a few minutes |
| `lua5.1 tools/same.lua OLD` | For changes that only make it faster: shows if anything else changed, compared to another copy |
| `lua5.1 tools/speed.lua OLD` | How much faster it is than another copy |
| `python tools/preview.py out.png` | Draws an explosion like the game would. `--help` has the options. Needs `pip install numpy opencv-python` |
| `python tools/package.py` | Makes a folder and a zip of only the mod, in `dist`. `--install FOLDER` puts it in the game too |

`tools/game.lua` is a stand-in for the game that the first two use. Upload the mod from the folder in the game and not from the repository, or the tools go along. `CLAUDE.md` and `.claude/skills` tell Claude how to work on this.
