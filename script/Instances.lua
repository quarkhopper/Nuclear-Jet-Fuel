#include "Utils.lua"
#include "Types.lua"
#include "Defs.lua"
#include "HSVRGB.lua"

function createFireballInst()
	local inst = {}
	inst.sparks = {}
	inst.center = Vec()
	inst.dir = Vec()
	inst.impulse = nil
	inst.radius = nil
	return inst
end

function createSparkInst(source)
	local inst = {}
	inst.pos = Vec() -- set on init
	inst.speed = 0 -- set on init
	inst.dir = source.dir or random_vec(1)
	inst.splitsRemaining = source.splitCount or source.splitsRemaining
	inst.impulse = source.impulse
	inst.fizzleFreq = source.fizzleFreq
	inst.splitSpeed = source.splitSpeed
	inst.splitFreq = source.splitFreq or TOOL.sparkSplitFreqStart.value
	inst.fireballRadius = source.fireballRadius
	inst.fireballSparksMax = source.fireballSparksMax
	inst.buoyancy = source.buoyancy
	inst.roll = source.roll
	inst.expansion = source.expansion
	inst.scale = source.scale or 1 -- how large the explosion is that it came from, 1 is normal
	inst.group = source.group or 0 -- the fireball it belongs to
	inst.lostCount = 0 -- times in a row that it couldn't see the heart of its fireball
	inst.age = source.age or 0 -- ticks since the gas was released
	inst.heat = source.heat or 1 -- 1 is fire, 0 is smoke
	-- which way the pressure wave takes it (set by the simulation), and a bit to the side of that
	inst.blastDir = nil
	inst.blastX = math.random() * 0.24 - 0.12
	inst.blastY = math.random() * 0.24 - 0.12
	inst.blastZ = math.random() * 0.24 - 0.12
	inst.dragged = source.dragged or 0 -- 1 when it's behind a moving object
	inst.risen = source.risen or 0 -- how far up it went with the fireball
	inst.clear = 0 -- how far it can go before it has to look for surfaces again
	inst.lookX, inst.lookY, inst.lookZ = 0, 0, 0 -- the direction it looked in
	inst.astray = 0 -- how far it is from there by now
	inst.drawn = source.drawn or 0 -- how much further it goes than gas that spreads out evenly
	inst.stir = source.stir or 10 -- how fast it moves inside of the fireball, meters per second
	inst.ticksOffSurface = 100 -- hasn't touched anything yet
	inst.ticksTrapped = 0 -- counts down after being stopped by a ceiling
	inst.layer = math.random() -- place in the layer of fire under a ceiling, 0 = top
	return inst
end

function createBombInst(shape)
	local inst = {}
	inst.position = Vec() -- set when ready to detonate
	inst.dir = nil
	inst.shape = shape
	inst.impulse = TOOL.impulsePower.value
	inst.sparkCount = TOOL.bombSparks.value
	inst.splitSpeed = TOOL.sparkSplitSpeed.value
	inst.fizzleFreq = TOOL.sparkFizzleFreq.value
	inst.splitCount = math.ceil((TOOL.bombEnergy.value * 10^2)/math.max(inst.sparkCount, 1))
	inst.fireballRadius = TOOL.fireballRadius.value
	inst.fireballSparksMax = TOOL.fireballSparksMax.value
	inst.buoyancy = TOOL.fireballBuoyancy.value
	inst.roll = TOOL.fireballRoll.value
	inst.expansion = TOOL.fireballExpansion.value
	return inst
end
