#include "Types.lua"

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
-- are ignored, because the same values wouldn't mean the same thing.
function apply_saved_options(options, ser)
	if ser == nil or ser == "" then return options end
	local saved = option_set_from_string(ser)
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
