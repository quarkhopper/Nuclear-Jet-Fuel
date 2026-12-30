#include "ui.lua"
#include "input.lua"
#include "script/Utils.lua"
#include "script/Defs.lua"
#include "script/OptionSet.lua"
#include "script/Air.lua"
#include "script/AirDamage.lua"
#include "script/Vapor.lua"
#include "script/Fires.lua"
#include "script/Waves.lua"
#include "script/Bombs.lua"
#include "script/Scatter.lua"
#include "script/Rockets.lua"
#include "script/Presets.lua"

------------------------------------------------
-- INIT
-------------------------------------------------
plantMode = PLANT_STICK
detonateMode = DETONATE_ALL
gravityMode = GRAVITY_NORMAL

function init()
	RegisterTool(REG.TOOL_KEY, TOOL_NAME, nil, 5)
	SetBool("game.tool."..REG.TOOL_KEY..".enabled", true)
	SetFloat("game.tool."..REG.TOOL_KEY..".ammo", 1000)

	loadStartingPreset()
	loadModes()
	loadAirPictures()
	loadFogPicture()
end

-------------------------------------------------
-- TICK
-------------------------------------------------

function tick(dt)
	handleInput(dt)
	if toScatter > 0 then scatterTick() end
	scanBrokenTick()
	rocketTick(dt)
	waveTick(dt)
	detonationTick(dt)
	drawWaves(false)
	airTick(dt)
	drawWaves(true)
	lightFiresTick()
	if not canInteract(true, false) then
		-- anytime the tool is not available or interactable
		plantTimer = 0.1
	end

	if GetString("game.player.tool") == REG.TOOL_KEY then
		-- events that can happen only in the tool,
		-- but possibly in a vehicle
		if plantMode == PLANT_INFUSE then
			for i=1, #bombs do
				DrawShapeOutline(bombs[i].shape, 1, 1, 0, 1)
			end
			for i=1, #toDetonate do
				if toDetonate[i].shape ~= nil then DrawShapeOutline(toDetonate[i].shape, 1, 0, 0, 1) end
			end
		end
	end
end

function loadModes()
	local savedPlant = tonumber(GetString(REG.TOOL_PLANT_MODE))
	local savedDetonate = tonumber(GetString(REG.TOOL_DETONATE_MODE))
	local savedGravity = tonumber(GetString(REG.TOOL_GRAVITY_MODE))
	bombSpacing.value = tonumber(GetString(REG.TOOL_SPACING)) or bombSpacing.value
	scatterCount.value = tonumber(GetString(REG.TOOL_SCATTER)) or scatterCount.value
	fuse.value = tonumber(GetString(REG.TOOL_FUSE)) or fuse.value
	humidity.value = tonumber(GetString(REG.TOOL_HUMIDITY)) or humidity.value
	if savedGravity ~= nil and GRAVITY_MODES[savedGravity] ~= nil then gravityMode = savedGravity end
	if savedPlant ~= nil and PLANT_MODES[savedPlant] ~= nil then plantMode = savedPlant end
	if savedDetonate ~= nil and DETONATE_MODES[savedDetonate] ~= nil then detonateMode = savedDetonate end
end

function setPlantMode(mode)
	plantMode = mode
	SetString(REG.TOOL_PLANT_MODE, mode)
end

function setGravityMode(mode)
	gravityMode = mode
	SetString(REG.TOOL_GRAVITY_MODE, mode)
end

function setDetonateMode(mode)
	detonateMode = mode
	SetString(REG.TOOL_DETONATE_MODE, mode)
end

-- the ones that are the same for all presets
function saveSliders()
	SetString(REG.TOOL_SPACING, bombSpacing.value)
	SetString(REG.TOOL_SCATTER, scatterCount.value)
	SetString(REG.TOOL_FUSE, fuse.value)
	SetString(REG.TOOL_HUMIDITY, humidity.value)
end

function canInteract(checkCanUseTool, checkInVehicle)
	return GetString("game.player.tool") == REG.TOOL_KEY
	and (not checkCanUseTool or GetBool("game.player.canusetool"))
	and (not checkInVehicle or GetPlayerVehicle() == 0)
end
