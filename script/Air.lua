#include "Defs.lua"
#include "Utils.lua"
#include "Puffs.lua"
#include "AirDamage.lua"

-- Fire as air that moves. The air around the explosion is a grid of cells that have speed, pressure, 
-- heat and oxygen. The fuel is separate: bits of it are carried along by the air, and burn where 
-- it's hot and there's oxygen left. Burning heats the air, hot air takes more room and rises. All
-- shapes come from that, nothing in here knows about windows, chimneys or mushrooms.
AIR = {
	CELL = 1, -- meters
	WIDE = 49, HIGH = 53, -- the most cells there can be, only the ones around the fire are used
	STILL = 4, -- m/s, slower than that nothing happens to cold air
	BUSY = 5, -- m/s, only the air around what's hot or faster than this is worked out
	MARGIN = 3, -- cells around that
	CALM = 0.3, -- how much faster the air slows down each second, after LATE
	EDGE = 20, -- the fastest that air goes there, m/s
	BELOW = 14, -- how many of them are below the explosion
	STEP = 1 / 30, -- seconds
	ROUNDS = 4, -- of working out the pressure, each step
	STIFFNESS = 60, -- m/s that pressure travels. Real air is a lot stiffer, but needs more rounds
	FUEL = 2000, -- how much explodes
	BITS = 4000, -- how many bits that's divided in to
	GAS = 0.45, -- cubic meters of hot gas that a unit of fuel starts with
	RELEASE = 0.12, -- seconds until all of that is out
	ROUGH = 0.6, -- how unevenly it comes out
	OXYGEN = 1.6, -- cubic meters of air that it takes to burn a unit of fuel
	HEAT = 1.1, -- how hot air gets when all oxygen in it is used
	BURN = 10, -- how fast it burns
	IGNITE = 0.3, -- the heat where it starts to burn, and goes out below
	BLAST = 0.7, -- seconds until it needs all of that, first the explosion ignites everything
	LIFT = 30, -- how hard hot air rises
	SHINE = 0.9, -- heat lost by glowing, a lot when it's hot
	COOLING = 0.15, -- and the rest
	LATE = 1.5, -- seconds, from then on it cools faster and faster, or trapped fire would burn on and on
	LATE_COOLING = 0.6, -- by this much more each second
	WALLS = 0.03, -- heat that each side of a cell loses to a wall
	SWIRL = 0.2, -- mixing by swirls that are smaller than a cell
	-- what it does to things, see AirDamage.lua
	DAMAGE = 1, -- 0 is none at all
	HOLES = 16, -- the most it breaks in one step
	HOLE = 0.35, -- meters, when the push is just enough to break something
	MOST_HOLE = 1.2,
	WOOD = 600, -- how hard it has to push to break wood, the rest is in AIR_STRENGTH
	THICK = 8, -- how many times stronger something is that's a meter thick or more
	WIND = 10, -- how hard objects are blown away. Real air would be about 1
	MOST_BODIES = 100, -- that it blows away in each step
	FASTEST = 40, -- m/s, not faster than that
	LOOK_AGAIN = 8, -- blocks where it looks again for walls that are gone, each step
	BURNS = 0.01, -- how often something that fire touches gets burned
	MOST_BURNS = 6, -- in one step
	HURT = 1.5, -- health the player loses each second in the hottest fire
	-- the looks
	FLASH = 0.7, -- seconds, the explosion starts all bright and has no smoke until then
	SHINING = 3.4, -- brightness of the hottest fire
	SHADES = 0.85, -- how different the brightness of each bit is, for some depth
	FOLDS = 12, -- how many patches of that there are
	VEINS = 0.9, -- how soon dark patches in the fire turn to soot
	SOLID = 0.5, -- how little you can see through fire
	BLACK = 0.015, -- the color of smoke, lower is darker
	SOOT = 0.45, -- how thick smoke is, and how much more with fuel left in it
	RICH = 0.2,
	TURNS = 32, -- different ways to turn a picture
	SMOKE_LIFE = 2.6 -- seconds
}
AIR_BLOCK = 4 -- the used part of the grid grows by this many cells

air = nil -- the explosion that's going on

function airList(size, value)
	local list = {}
	for i=1, size do list[i] = value end
	return list
end

-- Bits that came out next to each other are about as bright (-1 to 1). The air rolls that up in to folds.
function airShade(dir, dist)
	local sin, fold = math.sin, dist * AIR.FOLDS
	local x, y, z = dir[1] * fold, dir[2] * fold, dir[3] * fold
	local shade = (sin(x + 1.7 * sin(y)) + sin(y + 1.7 * sin(z) + 2) + sin(z + 1.7 * sin(x) + 4)) / 1.8
	return math.min(math.max(shade + (math.random() - 0.5) * 0.5, -1), 1)
end

-- Where the middle of the cell with the explosion goes. When the ground or a wall is right next to it, 
-- that has to be where the cell ends. If not, looking for walls skims over it, hits the smallest bump
-- on one side, and it all blows to the other side.
function airMiddle(pos)
	local middle = VecCopy(pos)
	for axis=1, 3 do
		local nearest = AIR.CELL
		for side=-1, 1, 2 do
			local dir = Vec(0, 0, 0)
			dir[axis] = side
			local hit, dist = airRay(pos, dir, nearest)
			if hit and dist > 0 then
				nearest = dist
				middle[axis] = pos[axis] + side * (dist - AIR.CELL / 2)
			end
		end
	end
	return middle
end

function createAir(pos)
	local size = AIR.WIDE * AIR.WIDE * AIR.HIGH
	local mid, midY = (AIR.WIDE + 1) / 2, AIR.BELOW
	local middle = airMiddle(pos)
	air = {
		-- where cell 0, 0, 0 would be. The explosion is in the middle cell.
		x = middle[1] - mid * AIR.CELL, y = middle[2] - midY * AIR.CELL, z = middle[3] - mid * AIR.CELL, 
		time = 0, ahead = 0, steps = 0, took = 0, 
		-- speed through the low side of each cell (of the whole side, also when a part is closed), 
		-- and in the middle of it
		u = airList(size, 0), v = airList(size, 0), w = airList(size, 0), 
		midU = airList(size, 0), midV = airList(size, 0), midW = airList(size, 0), 
		pressure = airList(size, 0), heat = airList(size, 0), oxygen = airList(size, 1), 
		-- how much of the low sides is open, all of what's open around it, and one divided by that
		openX = airList(size, 1), openY = airList(size, 1), openZ = airList(size, 1), 
		share = airList(size, 0), around = airList(size, 6), walls = airList(size, false), 
		swirl = airList(size, 0), growth = airList(size, 0), fuel = airList(size, 0), burnt = airList(size, 0), 
		u2 = airList(size, 0), v2 = airList(size, 0), w2 = airList(size, 0), heat2 = airList(size, 0), oxygen2 = airList(size, 1), 
		bits = {}, blocks = {}, source = {}, 
		-- blocks with walls, and the ones where they changed
		wallBlocks = {}, changed = {}, nextLook = 1, bodies = {}, 
		-- for each row of cells, the part where something happens, and the part that's worked out
		busyFrom = {}, busyTo = {}, from = {}, to = {}, innerFrom = {}, innerTo = {}, 
		-- the part of the grid that's in use, as far to all sides. If not, it would blow to the nearest one.
		x0 = mid - 12, x1 = mid + 12, y0 = midY - 13, y1 = midY + 11, z0 = mid - 12, z1 = mid + 12
	}
	findAirWalls()
	chooseAirRows()

	-- the gas comes out of a small ball
	local radius = 0.6 + 0.05 * AIR.FUEL ^ (1 / 3)
	local reach = radius + 0.7 * AIR.CELL
	local cells = math.ceil(reach / AIR.CELL)
	local total = 0
	for z=-cells, cells do for y=-cells, cells do for x=-cells, cells do
		local offset = Vec(x * AIR.CELL, y * AIR.CELL, z * AIR.CELL)
		local dist = VecLength(offset)
		local way = VecSub(VecAdd(middle, offset), pos)
		local far = VecLength(way)
		if dist < reach and (far < 0.01 or not airRay(pos, VecScale(way, 1 / far), far)) then
			local index = mid + x + (midY + y - 1) * AIR.WIDE + (mid + z - 1) * AIR.WIDE * AIR.HIGH
			-- less where there's less room to go to
			local amount = (1 - (dist / reach) ^ 2) * air.around[index] * (1 + AIR.ROUGH * (math.random() * 2 - 1))
			total = total + amount
			air.source[#air.source + 1] = {index = index, amount = amount}
		end
	end end end
	for i=1, #air.source do air.source[i].amount = air.source[i].amount / total end

	while #air.bits < AIR.BITS do
		local dir = VecNormalize(random_vec(1))
		local dist = radius * math.random() ^ (1 / 3)
		-- not through a wall
		local hit, free = airRay(pos, dir, dist)
		if hit then dist = free * 0.9 end
		air.bits[#air.bits + 1] = {
			x = pos[1] + dir[1] * dist, y = pos[2] + dir[2] * dist, z = pos[3] + dir[3] * dist, 
			vx = 0, vy = 0, vz = 0, 
			start = AIR.RELEASE * #air.bits / AIR.BITS, 
			fuel = 1, heat = 1, age = 0, 
			picture = math.random(VALUES.SPRITES), size = 0.8 + 0.45 * math.random(), 
			turn = math.random(AIR.TURNS), shade = airShade(dir, dist / radius)
		}
	end
end

-- Debris is too small to stop the air
function airRay(pos, dir, dist)
	QueryRequire("physical large")
	return QueryRaycast(pos, dir, dist)
end

function airNear(pos, dist)
	QueryRequire("physical large")
	return QueryClosestPoint(pos, dist)
end

-- Looks how open it is between cells, for the blocks that weren't in use before. 
function findAirWalls()
	local a = air
	local wide, layer, block = AIR.WIDE, AIR.WIDE * AIR.HIGH, AIR_BLOCK
	for bz=a.z0, a.z1, block do for by=a.y0, a.y1, block do for bx=a.x0, a.x1, block do
		local key = bx + (by - 1) * wide + (bz - 1) * layer
		if a.blocks[key] == nil then
			a.blocks[key] = {x = bx, y = by, z = bz}
			findBlockWalls(a.blocks[key])
			if a.blocks[key].touching then a.wallBlocks[#a.wallBlocks + 1] = a.blocks[key] end
		end
	end end end
	shareAir(a.x0 + 1, a.x1 - 1, a.y0 + 1, a.y1 - 1, a.z0 + 1, a.z1 - 1)
end

function findBlockWalls(at)
	local a = air
	local min = math.min
	local cell, wide, layer, block = AIR.CELL, AIR.WIDE, AIR.WIDE * AIR.HIGH, AIR_BLOCK
	local openX, openY, openZ, walls = a.openX, a.openY, a.openZ, a.walls
	local dirX, dirY, dirZ = Vec(1, 0, 0), Vec(0, 1, 0), Vec(0, 0, 1)
	local middle = Vec(a.x + (at.x + 1) * cell, a.y + (at.y + 1) * cell, a.z + (at.z + 1) * cell)
	-- most of them are nowhere near a wall
	local near = airNear(middle, 6.5 * cell)
	local touched = at.touching
	at.touching = near and airNear(middle, 4.4 * cell)
	if not near and not at.near then return end
	at.near = near
	for z=at.z, min(at.z + block - 1, wide) do for y=at.y, min(at.y + block - 1, AIR.HIGH) do for x=at.x, min(at.x + block - 1, wide) do
		local i = x + (y - 1) * wide + (z - 1) * layer
		walls[i] = near
		if at.touching then
			local px, py, pz = a.x + x * cell, a.y + y * cell, a.z + z * cell
			local countX, countY, countZ = 0, 0, 0
			for k=0, 3 do
				local p, q = (k % 2 - 0.5) * cell / 2, (math.floor(k / 2) - 0.5) * cell / 2
				if not airRay(Vec(px - cell, py + p, pz + q), dirX, cell) then countX = countX + 0.25 end
				if not airRay(Vec(px + p, py - cell, pz + q), dirY, cell) then countY = countY + 0.25 end
				if not airRay(Vec(px + p, py + q, pz - cell), dirZ, cell) then countZ = countZ + 0.25 end
			end
			openX[i], openY[i], openZ[i] = countX, countY, countZ
		elseif touched then
			openX[i], openY[i], openZ[i] = 1, 1, 1
		end
	end end end
end

-- how much of what's around each cell is open
function shareAir(x0, x1, y0, y1, z0, z1)
	local a = air
	local wide, layer = AIR.WIDE, AIR.WIDE * AIR.HIGH
	local openX, openY, openZ = a.openX, a.openY, a.openZ
	local squeeze = (AIR.CELL / (AIR.STIFFNESS * AIR.STEP)) ^ 2
	for z=z0, z1 do for y=y0, y1 do
		local row = (y - 1) * wide + (z - 1) * layer
		for i=row + x0, row + x1 do
			local open = openX[i] + openX[i + 1] + openY[i] + openY[i + wide] + openZ[i] + openZ[i + layer]
			a.around[i] = open
			a.share[i] = open > 0 and 1 / (open + squeeze) or 0
		end
	end end
end

-- One step of everything
function stepAir()
	local a = air
	local step = AIR.STEP
	burnAir(step)
	pushAir(step)
	if not harmless then damageTick(step) end
	stirAir(step)
	moveAirBits(step)
	carryAir(step)
	a.steps = a.steps + 1
	a.time = a.time + step
	-- more room, before the fire gets to the edge
	local block, more = AIR_BLOCK, false
	if a.lowX < a.x0 + 3 and a.x0 > block then a.x0, more = a.x0 - block, true end
	if a.lowY < a.y0 + 3 and a.y0 > block then a.y0, more = a.y0 - block, true end
	if a.lowZ < a.z0 + 3 and a.z0 > block then a.z0, more = a.z0 - block, true end
	if a.highX > a.x1 - 3 and a.x1 <= AIR.WIDE - block then a.x1, more = a.x1 + block, true end
	if a.highY > a.y1 - 3 and a.y1 <= AIR.HIGH - block then a.y1, more = a.y1 + block, true end
	if a.highZ > a.z1 - 3 and a.z1 <= AIR.WIDE - block then a.z1, more = a.z1 + block, true end
	if more then findAirWalls() end
	chooseAirRows()
end

-- Most of the air does nothing. For each row, finds the part around where something happens, and 
-- forgets about the rest: that's air at rest.
function chooseAirRows()
	local a = air
	local min, max = math.min, math.max
	local wide, high, layer, margin = AIR.WIDE, AIR.HIGH, AIR.WIDE * AIR.HIGH, AIR.MARGIN
	local x0, x1, y0, y1, z0, z1 = a.x0, a.x1, a.y0, a.y1, a.z0, a.z1
	local from, to = a.busyFrom, a.busyTo
	-- the explosion itself
	if a.time < AIR.RELEASE then
		local mid, midY, size = (wide + 1) / 2, AIR.BELOW, 3
		for z=mid - size, mid + size do for y=midY - size, midY + size do
			local n = (z - 1) * high + y
			from[n], to[n] = min(from[n] or wide, mid - size), max(to[n] or 0, mid + size)
		end end
	end
	-- wider to all sides, first in one direction and then in the other
	for direction=1, 2 do
		local skip = direction == 1 and 1 or high
		local newFrom, newTo = {}, {}
		for z=z0, z1 do for y=y0, y1 do
			local n = (z - 1) * high + y
			local at, first, last = y, y0, y1
			if direction == 2 then at, first, last = z, z0, z1 end
			local low, top = wide, 0
			for k=max(-margin, first - at), min(margin, last - at) do
				local other = n + k * skip
				if from[other] ~= nil then low, top = min(low, from[other]), max(top, to[other]) end
			end
			if top > 0 then newFrom[n], newTo[n] = low, top end
		end end
		from, to = newFrom, newTo
	end
	for z=z0, z1 do for y=y0, y1 do
		local n, row = (z - 1) * high + y, (y - 1) * wide + (z - 1) * layer
		if from[n] == nil then
			from[n], to[n] = 1, 0
		else
			from[n], to[n] = max(from[n] - margin, x0), min(to[n] + margin, x1)
		end
		for x=a.from[n] or 1, a.to[n] or 0 do
			if x < from[n] or x > to[n] then
				local i = row + x
				a.u[i], a.v[i], a.w[i], a.u2[i], a.v2[i], a.w2[i], a.midU[i], a.midV[i], a.midW[i] = 0, 0, 0, 0, 0, 0, 0, 0, 0
				a.pressure[i], a.heat[i], a.heat2[i], a.growth[i], a.swirl[i], a.oxygen2[i] = 0, 0, 0, 0, 0, a.oxygen[i]
			end
		end
	end end
	a.from, a.to = from, to
	a.cells = 0
	-- the cells that have a neighbor on all sides
	for z=z0, z1 do for y=y0, y1 do
		local n = (z - 1) * high + y
		a.cells = a.cells + max(to[n] - from[n] + 1, 0)
		if z == z0 or z == z1 or y == y0 or y == y1 then
			a.innerFrom[n], a.innerTo[n] = 1, 0
		else
			a.innerFrom[n] = max(from[n] + 1, from[n - 1], from[n + 1], from[n - high], from[n + high])
			a.innerTo[n] = min(to[n] - 1, to[n - 1], to[n + 1], to[n - high], to[n + high])
		end
	end end
	a.busyFrom, a.busyTo = {}, {}
end

-- Fuel burns where it's hot, as far as there's oxygen for it. 
function burnAir(step)
	local a = air
	local exp = math.exp
	local cell, wide, high, layer = AIR.CELL, AIR.WIDE, AIR.HIGH, AIR.WIDE * AIR.HIGH
	local from, to, innerFrom, innerTo = a.from, a.to, a.innerFrom, a.innerTo
	local heat, oxygen, fuel, burnt, growth = a.heat, a.oxygen, a.fuel, a.burnt, a.growth
	local walls, around, toWalls = a.walls, a.around, AIR.WALLS * step
	local volume = cell ^ 3
	local each = AIR.FUEL / AIR.BITS * AIR.OXYGEN / volume -- the oxygen that a whole bit needs
	local bits = a.bits
	for i=1, #bits do
		local index = bits[i].index
		if index ~= nil then fuel[index] = fuel[index] + bits[i].fuel * each end
	end
	local shine, cooling, ignite, burn, hottest = AIR.SHINE * step, (AIR.COOLING + AIR.LATE_COOLING * math.max(a.time - AIR.LATE, 0)) * step, AIR.IGNITE * math.min(a.time / AIR.BLAST, 1), AIR.BURN * step, AIR.HEAT
	for z=a.z0, a.z1 do for y=a.y0, a.y1 do
		local row, n = (y - 1) * wide + (z - 1) * layer, (z - 1) * high + y
		for i=row + from[n], row + to[n] do
			local now = heat[i]
			if now > 0.001 then
				local loss = (shine * now * now + cooling) * now
				if walls[i] then loss = loss + toWalls * (6 - around[i]) * now end
				local need, gain = fuel[i], 0
				if need > 0 and now > ignite then
					local use = need
					if oxygen[i] < use then use = oxygen[i] end
					local hot = (now - ignite) * 5
					if hot > 1 then hot = 1 end
					use = use * (1 - exp(-burn * hot))
					oxygen[i] = oxygen[i] - use
					burnt[i] = use / need
					gain = use * hottest
				end
				gain = gain - loss
				heat[i] = now + gain
				-- hot air needs more room
				growth[i] = gain / ((1 + now) * step)
			else
				growth[i] = 0
			end
			fuel[i] = 0
		end
	end end
	for i=1, #bits do
		local bit = bits[i]
		if bit.index ~= nil then bit.fuel = bit.fuel * (1 - burnt[bit.index]) end
	end
	for i=1, #bits do 
		if bits[i].index ~= nil then burnt[bits[i].index] = 0 end
	end
	-- the explosion itself: a lot of hot gas out of a small place
	if a.time + step / 2 < AIR.RELEASE then
		local rate = AIR.FUEL * AIR.GAS / (AIR.RELEASE * volume)
		for s=1, #a.source do
			local i, gas = a.source[s].index, a.source[s].amount * rate
			local part = 1 - exp(-gas * step)
			growth[i] = growth[i] + gas
			heat[i] = heat[i] + (1 - heat[i]) * part
			oxygen[i] = oxygen[i] * (1 - part)
		end
	end
end

-- Hot air rises. What's squeezed pushes in all directions, as far as the walls let it.
function pushAir(step)
	local a = air
	local max = math.max
	local cell, wide, high, layer = AIR.CELL, AIR.WIDE, AIR.HIGH, AIR.WIDE * AIR.HIGH
	local from, to, innerFrom, innerTo = a.from, a.to, a.innerFrom, a.innerTo
	local u, v, w, pressure, heat, growth = a.u, a.v, a.w, a.pressure, a.heat, a.growth
	local openX, openY, openZ, share, walls = a.openX, a.openY, a.openZ, a.share, a.walls
	local x0, x1, y0, y1, z0, z1 = a.x0 + 1, a.x1 - 1, a.y0 + 1, a.y1 - 1, a.z0 + 1, a.z1 - 1
	local lift = AIR.LIFT * step / 2
	for z=z0, z1 do for y=y0, y1 + 1 do
		local row, n = (y - 1) * wide + (z - 1) * layer, (z - 1) * high + y
		for i=row + from[n], row + to[n] do
			local hot = heat[i] + heat[i - wide]
			if hot > 0.001 then v[i] = v[i] + lift * hot end
		end
	end end

	local squeeze = (cell / (AIR.STIFFNESS * step)) ^ 2
	local scale = cell / step
	local target = growth -- it's not needed after this
	for z=z0, z1 do for y=y0, y1 do
		local row, n = (y - 1) * wide + (z - 1) * layer, (z - 1) * high + y
		for i=row + innerFrom[n], row + innerTo[n] do
			local out = u[i + 1] - u[i] + v[i + wide] - v[i] + w[i + layer] - w[i]
			target[i] = (out - growth[i] * cell) * scale - squeeze * pressure[i]
		end
	end end
	for round=1, AIR.ROUNDS * 2 do
		for z=z0, z1 do for y=y0, y1 do
			local row, n = (y - 1) * wide + (z - 1) * layer, (z - 1) * high + y
			-- half of them each time, like the squares of a chessboard
			for i=row + innerFrom[n] + (innerFrom[n] + y + z + round) % 2, row + innerTo[n], 2 do
				local now = pressure[i]
				if walls[i] then
					pressure[i] = now + 1.6 * ((openX[i] * pressure[i - 1] + openX[i + 1] * pressure[i + 1] + openY[i] * pressure[i - wide] + openY[i + wide] * pressure[i + wide]
						+ openZ[i] * pressure[i - layer] + openZ[i + layer] * pressure[i + layer] - target[i]) * share[i] - now)
				else
					pressure[i] = now + 1.6 * ((pressure[i - 1] + pressure[i + 1] + pressure[i - wide] + pressure[i + wide] + pressure[i - layer] + pressure[i + layer] - target[i]) * share[i] - now)
				end
			end
		end end
	end
	local push = step / cell
	for z=z0, z1 + 1 do for y=y0, y1 + 1 do
		local row, n = (y - 1) * wide + (z - 1) * layer, (z - 1) * high + y
		for i=row + max(from[n], x0), row + to[n] do
			local here = pressure[i]
			if walls[i] then
				u[i] = openX[i] > 0 and u[i] - push * openX[i] * (here - pressure[i - 1]) or 0
				v[i] = openY[i] > 0 and v[i] - push * openY[i] * (here - pressure[i - wide]) or 0
				w[i] = openZ[i] > 0 and w[i] - push * openZ[i] * (here - pressure[i - layer]) or 0
			else
				u[i] = u[i] - push * (here - pressure[i - 1])
				v[i] = v[i] - push * (here - pressure[i - wide])
				w[i] = w[i] - push * (here - pressure[i - layer])
			end
		end
	end end
end

-- Where fast air rubs against slow air there are swirls, that mix it.
function stirAir(step)
	local a = air
	local sqrt, abs, still = math.sqrt, math.abs, AIR.STILL
	local busy, busyFrom, busyTo = AIR.BUSY ^ 2, a.busyFrom, a.busyTo
	local cell, wide, high, layer = AIR.CELL, AIR.WIDE, AIR.HIGH, AIR.WIDE * AIR.HIGH
	local from, to, innerFrom, innerTo = a.from, a.to, a.innerFrom, a.innerTo
	local u, v, w, heat, oxygen = a.u, a.v, a.w, a.heat, a.oxygen
	local u2, v2, w2, heat2, oxygen2 = a.u2, a.v2, a.w2, a.heat2, a.oxygen2
	local midU, midV, midW, swirl = a.midU, a.midV, a.midW, a.swirl
	local openX, openY, openZ, walls = a.openX, a.openY, a.openZ, a.walls
	local lowX, lowY, lowZ, highX, highY, highZ = 1e9, 1e9, 1e9, 0, 0, 0
	for z=a.z0, a.z1 do for y=a.y0, a.y1 do
		local row, n = (y - 1) * wide + (z - 1) * layer, (z - 1) * high + y
		local first, last = nil, nil
		for i=row + from[n], row + to[n] do
			local x, y, z = u[i], v[i], w[i]
			if i < row + a.x1 then x = (x + u[i + 1]) / 2 end
			if v[i + wide] then y = (y + v[i + wide]) / 2 end
			if w[i + layer] then z = (z + w[i + layer]) / 2 end
			midU[i], midV[i], midW[i] = x, y, z
			if heat[i] > 0.03 or x * x + y * y + z * z > busy then
				first = first or i
				last = i
			end
		end
		if first then
			busyFrom[n], busyTo[n] = first - row, last - row
			if first - row < lowX then lowX = first - row end
			if last - row > highX then highX = last - row end
			if y < lowY then lowY = y end
			if y > highY then highY = y end
			if z < lowZ then lowZ = z end
			highZ = z
		end
	end end
	a.lowX, a.lowY, a.lowZ, a.highX, a.highY, a.highZ = lowX, lowY, lowZ, highX, highY, highZ

	-- as the part that's mixed with each neighbor
	local strength, most = AIR.SWIRL ^ 2 * step / (2 * cell), 0.12
	local x0, x1, y0, y1, z0, z1 = a.x0 + 1, a.x1 - 1, a.y0 + 1, a.y1 - 1, a.z0 + 1, a.z1 - 1
	for z=z0, z1 do for y=y0, y1 do
		local row, n = (y - 1) * wide + (z - 1) * layer, (z - 1) * high + y
		for i=row + innerFrom[n], row + innerTo[n] do
			if heat[i] < 0.01 and abs(midU[i]) + abs(midV[i]) + abs(midW[i]) < still then
				swirl[i] = 0
			else
				local l, r, d, t, b, f = i - 1, i + 1, i - wide, i + wide, i - layer, i + layer
				if walls[i] then
					if openX[i] == 0 then l = i end
					if openX[r] == 0 then r = i end
					if openY[i] == 0 then d = i end
					if openY[t] == 0 then t = i end
					if openZ[i] == 0 then b = i end
					if openZ[f] == 0 then f = i end
				end
				local xy = midU[t] - midU[d] + midV[r] - midV[l]
				local xz = midU[f] - midU[b] + midW[r] - midW[l]
				local yz = midV[f] - midV[b] + midW[t] - midW[d]
				local mix = strength * sqrt(xy * xy + xz * xz + yz * yz)
				swirl[i] = mix < most and mix or most
			end
		end
	end end
	for z=a.z0, a.z1 do for y=a.y0, a.y1 do
		local row, n = (y - 1) * wide + (z - 1) * layer, (z - 1) * high + y
		local edge = z < z0 or z > z1 or y < y0 or y > y1
		for i=row + from[n], row + to[n] do
			local here = swirl[i]
			if edge or here < 0.002 or i < row + innerFrom[n] or i > row + innerTo[n] then
				u2[i], v2[i], w2[i], heat2[i], oxygen2[i] = u[i], v[i], w[i], heat[i], oxygen[i]
			else
				local l, r, d, t, b, f = i - 1, i + 1, i - wide, i + wide, i - layer, i + layer
				local ml, mr, md, mt, mb, mf = (here + swirl[l]) / 2, (here + swirl[r]) / 2, (here + swirl[d]) / 2, (here + swirl[t]) / 2, (here + swirl[b]) / 2, (here + swirl[f]) / 2
				if walls[i] then
					ml, mr, md, mt, mb, mf = ml * openX[i], mr * openX[r], md * openY[i], mt * openY[t], mb * openZ[i], mf * openZ[f]
				end
				local rest = 1 - ml - mr - md - mt - mb - mf
				u2[i] = u[i] * rest + u[l] * ml + u[r] * mr + u[d] * md + u[t] * mt + u[b] * mb + u[f] * mf
				v2[i] = v[i] * rest + v[l] * ml + v[r] * mr + v[d] * md + v[t] * mt + v[b] * mb + v[f] * mf
				w2[i] = w[i] * rest + w[l] * ml + w[r] * mr + w[d] * md + w[t] * mt + w[b] * mb + w[f] * mf
				heat2[i] = heat[i] * rest + heat[l] * ml + heat[r] * mr + heat[d] * md + heat[t] * mt + heat[b] * mb + heat[f] * mf
				oxygen2[i] = oxygen[i] * rest + oxygen[l] * ml + oxygen[r] * mr + oxygen[d] * md + oxygen[t] * mt + oxygen[b] * mb + oxygen[f] * mf
			end
		end
	end end
	swapAir()
end

function swapAir()
	local a = air
	a.u, a.u2, a.v, a.v2, a.w, a.w2 = a.u2, a.u, a.v2, a.v, a.w2, a.w
	a.heat, a.heat2, a.oxygen, a.oxygen2 = a.heat2, a.heat, a.oxygen2, a.oxygen
end

-- The air takes everything along: itself, heat and oxygen. Looks for each cell where the air that's 
-- there now came from. It can't have come through a wall.
function carryAir(step)
	local a = air
	local floor, abs, min, max = math.floor, math.abs, math.min, math.max
	local wide, high, layer = AIR.WIDE, AIR.HIGH, AIR.WIDE * AIR.HIGH
	local from, to = a.from, a.to
	local u, v, w, heat, oxygen = a.u, a.v, a.w, a.heat, a.oxygen
	local u2, v2, w2, heat2, oxygen2 = a.u2, a.v2, a.w2, a.heat2, a.oxygen2
	local midU, midV, midW = a.midU, a.midV, a.midW
	local openX, openY, openZ, walls = a.openX, a.openY, a.openZ, a.walls
	local x0, x1, y0, y1, z0, z1 = a.x0, a.x1, a.y0, a.y1, a.z0, a.z1
	local scale = -step / AIR.CELL
	local still = AIR.STILL * step / AIR.CELL
	for z=z0, z1 do for y=y0, y1 do
		local row = (y - 1) * wide + (z - 1) * layer
		for x=from[(z - 1) * high + y], to[(z - 1) * high + y] do
			local i = row + x
			local fx, fy, fz = midU[i] * scale, midV[i] * scale, midW[i] * scale
			local moved = abs(fx) + abs(fy) + abs(fz)
			-- most of the air just sits there
			if moved < 0.005 or moved < still and heat[i] < 0.01 then
				u2[i], v2[i], w2[i], heat2[i], oxygen2[i] = 0, 0, 0, heat[i], oxygen[i]
			else
				local j, nx, ny, nz = i, 1, wide, layer
				if walls[i] then
					-- one cell at a time, to not miss a wall
					local at = x
					while fx < -0.5 do if at > x0 and openX[j] > 0 then j, at, fx = j - 1, at - 1, fx + 1 else fx = 0 end end
					while fx > 0.5 do if at < x1 and openX[j + 1] > 0 then j, at, fx = j + 1, at + 1, fx - 1 else fx = 0 end end
					local atY = y
					while fy < -0.5 do if atY > y0 and openY[j] > 0 then j, atY, fy = j - wide, atY - 1, fy + 1 else fy = 0 end end
					while fy > 0.5 do if atY < y1 and openY[j + wide] > 0 then j, atY, fy = j + wide, atY + 1, fy - 1 else fy = 0 end end
					local atZ = z
					while fz < -0.5 do if atZ > z0 and openZ[j] > 0 then j, atZ, fz = j - layer, atZ - 1, fz + 1 else fz = 0 end end
					while fz > 0.5 do if atZ < z1 and openZ[j + layer] > 0 then j, atZ, fz = j + layer, atZ + 1, fz - 1 else fz = 0 end end
					if fx < 0 then
						if at > x0 and openX[j] > 0 then fx, nx = -fx, -1 else fx, nx = 0, 0 end
					elseif at == x1 or openX[j + 1] == 0 then fx, nx = 0, 0 end
					if fy < 0 then
						if atY > y0 and openY[j] > 0 then fy, ny = -fy, -wide else fy, ny = 0, 0 end
					elseif atY == y1 or openY[j + wide] == 0 then fy, ny = 0, 0 end
					if fz < 0 then
						if atZ > z0 and openZ[j] > 0 then fz, nz = -fz, -layer else fz, nz = 0, 0 end
					elseif atZ == z1 or openZ[j + layer] == 0 then fz, nz = 0, 0 end
				else
					fx, fy, fz = fx + x, fy + y, fz + z
					if fx < x0 then fx = x0 elseif fx > x1 - 0.001 then fx = x1 - 0.001 end
					if fy < y0 then fy = y0 elseif fy > y1 - 0.001 then fy = y1 - 0.001 end
					if fz < z0 then fz = z0 elseif fz > z1 - 0.001 then fz = z1 - 0.001 end
					local cx, cy, cz = floor(fx), floor(fy), floor(fz)
					j = cx + (cy - 1) * wide + (cz - 1) * layer
					fx, fy, fz = fx - cx, fy - cy, fz - cz
				end
				local x1y0, x0y1, x1y1 = fx * (1 - fy), (1 - fx) * fy, fx * fy
				local x0y0, back = (1 - fx) * (1 - fy), 1 - fz
				local a0, a1, a2, a3 = x0y0 * back, x1y0 * back, x0y1 * back, x1y1 * back
				local b0, b1, b2, b3 = x0y0 * fz, x1y0 * fz, x0y1 * fz, x1y1 * fz
				local j1, j2, j3, k = j + nx, j + ny, j + nx + ny, j + nz
				local k1, k2, k3 = k + nx, k + ny, k + nx + ny
				u2[i] = midU[j] * a0 + midU[j1] * a1 + midU[j2] * a2 + midU[j3] * a3 + midU[k] * b0 + midU[k1] * b1 + midU[k2] * b2 + midU[k3] * b3 - midU[i]
				v2[i] = midV[j] * a0 + midV[j1] * a1 + midV[j2] * a2 + midV[j3] * a3 + midV[k] * b0 + midV[k1] * b1 + midV[k2] * b2 + midV[k3] * b3 - midV[i]
				w2[i] = midW[j] * a0 + midW[j1] * a1 + midW[j2] * a2 + midW[j3] * a3 + midW[k] * b0 + midW[k1] * b1 + midW[k2] * b2 + midW[k3] * b3 - midW[i]
				heat2[i] = heat[j] * a0 + heat[j1] * a1 + heat[j2] * a2 + heat[j3] * a3 + heat[k] * b0 + heat[k1] * b1 + heat[k2] * b2 + heat[k3] * b3
				oxygen2[i] = oxygen[j] * a0 + oxygen[j1] * a1 + oxygen[j2] * a2 + oxygen[j3] * a3 + oxygen[k] * b0 + oxygen[k1] * b1 + oxygen[k2] * b2 + oxygen[k3] * b3
			end
		end
	end end
	local limit, calm = AIR.EDGE, 1 - AIR.CALM * max(a.time - AIR.LATE, 0) * step
	-- the speeds were for the middle of the cells, what's stored is for the sides
	for z=z1, z0 + 1, -1 do for y=y1, y0 + 1, -1 do
		local row = (y - 1) * wide + (z - 1) * layer
		for i=row + to[(z - 1) * high + y], row + max(from[(z - 1) * high + y], x0 + 1), -1 do
			local du, dv, dw = u2[i], v2[i], w2[i]
			u2[i] = openX[i] > 0 and (u[i] + (du + u2[i - 1]) / 2) * calm or 0
			v2[i] = openY[i] > 0 and (v[i] + (dv + v2[i - wide]) / 2) * calm or 0
			w2[i] = openZ[i] > 0 and (w[i] + (dw + w2[i - layer]) / 2) * calm or 0
		end
	end end
	for z=z0, z1 do for y=y0, y1 do
		local row = (y - 1) * wide + (z - 1) * layer
		for i=row + x0, (z == z0 or y == y0) and row + x1 or row + x0 do u2[i], v2[i], w2[i] = 0, 0, 0 end
	end end
	-- not too fast at the edges, there's no air behind them to hold it back
	for z=z0, z1 do for y=y0, y1 do
		local row = (y - 1) * wide + (z - 1) * layer
		local skip = 1
		if z > z0 + 1 and z < z1 - 1 and y > y0 + 1 and y < y1 - 1 then skip = x1 - x0 - 1 end
		for first=row + x0, row + x0 + (skip > 1 and 1 or 0) do
			for i=first, row + x1, skip do
				u2[i], v2[i], w2[i] = max(min(u2[i], limit), -limit), max(min(v2[i], limit), -limit), max(min(w2[i], limit), -limit)
			end
		end
	end end
	swapAir()
end

-- What the air is like in a place: speed and heat. Walls don't count.
function sampleAir(x, y, z)
	local a = air
	local floor = math.floor
	local wide, layer = AIR.WIDE, AIR.WIDE * AIR.HIGH
	local midU, midV, midW, heat, share = a.midU, a.midV, a.midW, a.heat, a.share
	-- fast ones look further than there is
	x = math.min(math.max(x, a.x0), a.x1 - 0.001)
	y = math.min(math.max(y, a.y0), a.y1 - 0.001)
	z = math.min(math.max(z, a.z0), a.z1 - 0.001)
	local cx, cy, cz = floor(x), floor(y), floor(z)
	local fx, fy, fz = x - cx, y - cy, z - cz
	local j = cx + (cy - 1) * wide + (cz - 1) * layer
	local k, back = j + layer, 1 - fz
	local a0, a1, a2, a3 = (1 - fx) * (1 - fy), fx * (1 - fy), (1 - fx) * fy, fx * fy
	local b0, b1, b2, b3 = a0 * fz, a1 * fz, a2 * fz, a3 * fz
	a0, a1, a2, a3 = a0 * back, a1 * back, a2 * back, a3 * back
	local j1, j2, j3, k1, k2, k3 = j + 1, j + wide, j + wide + 1, k + 1, k + wide, k + wide + 1
	local total = 1
	if a.walls[j] then
		if share[j] == 0 then a0 = 0 end
		if share[j1] == 0 then a1 = 0 end
		if share[j2] == 0 then a2 = 0 end
		if share[j3] == 0 then a3 = 0 end
		if share[k] == 0 then b0 = 0 end
		if share[k1] == 0 then b1 = 0 end
		if share[k2] == 0 then b2 = 0 end
		if share[k3] == 0 then b3 = 0 end
		total = a0 + a1 + a2 + a3 + b0 + b1 + b2 + b3
		if total < 0.001 then return 0, 0, 0, 0 end
	end
	return (midU[j] * a0 + midU[j1] * a1 + midU[j2] * a2 + midU[j3] * a3 + midU[k] * b0 + midU[k1] * b1 + midU[k2] * b2 + midU[k3] * b3) / total, 
		(midV[j] * a0 + midV[j1] * a1 + midV[j2] * a2 + midV[j3] * a3 + midV[k] * b0 + midV[k1] * b1 + midV[k2] * b2 + midV[k3] * b3) / total, 
		(midW[j] * a0 + midW[j1] * a1 + midW[j2] * a2 + midW[j3] * a3 + midW[k] * b0 + midW[k1] * b1 + midW[k2] * b2 + midW[k3] * b3) / total, 
		(heat[j] * a0 + heat[j1] * a1 + heat[j2] * a2 + heat[j3] * a3 + heat[k] * b0 + heat[k1] * b1 + heat[k2] * b2 + heat[k3] * b3) / total
end

-- The bits of fuel go where the air goes. When the fuel is gone they're still there as smoke.
function moveAirBits(step)
	local a = air
	local sqrt, random, floor, min = math.sqrt, math.random, math.floor, math.min
	local cell, wide, high, layer = AIR.CELL, AIR.WIDE, AIR.HIGH, AIR.WIDE * AIR.HIGH
	local x0, x1, y0, y1, z0, z1 = a.x0 + 1, a.x1 - 1, a.y0 + 1, a.y1 - 1, a.z0 + 1, a.z1 - 1
	local kept = {}
	for n=1, #a.bits do
		local bit = a.bits[n]
		if bit.start < a.time + step / 2 then
			local fromX, fromY, fromZ = bit.x, bit.y, bit.z
			local left, spreadX, spreadY, spreadZ, parts = step, nil, nil, nil, 0
			while left > 0 do
				local x, y, z = (bit.x - a.x) / cell, (bit.y - a.y) / cell, (bit.z - a.z) / cell
				local time, u, v, w = left, bit.vx * 0.95, bit.vy * 0.95, bit.vz * 0.95
				local n = (floor(z + 0.5) - 1) * high + floor(y + 0.5)
				if x > x0 and x < x1 and y > y0 and y < y1 and z > z0 and z < z1 and x > a.from[n] and x < a.to[n] then
					local i = floor(x + 0.5) + (floor(y + 0.5) - 1) * wide + (floor(z + 0.5) - 1) * layer
					u, v, w = a.midU[i], a.midV[i], a.midW[i]
					-- a cell at a time. Where it's fast here, it doesn't have to be fast further on
					parts = parts + 1
					if parts < 12 then time = min(left, cell / sqrt(u * u + v * v + w * w + 0.01)) end
					local half = time / cell / 2
					u, v, w, bit.heat = sampleAir(x + u * half, y + v * half, z + w * half)
					if spreadX == nil then
						local spread = sqrt(6 * a.swirl[i]) * cell / step
						spreadX, spreadY, spreadZ = spread * (random() * 2 - 1), spread * (random() * 2 - 1), spread * (random() * 2 - 1)
					end
					-- it can be faster there than it was here
					if parts < 12 then time = min(time, cell / sqrt(u * u + v * v + w * w + 0.01)) end
					u, v, w = u + spreadX, v + spreadY, w + spreadZ
					if a.walls[i] then
						-- only when there's something in this cell or the one it goes to
						local go = time / cell
						local to = floor(x + u * go + 0.5) + (floor(y + v * go + 0.5) - 1) * wide + (floor(z + w * go + 0.5) - 1) * layer
						if a.around[i] < 6 or a.around[to] ~= 6 then u, v, w = slideAirBit(bit, u, v, w, time) end
					end
				else
					-- out in the air that's at rest, all it can do is slow down
					bit.heat = bit.heat * 0.9
					local i = floor(x + 0.5) + (floor(y + 0.5) - 1) * wide + (floor(z + 0.5) - 1) * layer
					if a.walls[i] then u, v, w = slideAirBit(bit, u, v, w, time) end
				end
				bit.x, bit.y, bit.z = bit.x + u * time, bit.y + v * time, bit.z + w * time
				left = left - time
			end
			bit.vx, bit.vy, bit.vz = (bit.x - fromX) / step, (bit.y - fromY) / step, (bit.z - fromZ) / step
			local x, y, z = floor((bit.x - a.x) / cell + 0.5), floor((bit.y - a.y) / cell + 0.5), floor((bit.z - a.z) / cell + 0.5)
			bit.index = nil
			if x >= a.x0 and x <= a.x1 and y >= a.y0 and y <= a.y1 and z >= a.z0 and z <= a.z1 then
				bit.index = x + (y - 1) * wide + (z - 1) * layer
			end
			if bit.heat < 0.2 and a.time > AIR.FLASH then bit.age = bit.age + step end
		end
		if bit.age < AIR.SMOKE_LIFE then kept[#kept + 1] = bit end
	end
	a.bits = kept
end

-- Along a wall, instead of through it. It glances off a little, otherwise it stays behind every bump.
function slideAirBit(bit, u, v, w, step)
	local pos = Vec(bit.x, bit.y, bit.z)
	for try=1, 4 do
		local speed = math.sqrt(u * u + v * v + w * w)
		if speed < 0.01 then return 0, 0, 0 end
		local dir = Vec(u / speed, v / speed, w / speed)
		local hit, dist, normal = airRay(pos, dir, speed * step + 0.05)
		-- when it's inside of something already, let it out
		if not hit or dist == 0 then return u, v, w end
		if not harmless and bit.heat > 0.4 and math.random() < AIR.BURNS then burnSurface(VecAdd(pos, VecScale(dir, dist))) end
		local into = (u * normal[1] + v * normal[2] + w * normal[3]) * 1.3
		u, v, w = u - normal[1] * into, v - normal[2] * into, w - normal[3] * into
	end
	return 0, 0, 0
end

-- Works out the air when it's time for it. When that takes too long everything gets slower, it 
-- never leaves something out.
function airTick(dt)
	if air == nil then return end
	air.took = air.took + 1 / math.max(GetFps(), 0.1)
	air.ahead = air.ahead + dt
	if air.ahead >= AIR.STEP then
		stepAir()
		air.ahead = math.min(air.ahead - AIR.STEP, AIR.STEP)
	end
	drawAir()
	if #air.bits < AIR.BITS * 0.01 then air = nil end -- the last few aren't worth it
end

-- How bright it is only depends on how hot the air is.
function drawAir()
	local a = air
	local min, max, floor = math.min, math.max, math.floor
	local camera = GetCameraTransform()
	local eye = camera.pos
	local right = TransformToParentVec(camera, Vec(1, 0, 0))
	local up = TransformToParentVec(camera, Vec(0, 1, 0))
	local back = TransformToParentVec(camera, Vec(0, 0, 1))
	local ahead = a.ahead - AIR.STEP -- from where it was the step before, to where it is
	local now = a.time + ahead
	local count = VALUES.SPRITE_LAYERS
	local nearest, furthest = 1e9, 0
	local bits = a.bits
	for i=1, #bits do
		local bit = bits[i]
		local depth = -((bit.x + bit.vx * ahead - eye[1]) * back[1] + (bit.y + bit.vy * ahead - eye[2]) * back[2] + (bit.z + bit.vz * ahead - eye[3]) * back[3])
		bit.depth = depth
		if depth > 0 then nearest, furthest = min(nearest, depth), max(furthest, depth) end
	end
	-- from back to front
	local layers = {}
	local scale = (count - 1) / max(furthest - nearest, 0.01)
	for i=1, #bits do
		local bit = bits[i]
		if bit.depth > 0 and bit.start < now then
			local index = floor((furthest - bit.depth) * scale) + 1
			local list = layers[index]
			if list == nil then
				list = {}
				layers[index] = list
			end
			list[#list + 1] = bit
		end
	end
	local turns = {}
	for i=1, AIR.TURNS do
		local tx, ty = math.cos(i / AIR.TURNS * math.pi * 2), math.sin(i / AIR.TURNS * math.pi * 2)
		turns[i] = QuatAlignXZ(Vec(right[1] * tx + up[1] * ty, right[2] * tx + up[2] * ty, right[3] * tx + up[3] * ty), back)
	end
	local pos = Vec()
	local place = Transform(pos, turns[1])
	pos = place.pos
	local fires, smokes = puffSprites[PUFF_FIRE], puffSprites[PUFF_SMOKE]
	local flash = min(max(1.3 * (1 - now / AIR.FLASH), 0), 1)
	local cells, lights = {}, {}
	for l=1, count do
		local list = layers[l]
		for i=1, list and #list or 0 do
			local bit = list[i]
			local x, y, z = bit.x + bit.vx * ahead, bit.y + bit.vy * ahead, bit.z + bit.vz * ahead
			-- the dark patches turn to soot first, that makes black veins in the fire
			local hot = min(max((bit.heat - 0.14) / 0.62 + min(bit.shade, 0) * AIR.VEINS, flash), 1)
			local born = min((now - bit.start) / 0.06, 1)
			local size, alpha, r, g, b, picture
			if hot > 0.12 then
				local bright = hot ^ 2.4 * AIR.SHINING * (1 + AIR.SHADES * bit.shade)
				size, alpha = 1.7 + 1.1 * (1 - hot), AIR.SOLID
				r, g, b = bright * (0.75 + 0.25 * hot) + 0.12, bright * (0.16 + 0.36 * hot), bright * (0.02 + 0.13 * hot * hot)
				picture = fires[bit.picture]
				local key = floor(x / 5) + floor(y / 5) * 1000 + floor(z / 5) * 1000000
				local light = cells[key]
				if light == nil then
					light = {x = 0, y = 0, z = 0, count = 0, power = 0}
					cells[key] = light
					lights[#lights + 1] = light
				end
				light.x, light.y, light.z, light.count, light.power = light.x + x, light.y + y, light.z + z, light.count + 1, light.power + hot * hot
			else
				-- fuel that couldn't burn makes it thicker
				size, alpha = 2.5 + 1.1 * bit.age, (AIR.SOOT + AIR.RICH * bit.fuel) * (1 - bit.age / AIR.SMOKE_LIFE)
				r, g, b = AIR.BLACK, AIR.BLACK, AIR.BLACK
				picture = smokes[bit.picture]
			end
			size = size * bit.size
			-- one that's right in front of the eyes would hide everything
			alpha = alpha * born * min(bit.depth / (size * 2), 1)
			if alpha > 0.01 then
				pos[1], pos[2], pos[3], place.rot = x, y, z, turns[bit.turn]
				DrawSprite(picture, place, size, size, r, g, b, alpha, true, false, false)
			end
		end
	end
	local power = TOOL.sparkLightIntensity.value * (VALUES.LIGHT_SPARKS / AIR.BITS) ^ 0.75
	for i=1, #lights do
		local light = lights[i]
		PointLight(Vec(light.x / light.count, light.y / light.count, light.z / light.count), 1, 0.45, 0.12, power * light.power)
	end
end

-- how much there is to work out, to see if it gets better
function airWork()
	if air == nil then return "" end
	local a = air
	return string.format("%.1f fps, %.0f ms per step     %.2f s     %d cells     %d bits", GetFps(), a.took / math.max(a.steps, 1) * 1000, a.time, a.cells, #a.bits)
end
