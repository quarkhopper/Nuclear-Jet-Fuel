#include "Utils.lua"
#include "Defs.lua"
#include "Air.lua"
#include "Vapor.lua"

-- The shock wave. The air in Air.lua only knows the pressure close to the fire, and there it's all over the place at once.
-- So this is something of its own: points that start at the explosion and go straight on in all directions, and bounce off
-- what they hit. Each has a part of the wave. The further it went, the weaker it is. You can see it as fog, and where there's
-- fog it has force: it breaks windows, sets off fuel tanks and shoves loose things and the player.
WAVE = {
	POINTS = 400, -- in one wave
	MOST_POINTS = 1600, -- in all of them
	SPEED = 70, -- m/s. Real sound is almost five times as fast, but that's gone before you see it
	FASTER = 1.5, -- how much faster it is where it's strong
	REACH = 2.6, -- meters until there's nothing left, for one unit of fuel. It goes with the third root of the fuel
	BOUNCE = 0.75, -- how much is left of it after it hits something
	BOUNCES = 3, -- after that it's gone
	-- what it does. The strength is 1 at the explosion, and 0 where it ends
	WINDOWS = 0.15, -- how strong it has to be to break glass
	WINDOW = 0.8, -- meters, the radius of that where it's strongest
	TANKS = 0.3, -- how strong it has to be to set off a fuel tank
	SHOVE = 600, -- how hard it shoves things, for each square meter
	FASTEST = 15, -- m/s, not faster than that
	MOST_BODIES = 60, -- in one tick
	PLAYER = 7, -- m/s
	-- the looks
	START = 2.5, -- meters, there's only fire before that
	SIZE = 0.5, -- of a piece of fog, for each meter it went. That's more than what's between them, so it's smooth
	FADES = 9, -- how fast a piece of fog comes and goes, each second. The wave itself is over soon
	THICK = 0.235, -- how much you can see it at most when it's humid, that's at the edge where you look along it
	MIDDLE = 0.15 -- part of that where you look straight through it, so it doesn't hide the fire
}

waves = {}

-- breaks and push: how much it does that, from the options
function startWave(pos, amount, force, breaks, push)
	if force <= 0 then return end
	local reach = WAVE.REACH * (amount * force) ^ (1 / 3)
	local count = WAVE.POINTS
	for i=1, #waves do count = math.min(count, WAVE.MOST_POINTS - #waves[i].points) end
	local wave = {
		x = pos[1], y = pos[2], z = pos[3], radius = 0, reach = reach, breaks = breaks, push = push,
		points = {}, size = WAVE.SIZE * (WAVE.POINTS / math.max(count, 1)) ^ 0.5
	}
	-- evenly over a ball, like the seeds of a sunflower
	local turn = math.random() * math.pi * 2
	for i=1, count do
		local y = 1 - (i - 0.5) * 2 / count
		local wide, angle = math.sqrt(1 - y * y), turn + i * 2.39996
		wave.points[i] = {
			x = pos[1], y = pos[2], z = pos[3], dx = math.cos(angle) * wide, dy = y, dz = math.sin(angle) * wide,
			went = 0, seen = 0, part = 1, bounces = 0
		}
	end
	waves[#waves + 1] = wave
end

-- 1 at the start, and 0 where there's nothing left
function waveStrength(wave, point)
	return point.part * (1 - point.went / wave.reach)
end

function waveTick(dt)
	for w=#waves, 1, -1 do
		local wave, kept = waves[w], {}
		-- all points go as far, but when they bounce that's not in a straight line
		local step = WAVE.SPEED * (1 + WAVE.FASTER * (1 - wave.radius / wave.reach) ^ 2) * dt
		shockThings(wave, wave.radius, math.min(wave.radius + step, wave.reach))
		wave.radius = math.min(wave.radius + step, wave.reach)
		for i=1, #wave.points do
			local point = wave.points[i]
			local left = step
			while left > 0 and point.bounces <= WAVE.BOUNCES do
				-- how far it can go, that only has to be looked up again after it hits something
				if point.free == nil then
					local hit, dist, normal, shape = airRay(Vec(point.x, point.y, point.z), Vec(point.dx, point.dy, point.dz), wave.reach)
					point.free, point.normal, point.shape = hit and dist or 1e9, normal, shape
					-- inside of something
					if hit and dist == 0 then point.bounces = WAVE.BOUNCES end
				end
				local hit = left >= point.free
				local far = hit and math.max(point.free - 0.05, 0) or left
				point.x, point.y, point.z = point.x + point.dx * far, point.y + point.dy * far, point.z + point.dz * far
				point.went, point.free, left = point.went + far, point.free - far, left - far
				if hit then
					shockWindow(wave, point)
					local normal = point.normal
					local into = 2 * (point.dx * normal[1] + point.dy * normal[2] + point.dz * normal[3])
					point.dx, point.dy, point.dz = point.dx - into * normal[1], point.dy - into * normal[2], point.dz - into * normal[3]
					point.bounces, point.part, point.free = point.bounces + 1, point.part * WAVE.BOUNCE, nil
				end
			end
			-- when it's over the fog still fades away
			local strength = point.bounces <= WAVE.BOUNCES and waveStrength(wave, point) or 0
			local fog = point.went > WAVE.START and math.min(math.max(strength, 0) * 2, 1) or 0
			point.seen = point.seen + (fog - point.seen) * math.min(WAVE.FADES * dt, 1)
			if strength > 0.02 or point.seen > 0.02 then kept[#kept + 1] = point end
		end
		wave.points = kept
		if #kept == 0 then table.remove(waves, w) end
	end
end

-- a point got to something. Only windows break, the explosion itself is for walls
function shockWindow(wave, point)
	local strength = waveStrength(wave, point) * wave.breaks
	if strength < WAVE.WINDOWS or not IsHandleValid(point.shape) then return end
	local pos = Vec(point.x + point.dx * 0.1, point.y + point.dy * 0.1, point.z + point.dz * 0.1)
	if GetShapeMaterialAtPosition(point.shape, pos) == "glass" then MakeHole(pos, WAVE.WINDOW * math.min(0.5 + strength, 1)) end
end

-- What the wave got to since the last tick, that's between two distances from the explosion
function shockThings(wave, from, to)
	local start = Vec(wave.x, wave.y, wave.z)
	-- how strong it is there and in what direction, or nil when it's not there or something is in front of it. A bit of what
	-- is hit first can be of the thing itself, size is how large that is.
	local function shock(pos, size)
		local way = VecSub(pos, start)
		local far = VecLength(way)
		if far < from or far >= to then return nil end
		local dir = VecScale(way, 1 / math.max(far, 0.01))
		if far > size and airRay(start, dir, far - size) then return nil end
		return 1 - far / wave.reach, dir
	end

	if wave.breaks > 0 then
		for _, shape in ipairs(FindShapes("explosive", true)) do
			local low, high = GetShapeBounds(shape)
			local middle = VecLerp(low, high, 0.5)
			local strength = shock(middle, VecLength(VecSub(high, low)) / 2 + 0.2)
			if strength ~= nil and strength * wave.breaks > WAVE.TANKS then
				-- a dent on the side of the explosion, Teardown does the rest
				local hit, point = GetShapeClosestPoint(shape, start)
				if hit then MakeHole(point, 0.4, 0.4, 0.4) end
			end
		end
	end
	if wave.push <= 0 then return end
	QueryRequire("physical dynamic")
	local bodies = QueryAabbBodies(Vec(wave.x - to, wave.y - to, wave.z - to), Vec(wave.x + to, wave.y + to, wave.z + to))
	local shoved = 0
	for i=1, #bodies do
		local body = bodies[i]
		local mass = GetBodyMass(body)
		local low, high = GetBodyBounds(body)
		local size = VecSub(high, low)
		local strength, dir = shock(VecLerp(low, high, 0.5), VecLength(size) / 2 + 0.2)
		if strength ~= nil and mass > 0 and shoved < WAVE.MOST_BODIES then
			shoved = shoved + 1
			local side = (size[1] * size[2] * size[3]) ^ (2 / 3)
			local speed = math.min(WAVE.SHOVE * side * strength ^ 2 / mass, WAVE.FASTEST) * wave.push
			-- not exactly in the middle, so it tumbles
			local spot = Vec(low[1] + size[1] * (0.3 + 0.4 * math.random()), low[2] + size[2] * (0.3 + 0.4 * math.random()), low[3] + size[3] * (0.3 + 0.4 * math.random()))
			ApplyBodyImpulse(body, spot, VecScale(dir, speed * mass))
		end
	end
	local strength, dir = shock(VecAdd(GetPlayerTransform().pos, Vec(0, 1, 0)), 0.5)
	if strength ~= nil then SetPlayerVelocity(VecAdd(GetPlayerVelocity(), VecScale(dir, WAVE.PLAYER * strength * wave.push))) end
end

-- The half behind the explosion has to be drawn before the fire, and the half in front after it
function drawWaves(front)
	if #waves == 0 or humidity.value <= 0 then return end
	local camera = GetCameraTransform()
	local eye, back = camera.pos, TransformToParentVec(camera, Vec(0, 0, 1))
	local white, thick = fogWhite(), WAVE.THICK * humidity.value / 100
	local pos = Vec()
	local place = Transform(pos, camera.rot)
	pos = place.pos
	for w=1, #waves do
		local wave = waves[w]
		local middle = (wave.x - eye[1]) * back[1] + (wave.y - eye[2]) * back[2] + (wave.z - eye[3]) * back[3]
		for i=1, #wave.points do
			local point = wave.points[i]
			local depth = (point.x - eye[1]) * back[1] + (point.y - eye[2]) * back[2] + (point.z - eye[3]) * back[3]
			if point.seen > 0.01 and depth < 0 and (depth > middle) == front then
				local size = wave.size * point.went
				-- one that's right in front of the eyes would hide everything
				local x, y, z = point.x - eye[1], point.y - eye[2], point.z - eye[3]
				local along = (x * point.dx + y * point.dy + z * point.dz) ^ 2 / (x * x + y * y + z * z)
				local alpha = thick * (1 - (1 - WAVE.MIDDLE) * along) * point.seen * math.min(-depth / (size * 2), 1)
				pos[1], pos[2], pos[3] = point.x, point.y, point.z
				DrawSprite(fogPicture, place, size, size, white, white, white, alpha, true, false, false)
			end
		end
	end
end
