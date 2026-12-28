#include "Utils.lua"
#include "Defs.lua"
#include "OptionSet.lua"

-- Presets that come with the mod.
-- id: used to save changes, so don't change these
-- values: the options that differ from the normal ones (see OPTIONS in OptionSet.lua)
SUGGESTED_PRESETS = {
	{
		id = "default", name = "Default", description = "A good, solid explosion",
		values = {force = 1.5, cooling = 0.7}
	},
	{
		id = "gasoline", name = "Gasoline", description = "Hardly a bang, but a lot of dirty fire that needs air",
		values = {
			fuel = 1500, force = 0.5, airNeeded = 1.8, cooling = 0.8,
			soot = 1.4, smokeLife = 5, fireColor = {8.5, 0.99, 0.6}, smokeColor = {0, 0, 0.05}, fires = 2
		}
	},
	{
		id = "slowburn", name = "Slow burn", description = "Lazy fire that hangs around",
		values = {force = 0.5, burnSpeed = 0.25, cooling = 0.2, smokeLife = 4}
	},
	{
		id = "flashbang", name = "Flash bang", description = "Bright, violent and over in a blink",
		values = {
			fuel = 700, force = 3, burnSpeed = 4, cooling = 5,
			soot = 0.3, smokeLife = 0.8, fireColor = {45, 0.35, 1}, brightness = 1.5, light = 8, fires = 0.3
		}
	},
	{
		id = "smallcharge", name = "Small charge", description = "Enough for a door",
		values = {fuel = 300, hurtRange = 3}
	},
	{
		id = "incendiary", name = "Incendiary", description = "White hot. Breaks nothing, but lights everything around it",
		values = {
			fuel = 500, force = 0.3, burnSpeed = 0.5, heat = 1.5, soot = 0.5,
			fireColor = {18, 0.95, 0.9}, brightness = 1.4, light = 6,
			damage = 0, wind = 0, fires = 5, hurtRange = 7
		}
	},
	{
		id = "plasma", name = "Alien plasma", description = "Violet, and stays hot for long",
		values = {fuel = 1500, heat = 1.2, cooling = 0.5, fireColor = {280, 0.9, 0.8}, smokeColor = {280, 0.6, 0.12}}
	},
	{
		id = "lightshow", name = "Light show", description = "Blue fire that does no damage at all",
		values = {fireColor = {210, 0.9, 0.8}, light = 6, damage = 0, wind = 0, fires = 0, hurt = 0}
	}
}

MAX_USER_PRESETS = 10
MAX_PRESET_NAME = 24

-- The preset in use. TOOL holds its options, including changes. Changes are remembered for
-- each preset separately.
activePreset = SUGGESTED_PRESETS[1]

userPresets = {} -- cached from the registry
presetMessage = ""
presetFlash = 0 -- seconds left to show the name of the preset big

function presetKey(id, part)
	return REG.PREFIX_TOOL_PRESETS..REG.DELIM..id..REG.DELIM..part
end

function editsKey(preset)
	return REG.PREFIX_TOOL_EDITS..REG.DELIM..preset.id
end

function findPreset(presets, id)
	for i = 1, #presets do
		if presets[i].id == id then return presets[i] end
	end
	return nil
end

-- User presets are in numbered slots, some of which may be empty. Each is based on one of the suggested presets.
function refreshUserPresets()
	userPresets = {}
	for slot = 1, MAX_USER_PRESETS do
		local name = GetString(presetKey(slot, "name"))
		if name ~= "" then
			local base = findPreset(SUGGESTED_PRESETS, GetString(presetKey(slot, "base"))) or SUGGESTED_PRESETS[1]
			local version = split_string(GetString(presetKey(slot, "options")), DELIM.OPTION_SET)[1]
			table.insert(userPresets, {
				id = "user"..slot,
				slot = slot,
				name = name,
				description = "Your preset, based on "..base.name,
				base = base,
				usable = is_usable(version)
			})
		end
	end
end

-- the options of a preset as it was saved, without later changes
function presetOptions(preset)
	local values = preset.values
	if preset.slot ~= nil then values = preset.base.values end
	local options = createDefaultOptions()
	for key, value in pairs(values) do
		local option = options[key]
		if option.type == option_type.numeric then
			option.value = value
		else
			-- a copy, so changing the option doesn't change the preset
			option.value = Vec(value[1], value[2], value[3])
		end
	end
	if preset.slot ~= nil then
		apply_saved_options(options, GetString(presetKey(preset.slot, "options")))
	end
	return options
end

-- switch to a preset, including any changes that were made to it before
function loadPreset(preset)
	if preset.slot ~= nil and not preset.usable then
		presetMessage = preset.name.." is from an older version and can't be used"
		return
	end
	activePreset = preset
	TOOL = apply_saved_options(presetOptions(preset), GetString(editsKey(preset)))
	SetString(REG.TOOL_ACTIVE_PRESET, preset.id)
	presetMessage = "Loaded "..preset.name
end

-- the next preset in the list, starting over at the end
function loadNextPreset()
	local all = {}
	local current = 0
	for i = 1, #SUGGESTED_PRESETS do table.insert(all, SUGGESTED_PRESETS[i]) end
	for i = 1, #userPresets do
		if userPresets[i].usable then table.insert(all, userPresets[i]) end
	end
	for i = 1, #all do
		if all[i].id == activePreset.id then current = i end
	end
	loadPreset(all[current % #all + 1])
	presetFlash = 2
end

function loadPresetById(id)
	local preset = findPreset(SUGGESTED_PRESETS, id) or findPreset(userPresets, id)
	if preset == nil or (preset.slot ~= nil and not preset.usable) then preset = SUGGESTED_PRESETS[1] end
	loadPreset(preset)
end

function loadStartingPreset()
	refreshUserPresets()
	loadPresetById(GetString(REG.TOOL_ACTIVE_PRESET))
end

-- called after every change to an option
function savePresetEdits()
	local edits = changed_options_to_string(TOOL, presetOptions(activePreset))
	if edits == "" then
		ClearKey(editsKey(activePreset))
	else
		SetString(editsKey(activePreset), edits)
	end
end

function isPresetEdited(preset)
	return GetString(editsKey(preset)) ~= ""
end

-- back to how the preset was saved
function resetActivePreset()
	ClearKey(editsKey(activePreset))
	loadPreset(activePreset)
end

-- remember the changes to all presets, so they can be put back by restorePresets
function rememberPresets()
	refreshUserPresets()
	rememberedPreset = activePreset.id
	rememberedEdits = {}
	for i = 1, #SUGGESTED_PRESETS do
		rememberedEdits[SUGGESTED_PRESETS[i].id] = GetString(editsKey(SUGGESTED_PRESETS[i]))
	end
	for i = 1, #userPresets do
		rememberedEdits[userPresets[i].id] = GetString(editsKey(userPresets[i]))
	end
end

function restorePresets()
	for i = 1, #SUGGESTED_PRESETS do restoreEdits(SUGGESTED_PRESETS[i]) end
	for i = 1, #userPresets do restoreEdits(userPresets[i]) end
	loadPresetById(rememberedPreset)
end

function restoreEdits(preset)
	local edits = rememberedEdits[preset.id]
	if edits == nil then return end -- saved after the menu was opened
	if edits == "" then
		ClearKey(editsKey(preset))
	else
		SetString(editsKey(preset), edits)
	end
end

-- saves the current options under a name, replacing a preset that already has it
function saveUserPreset(name)
	name = string.match(name, "^%s*(.-)%s*$")
	if name == "" then
		presetMessage = "Type a name first"
		return false
	end
	local slot = storeUserPreset(name, activePreset.base or activePreset, TOOL)
	if slot == nil then
		presetMessage = "All "..MAX_USER_PRESETS.." slots are full, delete one first"
		return false
	end
	loadPresetById("user"..slot)
	presetMessage = "Saved "..name
	return true
end

-- returns the slot, or nil if there's no room
function storeUserPreset(name, base, options)
	local slot = nil
	for i = 1, MAX_USER_PRESETS do
		local existing = GetString(presetKey(i, "name"))
		if string.lower(existing) == string.lower(name) then
			slot = i
			break
		elseif existing == "" and slot == nil then
			slot = i
		end
	end
	if slot == nil then return nil end
	SetString(presetKey(slot, "name"), name)
	SetString(presetKey(slot, "base"), base.id)
	SetString(presetKey(slot, "options"), option_set_to_string(options))
	ClearKey(REG.PREFIX_TOOL_EDITS..REG.DELIM.."user"..slot)
	if rememberedEdits ~= nil then rememberedEdits["user"..slot] = nil end
	refreshUserPresets()
	return slot
end

function deleteUserPreset(preset)
	ClearKey(REG.PREFIX_TOOL_PRESETS..REG.DELIM..preset.slot)
	ClearKey(editsKey(preset))
	refreshUserPresets()
	if activePreset.id == preset.id then loadPreset(preset.base) end
	presetMessage = "Deleted "..preset.name
end
