#include "Utils.lua"
#include "Defs.lua"
#include "Air.lua"
#include "OptionSet.lua"

-- Condensation in the air around the fire, like the skirts and caps of a nuclear cloud. The air is full of parcels of damp
-- air that go where the air in Air.lua goes, and know from how high they came. Air that's lifted gets cooler, and so does air
-- where the pressure is low. When it's too cool for the water in it you see fog. Heat dries it. Nothing in here knows what a
-- skirt is: some layers of air are damper than others, and those show first. It's only for the looks, it changes nothing.
VAPOR = {
	SPACE = 2.5, -- cells between the parcels, larger is faster and less sharp
	WIDE = 14, HIGH = 34, BELOW = 3, -- cells around the explosion that have them
	DRY = 1, -- how much further from fog the air is when it's less humid. It goes with the logarithm, like it really does
	LAYERS = 0.4, -- how much drier some layers are than others
	LAYER = 7, -- cells from one damp layer to the next
	LIFTED = 0.16, -- how much closer to fog it gets for each cell it's lifted. Real bombs are a lot larger, and so is what this does
	SUCKED = 0.0025, -- and for each bit of pressure that's missing
	HEATED = 4, -- how much heat dries it
	SOOTY = 2, -- and how much less there is where the fire used up the oxygen. That's smoke, and it has to stay black
	MIXED = 0.75, -- how much of the water it loses each second to the air around it. Less when there's more of it, in larger cells
	SWIRLED = 1, -- and to swirls
	FORMS = 8, -- how fast fog comes and goes, each second
	FADES = 5, -- and how fast you see that, so it never pops up or disappears at once
	SIZE = 4.5, -- of a piece of fog, compared to SPACE
	THICK = 0.19, -- how much you can see it at most
	WHITE = 1.6, -- how much brighter it is than the haze in the map
	DARKEST = 0.5 -- and at night
}

-- In percent, an option like the seconds between bombs, the same for all presets. At 75 the air is as damp as it can be, more
-- than that isn't real.
humidity = create_mode_option(option_type.numeric, 75, "humidity", "Humidity (%), for condensation effects (0 = none)")
OPTION_RANGES.humidity = {0, 100, 1}

-- 1 is as damp as it can be
function dampness()
	return humidity.value / 75
end

function loadFogPicture()
	fogPicture = LoadSprite("MOD/img/fog.png")
end

-- White, and always brighter than the haze behind it. If not it would look like smoke
function fogWhite()
	local red, green, blue = GetEnvironmentProperty("fogcolor")
	return math.max(VAPOR.WHITE * math.max(red or 0, green or 0, blue or 0), VAPOR.DARKEST)
end

-- fills the air with parcels
function startVapor(a)
	local mid, space, random = (AIR.WIDE + 1) / 2, VAPOR.SPACE, math.random
	local start = random() * VAPOR.LAYER
	local damp = dampness()
	-- Over 1 the layers are all damper. Air that's at rest never has fog, or it would show how far the air is worked out.
	local dry, layers = -VAPOR.DRY * math.log(math.min(math.max(damp, 0.001), 1)), VAPOR.LAYERS / math.max(damp, 1)
	a.parcels = {}
	if damp <= 0 then return end
	for y=math.max(a.midY - VAPOR.BELOW, 2), math.min(a.midY + VAPOR.HIGH, AIR.HIGH - 2), space do
		for x=-VAPOR.WIDE, VAPOR.WIDE, space do for z=-VAPOR.WIDE, VAPOR.WIDE, space do
			if x * x + z * z <= VAPOR.WIDE ^ 2 then
				local high = y + (random() - 0.5) * space
				a.parcels[#a.parcels + 1] = {
					x = mid + x + (random() - 0.5) * space, y = high, z = mid + z + (random() - 0.5) * space, from = high,
					vx = 0, vy = 0, vz = 0, fog = 0, seen = 0, water = damp, size = 0.8 + 0.4 * random(),
					dry = dry + layers + layers * math.sin((high + start) / VAPOR.LAYER * math.pi * 2)
				}
			end
		end end
	end
end

-- places are in cells
function moveVapor(step)
	local a = air
	local floor, max, min = math.floor, math.max, math.min
	local cell, wide, high, layer = AIR.CELL, AIR.WIDE, AIR.HIGH, AIR.WIDE * AIR.HIGH
	local parcels, from, to, share, pressure, swirl, oxygen = a.parcels, a.from, a.to, a.share, a.pressure, a.swirl, a.oxygen
	local forms, fades, mixed, scale = min(VAPOR.FORMS * step, 1), min(VAPOR.FADES * step, 1), VAPOR.MIXED * step / cell, step / cell
	for i=1, #parcels do
		local p = parcels[i]
		local x, y, z = floor(p.x + 0.5), floor(p.y + 0.5), floor(p.z + 0.5)
		local n = (z - 1) * high + y
		-- most of them are in air that's at rest
		if from[n] ~= nil and x > from[n] and x < to[n] and y > a.y0 and y < a.y1 and z > a.z0 and z < a.z1 then
			local u, v, w, heat = sampleAir(p.x, p.y, p.z)
			u, v, w = u * scale, v * scale, w * scale
			local at = floor(p.x + u + 0.5) + (floor(p.y + v + 0.5) - 1) * wide + (floor(p.z + w + 0.5) - 1) * layer
			if (share[at] or 0) == 0 then u, v, w = 0, 0, 0 end
			p.vx, p.vy, p.vz = u, v, w
			p.x, p.y, p.z = p.x + u, p.y + v, p.z + w
			local here = x + (y - 1) * wide + (z - 1) * layer
			p.water = p.water * (1 - mixed - swirl[here] * VAPOR.SWIRLED)
			local fog = VAPOR.LIFTED * (p.y - p.from) - VAPOR.SUCKED * min(pressure[here], 0) - p.dry - heat * VAPOR.HEATED - (1 - oxygen[here]) * VAPOR.SOOTY
			p.fog = p.fog + (max(min(fog, 1), 0) * p.water - p.fog) * forms
		elseif p.fog > 0.001 or p.seen > 0.001 then
			p.vx, p.vy, p.vz = 0, 0, 0
			p.water = p.water * (1 - mixed)
			p.fog = p.fog + (max(min(VAPOR.LIFTED * (p.y - p.from) - p.dry, 1), 0) * p.water - p.fog) * forms
		end
		p.seen = p.seen + (p.fog - p.seen) * fades
	end
end

-- Where the fog is in each layer of drawAir, so it can be inside of the smoke and behind it
function layerVapor(eye, back, ahead, furthest, scale)
	local a, cell, layers = air, AIR.CELL, {}
	for i=1, #a.parcels do
		local p = a.parcels[i]
		if p.seen > 0.01 then
			local x, y, z = a.x + (p.x + p.vx * ahead) * cell, a.y + (p.y + p.vy * ahead) * cell, a.z + (p.z + p.vz * ahead) * cell
			local depth = -((x - eye[1]) * back[1] + (y - eye[2]) * back[2] + (z - eye[3]) * back[3])
			if depth > 0 then
				local index = math.min(math.max(math.floor((furthest - depth) * scale) + 1, 1), AIR.LAYERS)
				layers[index] = layers[index] or {}
				table.insert(layers[index], {x = x, y = y, z = z, depth = depth, fog = p.seen, size = p.size * VAPOR.SIZE * VAPOR.SPACE * cell})
			end
		end
	end
	return layers
end

function drawVapor(list, place, rot, white)
	-- the last of it goes with the last of the smoke
	local thick = VAPOR.THICK * math.min(#air.bits / (air.most * 0.2), 1)
	place.rot = rot
	for i=1, #list do
		local fog = list[i]
		place.pos[1], place.pos[2], place.pos[3] = fog.x, fog.y, fog.z
		-- one that's right in front of the eyes would hide everything
		DrawSprite(fogPicture, place, fog.size, fog.size, white, white, white, thick * fog.fog * math.min(fog.depth / (fog.size * 2), 1), true, false, false)
	end
end
