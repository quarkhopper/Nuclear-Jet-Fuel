#include "Utils.lua"
#include "Defs.lua"
#include "HSVRGB.lua"

-------------------------------------------------
-- WHAT THERE IS
-------------------------------------------------

option_type = {numeric = 1, color = 2, vec = 3} -- vec is only in old saves

-- All options of an explosion, in the order of the menu. The first ones are what explodes, the air does the rest
-- (see bombValues in Bombs.lua). Where 1 is the normal value, 2 is twice as much.
-- range: lowest value, highest value and step of the slider. Values outside of it can still be typed.
OPTIONS = {
	{key = "fuel", name = "Fuel: how much there is", value = 1000, range = {100, 5000, 50}},
	{key = "force", name = "Force: how much gas comes out at once", value = 1, range = {0, 3, 0.05}},
	{key = "burnSpeed", name = "How fast it burns", value = 1, range = {0.1, 4, 0.05}},
	{key = "airNeeded", name = "Air it needs to burn", value = 1, range = {0.2, 4, 0.05}},
	{key = "heat", name = "Heat: also how hard it rises", value = 1, range = {0.4, 2, 0.05}},
	{key = "cooling", name = "How fast it cools", value = 1, range = {0.2, 6, 0.05}},
	{key = "soot", name = "Soot: how black and thick smoke is", value = 1, range = {0, 2, 0.05}},
	{key = "smokeLife", name = "How long smoke lasts (seconds)", value = 2.6, range = {0.2, 10, 0.1}},
	{key = "fireColor", name = "Fire color", value = {7.7, 0.99, 0.65}},
	{key = "smokeColor", name = "Smoke color", value = {0, 0, 0.1}},
	{key = "brightness", name = "How bright the fire is", value = 1, range = {0, 3, 0.05}},
	{key = "light", name = "Light on everything around it", value = 3, range = {0, 20, 0.5}},
	{key = "damage", name = "How much it breaks", value = 1, range = {0, 3, 0.05}},
	{key = "wind", name = "How hard it throws things and you", value = 1, range = {0, 3, 0.05}},
	{key = "fires", name = "How many fires it starts", value = 1, range = {0, 6, 0.1}},
	{key = "hurt", name = "How much flames hurt you", value = 1, range = {0, 3, 0.05}},
	{key = "hurtRange", name = "From how far away (meters)", value = 5, range = {0.5, 20, 0.5}},
	{key = "detail", name = "Detail: lower is faster", value = 1, range = {0.2, 1.5, 0.05}},
	{key = "wait", name = "Next bomb waits until this much fire is left (%, -1 = no waiting)", value = -1, range = {-1, 100, 1}}
}
OPTION_RANGES = {}
for i=1, #OPTIONS do OPTION_RANGES[OPTIONS[i].key] = OPTIONS[i].range end
COLOR_RANGES = {{0, 359, 1}, {0, 1, 0.01}, {0, 1, 0.01}}

function createDefaultOptions()
	local set = create_option_set()
	for i=1, #OPTIONS do
		local from = OPTIONS[i]
		local isColor = type(from.value) == "table"
		local value = isColor and Vec(from.value[1], from.value[2], from.value[3]) or from.value
		local option = create_mode_option(isColor and option_type.color or option_type.numeric, value, from.key, from.name)
		set[from.key] = option
		set.options[i] = option
	end
	return set
end

-------------------------------------------------
-- SETS OF OPTIONS, AND SAVING THEM
-------------------------------------------------
-- A set has a list of its options, and each of them by its key: set.options[1] and set.fuel are the same thing.

function create_option_set()
	local inst = {}
	inst.name = "Unnamed"
	inst.display_name = "Unnamed option set"
	inst.version = CURRENT_VERSION
	inst.options = {}

	return inst
end

function option_set_to_string(inst)
	local ser_parts = {inst.version}
	for i = 1, #inst.options do
		ser_parts[#ser_parts + 1] = mode_option_to_string(inst.options[i])
	end
	return join_strings(ser_parts, DELIM.OPTION_SET)
end

function option_set_from_string(ser)
	local options = create_option_set()
	options.options = {}
	local option_sers = split_string(ser, DELIM.OPTION_SET)
	options.version = option_sers[1]
	local parse_start_index = 2
	for i = parse_start_index, #option_sers do
		local option_ser = option_sers[i]
		local option = mode_option_from_string(option_ser)
		options[option.key] = option
		table.insert(options.options, option)
	end
	return options
end

-- Apply saved values on top of a set of options. Options that are missing from the save
-- keep the value they have. Saves from a different major version (the number before the dot)
-- are ignored, because the same values wouldn't mean the same thing. Only the size and the colors of version 7
-- are still used.
function apply_saved_options(options, ser)
	if ser == nil or ser == "" then return options end
	local saved = option_set_from_string(ser)
	if major_version(saved.version) == "7" then
		if saved.bombSparks ~= nil then options.fuel.value = saved.bombSparks.value * 10 end
		if saved.sparkColor ~= nil then options.fireColor.value = saved.sparkColor.value end
		if saved.smokeColor ~= nil then options.smokeColor.value = saved.smokeColor.value end
		return options
	end
	if major_version(saved.version) ~= major_version(options.version) then return options end
	for i = 1, #saved.options do
		local saved_option = saved.options[i]
		local option = options[saved_option.key]
		if option ~= nil and option.type == saved_option.type and saved_option.value ~= nil then
			option.value = saved_option.value
		end
	end
	return options
end

-- like option_set_to_string, with only the options that differ from a reference set.
-- An empty string if there are none.
function changed_options_to_string(inst, reference)
	local changed = create_option_set()
	for i = 1, #inst.options do
		local option = inst.options[i]
		if not option_values_equal(option, reference[option.key]) then
			table.insert(changed.options, option)
		end
	end
	if #changed.options == 0 then return "" end
	return option_set_to_string(changed)
end

function option_values_equal(a, b)
	if a.type == option_type.numeric then return a.value == b.value end
	for i = 1, 3 do
		if tonumber(a.value[i]) ~= tonumber(b.value[i]) then return false end
	end
	return true
end

-- if there's anything in a save that can be used
function is_usable(version)
	return major_version(version) == major_version(CURRENT_VERSION) or major_version(version) == "7"
end

function major_version(version)
	return string.match(tostring(version), "^%d+")
end

-- forgets all changes to presets. Presets saved by the user are kept.
function reset_preset_edits()
	ClearKey(REG.PREFIX_TOOL_EDITS)
	ClearKey(REG.TOOL_ACTIVE_PRESET)
end

function create_mode_option(o_type, value, key, friendly_name)
	local inst = {}
	inst.type = o_type or option_type.numeric
	inst.value = value
	inst.key = key or "unnamed_option"
	inst.friendly_name = friendly_name or "Unnamed option"
	return inst
end

function mode_option_to_string(inst)
	local parts = {}
	parts[1] = tostring(inst.type)
	if inst.type == option_type.color or inst.type == option_type.vec then
		parts[2] = vec_to_string(inst.value)
	else
		parts[2] = inst.value
	end
	parts[3] = inst.key
	parts[4] = inst.friendly_name

	return join_strings(parts, DELIM.OPTION)
end

function mode_option_from_string(ser)
	local option = create_mode_option()
	local parts = split_string(ser, DELIM.OPTION)
	option.type = tonumber(parts[1])
	if option.type == option_type.color or option.type == option_type.vec then
		option.value = string_to_vec(parts[2])
	else
		option.value = tonumber(parts[2])
	end
	option.key = parts[3]
	option.friendly_name = parts[4]
	return option
end
