#include "script/Utils.lua"
#include "script/Defs.lua"
#include "script/Types.lua"
#include "script/GameOptions.lua"
#include "script/Init.lua"
#include "script/Simulation.lua"

plantRate = 0.3
plantTimer = 0
editingOptions = false
infuseInProgress = false
waitForPlantRelease = false -- after closing the menu with a click

function handleInput(dt)
	if editingOptions == true then return end
	plantTimer = math.max(plantTimer - dt, 0)
	if waitForPlantRelease and not InputDown(KEY.PLANT.key) then waitForPlantRelease = false end

	if GetString("game.player.tool") == REG.TOOL_KEY then
		-- commands you can't do in a vehicle
		if GetPlayerVehicle() == 0 then

			-- targeting - done every tick for aim highlighting and actions
			local camera = GetPlayerCameraTransform()
			local shoot_dir = TransformToParentVec(camera, Vec(0, 0, -1))
			local hit, dist, normal, shape = QueryRaycast(camera.pos, shoot_dir, 100, 0, true)

			if plantMode == PLANT_INFUSE and hit then
				-- in infuse mode, highlight what you're about to infuse
				if IsShapeBroken(shape) then
					DrawShapeHighlight(shape, 0.5)
				else
					DrawShapeOutline(shape, 1)
				end
			end

			-- options menus
			if InputPressed(KEY.OPTIONS.key) then
				openMenu()
				return
			end


			-- plant bomb / infuse item. NOTE: you can hold it down
			if InputDown(KEY.PLANT.key) and
			GetPlayerGrabShape() == 0
			and	plantTimer == 0
			and not waitForPlantRelease
			then
				if plantMode == PLANT_DROP then
					local drop_pos = VecAdd(camera.pos, VecScale(shoot_dir, 2))
					local bomb = createBombInst(Spawn("MOD/prefab/Decoder.xml", Transform(drop_pos), false, false)[2])
					table.insert(bombs, bomb)
					plantTimer = plantRate
				elseif hit then
					if plantMode == PLANT_STICK then
						-- stick it to a surface
						local normal_q = quat_between_vecs(Vec(0,1,0), normal)
						local drop_pos = VecAdd(camera.pos, VecScale(shoot_dir, dist))
						local bomb = createBombInst(Spawn("MOD/prefab/Decoder.xml", Transform(drop_pos, normal_q), false, true)[2])
						bomb.dir = normal
						table.insert(bombs, bomb)
						plantTimer = plantRate
					elseif infuseInProgress == false then -- unlocked on key up
						-- sabotaging a shape
						local index = getIndexByShape(shape, bombs)
						if index == nil then
							if not IsShapeBroken(shape) then
								-- infuse it
								local bomb = createBombInst(shape)
								table.insert(bombs, bomb)
								infuseInProgress = true
							end
						else
							-- un-infuse it
							local removeMe = bombs[index]
							Delete(removeMe)
							table.remove(bombs, index)
							infuseInProgress = true
						end
					end
				end
			end


		end
		-- commands you CAN do in a vehicle

		if InputPressed(KEY.CLEAR.key) then
			-- clear all bombs
			local shapes = FindShapes("decoder", true)
			for i=1, #shapes do
				local shape = shapes[i]
				Delete(shape)
			end
			bombs = {}
			toDetonate = {}
			allSparks = {}
			relightSpots = {}
			puffs = {}
			stopTests()
		end

		if InputPressed(KEY.NEXT_PRESET.key) then
			loadNextPreset()
		end

		if InputPressed(KEY.PLANT_MODE.key) then
			setPlantMode(plantMode % #PLANT_MODES + 1)
		end

		if InputPressed(KEY.DETONATE_MODE.key) then
			setDetonateMode(detonateMode % #DETONATE_MODES + 1)
		end

		if InputPressed(KEY.TEST.key) then
			nextTestStep()
		end
		if InputPressed("rightarrow") then switchTest(1) end
		if InputPressed("leftarrow") then switchTest(-1) end

		if InputPressed(KEY.GRID.key) then
			switchGrid()
		end

		if InputPressed(KEY.SMOOTH.key) then
			setSmoothPuffs(not smoothPuffs)
		end

		if InputPressed(KEY.DETONATE.key) and
		GetPlayerGrabShape() == 0 then
			if detonateMode == DETONATE_ALL then
				detonateAll()
			elseif detonateMode == DETONATE_ALL_NEWEST then
				detonateAll(true)
			elseif #bombs > 0 then
				local index = 1
				if detonateMode == DETONATE_NEWEST then
					index = #bombs
				end
				table.insert(toDetonate, bombs[index])
				table.remove(bombs, index)
			end
		end

		if InputReleased(KEY.PLANT.key) then
			infuseInProgress = false
		end
	end
end
