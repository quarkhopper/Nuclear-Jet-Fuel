#include "Defs.lua"
#include "Utils.lua"

FIRES = {
	PER_TICK = 10, -- the most that are lit at once
	NORMAL_MAX = 200, -- what Teardown allows by itself
	MAX = 1000,
	SPACING = 0.6, -- meters
	OLD = 10, -- seconds after which a fire makes room for new ones, when there are too many
	OLD_REACH = 1.5, -- meters around it that go out with it
	OLD_TRIES = 6 -- places to look for old fires in each tick
}

fireSpots = {} -- places to set on fire
relightSpots = {} -- where fires were started, to try again later
moreFiresAllowed = false
litFires = {} -- the fires that were started, oldest first

-- Old fires make room for new ones. Teardown doesn't tell how old a fire is, so first it's the
-- ones that were started here longest ago. Those spread, so after that it's whatever burns
-- farthest out in some direction, unless something was lit there just now.
function putOutOldFires(amount)
	if #litFires > FIRES.MAX then table.remove(litFires, 1) end
	local removed = 0
	local now = GetTime()
	local reach = FIRES.OLD_REACH
	for i=1, FIRES.OLD_TRIES do
		if removed >= amount then break end
		local pos = nil
		if #litFires > 0 and now - litFires[1].time > FIRES.OLD then
			pos = table.remove(litFires, 1).pos
		else
			local from = VecAdd(fireSpots[1], random_vec(500))
			local hit, far = QueryClosestFire(from, 1000)
			if hit and not litJustNow(far) then pos = far end
		end
		if pos ~= nil then
			local corner = Vec(reach, reach, reach)
			removed = removed + RemoveAabbFires(VecSub(pos, corner), VecAdd(pos, corner))
		end
	end
	return removed
end

function litJustNow(pos)
	local now = GetTime()
	for i=#litFires, 1, -1 do
		local fire = litFires[i]
		if now - fire.time > FIRES.OLD then return false end
		if VecLength(VecSub(fire.pos, pos)) < FIRES.OLD_REACH * 2 then return true end
	end
	return false
end

-- Teardown only allows a number of fires at the same time, and puts out the oldest when there
-- are more. Lighting everything the fire touches replaces the fires over and over, until
-- none of them had the time to spread. So only light a few, spaced apart, and let Teardown
-- spread them.
function lightFiresTick()
	local random = math.random
	if #fireSpots == 0 and #relightSpots == 0 then return end
	-- other mods may have set it higher
	if GetInt("game.fire.maxcount") < FIRES.MAX then SetInt("game.fire.maxcount", FIRES.MAX) end

	local burning = GetFireCount()
	-- more than Teardown normally allows, so there really is more room
	if burning > FIRES.NORMAL_MAX * 1.1 then moreFiresAllowed = true end
	local allowed = FIRES.NORMAL_MAX * 0.75
	if moreFiresAllowed then allowed = FIRES.MAX * 0.75 end

	if #fireSpots > 0 then
		burning = burning - putOutOldFires(burning + FIRES.PER_TICK - allowed)
	end
	for i=1, FIRES.PER_TICK do
		if #fireSpots == 0 or burning >= allowed then break end
		local pos = table.remove(fireSpots, random(1, #fireSpots))
		if not QueryClosestFire(pos, FIRES.SPACING) then
			SpawnFire(pos)
			litFires[#litFires + 1] = {pos = pos, time = GetTime()}
			burning = burning + 1
			if #relightSpots < FIRES.NORMAL_MAX then
				relightSpots[#relightSpots + 1] = {pos = pos, ticks = random(120, 360)}
			end
		end
	end
	fireSpots = {}

	-- The explosion breaks surfaces, and fires with them. So try once more after it's gone.
	for i=#relightSpots, 1, -1 do
		local spot = relightSpots[i]
		spot.ticks = spot.ticks - 1
		if spot.ticks <= 0 then
			table.remove(relightSpots, i)
			if burning < allowed and not QueryClosestFire(spot.pos, FIRES.SPACING) then
				local hit, point = QueryClosestPoint(spot.pos, 1)
				if hit then
					SpawnFire(point)
					litFires[#litFires + 1] = {pos = point, time = GetTime()}
					burning = burning + 1
				end
			end
		end
	end
end
