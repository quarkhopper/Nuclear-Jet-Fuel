#include "Utils.lua"
#include "Types.lua"
#include "Defs.lua"
#include "HSVRGB.lua"
#include "Instances.lua"
#include "Puffs.lua"

-- sounds used. Don't ask about the toilet.
boomSound = LoadSound("MOD/snd/toiletBoom.ogg")
rumbleSound = LoadSound("MOD/snd/rumble.ogg")

-- Performance settings. Set any of these to 0 to turn that saving off.
PERF = {}
-- Sparks within the same cell (meters) share one point light, at their average 
-- position and with their intensities added up. Total light is unchanged.
PERF.LIGHT_MERGE_SIZE = 1
-- Per tick, only the first spark to hit something in a cell (meters) cuts a 
-- hole / scorches. A voxel is 0.1. Scorch marks have a radius of 0.8.
PERF.HOLE_MERGE_SIZE = 0.1
PERF.PAINT_MERGE_SIZE = 0.4

-- any shape that can explode
bombs = {}

-- for keeping track of which sparks belong together
lastGroup = 0
simulationTicks = 0
fireSpots = {} -- surfaces that the fireballs touched this tick
relightSpots = {} -- where fires were started, to try again later
moreFiresAllowed = false
litFires = {} -- the fires that were started, oldest first
blasts = {} -- for every group, the pressure wave of the explosion it came from
budgets = {} -- for every group, the energy that's left of the explosion it came from. Shared when it splits up.
wakes = {} -- for every group, the moving objects that drag its fire along
patterns = {} -- for every group, where the lobes on its surface are
touchingPairs = {} -- fireballs that could merge the next time they're checked

-- all sparks in the simulation, regardless of where they're assigned
allSparks = {}

-- dead sparks that are simulated as smoke puffs separate from the rest of the sim 
-- for performance. The "crust" on the fireball
smoke = {}

-- heat centers with sparks assigned to them. One center potentialy forms one torus.
fireballs = {}

-- bombs actually waiting to be detonated when appropriate
toDetonate = {}

-- the most sparks there have been since the last detonation
sparksPeak = 0
ticksSinceDetonation = 0

-- schedule all bombs for detonation
function detonateAll(reverse)
	reverse = reverse or false
	local armed = copyTable(bombs)
	if reverse then armed = reverseTable(armed) end
	for i=1, #armed do
		table.insert(toDetonate, armed[i])
	end
	bombs = {}
end

-- create an explosion at the location of the bomb - creates a bunch of new
-- sparks
function detonate(bomb)
	bomb.dir = nil -- don't want to have a directionality with detonations
	-- inject sparks into the simulation at this position, if 
	-- not totally destroyed already
	if not createExplosion(bomb) then return end
	-- actual Teardown concussion
	Explosion(bomb.position, TOOL.blastPowerPrimary.value)
	-- BOOM!
	PlaySound(boomSound, bomb.position, 5)
	PlaySound(rumbleSound, bomb.position, 5)
end

-- bombs that are still alive (intact shapes). If bombs
-- are found to be broken shapes, they're added to the
-- toDetonate table
function scanBrokenTick(dt)
	local unbrokenBombs = {}
	for i=1, #bombs do
		local bomb = bombs[i]
		if IsShapeBroken(bomb.shape) then
			table.insert(toDetonate, bomb)
		else
			table.insert(unbrokenBombs, bomb)
		end
	end
	bombs = unbrokenBombs
end

-- determine whether it is appropriate to detonate the next bomb
-- schedule for detonation
function detonationTick(dt)
	local trigger = TOOL.detonationTrigger.value
	sparksPeak = math.max(sparksPeak, #allSparks)
	ticksSinceDetonation = ticksSinceDetonation + 1
	while #toDetonate > 0 do
		if trigger >= 0 and not isFireLowEnough(trigger) then break end
		local bomb = toDetonate[1]
		table.remove(toDetonate, 1)
		detonate(bomb)
		sparksPeak = #allSparks
		ticksSinceDetonation = 0
	end
end

-- With a detonation trigger, the next bomb waits until the fire has died down to that many
-- sparks. A new explosion starts small and grows, so it has to be past its peak too. 
-- Otherwise several bombs would go off before the first one gets going.
function isFireLowEnough(trigger)
	local count = #allSparks
	if count == 0 then return true end
	-- some sparks die right away by hitting the ground, which isn't the fire dying down
	if ticksSinceDetonation < VALUES.MIN_DETONATION_GAP then return false end
	return count <= trigger and count < sparksPeak * 0.9
end

-- Fire has its own clock, that runs on pressure. As long as there's a lot of it everything 
-- happens in a flash, and when it's gone the fire hangs in the air. What it does stays the same.
tempo = 1 -- how fast it runs now
push = 0 -- and how much pressure there is
stepsAhead = 0 -- the part of the next step that there was already time for

function fireTick(dt)
	local pressure = 0
	for i=1, #allSparks do
		local group = allSparks[i].group
		local blast, budget = blasts[group], budgets[group]
		-- the wave that pushes it out, or what's left of it when it's trapped
		local wave = blast ~= nil and (blast.strength or 1) or 0
		pressure = pressure + math.max(wave, budget ~= nil and budget.left or 0)
	end
	pressure = pressure / math.max(#allSparks, 1)
	-- it takes a moment to slow down
	push = math.max(pressure, push * VALUES.PUSH_FADE)
	tempo = VALUES.REST_SPEED + (VALUES.PUSH_SPEED - VALUES.REST_SPEED) * push
	stepsAhead = stepsAhead + tempo
	local steps = math.floor(stepsAhead)
	stepsAhead = stepsAhead - steps
	if #allSparks == 0 then stepsAhead = 0 end
	for step=1, steps do
		fireballCalcTick(dt)
		separateTick(dt)
		mergeTick(dt)
		smokeTick(dt)
		simulationTick(dt)
		movePuffs()
	end
	-- these are for the picture, so only once
	lightSparks(litSparks)
	drawPuffs(steps)
end

-- Sort all sparks in to fireballs. Every spark has the number of the group it belongs to. 
-- An explosion starts as one group, that can split up and merge again (see separateTick and
-- mergeTick). Each group is one fireball.
function fireballCalcTick(dt)
	fireballs = {}
	local byGroup = {}
	for i=1, #allSparks do
		local spark = allSparks[i]
		local fireball = byGroup[spark.group]
		if fireball == nil then
			fireball = startFireball(spark.group)
			byGroup[spark.group] = fireball
		end
		fireball.sparks[#fireball.sparks + 1] = spark
	end
	-- this list can grow along the way
	local index = 1
	while index <= #fireballs do
		local fireball = fireballs[index]
		removeStrays(fireball)
		measureFireball(fireball)
		calcFireballFlow(fireball)
		index = index + 1
	end
end

function startFireball(group)
	local fireball = createFireballInst()
	fireball.group = group
	fireballs[#fireballs + 1] = fireball
	return fireball
end

function newGroup()
	lastGroup = lastGroup + 1
	return lastGroup
end

function averagePosition(sparks)
	local x, y, z = 0, 0, 0
	local count = #sparks
	for i=1, count do
		local pos = sparks[i].pos
		x, y, z = x + pos[1], y + pos[2], z + pos[3]
	end
	return x / count, y / count, z / count
end

-- Sparks that drifted off far enough together become another fireball. One on its own stays 
-- where it is, since it wouldn't make much of a fireball.
function removeStrays(fireball)
	local sparks = fireball.sparks
	local count = #sparks
	local limitSq = sparks[1].fireballRadius ^ 2
	local cx, cy, cz = averagePosition(sparks)
	local farthest, farthestSq, sumSq = nil, 0, 0
	for i=1, count do
		local pos = sparks[i].pos
		local dx, dy, dz = pos[1] - cx, pos[2] - cy, pos[3] - cz
		local distSq = dx * dx + dy * dy + dz * dz
		sumSq = sumSq + distSq
		if distSq > farthestSq then
			farthest, farthestSq = pos, distSq
		end
	end
	-- with too many sparks, part of the outside has to go
	if count > sparks[1].fireballSparksMax + 1 then limitSq = math.min(limitSq, sumSq / count) end
	if farthest == nil or farthestSq < limitSq then return end

	-- take the ones around the farthest spark
	local kept, strays = {}, {}
	for i=1, count do
		local spark = sparks[i]
		local pos = spark.pos
		local dx, dy, dz = pos[1] - cx, pos[2] - cy, pos[3] - cz
		local fx, fy, fz = pos[1] - farthest[1], pos[2] - farthest[2], pos[3] - farthest[3]
		if dx * dx + dy * dy + dz * dz >= limitSq and fx * fx + fy * fy + fz * fz < limitSq then
			strays[#strays + 1] = spark
		else
			kept[#kept + 1] = spark
		end
	end
	if #strays < VALUES.MIN_SPLIT_SPARKS or #kept == 0 then return end
	fireball.sparks = kept
	local other = startFireball(newGroup())
	other.sparks = strays
	setGroup(strays, other.group)
	copyPattern(kept[1].group, other.group)
end

-- the lobes on a fireball, so they don't jump when it splits up
function getPattern(group)
	if patterns[group] == nil then patterns[group] = {offset = group * 7.3, rolled = 0} end
	return patterns[group]
end

function copyPattern(from, to)
	local pattern = getPattern(from)
	patterns[to] = {offset = pattern.offset, rolled = pattern.rolled}
	-- and it's still in the same pressure wave
	blasts[to] = blasts[from]
	budgets[to] = budgets[from]
end

function setGroup(sparks, group)
	for i=1, #sparks do
		sparks[i].group = group
		sparks[i].lostCount = 0
	end
end

function measureFireball(fireball)
	local sparks = fireball.sparks
	local count = #sparks
	local cx, cy, cz = averagePosition(sparks)
	local velX, velY, velZ, age, heat = 0, 0, 0, 0, 0
	local nearestSq = math.huge
	local onSurface = 0
	for i=1, count do
		local spark = sparks[i]
		local pos, dir, speed = spark.pos, spark.dir, spark.speed
		velX, velY, velZ = velX + dir[1] * speed, velY + dir[2] * speed, velZ + dir[3] * speed
		age = age + spark.age
		heat = heat + spark.heat
		if spark.ticksOffSurface < 30 or spark.lostCount > 0 then onSurface = onSurface + 1 end
		-- The heart is the spark closest to the center. The center itself could be inside of 
		-- a wall, but a spark never is.
		local dx, dy, dz = pos[1] - cx, pos[2] - cy, pos[3] - cz
		local distSq = dx * dx + dy * dy + dz * dz
		if distSq < nearestSq then
			nearestSq = distSq
			fireball.heart = pos
		end
	end
	fireball.center = Vec(cx, cy, cz)
	fireball.impulse = sparks[1].impulse
	fireball.age = age / count
	fireball.heat = heat / count
	-- how the fireball moves as a whole
	fireball.velX, fireball.velY, fireball.velZ = velX / count, velY / count, velZ / count
	-- in open air nothing can come between the sparks, so there's no need to look
	fireball.obstructed = onSurface > count * 0.05
end

function canSee(from, to)
	local dx, dy, dz = to[1] - from[1], to[2] - from[2], to[3] - from[3]
	local distance = math.sqrt(dx * dx + dy * dy + dz * dz)
	if distance < 0.2 then return true end
	return not QueryRaycast(from, {dx / distance, dy / distance, dz / distance}, distance - 0.1)
end

-- When something comes between the sparks of a fireball, the ones that are cut off become a 
-- fireball of their own. To find out, each spark looks now and then if it can still see the 
-- heart of its fireball. If the ones that are cut off can't see each other either, then they 
-- get split up in turn. (See hasEscaped for the other way to get cut off.)
function separateTick(dt)
	simulationTicks = simulationTicks + 1
	local interval = VALUES.LOOK_INTERVAL
	for e=1, #fireballs do
		local fireball = fireballs[e]
		local sparks = fireball.sparks
		if fireball.obstructed and #sparks >= VALUES.MIN_SPLIT_SPARKS * 2 then
			for i=simulationTicks % interval + 1, #sparks, interval do
				local spark = sparks[i]
				if hasEscaped(spark, fireball) then
					spark.ticksTrapped = 0
					spark.lostCount = spark.lostCount + 1
				elseif not canSee(spark.pos, fireball.heart) then
					spark.lostCount = spark.lostCount + 1
				else
					spark.lostCount = 0
				end
			end
			local lost = {}
			for i=1, #sparks do
				if sparks[i].lostCount >= 2 then lost[#lost + 1] = sparks[i] end
			end
			if #lost >= VALUES.MIN_SPLIT_SPARKS and #sparks - #lost >= VALUES.MIN_SPLIT_SPARKS then
				local group = newGroup()
				setGroup(lost, group)
				copyPattern(fireball.group, group)
			end
		end
	end
end

-- True for a spark that found a way out while the rest of the fireball is stuck under a 
-- ceiling, like through a window. It could still see the heart through the opening, but with 
-- nothing above it, it should rise.
function hasEscaped(spark, fireball)
	if fireball.confined < 0.5 then return false end
	local up = {fireball.axisX, fireball.axisY, fireball.axisZ}
	return not QueryRaycast(spark.pos, up, fireball.layerDepth + VALUES.OPEN_SKY)
end

-- Fireballs that touch and have nothing between them become one
function mergeTick(dt)
	if #fireballs < 2 or simulationTicks % VALUES.LOOK_INTERVAL ~= 0 then return end
	local stillTouching = {}
	for a=1, #fireballs - 1 do
		for b=a + 1, #fireballs do
			local first, second = fireballs[a], fireballs[b]
			if not first.merged and not second.merged and areTouching(first, second) 
			and canSee(first.heart, second.heart) then
				-- twice in a row, so they don't keep splitting and merging
				local pair = first.group..":"..second.group
				if touchingPairs[pair] then
					mergeFireballs(first, second)
				else
					stillTouching[pair] = true
				end
			end
		end
	end
	touchingPairs = stillTouching
end

function areTouching(first, second)
	-- explosions keep their own shape until the pressure is gone
	if getBlast(first.group) ~= nil or getBlast(second.group) ~= nil then return false end
	-- one that's trapped and one that isn't move in different ways
	if (first.confined < 0.5) ~= (second.confined < 0.5) then return false end
	local count = #first.sparks + #second.sparks
	if count > first.sparks[1].fireballSparksMax then return false end
	local distance = VecLength(VecSub(first.center, second.center))
	return distance < math.min(first.ringRadius + second.ringRadius, first.sparks[1].fireballRadius * 0.7)
end

function mergeFireballs(first, second)
	if #first.sparks < #second.sparks then first, second = second, first end
	-- together they have the energy that both had left
	local one, other = budgets[first.group], budgets[second.group]
	if one ~= nil and other ~= nil and one ~= other then
		one.left = (one.left * #first.sparks + other.left * #second.sparks) / (#first.sparks + #second.sparks)
		one.boxed = (one.boxed * #first.sparks + other.boxed * #second.sparks) / (#first.sparks + #second.sparks)
	end
	budgets[second.group] = budgets[first.group] -- there may be smoke of it left
	setGroup(second.sparks, first.group)
	patterns[second.group] = nil
	wakes[second.group] = nil
	blasts[second.group] = nil
	second.merged = true
end

-- Work out the air flow that carries a fireball's sparks. A fireball is treated as one
-- blob of hot gas that rises, and that rolls up into a ring (torus) as it does.
function calcFireballFlow(fireball)
	local age = fireball.age
	local sparks = fireball.sparks
	local count = #sparks
	local source = sparks[1]
	local center = fireball.center
	local cx, cy, cz = center[1], center[2], center[3]

	-- axis of travel. A zero length direction means no gravity, so no rise or roll
	local dir = TOOL.fireballDirection.value
	local ax, ay, az = tonumber(dir[1]), tonumber(dir[2]), tonumber(dir[3])
	local length = math.sqrt(ax * ax + ay * ay + az * az)
	local gravity = 0
	if length > 0 then
		ax, ay, az = ax / length, ay / length, az / length
		gravity = 1
	end

	-- the ring sits at the typical distance of the sparks from the axis, so
	-- it widens along with the cloud
	local sumSq, alongSq = 0, 0
	local touching = 0 -- sparks that are against a ceiling right now
	local trapped, trappedHeight = 0, 0 -- sparks that were stopped by a ceiling recently
	for i=1, count do
		local pos = sparks[i].pos
		local dx, dy, dz = pos[1] - cx, pos[2] - cy, pos[3] - cz
		local along = dx * ax + dy * ay + dz * az
		sumSq = sumSq + dx * dx + dy * dy + dz * dz - along * along
		alongSq = alongSq + along * along
		if sparks[i].ticksTrapped == VALUES.TRAPPED_TICKS then
			trappedHeight = trappedHeight + along
			touching = touching + 1
		end
		if sparks[i].ticksTrapped > 0 then trapped = trapped + 1 end
	end
	local ringRadius = math.max(math.sqrt(sumSq / count), VALUES.MIN_RING_RADIUS)

	-- hot gas rises faster when there's more heat, and slower once it's spread out
	local heat = count * math.exp(-age / math.max(TOOL.fireballCooling.value, 1))
	local thermal = math.sqrt(heat) / ringRadius * VALUES.BUOYANCY_SCALE
	-- the roll takes time to develop
	local spread = 1 - math.exp(-age / math.max(TOOL.fireballRollTime.value, 0.01))
	-- It only rolls up while it rises, and it has to get about as far as it's wide. A small part of 
	-- the fire doesn't have enough hot gas for it either. The rest just expands and cools down.
	local risen = 0
	for i=1, count do risen = risen + sparks[i].risen end
	local whole = math.min(count / math.max(#allSparks, 1) * VALUES.ROLL_MASS, 1)
	local rolled = gravity * spread * whole * (1 - math.exp(-risen / count / (ringRadius * VALUES.ROLL_RISE)))

	-- When most of a fireball is under a ceiling it can't roll. The hot gas collects in a 
	-- layer instead, that's deeper when there's more of it and less room to spread out.
	local confined = 0
	if touching > 0 then
		confined = bracket_value((trapped / count - 0.4) / 0.4, 1, 0)
		fireball.ceilingHeight = trappedHeight / touching
		fireball.layerDepth = count * VALUES.SPARK_VOLUME / (math.pi * 2 * ringRadius * ringRadius)
	end
	fireball.confined = confined

	fireball.axisX, fireball.axisY, fireball.axisZ = ax, ay, az
	fireball.ringRadius = ringRadius
	fireball.halfHeight = math.sqrt(alongSq / count)
	fireball.rolled = rolled
	fireball.spread = spread
	fireball.riseSpeed = source.buoyancy * thermal * gravity
	-- it can't go around where there wasn't even room for the explosion
	local budget = budgets[fireball.group]
	local room = 1 - math.min((budget ~= nil and budget.boxed or 0) * VALUES.ROLL_ROOM, 1)
	fireball.rollSpeed = VALUES.ROLL_POWER * room * source.roll * source.buoyancy * thermal * rolled * (1 - confined)
	-- The lobes on the surface move down the outside just as fast as the gas does. This is the 
	-- speed of the roll (see simulationTick) at the outside, as a part of the height.
	local pattern = getPattern(fireball.group)
	pattern.rolled = pattern.rolled + fireball.rollSpeed * 0.132 / math.max(fireball.halfHeight * 1.9, 0.5)
	fireball.pattern = pattern
	-- trapped fire builds up pressure, which pushes it out of any openings
	fireball.growth = source.expansion * thermal / ringRadius * (1 + VALUES.TRAPPED_PRESSURE * confined)
end

function smokeTick(dt)
	if #smoke == 0 then return end
	sootColors = makeFireColors()
	local count = VALUES.SOOT_PUFFS * puffShare() * smokeShare()
	for s = 1, #smoke do
		-- many thin puffs that overlap look more solid than a few thick ones
		-- less where it can't be seen, and up close (see smokeForFlame)
		local view = smoothPuffs and smoke[s].view or 1
		local count = count * math.min(view, 1 / view)
		local times = math.floor(count) + (math.random() < count % 1 and 1 or 0)
		for i=1, times do makeSmoke(smoke[s]) end
	end
	smoke = {}
end

-- a single number identifying the cell that a position is in, for cells of the given size
function cellKey(x, y, z, size)
	local floor = math.floor
	return (floor(x / size) + 65536) * 17179869184 
		+ (floor(y / size) + 65536) * 131072 
		+ floor(z / size) + 65536
end

-- true the first time it's called for a cell with a given "seen" table
function firstInCell(seen, pos, size)
	if size <= 0 then return true end
	local key = cellKey(pos[1], pos[2], pos[3], size)
	if seen[key] then return false end
	seen[key] = true
	return true
end

-- Old fires make room for new ones. Teardown doesn't tell how old a fire is, so first it's the
-- ones that were started here longest ago. Those spread, so after that it's whatever burns 
-- farthest out in some direction, unless something was lit there just now.
function putOutOldFires(amount)
	if #litFires > VALUES.MAX_FIRES then table.remove(litFires, 1) end
	local removed = 0
	local now = GetTime()
	local reach = VALUES.OLD_FIRE_REACH
	for i=1, VALUES.OLD_FIRE_TRIES do
		if removed >= amount then break end
		local pos = nil
		if #litFires > 0 and now - litFires[1].time > VALUES.OLD_FIRE then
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
		if now - fire.time > VALUES.OLD_FIRE then return false end
		if VecLength(VecSub(fire.pos, pos)) < VALUES.OLD_FIRE_REACH * 2 then return true end
	end
	return false
end

-- Teardown only allows a number of fires at the same time, and puts out the oldest when there 
-- are more. Lighting everything the fireball touches replaces the fires over and over, until
-- none of them had the time to spread. So only light a few, spaced apart, and let Teardown 
-- spread them.
function lightFiresTick()
	if harmless then fireSpots, relightSpots = {}, {} end
	local random = math.random
	if #fireSpots == 0 and #relightSpots == 0 then return end
	-- other mods may have set it higher
	if GetInt("game.fire.maxcount") < VALUES.MAX_FIRES then SetInt("game.fire.maxcount", VALUES.MAX_FIRES) end

	local burning = GetFireCount()
	-- more than Teardown normally allows, so there really is more room
	if burning > VALUES.NORMAL_MAX_FIRES * 1.1 then moreFiresAllowed = true end
	local allowed = VALUES.NORMAL_MAX_FIRES * 0.75
	if moreFiresAllowed then allowed = VALUES.MAX_FIRES * 0.75 end

	if #fireSpots > 0 then
		burning = burning - putOutOldFires(burning + TOOL.firesPerTick.value - allowed)
	end
	for i=1, TOOL.firesPerTick.value do
		if #fireSpots == 0 or burning >= allowed then break end
		local pos = table.remove(fireSpots, random(1, #fireSpots))
		if not QueryClosestFire(pos, VALUES.FIRE_SPACING) then
			SpawnFire(pos)
			litFires[#litFires + 1] = {pos = pos, time = GetTime()}
			burning = burning + 1
			if #relightSpots < VALUES.NORMAL_MAX_FIRES then
				relightSpots[#relightSpots + 1] = {pos = pos, ticks = random(120, 360)}
			end
		end
	end
	fireSpots = {}

	-- The fireball burns away surfaces, and fires with them. So try once more after it's gone.
	for i=#relightSpots, 1, -1 do
		local spot = relightSpots[i]
		spot.ticks = spot.ticks - 1
		if spot.ticks <= 0 then
			table.remove(relightSpots, i)
			if burning < allowed and not QueryClosestFire(spot.pos, VALUES.FIRE_SPACING) then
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

-- Hot gas drags along what's next to it, so fire sticks together. Compares every spark with 
-- all others would be too slow, so sparks are counted in a grid. Each cell gets the averages of 
-- itself and the cells around it: where the fire is, how it moves and how hot it is.
function measureNeighbors(size)
	local max = math.max
	local cells, list = {}, {}
	for e=1, #fireballs do
		local sparks = fireballs[e].sparks
		for i=1, #sparks do
			local spark = sparks[i]
			local pos, dir, speed = spark.pos, spark.dir, spark.speed
			local key = cellKey(pos[1], pos[2], pos[3], size)
			local cell = cells[key]
			if cell == nil then
				cell = {key = key, count = 0, x = 0, y = 0, z = 0, vx = 0, vy = 0, vz = 0, heat = 0}
				cells[key] = cell
				list[#list + 1] = cell
			end
			cell.count = cell.count + 1
			cell.x, cell.y, cell.z = cell.x + pos[1], cell.y + pos[2], cell.z + pos[3]
			cell.vx, cell.vy, cell.vz = cell.vx + dir[1] * speed, cell.vy + dir[2] * speed, cell.vz + dir[3] * speed
			cell.heat = cell.heat + spark.heat
		end
	end
	local result = {}
	for i=1, #list do
		local key = list[i].key
		local count, x, y, z, vx, vy, vz, heat = 0, 0, 0, 0, 0, 0, 0, 0
		-- Hot gas has a higher pressure. It pushes to where the pressure is lower, so away from 
		-- the hot and dense parts and in to the open.
		local pressure, pushX, pushY, pushZ, filled = 0, 0, 0, 0, 0
		for ix=-1, 1 do
			for iy=-1, 1 do
				-- the same steps as in cellKey
				local row = key + ix * 17179869184 + iy * 131072
				for iz=-1, 1 do
					local cell = cells[row + iz]
					if cell ~= nil then
						count = count + cell.count
						x, y, z = x + cell.x, y + cell.y, z + cell.z
						vx, vy, vz = vx + cell.vx, vy + cell.vy, vz + cell.vz
						heat = heat + cell.heat
						filled = filled + 1
						pressure = pressure + cell.heat
						pushX, pushY, pushZ = pushX - ix * cell.heat, pushY - iy * cell.heat, pushZ - iz * cell.heat
					end
				end
			end
		end
		result[key] = {
			count = count, x = x / count, y = y / count, z = z / count, 
			vx = vx / count, vy = vy / count, vz = vz / count, heat = heat / count, 
			pushX = pushX / max(pressure, 0.01), pushY = pushY / max(pressure, 0.01), pushZ = pushZ / max(pressure, 0.01), 
			open = 1 - filled / 27 -- how much of the space around it is still empty
		}
	end
	return result
end

harmless = false -- when it only looks like an explosion, for the test series

-- simlate all interative effects with sparks and fireballs
function simulationTick(dt)
	lightFiresTick()
	litSparks = {}
	if #fireballs == 0 then 
		allSparks = {}
		sights = {}
		return 
	end

	-- options can't change during a tick, so look them up once
	local random, sqrt, exp, max, min = math.random, math.sqrt, math.exp, math.max, math.min
	local ceil, floor = math.ceil, math.floor
	local holeSoft = TOOL.sparkHoleVoxelsSoft.value / 10
	local holeMedium = TOOL.sparkHoleVoxelsMedium.value / 10
	local holeHard = TOOL.sparkHoleVoxelsHard.value / 10
	local makesHoles = max(holeSoft, holeMedium, holeHard) > 0
	local deathSpeed = TOOL.sparkDeathSpeed.value
	local wakeDrag = TOOL.debrisDrag.value
	local flowGrip = TOOL.sparkSpeedReduction.value
	local ignitionRadius = TOOL.ignitionRadius.value
	local ignitionFreq = max(TOOL.ignitionFreq.value, 1)
	local hurtThreshold = TOOL.sparkHurt.value
	local spawnsLower = TOOL.sparkSpawnsLower.value
	local spawnsUpper = max(TOOL.sparkSpawnsUpper.value, spawnsLower)
	local splitDirVariation = TOOL.sparkSplitDirVariation.value
	local splitSpeedVariation = TOOL.sparkSplitSpeedVariation.value
	local splitFreqInc = TOOL.sparkSplitFreqInc.value
	local splitFreqEnd = max(TOOL.sparkSplitFreqEnd.value, 1)
	local sparksLimit = TOOL.sparksSimulation.value
	local surfaceGap = VALUES.SURFACE_GAP
	local cooling = max(TOOL.fireballCooling.value, 1)
	local calmSpeed = VALUES.CALM_SPEED
	local perSecond = VALUES.TICKS_PER_SECOND
	local slideBurnFreq = VALUES.SLIDE_BURN_FREQ
	local holeSize = PERF.HOLE_MERGE_SIZE
	local paintSize = PERF.PAINT_MERGE_SIZE

	local stickiness = TOOL.fireStickiness.value
	local stickSize = VALUES.STICK_SIZE
	local neighbors = stickiness > 0 and measureNeighbors(stickSize) or nil

	local crowded = max(#allSparks * VALUES.BUDGET_CROWD, 1)
	local insulated = max(#allSparks * VALUES.THIN, 1) -- sparks nearby, to keep the cold out

	findRebounds()

	local newSparks = {}
	local newCount = 0
	local liveSparks = {} -- sparks that get a fire puff and light this tick
	local holesMade = {}
	local paintsMade = {}
	local totalHurt = 0
	local player_pos = GetPlayerTransform().pos
	local playerX, playerY, playerZ = player_pos[1], player_pos[2], player_pos[3]

	findLooks()
	for e=1, #fireballs do
		local fireball = fireballs[e]
		local sparkCount = #fireball.sparks
		local center = fireball.center
		local cx, cy, cz = center[1], center[2], center[3]
		local axisX, axisY, axisZ = fireball.axisX, fireball.axisY, fireball.axisZ
		local ringRadius = fireball.ringRadius
		local ringSq = ringRadius * ringRadius
		local velX, velY, velZ = fireball.velX, fireball.velY, fireball.velZ
		local meanHeat = max(fireball.heat, 0.05)
		local rolled = fireball.rolled
		local confined = fireball.confined
		local riseSpeed, rollSpeed, growth = fireball.riseSpeed, fireball.rollSpeed, fireball.growth
		-- stops when the ring gets flat, or it would end up as a disc
		local flatness = bracket_value((fireball.halfHeight / ringRadius - 0.35) * 4, 1, 0)
		-- objects only leave a wake once the pressure is gone
		local blast = getBlast(fireball.group)
		fireball.blast = blast
		local pressure = blast ~= nil and blast.strength or 0
		local fireballWakes = pressure < 0.5 and findWakes(fireball, wakeDrag * (1 - pressure)) or {}
		local budget = budgets[fireball.group]
		local power = budget ~= nil and pressure < 0.5 and budget.left or 0
		fireball.power = power
		local lifted = max(velX * axisX + velY * axisY + velZ * axisZ, 0) * (1 - pressure)
		local pushed = min(power * 4, 1) -- until almost everything is spent
		local spent = 0
		local corePull = VALUES.RING_GATHER * math.abs(rollSpeed) / ringRadius * flatness
		for s = 1, sparkCount do
			local spark = fireball.sparks[s]
			local pos = spark.pos
			local sparkStillAlive = true
			-- Something else than the fireball carries it: a passing object, or its own speed
			local driven = max(spark.dragged, spark.drawn)
			-- Evolve the spark
			spark.risen = spark.risen + lifted
			-- Fizzling verses splitting are the fundimental opposing lifespan forces
			-- fizzling, when a spark dies spontaneously
			-- the sparks further away from the hottest part of the fireball will die out
			-- faster than the closer ones. That's the center at first, and the core of 
			-- the ring once the fireball has rolled up
			local relX, relY, relZ = pos[1] - cx, pos[2] - cy, pos[3] - cz
			local distSq = relX * relX + relY * relY + relZ * relZ
			local height = relX * axisX + relY * axisY + relZ * axisZ -- along the axis
			local outSq = max(distSq - height * height, 0) -- away from the axis, squared
			local ringOffset = sqrt(outSq) - ringRadius
			local coreSq = ringOffset * ringOffset + height * height -- from the core of the ring, squared
			local heatDistSq = (1 - rolled) * distSq + rolled * coreSq
			-- trapped fire keeps its heat, all through the space it fills
			if spark.ticksTrapped > 0 then heatDistSq = heatDistSq * (1 - confined * 0.9) end
			-- and so does fire that something else carries, however far it went
			heatDistSq = heatDistSq * (1 - 0.8 * driven)
			local fizzleFreq = spark.fizzleFreq
			-- a few leftover sparks of an old fireball go out soon
			if sparkCount < 40 and fireball.age > cooling then fizzleFreq = fizzleFreq * 0.2 end
			-- the same for fire that ended up far away from the rest
			if distSq > ringSq * 6 and driven < 0.3 then fizzleFreq = fizzleFreq * 0.3 end
			local chance = max(ceil(fizzleFreq / (1 + heatDistSq / ringSq)), 1)
			if random(1, chance) == 1 then
				sparkStillAlive = false
			end
			
			-- Sparks are carried by the flow of hot air in the fireball (see calcFireballFlow).
			-- The roll goes up through the middle, out over the top, down the outside and
			-- back in underneath, circling the ring at ringRadius from the axis.
			local roll = rollSpeed * exp(-distSq / ringSq)
			local outward = roll * height / ringSq + growth
			local upward = riseSpeed + roll * (1 - outSq / ringSq) - (outward - growth) * height
			-- Hot gas is light, so the spin draws it in to the core of the ring. Fades 
			-- near the axis, where there's no single nearest point on the ring.
			local pull = corePull * outSq / (outSq + ringSq)
			local gather = pull * (ringRadius / max(sqrt(outSq), 0.01) - 1)
			outward = outward + gather
			upward = upward - (pull + gather) * height
			if spark.ticksTrapped > 0 then
				-- each spark has its own place in the layer under the ceiling
				local target = fireball.ceilingHeight ~= nil and fireball.ceilingHeight - spark.layer * fireball.layerDepth or height
				local settle = bracket_value((target - height) * 0.1, 0.15, -0.15)
				upward = upward * (1 - confined) + (settle - growth * height) * confined
				spark.ticksTrapped = spark.ticksTrapped - 1
			end
			local flowX = relX * outward + axisX * upward
			local flowY = relY * outward + axisY * upward
			local flowZ = relZ * outward + axisZ * upward
			if confined > 0 and spark.ticksTrapped > 0 then
				-- it churns around in there
				local churn = VALUES.TRAPPED_CHURN * confined
				flowX = flowX + (random() * 2 - 1) * churn
				flowY = flowY + (random() * 2 - 1) * churn
				flowZ = flowZ + (random() * 2 - 1) * churn
			end

			if pressure > 0 then
				-- Every spark has its own place in the wave, from deep inside to right behind the front
				if spark.blastDir == nil or spark.blastMeasured ~= blast.measured then
					-- there may be more room somewhere else by now
					local at = spark.blastDir
					if at == nil or random() > (blast.room[at] / (blast.size * blast.stretch)) ^ 2 then
						at = pickBlastDir(blast)
						spark.blastDir = at
					end
					spark.blastMeasured = blast.measured
				end
				local at = spark.blastDir
				local out = BLAST_DIRS[at]
				local place = blast.radius / blast.size * blast.room[at] * (0.3 + 0.7 * spark.layer ^ 0.4)
				local pushX = (blast.cx + (out[1] + spark.blastX) * place - pos[1]) * 0.35
				local pushY = (blast.cy + (out[2] + spark.blastY) * place - pos[2]) * 0.35
				local pushZ = (blast.cz + (out[3] + spark.blastZ) * place - pos[3]) * 0.35
				flowX = flowX + (pushX - flowX) * pressure
				flowY = flowY + (pushY - flowY) * pressure
				flowZ = flowZ + (pushZ - flowZ) * pressure
				-- Gas that goes further than it would in the open is drawn out. (In the open this is 0.) 
				-- That's also where it starts to mix with the air.
				local past = max(VecLength({pos[1] - blast.cx, pos[2] - blast.cy, pos[3] - blast.cz}) - blast.size, 0)
				spark.drawn = bracket_value(blast.room[at] / blast.size - 1, 1, 0) * exp(-past / VALUES.MIX_LENGTH)
			else
				spark.drawn = spark.drawn * exp(-spark.speed / VALUES.MIX_LENGTH)
			end

			-- the spark loses some of its own speed and picks up that of the flow
			local dir, speed = spark.dir, spark.speed
			-- unless it's driven by something else
			local grip = flowGrip * (1 - 0.85 * driven)
			grip = grip + (1 - grip) * pressure
			local kept = 1 - grip
			local dirX = dir[1] * speed * kept + flowX * grip
			local dirY = dir[2] * speed * kept + flowY * grip
			local dirZ = dir[3] * speed * kept + flowZ * grip
			speed = sqrt(dirX * dirX + dirY * dirY + dirZ * dirZ)
			if speed > 0 then
				dirX, dirY, dirZ = dirX / speed, dirY / speed, dirZ / speed
			else
				dirX, dirY, dirZ = 0, 0, 1
			end

			-- stick to the fire around it (see measureNeighbors)
			local exposed = VALUES.EXPOSED
			local near = neighbors ~= nil and neighbors[cellKey(pos[1], pos[2], pos[3], stickSize)] or nil
			if near ~= nil and near.count > 3 then
				local stick = stickiness * (1 - pressure) * (1 - driven)
				-- move along with it
				local along = stick * VALUES.STICK_ALONG
				-- Where there's not much fire, go to where there's more. Dense and hot pockets do the 
				-- opposite: they expand. So it holds together without shrinking to a clump.
				local dense = near.count / (sparkCount * VALUES.STICK_DENSE + 8)
				local pull = stick * VALUES.STICK_PULL * max(1 - dense * 1.5, 0)
				-- The hotter it is, the harder it pushes.
				-- A small explosion has less gas, so it doesn't get as far.
				local expand = stick * VALUES.EXPAND * spark.heat * min(dense, 1.5) * spark.scale ^ 3
				-- pockets that are hotter than the rest rise faster, and cooler ones stay behind
				local lift = stick * VALUES.STICK_LIFT * riseSpeed * bracket_value(near.heat / meanHeat - 1, 1, -1)
				local vx, vy, vz = dirX * speed, dirY * speed, dirZ * speed
				vx = vx + (near.vx - vx) * along + (near.x - pos[1]) * pull + axisX * lift + near.pushX * expand
				vy = vy + (near.vy - vy) * along + (near.y - pos[2]) * pull + axisY * lift + near.pushY * expand
				vz = vz + (near.vz - vz) * along + (near.z - pos[3]) * pull + axisZ * lift + near.pushZ * expand
				speed = max(sqrt(vx * vx + vy * vy + vz * vz), 0.0001)
				dirX, dirY, dirZ = vx / speed, vy / speed, vz / speed
				-- and share the heat
				spark.heat = spark.heat + (near.heat - spark.heat) * stick * VALUES.STICK_HEAT
				-- Gas cools when it expands, and when it mixes with the cold air around it. So the 
				-- inside stays hot and the outside turns to soot, until something hot pushes through.
				exposed = near.open * (1 - pressure)
			end

			-- Spend what's left of the explosion: go on in the same direction, or to where there's less 
			-- fire. A spark that ran in to something can't, so the others get more of it.
			if power > 0.001 and near ~= nil then
				-- there's only pressure where it's crowded, not for a few sparks on their own
				local crowd = min(near.count / crowded, 1)
				local fast = VALUES.BUDGET_SPEED * sqrt(power) * crowd
				spark.drawn = max(spark.drawn, pushed * crowd)
				local turn = VALUES.BUDGET_TURN
				local vx, vy, vz = dirX + near.pushX * turn, dirY + near.pushY * turn, dirZ + near.pushZ * turn
				local wall = spark.surfaceNormal
				if wall ~= nil then
					-- there's no fire inside of a wall, but it can't go there. It gets pushed off.
					local inward = min(vx * wall[1] + vy * wall[2] + vz * wall[3], 0) - VALUES.BUDGET_BOUNCE
					vx, vy, vz = vx - wall[1] * inward, vy - wall[2] * inward, vz - wall[3] * inward
				end
				local length = max(sqrt(vx * vx + vy * vy + vz * vz), 0.0001)
				local more = max(fast - speed, 0) * VALUES.BUDGET_PUSH
				vx, vy, vz = dirX * speed + vx / length * more, dirY * speed + vy / length * more, dirZ * speed + vz / length * more
				speed = max(sqrt(vx * vx + vy * vy + vz * vz), 0.0001)
				dirX, dirY, dirZ = vx / speed, vy / speed, vz / speed
				-- it's used up by sparks that fly free. The ones that run in to things leave it to them.
				spent = spent + speed * min(spark.ticksOffSurface / VALUES.BUDGET_FREE, 1)
			end

			local vx, vy, vz = rebound(spark.group, pos[1], pos[2], pos[3], dirX * speed, dirY * speed, dirZ * speed, perSecond, 1)
			speed = max(sqrt(vx * vx + vy * vy + vz * vz), 0.0001)
			dirX, dirY, dirZ = vx / speed, vy / speed, vz / speed

			-- get dragged along behind objects that fly by (see findWakes)
			local dragged = spark.dragged * 0.96
			for w=1, #fireballWakes do
				local wake = fireballWakes[w]
				local wx, wy, wz = pos[1] - wake.x, pos[2] - wake.y, pos[3] - wake.z
				local behind = -(wx * wake.dirX + wy * wake.dirY + wz * wake.dirZ)
				if behind > -wake.radius and behind < wake.length then
					-- from the path of the object to the spark
					wx, wy, wz = wx + wake.dirX * behind, wy + wake.dirY * behind, wz + wake.dirZ * behind
					local sideSq = wx * wx + wy * wy + wz * wz
					if sideSq < wake.widthSq * 4 then
						-- The further behind, the weaker. Not every spark follows as easily, so the 
						-- trail gets thinner towards the object.
						local strength = min(1 - max(behind, 0) / wake.length, 1) * wake.strength * (0.3 + 0.7 * spark.layer)
						local pull = min(strength * exp(-sideSq / wake.widthSq) * 0.7, 0.95)
						local suction = min(strength * exp(-sideSq / (wake.widthSq * 2)) * 0.08, 0.3)
						dirX, dirY, dirZ = dirX * speed, dirY * speed, dirZ * speed
						-- it only speeds fire up, and only in the direction the object goes
						local slower = max(wake.speed - (dirX * wake.dirX + dirY * wake.dirY + dirZ * wake.dirZ), 0) * pull
						dirX = dirX + wake.dirX * slower - wx * suction
						dirY = dirY + wake.dirY * slower - wy * suction
						dirZ = dirZ + wake.dirZ * slower - wz * suction
						speed = max(sqrt(dirX * dirX + dirY * dirY + dirZ * dirZ), 0.0001)
						dirX, dirY, dirZ = dirX / speed, dirY / speed, dirZ / speed
						dragged = max(dragged, min(pull * 1.6, 1))
					end
				end
			end
			spark.dragged = dragged

			-- Moving gas keeps mixing and burning, and gas that's left behind cools down and turns 
			-- to soot. How much it moves is compared to the fireball as a whole.
			local stirX, stirY, stirZ = dirX * speed - velX, dirY * speed - velY, dirZ * speed - velZ
			local stir = sqrt(stirX * stirX + stirY * stirY + stirZ * stirZ) * perSecond
			spark.stir = spark.stir + (stir - spark.stir) * 0.1
			local still = calmSpeed / (calmSpeed + spark.stir)
			-- small bits and trails behind objects lose their heat much faster
			local loss = (0.12 + 1.1 * still ^ 1.5 * spark.age / cooling) / cooling
			loss = loss * (1 + VALUES.AIR_COOLING * (exposed - VALUES.EXPOSED))
			loss = loss + VALUES.FRAGMENT_COOLING * ((1 - fireball.mass) * (1 - pressure) + spark.dragged * 0.5)
			loss = loss * (1 - 0.8 * pushed) -- it stays hot under pressure
			-- Fire with other fire around it is insulated. Without, cold air gets through it, and more 
			-- of it when it moves.
			if near ~= nil then 
				loss = loss + max(1 - near.count / insulated, 0) * (VALUES.THIN_LOSS + speed * VALUES.THIN_COOLING)
				speed = max(speed / (1 + VALUES.AIR_DRAG * speed * max(1 - near.count / crowded, 0) ^ 2), 0.0001)
			end
			spark.heat = spark.heat * (1 - min(loss, 1))

			-- See what's in the way of where it's going
			dir = {dirX, dirY, dirZ}
			local travel = speed
			-- Looking takes long. So look further ahead, and only look again when it gets to the end of 
			-- that, or when it turned away from it. In the open that's hardly ever.
			local hit, dist, normal, shape = false
			local need = speed + surfaceGap
			local lookX, lookY, lookZ = dirX - spark.lookX, dirY - spark.lookY, dirZ - spark.lookZ
			spark.astray = spark.astray + sqrt(lookX * lookX + lookY * lookY + lookZ * lookZ) * speed
			if spark.clear < need or spark.astray > VALUES.ASTRAY then
				local ahead = speed * VALUES.LOOK_AHEAD + surfaceGap
				hit, dist, normal, shape = QueryRaycast(pos, dir, ahead, 0.025)
				spark.clear = hit and dist or ahead
				spark.lookX, spark.lookY, spark.lookZ, spark.astray = dirX, dirY, dirZ, 0
				if hit and dist > need then hit = false end
			end
			spark.clear = spark.clear - speed
			if hit then
				-- Burn the surface when landing on it, and only now and then while moving along 
				-- it. Sparks split from the same parent hit the same spot, so repeats within 
				-- a tick are skipped.
				if not harmless and (spark.ticksOffSurface > 10 or random(1, slideBurnFreq) == 1) then
					if makesHoles and firstInCell(holesMade, pos, holeSize) then
						-- the more pressure is behind it, the deeper it goes
						local bite = 1 + power * VALUES.BUDGET_BITE
						MakeHole(pos, holeSoft * bite, holeMedium * bite, holeHard * bite)
					end
					if firstInCell(paintsMade, pos, paintSize) then
						Paint(pos, 0.8, "explosion")
					end
				end
				pos, dir, speed, travel = slideAlong(spark, pos, dir, speed, dist, normal, shape, fireball)
				spark.ticksOffSurface = 0
				spark.clear = 0 -- it went another way
			else
				spark.surfaceNormal = nil
				spark.ticksOffSurface = spark.ticksOffSurface + 1
			end
			spark.pos = pos
			spark.dir = dir
			spark.speed = max(speed, deathSpeed)

			-- hurt the player if too close (applied once, after all sparks)
			local px, py, pz = playerX - pos[1], playerY - pos[2], playerZ - pos[3]
			local playerDist = sqrt(px * px + py * py + pz * pz)
			if playerDist < ignitionRadius then
				local hurt_n = 1 - sqrt(playerDist / ignitionRadius)
				if hurt_n > hurtThreshold then
					totalHurt = totalHurt + hurt_n
				end
			end

			-- splitting into new sparks
			if spark.splitsRemaining < 1 then 
				sparkStillAlive = false
			elseif random(1, max(spark.splitFreq, 1)) == 1 then
				for i=1, random(spawnsLower, spawnsUpper) do
					if spark.splitsRemaining > 0 then
						spark.splitsRemaining = spark.splitsRemaining - 1
						newCount = newCount + 1
						newSparks[newCount] = splitSpark(spark, fireball, splitDirVariation, splitSpeedVariation) -- will be assigned to a fireball next tick
					end
				end
			end

			-- do some culling
			while newCount > sparksLimit do
				table.remove(newSparks, random(1, newCount))
				newCount = newCount - 1
			end

			if sparkStillAlive and spark.speed > deathSpeed then
				-- the old spark continues on
				spark.pos = {pos[1] + dir[1] * travel, pos[2] + dir[2] * travel, pos[3] + dir[3] * travel}
				-- it doesn't get older while there's energy left to spend
				spark.age = spark.age + 1 - pushed
				spark.splitFreq = floor(min(spark.splitFreq + splitFreqInc, splitFreqEnd))
				newCount = newCount + 1
				newSparks[newCount] = spark -- will be assigned to a fireball next tick
				liveSparks[#liveSparks + 1] = spark
				spark.fireball = fireball
			else
				-- Burned out: it becomes a puff of soot. That's in the same flow as the burning gas, but 
				-- it lost the heat that made it rise. So it falls behind, and the air that rushes in 
				-- under the fireball draws it in to a trail.
				local lift = VALUES.SOOT_LIFT * VALUES.TICKS_PER_SECOND * fireball.spread
				local flowX, flowY, flowZ = gasFlow(fireball, pos)
				local along = VALUES.SOOT_FLOW
				-- air has to come in from the sides to fill the space that the fireball leaves behind
				local inward = 0
				if height < ringRadius * 0.3 then
					inward = VALUES.SOOT_INFLOW * max(velX * axisX + velY * axisY + velZ * axisZ, 0) * perSecond / ringRadius * (1 - confined)
				end
				local sideX, sideY, sideZ = relX - axisX * height, relY - axisY * height, relZ - axisZ * height
				spark.smokeVelocity = {
					velX * lift + flowX * along - sideX * inward, 
					velY * lift + flowY * along - sideY * inward, 
					velZ * lift + flowZ * along - sideZ * inward
				}
				smoke[#smoke + 1] = spark
			end
		end

		if spent > 0 then budget.left = max(budget.left - spent / #allSparks / VALUES.BUDGET_REACH, 0) end

		-- spawn fire
		for probe=1, sparkCount do
			if random(1, ignitionFreq) == 1 then
				local ign_probe_dir = random_vec(1)
				local ign_probe_hit, ign_probe_dist, ign_probe_normal, ign_probe_shape = QueryRaycast(fireball.center, ign_probe_dir, ignitionRadius)
				if ign_probe_hit then
					local ign_probe_pos = VecAdd(fireball.center, VecScale(ign_probe_dir, ign_probe_dist))
					local mat = GetShapeMaterialAtPosition(ign_probe_shape, ign_probe_pos)
					if mat == "glass" then
						if not harmless then MakeHole(ign_probe_pos, 0.2) end
					else
						fireSpots[#fireSpots + 1] = ign_probe_pos
						local ign_dir = random_vec(1)
						local ign_hit, ign_dist = QueryRaycast(ign_probe_pos, ign_dir, ignitionRadius)
						if ign_hit then
							local ign_pos = VecAdd(ign_probe_pos, VecScale(ign_dir, ign_dist))
							fireSpots[#fireSpots + 1] = ign_pos
						end
					end
				end
			end
		end
	end

	makeFirePuffs(liveSparks)
	litSparks = liveSparks
	if totalHurt > 0 and not harmless then
		SetPlayerHealth(GetPlayerHealth() - (totalHurt * VALUES.SPARK_HURT_SCALE))
	end
	allSparks = newSparks
end

-- Fire can't go through a surface, so it spreads out along it. Returns the new position, 
-- direction and speed of the spark, and how far it can move this tick.
function slideAlong(spark, pos, dir, speed, dist, normal, shape, fireball)
	local sqrt = math.sqrt
	local nx, ny, nz = normal[1], normal[2], normal[3]
	if nx * nx + ny * ny + nz * nz < 0.5 then
		-- Inside of something solid, so there's no surface to follow. Go back to the rest of the 
		-- fire, or it could come out on the other side.
		spark.surfaceNormal = nil
		local back = VecSub(fireball.heart, pos)
		if VecLength(back) < 0.1 then back = VecScale(dir, -1) end
		speed = math.max(speed, 0.2)
		return pos, VecNormalize(back), speed, speed
	end

	-- motion compared to the surface, which may be moving too. Sparks work in meters per 
	-- tick and bodies in meters per second.
	local bodyX, bodyY, bodyZ = 0, 0, 0
	local body = GetShapeBody(shape)
	if body ~= nil and body ~= 0 then
		local velocity = GetBodyVelocity(body)
		local bodySpeed = VecLength(velocity)
		if bodySpeed > 0 then
			local scale = math.min(1, VALUES.WAKE_MAX_SPEED / bodySpeed) / VALUES.TICKS_PER_SECOND / tempo
			bodyX, bodyY, bodyZ = velocity[1] * scale, velocity[2] * scale, velocity[3] * scale
		end
	end
	local x, y, z = dir[1] * speed - bodyX, dir[2] * speed - bodyY, dir[3] * speed - bodyZ

	-- take out the part that goes in to the surface
	local facing = dir[1] * nx + dir[2] * ny + dir[3] * nz
	if facing > 0 then nx, ny, nz, facing = -nx, -ny, -nz, -facing end
	local impact = math.max(-(x * nx + y * ny + z * nz), 0)
	x, y, z = x + nx * impact, y + ny * impact, z + nz * impact
	-- what stops the fire gets pushed by it
	if not harmless and fireball.power > 0 and impact > 0 and body ~= nil and body ~= 0 then
		local push = -impact * fireball.power * VALUES.BUDGET_SHOVE
		ApplyBodyImpulse(body, pos, {nx * push, ny * push, nz * push})
	end

	-- and turn some of it in to spreading, away from the middle of the fireball
	local center = fireball.center
	local outX, outY, outZ = pos[1] - center[1], pos[2] - center[2], pos[3] - center[3]
	local along = outX * nx + outY * ny + outZ * nz
	outX, outY, outZ = outX - nx * along, outY - ny * along, outZ - nz * along
	local outLength = sqrt(outX * outX + outY * outY + outZ * outZ)
	if outLength > 0.01 then
		local spread = impact * VALUES.SURFACE_SPREAD / outLength
		x, y, z = x + outX * spread, y + outY * spread, z + outZ * spread
	end
	x, y, z = x + bodyX, y + bodyY, z + bodyZ

	if nx * fireball.axisX + ny * fireball.axisY + nz * fireball.axisZ < -0.5 then
		spark.ticksTrapped = VALUES.TRAPPED_TICKS
	end

	-- stay a little off the surface
	local lift = math.max(VALUES.SURFACE_GAP + dist * facing, 0)
	local newPos = {pos[1] + nx * lift, pos[2] + ny * lift, pos[3] + nz * lift}
	local newSpeed = sqrt(x * x + y * y + z * z)
	spark.surfaceNormal = {nx, ny, nz}
	if newSpeed == 0 then return newPos, dir, 0, 0 end

	-- In a corner, stop short of the second surface and turn away from the first one. That's 
	-- how fire that spreads along a ceiling comes down the walls.
	local newDir = {x / newSpeed, y / newSpeed, z / newSpeed}
	local blocked, blockedDist, blockedNormal = QueryRaycast(newPos, newDir, newSpeed + 0.05, 0.025)
	if blocked then
		local travel = math.max(blockedDist - 0.05, 0)
		local bx, by, bz = blockedNormal[1], blockedNormal[2], blockedNormal[3]
		local into = math.abs(x * bx + y * by + z * bz)
		x, y, z = x + bx * into + nx * into, y + by * into + ny * into, z + bz * into + nz * into
		local turnedSpeed = sqrt(x * x + y * y + z * z)
		newPos = {newPos[1] + newDir[1] * travel, newPos[2] + newDir[2] * travel, newPos[3] + newDir[3] * travel}
		if turnedSpeed == 0 then return newPos, newDir, 0, 0 end
		return newPos, {x / turnedSpeed, y / turnedSpeed, z / turnedSpeed}, turnedSpeed, 0
	end
	return newPos, newDir, newSpeed, newSpeed
end

-- Where a new spark starts, and its direction. If they all started where their parent is, 
-- families of sparks would travel together and look like the branches of a tree. In a ring 
-- the flow is the same all the way around, so a new spark can start anywhere around the 
-- axis, at the same height and distance from it. This fills the ring in evenly.
function spreadAroundRing(source, fireball)
	local pos, dir = source.pos, source.dir
	local angle = (math.random() * 2 - 1) * math.pi * fireball.spread
	if angle == 0 then return pos, dir end
	local center = fireball.center
	local ax, ay, az = fireball.axisX, fireball.axisY, fireball.axisZ
	if fireball.rolled == 0 then
		-- no gravity, so no ring. The flow is the same in all directions
		local axis = VecNormalize(random_vec(1))
		ax, ay, az = axis[1], axis[2], axis[3]
	end
	local cosA, sinA = math.cos(angle), math.sin(angle)
	local x, y, z = rotateAround(pos[1] - center[1], pos[2] - center[2], pos[3] - center[3], ax, ay, az, cosA, sinA)
	local newPos = {center[1] + x, center[2] + y, center[3] + z}
	-- don't let fire through walls
	local mx, my, mz = newPos[1] - pos[1], newPos[2] - pos[2], newPos[3] - pos[3]
	local distance = math.sqrt(mx * mx + my * my + mz * mz)
	if distance < 0.05 then return pos, dir end
	if QueryRaycast(pos, {mx / distance, my / distance, mz / distance}, distance) then return pos, dir end
	return newPos, {rotateAround(dir[1], dir[2], dir[3], ax, ay, az, cosA, sinA)}
end

-- rotate a vector around a unit length axis
function rotateAround(x, y, z, ax, ay, az, cosA, sinA)
	local along = (x * ax + y * ay + z * az) * (1 - cosA)
	return x * cosA + (ay * z - az * y) * sinA + ax * along,
		y * cosA + (az * x - ax * z) * sinA + ay * along,
		z * cosA + (ax * y - ay * x) * sinA + az * along
end

-- a new spark from an existing one, going in a similar direction
function splitSpark(source, fireball, dirVariation, speedVariation)
	local random = math.random
	local pos, dir = spreadAroundRing(source, fireball)
	local x = dir[1] + (random() * dirVariation * 2) - dirVariation
	local y = dir[2] + (random() * dirVariation * 2) - dirVariation
	local z = dir[3] + (random() * dirVariation * 2) - dirVariation
	local length = math.sqrt(x * x + y * y + z * z)
	if length > 0 then
		x, y, z = x / length, y / length, z / length
	else
		x, y, z = 0, 0, 1
	end
	return {
		pos = pos,
		dir = {x, y, z},
		-- goes the same way in the pressure wave as its parent, or it looks for another way
		blastDir = random() < 0.7 and source.blastDir or nil,
		blastMeasured = source.blastMeasured,
		blastX = random() * 0.24 - 0.12,
		blastY = random() * 0.24 - 0.12,
		blastZ = random() * 0.24 - 0.12,
		speed = vary_by_percentage(source.splitSpeed, speedVariation),
		splitsRemaining = source.splitsRemaining,
		impulse = source.impulse,
		fizzleFreq = source.fizzleFreq,
		splitSpeed = source.splitSpeed,
		splitFreq = source.splitFreq,
		fireballRadius = source.fireballRadius,
		fireballSparksMax = source.fireballSparksMax,
		buoyancy = source.buoyancy,
		roll = source.roll,
		expansion = source.expansion,
		scale = source.scale,
		group = source.group,
		lostCount = source.lostCount,
		ticksOffSurface = source.ticksOffSurface,
		ticksTrapped = source.ticksTrapped,
		layer = random(),
		surfaceNormal = source.surfaceNormal,
		-- same gas, so the same as its parent
		heat = source.heat,
		stir = source.stir,
		dragged = source.dragged,
		drawn = source.drawn,
		view = source.view,
		risen = source.risen,
		clear = 0, lookX = 0, lookY = 0, lookZ = 0, astray = 0,
		age = source.age
	}
end

-- the light of a spark goes out as it cools
function sparkBrightness(spark, cooling)
	return math.exp(-spark.age / cooling * 0.75) * spark.heat
end

-- point lights for all sparks, sharing one light between sparks that are close together
function lightSparks(sparks)
	local color = HSVToRGB(TOOL.sparkColor.value)
	local r, g, b = color[1], color[2], color[3]
	-- more sparks make the fire more detailed, but shouldn't make it that much brighter
	local intensity = TOOL.sparkLightIntensity.value * math.min((VALUES.LIGHT_SPARKS / math.max(#sparks, 1)) ^ 0.75, 1)
	local cooling = math.max(TOOL.fireballCooling.value, 1)
	local size = PERF.LIGHT_MERGE_SIZE
	if size <= 0 then
		for i=1, #sparks do
			PointLight(sparks[i].pos, r, g, b, intensity * sparkBrightness(sparks[i], cooling))
		end
		return
	end

	local cells = {}
	local lights = {}
	for i=1, #sparks do
		local pos = sparks[i].pos
		local key = cellKey(pos[1], pos[2], pos[3], size)
		local light = cells[key]
		if light == nil then
			light = {x = 0, y = 0, z = 0, count = 0, power = 0}
			cells[key] = light
			lights[#lights + 1] = light
		end
		light.x = light.x + pos[1]
		light.y = light.y + pos[2]
		light.z = light.z + pos[3]
		light.count = light.count + 1
		light.power = light.power + sparkBrightness(sparks[i], cooling)
	end
	for i=1, #lights do
		local light = lights[i]
		local n = light.count
		PointLight(Vec(light.x / n, light.y / n, light.z / n), r, g, b, intensity * light.power)
	end
end

-- An object that flies through the fire leaves low pressure behind it. That sucks fire in from 
-- the sides, and pulls it along behind the object. Looks up the objects that make the 
-- strongest wakes, and works out what the sparks need to know about each. 
function findWakes(fireball, drag)
	local group = fireball.group
	if drag <= 0 then return {} end
	local bodies = wakes[group]
	-- finding them is slow, so only do that now and then
	if bodies == nil or simulationTicks % VALUES.WAKE_LOOK_INTERVAL == group % VALUES.WAKE_LOOK_INTERVAL then
		local center = fireball.center
		local wide = fireball.ringRadius * 2 + VALUES.WAKE_REACH
		local tall = fireball.halfHeight * 2 + VALUES.WAKE_REACH
		-- the axis can point anywhere, so use the largest
		local reach = math.max(wide, tall)
		local reachVec = Vec(reach, reach, reach)
		local found = QueryAabbBodies(VecSub(center, reachVec), VecAdd(center, reachVec))
		local ranked = {}
		for i=1, #found do
			local speed = VecLength(GetBodyVelocity(found[i]))
			if speed > VALUES.WAKE_MIN_SPEED then
				local lower, upper = GetBodyBounds(found[i])
				local radius = (upper[1] - lower[1] + upper[2] - lower[2] + upper[3] - lower[3]) / 6
				if radius > VALUES.WAKE_MIN_RADIUS then
					ranked[#ranked + 1] = {body = found[i], power = radius * radius * speed}
				end
			end
		end
		table.sort(ranked, function(a, b) return a.power > b.power end)
		bodies = {}
		for i=1, math.min(#ranked, VALUES.MAX_WAKES) do bodies[i] = ranked[i].body end
		wakes[group] = bodies
	end

	local result = {}
	for i=1, #bodies do
		local body = bodies[i]
		if IsHandleValid(body) then
			local velocity = GetBodyVelocity(body)
			local speed = VecLength(velocity)
			if speed > VALUES.WAKE_MIN_SPEED then
				local lower, upper = GetBodyBounds(body)
				local radius = (upper[1] - lower[1] + upper[2] - lower[2] + upper[3] - lower[3]) / 6
				radius = bracket_value(radius, VALUES.WAKE_MAX_RADIUS, VALUES.WAKE_MIN_RADIUS)
				-- fire can't keep up with everything. Sparks work in meters per tick.
				local pulled = math.min(speed, VALUES.WAKE_MAX_SPEED) / VALUES.TICKS_PER_SECOND / tempo
				local x, y, z = (lower[1] + upper[1]) / 2, (lower[2] + upper[2]) / 2, (lower[3] + upper[3]) / 2
				-- Inside of the fireball everything is blown around already. It starts to drag fire
				-- along when it comes out.
				local center = fireball.center
				local dx, dy, dz = x - center[1], y - center[2], z - center[3]
				local out = math.sqrt(dx * dx + dy * dy + dz * dz) / fireball.ringRadius
				result[#result + 1] = {
					x = x, y = y, z = z,
					-- and lets go when it's far away, or there would be lone puffs flying around
					strength = drag * bracket_value(out - 0.6, 1, 0) * bracket_value(VALUES.WAKE_LET_GO - out, 1, 0),
					dirX = velocity[1] / speed, dirY = velocity[2] / speed, dirZ = velocity[3] / speed,
					speed = pulled,
					radius = radius,
					length = radius * 3 + speed * VALUES.WAKE_TIME,
					widthSq = (radius * 1.5 + 0.6) ^ 2
				}
			end
		end
	end
	return result
end

function impulseTick(dt)
	-- impulse the closest shapes (up to the impulseTrials option)
	local radius = TOOL.impulseRad.value
	local trials = TOOL.impulseTrials.value
	for e=1, #fireballs do
		local fireball = fireballs[e]
		if fireball.impulse ~= 0 and not harmless then 
			local center = fireball.center
			local reach = Vec(radius, radius, radius)
			-- one query for everything nearby. Only dynamic shapes can be pushed.
			QueryRequire("physical dynamic")
			local shapes = QueryAabbShapes(VecSub(center, reach), VecAdd(center, reach))
			if #shapes > trials then 
				shapes = closestShapes(shapes, center, trials)
			end
			local power = fireball.impulse * #fireball.sparks * VALUES.IMPULSE_SCALE
			for i=1, #shapes do
				local imp_shape = shapes[i]
				local imp_hit, imp_pos = GetShapeClosestPoint(imp_shape, center)
				if imp_hit then
					local imp_delta = VecSub(imp_pos, center)
					local imp_delta_mag = VecLength(imp_delta)
					if imp_delta_mag <= radius then
						local imp_body = GetShapeBody(imp_shape)
						local imp_n = 1 - imp_delta_mag / radius
						local impulse = VecScale(VecNormalize(imp_delta), imp_n * power)
						-- the center of mass is relative to the body, but the impulse needs a position in the world
						local imp_center = TransformToParentPoint(GetBodyTransform(imp_body), GetBodyCenterOfMass(imp_body))
						ApplyBodyImpulse(imp_body, imp_center, impulse)
					end
				end
			end
		end
	end
end

-- the shapes whose bounding boxes are nearest to a position
function closestShapes(shapes, position, count)
	local ranked = {}
	for i=1, #shapes do
		local lower, upper = GetShapeBounds(shapes[i])
		local distSq = 0
		for axis=1, 3 do
			local d = math.max(lower[axis] - position[axis], position[axis] - upper[axis], 0)
			distSq = distSq + d * d
		end
		ranked[i] = {shape = shapes[i], distSq = distSq}
	end
	table.sort(ranked, function(a, b) return a.distSq < b.distSq end)
	local closest = {}
	for i=1, math.min(count, #ranked) do
		closest[i] = ranked[i].shape
	end
	return closest
end

-- The pressure wave of an explosion. It isn't visible, but for the first moments the fire is 
-- inside of it and can't get ahead of it. That's why explosions start out round. The wave is very 
-- fast at first and slows down a lot, like real ones do. When it's gone, the hot air takes over.
function startBlast(bomb)
	local size = VALUES.BLAST_SIZE * math.sqrt(TOOL.blastSpeed.value + 0.2) * bomb.sparkCount ^ (1 / 3)
	bomb.scale = math.min(size / VALUES.FULL_SIZE, 1)
	-- Surfaces send the wave back, so it moves away from the ground and to the middle of a room
	local pushX, pushY, pushZ = 0, 0, 0
	for axis=1, 3 do
		local dir = Vec(0, 0, 0)
		dir[axis] = 1
		QueryRejectShape(bomb.shape)
		local hit, above = QueryRaycast(bomb.position, dir, size)
		if not hit then above = size end
		dir = Vec(0, 0, 0)
		dir[axis] = -1
		QueryRejectShape(bomb.shape)
		local hitBelow, below = QueryRaycast(bomb.position, dir, size)
		if not hitBelow then below = size end
		-- a ball that rests on the ground, or one in the middle between two surfaces
		local push = (above - below) * VALUES.BLAST_LIFT
		if hit and hitBelow then push = (above - below) * 0.5 end
		if axis == 1 then pushX = push elseif axis == 2 then pushY = push else pushZ = push end
	end
	if not harmless then shoveObjects(bomb, size) end
	budgets[bomb.group] = {left = 0, boxed = 0, size = size, rebound = 0, pull = 0, x = bomb.position[1], y = bomb.position[2], z = bomb.position[3]}
	blasts[bomb.group] = {
		budget = budgets[bomb.group],
		start = simulationTicks,
		size = size,
		x = bomb.position[1], y = bomb.position[2], z = bomb.position[3],
		pushX = pushX, pushY = pushY, pushZ = pushZ
	}
end

-- Directions that are spread evenly over a ball, to look around in
BLAST_DIRS = {}
for i=1, 96 do
	local up = 1 - (i - 0.5) / 48
	local flat = math.sqrt(1 - up * up)
	local around = i * 2.399963
	BLAST_DIRS[i] = {math.cos(around) * flat, up, math.sin(around) * flat}
end

-- An explosion makes the same amount of hot gas wherever it is. So the wave always fills the same 
-- volume: what doesn't fit because of a wall goes further in the directions that are open. In the 
-- open that's a ball, and in a room it bursts out through the windows.
function measureBlastRoom(blast)
	local size = blast.size
	local farthest = size * VALUES.BLAST_STRETCH
	local count = #BLAST_DIRS
	-- from where it ends up, or a ball on the ground would look half blocked at first
	local from = {blast.x + blast.pushX, blast.y + blast.pushY, blast.z + blast.pushZ}
	local room = {}
	for i=1, count do
		local hit, distance = QueryRaycast(from, BLAST_DIRS[i], farthest)
		room[i] = hit and distance or farthest
	end
	-- Look for the distance it has to go in the open directions to get to that volume. Everything 
	-- is the same part of a ball, so the volumes are the distances to the third power.
	local volume = count * size ^ 3
	local lower, upper = size, farthest
	for try=1, 12 do
		local middle = (lower + upper) / 2
		local filled = 0
		for i=1, count do filled = filled + math.min(room[i], middle) ^ 3 end
		if filled < volume then lower = middle else upper = middle end
	end
	local total, free = 0, 0
	local share = {}
	for i=1, count do
		room[i] = math.min(room[i], lower)
		free = free + math.min(room[i], size) ^ 3
		total = total + room[i] ^ 3
		share[i] = total
	end
	blast.room = room -- how far it goes in each direction
	blast.share = share -- and how much of the gas goes there, added up
	blast.total = total
	blast.stretch = lower / size
	-- What couldn't go as far as it normally does isn't gone. It's left for the sparks that can 
	-- still go somewhere. The less of it got away, the more pressure there is.
	blast.budget.left = math.max(1 - free / volume, 0) ^ 2
	blast.budget.boxed = blast.budget.left -- this stays, the walls don't go away
end

-- a direction for a spark, more often one with a lot of room
function pickBlastDir(blast)
	local at = math.random() * blast.total
	local share = blast.share
	local lower, upper = 1, #share
	while lower < upper do
		local middle = math.floor((lower + upper) / 2)
		if share[middle] < at then lower = middle + 1 else upper = middle end
	end
	return lower
end

-- The wave pushes everything away that's not behind something else
function shoveObjects(bomb, size)
	local pos = bomb.position
	local reach = size * VALUES.BLAST_SHOVE_REACH
	local corner = Vec(reach, reach, reach)
	QueryRequire("physical dynamic")
	local shapes = closestShapes(QueryAabbShapes(VecSub(pos, corner), VecAdd(pos, corner)), pos, 100)
	local room = {} -- how much more every body can get
	for i=1, #shapes do
		local shape = shapes[i]
		local hit, point = GetShapeClosestPoint(shape, pos)
		local away = hit and VecSub(point, pos) or nil
		local distance = away ~= nil and VecLength(away) or reach
		if distance > 0.1 and distance < reach then
			local dir = VecScale(away, 1 / distance)
			QueryRejectShape(bomb.shape)
			local blocked, _, _, other = QueryRaycast(pos, dir, distance)
			if not blocked or other == shape then
				local low, high = GetShapeBounds(shape)
				local sides = VecSub(high, low)
				local body = GetShapeBody(shape)
				-- weaker further away. A surface that's twice as large catches twice as much.
				local power = VALUES.BLAST_SHOVE * (sides[1] * sides[2] * sides[3]) ^ (2 / 3) * (1 - distance / reach) ^ 2
				room[body] = room[body] or VALUES.BLAST_SHOVE_SPEED * GetBodyMass(body)
				power = math.min(power, room[body])
				room[body] = room[body] - power
				ApplyBodyImpulse(body, point, VecScale(dir, power))
			end
		end
	end
end

-- The low pressure behind the wave is where most of the fire is
function findRebounds()
	local sums = {}
	for i=1, #allSparks do
		local budget, pos = budgets[allSparks[i].group], allSparks[i].pos
		if budget ~= nil then
			local sum = sums[budget] or {0, 0, 0, 0, allSparks[i].group}
			sums[budget] = sum
			sum[1], sum[2], sum[3], sum[4] = sum[1] + pos[1], sum[2] + pos[2], sum[3] + pos[3], sum[4] + 1
		end
	end
	for budget, sum in pairs(sums) do 
		budget.x, budget.y, budget.z = sum[1] / sum[4], sum[2] / sum[4], sum[3] / sum[4] 
		-- it waits for as long as there's pressure that pushes the fire out
		if getBlast(sum[5]) == nil and budget.rebound < 1 then 
			budget.rebound = math.min(budget.rebound + (1 - budget.left) / VALUES.REBOUND_TICKS, 1)
			budget.pull = math.sin(budget.rebound * math.pi)
		end
	end
end

-- The air that rushes back in takes fire and smoke along. Speeds are in units of "perSecond".
function rebound(group, x, y, z, vx, vy, vz, perSecond, ticks)
	local budget = budgets[group]
	if budget == nil or budget.pull < 0.01 then return vx, vy, vz end
	local size = budget.size * VALUES.REBOUND_SIZE
	local dx, dy, dz = (budget.x - x) / size, (budget.y - y) / size, (budget.z - z) / size
	local distance = math.sqrt(dx * dx + dy * dy + dz * dz) -- 1 is the edge
	local grip = 1 - (1 - math.min(VALUES.REBOUND_GRIP * budget.pull * distance * distance, 1)) ^ ticks
	local speed = VALUES.REBOUND_SPEED * budget.size / perSecond
	local inward = speed / math.max(distance, 1)
	return vx + (dx * inward - vx) * grip, vy + (dy * inward + speed * VALUES.REBOUND_LIFT - vy) * grip, vz + (dz * inward - vz) * grip
end

-- it takes longer to get out through an opening
function blastTicks(blast)
	return VALUES.BLAST_TICKS * (blast.stretch or 1) ^ 0.5
end

function blastRadius(blast, ticks)
	return blast.size * math.min(math.max(ticks, 1) / blastTicks(blast), 1) ^ 0.4
end

-- Returns the wave that a group of fire is in, or nil if there isn't any left
function getBlast(group)
	local blast = blasts[group]
	if blast == nil then return nil end
	local ticks = simulationTicks - blast.start
	if ticks >= blastTicks(blast) then
		blasts[group] = nil
		return nil
	end
	local part = ticks / blastTicks(blast)
	blast.ticks = ticks
	blast.strength = 1 - part ^ 3
	blast.radius = blastRadius(blast, ticks + 1)
	local moved = blast.radius / blast.size
	blast.cx = blast.x + blast.pushX * moved
	blast.cy = blast.y + blast.pushY * moved
	blast.cz = blast.z + blast.pushZ * moved
	-- walls and windows break in the first moments, which makes more room
	if blast.measured ~= ticks and (blast.room == nil or ticks == 2 or ticks == 5 or ticks == 10) then
		blast.measured = ticks
		measureBlastRoom(blast)
	end
	return blast
end

function createExplosion(bomb)
	bomb.position = getBombPosition(bomb)
	-- check if the bomb can no longer be 
	-- positioned due to be completely destroyed
	if bomb.position == nil then return false end
	bomb.group = newGroup() -- every explosion starts as one fireball
	startBlast(bomb)
	for a=1, bomb.sparkCount do
		throwSpark(bomb)
	end
	return true
end

function throwSpark(bomb)
	local newSpark = createSparkInst(bomb)
	-- a bit around the bomb, but not on the other side of the ground or a wall
	local offset = random_vec(0.5)
	local distance = VecLength(offset)
	newSpark.pos = VecCopy(bomb.position)
	if distance > 0 then
		QueryRejectShape(bomb.shape)
		if not QueryRaycast(bomb.position, VecScale(offset, 1 / distance), distance + 0.1) then
			newSpark.pos = VecAdd(bomb.position, offset)
		end
	end
	newSpark.speed = 0 -- the pressure wave takes it along (see startBlast)
	table.insert(allSparks, newSpark)
end

-------------------------------------------------
-- PUFFS
-------------------------------------------------
-- The fire has to look like one burning mass, but can only be made of flat puffs. So:
-- - The surface is shaped in to lobes, with smaller lobes on top of them. Puffs are moved in 
--   and out to follow that shape, so it shows in the outline too.
-- - The same shape decides how hot a puff looks: lobes are hot and the creases between them
--   are dark. Puffs next to each other look alike, which makes them read as one billow.
-- - There are just enough puffs, that don't last long. Too many old ones mixed with new ones 
--   look like confetti, and fill up the creases.
-- - Puffs glow by themselves, and get redder as they get dimmer.

-- Colors from soot (first) to the hottest fire (last), made from the spark color
function makeFireColors()
	local color = TOOL.sparkColor.value
	local hue, saturation, value = tonumber(color[1]), tonumber(color[2]), tonumber(color[3])
	-- red and orange fire gets yellow when it's hot, other colors get lighter
	local hotHue = hue
	if hue < 50 then hotHue = hue + (50 - hue) * 0.75 end
	local soot = HSVToRGB(TOOL.smokeColor.value)
	local stops = {
		soot,
		HSVToRGB(Vec(hue, saturation, value * 0.45)),
		HSVToRGB(Vec(hue + (hotHue - hue) * 0.25, saturation, math.min(value * 1.3, 1))),
		HSVToRGB(Vec(hotHue, saturation * 0.75, 1))
	}
	local colors = {}
	for i=0, 20 do
		local at = i / 20 * 3
		local index = math.min(math.floor(at), 2)
		local mix = at - index
		local from, to = stops[index + 1], stops[index + 2]
		colors[i] = {
			from[1] + (to[1] - from[1]) * mix, 
			from[2] + (to[2] - from[2]) * mix, 
			from[3] + (to[3] - from[3]) * mix
		}
	end
	return colors
end

-- where the point is in a cell, for every "random" number
LOBE_ORDER = {0, -1, 1}
LOBE_X, LOBE_Y, LOBE_Z = {}, {}, {}
for seed = 0, 1020 do
	LOBE_X[seed] = 0.1 + 0.8 * ((seed * 57 + 13) % 101) / 101
	LOBE_Y[seed] = 0.1 + 0.8 * ((seed * 91 + 47) % 103) / 103
	LOBE_Z[seed] = 0.1 + 0.8 * ((seed * 33 + 71) % 107) / 107
end

-- Rounded lobes with creases between them, like a cauliflower. Positions are in lobes. Every 
-- cell of a grid has a point at a random place in it, and each point has a lobe around it. 
-- The creases are where two points are equally close. Returns the height, from 0 in a 
-- crease to 1 on a lobe, and a random number from 0 to 1 that belongs to the lobe.
function lobes(x, y, z)
	local floor, sqrt = math.floor, math.sqrt
	local order, lobeX, lobeY, lobeZ = LOBE_ORDER, LOBE_X, LOBE_Y, LOBE_Z
	local cellX, cellY, cellZ = floor(x), floor(y), floor(z)
	local nearest, second, id = 99, 99, 0
	-- Starts with the cell it's in. By the time it gets to the cells around it, most of them 
	-- are too far away to matter.
	for i = 1, 3 do
		local ix = cellX + order[i]
		-- the point is at least this far away, squared
		local gapX = ix + 0.1 - x
		if gapX < 0 then gapX = x - ix - 0.9 end
		gapX = gapX > 0 and gapX * gapX or 0
		if gapX < second then
			for j = 1, 3 do
				local iy = cellY + order[j]
				local gapY = iy + 0.1 - y
				if gapY < 0 then gapY = y - iy - 0.9 end
				gapY = gapY > 0 and gapX + gapY * gapY or gapX
				if gapY < second then
					for k = 1, 3 do
						local iz = cellZ + order[k]
						local gapZ = iz + 0.1 - z
						if gapZ < 0 then gapZ = z - iz - 0.9 end
						if gapZ <= 0 or gapY + gapZ * gapZ < second then
							-- the same cell always gets the same "random" numbers
							local seed = (ix * 127 + iy * 311 + iz * 743) % 1021
							local dx = ix + lobeX[seed] - x
							local dy = iy + lobeY[seed] - y
							local dz = iz + lobeZ[seed] - z
							local distSq = dx * dx + dy * dy + dz * dz
							if distSq < nearest then
								nearest, second, id = distSq, nearest, seed
							elseif distSq < second then
								second = distSq
							end
						end
					end
				end
			end
		end
	end
	local fromCrease = math.min((sqrt(second) - sqrt(nearest)) * 2.2, 1)
	-- round on top, and steep at the sides
	return sqrt(1 - (1 - fromCrease) ^ 2), ((id * 71 + 29) % 97) / 97
end

-- Fire can be split up in to several fireballs that are in the same place, like after going 
-- through a wall. If each had its own bright crown and lobes, it would look like loose bits. So
-- find out what each is a part of. The mass is 1 for the big ones and near 0 for small bits.
function findLooks()
	local largest = 1
	for e=1, #fireballs do largest = math.max(largest, #fireballs[e].sparks) end
	for e=1, #fireballs do
		local fireball = fireballs[e]
		local count = #fireball.sparks
		fireball.look = fireball
		fireball.mass = math.min(count / (largest * VALUES.FRAGMENT), 1)
		local most = count * 1.5
		for i=1, #fireballs do
			local other = fireballs[i]
			if #other.sparks > most then
				local distance = VecLength(VecSub(fireball.center, other.center))
				if distance < other.ringRadius * 1.5 + fireball.ringRadius * 0.5 then
					fireball.look = other
					most = #other.sparks
				end
			end
		end
		if fireball.look ~= fireball then fireball.mass = 1 end
	end
end

-- How the gas in and around a fireball moves, besides rising along with it, in meters per 
-- second. It's the same roll that carries the sparks (see simulationTick).
function gasFlow(fireball, pos)
	local center, ax, ay, az = fireball.center, fireball.axisX, fireball.axisY, fireball.axisZ
	local x, y, z = pos[1] - center[1], pos[2] - center[2], pos[3] - center[3]
	local up = x * ax + y * ay + z * az
	local distSq = x * x + y * y + z * z
	local ringSq = fireball.ringRadius * fireball.ringRadius
	local perSecond = VALUES.TICKS_PER_SECOND
	local roll = fireball.rollSpeed * math.exp(-distSq / ringSq) * perSecond
	local outward = roll * up / ringSq + fireball.growth * perSecond
	local upward = roll * (1 - (distSq - up * up) / ringSq) - roll * up / ringSq * up
	local flowX, flowY, flowZ = x * outward + ax * upward, y * outward + ay * upward, z * outward + az * upward
	-- The updraft in the middle doesn't go out through the top. The closer to the surface, the
	-- more it turns to go along with it.
	local through = (flowX * x + flowY * y + flowZ * z) / math.max(distSq, 0.01)
	if through > 0 then
		local wide, tall = fireball.ringRadius * 1.5, math.max(fireball.halfHeight * 1.9, 0.5)
		local depthSq = (distSq - up * up) / (wide * wide) + up * up / (tall * tall)
		through = through * math.min(depthSq, 1)
		flowX, flowY, flowZ = flowX - x * through, flowY - y * through, flowZ - z * through
	end
	return flowX, flowY, flowZ
end

-- How many flames a spark should get, compared to one that's far away. Fire that can't be seen, 
-- because it's behind something or behind the camera, hardly gets any. Up close flames are 
-- smaller (see puffTick), so it takes more of them to cover the same part of the screen.
sights = {} -- for every place, if it can be seen and when that was checked
function lookAt(spark)
	local pos = spark.pos
	local camera = GetCameraTransform()
	local eye = camera.pos
	local x, y, z = pos[1] - eye[1], pos[2] - eye[2], pos[3] - eye[3]
	local distance = math.max(math.sqrt(x * x + y * y + z * z), 0.01)
	local view = VALUES.UNSEEN
	local back = TransformToParentVec(camera, Vec(0, 0, 1))
	if distance < 3 or -(x * back[1] + y * back[2] + z * back[3]) > distance * 0.3 then
		-- sparks that are close together are seen together
		local key = cellKey(pos[1], pos[2], pos[3], VALUES.STICK_SIZE)
		local sight = sights[key]
		if sight == nil or simulationTicks > sight.untilTick then
			sight = {untilTick = simulationTicks + math.random(8, 16), seen = true}
			if distance > 3 then
				local dir = {x / distance, y / distance, z / distance}
				-- not what's right in front of the eyes, that could be the tool
				local from = {eye[1] + dir[1], eye[2] + dir[2], eye[3] + dir[3]}
				sight.seen = not QueryRaycast(from, dir, distance - 2, 0, true)
			end
			sights[key] = sight
		end
		if sight.seen then
			local size = VALUES.TYPICAL_FLAME * spark.scale / (math.max(distance, 2) * VALUES.LARGEST_FLAME)
			view = math.min(1 + size * size, VALUES.MOST_VIEW)
		end
	end
	spark.view = view
	return view
end

function makeFirePuffs(sparks)
	if #sparks == 0 then return end
	local random, sqrt, exp, min, max, floor, abs = math.random, math.sqrt, math.exp, math.min, math.max, math.floor, math.abs
	local colors = makeFireColors()
	local glow = TOOL.fireGlow.value
	local softness = TOOL.fireSoftness.value
	local contrast = TOOL.fireContrast.value
	local depth = TOOL.fireLobes.value
	local detailMin = TOOL.sparkTileRadMin.value * 0.1
	local detailMax = max(TOOL.sparkTileRadMax.value * 0.1, detailMin)
	local life = TOOL.sparkPuffLife.value
	local cooling = max(TOOL.fireballCooling.value, 1)
	local perSecond = VALUES.TICKS_PER_SECOND
	local reflect = VALUES.PUFF_REFLECT

	-- Every spark makes a puff at regular times instead of by chance, so the fire is covered 
	-- evenly. A few puffs that last and move with the gas look smooth. Lots of them that come 
	-- and go look like noise, because Teardown only draws the ones in front.
	local perSpark = VALUES.PUFFS_PER_TICK * puffShare() / #sparks
	local due = {}
	-- There can't be more than so many flames, so they go to where they fill the screen
	local share = 1
	if smoothPuffs then
		local total = 0
		for i=1, #sparks do total = total + lookAt(sparks[i]) end
		share = min(#sparks * VALUES.MORE_PUFFS / max(total, 0.01), VALUES.MOST_SHARE)
	end
	for i=1, #sparks do
		local spark = sparks[i]
		-- more of them in the flash, when it's still changing fast
		local count = perSpark * (smoothPuffs and spark.view * share or 1) * (1 + VALUES.FLASH_PUFFS * exp(-spark.age / VALUES.FLASH_TICKS))
		if spark.surfaceNormal ~= nil then count = min(count, 0.5) end
		spark.puffs = min((spark.puffs or random()) + count, VALUES.MAX_PUFFS_PER_SPARK)
		for c=1, floor(spark.puffs) do
			spark.puffs = spark.puffs - 1
			due[#due + 1] = {spark, c > 1 or random() < 0.5}
		end
	end
	for i=1, #due do
		local spark = due[i][1]
		-- a fragment inside of a bigger fireball is drawn as a part of that one
		local own = spark.fireball
		local fireball = own.look
		local pos = spark.pos
		local driven = max(spark.dragged, spark.drawn)
		local center = fireball.center
		local size = fireball.ringRadius
		-- the average space between the sparks of this fireball
		local spacing = own.ringRadius * 1.6 * (4 / #own.sparks) ^ (1 / 3)
		if due[i][2] then
			-- never far from the spark, or the last few sparks would have loose puffs all around them
			local around = min(spacing * 0.8, VALUES.PUFF_SPREAD)
			pos = {
				pos[1] + (random() * 2 - 1) * around, 
				pos[2] + (random() * 2 - 1) * around, 
				pos[3] + (random() * 2 - 1) * around
			}
		end
		local x, y, z = pos[1] - center[1], pos[2] - center[2], pos[3] - center[3]
		local normal = spark.surfaceNormal
		local axisX, axisY, axisZ = fireball.axisX, fireball.axisY, fireball.axisZ
		local along = x * axisX + y * axisY + z * axisZ
		-- The fireball can be flatter or taller than it's wide. Squeeze it in to a ball with a
		-- radius of 1 to work with.
		local wide, tall = size * 1.5, max(fireball.halfHeight * 1.9, 0.5)
		local squeeze = along / tall - along / wide
		local bx, by, bz = x / wide + axisX * squeeze, y / wide + axisY * squeeze, z / wide + axisZ * squeeze
		local distance = max(sqrt(bx * bx + by * by + bz * bz), 0.01)
		local edge = min(distance, 1)
		local height = along / tall

		-- the inside can't be seen, so it needs fewer puffs
		local chance = edge < 0.4 and 0.5 or 1
		-- Loose bits of soot would be hard black specks. Make less of them, that are bigger and 
		-- hardly visible.
		local loose = 0
		if spark.heat < 0.6 or spark.age > 40 then
			loose = max(bracket_value((distance - 1.1) * 2.5, 1, 0), 1 - min(#fireball.sparks / 60, 1))
		end
		chance = max(chance, 1 - fireball.age / 12)
		-- Fire that got away from the cloud gets no new flames, it just burns out. New ones there would 
		-- pop up out of nowhere. Unless something dragged it along.
		if smoothPuffs then chance = chance * (1 - bracket_value((distance - 1) * 2.5, 1, 0) * (1 - driven)) end
		if loose > 0.5 and driven < 0.3 then chance = chance * 0.3 end
		if random() < chance then
			-- Three sizes of lobes. The big ones grow with the fireball. The small ones stay the 
			-- same size, so there are more and more of them. They move down along the outside, as 
			-- fast as the gas does. New ones well up at the top.
			-- They're looked up on the outside of the ball, straight out from the spark. So lobes and
			-- creases go all the way down, and the fire below a crease doesn't fill it up.
			local rollDown, offset = fireball.pattern.rolled, fireball.pattern.offset
			local px = bx / distance + axisX * rollDown
			local py = by / distance + axisY * rollDown
			local pz = bz / distance + axisZ * rollDown
			local bigScale = VALUES.BILLOWS / 2
			local middleScale = bigScale * 2.2
			local smallScale = max(wide / VALUES.SMALL_LOBE, middleScale * 1.5)
			-- tilted, or the rows of the grid would show as level bands
			px, py = px * 0.8 + py * 0.6, py * 0.8 - px * 0.6
			py, pz = py * 0.77 + pz * 0.64, pz * 0.77 - py * 0.64
			local big, bigId = lobes(px * bigScale + offset, py * bigScale, pz * bigScale)
			local middle, middleId = lobes(px * middleScale + offset, py * middleScale + 5, pz * middleScale)
			local small = lobes(px * smallScale + offset, py * smallScale + 9, pz * smallScale)

			-- Give the surface that shape, and bring the sparks from the inside closer to it. 
			local puffPos = pos
			if normal == nil and own == fireball then
				local shapeOut = 1 + ((big - 0.75) * 0.4 + (middle - 0.75) * 0.2 + (small - 0.75) * 0.08) * depth
				local move = shapeOut
				if distance < 1 then
					move = shapeOut * distance ^ -VALUES.TO_SURFACE
				elseif not fireball.obstructed then
					-- a few sparks fly out ahead of the rest. Hold them back, or they'd draw fingers 
					-- that stick out of the fireball.
					-- Unless something is dragging them along.
					local loose = VALUES.LOOSE_ENDS + (1 - VALUES.LOOSE_ENDS) * spark.dragged
					move = shapeOut * (1 + (distance - 1) * loose) / distance
				end
				-- what goes its own way isn't a part of that shape
				local shift = 1 + (min(move, 3) - 1) * (1 - spark.drawn)
				puffPos = {center[1] + x * shift, center[2] + y * shift, center[3] + z * shift}
			end
			-- multiplied, so a crease in any of them is a crease in the result
			local shape = big * (0.4 + 0.6 * middle) * (0.45 + 0.55 * small)

			-- The heat depends on the motion of the spark, so it's never one lobe that's hot while 
			-- the one next to it isn't. Fresh fire wells up at the top, and where it curls back in 
			-- underneath. By the time it has rolled down to the sides it has a crust of soot. That 
			-- crust is crinkled, with thin dark creases that get wider when it cools.
			local cooled = spark.heat
			local fresh = bracket_value(abs(height) * 0.6 - 0.05 + (middle - 0.6) * 1.1 + (small - 0.6) * 0.8 + (middleId - 0.5) * 0.7 + (bigId - 0.5) * 0.5, 1, 0)
			-- small bits of fire don't have fresh fire welling up inside of them
			fresh = max(fresh * own.mass, exp(-spark.age / 20))
			local crease = (1 - shape) ^ VALUES.CREASES
			local heat = cooled * (VALUES.CRUST_HEAT + (1.12 - VALUES.CRUST_HEAT) * fresh + 0.12 * (middleId - 0.5)) 
				- contrast * crease * (0.65 + 0.5 * (1 - cooled)) * (1 - 0.35 * fresh)
			-- It either burns or it's burned out, with not much in between. So the soot is a black 
			-- shell, with the fire showing through the cracks and holes in it.
			-- The longer it burns the more of it is covered, and where fresh fire wells up it breaks 
			-- open again.
			heat = heat - VALUES.SHELL_GROWTH * min(spark.age / cooling, 1.2) * (1 - fresh)
			heat = (heat - VALUES.SHELL_EDGE) * VALUES.SHELL_HARDNESS + VALUES.SHELL_EDGE
			-- what still burns goes from white hot to orange to red
			heat = min(heat, 1.1) * (1 - (1 - exp(-spark.age / cooling * VALUES.REDDEN)) * (1 - 0.45 * fresh * small))
			-- the part on the ground shouldn't outshine the fireball
			if normal ~= nil then heat = heat * 0.6 end
			heat = bracket_value(heat, 1, 0)
			-- how much it's soot instead of fire
			local soot = bracket_value(1 - heat * 5, 1, 0) * min(spark.age / 20, 1)

			-- Move along with the fireball. If puffs stayed where they were made they'd draw the
			-- paths of the sparks instead of the shape of the fireball. Speeds are per tick, 
			-- particles need them per second.
			local carry = perSecond * fireball.spread * VALUES.PUFF_CARRY
			local vx, vy, vz = fireball.velX * carry, fireball.velY * carry, fireball.velZ * carry
			-- and roll along with it: the same flow that carries the sparks
			local puffLife = life * VALUES.PUFF_LIFE * (1 + VALUES.STEADY * min(spark.age / 40, 1))
			-- A puff can't turn after it's made. So it goes the way the gas goes halfway through its 
			-- life, or it would shoot out where the gas turns.
			local flowX, flowY, flowZ = gasFlow(fireball, puffPos)
			local half = puffLife * 0.5
			flowX, flowY, flowZ = gasFlow(fireball, {puffPos[1] + flowX * half, puffPos[2] + flowY * half, puffPos[3] + flowZ * half})
			vx, vy, vz = vx + flowX, vy + flowY, vz + flowZ
			-- unless something else carries it, then it goes where the spark goes
			local dragged, sparkSpeed = driven, spark.speed * perSecond
			local goX, goY, goZ = spark.dir[1], spark.dir[2], spark.dir[3]
			vx = vx + (goX * sparkSpeed - vx) * dragged
			vy = vy + (goY * sparkSpeed - vy) * dragged
			vz = vz + (goZ * sparkSpeed - vz) * dragged
			local blast = fireball.blast
			if blast ~= nil then
				-- Stay behind the front. Puffs can't slow down like it does, so use how far it gets on 
				-- average while the puff lasts.
				local ahead = 10
				local rate = (blastRadius(blast, blast.ticks + ahead) / blast.radius - 1) / ahead * perSecond * blast.strength
				local kept = 1 - blast.strength
				vx = vx * kept + (puffPos[1] - blast.cx) * rate
				vy = vy * kept + (puffPos[2] - blast.cy) * rate
				vz = vz * kept + (puffPos[3] - blast.cz) * rate
			end
			if normal ~= nil then
				-- not in to the surface the spark is moving along
				local inward = min(vx * normal[1] + vy * normal[2] + vz * normal[3], 0)
				vx, vy, vz = vx - normal[1] * inward, vy - normal[2] * inward, vz - normal[3] * inward
			end
			local velocity = {vx + random() * 0.2 - 0.1, vy + random() * 0.2 - 0.1, vz + random() * 0.2 - 0.1}

			-- the more puffs, the smaller they can be
			local radius = bracket_value(spacing * softness * VALUES.PUFF_SIZE, VALUES.MAX_PUFF_RADIUS, min(0.25, size * 0.5))
			if blast ~= nil then puffLife = puffLife * (1 - 0.6 * blast.strength) end
			if edge > 0.5 and soot < 0.3 and random() < 0.4 then
				radius = min(detailMin + random() * (detailMax - detailMin), radius)
			end

			local hot = colors[floor(heat * 20 + 0.5)]
			-- it burns out to soot while it fades
			local cold = colors[floor(heat * VALUES.BURN_OUT * 20 + 0.5)]
			-- Smoke gets bigger, thinner and lasts longer, so it drifts apart in the end
			local smoky = max(1 - cooled * 1.6, 0) ^ 1.5
			-- Small dark puffs that are gone quickly turn into hard specks at the edge. So soot
			-- is made of bigger and thinner puffs that fade in and out slowly.
			-- The sizes of fire and soot decide how much fire shows. Big puffs of soot close the 
			-- shell, small ones are streaks with fire in between.
			radius = radius * (VALUES.FIRE_SIZE + (VALUES.SOOT_SIZE - VALUES.FIRE_SIZE) * soot) * (1 + smoky)
			puffLife = puffLife * (1 + smoky + VALUES.SOOT_STEADY * soot)
			local wispy = loose * soot * (1 - driven)
			radius = radius + (VALUES.MAX_PUFF_RADIUS - radius) * wispy
			puffLife = puffLife * (1 + wispy)
			local thin = (1 - 0.65 * wispy) * (1 - 0.45 * smoky) * min(#fireball.sparks / 60, 1)
			-- all the same size would look like blobs
			radius = radius * (0.7 + 0.6 * random())
			-- Fire that pops up at once flickers. Only the flash at the start should.
			local fadeIn = 0.05 + VALUES.FADE_IN * min(spark.age / 20, 1)
			local alpha = (VALUES.FIRE_DENSITY + (0.9 - VALUES.FIRE_DENSITY) * soot) * thin
			-- and it's gray instead of black
			-- Lobes are lighter than the creases between them, and lighter on top. Without fire to 
			-- light it up, that's the only thing that shows the shape of the smoke.
			local shade = bracket_value(0.25 + 1.3 * shape + 0.35 * height, 1.6, 0.2)
			local reflect = reflect + (VALUES.SMOKE_REFLECT * shade - reflect) * max(smoky, soot * 0.6 * (1 - cooled))
			-- The glow is multiplied by the color. A darker color with more glow looks the same by 
			-- itself, but reflects less of the light around it. Otherwise the lights in the 
			-- fire would bleach out the dark parts.
			local gray = VALUES.SOOT_GRAY * shade * max(smoky * (1 - min(heat * 4, 1)), soot * (1 - 0.7 * cooled))
			local startColor = {hot[1] * reflect + gray, hot[2] * reflect + gray, hot[3] * reflect + gray}
			local endColor = {cold[1] * reflect + gray, cold[2] * reflect + gray, cold[3] * reflect + gray}
			local flash = 1
			if normal == nil then flash = 1 + VALUES.FLASH * exp(-spark.age / VALUES.FLASH_TICKS) end
			local emit = glow * flash * (0.04 * cooled + heat ^ VALUES.GLOW_CONTRAST * (1 + VALUES.HOT_GLOW * heat * heat)) / reflect
			-- In smooth mode it's either fire or smoke. Smoke is large, ragged and slow to go away.
			local kind = random() < soot and PUFF_SMOKE or PUFF_FIRE
			makePuff(kind, fireball.group, spark.scale, spark.drawn, puffPos, velocity, puffLife, radius * 0.8, radius * (1.2 + smoky), alpha, fadeIn, VALUES.FADE_OUT, 
				startColor, endColor, emit, emit * VALUES.BURN_OUT, 0.1)
		end
	end
end

-- The soot that's left of a spark that burned out
function makeSmoke(spark)
	local random = math.random
	local size = TOOL.sparkSmokeTileSize.value * VALUES.SMOKE_SIZE * (0.6 + 0.8 * random())
	-- it's still a bit hot when it burns out, so soot starts with a dim glow
	local heat = spark.heat * VALUES.SOOT_EMBER
	local color = sootColors[math.floor(heat * 20 + 0.5)]
	-- Dark at first, or the light of the fire next to it would bleach it. It gets lighter when 
	-- it thins out.
	local gray = VALUES.SOOT_GRAY * (0.5 + random())
	local fresh = gray * 0.15
	local reflect = VALUES.SMOKE_REFLECT
	local cold = sootColors[0]
	local dark = VALUES.PUFF_REFLECT
	local startColor = {color[1] * dark + fresh, color[2] * dark + fresh, color[3] * dark + fresh}
	local endColor = {cold[1] * reflect + gray, cold[2] * reflect + gray, cold[3] * reflect + gray}
	-- old soot hangs around longer, and slowly drifts apart
	local old = math.min(spark.age / math.max(TOOL.fireballCooling.value, 1), 1.5)
	makePuff(PUFF_SMOKE, spark.group, spark.scale, spark.drawn, VecAdd(spark.pos, random_vec(0.5 + 0.7 * old)), VecAdd(spark.smokeVelocity, random_vec(0.2 + 0.3 * old)), 
		TOOL.sparkSmokeLife.value * (VALUES.SOOT_LIFE + 1.2 * old), size, size * 2, VALUES.SOOT_DENSITY, 0.08, 0.5, 
		startColor, endColor, TOOL.fireGlow.value * heat * heat / dark, 0, VALUES.SOOT_DRAG)
end

function getBombPosition(bomb)
	if bomb == nil then return nil end
	local position = get_shape_center(bomb.shape)
	if position == nil then return end -- shape totally destroyed
	return position
end

function getIndexByShape(shape, thingTable)
	for i=1, #thingTable do
		local thing = thingTable[i]
		if thing.shape == shape then return i end
	end
	return nil
end
