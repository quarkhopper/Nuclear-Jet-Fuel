#include "Defs.lua"
#include "Utils.lua"
#include "OptionSet.lua"
#include "Bombs.lua"

-- Rockets that bring a bomb somewhere. They fly straight on. The fuse is how far before the target it goes off. Below 0 it goes
-- that far in to the target first, and makes a hole through everything on its way.
ROCKET = {
	SPEED = 90, -- m/s
	PAUSE = 0.5, -- seconds between rockets when you hold the button
	FURTHEST = 300, -- meters, then it's gone
	HOLE = 0.35, -- meters, the radius of what it drills
	DRILL = 0.3, -- meters between those holes
	NOSE = 1.15, -- meters from its nose to the middle of the model, with room for the hole so that doesn't break the rocket
	TAIL = 2, -- meters from its nose to where the smoke comes out
	PUFF = 0.4 -- meters between puffs of smoke
}
-- What Teardown can't make holes in, it goes off right there. The same for a wall where the drill cuts nothing
ROCKET_STOPS = {rock = true, heavymetal = true, unphysical = true}

rockets = {}
launchSound = LoadSound("MOD/snd/rocket_launch.ogg")
fuse = create_mode_option(option_type.numeric, 0, "fuse", "Rockets: meters before the target (below 0 = drills in to it)")
OPTION_RANGES.fuse = {-10, 20, 0.5}

function fuseText()
	if fuse.value == 0 then return "on impact" end
	return math.abs(fuse.value).." m "..(fuse.value > 0 and "before" or "in to").." the target"
end

function fireRocket(from, dir)
	local rot = QuatLookAt(from, VecAdd(from, dir))
	local spawned = Spawn("MOD/prefab/Rocket.xml", Transform(VecAdd(from, VecScale(dir, -ROCKET.NOSE)), rot), true)
	-- pos is its nose. drilled is nil until it hits something
	rockets[#rockets + 1] = {pos = from, dir = dir, rot = rot, body = spawned[1], shape = spawned[2], fuse = fuse.value, flown = 0, drilled = nil}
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
			table.insert(toDetonate, 1, {pos = rocket.pos, dir = normal, body = rocket.body, now = true})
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
		local hit, dist, out = QueryRaycast(rocket.pos, rocket.dir, step + math.max(rocket.fuse, 0))
		if hit and rocket.fuse < 0 then
			rocket.pos, rocket.drilled, step = VecAdd(rocket.pos, VecScale(rocket.dir, dist)), 0, step - dist
		else
			-- when the target is closer than that from the start, it goes off right away
			if hit then done, normal, step = true, rocket.fuse == 0 and out or nil, math.max(dist - rocket.fuse, 0) end
			rocket.pos = VecAdd(rocket.pos, VecScale(rocket.dir, step))
		end
	end
	if rocket.drilled ~= nil then done, normal = drillRocket(rocket, step) end
	rocket.flown = rocket.flown + VecLength(VecSub(rocket.pos, start))
	drawRocket(rocket, start)
	return done, normal
end

-- Goes on through whatever is in the way, until it's as deep as the fuse says or something is too hard. Returns the same
function drillRocket(rocket, step)
	while step > 0 do
		local far = math.min(ROCKET.DRILL, step, -rocket.fuse - rocket.drilled)
		for i=1, #rockets do QueryRejectShape(rockets[i].shape) end
		local hit, dist, out, shape = QueryRaycast(rocket.pos, rocket.dir, far + 0.05)
		if hit and (ROCKET_STOPS[GetShapeMaterialAtPosition(shape, VecAdd(rocket.pos, VecScale(rocket.dir, dist + 0.05)))]
			or MakeHole(VecAdd(rocket.pos, VecScale(rocket.dir, far)), ROCKET.HOLE, ROCKET.HOLE, ROCKET.HOLE) == 0) then
			rocket.pos = VecAdd(rocket.pos, VecScale(rocket.dir, dist))
			-- inside of something there's no surface, then it's back the way it came
			return true, dist > 0 and out or VecScale(rocket.dir, -1)
		end
		rocket.pos, rocket.drilled, step = VecAdd(rocket.pos, VecScale(rocket.dir, far)), rocket.drilled + far, step - far
		if rocket.drilled >= -rocket.fuse - 0.001 then return true end
	end
	return false
end

function drawRocket(rocket, start)
	local place = Transform(VecAdd(rocket.pos, VecScale(rocket.dir, -ROCKET.NOSE)), rocket.rot)
	-- the bottom of the model is at 0
	place.pos = TransformToParentPoint(place, Vec(0, -0.2, 0))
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
