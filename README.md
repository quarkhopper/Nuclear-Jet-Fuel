# Nuclear Jet Fuel - An explosive mod for Teardown
## Description
I created this mod to produce evolving volumes of fire with pseudo-physics (physics with corners gruesomely cut) that make ballooning, mushrooming fire. I was not satisfied with the way explosions looked in Teardown, or the way they looked in a lot of other mods. I really wanted that Michael bay look of billowing fireballs. I created an earlier mod called "Bay Bomb" that became modestly popular, but wanted to build something more interactive with the environment and behaved in a more realistic way. That became "Jet Fuel", and this is what it grew in to. This mod allows you to tweak most aspects of the explosion (to the point you can create something really alien looking if you wanted). 
## Definitions
### Bomb
Any shape that can produce an explosion by breaking or on command.
### Canister
An object the player can spawn that functions as a bomb.
### Infused shape
A shape that has been infused by the player and becomes a bomb.
### Spark
One simulated point of fire that consists of a fire tile particle and point light source. A spark's motion is controlled by the simulation. Sparks have contact effects on surfaces, such as creating holes in materials. Spark lifespan is determined by the number of allowed splits and a random chance to fizzle out.
### Explosion
The result of a detonation of either a canister or an infused shape. An explosion adds sparks to the simulation.
### Simulation
The collection of all sparks and parameters affecting their behavior.
### Fireball
A subgroup of sparks that are associated by distance and controlled as a group by the simulation separately from other groups. Fireballs can be thought of as one group of fire sparks moving together in a toroidal motion upward (typically). The center of a fireball is used as an origin for measuring distance and relative motion to all sparks contained in that fireball, affecting their motion and lifespan. Sparks are assigned to fireballs dynamically as the simulation progresses.
### Smoke
A spark that has died (from fizzling or running out of splits) becomes a puff of soot. Soot is in the same flow of air as the burning gas, but it lost the heat that made it rise. So it falls behind the fireball, and the air that rushes in underneath draws it in to a trail. There's no separate stem: if the fire moves in a way that would leave one, it does.
## General principles
The simulation runs through a number of phases every tick to push around units of fire called "sparks" that comprise the volume of fire in the explosion. The mushrooming motion of the sparks is due to the sparks splitting apart at random times and into random numbers of child sparks, and moved around by competing forces. The explosion lifetime is governed by the opposition of sparks splitting into new child sparks vs. the tendency to "fizzle" out at a constant frequency. 
The movement of sparks is carried by the flow of hot air around an average location in groups called "fireballs". Other factors dictate spark behavior and give some unpredictability to the evolution of the explosion. 

When you blow up bombs, you're really creating centers of fire, but once the fire is free it is all considered one simulated mass of fire. In that respect, putting a line of bombs down isn't creating _more_ fire, it's just _spreading the fire around_ that's allowed to exist at the same time. If there's no detonation trigger value (i.e. it's set to -1) all your bombs explode at once and the available fire is spread among the explosions. Individual bombs also allow for chain reactions to occur, but the fire on-screen is still the same amount in total - the simulation limit (see the "Sparks simulation limit" option below).
## Flow diagram
In one tick, the following sequence is executed (with some generalization):
- All explosive items (bombs) are checked for having broken shapes. If the shape is broken, the bomb is added to the list of bombs to detonate (at the appropriate time, see "detonation trigger" option below).
- All bombs that are due to be detonated are either detonated or added to the list to be considered on the next tick (see "detonation trigger" option below)
- Fireball determination and calculations. Each explosion starts as one fireball. The flow of hot air for each fireball is worked out from its size, heat and age (see fireball flow options). This is the unit of the simulation that produces toroidal effects and mushrooming fire.
- For the first half second, the fire is inside of the pressure wave of the explosion. It can't be seen, but nothing gets ahead of it, so explosions start out round. It pushes off from the ground and from walls. An explosion always makes the same volume of hot gas, so what doesn't fit in a room bursts out through the windows and holes. How big it gets depends on the blast speed and bomb sparks options (`BLAST_TICKS`, `BLAST_SIZE`, `BLAST_STRETCH` and `BLAST_LIFT` in `/script/Defs.lua`). Explosions that are smaller than `FULL_SIZE` also have smaller puffs, and expand less. When it's gone the hot air takes over.
- An explosion makes the same amount of gas wherever it is, so what can't go one way goes further another way. How much further than it would go in the open is how much it's drawn out. Puffs are that much thinner and longer, and go their own way instead of along with the fireball, until they have mixed with the air (`MIX_LENGTH`). In the open that's zero. Nothing looks for openings or walls: fire that shoots out of a window, a tunnel or a pit is just what comes out of this.
- Flames are stretched along with the flow, but less when the gas is drawn out (`STRETCH_ROUND`). So what shoots out of an opening is almost round and not a bunch of needles.
- The sparks are only samples of the gas, so flames are scattered at random in the space between them. Otherwise each spark is a kernel of its own, and the edge of thin gas looks like popcorn. Making the flames larger instead gave hairy sheets that pulsed.
- A flame that's large on the screen and mostly alone would be recognized as a picture. So there are smaller, dimmer and redder ones around it (`AROUND`), and it blends in to the smoke. They keep their place: when they turned or jiggled it shimmered, and when they spread it got fuzzy. This only looks at how large a flame is on the screen and how much other fire there is next to it, so it's the same everywhere. There are at most about `MAX_AROUND` of them, for the loneliest flames first.
- [J] shows a grid of single flames that don't move, put together in several ways, with patches of known brightness below. It's for screenshots (see `TestGrid.lua`).
- [K] starts a test series: the first time it chooses the place, then it fires one explosion after another there. These are the new kind of explosion, that isn't used for bombs yet: the air is a grid of cells with speed, pressure, heat and oxygen, and the fuel is carried along by it (see `Air.lua`). It's worked out while you watch, so it's slow. How long each step takes and how many cells and bits of fuel there are is shown on the screen. Each explosion has other values from Air.lua. They do damage: the pressure of the air breaks walls that aren't strong enough, wind blows objects away, and the fire gets out where something broke (see `AirDamage.lua`). With `DAMAGE = 0` in Air.lua or in the values of a test the place stays the same. The left and right arrows choose another one. The place and what's next are saved, so you can start the level again in between. [V] forgets them (see `TestSeries.lua`).
- A flame is only as hot as what's around it lets it be (smooth puffs only). One that's more than `LONE_BRIGHTER` times as bright as everything within a few meters is dimmed, and a dimmer flame is redder. So a few hot puffs in black smoke look like embers and not like popcorn.
- Fire has its own clock, that runs on pressure. Under full pressure everything goes `PUSH_SPEED` times as fast, and when the pressure is gone it slows down (`PUSH_FADE`) to `REST_SPEED`. So it bursts out in a flash and then rolls on, a bit faster than normal, to the end.
- The energy of an explosion has to go somewhere. What doesn't fit in the space around it is kept as a budget for that explosion, and pushes on the fire that can still move, to where there's less fire. It's used up by the sparks that fly free, the ones that run in to things leave it to them. Until then it shoves whatever it runs in to, and burns deeper holes. So a bomb deep in a tunnel shoots out like a gun, and in a bunker it goes through all of the halls. In the open there's nothing left over. See the `BUDGET_` values in `/script/Defs.lua`.
- A fireball only rolls up in to a ring when it has a large part of the fire, and while it can rise (`ROLL_RISE`, `ROLL_MASS`). Otherwise it just expands and cools down. The more boxed in the explosion is, the less it rolls (`ROLL_ROOM`). `ROLL_POWER` makes all of them roll harder.
- There can only be so many flames (`MAX_SPRITES`), so they go to where they can be seen. Fire behind a wall or behind the camera hardly gets any (`UNSEEN`). Flames never get too large on the screen (`LARGEST_FLAME`), so fire that's close gets more of them to fill the same part of it.
- Fire keeps other fire warm. With hardly any around it (`THIN`), cold air gets through it and it cools the more it moves (`THIN_COOLING`).
- After the pressure wave comes low pressure, and air rushes back in. It's one short pulse, like a wave in reverse, after the leftover energy is spent (`REBOUND_TICKS`). It kicks fire and smoke back a little, strongest at the edge and nothing in the center. The air comes in low, so it also goes up (`REBOUND_LIFT`). It gets larger with the cube root of the number of sparks, like a real blast does with its energy.
- Fire with little other fire around it isn't insulated and turns to smoke soon, also when it stands still (`THIN`, `THIN_LOSS`). Pressure doesn't help against that.
- The wave also hits everything that can move and isn't behind something else (`BLAST_SHOVE`). The larger an object is, the harder it's hit.
- Air slows fire down, more when there's less fire around it and much more when it's fast (`AIR_DRAG`). So what's shot out of an opening stays together in one cloud.
- A streak of fire never turns around like a stick. It gets round first, and then it can stretch in another direction.
- Work is only done where something changes. Sparks look ahead for surfaces, and don't look again until they get there or turn away (`LOOK_AHEAD`, `ASTRAY`). Puffs in a steady stream keep going the same way, and work out the flow more often when it changes (`STEADY_FLOW`, `STEADY_TICKS`). So it's fast in the open and takes longer in a maze.
- Fire that got cut off as a small bit cools down fast. When several fireballs are in the same place they're drawn as one (`FRAGMENT` and `FRAGMENT_COOLING` in `/script/Defs.lua`).
- Fireballs split up when something comes between their sparks, and merge when they meet (see splitting and merging).
- For every spark that has died in the last tick and became "smoke", a smoke particle is generated.
- Spark behavior and motion simulated
  - Spark may fizzle by random chance (see fizzle frequency option)
  - Sparks that meet a surface burn it (see erosion options), then spread out along it instead of going through. Objects that fly through the fire drag it along behind them (see debris drag)
  - Fire that's stopped by a ceiling collects in a layer under it (see fire and surfaces)
  - Sparks take over some of the motion and heat of the fire around them (see stickiness)
  - Sparks are carried by the flow of hot air in their fireball (see fireball flow options)
  - Player is hurt if too close to the spark (see spark hurt option)
  - Spark will split by random chance (see spark split options)
  - The simulation culls sparks if there are more sparks then the set limit (see sparks simulation limit option)
  - Sparks are turned into smoke particles if they are dead (fizzled or have dropped to "death" speed)
  - Spawn fires on objects near the fireball. If spawned on glass, a hole is made instead.
- Objects are impulsed by fireballs
## Game controls
All keys can be changed in the options for the mod in the mod manager.
### Plant a bomb (default [LMB])
What this does depends on how you've chosen to plant (see below). Hold it down to keep planting.
### Detonate (default [X])
Explodes your bombs, as long as any voxels of the original shape remain. Which ones depends on how you've chosen to detonate (see below). If the detonation trigger option is set, each bomb waits for the fire of the last one to die down. The number of sparks is in the lower left of the screen. 

All sparks share the same simulation limit (see options below). Once this limit is exceeded, sparks are randomly removed. This means that if you detonate several bombs simultaneously there will be smaller amounts of fire associated with each one. Raise the simulation limit to allow for more total fire if this is desired.
### Open the menu (default [O])
See the menu below.
### Next preset (default [C])
Switches to the next preset without opening the menu. The preset in use is shown at the bottom of the screen.
### Change how to plant (default [M])
- __Stick to surfaces__: a canister is attached with a joint to the surface you're pointing at.
- __Drop in front of you__: a canister is spawned directly in front of you.
- __Turn objects into bombs__ (infuse): makes a bomb out of the shape you're pointing at. Shapes are outlined in white if they're not yet infused, yellow if they are, and red if they will detonate soon. Click an infused shape to un-infuse it.
### Change how to detonate (default [B])
- __All, oldest first__: every bomb goes off, in the order they were planted.
- __All, newest first__: every bomb goes off, starting with the one planted last.
- __One, oldest first__: each press sets off the bomb that was planted first.
- __One, newest first__: each press sets off the bomb that was planted last.

The order of the first two shows when bombs wait for each other (see the detonation trigger option).

Other bombs may go off too if they're broken by an explosion.
### Switch between smooth and particle smoke (default [N])
Switches how fire and smoke are drawn, right away and for all presets. It's remembered.
- __Smooth__: every puff is a picture that's really see-through (in the `/img` folder: `fire1.png` to `fire8.png` and `smoke1.png` to `smoke8.png`). Puffs are carried by the gas the whole time, swirl around and get stretched in to streaks. When a puff of fire burns out it leaves black smoke behind. Smoke doesn't get any light from around it.
- __Particles__: Teardown's own smoke. It gets light from around it, but it's grainy, with small squares at the edges when it moves fast. That's because Teardown leaves out random pixels instead of blending them.

The look of smooth smoke can be changed in `/script/Defs.lua`: `SPRITE_GLOW` (how bright fire is), `SPRITE_FIRE_DENSITY`, `SPRITE_SMOKE_DENSITY`, `SPRITE_AMBIENT` (lower is blacker smoke), `SMOKE_AGING` (how much lighter smoke gets while it thins out), `SMOKE_DEPTH` (how dark it is inside of the cloud), `SMOKE_FIRELIGHT` (the fire lights up the smoke), `SPRITE_SIZE` and `SPRITE_FIRE_SIZE`, `SPRITE_SHARE` (how many puffs there are, lower is faster), `BURNED_SMOKE` (how much of the fire leaves smoke behind), `BURNED_LIFE` (how long that lasts), `SWIRL` and `STRETCH`.
### Clear all bombs and fire (default [V])
Removes all canisters, un-infuses all shapes, and removes all sparks from the simulation. Does NOT remove fires started by the simulation. 
## The menu
Presets are on the left, and the options of the one in use are on the right. Drag a slider to change an option, or click its number to type an exact value. Close the menu with the Done button, [Return/Enter], or the key that opened it.

Every change is saved right away, also applies to bombs that are already planted, and is loaded again the next time you play. How you plant and detonate is remembered too. Saved options also carry over to new versions of the mod, unless the major version (the number before the dot) has changed.
- __All options__ shows every option, instead of the ones that matter most for this preset.
- __Save as new preset__ saves the current options under a name (letters, numbers and spaces). It gets the same options as the preset it's based on. Using the name of one of your presets again replaces it. You can have up to 10.
- __Reset this preset__ puts the preset in use back to how it was saved.
- __Undo all changes__ puts all presets back to how they were when you opened the menu.

### Presets
Each preset is a kind of explosion with its own options. Changes are remembered for each preset separately, so you can switch between them without losing anything. A star after the name means it has changes.

The suggested presets, and the options in the menu of each, are defined in `/script/Presets.lua`:
- __Default__: the standard fireball
- __Big mushroom__: huge rolling cap that climbs high
- __Slow burn__: lazy, lingering fire that hangs around
- __Gasoline__: wide, dirty orange fire with black smoke
- __Flash bang__: bright, violent and over in a blink
- __Small charge__: little puff with a tiny mushroom
- __Incendiary__: small and white hot, and it stays low. It doesn't make holes or push things around, it just lights everything around it that can burn. How far it reaches is the ignition and hurt radius option, and the most fires started at once option is how many things it lights
- __Zero gravity__: drifts outward with no up or down
- __Alien plasma__: violet fire with a tight, fast roll
- __Object storm__: drags everything nearby into the fire
- __Light show__: blue fire that does very little damage
## Game options
The following are all of the options, roughly in the order they appear with "All options" on. The menu of each preset shows only some of them. 

All calculations are in pseudo-code for clarity. 

Brackets around words `[like this]` should be treated as a single variable. 

Variables with `_n` at the end `likeThis_n` are normalized (guaranteed to be between 0 and 1).

Variables with `_v` at the end `likeThis_v` are 3D vectors.

Variables with `_uv` at the end `likeThis_uv` are unit 3D vectors (length 1).

Variables in all caps with underscore spaces `LIKE_THIS` are constants that are defined in `/script/Defs.lua` for those who have copied the mod locally and wish to change them. 

Vector math, where applicable: `(dot)` indicates the vector dot product operator, `(cross)` indicates a cross product operator
### Spark color
Color of spark (fire) point lights illuminating white "puff" tiles. Essentially, the color of the fireballs.
### Smoke color
Color of the smoke particles.
### Fireball direction
The direction fireballs travel. This direction is used with the location of the spark in relation to the fireball center to determine toroidal motion. By default, this is set to (0,1,0) to set fireballs moving upward, as one would expect on Earth with a hot fireball. If another direction is desired, it can be set here. This can also be set to (0,0,0) to simulate explosions in zero gravity, where fireballs only expand. Only the direction matters, not the length.
### Sparks simulation limit
Total number of sparks allowed in the simulation at the same time. When this limit is exceeded sparks are removed at random until below the limit. This applies to ALL fire from ALL bombs in the simulation.
### Bomb energy
The actual number of spark splits __distributed among all sparks in one bomb explosion__. Every tick, there's a chance a spark will split into child sparks, and when that happens, the child sparks are initialized with the remaining split count of its parent. This effectively limits the lifespan of the fireball along with the fizzle frequency (see below). This number is the number of splits __distributed into all the sparks for one explosion__, meaning, depending on how many sparks are in the explosion (see "bomb sparks" option below), all these splits may be distributed into very few sparks making them very __long-lived__, or into many sparks making the overall explosion very __short-lived__.
### Bomb sparks
The number of sparks that are spawned by a bomb explosion. 
### Detonation trigger (next bomb waits until sparks drop to)
Spaces out explosions. After a bomb goes off, the next one waits until the fire has passed its peak and died down to this many sparks. Low values wait until the last fire is almost gone, and higher values overlap them more. A value of -1 turns waiting off, so all bombs go off together.
### Fireball sparks max (maximum number of sparks, fireball)
The maximum number of sparks that can be assigned together in a fireball before a new fireball is defined. The flow of hot air (see fireball flow options below) applies to only one fireball and the sparks assigned to it. 
### Fireball radius
The largest a fireball can be. Sparks further than this from the center become another fireball, if enough of them drifted off together. 
### Blast power
The explosion power (as defined by Teardown: 0-4) that is triggered for each bomb detonation. 
### Blast speed
How strong the pressure wave of the explosion is. Together with the number of bomb sparks this decides how large the first ball of fire gets. 
### Spark hurt (to the player)
A number that determines the point at which the player is hurt by proximity to a spark. The ignition radius (see below) is used to calculate how much damage is given to the player by proximity to a spark. 
#### Calculation 
>     dist_n = [distance from spark] / [ignition radius]
>     hurt_n = minimum(1, dist_n) ^ 0.5
>     if hurt_n > [spark hurt] {
>         [new player heath] = [current player health] - (hurt_n * SPARK_HURT_SCALE)
>     }
For the value of `SPARK_HURT_SCALE`, see "other values" below. 
### Spark erosion soft
The number of voxels removed from soft materials on hit by a spark
### Spark erosion medium
The number of voxels removed from medium materials on hit by a spark
### Spark erosion hard
The number of voxels removed from hard materials on hit by a spark
### Ignition and hurt radius
Radius used in starting fires from the center of a fireball. Ignition occurs in two phases: a raycast is done from the center of the fireball and, if it hits a surface, a second set of raycasts are done from that point. If the second raycast hits an object then a fire is started at that point. Essentially, a raycast and a "bounce" is done to find the location to start a fire. This radius is also used to determine how far away a player can be hurt by a spark. 

Teardown puts out the oldest fires when there are too many (200, unless a mod raises it). So the fireball only starts a few at a time, spaced apart, and when there are 150, old fires are put out to make room: first the ones that were lit longest ago, then the ones farthest out. From there Teardown spreads them. Places where a fire was started get a second try after the fireball is gone. The mod also raises the limit to 1000. Teardown can still put out fires when the frame rate gets low. Change the most fires started at once option (see below) for more or fewer, or `MAX_FIRES` and `FIRE_SPACING` in `/script/Defs.lua`.
### Ignition freq
Governs the frequency that an ignition raycast will trigger that will spark fires. This frequency variable affects things as a __denominator__ in the form `1/n`, meaning that the bigger the number, the less frequent the occurrence. A value of 1 will, therefore, ensure a raycast is sent every tick. A very large value (say, in the hundreds or thousands) will happen very infrequently. 

An initial raycast is made from the center of a fireball, to find a location to do a "bounce" and one further raycast to find locations to start a fire.
### Most fires started at once
How many fires the fireballs can start in each tick, all together. Higher lights more of what's around before the fireball burns out. It can't start more than the ignition raycasts find a place for, so use a low ignition freq with a high value.
### Impulse power
The amount of impulse applied to a body by a fireball to surrounding objects. This is the power that sucks things up into the explosion and shoots them out. Some objects may even be held _inside_ of fireballs until they die and then dropped, flaming to the ground. 
#### Calculation
>     imp_n = 1 - bracket([distance to fireball center] / [impulse radius], 1, 0)
>     imp_mag = imp_n * [impulse power] * [number of fireball sparks] * IMPULSE_SCALE
For the value of `IMPULSE_SCALE`, see "other values" below.
Note: negative impulse pulls objects toward the center of the fireball, positive pushes objects away.
### Impulse radius
The maximum radius from the center of the fireball to impulse objects. 
### Impulse trials (nearest number of shapes to attempt impulse)
The maximum number of shapes that can be impulsed (within the radius above) by a fireball.
### Fireball flow options
Each fireball is treated as one blob of hot gas. Hot gas is lighter than air, so it rises. As it pushes up through still air, its middle moves faster than its edges, so it rolls up into a ring: up through the middle, out over the top, down the outside and back in underneath. That is what makes a mushroom shape. Sparks are carried along by this flow. All speeds are in meters per tick.
- __Fireball buoyancy__ is how fast the fireball rises. More heat makes it rise faster, and spreading out makes it rise slower.
- __Fireball roll__ is the strength of the ring, relative to the rise. 0 means no ring, just rising fire. Higher values give a more pronounced mushroom with a hollow middle.
- __Fireball expansion__ is how quickly the fireball widens as it rises and draws in air.
- __Ticks for the fireball to roll into a ring__ is how long the ring takes to develop. Until then the fireball is a rough ball.
- __Ticks for the fireball to cool__ is how long the heat lasts. As it runs out, the fireball slows down.

#### Flow calculation
Once for each fireball, where `[age]` is the average age of its sparks in ticks:
>     ring_radius = maximum(MIN_RING_RADIUS, [root mean square distance of sparks from the axis of travel])
>     heat = [number of sparks in fireball] * e ^ (-[age] / [ticks to cool])
>     thermal = heat ^ 0.5 / ring_radius * BUOYANCY_SCALE
>     rolled_n = 1 - e ^ (-[age] / [ticks to roll])
>     rise = [buoyancy] * thermal
>     roll = [roll option] * rise * rolled_n
>     growth = [expansion] * thermal / ring_radius
>     gather = RING_GATHER * roll / ring_radius

For one spark, where `height` is its distance from the fireball center along the direction of travel, and `out_v` is the vector to it from the axis of travel:
>     distance = [spark distance from fireball center]
>     swirl = roll * e ^ (-(distance / ring_radius) ^ 2)
>     flow_along = rise + swirl * (1 - (length(out_v) / ring_radius) ^ 2) + growth * height
>     flow_out_v = out_v * (swirl * height / ring_radius ^ 2 + growth)
>     velocity_v = velocity_v * (1 - [air drag]) + (flow_along and flow_out_v combined) * [air drag]
Hot gas is light, so the spin also draws sparks toward the core of the ring at the rate `gather` (fading out close to the axis).

When a spark splits, the new sparks start at a random angle around the axis of travel, at the same height and distance from it as their parent, unless something solid is in the way. This keeps families of sparks from traveling together and looking like the branches of a tree. The fire puffs also move along with the fireball (see `PUFF_CARRY`), so they show its shape rather than the paths of its sparks.

For the values of the variables in capitals, see "other values" below.
### Fire and surfaces
There are no options for this, but the values in capitals can be changed in `/script/Defs.lua`.
- Every tick, each spark looks for something in the way of where the hot air is taking it. If there is, it moves along the surface, and part of the speed it had toward the surface pushes it outward, away from the center of the fireball (`SURFACE_SPREAD`). So fire spreads out under a ceiling and wraps around a beam.
- A spark burns a surface when it lands on it, and only occasionally while moving along it (one in `SLIDE_BURN_FREQ` ticks).
- When most of a fireball is under a ceiling, it can't rise or roll. Instead it fills the space from the top down. How deep the layer gets depends on the number of sparks (`SPARK_VOLUME`, in cubic meters each) and how far it can spread. It churns (`TRAPPED_CHURN`), keeps its heat, and builds up pressure that pushes it out of openings (`TRAPPED_PRESSURE`).
- A spark that finds a way out starts rising again after `TRAPPED_TICKS`.

### Splitting and merging
- Every `LOOK_INTERVAL` ticks, each spark of a fireball that's near a surface checks if it can still see the heart of its fireball (the spark closest to its center). The ones that can't, twice in a row, become a fireball of their own, if there are at least `MIN_SPLIT_SPARKS` of them. If they can't see each other either, they split up again later.
- When most of a fireball is trapped under a ceiling, sparks with nothing above them for `OPEN_SKY` meters (plus the depth of the layer of fire) have escaped, and also become a new fireball. This is what lets fire that comes out of a window rise.
- Two fireballs merge when they touch and their hearts can see each other, twice in a row. One that's trapped doesn't merge with one that isn't.

### Spark fizzle frequency
Denominator that determines the frequency at which a spark may fizzle per tick. A value of 1 will cause the spark to immediately fizzle (possibly before even splitting). A large number will cause the spark to never fizzle. Sparks fizzle sooner the further they are from the hottest part of the fireball, which is the center at first and the core of the ring once it has rolled up. Sparks need to live long enough to be carried around the ring, so low values will hide the mushroom shape.
### Spark spawns max
When a spark splits, this is the upper limit of child sparks (spawns) that will be randomly generated.
### Spark spawns min
When a spark splits, this is the lower limit of child sparks (spawns) that will be randomly generated.
### spark split frequency options:
Three options govern the frequency that a spark may split at the beginning and end of its life. All three of these frequency variables affect things as a __denominator__ in the form `1/n`, meaning that the bigger the number, the less frequent the occurrence. A value of 1 will, therefore, ensure something happens every tick. A very large value (say, in the hundreds or thousands) will happen very infrequently. 
The split options are:
- Spark split frequency start
- Spark split frequency end
- Spark split frequency increment

Sparks each have an internal split frequency number that increases over time, meaning that the spark is __less__ likely to split every tick. Every tick the number will continue to increase by the increment specified until it reaches the end frequency number. By default this goes from something fairly frequent (say, 1/10) to something very infrequent (say, 1/300). The actual determination of whether the spark will split is a random number between 1 and the frequency number, and a split will occur if a 1 is randomly drawn. 
### Spark split direction variation
A random vector is generated with components between `n` and `-n`, where `n` is the value of the option. This is then added to the directional vector of the spark at split spawn. 
### Stickiness
How much fire holds together. Every spark takes over some of the motion and heat of the fire around it, and thin parts are pulled towards where there's more fire. Hot gas has a higher pressure, so it pushes away from hot and dense parts and in to the open (`EXPAND` in `/script/Defs.lua`), and rises faster than the rest. Fire cools faster where it touches the air (`AIR_COOLING`), so the outside turns to soot first. 0 turns it off. At 1 the fire moves like one thick mass and has less loose detail at the edges. (`STICK_` values in `/script/Defs.lua`.)
### Debris drag
An object that flies through the fire leaves low pressure behind it. That sucks in fire from the sides and drags it along, so debris that's thrown out of an explosion trails fire. Bigger and faster objects drag more, and it doesn't matter if any fire touched them. This is how strong that is. 0 turns it off, 1 pulls out small streaks, and 2 makes long streamers. `MAX_WAKES`, `WAKE_TIME` (how long the trail is) and the other `WAKE_` values can be changed in `/script/Defs.lua`.
### Spark death speed
Speed at which a spark is considered "dead" and turns into a smoke particle. The age of a particle can be thought of as its speed value between split speed at birth and death speed as it slows down.
### Spark split speed
The base speed a spark travels at split spawn.
### Spark split speed variation
A random number from 1 to `n` will be added to the sparks speed at split spawn.
### Air drag
How firmly the hot air carries a spark, from 0 to 1. Every tick a spark loses this fraction of its own speed and takes on the same fraction of the speed of the flow around it.
### How the fire looks
The fire is made of flat puffs, but should look like one burning mass. To get there:
- The surface is shaped like a cauliflower: big lobes, with smaller ones on top of them, and creases between them. Puffs are moved in and out to follow that shape. The smallest lobes stay the same size as the fireball grows, so it gets more and more of them.
- Lobes are hot and creases are dark. Puffs next to each other look alike, so they read as one billow.
- Puffs glow by themselves. The colors go from yellow through the spark color to the smoke color as the fire cools. Spark colors that aren't red or orange get lighter instead of yellow.
- Most puffs are short-lived. Old ones mixed with new ones would hide the shape.
- How hot the fire looks depends on how it moves. Gas that's churning keeps burning, and gas that's left behind cools down and turns to soot. Fresh fire shows at the top, and where it curls back in underneath. It starts out white hot, and the longer it burns the more it gets covered in a black shell of soot, with the fire showing through the cracks. The lobes roll down the sides as fast as the gas does. Smoke gets bigger, thinner and lighter as it gets older, until it's gone.

These options control it:
- __Fire softness__: size of the puffs compared to the space between the sparks. Low values show more detail but look grainy, high values look hazy. A puff can't be larger than 1 meter. For more detail without the grain, raise the sparks simulation limit as well.
- __Billows__: the difference between the hot lobes and the dark creases. 0 is even fire.
- __Lobes__: how far the lobes stick out. 0 is a smooth ball.
- __Glow of the fire itself__: how brightly puffs glow, apart from the light that falls on them. If the fire looks like one bright blob, lower this. It's brighter for the first moments (`FLASH` and `FLASH_TICKS`).

More can be changed in `/script/Defs.lua`: `BILLOWS` (number of big lobes), `SMALL_LOBE` (size of the smallest lobes in meters), `CREASES` (higher is darker and wider), `TO_SURFACE` (how much the puffs are gathered at the surface), `PUFF_SIZE`, `PUFFS_PER_TICK` (for all fire together, lower is faster), `PUFF_LIFE` (part of the spark puff life that normal puffs last), `CALM_SPEED` (meters per second, gas that moves slower than this cools down fast), `CRUST_HEAT` (higher is less soot on the sides), `SHELL_GROWTH` (how fast the fire gets covered in soot), `SHELL_HARDNESS` (how sharp the edge between fire and soot is, higher is harsher), `SHELL_EDGE` (higher is more soot), `REDDEN` (how fast fire goes from white hot to red), `SOOT_DENSITY` (how solid the black smoke is, up to 1), `SOOT_PUFFS` (how much black smoke every spark leaves when it burns out), `FIRE_DENSITY` (lower lets more soot show through the fire), `FIRE_SIZE` (smaller is finer fire), `SOOT_SIZE` (smaller shows more fire, in streaks), `SMOKE_SIZE` (the same for sparks that burned out), `FADE_IN`, `FADE_OUT` and `STEADY` (how slowly puffs of fire come and go, higher flickers less), `BURN_OUT` (lower turns fire to soot sooner), `HOT_GLOW` (extra glow of the hottest fire), `GLOW_CONTRAST` (higher makes the fire stand out more from the smoke), `LOOSE_ENDS` (how far fire that flies out ahead of the rest can stick out), `SOOT_LIFT` (how much soot still rises, compared to burning gas), `SOOT_FLOW` (how much the roll moves it), `SOOT_INFLOW` (how fast it's drawn in under the fireball), `SOOT_LIFE`, `SOOT_EMBER` (how much it glows when it just burned out), `SMOKE_REFLECT` and `SOOT_GRAY` (higher is lighter smoke), `PUFF_SPIN`, and `PUFF_REFLECT` (how much of the light around them puffs reflect, higher values bleach out the dark parts).
### Spark puff life
The lifetime of an individual spark "puff" particle __per tick__. Sparks are continuously simulated, but every tick a single particle "puff" and point light source is generated to marks its position. This lifetime is very short since it represents where a spark was at one point in time.
### Smoke life (Spark smoke life)
The lifetime of a single smoke particle. This lifetime is typically longer than the spark puff lifetime because a smoke particle is generated once and drifts along until it fades. 
### Spark size max and min
The size of the small, sharp puffs at the outside of the fire, in units of 0.1 meters. The size is random between these two numbers.
### Smoke tile size
The size of a smoke particle. 
### Spark light intensity
Light intensity of the point lights in the fire, that light up the surroundings. Above 500 sparks (`LIGHT_SPARKS`) each one gives less light, so that a more detailed fire isn't much brighter.
## Other values (found in `/script/Defs.lua`, must be edited in code)
### The following values are constants that put the adjustable option within a convenient range
- `SPARK_HURT_SCALE`
- `IMPULSE_SCALE`
- `BUOYANCY_SCALE`

### `RING_GATHER`
How strongly sparks are drawn in to the core of the ring. Higher values give a thinner, more hollow ring.

### `PUFF_CARRY`
How much of the speed of the fireball is given to fire puffs. At 0 they hang in the air where they were made. Values close to 1 can overshoot the top of the fireball as it slows down.

### `MIN_RING_RADIUS`
The smallest radius (meters) the ring of a fireball can have. Keeps small, dense fireballs from shooting upward.
