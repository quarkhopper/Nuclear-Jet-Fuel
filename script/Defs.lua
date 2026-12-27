CURRENT_VERSION = "7.3"
TOOL_NAME = "Nuclear Jet Fuel"

-- delimiters
DELIM = {}
DELIM.VEC = ":"
DELIM.OPTION_SET = "|"
DELIM.OPTION = ";"

-- registry related delimiters and strings
REG = {}
REG.DELIM = "."
REG.TOOL_KEY = "nuclearjetfuel"
-- Where everything is saved. Still has the name of the mod this started as, since changing it
-- would lose all saved presets.
REG.TOOL_NAME = "savegame.mod.tool.jetfuel.quarkhopper"
-- presets saved by the user
REG.PREFIX_TOOL_PRESETS = REG.TOOL_NAME .. REG.DELIM .. "preset"
-- changes made to the options of each preset since it was saved
REG.PREFIX_TOOL_EDITS = REG.TOOL_NAME .. REG.DELIM .. "edits"
-- the preset in use
REG.TOOL_ACTIVE_PRESET = REG.TOOL_NAME .. REG.DELIM .. "active"
REG.TOOL_KEYBIND = "keybind"
REG.PREFIX_TOOL_KEYBIND = REG.TOOL_NAME .. REG.DELIM .. REG.TOOL_KEYBIND

-- Keybinds
function setup_keybind(name, reg, default_key)
    local keybind = {["name"] = name, ["reg"] = reg, ["default_key"] = default_key}
    keybind.key = GetString(REG.PREFIX_TOOL_KEYBIND..REG.DELIM..keybind.reg)
    if keybind.key == "" then
        keybind.key = default_key
        SetString(REG.PREFIX_TOOL_KEYBIND..REG.DELIM..keybind.reg, keybind.key)
    end
    return keybind
end

KEY = {}
KEY.PLANT = setup_keybind("Plant a bomb", "plant", "LMB")
KEY.DETONATE = setup_keybind("Detonate", "detonate", "X")
KEY.OPTIONS = setup_keybind("Open the menu", "options", "O")
KEY.NEXT_PRESET = setup_keybind("Next preset", "next_preset", "C")
KEY.PLANT_MODE = setup_keybind("Change how to plant", "plant_mode", "M")
KEY.DETONATE_MODE = setup_keybind("Change how to detonate", "detonate_mode", "B")
KEY.SMOOTH = setup_keybind("Switch between smooth and particle smoke", "smooth", "N")
KEY.TEST = setup_keybind("Test series: choose place, start, stop", "test", "K")
KEY.GRID = setup_keybind("Test grid of flames: show and hide", "grid", "J")
KEY.CLEAR = setup_keybind("Clear all bombs and fire", "clear", "V")

keybind_options = {KEY.PLANT, KEY.DETONATE, KEY.OPTIONS, KEY.NEXT_PRESET, KEY.PLANT_MODE, KEY.DETONATE_MODE, KEY.SMOOTH, KEY.TEST, KEY.GRID, KEY.CLEAR}

function reset_keybinds()
	for i = 1, #keybind_options do
		local keybind = keybind_options[i]
		keybind.key = keybind.default_key
		SetString(REG.PREFIX_TOOL_KEYBIND..REG.DELIM..keybind.reg, keybind.key)
	end
end

-- Modes. The number of the mode in use is saved.
REG.TOOL_PLANT_MODE = REG.TOOL_NAME .. REG.DELIM .. "plantmode"
REG.TOOL_DETONATE_MODE = REG.TOOL_NAME .. REG.DELIM .. "detonatemode"
REG.TEST_PLACE = REG.TOOL_NAME .. REG.DELIM .. "testplace"
REG.TEST_NEXT = REG.TOOL_NAME .. REG.DELIM .. "testnext3"
REG.TOOL_SMOOTH_PUFFS = REG.TOOL_NAME .. REG.DELIM .. "smoothpuffs"

PLANT_MODES = {
	{name = "Stick to surfaces"},
	{name = "Drop in front of you"},
	{name = "Turn objects into bombs"}
}
PLANT_STICK, PLANT_DROP, PLANT_INFUSE = 1, 2, 3

DETONATE_MODES = {
	{name = "All, oldest first"},
	{name = "One, oldest first"},
	{name = "One, newest first"},
	{name = "All, newest first"}
}
DETONATE_ALL, DETONATE_OLDEST, DETONATE_NEWEST, DETONATE_ALL_NEWEST = 1, 2, 3, 4

-- set on init
TOOL = {}
VALUES = {}

VALUES.SPARK_HURT_SCALE = 0.005
VALUES.IMPULSE_SCALE = 0.005
VALUES.BUOYANCY_SCALE = 0.01
VALUES.MIN_RING_RADIUS = 1
VALUES.RING_GATHER = 0.3
VALUES.PUFF_CARRY = 0.85
VALUES.SOOT_LIFT = 0.25 -- how much soot still rises, compared to burning gas
VALUES.SOOT_FLOW = 0.25 -- and how much the roll of the fireball moves it
VALUES.SOOT_DRAG = 0.7 -- how soon it slows down
VALUES.SOOT_INFLOW = 0.4 -- how fast it's drawn in under the fireball
VALUES.SOOT_LIFE = 3 -- times the smoke particle life option
VALUES.SOOT_EMBER = 0.35 -- how much it glows when it just burned out
VALUES.FRAGMENT = 0.15 -- fireballs smaller than this part of the largest one are just fragments
VALUES.FRAGMENT_COOLING = 0.05 -- extra heat they lose per tick
VALUES.TICKS_PER_SECOND = 60
VALUES.SURFACE_GAP = 0.15
VALUES.SURFACE_SPREAD = 0.7
VALUES.SLIDE_BURN_FREQ = 20
VALUES.SPARK_VOLUME = 0.6
VALUES.TRAPPED_TICKS = 40
VALUES.TRAPPED_CHURN = 0.12
VALUES.TRAPPED_PRESSURE = 3
VALUES.LOOK_INTERVAL = 10
VALUES.MIN_SPLIT_SPARKS = 6
VALUES.OPEN_SKY = 3
VALUES.MIN_DETONATION_GAP = 20 -- ticks, when bombs wait for each other
VALUES.MAX_PUFF_RADIUS = 1 -- the most that Teardown allows for smoke
-- smooth smoke (see Puffs.lua)
VALUES.SPRITES = 8 -- pictures of fire and of smoke in the img folder
VALUES.SPRITE_SHARE = 0.2 -- how many puffs there are, compared to particles. Lower is faster.
VALUES.SPRITE_SIZE = 3 -- how much larger puffs of smoke are
VALUES.SPRITE_FIRE_SIZE = 2.6 -- and puffs of fire
VALUES.SPRITE_SMALLEST = 1 -- meters
VALUES.SPRITE_FIRE_DENSITY = 0.45 -- how solid fire is
VALUES.SPRITE_SMOKE_DENSITY = 0.95 -- and smoke
VALUES.SPRITE_GLOW = 5 -- how bright fire is
-- A flame that's large on the screen and mostly alone is recognized as a picture. So there are dimmer 
-- ones around it, that make it blend in to what's behind it. They keep their place, or it would shimmer.
VALUES.AROUND = 4 -- how many
VALUES.AROUND_SIZE = 0.55 -- compared to the flame in the middle
VALUES.AROUND_SOLID = 0.85
VALUES.AROUND_REDDER = 0.7 -- how soon a dimmer one gets the color of cool fire
VALUES.AROUND_TILT = 0.35 -- how much they're turned, at most
VALUES.AROUND_DIM = 0.6 -- how much dimmer they are
VALUES.AROUND_BILLOWS = 0.6 -- how solid every other one is, when it has the shape of smoke. 0 is the shape of fire.
VALUES.AROUND_FROM = 0.33 -- how far from the middle they are, compared to the size of the flame
VALUES.AROUND_COMPANY = 8 -- only when there are about this many flames around it, or fewer
VALUES.MAX_AROUND = 5000 -- about how many of these there can be. If there are more, only the loneliest get them.
VALUES.LARGE_FROM = 0.03 -- how large it has to be for that, compared to how far away it is
VALUES.LARGE_ALL = 0.08 -- and to get all of it
VALUES.LONE_COOLING = 1 -- how much a flame is dimmed that's brighter than what's around it. 1 makes it the same.
VALUES.LONE_BRIGHTER = 2 -- how many times brighter it can be before that starts
VALUES.LONE_REACH = 3 -- meters around it that count
VALUES.DIM_COLOR = 0.6 -- how soon a flame gets the color of cool fire when it's dimmed
VALUES.SPRITE_AMBIENT = 0.16 -- how light smoke is, since it gets no light from around it. Lower is blacker.
VALUES.SMOKE_AGING = 1.4 -- smoke is black when it's new, and gets this much lighter while it thins out
VALUES.SMOKE_DEPTH = 0.7 -- how much darker smoke is deep inside of the cloud than on the outside
VALUES.SMOKE_FIRELIGHT = 0.1 -- how much the fire lights up the smoke around it
VALUES.SPRITE_GRIP = 0.12 -- how well the gas takes them along
VALUES.SPRITE_LAYERS = 300
VALUES.SPRITE_LOOK_INTERVAL = 8 -- ticks
VALUES.MAX_SPRITES = 7000 -- when it gets close to this there's less smoke, and then less fire
VALUES.SMOKE_RISE = 0.8 -- how fast smoke rises, compared to the fireball
VALUES.BURNED_SMOKE = 0.8 -- the part of the puffs of fire that leave smoke behind
VALUES.BURNED_LIFE = 2.8 -- seconds that lasts
VALUES.SWIRL = 0.5 -- meters per second, turbulence
VALUES.STRETCH = 0.8 -- how much puffs are stretched in to streaks
VALUES.STRETCH_ROUND = 1.5 -- how much less that is for gas that's drawn out. It breaks up in to round flames.
VALUES.STRETCH_LEAST = 0.4 -- the part of it that's always left
VALUES.STRETCH_SPEED = 4 -- meters per second, when they're stretched the most
VALUES.PUFF_SPIN = 0.8
VALUES.BILLOWS = 2.6
VALUES.TO_SURFACE = 0.6
VALUES.CREASES = 1.3
VALUES.CALM_SPEED = 2.5 -- meters per second
VALUES.LOOSE_ENDS = 0.3
VALUES.HOT_GLOW = 1.4
VALUES.GLOW_CONTRAST = 2.4 -- higher makes the fire stand out more from the smoke
VALUES.CRUST_HEAT = 0.74
VALUES.SHELL_GROWTH = 0.14 -- how fast it gets covered in soot
VALUES.SHELL_EDGE = 0.43 -- fire that's cooler than this turns to soot sooner
VALUES.REDDEN = 0.6 -- how fast it goes from white hot to red
VALUES.SHELL_HARDNESS = 1.8 -- how sharp the edge between fire and soot is
VALUES.PUFF_LIFE = 0.4 -- times the puff life option
VALUES.STEADY = 2.6 -- how much longer they last when the flash is over. Higher is smoother.
VALUES.SOOT_STEADY = 0.6 -- and how much longer when they're soot
VALUES.FADE_IN = 0.24 -- part of its life that a puff fades in. Higher flickers less.
VALUES.FADE_OUT = 0.5 -- when it starts to fade out
VALUES.SMALL_LOBE = 1.4
VALUES.PUFF_SIZE = 0.45
VALUES.PUFF_SPREAD = 0.9 -- meters
VALUES.PUFFS_PER_TICK = 220 -- they last, so there are around 60 times as many at once
VALUES.MAX_PUFFS_PER_SPARK = 4
VALUES.FLASH_PUFFS = 3 -- how many more there are at the start
VALUES.PUFF_REFLECT = 0.15
VALUES.SMOKE_REFLECT = 0.45
VALUES.SOOT_GRAY = 0.02
VALUES.SOOT_DENSITY = 0.75
VALUES.SOOT_PUFFS = 2 -- for every spark that burns out
VALUES.FIRE_DENSITY = 0.7 -- how solid burning puffs are
VALUES.FIRE_SIZE = 1.4 -- of burning puffs
VALUES.SOOT_SIZE = 0.7 -- of puffs that turned to soot. Smaller shows more fire, in streaks.
VALUES.SMOKE_SIZE = 0.6 -- times the smoke size option, for sparks that burned out
VALUES.BURN_OUT = 0.45 -- how hot a puff still is when it's gone
VALUES.FLASH = 0.5
VALUES.FLASH_TICKS = 10
VALUES.LIGHT_SPARKS = 500
VALUES.PUSH_SPEED = 3 -- how many times faster everything goes under full pressure
VALUES.PUSH_FADE = 0.96 -- how much of that is left after each tick without. Lower stops more suddenly.
VALUES.REST_SPEED = 2.25 -- how many times faster everything goes when the pressure is gone, to the end
VALUES.BLAST_TICKS = 28 -- how long the pressure wave shapes the fire
VALUES.BLAST_SIZE = 0.95
-- The wave hits objects, up to a few times as far away as fire gets. How hard is per square meter 
-- that it hits, right next to the explosion.
VALUES.BLAST_SHOVE = 2500
VALUES.BLAST_SHOVE_REACH = 3 -- times the size of the wave
VALUES.BLAST_SHOVE_SPEED = 25 -- meters per second, never faster than this
-- After the pressure wave comes low pressure, and the air rushes back in. That's one short pulse, 
-- like a wave in reverse.
VALUES.REBOUND_TICKS = 24 -- how long it takes
VALUES.REBOUND_SIZE = 2 -- how large it is, compared to the wave. It gets weaker towards the center.
VALUES.REBOUND_SPEED = 1.6 -- how fast the air is at the edge, times the size of the wave in a second
VALUES.REBOUND_GRIP = 0.15 -- how much of that speed the gas takes over in each tick
VALUES.REBOUND_LIFT = 1 -- it comes in low, so this much of it goes up
VALUES.FULL_SIZE = 4 -- meters. Explosions smaller than this expand less and have smaller puffs.
VALUES.BLAST_STRETCH = 2.4 -- how much further it can go through an opening
VALUES.BLAST_LIFT = 0.8 -- how much the ground pushes it up
VALUES.MIX_LENGTH = 6 -- meters that fast gas goes through the air before that slowed it down and mixed it
VALUES.ROLL_POWER = 1.7 -- how strongly all fireballs roll up, on top of the roll option
VALUES.ROLL_ROOM = 1.3 -- how much less it rolls where there's no room for it
VALUES.ROLL_RISE = 0.05 -- how far it has to rise to roll up, compared to its size
VALUES.ROLL_MASS = 1.5 -- all of it rolls when it has this part (1 / this) of all fire
VALUES.LARGEST_FLAME = 0.35 -- how large a flame can get, compared to how far away it is. Too low looks like popcorn.
VALUES.LARGEST_SMOKE = 0.4 -- and smoke
VALUES.TYPICAL_FLAME = 1.7 -- meters, how large they are when they're far away
VALUES.UNSEEN = 0.08 -- the part of the flames that fire gets when it can't be seen
VALUES.MOST_VIEW = 9 -- the most flames that fire up close gets, compared to far away
VALUES.MORE_PUFFS = 2 -- how many there are in total, compared to PUFFS_PER_TICK
VALUES.MOST_SHARE = 3 -- how many more the rest gets when a lot of the fire can't be seen
VALUES.THIN = .008 -- the part of all fire that has to be nearby, or cold air gets all through it
VALUES.LOOK_AHEAD = 8 -- ticks that sparks look ahead for surfaces. Higher is faster.
VALUES.ASTRAY = 0.015 -- meters that they can be next to where they looked, less than the size of a spark
VALUES.STEADY_FLOW = 0.12 -- meters per second. When the gas around a puff changes less, that's steady.
VALUES.STEADY_TICKS = 6 -- the longest that a puff keeps going the same way then. Higher is faster.
VALUES.BUDGET_SPEED = 1 -- meters per tick, the fastest that leftover energy pushes fire
VALUES.BUDGET_PUSH = 0.25 -- how soon it gets that fast
VALUES.BUDGET_TURN = 2 -- how much it turns to where there's less fire
VALUES.BUDGET_CROWD = 0.015 -- the part of all fire that has to be nearby to be pushed
VALUES.BUDGET_BITE = 1 -- how much larger the holes are that it makes under full pressure
VALUES.BUDGET_SHOVE = 40 -- how hard it pushes objects
VALUES.BUDGET_BOUNCE = 0.5 -- how hard surfaces push it off
VALUES.BUDGET_FREE = 20 -- ticks after touching something that a spark flies free
VALUES.BUDGET_REACH = 12 -- meters of free flight that it lasts
VALUES.THIN_LOSS = 0.02 -- how much heat it loses then in each tick, also when it stands still
VALUES.THIN_COOLING = 1 -- how much heat it loses then, for every meter it moves
-- The less fire there is around it, the more the air slows it down. At twice the speed that's four 
-- times as much, so it only matters for what gets shot out of an opening.
VALUES.AIR_DRAG = 12
VALUES.STICK_SIZE = 1.5 -- meters, fire sticks to other fire up to about this far away
VALUES.STICK_ALONG = 0.4
VALUES.STICK_PULL = 0.04
VALUES.STICK_DENSE = 0.05 -- part of the fireball that has to be nearby to be dense
VALUES.STICK_HEAT = 0.06
VALUES.EXPAND = 0.045 -- how hard hot gas pushes in to the space around it
VALUES.AIR_COOLING = 2 -- how much faster it cools where it touches the air
VALUES.EXPOSED = 0.35 -- that's compared to fire with this much open space around it
VALUES.STICK_LIFT = 0.8 -- how much faster hot pockets rise
VALUES.MAX_WAKES = 10 -- moving objects that drag each fireball
VALUES.WAKE_LOOK_INTERVAL = 4 -- ticks
VALUES.WAKE_REACH = 4 -- meters around the fireball
VALUES.WAKE_MIN_SPEED = 3 -- meters per second
VALUES.WAKE_MAX_SPEED = 14
VALUES.WAKE_LET_GO = 3 -- times the size of the fireball
VALUES.WAKE_MIN_RADIUS = 0.35 -- meters
VALUES.WAKE_MAX_RADIUS = 2.5
VALUES.WAKE_TIME = 0.4 -- seconds of flight that the wake is long
VALUES.NORMAL_MAX_FIRES = 200 -- what Teardown allows by itself
VALUES.MAX_FIRES = 1000
VALUES.FIRE_SPACING = 0.6 -- meters
VALUES.OLD_FIRE = 10 -- seconds after which a fire makes room for new ones, when there are too many
VALUES.OLD_FIRE_REACH = 1.5 -- meters around it that go out with it
VALUES.OLD_FIRE_TRIES = 6 -- places to look for old fires in each tick

-- UI
UI = {}
UI.LEGEND_TEXT_SIZE = 20
