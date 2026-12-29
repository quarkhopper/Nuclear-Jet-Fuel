#include "Defs.lua"
#include "Utils.lua"

-- What the air does to everything around it. It breaks windows and leaves, and blows objects away. Walls are for the explosion
-- of Teardown itself that every bomb has, see detonate. Then it looks again how open it is there, so it gets out.

-- How hard the air has to push to break something, what's not in here stays
AIR_STRENGTH = {glass = 150, foliage = 300}

AIR_FIREPROOF = {glass = true, dirt = true, masonry = true, metal = true, hardmasonry = true, hardmetal = true, heavymetal = true,
	rock = true, ice = true, unphysical = true}

function damageTick(step)
	if AIR.HOLE > 0 then
		breakWindows()
	end
	if AIR.WIND > 0 or AIR.GRAVITY ~= 1 then
		blowObjects(step)
		blowPlayer(step)
	end
	-- where a bomb just made a hole in something, as soon as that's there
	for i=#air.blasts, 1, -1 do
		if air.blasts[i].time < air.time then changedAround(air.blasts[i].point, table.remove(air.blasts, i).size * 1.5) end
	end
	lookAgain()
	heatSurfaces()
	if AIR.HURT > 0 then hurtPlayer() end
end

-- Flames hurt within a range, the closer the more. Not through a wall.
function hurtPlayer()
	local range = AIR.HURT_RANGE
	local player = GetPlayerTransform().pos
	local x, y, z = player[1], player[2] + 1, player[3]
	local bits, sqrt = air.bits, math.sqrt
	local total, nearest, closest = 0, range, nil
	for i=1, #bits do
		local bit = bits[i]
		if bit.heat > 0.2 and bit.start < air.time then
			local dx, dy, dz = bit.x - x, bit.y - y, bit.z - z
			if dx < range and dx > -range and dy < range and dy > -range and dz < range and dz > -range then
				local dist = sqrt(dx * dx + dy * dy + dz * dz)
				if dist < range then total = total + 1 - sqrt(dist / range) end
				if dist < nearest then nearest, closest = dist, bit end
			end
		end
	end
	if total == 0 or closest == nil then return end
	if nearest > 0.3 and airRay(Vec(x, y, z), Vec((closest.x - x) / nearest, (closest.y - y) / nearest, (closest.z - z) / nearest), nearest - 0.2) then return end
	SetPlayerHealth(math.max(GetPlayerHealth() - total * AIR.HURT, 0))
end

-- the cell that a place is in, or nil when that's not in use
function airIndex(x, y, z)
	local a = air
	local floor, cell = math.floor, AIR.CELL
	x, y, z = floor((x - a.x) / cell + 0.5), floor((y - a.y) / cell + 0.5), floor((z - a.z) / cell + 0.5)
	if x <= a.x0 or x >= a.x1 or y <= a.y0 or y >= a.y1 or z <= a.z0 or z >= a.z1 then return nil end
	return x + (y - 1) * AIR.WIDE + (z - 1) * AIR.WIDE * AIR.HIGH
end

function breakWindows()
	local a = air
	local random, min = math.random, math.min
	local wide, high, layer, cell = AIR.WIDE, AIR.HIGH, AIR.WIDE * AIR.HIGH, AIR.CELL
	local pressure, walls, share, weakest = a.pressure, a.walls, a.share, AIR_STRENGTH.glass
	-- the way out, where that's open compared to the cell, and what's on the other side
	local sides = {
		{1, 0, 0, a.openX, 1, 1}, {-1, 0, 0, a.openX, 0, -1},
		{0, 1, 0, a.openY, wide, wide}, {0, -1, 0, a.openY, 0, -wide},
		{0, 0, 1, a.openZ, layer, layer}, {0, 0, -1, a.openZ, 0, -layer}
	}
	local found = {}
	for z=a.z0 + 1, a.z1 - 1 do for y=a.y0 + 1, a.y1 - 1 do
		local row, n = (y - 1) * wide + (z - 1) * layer, (z - 1) * high + y
		for i=row + a.innerFrom[n], row + a.innerTo[n] do
			if pressure[i] > weakest and walls[i] and a.around[i] < 6 and share[i] > 0 then
				for s=1, 6 do
					local side = sides[s]
					if side[4][i + side[5]] < 0.7 then
						local other = i + side[6]
						local push = pressure[i] - (share[other] > 0 and pressure[other] or 0)
						if push > weakest then
							-- windows have air on the other side
							local order = random() * (share[other] > 0 and 1 or 0.2)
							found[#found + 1] = {x = i - row, y = y, z = z, side = side, push = push, order = order}
						end
					end
				end
			end
		end
	end end
	-- not enough time to look at all of them
	table.sort(found, function(one, two) return one.order > two.order end)
	local holes = 0
	for f=1, min(#found, AIR.HOLES * 6) do
		if holes == AIR.HOLES then break end
		local at = found[f]
		local side, push = at.side, at.push
		local p, q = (random() - 0.5) * cell, (random() - 0.5) * cell
		local dir = Vec(side[1], side[2], side[3])
		local pos = Vec(a.x + at.x * cell, a.y + at.y * cell, a.z + at.z * cell)
		if side[1] ~= 0 then pos[2], pos[3] = pos[2] + p, pos[3] + q
		elseif side[2] ~= 0 then pos[1], pos[3] = pos[1] + p, pos[3] + q
		else pos[1], pos[2] = pos[1] + p, pos[2] + q end
		local hit, dist, _, shape = airRay(pos, dir, cell * 1.2)
		if hit then
			local point = VecAdd(pos, VecScale(dir, dist))
			local strength = AIR_STRENGTH[GetShapeMaterialAtPosition(shape, VecAdd(point, VecScale(dir, 0.05)))]
			if strength ~= nil and push > strength then
				-- a lot harder than it can take breaks it over the whole side of a cell
				local size = min(AIR.HOLE * math.sqrt(push / strength), AIR.MOST_HOLE) * cell
				if MakeHole(point, size) > 0 then
					holes = holes + 1
					changedAround(point, size)
				end
			end
		end
	end
end

-- all blocks that something this far around a place can be in
function changedAround(point, far)
	local block = AIR_BLOCK * AIR.CELL
	local steps = math.ceil(far * 2 / block)
	for x=0, steps do for y=0, steps do for z=0, steps do
		wallChanged(point[1] + far * (2 * x / steps - 1), point[2] + far * (2 * y / steps - 1), point[3] + far * (2 * z / steps - 1))
	end end end
end

-- Has to look there again
function wallChanged(x, y, z)
	local a = air
	local index = airIndex(x, y, z)
	if index == nil then return nil end
	local block, wide, high = AIR_BLOCK, AIR.WIDE, AIR.HIGH
	index = index - 1
	local cx, cy, cz = index % wide + 1, math.floor(index / wide) % high + 1, math.floor(index / wide / high) + 1
	-- all blocks start a number of whole blocks from this one
	cx, cy, cz = cx - (cx - a.x0) % block, cy - (cy - a.y0) % block, cz - (cz - a.z0) % block
	local at = a.blocks[cx + (cy - 1) * wide + (cz - 1) * wide * high]
	if at ~= nil and not at.changed then
		at.changed = true
		a.changed[#a.changed + 1] = at
	end
	return at
end

-- The oldest changes first. What's left goes to all other walls in turn, parts of a building can come down
-- later.
function lookAgain()
	local a = air
	local block, min, max = AIR_BLOCK, math.min, math.max
	local later = {}
	for i=1, max(#a.changed, 1) do
		local at = a.changed[i]
		if at == nil and #a.wallBlocks > 0 then
			a.nextLook = a.nextLook % #a.wallBlocks + 1
			at = a.wallBlocks[a.nextLook]
		end
		if at ~= nil then
			if i > AIR.LOOK_AGAIN then
				later[#later + 1] = at
			else
				at.changed = false
				findBlockWalls(at)
				-- the cells next to it share a side with it
				shareAir(max(at.x - 1, a.x0 + 1), min(at.x + block, a.x1 - 1), max(at.y - 1, a.y0 + 1), min(at.y + block, a.y1 - 1),
					max(at.z - 1, a.z0 + 1), min(at.z + block, a.z1 - 1))
			end
		end
	end
	a.changed = later
end

-- What the air does to something of this size, speed and mass. Wind takes it along, and it goes to where there's less
-- pressure. Large things catch more of it, light ones come along more. But nothing is moved more than the air itself: if
-- not, light things would get faster than the wind, then it blows them back, and they zigzag. Returns an impulse, or nil when
-- there's no air around it.
function airPush(low, high, velocity, mass, step)
	local a = air
	local cell = AIR.CELL
	local size = VecSub(high, low)
	local middle = VecScale(VecAdd(low, high), 0.5)
	-- the air right around it, and where it is itself
	local here = airIndex(middle[1], middle[2], middle[3])
	local count, wind, slope = 0, Vec(0, 0, 0), Vec(0, 0, 0)
	if here ~= nil and a.share[here] > 0 then count, wind = 1, Vec(a.midU[here], a.midV[here], a.midW[here]) end
	local lies = false -- on something
	local opens, skips, blocks = {a.openX, a.openY, a.openZ}, {1, AIR.WIDE, AIR.WIDE * AIR.HIGH}, {}
	for axis=1, 3 do
		-- Air goes around small things, so pressure only pushes what's in the way of a whole cell, like a door.
		blocks[axis] = math.min(size[axis % 3 + 1] * size[(axis + 1) % 3 + 1] / cell ^ 2, 1)
		local sides, difference = 0, 0
		for side=-1, 1, 2 do
			local pos = VecCopy(middle)
			pos[axis] = pos[axis] + side * (size[axis] + cell) / 2
			local i = airIndex(pos[1], pos[2], pos[3])
			-- What's behind a wall doesn't count. In a closed room the pressure stays high, and everything that lies next to a
			-- wall would jump. But something large can be the wall itself.
			local behind = i ~= nil and here ~= nil and math.abs(i - here) == skips[axis] and blocks[axis] < 0.5 and opens[axis][math.max(i, here)] < 0.5
			if i ~= nil and a.share[i] > 0 and not behind then
				count, sides = count + 1, sides + 1
				wind = VecAdd(wind, Vec(a.midU[i], a.midV[i], a.midW[i]))
				difference = difference - side * a.pressure[i]
			elseif i ~= nil and axis == 2 and side == -1 then
				lies = true
			end
		end
		-- with only one side there's nothing to compare it to
		if sides == 2 then slope[axis] = difference / (size[axis] + cell) end
	end
	if count == 0 or mass <= 0 then return nil end
	wind = VecScale(wind, 1 / count)
	-- it gets under what lies on the ground, or that would hold on to it
	if lies then wind[2] = wind[2] + AIR.LIFTS * math.sqrt(wind[1] * wind[1] + wind[3] * wind[3]) end
	local past = VecSub(wind, velocity)
	local speed = VecLength(past)
	-- of the air in its place, compared to its own
	local weight = AIR.WIND * 1.2 * size[1] * size[2] * size[3] / mass
	local impulse = Vec(0, 0, 0)
	for axis=1, 3 do
		-- how much of the wind it catches in this time
		local catch = weight / math.max(size[axis], 0.05) * speed / 2 * step
		impulse[axis] = mass * (past[axis] * catch / (1 + catch) + blocks[axis] * slope[axis] * step * weight / (1 + weight))
	end
	return impulse, middle, size
end

-- how much of it there can be, to not go faster than the limit
function limitPush(impulse, mass, velocity, fastest)
	local faster = VecLength(impulse) / mass
	if VecLength(VecAdd(velocity, VecScale(impulse, 1 / mass))) <= fastest then return impulse end
	return VecScale(impulse, math.min(math.max(fastest - VecLength(velocity), 0) / faster, 1))
end

function blowObjects(step)
	local a = air
	local cell = AIR.CELL
	QueryRequire("physical dynamic")
	local bodies = QueryAabbBodies(Vec(a.x + a.x0 * cell, a.y + a.y0 * cell, a.z + a.z0 * cell), Vec(a.x + a.x1 * cell, a.y + a.y1 * cell, a.z + a.z1 * cell))
	-- with a lot of debris they take turns, and then get more at once
	local turns = math.max(math.ceil(#bodies / AIR.MOST_BODIES), 1)
	for b=1 + a.steps % turns, #bodies, turns do
		local body = bodies[b]
		local low, high = GetBodyBounds(body)
		local mass, velocity = GetBodyMass(body), GetBodyVelocity(body)
		local impulse, middle, size = airPush(low, high, velocity, mass, step * turns)
		if impulse ~= nil then
			local pushed = VecLength(impulse) > 0.1 * mass
			-- what's lying still stays there until something moves it
			if AIR.GRAVITY ~= 1 and (pushed or IsBodyActive(body)) then
				ApplyBodyImpulse(body, TransformToParentPoint(GetBodyTransform(body), GetBodyCenterOfMass(body)), weightless(mass, step * turns))
			end
			if pushed then
				-- not exactly in the middle, so it tumbles
				local spot = Vec(middle[1] + (math.random() - 0.5) * size[1] / 2, middle[2] + (math.random() - 0.5) * size[2] / 2, middle[3] + (math.random() - 0.5) * size[3] / 2)
				ApplyBodyImpulse(body, spot, limitPush(impulse, mass, velocity, AIR.FASTEST))
			end
			-- a large one can be a wall for the air, so look again where it was and where it is now
			if size[1] + size[2] + size[3] > 2 * cell and VecLength(velocity) > 1 then
				local was = a.bodies[body]
				local now = wallChanged(middle[1], middle[2], middle[3])
				if was ~= nil and was ~= now and not was.changed then
					was.changed = true
					a.changed[#a.changed + 1] = was
				end
				a.bodies[body] = now
			end
		end
	end
end

-- the impulse that takes away gravity, or a part of it
function weightless(mass, step)
	return VecScale(GetGravity(), (AIR.GRAVITY - 1) * mass * step)
end

function blowPlayer(step)
	if GetPlayerVehicle() ~= 0 then return end
	local pos, velocity = GetPlayerTransform().pos, GetPlayerVelocity()
	local impulse = airPush(Vec(pos[1] - 0.3, pos[2], pos[3] - 0.3), Vec(pos[1] + 0.3, pos[2] + 1.8, pos[3] + 0.3), velocity, AIR.PLAYER_MASS, step)
	if impulse == nil then return end
	if AIR.GRAVITY ~= 1 and not IsPlayerGrounded() then
		velocity = VecAdd(velocity, weightless(1, step))
		SetPlayerVelocity(velocity)
	end
	if VecLength(impulse) < 0.3 * AIR.PLAYER_MASS then return end
	impulse = limitPush(impulse, AIR.PLAYER_MASS, velocity, AIR.PLAYER_FASTEST)
	SetPlayerVelocity(VecAdd(velocity, VecScale(impulse, 1 / AIR.PLAYER_MASS)))
end

-- Fire doesn't have to touch something to do something to it. Heat goes from random flames in random directions, so the places
-- where most of the fire is get the most of it. It lights what can burn, and eats away what's close, the hotter the flame is the
-- more. It's not about what flames touch, because the air takes them along a wall and not in to it.
function heatSurfaces()
	local bits, random, min = air.bits, math.random, math.min
	local range, bites = AIR.BITE_RANGE * AIR.CELL, 0
	for i=1, #bits > 0 and AIR.RAYS or 0 do
		local bit = bits[random(#bits)]
		if bit.heat > 0.4 and bit.start < air.time then
			local pos, dir = Vec(bit.x, bit.y, bit.z), VecNormalize(random_vec(1))
			local hit, dist, _, shape = airRay(pos, dir, i <= AIR.HOT and math.max(range, AIR.HOT_RANGE) or range)
			if hit and dist > 0 then
				local point = VecAdd(pos, VecScale(dir, dist))
				local material = GetShapeMaterialAtPosition(shape, VecAdd(point, VecScale(dir, 0.05)))
				if i <= AIR.HOT and dist < AIR.HOT_RANGE and #fireSpots < AIR.MOST_BURNS and not AIR_FIREPROOF[material] then fireSpots[#fireSpots + 1] = point end
				local heat = min(bit.heat / AIR.BITE_HEAT, 1.5)
				local size = AIR.BITE * AIR.CELL * heat ^ 2
				-- or it would dig up all of the ground that the fire rolls over
				if material == "dirt" then size = size * 0.2 end
				if size > 0 and bites < AIR.BITES and random() > dist / range and MakeHole(point, size, size * 0.75, size * 0.5, true) > 0 then
					bites = bites + 1
					Paint(point, size + AIR.BITE_BURN * heat, "explosion")
					-- once in a step is enough to find out where it's all the way through, looking again takes long
					if bites == 1 then changedAround(point, size) end
				end
			end
		end
	end
end

function burnSurface(pos)
	if #fireSpots >= AIR.MOST_BURNS then return end
	Paint(pos, 0.8, "explosion")
	fireSpots[#fireSpots + 1] = pos
end
