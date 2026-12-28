#include "Defs.lua"
#include "Utils.lua"

-- What the air does to everything around it. It breaks what it pushes on harder than that can take, and
-- blows objects away. Then it looks again how open it is there, so it gets out where something broke.

-- How hard the air has to push to break something thin, what's not in here is like wood
AIR_STRENGTH = {glass = 150, foliage = 300, dirt = 1500, masonry = 4000, metal = 4000, hardmasonry = 15000, hardmetal = 15000, 
	heavymetal = 1e9, rock = 1e9, unphysical = 1e9}

function damageTick(step)
	breakWalls()
	blowObjects(step)
	lookAgain()
	local eye = GetPlayerCameraTransform().pos
	local index = airIndex(eye[1], eye[2], eye[3])
	if index and air.heat[index] > 0.2 then SetPlayerHealth(GetPlayerHealth() - AIR.HURT * air.heat[index] * step) end
end

-- the cell that a place is in, or nil when that's not in use
function airIndex(x, y, z)
	local a = air
	local floor, cell = math.floor, AIR.CELL
	x, y, z = floor((x - a.x) / cell + 0.5), floor((y - a.y) / cell + 0.5), floor((z - a.z) / cell + 0.5)
	if x <= a.x0 or x >= a.x1 or y <= a.y0 or y >= a.y1 or z <= a.z0 or z >= a.z1 then return nil end
	return x + (y - 1) * AIR.WIDE + (z - 1) * AIR.WIDE * AIR.HIGH
end

function breakWalls()
	local a = air
	local random, min, sqrt = math.random, math.min, math.sqrt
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
							found[#found + 1] = {x = i - row, y = y, z = z, side = side, push = push, order = push * random()}
						end
					end
				end
			end
		end
	end end
	-- where it pushes hardest most of the time, but not all in the same place
	table.sort(found, function(one, two) return one.order > two.order end)
	local holes = 0
	for f=1, min(#found, AIR.HOLES * 4) do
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
			-- the same the other way, for how thick it is. Something thick is a lot stronger than something 
			-- thin, and the ground has nowhere to go.
			local thick = 1
			local other, gap = airRay(VecAdd(point, dir), VecScale(dir, -1), 1)
			if other then thick = 1 - gap end
			push = push / (1 + AIR.THICK * thick * thick)
			local material = GetShapeMaterialAtPosition(shape, VecAdd(point, VecScale(dir, 0.05)))
			local soft = holeSize(push, min(AIR_STRENGTH[material] or AIR.WOOD, AIR.WOOD))
			if push > (AIR_STRENGTH[material] or AIR.WOOD) and MakeHole(point, soft, min(holeSize(push, AIR_STRENGTH.masonry), soft), min(holeSize(push, AIR_STRENGTH.hardmasonry), soft)) > 0 then
				holes = holes + 1
				-- it can be in more than one block
				for corner=0, 7 do
					local dx, dy, dz = corner % 2 * 2 - 1, math.floor(corner / 2) % 2 * 2 - 1, math.floor(corner / 4) * 2 - 1
					wallChanged(point[1] + dx * soft, point[2] + dy * soft, point[3] + dz * soft)
				end
			end
		end
	end
end

function holeSize(push, strength)
	if push < strength then return 0 end
	return math.min(AIR.HOLE * math.sqrt(push / strength), AIR.MOST_HOLE)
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
	local wide, high, block, min, max = AIR.WIDE, AIR.HIGH, AIR_BLOCK, math.min, math.max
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

-- Wind takes objects along, and they go to where there's less pressure. Large ones catch more of it, 
-- heavy ones need more.
function blowObjects(step)
	local a = air
	local cell, min, max, sqrt = AIR.CELL, math.min, math.max, math.sqrt
	if a.highX == 0 then return end
	QueryRequire("physical dynamic")
	local bodies = QueryAabbBodies(Vec(a.x + a.x0 * cell, a.y + a.y0 * cell, a.z + a.z0 * cell), Vec(a.x + a.x1 * cell, a.y + a.y1 * cell, a.z + a.z1 * cell))
	-- with a lot of debris they take turns, and then get more at once
	local turns = math.ceil(#bodies / AIR.MOST_BODIES)
	for b=1 + a.steps % max(turns, 1), #bodies, max(turns, 1) do
		local body = bodies[b]
		local low, high = GetBodyBounds(body)
		local size = VecSub(high, low)
		local middle = VecScale(VecAdd(low, high), 0.5)
		-- the air right around it
		local count, windX, windY, windZ, push = 0, 0, 0, 0, Vec(0, 0, 0)
		for axis=1, 3 do
			for side=-1, 1, 2 do
				local pos = VecCopy(middle)
				pos[axis] = pos[axis] + side * (size[axis] + cell) / 2
				local i = airIndex(pos[1], pos[2], pos[3])
				if i ~= nil and a.share[i] > 0 then
					count = count + 1
					windX, windY, windZ = windX + a.midU[i], windY + a.midV[i], windZ + a.midW[i]
					push[axis] = push[axis] - side * a.pressure[i]
				end
			end
		end
		local mass = GetBodyMass(body)
		if count > 0 and mass > 0 then
			local velocity = GetBodyVelocity(body)
			local x, y, z = windX / count - velocity[1], windY / count - velocity[2], windZ / count - velocity[3]
			local speed = sqrt(x * x + y * y + z * z)
			local sideX, sideY, sideZ = size[2] * size[3], size[1] * size[3], size[1] * size[2]
			-- over the length of the object, that's less when it's smaller than a cell
			local part = Vec(size[1] / (size[1] + cell), size[2] / (size[2] + cell), size[3] / (size[3] + cell))
			local force = AIR.WIND * 1.2 * step * turns
			local impulse = Vec(force * sideX * (speed * x / 2 + push[1] * part[1]), force * sideY * (speed * y / 2 + push[2] * part[2]), force * sideZ * (speed * z / 2 + push[3] * part[3]))
			local faster = VecLength(impulse) / mass
			if faster > 0.1 then
				-- never faster than the limit
				local after = VecLength(VecAdd(velocity, VecScale(impulse, 1 / mass)))
				local room = max(AIR.FASTEST - VecLength(velocity), 0)
				if after > AIR.FASTEST then impulse = VecScale(impulse, min(room / faster, 1)) end
				-- not exactly in the middle, so it tumbles
				local spot = Vec(middle[1] + (math.random() - 0.5) * size[1] / 2, middle[2] + (math.random() - 0.5) * size[2] / 2, middle[3] + (math.random() - 0.5) * size[3] / 2)
				ApplyBodyImpulse(body, spot, impulse)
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

function burnSurface(pos)
	if #fireSpots >= AIR.MOST_BURNS then return end
	Paint(pos, 0.8, "explosion")
	fireSpots[#fireSpots + 1] = pos
end
