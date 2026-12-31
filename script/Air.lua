#include "Defs.lua"
#include "Utils.lua"
#include "HSVRGB.lua"
#include "AirDamage.lua"
#include "Vapor.lua"

-- Fire as air that moves. The air around the explosion is a grid of cells that have speed, pressure,
-- heat and oxygen. The fuel is separate: bits of it are carried along by the air, and burn where
-- it's hot and there's oxygen left. Burning heats the air, hot air takes more room and rises. All
-- shapes come from that, nothing in here knows about windows, chimneys or mushrooms.
AIR = {
	CELL = 1, -- meters, larger explosions have larger ones
	WIDE = 49, HIGH = 67, -- the most cells there can be, only the ones around the fire are used
	STILL = 4, -- m/s, slower than that nothing happens to cold air
	BUSY = 9, -- m/s, only the air around what's hot or faster than this is worked out
	MARGIN = 3, -- cells around that
	DRAG = 0, -- how much it slows down each second all the time. With a lot of it air only goes where it's pushed
	SWELL = 0, -- how much hot air keeps expanding, when there's nothing around it to hold it back
	CALM = 0.3, -- how much faster the air slows down each second, after LATE
	EDGE = 20, -- the fastest that air goes there, m/s
	BELOW = 14, -- the most of them that are below the explosion, when the ground is closer that leaves more room above
	STEP = 1 / 30, -- seconds
	ROUNDS = 4, -- of working out the pressure, each step
	STIFFNESS = 60, -- m/s that pressure travels. Real air is a lot stiffer, but needs more rounds
	BITS = 4000, -- how many bits 2000 of fuel is divided in to
	MOST_BITS = 6000, -- when more explodes there's more in each bit
	MOST = 4, -- explosions that each have their own air
	TOGETHER = 12, -- cells, bombs that are closer than this share the same air
	GAS = 0.45, -- cubic meters of hot gas that a unit of fuel starts with
	RELEASE = 0.12, -- seconds until all of that is out
	ROUGH = 0.6, -- how unevenly it comes out
	OXYGEN = 1.6, -- cubic meters of air that it takes to burn a unit of fuel
	HEAT = 1.1, -- how hot air gets when all oxygen in it is used
	BURN = 10, -- how fast it burns
	IGNITE = 0.3, -- the heat where it starts to burn, and goes out below
	BLAST = 0.7, -- seconds until it needs all of that, first the explosion ignites everything
	LIFT = 30, -- how hard hot air rises
	GRAVITY = 1, -- 0 makes everything around it float
	SHINE = 0.9, -- heat lost by glowing, a lot when it's hot
	COOLING = 0.15, -- and the rest
	LATE = 1.5, -- seconds, from then on it cools faster and faster, or trapped fire would burn on and on
	LATE_COOLING = 0.6, -- by this much more each second
	WALLS = 0.03, -- heat that each side of a cell loses to a wall
	SWIRL = 0.2, -- mixing by swirls that are smaller than a cell
	-- what it does to things, see AirDamage.lua
	HOLES = 8, -- the most it breaks in one step
	HOLE = 0.45, -- radius in cells of a hole in a window, when the push is just enough
	MOST_HOLE = 0.7, -- and the largest it gets
	WIND = 15, -- how hard objects are blown away. Real air would be about 1
	LIFTS = 1.5, -- how much of the wind goes up, for what lies on something
	MOST_BODIES = 100, -- that it blows away in each step
	FASTEST = 40, -- m/s, not faster than that
	LOOK_AGAIN = 8, -- blocks where it looks again for walls that are gone, each step
	BURNS = 0.01, -- how often something that fire touches gets burned
	MOST_BURNS = 6, -- in one step
	RAYS = 600, -- of heat, in each step
	HOT = 4, HOT_RANGE = 4, -- how many of those can set something on fire, and from how many meters away
	BITES = 30, -- how many of them can eat away what they hit
	BITE = 0.8, BITE_HEAT = 1.1, -- radius in cells for something soft, and how hot the flame has to be for that. Half as hot is
	-- a quarter of that size. Hard things take less
	BITE_RANGE = 8, -- the further away the less often, and not at all this many cells away
	BITE_BURN = 0.4, -- meters around it that get burned black, for the hottest flame
	HURT = 0.002, -- health that a flame right next to the player takes, each step
	HURT_RANGE = 5, -- meters
	PLAYER_MASS = 50, PLAYER_FASTEST = 20, -- kg (less than real, it has to be felt), m/s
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
	SMOKE_LIFE = 2.6, -- seconds
	LIGHT = 3, -- on everything around it
	PICTURES = 8, -- of fire and of smoke, in the img folder
	LAYERS = 300 -- from back to front
}
AIR_BLOCK = 4 -- the used part of the grid grows by this many cells

airs = {} -- the explosions that are going on
air = nil -- the one that's being worked out
emptyAirs = {} -- to use again

function loadAirPictures()
	airPictures = {fire = {}, smoke = {}}
	for i=1, AIR.PICTURES do
		airPictures.fire[i] = LoadSprite("MOD/img/fire"..i..".png")
		airPictures.smoke[i] = LoadSprite("MOD/img/smoke"..i..".png")
	end
end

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

-- How many cells there are below the explosion. A few further down than the ground, or what it is that's below
function airBelow(pos)
	local hit, dist = airRay(pos, Vec(0, -1, 0), AIR.BELOW * AIR.CELL)
	return hit and math.min(math.ceil(dist / AIR.CELL) + 5, AIR.BELOW) or AIR.BELOW
end

-- Air that's at rest, with the middle in this place
function createAir(pos, below)
	local size = AIR.WIDE * AIR.WIDE * AIR.HIGH
	local mid, midY = (AIR.WIDE + 1) / 2, below
	local middle = airMiddle(pos)
	local a = table.remove(emptyAirs)
	if a == nil then
		a = {
			-- speed through the low side of each cell (of the whole side, also when a part is closed),
			-- and in the middle of it
			u = airList(size, 0), v = airList(size, 0), w = airList(size, 0),
			midU = airList(size, 0), midV = airList(size, 0), midW = airList(size, 0),
			pressure = airList(size, 0), heat = airList(size, 0), oxygen = airList(size, 1),
			-- how much of the low sides is open, all of what's open around it, and one divided by that
			openX = airList(size, 1), openY = airList(size, 1), openZ = airList(size, 1),
			share = airList(size, 0), around = airList(size, 6), walls = airList(size, false),
			mixed = {}, swirl = airList(size, 0), growth = airList(size, 0), fuel = airList(size, 0), burnt = airList(size, 0),
			u2 = airList(size, 0), v2 = airList(size, 0), w2 = airList(size, 0), heat2 = airList(size, 0), oxygen2 = airList(size, 1)
		}
	end
	-- where cell 0, 0, 0 would be. The explosion is in the middle cell.
	a.x, a.y, a.z = middle[1] - mid * AIR.CELL, middle[2] - midY * AIR.CELL, middle[3] - mid * AIR.CELL
	a.time, a.last, a.ahead, a.steps, a.burning, a.most = 0, 0, 0, 0, 0, 0
	a.hurry = 1 -- how much faster than normal its smoke goes away
	a.midY, a.cell = midY, AIR.CELL
	a.bits, a.blocks, a.sources, a.values = {}, {}, {}, {}
	-- blocks with walls, and the ones where they changed
	a.wallBlocks, a.changed, a.nextLook, a.bodies, a.pushes, a.blasts = {}, {}, 1, {}, {}, {}
	-- for each row of cells, the part where something happens, and the part that's worked out
	a.busyFrom, a.busyTo, a.from, a.to, a.innerFrom, a.innerTo = {}, {}, {}, {}, {}, {}
	-- the part of the grid that's in use, as far to all sides. If not, it would blow to the nearest one.
	a.x0, a.x1, a.y0, a.y1, a.z0, a.z1 = mid - 12, mid + 12, (midY - 1) % AIR_BLOCK + 1, midY + 11, mid - 12, mid + 12
	a.lowX, a.lowY, a.lowZ, a.highX, a.highY, a.highZ = mid, midY, mid, mid, midY, mid
	air = a
	startVapor(a)
	findAirWalls()
	airs[#airs + 1] = a
	return a
end

-- Only the part that was in use has to be cleaned up
function removeAir(index)
	local a = table.remove(airs, index)
	local wide, layer = AIR.WIDE, AIR.WIDE * AIR.HIGH
	for z=a.z0, math.min(a.z1 + AIR_BLOCK, wide) do for y=a.y0, math.min(a.y1 + AIR_BLOCK, AIR.HIGH) do
		local row = (y - 1) * wide + (z - 1) * layer
		for i=row + a.x0, row + math.min(a.x1 + AIR_BLOCK, wide) do
			a.u[i], a.v[i], a.w[i], a.midU[i], a.midV[i], a.midW[i], a.u2[i], a.v2[i], a.w2[i] = 0, 0, 0, 0, 0, 0, 0, 0, 0
			a.pressure[i], a.heat[i], a.heat2[i], a.oxygen[i], a.oxygen2[i] = 0, 0, 0, 1, 1
			a.swirl[i], a.growth[i], a.fuel[i], a.burnt[i], a.share[i], a.around[i] = 0, 0, 0, 0, 0, 6
			a.openX[i], a.openY[i], a.openZ[i], a.walls[i] = 1, 1, 1, false
		end
	end end
	a.bits, a.bodies, a.pushes, a.parcels = {}, {}, {}, {}
	emptyAirs[#emptyAirs + 1] = a
	air = nil
end

function clearAirs()
	for i=#airs, 1, -1 do removeAir(i) end
end

-- The air around this place, if there is any that has enough room to all sides
function findAir(pos)
	local mid, far = (AIR.WIDE + 1) / 2, AIR.TOGETHER
	for i=1, #airs do
		local a = airs[i]
		local x, y, z = (pos[1] - a.x) / a.cell - mid, (pos[2] - a.y) / a.cell - a.midY, (pos[3] - a.z) / a.cell - mid
		if math.max(math.abs(x), math.abs(z)) < far and y > -far / 2 and y < far - 3 then return a end
	end
	return nil
end

-- if there's no room for another one it has to wait
function airHasRoom(pos)
	return #airs < AIR.MOST or findAir(pos) ~= nil
end

-- Out of something solid, for a bomb that's inside of it. Never to the other side of it: out is the way back
function openSpot(pos, out)
	if not isSolid(pos) then return pos end
	local best, nearest = pos, 0
	for i=1, 24 do
		local dir = i == 1 and out or VecNormalize(random_vec(1))
		if VecDot(dir, out) < 0 then dir = VecScale(dir, -1) end
		local from = VecAdd(pos, VecScale(dir, 3))
		local hit, dist = airRay(from, VecScale(dir, -1), 3)
		if hit and dist > nearest then best, nearest = VecAdd(from, VecScale(dir, 0.3 - dist)), dist end
	end
	return best
end

function isSolid(pos)
	local hit, dist = airRay(pos, Vec(0, 1, 0), 0.05)
	return hit and dist <= 0
end

-- The middle of the nearest cell that air can flow through. What's behind a wall or the wrong way counts as further.
function openCell(pos, out)
	local a, wide, high = air, AIR.WIDE, AIR.HIGH
	local best, nearest = nil, 1e9
	local x, y, z = airCell(pos)
	for cz=math.max(z - 5, a.z0 + 1), math.min(z + 5, a.z1 - 1) do
		for cy=math.max(y - 5, a.y0 + 1), math.min(y + 5, a.y1 - 1) do
			for cx=math.max(x - 5, a.x0 + 1), math.min(x + 5, a.x1 - 1) do
				if a.around[cx + (cy - 1) * wide + (cz - 1) * wide * high] > 0 then
					local place = Vec(a.x + cx * AIR.CELL, a.y + cy * AIR.CELL, a.z + cz * AIR.CELL)
					local way = VecSub(place, pos)
					local dist = VecLength(way)
					local far = VecDot(way, out) < 0 and dist * 3 or dist
					if far < nearest and dist > 0.01 and airRay(pos, VecScale(way, 1 / dist), dist) then far = far * 2 end
					if far < nearest and not isSolid(place) then best, nearest = place, far end
				end
			end
		end
	end
	return best
end

-- the cell that a place is in
function airCell(pos)
	local a, floor = air, math.floor
	return floor((pos[1] - a.x) / AIR.CELL + 0.5), floor((pos[2] - a.y) / AIR.CELL + 0.5), floor((pos[3] - a.z) / AIR.CELL + 0.5)
end

-- The gas comes out of the cells around a place, less where there's less room to go to. Returns nil when they're all closed.
function airSource(pos, amount, radius)
	local a = air
	local cell, wide, high = AIR.CELL, AIR.WIDE, AIR.HIGH
	local reach = radius + 0.7 * cell
	local cells = math.ceil(reach / cell)
	local midX, midY, midZ = airCell(pos)
	-- the first one is in the middle, even when that's not exactly in the middle of the cell
	local middle = #a.bits == 0 and Vec(a.x + midX * cell, a.y + midY * cell, a.z + midZ * cell) or pos
	local total = 0
	local source = {x = midX, y = midY, z = midZ, ends = a.time + AIR.RELEASE, cells = {}, rate = amount * AIR.GAS / (AIR.RELEASE * cell ^ 3)}
	for z=midZ - cells, midZ + cells do for y=midY - cells, midY + cells do for x=midX - cells, midX + cells do
		if x > a.x0 and x < a.x1 and y > a.y0 and y < a.y1 and z > a.z0 and z < a.z1 then
			local place = Vec(a.x + x * cell, a.y + y * cell, a.z + z * cell)
			local dist = VecLength(VecSub(place, middle))
			local way = VecSub(place, pos)
			local far = VecLength(way)
			if dist < reach and (far < 0.01 or not airRay(pos, VecScale(way, 1 / far), far)) then
				local index = x + (y - 1) * wide + (z - 1) * wide * high
				local part = (1 - (dist / reach) ^ 2) * a.around[index] * (1 + AIR.ROUGH * (math.random() * 2 - 1))
				total = total + part
				source.cells[#source.cells + 1] = {index = index, amount = part}
			end
		end
	end end end
	if total <= 0 then return nil end
	for i=1, #source.cells do source.cells[i].amount = source.cells[i].amount / total end
	return source
end

-- Sets off this much fuel. The values are the ones from AIR that are different for this explosion, and the
-- look has the colors. When others are going off too there are fewer bits for each. out is
-- the way back to where the bomb came from. Returns false when there's no room for the gas. After the blast has made its hole
-- (blasted) it comes out of the nearest opening then, and it's only false when there's none at all.
function explodeAir(pos, amount, values, look, others, out, blasted)
	useAir({values = values})
	out = out or Vec(0, 1, 0)
	pos = openSpot(pos, out)
	local a = findAir(pos) or createAir(pos, airBelow(pos))
	values.CELL = a.cell
	a.values = values
	useAir(a)
	a.last, a.hurry = a.time, 1
	-- air that was already there doesn't know about the hole yet
	if blasted and #a.bits > 0 then
		changedAround(pos, math.max(AIR.BLAST_SIZE, AIR.CELL))
		while #a.changed > 0 do lookAgain() end
	end
	-- the gas comes out of a small ball
	local radius = 0.6 + 0.05 * amount ^ (1 / 3)
	local source = airSource(pos, amount, radius)
	if source == nil and blasted then
		local opening = openCell(pos, out)
		if opening ~= nil then
			pos = opening
			source = airSource(pos, amount, radius)
		end
	end
	if source == nil then
		useAir(nil)
		if #a.bits == 0 then removeAir(#airs) end -- it was only made for this one
		return false
	end
	a.sources[#a.sources + 1] = source
	a.blasts[#a.blasts + 1] = {point = pos, size = AIR.BLAST_SIZE, time = a.time + 0.1}
	chooseAirRows()

	local count = AIR.BITS * (amount / 2000) ^ (2 / 3)
	count = math.ceil(math.min(count, math.max((AIR.MOST_BITS - #a.bits) / ((others or 0) + 1), 300)))
	local each = amount / count
	-- the more gas there is for each bit, the further apart they get
	local big = (each * 2 * math.max(AIR.GAS / 0.45, 1)) ^ (1 / 3)
	for n=1, count do
		local dir = VecNormalize(random_vec(1))
		local dist = radius * math.random() ^ (1 / 3)
		-- not through a wall
		local hit, free = airRay(pos, dir, dist)
		if hit then dist = free * 0.9 end
		a.bits[#a.bits + 1] = {
			x = pos[1] + dir[1] * dist, y = pos[2] + dir[2] * dist, z = pos[3] + dir[3] * dist,
			vx = 0, vy = 0, vz = 0,
			began = a.time, start = a.time + AIR.RELEASE * n / count,
			amount = each, fuel = 1, heat = 1, age = 0, look = look,
			picture = math.random(AIR.PICTURES), size = (0.8 + 0.45 * math.random()) * big,
			turn = math.random(AIR.TURNS), shade = airShade(dir, dist / radius)
		}
	end
	a.most = #a.bits
	useAir(nil)
	return true
end

-- Every explosion can have its own values. Without one it's back to the normal ones.
function useAir(a)
	for key, value in pairs(airNormal) do AIR[key] = value end
	airNormal = {}
	air = a
	if a == nil then return end
	for key, value in pairs(a.values) do
		airNormal[key] = AIR[key]
		AIR[key] = value
	end
end
airNormal = {}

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
	local middle = Vec(a.x + (at.x + 1) * cell, a.y + (at.y + 1) * cell, a.z + (at.z + 1) * cell)
	-- most of them are nowhere near a wall
	local near = airNear(middle, 6.5 * cell)
	local touched = at.touching
	at.touching = near and airNear(middle, 4.4 * cell)
	if not near and not at.near then return end
	at.near = near
	local x1, y1, z1 = min(at.x + block - 1, wide), min(at.y + block - 1, AIR.HIGH), min(at.z + block - 1, wide)
	local open = at.touching and 0 or 1
	for z=at.z, z1 do for y=at.y, y1 do
		local row = (y - 1) * wide + (z - 1) * layer
		for i=row + at.x, row + x1 do
			walls[i] = near
			if at.touching or touched then openX[i], openY[i], openZ[i] = open, open, open end
		end
	end end
	if not at.touching then return end
	-- four rays through each side, that are as long as the block
	for k=0, 3 do
		local p, q = (k % 2 - 0.5) * cell / 2, (math.floor(k / 2) - 0.5) * cell / 2
		for z=at.z, z1 do for y=at.y, y1 do
			findOpen(openX, at.x + (y - 1) * wide + (z - 1) * layer, 1, x1 - at.x + 1, Vec(a.x + (at.x - 1) * cell, a.y + y * cell + p, a.z + z * cell + q), 1)
		end end
		for z=at.z, z1 do for x=at.x, x1 do
			findOpen(openY, x + (at.y - 1) * wide + (z - 1) * layer, wide, y1 - at.y + 1, Vec(a.x + x * cell + p, a.y + (at.y - 1) * cell, a.z + z * cell + q), 2)
		end end
		for y=at.y, y1 do for x=at.x, x1 do
			findOpen(openZ, x + (y - 1) * wide + (at.z - 1) * layer, layer, z1 - at.z + 1, Vec(a.x + x * cell + p, a.y + y * cell + q, a.z + (at.z - 1) * cell), 3)
		end end
	end
end

-- A quarter more open for each side in this row that a ray gets through. It's one ray for all of them, and after it hits
-- something another one for the rest.
function findOpen(opens, index, skip, count, pos, axis)
	local cell, dir = AIR.CELL, Vec(0, 0, 0)
	dir[axis] = 1
	local start, done = pos[axis], 0
	while done < count do
		pos[axis] = start + done * cell
		local hit, dist = airRay(pos, dir, (count - done) * cell)
		local free = hit and math.min(math.floor(dist / cell + 0.0001), count - done - 1) or count - done
		for n=done, done + free - 1 do opens[index + n * skip] = opens[index + n * skip] + 0.25 end
		done = done + free + 1
	end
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
			-- Something solid that just got a hole fills up with the air next to it. It's not an empty place that all the air
			-- around it rushes in to.
			if open > 0 and a.around[i] == 0 then
				local pressure, oxygen, total = 0, 0, 0
				for n=1, 6 do
					local part, other
					if n == 1 then part, other = openX[i], i - 1 elseif n == 2 then part, other = openX[i + 1], i + 1
					elseif n == 3 then part, other = openY[i], i - wide elseif n == 4 then part, other = openY[i + wide], i + wide
					elseif n == 5 then part, other = openZ[i], i - layer else part, other = openZ[i + layer], i + layer end
					if a.around[other] > 0 then
						pressure, oxygen, total = pressure + part * a.pressure[other], oxygen + part * a.oxygen[other], total + part
					end
				end
				if total > 0 then a.pressure[i], a.oxygen[i] = pressure / total, oxygen / total end
			end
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
	damageTick(step)
	stirAir(step)
	moveAirBits(step)
	moveVapor(step)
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
	-- the explosions themselves
	for s=1, #a.sources do
		local source, size = a.sources[s], 3
		for z=max(source.z - size, z0), min(source.z + size, z1) do for y=max(source.y - size, y0), min(source.y + size, y1) do
			local n = (z - 1) * high + y
			from[n], to[n] = min(from[n] or wide, source.x - size), max(to[n] or 0, source.x + size)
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
		-- It gets smaller slowly. If not, air at the border is cut off and comes back all the time, and that kicks things
		local before, after = a.from[n], a.to[n]
		if before ~= nil and before <= after then
			before, after = before + 1, after - 1
			if before <= after then
				if from[n] > to[n] then from[n], to[n] = before, after else from[n], to[n] = min(from[n], before), max(to[n], after) end
			end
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
	-- the cells that have a neighbor on all sides
	for z=z0, z1 do for y=y0, y1 do
		local n = (z - 1) * high + y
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
	local from, to = a.from, a.to
	local heat, oxygen, fuel, burnt, growth = a.heat, a.oxygen, a.fuel, a.burnt, a.growth
	local walls, around, toWalls = a.walls, a.around, AIR.WALLS * step
	local volume = cell ^ 3
	local each = AIR.OXYGEN / volume -- the oxygen that a unit of fuel needs
	local since = a.time - a.last
	-- it slows down, the size goes with time ^ (SWELL / 3)
	local swell = AIR.SWELL / math.max(since, 0.2)
	local bits = a.bits
	for i=1, #bits do
		local index = bits[i].index
		if index ~= nil then fuel[index] = fuel[index] + bits[i].fuel * bits[i].amount * each end
	end
	local shine, cooling, ignite, burn, hottest = AIR.SHINE * step, (AIR.COOLING + AIR.LATE_COOLING * math.max(since - AIR.LATE, 0)) * step, AIR.IGNITE * math.min(since / AIR.BLAST, 1), AIR.BURN * step, AIR.HEAT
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
				growth[i] = gain / ((1 + now) * step) + (now > 0.1 and swell or 0)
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
	-- the explosions themselves: a lot of hot gas out of a small place
	for s=#a.sources, 1, -1 do
		local source = a.sources[s]
		if a.time + step / 2 < source.ends then
			for c=1, #source.cells do
				local i, gas = source.cells[c].index, source.cells[c].amount * source.rate
				local part = 1 - exp(-gas * step)
				growth[i] = growth[i] + gas
				heat[i] = heat[i] + (1 - heat[i]) * part
				oxygen[i] = oxygen[i] * (1 - part)
			end
		else
			table.remove(a.sources, s)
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
	local x0, y0, y1, z0, z1 = a.x0 + 1, a.y0 + 1, a.y1 - 1, a.z0 + 1, a.z1 - 1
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
	local sqrt, still = math.sqrt, AIR.STILL
	local busy, busyFrom, busyTo = AIR.BUSY ^ 2, a.busyFrom, a.busyTo
	local cell, wide, high, layer = AIR.CELL, AIR.WIDE, AIR.HIGH, AIR.WIDE * AIR.HIGH
	local from, to, innerFrom, innerTo = a.from, a.to, a.innerFrom, a.innerTo
	local u, v, w, heat, oxygen = a.u, a.v, a.w, a.heat, a.oxygen
	local u2, v2, w2, heat2, oxygen2 = a.u2, a.v2, a.w2, a.heat2, a.oxygen2
	local midU, midV, midW, swirl = a.midU, a.midV, a.midW, a.swirl
	local openX, openY, openZ, walls = a.openX, a.openY, a.openZ, a.walls
	-- what would make wind like that when it's let go. Calm air in a closed room can have a lot of that, and when it's forgotten
	-- the air next to it bursts in to that place
	local pressure, tight = a.pressure, AIR.BUSY * cell / step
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
			if heat[i] > 0.03 or x * x + y * y + z * z > busy or pressure[i] > tight or pressure[i] < -tight then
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
	local y0, y1, z0, z1 = a.y0 + 1, a.y1 - 1, a.z0 + 1, a.z1 - 1
	for z=z0, z1 do for y=y0, y1 do
		local row, n = (y - 1) * wide + (z - 1) * layer, (z - 1) * high + y
		for i=row + innerFrom[n], row + innerTo[n] do
			local x, y, z = midU[i], midV[i], midW[i]
			if heat[i] < 0.01 and (x < 0 and -x or x) + (y < 0 and -y or y) + (z < 0 and -z or z) < still then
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
	-- for most of the air nothing changes. The new values are for after this, the others still need the old ones.
	local mixed, count = a.mixed, 0
	for z=z0, z1 do for y=y0, y1 do
		local row, n = (y - 1) * wide + (z - 1) * layer, (z - 1) * high + y
		for i=row + innerFrom[n], row + innerTo[n] do
			local here = swirl[i]
			if here >= 0.002 then
				count = count + 1
				mixed[count] = i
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
	for n=1, count do
		local i = mixed[n]
		u[i], v[i], w[i], heat[i], oxygen[i] = u2[i], v2[i], w2[i], heat2[i], oxygen2[i]
	end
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
	local min, max = math.min, math.max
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
			local moved = (fx < 0 and -fx or fx) + (fy < 0 and -fy or fy) + (fz < 0 and -fz or fz)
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
					-- the same as floor, but that's a function and this is done very often
					local cx, cy, cz = fx - fx % 1, fy - fy % 1, fz - fz % 1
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
	local limit, calm = AIR.EDGE, max(1 - (AIR.DRAG + AIR.CALM * max(a.time - a.last - AIR.LATE, 0)) * step, 0)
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
	local wide, layer = AIR.WIDE, AIR.WIDE * AIR.HIGH
	local midU, midV, midW, heat, share = a.midU, a.midV, a.midW, a.heat, a.share
	-- fast ones look further than there is
	if x < a.x0 then x = a.x0 elseif x > a.x1 - 0.001 then x = a.x1 - 0.001 end
	if y < a.y0 then y = a.y0 elseif y > a.y1 - 0.001 then y = a.y1 - 0.001 end
	if z < a.z0 then z = a.z0 elseif z > a.z1 - 0.001 then z = a.z1 - 0.001 end
	local cx, cy, cz = x - x % 1, y - y % 1, z - z % 1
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
	local kept, burning = {}, 0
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
			if bit.heat > 0.2 then burning = burning + 1 elseif a.time - bit.began > AIR.FLASH then bit.age = bit.age + step * a.hurry end
		end
		if bit.age < AIR.SMOKE_LIFE then kept[#kept + 1] = bit end
	end
	a.bits, a.burning = kept, burning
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
		if bit.heat > 0.4 and math.random() < AIR.BURNS then burnSurface(VecAdd(pos, VecScale(dir, dist))) end
		local into = (u * normal[1] + v * normal[2] + w * normal[3]) * 1.3
		u, v, w = u - normal[1] * into, v - normal[2] * into, w - normal[3] * into
	end
	return 0, 0, 0
end

-- Works out the air when it's time for it. When that takes too long everything gets slower, it
-- never leaves something out.
function airTick(dt)
	for i=#airs, 1, -1 do
		local a = airs[i]
		useAir(a)
		a.ahead = a.ahead + dt
		if a.ahead >= AIR.STEP then
			stepAir()
			a.ahead = math.min(a.ahead - AIR.STEP, AIR.STEP)
		end
		drawAir()
		if #a.bits <= a.most * 0.01 then removeAir(i) end -- the last few aren't worth it
	end
	useAir(nil)
end

-- When there can't be more explosions, the smoke of the one with the least fire goes away faster
function makeAirRoom()
	if #airs < AIR.MOST then return end
	local least = airs[1]
	for i=2, #airs do
		if airs[i].burning < least.burning then least = airs[i] end
	end
	least.hurry = 5
end

-- Colors for fire from cool to hot, and for smoke, as HSV. The hue goes a bit further to yellow when it's
-- hot, for any color.
function makeLook(fire, smoke)
	local look = {smoke = VecScale(HSVToRGB(smoke), AIR.BLACK / 0.1)}
	for i=0, AIR_COLORS do
		local hot = i / AIR_COLORS
		local red, green, blue = 0.75 + 0.25 * hot, 0.16 + 0.36 * hot, 0.02 + 0.13 * hot * hot
		local hue, saturation = 60 * (green - blue) / (red - blue), 1 - blue / red
		look[i] = VecScale(HSVToRGB(Vec((hue + fire[1] - AIR_COLOR[1]) % 360, math.min(saturation * fire[2] / AIR_COLOR[2], 1), red)), fire[3] / AIR_COLOR[3])
	end
	return look
end
AIR_COLORS = 16 -- steps from cool to hot
AIR_COLOR = {7.7, 0.99, 0.65} -- the spark color that looks like normal fire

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
	local count = AIR.LAYERS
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
	local fires, smokes = airPictures.fire, airPictures.smoke
	local cells, lights = {}, {}
	local fogs, white = layerVapor(eye, back, ahead / AIR.STEP, furthest, scale), fogWhite()
	for l=1, count do
		if fogs[l] ~= nil then drawVapor(fogs[l], place, camera.rot, white) end
		local list = layers[l]
		for i=1, list and #list or 0 do
			local bit = list[i]
			local x, y, z = bit.x + bit.vx * ahead, bit.y + bit.vy * ahead, bit.z + bit.vz * ahead
			local flash = min(max(1.3 * (1 - (now - bit.began) / AIR.FLASH), 0), 1)
			-- the dark patches turn to soot first, that makes black veins in the fire
			local hot = min(max((bit.heat - 0.14) / 0.62 + min(bit.shade, 0) * AIR.VEINS, flash), 1)
			local born = min((now - bit.start) / 0.06, 1)
			local size, alpha, r, g, b, picture
			if hot > 0.12 then
				local bright = hot ^ 2.4 * AIR.SHINING * (1 + AIR.SHADES * bit.shade)
				-- the brightest ones are larger, so they fill the gaps
				size, alpha = 1.9 + 0.9 * (1 - hot) + 0.9 * hot * max(bit.shade, 0), AIR.SOLID
				local color, cool = bit.look[floor(hot * AIR_COLORS + 0.5)], bit.look[0]
				r, g, b = bright * color[1] + 0.16 * cool[1], bright * color[2] + 0.02 * cool[2], bright * color[3]
				picture = fires[bit.picture]
				local key = floor(x / 5) + floor(y / 5) * 1000 + floor(z / 5) * 1000000
				local light = cells[key]
				if light == nil then
					light = {x = 0, y = 0, z = 0, count = 0, power = 0, color = bit.look[12]}
					cells[key] = light
					lights[#lights + 1] = light
				end
				light.x, light.y, light.z, light.count, light.power = light.x + x, light.y + y, light.z + z, light.count + 1, light.power + hot * hot
			else
				-- fuel that couldn't burn makes it thicker
				size, alpha = 2.5 + 1.1 * bit.age, (AIR.SOOT + AIR.RICH * bit.fuel) * (1 - bit.age / AIR.SMOKE_LIFE)
				local color = bit.look.smoke
				r, g, b = color[1], color[2], color[3]
				picture = smokes[bit.picture]
			end
			-- what spreads out gets thinner
			local spread = max((now - bit.began) / 0.3, 1) ^ (AIR.SWELL / 3)
			size = size * bit.size * spread
			if hot <= 0.12 then alpha = alpha / spread end
			-- one that's right in front of the eyes would hide everything
			alpha = alpha * born * min(bit.depth / (size * 2), 1)
			if alpha > 0.01 then
				pos[1], pos[2], pos[3], place.rot = x, y, z, turns[bit.turn]
				DrawSprite(picture, place, size, size, r, g, b, alpha, true, false, false)
			end
		end
	end
	local power = AIR.LIGHT * (500 / AIR.BITS) ^ 0.75
	for i=1, #lights do
		local light = lights[i]
		PointLight(Vec(light.x / light.count, light.y / light.count, light.z / light.count), light.color[1], light.color[2], light.color[3], power * light.power)
	end
end
