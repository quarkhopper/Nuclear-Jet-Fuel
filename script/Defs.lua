CURRENT_VERSION = "8.1"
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
KEY.PLANT_MODE = setup_keybind("Change how to plant", "plant_mode", "M")
KEY.DETONATE_MODE = setup_keybind("Change how to detonate", "detonate_mode", "B")
KEY.SCATTER = setup_keybind("Scatter bombs around the map", "scatter", "N")
KEY.CLEAR = setup_keybind("Clear all bombs and fire", "clear", "V")

keybind_options = {KEY.OPTIONS, KEY.PLANT, KEY.DETONATE, KEY.PLANT_MODE, KEY.DETONATE_MODE, KEY.SCATTER, KEY.CLEAR}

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
REG.TOOL_GRAVITY_MODE = REG.TOOL_NAME .. REG.DELIM .. "gravitymode"
REG.TOOL_SPACING = REG.TOOL_NAME .. REG.DELIM .. "spacing"
REG.TOOL_SCATTER = REG.TOOL_NAME .. REG.DELIM .. "scatter"
REG.TOOL_FUSE = REG.TOOL_NAME .. REG.DELIM .. "depth"
REG.TOOL_HUMIDITY = REG.TOOL_NAME .. REG.DELIM .. "damp"

PLANT_MODES = {
	{name = "Stick to surfaces"},
	{name = "Drop in front of you"},
	{name = "Turn objects into bombs"},
	{name = "Fire a rocket"}
}
PLANT_STICK, PLANT_DROP, PLANT_INFUSE, PLANT_ROCKET = 1, 2, 3, 4

DETONATE_MODES = {
	{name = "All, oldest first"},
	{name = "One, oldest first"},
	{name = "One, newest first"},
	{name = "All, newest first"}
}
DETONATE_ALL, DETONATE_OLDEST, DETONATE_NEWEST, DETONATE_ALL_NEWEST = 1, 2, 3, 4

-- Values from AIR that any explosion gets on top of its preset, and how much others change
GRAVITY_MODES = {
	{name = "Normal", values = {}, scales = {}},
	{name = "Zero G",
		-- BELOW: there can be about as much room down as up
		-- DRAG: it only goes where it's pushed, if not it bounces off the ground and flies up after all
		-- SWELL: nothing holds it back
		values = {LIFT = 0, GRAVITY = 0, BELOW = 33, DRAG = 6, SWELL = 1.1},
		scales = {SHINE = 0.7, COOLING = 0.7}}
}
GRAVITY_NORMAL, GRAVITY_ZERO = 1, 2

TOOL = {} -- the options of the preset in use, set in loadPreset
