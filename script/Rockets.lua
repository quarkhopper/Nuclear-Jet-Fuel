#include "Defs.lua"
#include "Utils.lua"
#include "OptionSet.lua"
#include "Bombs.lua"

-- Rockets that bring a bomb somewhere. They fly straight on. The fuse is how far in to the target it goes off, and it makes a
-- hole through everything on its way there. Below 0 it goes off that far before the target.
ROCKET = {
	SPEED = 75, -- m/s
	PAUSE = 0.5, -- seconds between rockets when you hold the button
	FURTHEST = 300, -- meters, then it's gone
	HOLE = 0.35, -- meters, the radius of what it drills
	DRILL = 0.3, -- meters between those holes
	BACK = 1, -- meters back from what it can't drill in to, or it could go off under that
	NOSE = 1.15, -- meters from its nose to the middle of the model, with room for the hole so that doesn't break the rocket
	TAIL = 2, -- meters from its nose to where the smoke comes out
	PUFF = 0.4 -- meters between puffs of smoke
}
-- What Teardown can't make holes in, it goes off in front of that. The same for a wall that's still there after drilling
ROCKET_STOPS = {rock = true, heavymetal = true, unphysical = true}

rockets = {}
launchSound = LoadSound("MOD/snd/rocket_launch.ogg")
fuse = create_mode_option(option_type.numeric, 0, "fuse", "Rockets: meters into the target (below 0 = before it)")
OPTION_RANGES.fuse = {-20, 10, 0.5}

function fuseText()
	if fuse.value == 0 then return "on impact" end
	return math.abs(fuse.value).." m "..(fuse.value < 0 and "before" or "into").." the target"
end

function fireRocket(from, dir)
	local rot = QuatLookAt(from, VecAdd(from, dir))
	local spawned = Spawn("MOD/prefab/Rocket.xml", Transform(VecAdd(from, VecScale(dir, -ROCKET.NOSE)), rot), true)
	-- pos is its nose. drilled is nil until it hits something
	-- the middle of the model, seen from its body
	local x, y, z, voxel = GetShapeSize(spawned[2])
	local middle = TransformToParentPoint(GetShapeLocalTransform(spawned[2]), VecScale(Vec(x, y, z), voxel / 2))
	rockets[#rockets + 1] = {middle = middle, pos = from, dir = dir, rot = rot, body = spawned[1], shape = spawned[2], fuse = fuse.value, flown = 0, drilled = nil}
	PlaySound(launchSound, from, 10)
end

function clearRockets()
	for i=1, #rockets do Delete(rockets[i].body) end
	rockets = {}
end

function rocketTick(dt)
	for i=#rockets, 1, -1 do
		local rocket = rockets[i]
		-- something else broke it
		local done, normal = IsShapeBroken(rocket.shape), nil
		if not done then done, normal = moveRocket(rocket, ROCKET.SPEED * dt) end
		if done then
			-- it's a bomb like any other, but it doesn't wait for its turn
			table.insert(toDetonate, 1, {pos = rocket.pos, dir = normal, out = VecScale(rocket.dir, -1), body = rocket.body, now = true})
		end
		if done or rocket.flown > ROCKET.FURTHEST then
			if not done then Delete(rocket.body) end
			table.remove(rockets, i)
		end
	end
end

-- Returns if it has to go off, and which way is out when that's on a surface
function moveRocket(rocket, step)
	local done, normal, start = false, nil, rocket.pos
	if rocket.drilled == nil then
		-- other rockets aren't a target
		for i=1, #rockets do QueryRejectShape(rockets[i].shape) end
		local hit, dist, out, shape = QueryRaycast(rocket.pos, rocket.dir, step + math.max(-rocket.fuse, 0))
		if hit and rocket.fuse > 0 then
			rocket.pos, rocket.drilled, step = VecAdd(rocket.pos, VecScale(rocket.dir, dist)), 0, step - dist
			rocket.free, rocket.stuck = 0, 0
		elseif hit and rocket.fuse == 0 and tooHard(shape, VecAdd(rocket.pos, VecScale(rocket.dir, dist + 0.05))) then
			done, rocket.pos = true, VecAdd(rocket.pos, VecScale(rocket.dir, math.max(dist - ROCKET.BACK, 0)))
		else
			-- when the target is closer than that from the start, it goes off right away
			if hit then done, normal, step = true, rocket.fuse == 0 and out or nil, math.max(dist + rocket.fuse, 0) end
			rocket.pos = VecAdd(rocket.pos, VecScale(rocket.dir, step))
		end
	end
	if rocket.drilled ~= nil then done = drillRocket(rocket, step) end
	rocket.flown = rocket.flown + VecLength(VecSub(rocket.pos, start))
	drawRocket(rocket, start)
	return done, normal
end

function tooHard(shape, point)
	return ROCKET_STOPS[GetShapeMaterialAtPosition(shape, point)]
end

-- Goes on through whatever is in the way, until it's as deep as the fuse says or something is too hard. Returns if it's done
function drillRocket(rocket, step)
	-- Is it really open, as far as it drilled? The holes can be in something else that's next to an unbreakable floor.
	local behind = rocket.drilled - rocket.free
	if behind > 0 then
		QueryRequire("physical static")
		QueryRejectShape(rocket.shape)
		local hit, dist = QueryRaycast(VecAdd(rocket.pos, VecScale(rocket.dir, -behind)), rocket.dir, behind)
		if hit then
			-- a few ticks, to be sure that it's not just a hole that's late
			rocket.stuck = rocket.stuck + 1
			if rocket.stuck < 3 then return false end
			return stopRocket(rocket, behind - dist)
		end
		rocket.free, rocket.stuck = rocket.drilled, 0
	end
	if rocket.drilled >= rocket.fuse - 0.001 then return true end
	while step > 0.001 and rocket.drilled < rocket.fuse - 0.001 do
		local far = math.min(ROCKET.DRILL, step, rocket.fuse - rocket.drilled)
		for i=1, #rockets do QueryRejectShape(rockets[i].shape) end
		local hit, dist, _, shape = QueryRaycast(rocket.pos, rocket.dir, far + 0.05)
		if hit then
			if tooHard(shape, VecAdd(rocket.pos, VecScale(rocket.dir, dist + 0.05))) then return stopRocket(rocket, -dist) end
			MakeHole(VecAdd(rocket.pos, VecScale(rocket.dir, far)), ROCKET.HOLE, ROCKET.HOLE, ROCKET.HOLE)
		end
		rocket.pos, rocket.drilled, step = VecAdd(rocket.pos, VecScale(rocket.dir, far)), rocket.drilled + far, step - far
	end
	return false
end

-- too hard, this far behind the nose. It goes off a bit in front of that
function stopRocket(rocket, behind)
	rocket.pos = VecAdd(rocket.pos, VecScale(rocket.dir, -behind - ROCKET.BACK))
	return true
end

function drawRocket(rocket, start)
	local place = Transform(VecAdd(rocket.pos, VecScale(rocket.dir, -ROCKET.NOSE)), rocket.rot)
	place.pos = TransformToParentPoint(place, VecScale(rocket.middle, -1))
	SetBodyTransform(rocket.body, place)
	SetBodyDynamic(rocket.body, false)
	local tail = VecAdd(rocket.pos, VecScale(rocket.dir, -ROCKET.TAIL))
	-- not in front of your eyes
	local far = math.min(VecLength(VecSub(rocket.pos, start)), rocket.flown - ROCKET.TAIL - 1)
	if far <= 0 then return end
	PointLight(tail, 1, 0.45, 0.1, 8)
	ParticleReset()
	ParticleType("smoke")
	ParticleTile(5)
	ParticleColor(1, 0.5, 0.15)
	ParticleEmissive(6, 0)
	ParticleAlpha(0.9, 0)
	ParticleRadius(0.2, 0.05)
	SpawnParticle(tail, Vec(), 0.1)
	ParticleReset()
	ParticleType("smoke")
	ParticleColor(0.25, 0.25, 0.25, 0.08, 0.08, 0.08)
	ParticleAlpha(0.6, 0, "easeout")
	ParticleRadius(0.12, 0.5)
	ParticleDrag(1)
	for back=0, far, ROCKET.PUFF do
		SpawnParticle(VecAdd(tail, VecScale(rocket.dir, -back)), random_vec(0.4), 1.2)
	end
end
