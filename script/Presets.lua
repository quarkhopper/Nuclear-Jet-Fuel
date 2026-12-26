#include "Utils.lua"
#include "Defs.lua"
#include "GameOptions.lua"
#include "Init.lua"

-- Presets that come with the mod.
-- id: used to save changes, so don't change these
-- values: the options that differ from the defaults (see createDefaultOptions in Init.lua)
-- options: the options in the menu for this preset, in order. The rest can still be reached
-- with the "All options" button.
SUGGESTED_PRESETS = {
	{
		id = "default",
		name = "Default",
		description = "The standard fireball",
		values = {},
		options = {
			"sparkColor",
			"smokeColor",
			"sparksSimulation",
			"bombSparks",
			"blastPowerPrimary",
			"blastSpeed",
			"fireballBuoyancy",
			"fireballRoll",
			"fireballExpansion",
			"fireballCooling",
			"sparkFizzleFreq",
			"impulsePower",
			"ignitionFreq",
			"detonationTrigger",
			"fireSoftness",
			"fireContrast",
			"fireLobes",
			"fireGlow",
			"debrisDrag",
			"fireStickiness"
		}
	},
	{
		id = "mushroom",
		name = "Big mushroom",
		description = "Huge rolling cap that climbs high",
		values = {
			bombSparks = 200,
			fireballRoll = 4.5,
			fireballBuoyancy = 1.3,
			fireballExpansion = 0.8,
			fireballCooling = 150,
			fireballRadius = 14,
			sparkFizzleFreq = 45,
			blastPowerPrimary = 3,
			sparkSplitFreqEnd = 250
		},
		options = {
			"sparkColor",
			"smokeColor",
			"sparksSimulation",
			"bombSparks",
			"blastPowerPrimary",
			"fireballBuoyancy",
			"fireballRoll",
			"fireballRollTime",
			"fireballExpansion",
			"fireballCooling",
			"sparkFizzleFreq",
			"sparkPuffLife",
			"impulsePower",
			"detonationTrigger",
			"fireSoftness",
			"fireContrast",
			"fireLobes",
			"fireGlow",
			"debrisDrag",
			"fireStickiness"
		}
	},
	{
		id = "slowburn",
		name = "Slow burn",
		description = "Lazy, lingering fire that hangs around",
		values = {
			fireballBuoyancy = 0.4,
			fireballRoll = 3,
			fireballExpansion = 0.5,
			fireballCooling = 250,
			fireballRollTime = 30,
			sparkFizzleFreq = 60,
			sparkDeathSpeed = 0.004,
			blastSpeed = 0.7,
			sparkSplitFreqEnd = 400,
			sparkPuffLife = 2,
			sparkSmokeLife = 3
		},
		options = {
			"sparkColor",
			"smokeColor",
			"sparksSimulation",
			"bombSparks",
			"fireballBuoyancy",
			"fireballRoll",
			"fireballExpansion",
			"fireballCooling",
			"sparkFizzleFreq",
			"sparkPuffLife",
			"sparkSmokeLife",
			"ignitionRadius",
			"ignitionFreq",
			"detonationTrigger",
			"fireSoftness",
			"fireContrast",
			"fireLobes",
			"fireGlow",
			"fireStickiness"
		}
	},
	{
		id = "gasoline",
		name = "Gasoline",
		description = "Wide, dirty orange fire with black smoke",
		values = {
			fireballBuoyancy = 0.8,
			fireballRoll = 3.5,
			fireballExpansion = 0.9,
			blastSpeed = 1.5,
			sparkFizzleFreq = 35,
			fireballCooling = 110,
			sparkSplitFreqEnd = 180,
			sparkColor = {16, 0.97, 0.6},
			smokeColor = {0, 0, 0.03},
			sparkSmokeLife = 4,
			sparkSmokeTileSize = 0.7,
			blastPowerPrimary = 1
		},
		options = {
			"sparkColor",
			"smokeColor",
			"sparkSmokeLife",
			"sparkSmokeTileSize",
			"sparksSimulation",
			"bombSparks",
			"blastPowerPrimary",
			"blastSpeed",
			"fireballBuoyancy",
			"fireballExpansion",
			"fireballCooling",
			"ignitionRadius",
			"ignitionFreq",
			"detonationTrigger",
			"fireSoftness",
			"fireContrast",
			"fireLobes",
			"fireGlow",
			"debrisDrag",
			"fireStickiness"
		}
	},
	{
		id = "flashbang",
		name = "Flash bang",
		description = "Bright, violent and over in a blink",
		values = {
			bombSparks = 300,
			blastSpeed = 2.5,
			sparkFizzleFreq = 8,
			fireballRoll = 1,
			fireballBuoyancy = 0.6,
			fireballCooling = 20,
			sparkSplitSpeed = 0.4,
			sparkColor = {45, 0.35, 1},
			sparkLightIntensity = 8,
			sparkPuffLife = 0.4,
			sparkSmokeLife = 0.7,
			blastPowerPrimary = 3
		},
		options = {
			"sparkColor",
			"sparkLightIntensity",
			"sparkPuffLife",
			"sparkTileRadMin",
			"sparkTileRadMax",
			"bombSparks",
			"blastPowerPrimary",
			"blastSpeed",
			"sparkSplitSpeed",
			"sparkFizzleFreq",
			"sparkHurt",
			"impulsePower",
			"impulseRad",
			"detonationTrigger",
			"fireSoftness",
			"fireContrast",
			"fireLobes",
			"fireGlow",
			"fireStickiness"
		}
	},
	{
		id = "smallcharge",
		name = "Small charge",
		description = "Little puff with a tiny mushroom",
		values = {
			bombSparks = 30,
			sparksSimulation = 150,
			blastSpeed = 0.4,
			fireballBuoyancy = 0.9,
			fireballExpansion = 0.3,
			sparkFizzleFreq = 25,
			sparkSplitSpeed = 0.12,
			sparkSplitFreqEnd = 200,
			blastPowerPrimary = 0.5,
			sparkTileRadMin = 1,
			sparkTileRadMax = 2,
			sparkSmokeTileSize = 0.25,
			impulseRad = 3,
			ignitionRadius = 2
		},
		options = {
			"sparkColor",
			"smokeColor",
			"sparksSimulation",
			"bombSparks",
			"blastPowerPrimary",
			"blastSpeed",
			"fireballBuoyancy",
			"fireballRoll",
			"sparkTileRadMin",
			"sparkTileRadMax",
			"sparkHoleVoxelsSoft",
			"sparkHoleVoxelsMedium",
			"sparkHoleVoxelsHard",
			"detonationTrigger",
			"fireSoftness",
			"fireContrast",
			"fireLobes",
			"fireGlow",
			"fireStickiness"
		}
	},
	{
		id = "incendiary",
		name = "Incendiary",
		description = "Small and white hot. Lights everything around it",
		values = {
			sparkColor = {18, 0.95, 0.9},
			bombSparks = 40,
			sparksSimulation = 250,
			-- it only burns: no holes, and nothing gets blown away
			blastPowerPrimary = 0.5,
			sparkHoleVoxelsSoft = 0,
			sparkHoleVoxelsMedium = 0,
			sparkHoleVoxelsHard = 0,
			impulsePower = 0,
			-- it stays low and spreads out, where there are things to burn
			blastSpeed = 0.7,
			fireballBuoyancy = 0.25,
			fireballRoll = 1.5,
			fireballExpansion = 0.2,
			fireballCooling = 45,
			sparkFizzleFreq = 18,
			sparkSplitFreqEnd = 160,
			ignitionRadius = 7,
			ignitionFreq = 1,
			firesPerTick = 12,
			fireGlow = 3,
			sparkLightIntensity = 5,
			sparkSmokeLife = 1
		},
		options = {
			"sparkColor",
			"smokeColor",
			"ignitionRadius",
			"ignitionFreq",
			"firesPerTick",
			"sparksSimulation",
			"bombSparks",
			"blastPowerPrimary",
			"blastSpeed",
			"fireballBuoyancy",
			"fireballExpansion",
			"fireballCooling",
			"sparkFizzleFreq",
			"sparkHurt",
			"sparkLightIntensity",
			"detonationTrigger",
			"fireSoftness",
			"fireContrast",
			"fireLobes",
			"fireGlow",
			"fireStickiness"
		}
	},
	{
		id = "zerogravity",
		name = "Zero gravity",
		description = "Drifts outward with no up or down",
		values = {
			bombSparks = 250,
			fireballExpansion = 1.5,
			blastSpeed = 1.5,
			sparkFizzleFreq = 60,
			fireballCooling = 200,
			sparkDeathSpeed = 0.004,
			fireballRadius = 12,
			sparkSplitFreqEnd = 400,
			fireballDirection = {0, 0, 0},
			sparkPuffLife = 2
		},
		options = {
			"sparkColor",
			"smokeColor",
			"sparkLightIntensity",
			"sparksSimulation",
			"bombSparks",
			"blastPowerPrimary",
			"blastSpeed",
			"fireballExpansion",
			"fireballCooling",
			"sparkSpeedReduction",
			"sparkFizzleFreq",
			"sparkPuffLife",
			"impulsePower",
			"detonationTrigger",
			"fireSoftness",
			"fireContrast",
			"fireLobes",
			"fireGlow",
			"fireStickiness"
		}
	},
	{
		id = "plasma",
		name = "Alien plasma",
		description = "Violet fire with a tight, fast roll",
		values = {
			fireballRoll = 8,
			fireballBuoyancy = 0.7,
			fireballExpansion = 0.6,
			fireballCooling = 200,
			fireballRollTime = 5,
			sparkFizzleFreq = 60,
			sparkSplitSpeed = 0.12,
			bombSparks = 200,
			sparkSplitFreqEnd = 400,
			sparkColor = {280, 0.9, 0.8},
			smokeColor = {280, 0.6, 0.12}
		},
		options = {
			"sparkColor",
			"smokeColor",
			"sparkLightIntensity",
			"fireballDirection",
			"sparksSimulation",
			"bombSparks",
			"fireballBuoyancy",
			"fireballRoll",
			"fireballRollTime",
			"fireballExpansion",
			"fireballCooling",
			"sparkFizzleFreq",
			"sparkPuffLife",
			"detonationTrigger",
			"fireSoftness",
			"fireContrast",
			"fireLobes",
			"fireGlow",
			"fireStickiness"
		}
	},
	{
		id = "objectstorm",
		name = "Object storm",
		description = "Drags everything nearby into the fire",
		values = {
			fireballRoll = 5,
			fireballBuoyancy = 0.5,
			fireballExpansion = 1,
			fireballCooling = 200,
			sparkFizzleFreq = 50,
			sparkDeathSpeed = 0.008,
			sparkSplitFreqEnd = 300,
			impulsePower = -20,
			impulseRad = 12,
			debrisDrag = 2
		},
		options = {
			"sparkColor",
			"smokeColor",
			"sparksSimulation",
			"bombSparks",
			"impulsePower",
			"impulseRad",
			"impulseTrials",
			"debrisDrag",
			"fireballBuoyancy",
			"fireballRoll",
			"fireballExpansion",
			"fireballCooling",
			"sparkHoleVoxelsSoft",
			"detonationTrigger",
			"fireSoftness",
			"fireContrast",
			"fireLobes",
			"fireGlow",
			"fireStickiness"
		}
	},
	{
		id = "lightshow",
		name = "Light show",
		description = "Blue fire that does very little damage",
		values = {
			sparkColor = {210, 0.9, 0.8},
			blastPowerPrimary = 0.5,
			sparkHoleVoxelsSoft = 0,
			sparkHoleVoxelsMedium = 0,
			sparkHoleVoxelsHard = 0,
			impulsePower = 0,
			ignitionFreq = 1000000,
			sparkHurt = 1
		},
		options = {
			"sparkColor",
			"smokeColor",
			"sparkLightIntensity",
			"sparksSimulation",
			"bombSparks",
			"fireballBuoyancy",
			"fireballRoll",
			"fireballExpansion",
			"fireballCooling",
			"sparkFizzleFreq",
			"sparkPuffLife",
			"sparkTileRadMin",
			"sparkTileRadMax",
			"detonationTrigger",
			"fireSoftness",
			"fireContrast",
			"fireLobes",
			"fireGlow",
			"fireStickiness"
		}
	}
}

MAX_USER_PRESETS = 10
MAX_PRESET_NAME = 24

-- The preset in use. TOOL holds its options, including changes. Changes are remembered for
-- each preset separately.
activePreset = SUGGESTED_PRESETS[1]
showAllOptions = false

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

-- User presets are in numbered slots, some of which may be empty. Each is based on one of
-- the suggested presets, which decides the options in its menu.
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
				options = base.options,
				usable = major_version(version) == major_version(CURRENT_VERSION)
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
	refreshPlanted()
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
	refreshPlanted()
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

-- the options to show in the menu
function getShownOptions()
	if showAllOptions then return TOOL.options end
	local shown = {}
	for i = 1, #activePreset.options do
		shown[i] = TOOL[activePreset.options[i]]
	end
	return shown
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

-- Bombs keep the options they were planted with. After a change, give the ones already
-- planted the new options so they don't end up with a mix.
function refreshPlanted()
	for i = 1, #bombs do bombs[i] = refreshedBomb(bombs[i]) end
	for i = 1, #toDetonate do toDetonate[i] = refreshedBomb(toDetonate[i]) end
end

function refreshedBomb(old)
	local bomb = createBombInst(old.shape)
	bomb.dir = old.dir
	return bomb
end
