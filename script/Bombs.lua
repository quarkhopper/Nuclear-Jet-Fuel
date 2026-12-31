#include "Defs.lua"
#include "Utils.lua"
#include "HSVRGB.lua"
#include "OptionSet.lua"
#include "Air.lua"
#include "Waves.lua"

-- sounds used. Don't ask about the toilet.
boomSound = LoadSound("MOD/snd/toiletBoom.ogg")
rumbleSound = LoadSound("MOD/snd/rumble.ogg")

bombs = {} -- any shape that can explode
toDetonate = {} -- the ones that go off when it's their turn
sinceDetonation = 1000 -- seconds
-- Seconds between two bombs, the same for all presets. It's an option so the menu can show it like the others.
bombSpacing = create_mode_option(option_type.numeric, 0, "spacing", "Seconds between bombs (0 = all together)")
OPTION_RANGES.spacing = {0, 20, 1}

-- dir is away from the surface that it sticks to, if there is any
function createBomb(shape, dir)
	return {shape = shape, dir = dir}
end

-- normal is that of the surface
function stickBomb(pos, normal)
	local place = Transform(pos, quat_between_vecs(Vec(0, 1, 0), normal))
	bombs[#bombs + 1] = createBomb(Spawn("MOD/prefab/Decoder.xml", place, false, true)[2], normal)
end

function clearBombs()
	local shapes = FindShapes("decoder", true)
	for i=1, #shapes do Delete(shapes[i]) end
	for i=1, #toDetonate do
		if toDetonate[i].body ~= nil then Delete(toDetonate[i].body) end
	end
	bombs, toDetonate = {}, {}
end

function detonateAll(reverse)
	local armed = reverse and reverseTable(bombs) or bombs
	for i=1, #armed do toDetonate[#toDetonate + 1] = armed[i] end
	bombs = {}
end

-- Bombs that get broken go off too
function scanBrokenTick()
	local unbroken = {}
	for i=1, #bombs do
		local list = IsShapeBroken(bombs[i].shape) and toDetonate or unbroken
		list[#list + 1] = bombs[i]
	end
	bombs = unbroken
end

function detonationTick(dt)
	sinceDetonation = sinceDetonation + dt
	if #toDetonate == 0 then return end
	-- the smoke of an old one has to go in time
	if sinceDetonation > bombSpacing.value - 1 then makeAirRoom() end
	while #toDetonate > 0 and (toDetonate[1].now or sinceDetonation >= bombSpacing.value) and detonate(toDetonate[1]) do
		table.remove(toDetonate, 1)
		sinceDetonation = 0
	end
end

-- Returns false when it has to wait
function detonate(bomb)
	-- a rocket already has a place, and no shape
	local pos = bomb.pos or get_shape_center(bomb.shape)
	if pos == nil then return true end -- completely destroyed
	if not airHasRoom(pos) then return false end
	local values = bombValues()
	if bomb.starts == nil then
		-- a bit away from what it sticks to
		bomb.out = bomb.out or bomb.dir
		if bomb.dir ~= nil then pos = VecAdd(pos, VecScale(bomb.dir, 0.3)) end
		if bomb.body ~= nil then
			Delete(bomb.body)
		elseif HasTag(bomb.shape, "decoder") then
			Delete(bomb.shape)
		end
		bomb.pos, bomb.shape, bomb.body, bomb.starts = pos, nil, nil, 0
		-- Teardown itself is what's best at breaking things in to loose pieces. That takes a moment, and when it's shut in the
		-- gas has nowhere to go until then
		if values.BLAST_SIZE > 0 then
			bomb.blasted = isShutIn(pos, values.CELL)
			if bomb.blasted then bomb.starts = GetTime() + 0.15 end
			Explosion(pos, values.BLAST_SIZE)
		end
		PlaySound(boomSound, pos, 5)
		PlaySound(rumbleSound, pos, 5)
	end
	if GetTime() < bomb.starts then return false end
	if explodeAir(pos, TOOL.fuel.value, values, makeLook(TOOL.fireColor.value, TOOL.smokeColor.value), bombSpacing.value == 0 and #toDetonate - 1 or 0,
		bomb.out, bomb.blasted) then
		startWave(pos, TOOL.fuel.value, TOOL.force.value, TOOL.damage.value, TOOL.wind.value)
	elseif not bomb.blasted then
		-- no room, so this one waits for its hole too
		bomb.blasted, bomb.starts = true, GetTime() + 0.15
		return false
	end
	return true
end

-- if there's something solid this close on nearly all sides
function isShutIn(pos, far)
	local closed = 0
	for axis=1, 3 do for side=-1, 1, 2 do
		local dir = Vec(0, 0, 0)
		dir[axis] = side
		if airRay(pos, dir, far) then closed = closed + 1 end
	end end
	return closed >= 5
end

-- What the options mean for the air. With all of them at 1 it's what's in AIR.
function bombValues()
	local min, max = math.min, math.max
	local force, speed, soot, fires = TOOL.force.value, max(TOOL.burnSpeed.value, 0.05), TOOL.soot.value, TOOL.fires.value
	-- How large it gets, 1 is the default. The larger it is the slower it cools, because there's less outside for all that's
	-- inside. That gives it the time to roll up in to a ring.
	local size = max((TOOL.fuel.value * (force + 1) / 2500) ^ (1 / 3), 1)
	local slower = size ^ 1.25
	local cooling = max(TOOL.cooling.value, 0.05) / slower
	local values = {
		-- about as many cells for any size, so a large one isn't slower
		CELL = min(size, 2.5),
		-- and the more even it is, small ones are choppy
		ROUGH = AIR.ROUGH / size ^ 3,
		-- the bang doesn't grow as much as the fire does, it would blow the ring apart
		GAS = AIR.GAS * force / size ^ 0.5,
		-- a small one is over sooner, that's why it still has some force
		RELEASE = AIR.RELEASE * (TOOL.fuel.value / 2000) ^ (1 / 3) / max(force, 0.3) ^ 0.5,
		BURN = AIR.BURN * speed,
		OXYGEN = AIR.OXYGEN * TOOL.airNeeded.value,
		HEAT = AIR.HEAT * TOOL.heat.value,
		SHINE = AIR.SHINE * cooling,
		COOLING = AIR.COOLING * cooling,
		-- trapped fire has to go out some time, so the option doesn't change that as much
		LATE = AIR.LATE * slower / max(TOOL.cooling.value, 0.05) ^ 0.3,
		LATE_COOLING = AIR.LATE_COOLING / slower,
		SOOT = min(AIR.SOOT * soot, 0.8),
		RICH = AIR.RICH * soot,
		VEINS = AIR.VEINS * min(soot, 1),
		SMOKE_LIFE = TOOL.smokeLife.value * size,
		SHINING = AIR.SHINING * TOOL.brightness.value,
		LIGHT = TOOL.light.value,
		BITS = AIR.BITS * TOOL.detail.value,
		MOST_BITS = AIR.MOST_BITS * TOOL.detail.value,
		HOLE = AIR.HOLE * TOOL.damage.value,
		BITE = AIR.BITE * TOOL.damage.value,
		-- from 0.5 to 4 is what Teardown can do
		BLAST_SIZE = TOOL.damage.value > 0 and min(max(2.34 * (TOOL.fuel.value * (force + 1) / 2500) ^ (1 / 3) * TOOL.damage.value, 0.5), 4) or 0,
		WIND = AIR.WIND * TOOL.wind.value,
		BURNS = AIR.BURNS * fires,
		MOST_BURNS = AIR.MOST_BURNS * fires,
		HOT = AIR.HOT * fires,
		HOT_RANGE = AIR.HOT_RANGE * max(fires, 1) ^ 0.5,
		HURT = AIR.HURT * TOOL.hurt.value,
		HURT_RANGE = TOOL.hurtRange.value
	}
	-- and what's different about the gravity, the same for any bomb
	local mode = GRAVITY_MODES[gravityMode]
	for key, value in pairs(mode.values) do values[key] = value end
	for key, scale in pairs(mode.scales) do values[key] = values[key] * scale end
	return values
end

function getIndexByShape(shape, list)
	for i=1, #list do
		if list[i].shape == shape then return i end
	end
	return nil
end
