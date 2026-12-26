#include "Utils.lua"
#include "Defs.lua"
#include "Types.lua"
#include "HSVRGB.lua"

-- Lowest value, highest value and step of the slider for each option. Values outside of
-- these can still be typed.
OPTION_RANGES = {
	sparksSimulation = {50, 2000, 50},
	bombEnergy = {10, 5000, 10},
	bombSparks = {5, 500, 5},
	detonationTrigger = {-1, 500, 1},
	fireballSparksMax = {10, 2000, 10},
	fireballRadius = {1, 20, 0.5},
	blastPowerPrimary = {0.5, 4, 0.1},
	blastSpeed = {0, 4, 0.1},
	sparkHurt = {0, 1, 0.01},
	sparkHoleVoxelsSoft = {0, 20, 1},
	sparkHoleVoxelsMedium = {0, 20, 1},
	sparkHoleVoxelsHard = {0, 20, 1},
	ignitionRadius = {0, 20, 0.5},
	ignitionFreq = {1, 200, 1},
	firesPerTick = {0, 30, 1},
	impulsePower = {-50, 50, 1},
	impulseRad = {1, 20, 0.5},
	impulseTrials = {0, 200, 5},
	fireballBuoyancy = {0, 4, 0.1},
	fireballRoll = {0, 12, 0.1},
	fireballExpansion = {0, 3, 0.05},
	fireballRollTime = {1, 100, 1},
	fireballCooling = {5, 400, 5},
	sparkFizzleFreq = {1, 120, 1},
	sparkSpawnsUpper = {0, 20, 1},
	sparkSpawnsLower = {0, 20, 1},
	sparkSplitFreqStart = {1, 100, 1},
	sparkSplitFreqEnd = {1, 600, 1},
	sparkSplitFreqInc = {0, 10, 1},
	sparkSplitDirVariation = {0, 2, 0.05},
	debrisDrag = {0, 2, 0.05},
	fireStickiness = {0, 1, 0.05},
	sparkDeathSpeed = {0, 0.1, 0.001},
	sparkSplitSpeed = {0, 1, 0.01},
	sparkSplitSpeedVariation = {0, 1, 0.05},
	sparkSpeedReduction = {0, 1, 0.05},
	fireSoftness = {0.2, 2, 0.05},
	fireContrast = {0, 1, 0.05},
	fireLobes = {0, 2, 0.05},
	fireGlow = {0, 5, 0.1},
	sparkPuffLife = {0.1, 6, 0.1},
	sparkSmokeLife = {0.1, 10, 0.1},
	sparkTileRadMax = {1, 10, 1},
	sparkTileRadMin = {1, 10, 1},
	sparkSmokeTileSize = {0.05, 2, 0.05},
	sparkLightIntensity = {0, 20, 0.5}
}
COLOR_RANGES = {{0, 359, 1}, {0, 1, 0.01}, {0, 1, 0.01}}
DIRECTION_RANGE = {-1, 1, 0.1}

function createDefaultOptions()
    local oSet = create_option_set()
    oSet.name = "default"
    oSet.version = CURRENT_VERSION

	-- colors

	oSet.sparkColor = create_mode_option(
		option_type.color,
		Vec(7.7, 0.99, 0.65),
		"sparkColor",
		"Spark color")
	oSet.options[#oSet.options + 1] = oSet.sparkColor

	oSet.smokeColor = create_mode_option(
		option_type.color,
		Vec(0, 0, 0.1),
		"smokeColor",
		"Smoke color")
	oSet.options[#oSet.options + 1] = oSet.smokeColor

	oSet.fireballDirection = create_mode_option(
		option_type.vec,
		Vec(0, 1, 0),
		"fireballDirection",
		"Fireball travel direction")
	oSet.options[#oSet.options + 1] = oSet.fireballDirection

	-- simulation

	oSet.sparksSimulation = create_mode_option(
		option_type.numeric,
		500,
		"sparksSimulation",
		"Sparks simulation limit, all fireballs together")
	oSet.options[#oSet.options + 1] = oSet.sparksSimulation

	-- blast effects

	oSet.bombEnergy = create_mode_option(
		option_type.numeric,
		1000,
		"bombEnergy",
		"Bomb energy at detonation (affects lifespan)")
	oSet.options[#oSet.options + 1] = oSet.bombEnergy

	oSet.bombSparks = create_mode_option(
		option_type.numeric,
		100,
		"bombSparks",
		"Bomb sparks at detonation (affects size)")
	oSet.options[#oSet.options + 1] = oSet.bombSparks

	oSet.detonationTrigger = create_mode_option(
		option_type.numeric,
		-1,
		"detonationTrigger",
		"Next bomb waits until sparks drop to (-1 = no waiting)")
	oSet.options[#oSet.options + 1] = oSet.detonationTrigger

	oSet.fireballSparksMax = create_mode_option(
		option_type.numeric,
		2000,
		"fireballSparksMax",
		"Maximum number of sparks per one fireball")
	oSet.options[#oSet.options + 1] = oSet.fireballSparksMax

	oSet.fireballRadius = create_mode_option(
		option_type.numeric,
		8,
		"fireballRadius",
		"Fireball radius (affects lumpiness)")
	oSet.options[#oSet.options + 1] = oSet.fireballRadius

	oSet.blastPowerPrimary = create_mode_option(
		option_type.numeric,
		2,
		"blastPowerPrimary",
		"Blast power")
	oSet.options[#oSet.options + 1] = oSet.blastPowerPrimary

	oSet.blastSpeed = create_mode_option(
		option_type.numeric,
		1,
		"blastSpeed",
		"Blast speed at detonation (affects size)")
	oSet.options[#oSet.options + 1] = oSet.blastSpeed

	oSet.sparkHurt = create_mode_option(
		option_type.numeric,
		0.01,
		"sparkHurt",
		"Player hurt threshold")
	oSet.options[#oSet.options + 1] = oSet.sparkHurt

	oSet.sparkHoleVoxelsSoft = create_mode_option(
		option_type.numeric,
		3,
		"sparkHoleVoxelsSoft",
		"Erosion, soft materials (number of voxel)")
	oSet.options[#oSet.options + 1] = oSet.sparkHoleVoxelsSoft

	oSet.sparkHoleVoxelsMedium = create_mode_option(
		option_type.numeric,
		2,
		"sparkHoleVoxelsMedium",
		"Erosion, medium materials (number of voxel)")
	oSet.options[#oSet.options + 1] = oSet.sparkHoleVoxelsMedium

	oSet.sparkHoleVoxelsHard = create_mode_option(
		option_type.numeric,
		1,
		"sparkHoleVoxelsHard",
		"Erosion, hard materials (number of voxel)")
	oSet.options[#oSet.options + 1] = oSet.sparkHoleVoxelsHard

	oSet.ignitionRadius = create_mode_option(
		option_type.numeric,
		5,
		"ignitionRadius",
		"Fire ignition and player hurt radius")
	oSet.options[#oSet.options + 1] = oSet.ignitionRadius

	oSet.ignitionFreq = create_mode_option(
		option_type.numeric,
		10,
		"ignitionFreq",
		"First ignition frequency (1 = every hit, + for less frequent)")
	oSet.options[#oSet.options + 1] = oSet.ignitionFreq

	oSet.firesPerTick = create_mode_option(
		option_type.numeric,
		2,
		"firesPerTick",
		"Most fires started at once (per tick)")
	oSet.options[#oSet.options + 1] = oSet.firesPerTick

	oSet.impulsePower = create_mode_option(
		option_type.numeric,
		-5,
		"impulsePower",
		"Impulse power")
	oSet.options[#oSet.options + 1] = oSet.impulsePower

	oSet.impulseRad = create_mode_option(
		option_type.numeric,
		6,
		"impulseRad",
		"Impulse radius")
	oSet.options[#oSet.options + 1] = oSet.impulseRad

	oSet.impulseTrials = create_mode_option(
		option_type.numeric,
		100,
		"impulseTrials",
		"Nearest number of shapes to impulse per tick")
	oSet.options[#oSet.options + 1] = oSet.impulseTrials

	oSet.fireballBuoyancy = create_mode_option(
		option_type.numeric,
		1,
		"fireballBuoyancy",
		"Fireball buoyancy (how fast it rises)")
	oSet.options[#oSet.options + 1] = oSet.fireballBuoyancy

	oSet.fireballRoll = create_mode_option(
		option_type.numeric,
		3,
		"fireballRoll",
		"Fireball roll (strength of the mushroom ring, 0 = none)")
	oSet.options[#oSet.options + 1] = oSet.fireballRoll

	oSet.fireballExpansion = create_mode_option(
		option_type.numeric,
		0.5,
		"fireballExpansion",
		"Fireball expansion as it rises")
	oSet.options[#oSet.options + 1] = oSet.fireballExpansion

	oSet.fireballRollTime = create_mode_option(
		option_type.numeric,
		15,
		"fireballRollTime",
		"Ticks for the fireball to roll into a ring")
	oSet.options[#oSet.options + 1] = oSet.fireballRollTime

	oSet.fireballCooling = create_mode_option(
		option_type.numeric,
		90,
		"fireballCooling",
		"Ticks for the fireball to cool (loses lift)")
	oSet.options[#oSet.options + 1] = oSet.fireballCooling

	-- explosion character

	oSet.sparkFizzleFreq = create_mode_option(
		option_type.numeric,
		30,
		"sparkFizzleFreq",
		"Fizzle frequency (1 = always, + for less frequent)")
	oSet.options[#oSet.options + 1] = oSet.sparkFizzleFreq

	oSet.sparkSpawnsUpper = create_mode_option(
		option_type.numeric,
		4,
		"sparkSpawnsUpper",
		"Spawns max")
	oSet.options[#oSet.options + 1] = oSet.sparkSpawnsUpper

	oSet.sparkSpawnsLower = create_mode_option(
		option_type.numeric,
		2,
		"sparkSpawnsLower",
		"Spawns min")
	oSet.options[#oSet.options + 1] = oSet.sparkSpawnsLower

	oSet.sparkSplitFreqStart = create_mode_option(
		option_type.numeric,
		10,
		"sparkSplitFreqStart",
		"Split frequency start (1 = always, + for less frequent)")
	oSet.options[#oSet.options + 1] = oSet.sparkSplitFreqStart

	oSet.sparkSplitFreqEnd = create_mode_option(
		option_type.numeric,
		100,
		"sparkSplitFreqEnd",
		"Split frequency end (1 = always, + for less frequent)")
	oSet.options[#oSet.options + 1] = oSet.sparkSplitFreqEnd

	oSet.sparkSplitFreqInc = create_mode_option(
		option_type.numeric,
		1,
		"sparkSplitFreqInc",
		"Split 1/freq increase")
	oSet.options[#oSet.options + 1] = oSet.sparkSplitFreqInc

	oSet.sparkSplitDirVariation = create_mode_option(
		option_type.numeric,
		0.8,
		"sparkSplitDirVariation",
		"Split dir variation")
	oSet.options[#oSet.options + 1] = oSet.sparkSplitDirVariation

	oSet.debrisDrag = create_mode_option(
		option_type.numeric,
		0.8,
		"debrisDrag",
		"Debris drag (how much flying objects pull fire along)")
	oSet.options[#oSet.options + 1] = oSet.debrisDrag

	oSet.fireStickiness = create_mode_option(
		option_type.numeric,
		1,
		"fireStickiness",
		"Stickiness (how much fire holds together)")
	oSet.options[#oSet.options + 1] = oSet.fireStickiness

	oSet.sparkDeathSpeed = create_mode_option(
		option_type.numeric,
		0.02,
		"sparkDeathSpeed",
		"Death speed")
	oSet.options[#oSet.options + 1] = oSet.sparkDeathSpeed

	oSet.sparkSplitSpeed = create_mode_option(
		option_type.numeric,
		0.25,
		"sparkSplitSpeed",
		"Split speed")
	oSet.options[#oSet.options + 1] = oSet.sparkSplitSpeed

	oSet.sparkSplitSpeedVariation = create_mode_option(
		option_type.numeric,
		0.1,
		"sparkSplitSpeedVariation",
		"Split speed variation")
	oSet.options[#oSet.options + 1] = oSet.sparkSplitSpeedVariation

	oSet.sparkSpeedReduction = create_mode_option(
		option_type.numeric,
		0.5,
		"sparkSpeedReduction",
		"Air drag (how firmly the fireball carries sparks, 0 to 1)")
	oSet.options[#oSet.options + 1] = oSet.sparkSpeedReduction

-- aesthetics

	oSet.fireSoftness = create_mode_option(
		option_type.numeric,
		0.9,
		"fireSoftness",
		"Fire softness (size of puffs compared to the space between them)")
	oSet.options[#oSet.options + 1] = oSet.fireSoftness

	oSet.fireContrast = create_mode_option(
		option_type.numeric,
		0.8,
		"fireContrast",
		"Billows (difference between hot and dark parts of the fire)")
	oSet.options[#oSet.options + 1] = oSet.fireContrast

	oSet.fireLobes = create_mode_option(
		option_type.numeric,
		1.4,
		"fireLobes",
		"Lobes (how deep the shapes in the surface of the fire are)")
	oSet.options[#oSet.options + 1] = oSet.fireLobes

	oSet.fireGlow = create_mode_option(
		option_type.numeric,
		2,
		"fireGlow",
		"Glow of the fire itself")
	oSet.options[#oSet.options + 1] = oSet.fireGlow

	oSet.sparkPuffLife = create_mode_option(
		option_type.numeric,
		1.5,
		"sparkPuffLife",
		"Spark puff particle life (glowing fire particles)")
	oSet.options[#oSet.options + 1] = oSet.sparkPuffLife

	oSet.sparkSmokeLife = create_mode_option(
		option_type.numeric,
		1.5,
		"sparkSmokeLife",
		"Smoke particle life (lingering dark particles)")
	oSet.options[#oSet.options + 1] = oSet.sparkSmokeLife

	oSet.sparkTileRadMax = create_mode_option(
		option_type.numeric,
		3,
		"sparkTileRadMax",
		"Spark size max")
	oSet.options[#oSet.options + 1] = oSet.sparkTileRadMax

	oSet.sparkTileRadMin = create_mode_option(
		option_type.numeric,
		2,
		"sparkTileRadMin",
		"Spark size min")
	oSet.options[#oSet.options + 1] = oSet.sparkTileRadMin

	oSet.sparkSmokeTileSize = create_mode_option(
		option_type.numeric,
		0.45,
		"sparkSmokeTileSize",
		"Smoke tile size")
	oSet.options[#oSet.options + 1] = oSet.sparkSmokeTileSize

	oSet.sparkLightIntensity = create_mode_option(
		option_type.numeric,
		3,
		"sparkLightIntensity",
		"Spark light intensity")
	oSet.options[#oSet.options + 1] = oSet.sparkLightIntensity

    return oSet
end
