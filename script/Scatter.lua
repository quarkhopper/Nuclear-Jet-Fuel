#include "Defs.lua"
#include "Utils.lua"
#include "OptionSet.lua"
#include "Bombs.lua"

-- Sticks bombs to random surfaces around the map. First it finds a place where somebody can stand, like in Smerps, and then it
-- looks from there in a random direction. What it sees within reach gets the bomb, so you can get to all of them.
SCATTER = {
	SCAN = {Vec(-100, -50, -100), Vec(100, 100, 100)}, -- where it looks for the map
	INDOOR_TRIES = 20, -- before it can be outdoors, for every other bomb. The rest can be anywhere
	DOWN = 10, -- meters, how far it looks for a floor
	FLOOR_TRIES = 10, -- from one point
	WIDE = 0.45, -- meters to all sides that have to be free to stand there
	EYES = 1.5, -- meters above the floor
	REACH = 4, -- meters from there to the bomb
	LOOKS = 3, -- in how many directions, from one place
	TRIES = 20, EACH_TICK = 2, -- so the game keeps running
	GIVE_UP = 2000 -- tries without a place, then there isn't any
}
-- all others can have a bomb. The one for planting goes through glass too
NOT_A_SURFACE = {[""] = true, none = true, glass = true, foliage = true, unphysical = true}

toScatter = 0 -- how many are still to come
failedScatters = 0
-- how many at once, the same for all presets
scatterCount = create_mode_option(option_type.numeric, 10, "scatter", "Bombs to scatter around the map at once")
OPTION_RANGES.scatter = {1, 50, 1}

function scatterBombs()
	toScatter, failedScatters = toScatter + math.floor(scatterCount.value + 0.5), 0
	mapLow, mapHigh = Vec(9999, 9999, 9999), Vec(-9999, -9999, -9999)
	local shapes = QueryAabbShapes(SCATTER.SCAN[1], SCATTER.SCAN[2])
	for i=1, #shapes do
		local low, high = GetShapeBounds(shapes[i])
		for axis=1, 3 do mapLow[axis], mapHigh[axis] = math.min(mapLow[axis], low[axis]), math.max(mapHigh[axis], high[axis]) end
	end
	-- on top of the highest one there's room too
	mapHigh[2] = mapHigh[2] + 2 * SCATTER.EYES
end

function scatterTick()
	local planted = 0
	for i=1, SCATTER.TRIES do
		if toScatter == 0 or planted == SCATTER.EACH_TICK then return end
		local place = findStandingPlace(toScatter % 2 == 0 and SCATTER.INDOOR_TRIES or 1)
		local pos, normal
		if place ~= nil then pos, normal = findSurface(VecAdd(place, Vec(0, SCATTER.EYES, 0))) end
		if pos ~= nil then
			stickBomb(pos, normal)
			planted, toScatter, failedScatters = planted + 1, toScatter - 1, 0
		else
			failedScatters = failedScatters + 1
			if failedScatters >= SCATTER.GIVE_UP then toScatter = 0 end
		end
	end
end

-- One try. Returns a point on a floor with enough room above it, or nil. Most tries find nothing.
function findStandingPlace(indoorTries)
	local from
	for i=1, indoorTries do
		local pos = Vec()
		for axis=1, 3 do pos[axis] = mapLow[axis] + math.random() * (mapHigh[axis] - mapLow[axis]) end
		-- with something above it, and not inside of something (that's a distance of 0)
		local hit, dist = QueryRaycast(pos, Vec(0, 1, 0), mapHigh[2] - mapLow[2])
		if not hit or dist > 0 then from = pos end
		if hit and dist > 0 then break end
	end
	if from == nil then return nil end
	for i=1, SCATTER.FLOOR_TRIES do
		local dir = VecNormalize(Vec(math.random() - 0.5, -0.5 - math.random() / 2, math.random() - 0.5))
		local hit, dist, normal, shape = QueryRaycast(from, dir, SCATTER.DOWN)
		if hit and dist > 0 and normal[2] > 0.7 then
			local point = VecAdd(from, VecScale(dir, dist))
			if canHaveBomb(shape, point, dir) and IsPointInBoundaries(point)
				and not QueryClosestPoint(VecAdd(point, Vec(0, SCATTER.WIDE + 0.15, 0)), SCATTER.WIDE)
				and not QueryClosestPoint(VecAdd(point, Vec(0, 1.8 - SCATTER.WIDE, 0)), SCATTER.WIDE) then return point end
		end
	end
	return nil
end

-- Something around the eyes to stick a bomb to. The floor is nearly always within reach, so that's only for when it sees nothing else.
function findSurface(eyes)
	local floor, up
	for i=1, SCATTER.LOOKS do
		local dir = VecNormalize(random_vec(1))
		local hit, dist, normal, shape = QueryRaycast(eyes, dir, SCATTER.REACH)
		if hit and dist > 0 then
			local point = VecAdd(eyes, VecScale(dir, dist))
			if canHaveBomb(shape, point, dir) then
				if normal[2] < 0.7 then return point, normal end
				floor, up = point, normal
			end
		end
	end
	return floor, up
end

-- not on another bomb either
function canHaveBomb(shape, point, dir)
	return not NOT_A_SURFACE[GetShapeMaterialAtPosition(shape, VecAdd(point, VecScale(dir, 0.05)))] and not HasTag(shape, "decoder")
		and not IsPointInWater(point)
end
