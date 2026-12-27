#include "ui.lua"
#include "input.lua"
#include "script/Utils.lua"
#include "script/Defs.lua"
#include "script/Types.lua"
#include "script/GameOptions.lua"
#include "script/Init.lua"
#include "script/Simulation.lua"
#include "script/Puffs.lua"
#include "script/Presets.lua"
#include "script/Air.lua"
#include "script/TestSeries.lua"
#include "script/TestGrid.lua"

------------------------------------------------
-- INIT
-------------------------------------------------
plantMode = PLANT_STICK
detonateMode = DETONATE_ALL

function init()
	RegisterTool(REG.TOOL_KEY, TOOL_NAME, nil, 5)
	SetBool("game.tool."..REG.TOOL_KEY..".enabled", true)
	SetFloat("game.tool."..REG.TOOL_KEY..".ammo", 1000)

	loadStartingPreset()
	loadModes()
	loadPuffSprites()
	loadTests()
	whiteSprite = LoadSprite("MOD/img/white.png")

	spawn_sound = LoadSound("MOD/snd/AddGroup.ogg")
end

-------------------------------------------------
-- TICK
-------------------------------------------------

function tick(dt)
	handleInput(dt)
	presetFlash = math.max(presetFlash - dt, 0)
	scanBrokenTick(dt)
	detonationTick(dt)
	fireTick(dt)
	impulseTick(dt)
	testTick(dt)
	airTick(dt)
	gridTick()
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
				DrawShapeOutline(toDetonate[i].shape, 1, 0, 0, 1)
			end
		end
	end
end

function loadModes()
	local savedPlant = tonumber(GetString(REG.TOOL_PLANT_MODE))
	local savedDetonate = tonumber(GetString(REG.TOOL_DETONATE_MODE))
	if savedPlant ~= nil and PLANT_MODES[savedPlant] ~= nil then plantMode = savedPlant end
	if savedDetonate ~= nil and DETONATE_MODES[savedDetonate] ~= nil then detonateMode = savedDetonate end
end

function setPlantMode(mode)
	plantMode = mode
	SetString(REG.TOOL_PLANT_MODE, mode)
end

function setDetonateMode(mode)
	detonateMode = mode
	SetString(REG.TOOL_DETONATE_MODE, mode)
end

function canInteract(checkCanUseTool, checkInVehicle)
	return GetString("game.player.tool") == REG.TOOL_KEY
	and (not checkCanUseTool or GetBool("game.player.canusetool"))
	and (not checkInVehicle or GetPlayerVehicle() == 0)
end
