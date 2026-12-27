#include "Defs.lua"
#include "Utils.lua"

-- Draws all puffs of fire and smoke. There are two ways to do it:
--
-- Particles: Teardown moves and draws them. They get light from what's around them. But it 
-- doesn't really blend smoke, it leaves out random pixels. That looks grainy, and in to 
-- squares at the edges when it moves fast.
--
-- Smooth: the puffs are kept in a list here, and every one is drawn as a picture every tick. 
-- Those are really see-through. They move along with the gas all the time, so they can last a 
-- lot longer and far fewer are needed.

PUFF_FIRE, PUFF_SMOKE = 1, 2

smoothPuffs = false
puffs = {} -- only used when it's smooth
puffSprites = {{}, {}} -- pictures of fire and of smoke
aroundRoom = 1 -- lower when there are too many of those
aroundDrawn = 0
puffTime = 0
-- How bright it is around each place: the light of all puffs together, and how much they cover.
-- A third of the puffs is added each time, so it takes three to know it again.
glowLight, glowCover = {}, {}
newLight, newCover = {}, {}
glowTurn = 0

function loadPuffSprites()
	for i=1, VALUES.SPRITES do 
		puffSprites[PUFF_FIRE][i] = LoadSprite("MOD/img/fire"..i..".png")
		puffSprites[PUFF_SMOKE][i] = LoadSprite("MOD/img/smoke"..i..".png")
	end
	smoothPuffs = GetString(REG.TOOL_SMOOTH_PUFFS) ~= "0"
end

function setSmoothPuffs(on)
	smoothPuffs = on
	puffs = {}
	SetString(REG.TOOL_SMOOTH_PUFFS, on and "1" or "0")
end

-- how many puffs to make, compared to when they're particles
function puffShare()
	if not smoothPuffs then return 1 end
	-- slow down before there are too many, so new fire is never left out
	return VALUES.SPRITE_SHARE * math.min((1 - #puffs / VALUES.MAX_SPRITES) * 5, 1)
end

-- When there are a lot of puffs already there's less new smoke, to leave room for fire. Fire that 
-- gets too few of them falls apart in to separate flames.
function smokeShare()
	if not smoothPuffs then return 1 end
	return math.min((1 - #puffs / VALUES.MAX_SPRITES) * 2, 1)
end

-- Colors, sizes and glow are at the start and at the end of its life. The fades are parts of 
-- its life: when it's all there, and when it starts to disappear. Life is in seconds. Group is 
-- the fireball it moves along with. Scale is the size of the explosion (see startBlast). 
-- Drawn is how much the gas is drawn out: 0 when it spreads out evenly, and 1 when it goes twice 
-- as far in one direction. The same gas is that much thinner then.
function makePuff(kind, group, scale, drawn, pos, velocity, life, startSize, endSize, alpha, fadeIn, fadeOut, startColor, endColor, startGlow, endGlow, drag)
	-- smoke isn't carried along as well as fire
	if kind == PUFF_SMOKE then drawn = drawn * VALUES.SOOT_FLOW end
	local spin = (math.random() * 2 - 1) * VALUES.PUFF_SPIN
	if smoothPuffs then
		if #puffs >= VALUES.MAX_SPRITES then return end
		if kind == PUFF_SMOKE then endColor = smokeColor() end
		local larger = math.max(kind == PUFF_FIRE and VALUES.SPRITE_FIRE_SIZE or VALUES.SPRITE_SIZE, VALUES.SPRITE_SMALLEST / startSize) * scale
		local picture = math.random(1, VALUES.SPRITES)
		puffs[#puffs + 1] = {
			kind = kind, group = group, scale = scale, drawn = drawn, rough = 0, 
			x = pos[1], y = pos[2], z = pos[3], 
			vx = velocity[1], vy = velocity[2], vz = velocity[3], 
			age = 0, life = life, drag = drag, 
			startSize = startSize * larger, endSize = endSize * larger, 
			alpha = alpha * (kind == PUFF_FIRE and VALUES.SPRITE_FIRE_DENSITY or VALUES.SPRITE_SMOKE_DENSITY), 
			fadeIn = fadeIn, fadeOut = fadeOut, 
			startColor = startColor, endColor = endColor, startGlow = startGlow, endGlow = endGlow, 
			sprite = puffSprites[kind][picture], picture = picture, 
			turn = math.random() * math.pi * 2, spin = spin, stretch = drawn, new = true, 
			flowX = 0, flowY = 0, flowZ = 0, goX = 0, goY = 0, goZ = 0, 
			wait = 0, steady = 1, -- ticks until the flow is worked out again, and how long that was
			turning = 0, stretching = 0, 
			outside = 0.5, lit = 0, 
			share = 1, glowTurn = #puffs % 3, -- how bright it can be, next to what's around it
			alone = 0, seed = math.random(1, 1000), -- what the ones around it are like
			look = math.random(1, 3) -- ticks until it looks for surfaces
		}
		return
	end
	local most = VALUES.MAX_PUFF_RADIUS
	-- Teardown moves these, so they can only go along with the clock of the fire when they're made
	velocity, life = VecScale(velocity, tempo), life / tempo
	ParticleReset()
	ParticleType("smoke")
	ParticleTile(math.random(0, 1))
	ParticleGravity(0)
	ParticleDrag(drag)
	ParticleRotation(spin)
	ParticleRadius(math.min(startSize, most), math.min(endSize, most), "easeout")
	ParticleAlpha(alpha, 0, "easein", fadeIn, fadeOut)
	ParticleColor(startColor[1], startColor[2], startColor[3], endColor[1], endColor[2], endColor[3])
	ParticleEmissive(startGlow, endGlow)
	SpawnParticle(pos, velocity, life)
end

-- All smoke ends up the same color, wherever it came from. Some of it's a bit lighter.
function smokeColor()
	local color = HSVToRGB(TOOL.smokeColor.value)
	local reflect = VALUES.SMOKE_REFLECT * (0.5 + math.random())
	local gray = VALUES.SOOT_GRAY * (0.5 + math.random())
	return {color[1] * reflect + gray, color[2] * reflect + gray, color[3] * reflect + gray}
end

-- Up close there are more flames, because they have to be small. Smoke doesn't, so there would be 
-- too much of it if every flame left as much behind.
function smokeForFlame(puff)
	local size = puff.endSize / (math.max(puff.depth or 100, 2) * VALUES.LARGEST_FLAME)
	return 1 / (1 + size * size)
end

-- Fire that burned out leaves smoke behind, in the same place and moving the same way. So the 
-- black smoke is in between the flames, and closes over them when there are fewer new ones.
function burnOut(puff)
	local size = puff.endSize / VALUES.SPRITE_FIRE_SIZE / puff.scale
	makePuff(PUFF_SMOKE, puff.group, puff.scale, puff.drawn, {puff.x, puff.y, puff.z}, {puff.vx, puff.vy, puff.vz}, 
		VALUES.BURNED_LIFE * (0.6 + 0.8 * math.random()), size * 0.8, size * 1.4, 
		VALUES.SOOT_DENSITY, 0.15, 0.4, puff.endColor, nil, puff.endGlow * 0.12, 0, VALUES.SOOT_DRAG)
end

-- Moves the smooth puffs
function movePuffs()
	local sin, cos, min, max, exp, sqrt, abs, floor = math.sin, math.cos, math.min, math.max, math.exp, math.sqrt, math.abs, math.floor
	local step = 1 / VALUES.TICKS_PER_SECOND
	local perSecond = VALUES.TICKS_PER_SECOND
	puffTime = puffTime + step
	local flows = {}
	for i=1, #fireballs do
		local fireball = fireballs[i]
		local other = flows[fireball.group]
		if other == nil or #fireball.sparks > #other.sparks then flows[fireball.group] = fireball end
	end

	local before = puffs
	puffs = {}
	local burned = {}
	local room = smokeShare()
	for i=1, #before do
		local puff = before[i]
		puff.age = puff.age + step
		if puff.age < puff.life then
			puffs[#puffs + 1] = puff
			-- In a steady stream it just keeps going the same way. Only work out again what the gas 
			-- does when that's needed: the less it changed the last time, the longer that can wait.
			puff.wait = puff.wait - 1
			if puff.wait <= 0 then
				local ticks = puff.steady -- since the last time
				local vx, vy, vz = puff.vx, puff.vy, puff.vz
				local fireball = flows[puff.group]
				local smoky = puff.kind == PUFF_SMOKE
				-- What goes through the air on its own mixes with it. That slows it down and makes it round 
				-- again, and the speed it loses turns in to turbulence.
				local lost = puff.drawn * (1 - exp(-sqrt(vx * vx + vy * vy + vz * vz) * step * ticks / VALUES.MIX_LENGTH))
				local drawn = puff.drawn - lost
				puff.drawn = drawn
				puff.rough = min(puff.rough + lost, 1)
				vx, vy, vz = vx * (1 - lost), vy * (1 - lost), vz * (1 - lost)
				if fireball ~= nil and fireball.ringRadius ~= nil and fireball.blast == nil then
					-- The gas takes it along. Smoke has cooled down, so it rises less and falls behind.
					local center = fireball.center
					local dx, dy, dz = puff.x - center[1], puff.y - center[2], puff.z - center[3]
					local reach = fireball.ringRadius * 2.5
					local grip = VALUES.SPRITE_GRIP * (1 - drawn) * exp(-(dx * dx + dy * dy + dz * dz) / (reach * reach))
					grip = 1 - (1 - grip) ^ ticks
					local rise = perSecond * (smoky and VALUES.SMOKE_RISE or 1)
					local flowX, flowY, flowZ = gasFlow(fireball, {puff.x, puff.y, puff.z})
					vx = vx + (fireball.velX * rise + flowX - vx) * grip
					vy = vy + (fireball.velY * rise + flowY - vy) * grip
					vz = vz + (fireball.velZ * rise + flowZ - vz) * grip
					puff.flowX, puff.flowY, puff.flowZ = flowX, flowY, flowZ
					-- how far inside of the cloud it is, and how much light it gets from the fire
					local distance = max(sqrt(dx * dx + dy * dy + dz * dz), 0.01)
					local ring = fireball.ringRadius
					puff.outside = puff.outside + (min(distance / (ring * 1.4), 1) - puff.outside) * (1 - 0.9 ^ ticks)
					puff.lit = fireball.heat * exp(-distance * distance / (ring * ring * 3))
				else
					local slower = 1 - min(puff.drag * step * ticks, 1)
					vx, vy, vz = vx * slower, vy * slower, vz * slower
					puff.lit = puff.lit * 0.97 ^ ticks
				end
				vx, vy, vz = rebound(puff.group, puff.x, puff.y, puff.z, vx, vy, vz, 1, ticks)
				puff.vx, puff.vy, puff.vz = vx, vy, vz
				-- Turbulence: swirls that never squeeze the gas together (an ABC flow), large ones with 
				-- smaller ones in them. Puffs that are close together swirl together, so it folds in to 
				-- wisps instead of falling apart.
				local a, b, c = puff.x * 0.9 + puffTime, puff.y * 0.9, puff.z * 0.9 - puffTime
				local d, e, f = puff.x * 2.3, puff.y * 2.3 - puffTime * 2, puff.z * 2.3
				local swirl = VALUES.SWIRL * min(puff.age * 2, 1)
				local goX = vx + (sin(c) + cos(b) + 0.5 * (sin(f) + cos(e))) * swirl
				local goY = vy + (sin(a) + cos(c) + 0.5 * (sin(d) + cos(f))) * swirl
				local goZ = vz + (sin(b) + cos(a) + 0.5 * (sin(e) + cos(d))) * swirl
				-- Gas can't go through a surface, so it goes along it. Looking for them takes long, so 
				-- each puff only does that now and then, a bit ahead.
				puff.look = puff.look - ticks
				if puff.look <= 0 then
					puff.look = VALUES.SPRITE_LOOK_INTERVAL
					local speed = max(sqrt(goX * goX + goY * goY + goZ * goZ), 0.01)
					local hit, _, normal = QueryRaycast({puff.x, puff.y, puff.z}, {goX / speed, goY / speed, goZ / speed}, speed * step * VALUES.SPRITE_LOOK_INTERVAL + 0.2)
					puff.normal = hit and normal or nil
				end
				local normal = puff.normal
				if normal ~= nil then
					local inward = min(goX * normal[1] + goY * normal[2] + goZ * normal[3], 0)
					goX, goY, goZ = goX - normal[1] * inward, goY - normal[2] * inward, goZ - normal[3] * inward
				end
				local change = abs(goX - puff.goX) + abs(goY - puff.goY) + abs(goZ - puff.goZ)
				puff.goX, puff.goY, puff.goZ = goX, goY, goZ
				puff.steady = change < VALUES.STEADY_FLOW and min(ticks + 1, VALUES.STEADY_TICKS) or max(floor(ticks / 2), 1)
				puff.wait = puff.steady
				puff.changed = true
			end
			puff.x, puff.y, puff.z = puff.x + puff.goX * step, puff.y + puff.goY * step, puff.z + puff.goZ * step
		elseif puff.kind == PUFF_FIRE and math.random() < VALUES.BURNED_SMOKE * room * smokeForFlame(puff) then
			burned[#burned + 1] = puff
		end
	end
	for i=1, #burned do burnOut(burned[i]) end
end

-- How bright it is around a puff, that's added to it for the next time. It's in between the 
-- cells around it, or there would be edges.
function lookAround(puff, reach, bright, cover)
	local floor = math.floor
	local x, y, z = puff.x / reach, puff.y / reach, puff.z / reach
	local key = cellKey(x, y, z, 1)
	newLight[key] = (newLight[key] or 0) + bright * cover
	newCover[key] = (newCover[key] or 0) + cover
	x, y, z = x - 0.5, y - 0.5, z - 0.5
	local partX, partY, partZ = x - floor(x), y - floor(y), z - floor(z)
	local light, covered = 0, 0
	for i=0, 1 do
		local shareX = i == 0 and 1 - partX or partX
		for j=0, 1 do
			local shareY = shareX * (j == 0 and 1 - partY or partY)
			for k=0, 1 do
				key = cellKey(x + i, y + j, z + k, 1)
				local there = glowCover[key]
				if there ~= nil then
					local share = shareY * (k == 0 and 1 - partZ or partZ)
					light, covered = light + glowLight[key] * share, covered + there * share
				end
			end
		end
	end
	if covered <= 0 then return bright, bright * cover end
	return light / covered, light
end

-- The color of a flame that burns brighter or dimmer. A dim one is cooler, so it's redder.
function dimColorOf(red, green, blue, bright, cool)
	if bright < 1 then
		local hot = bright ^ VALUES.AROUND_REDDER
		local most = math.max(red, green, blue) / math.max(cool[1], cool[2], cool[3], 0.01)
		red, green, blue = cool[1] * most * (1 - hot) + red * hot, cool[2] * most * (1 - hot) + green * hot, cool[3] * most * (1 - hot) + blue * hot
	end
	return red * bright, green * bright, blue * bright
end

-- Draws dimmer and smaller flames around a large one, behind it. Everything that's different about 
-- them is chosen once, so they stay together like one flame.
function drawAround(puff, alpha, pos, wide, high, red, green, blue, cool, right, up, back)
	local seed, count = puff.seed, VALUES.AROUND
	local turnX, turnY = math.cos(puff.turn), math.sin(puff.turn)
	alpha = alpha * VALUES.AROUND_SOLID
	if alpha < 0.01 then return end
	for i=1, count do
		local one, two, three = math.sin(seed * 1.7 + i * 2.1), math.sin(seed * 2.9 + i * 4.3), math.sin(seed * 4.1 + i * 1.3)
		local angle = seed + (i + one * 0.3) * 2 * math.pi / count
		local out = VALUES.AROUND_FROM * (1 + 0.3 * two)
		-- in a streak they're further apart along it
		local along, across = math.cos(angle) * out * wide, math.sin(angle) * out * high
		local toRight, toUp = turnX * along - turnY * across, turnY * along + turnX * across
		local turn = puff.turn + VALUES.AROUND_TILT * three
		if i % 2 == 0 then turn = turn + math.pi end
		local x, y = math.cos(turn), math.sin(turn)
		local larger = VALUES.AROUND_SIZE * (1 + 0.25 * three)
		-- never the same picture as the one in the middle, or the one next to it
		local picture = (puff.picture - 1 + (i - 1) * 3 % (VALUES.SPRITES - 1) + 1) % VALUES.SPRITES + 1
		local sprite, solid = puffSprites[PUFF_FIRE][picture], alpha
		if VALUES.AROUND_BILLOWS > 0 and i % 2 == 1 then
			sprite, solid = puffSprites[PUFF_SMOKE][picture], alpha * VALUES.AROUND_BILLOWS
		end
		local r, g, b = dimColorOf(red, green, blue, math.exp(-VALUES.AROUND_DIM * (1 + 0.4 * two)), cool)
		aroundDrawn = aroundDrawn + 1
		DrawSprite(sprite, 
			Transform(Vec(pos[1] + right[1] * toRight + up[1] * toUp, pos[2] + right[2] * toRight + up[2] * toUp, pos[3] + right[3] * toRight + up[3] * toUp), 
			QuatAlignXZ(Vec(right[1] * x + up[1] * y, right[2] * x + up[2] * y, right[3] * x + up[3] * y), back)), 
			wide * larger, high * larger, r, g, b, solid, true, false, false)
	end
end

-- Draws the smooth puffs. Steps is how many times they moved since the last time.
function drawPuffs(steps)
	if #puffs == 0 then return end
	local max, min, floor, sqrt, sin, cos, atan2, pi = math.max, math.min, math.floor, math.sqrt, math.sin, math.cos, math.atan2, math.pi
	local camera = GetCameraTransform()
	local eyeX, eyeY, eyeZ = camera.pos[1], camera.pos[2], camera.pos[3]
	local right = TransformToParentVec(camera, Vec(1, 0, 0))
	local up = TransformToParentVec(camera, Vec(0, 1, 0))
	local back = TransformToParentVec(camera, Vec(0, 0, 1))
	local step = 1 / VALUES.TICKS_PER_SECOND

	local nearest, furthest = math.huge, 0
	for i=1, #puffs do
		local puff = puffs[i]
		local depth = -((puff.x - eyeX) * back[1] + (puff.y - eyeY) * back[2] + (puff.z - eyeZ) * back[3])
		puff.depth = depth
		if depth > 0 then
			nearest, furthest = min(nearest, depth), max(furthest, depth)
		end
	end

	-- They have to be drawn from back to front. Sorting them in to layers is a lot faster than 
	-- sorting them all.
	local layers = {}
	local count = VALUES.SPRITE_LAYERS
	local scale = (count - 1) / max(furthest - nearest, 0.01)
	for i=1, #puffs do
		local puff = puffs[i]
		if puff.depth > 0 then
			local index = floor((furthest - puff.depth) * scale) + 1
			local layer = layers[index]
			if layer == nil then
				layer = {}
				layers[index] = layer
			end
			layer[#layer + 1] = puff
		end
	end

	-- the time that's left for the next step, or the speed would jump up and down
	local lead = stepsAhead * step
	local ambient, brightness = VALUES.SPRITE_AMBIENT, VALUES.SPRITE_GLOW
	local aging, deep = VALUES.SMOKE_AGING, VALUES.SMOKE_DEPTH
	local firelight = VALUES.SMOKE_FIRELIGHT
	local fireColors = makeFireColors()
	local glowing, cool = fireColors[10], fireColors[7]
	local lone, dimColor, standOut = VALUES.LONE_COOLING, VALUES.DIM_COLOR, VALUES.LONE_BRIGHTER
	local reach = VALUES.LONE_REACH
	local largeFrom, largeAll = VALUES.LARGE_FROM, VALUES.LARGE_ALL
	-- what it would have been without less room for it, decides how much room there is the next time
	aroundRoom = min(max(aroundRoom * (0.8 + 0.2 * min(VALUES.MAX_AROUND / max(aroundDrawn, 1), 1.5)), 0.05), 1)
	aroundDrawn = 0
	glowTurn = (glowTurn + 1) % 3
	if glowTurn == 0 then
		glowLight, glowCover = newLight, newCover
		newLight, newCover = {}, {}
	end
	for l=1, count do
		local layer = layers[l]
		if layer ~= nil then
			for i=1, #layer do
				local puff = layer[i]
				local part = puff.age / puff.life
				local slow = 1 - (1 - part) * (1 - part)
				local size = puff.startSize + (puff.endSize - puff.startSize) * slow
				-- never too large on the screen, or it would look like a few big blobs up close
				local largest = puff.depth * (puff.kind == PUFF_SMOKE and VALUES.LARGEST_SMOKE or VALUES.LARGEST_FLAME)
				size = size / (1 + (size / largest) ^ 2) ^ 0.5
				local fade = 1
				if part < puff.fadeIn then fade = part / puff.fadeIn end
				if part > puff.fadeOut then fade = fade * (1 - part) / (1 - puff.fadeOut) end
				local alpha = puff.alpha * (1 - part * part) * fade
				-- one that's right in front of the eyes would hide everything
				alpha = alpha * min(puff.depth / (size * 2), 1)

				-- Turn along with the flow, and stretch in that direction. That makes streaks of it.
				-- A streak can't turn around like a stick would. When the gas goes another way it falls 
				-- apart, and new ones form in that direction. So it has to be round before it can turn.
				if puff.changed then
					puff.changed = false
					local round = max(1 - puff.stretch, 0)
					-- the more it's drawn out, the more it goes its own way
					local drawn = puff.drawn
					local flowX = puff.flowX + (puff.vx - puff.flowX) * drawn
					local flowY = puff.flowY + (puff.vy - puff.flowY) * drawn
					local flowZ = puff.flowZ + (puff.vz - puff.flowZ) * drawn
					local across = flowX * right[1] + flowY * right[2] + flowZ * right[3]
					local above = flowX * up[1] + flowY * up[2] + flowZ * up[3]
					local speed = sqrt(across * across + above * above)
					local pull = min(speed / VALUES.STRETCH_SPEED, 1) * (1 - puff.rough)
					-- it looks the same the other way around, so never more than a quarter turn
					local off = (atan2(above, across) - puff.turn + pi / 2) % pi - pi / 2
					if puff.new then
						puff.turn = puff.turn + off * drawn
						off = off * (1 - drawn)
						puff.new = false
					end
					-- a bit of it every tick, until the next time
					local ticks = puff.steady
					puff.turning = puff.spin * step * round + off * (1 - (1 - 0.2 * pull * round * round) ^ ticks) / ticks
					puff.stretching = (pull * max(cos(off * 2), 0) - puff.stretch) * (1 - 0.9 ^ ticks) / ticks
				end
				puff.turn, puff.stretch = puff.turn + puff.turning * steps, puff.stretch + puff.stretching * steps
				local drawn = puff.drawn
				local stretch = 1 + VALUES.STRETCH * max(1 - puff.rough - VALUES.STRETCH_ROUND * drawn, VALUES.STRETCH_LEAST) * puff.stretch
				local x, y = cos(puff.turn), sin(puff.turn)
				local from, to = puff.startColor, puff.endColor
				-- smoke stops glowing much sooner than fire does
				local cooled = puff.kind == PUFF_SMOKE and 1 - (1 - part) ^ 6 or part
				local lit, ambient = 0, ambient
				if puff.kind == PUFF_SMOKE then
					lit = puff.lit * firelight
					-- the light that gets to it. Old smoke, on the outside, is the lightest. So the folds in 
					-- it can be seen, and which way they move.
					ambient = ambient * (1 + aging * part) * (1 - deep * (1 - puff.outside))
				end
				-- only what glows has the color of fire, the light on it shows the color of soot
				local light = (puff.startGlow + (puff.endGlow - puff.startGlow) * cooled) * brightness
				-- Fire is so bright that it's easily seen when it's hardly there yet. So it lights up and 
				-- dies down too, or it would pop up.
				local fire = puff.kind == PUFF_FIRE
				if fire then light = light * fade end
				if puff.glowTurn == glowTurn then
					local cover = alpha * size * size
					local bright = fire and light or 0
					local around, all = lookAround(puff, reach, bright, cover)
					if fire then
						puff.share = puff.share + (min(around / max(bright, 0.01), 1) - puff.share) * (puff.looked and 0.4 or 1)
						-- how much of the light there is its own
						local alone = min(bright * cover * VALUES.AROUND_COMPANY / max(all, 0.0001), 1)
						puff.alone = puff.alone + (alone - puff.alone) * (puff.looked and 0.3 or 1)
						-- and how much of the fire and smoke
						puff.looked = true
					end
				end
				local fromRed, fromGreen, fromBlue = from[1], from[2], from[3]
				local toRed, toGreen, toBlue = to[1], to[2], to[3]
				if fire then
					-- A flame is only as hot as what's around it lets it be. And one that isn't as bright 
					-- isn't as hot, so it's redder. Or a few pale ones would stand out from the smoke.
					local hot = min(puff.share * standOut, 1) ^ lone
					light = light * hot
					hot = (hot * fade) ^ dimColor
					fromRed, fromGreen, fromBlue = cool[1] + (fromRed - cool[1]) * hot, cool[2] + (fromGreen - cool[2]) * hot, cool[3] + (fromBlue - cool[3]) * hot
					toRed, toGreen, toBlue = cool[1] + (toRed - cool[1]) * hot, cool[2] + (toGreen - cool[2]) * hot, cool[3] + (toBlue - cool[3]) * hot
				end
				local red = (fromRed + (toRed - fromRed) * cooled) * light + to[1] * ambient + glowing[1] * lit
				local green = (fromGreen + (toGreen - fromGreen) * cooled) * light + to[2] * ambient + glowing[2] * lit
				local blue = (fromBlue + (toBlue - fromBlue) * cooled) * light + to[3] * ambient + glowing[3] * lit
				local pos = Vec(puff.x + puff.goX * lead, puff.y + puff.goY * lead, puff.z + puff.goZ * lead)
				local wide, high = size * 2 * stretch, size * 2 / sqrt(stretch)
				local around = 0 -- how much there is around it
				if fire then
					around = min(max((size / puff.depth - largeFrom) / (largeAll - largeFrom), 0), 1)
					around = min(max((around * puff.alone - 1 + aroundRoom * 0.8) * 2, 0), 1)
				end
				if around > 0 and VALUES.AROUND > 0 then drawAround(puff, alpha * around, pos, wide, high, red, green, blue, cool, right, up, back) end
				if alpha > 0.01 then
					DrawSprite(puff.sprite, 
						Transform(pos, QuatAlignXZ(Vec(right[1] * x + up[1] * y, right[2] * x + up[2] * y, right[3] * x + up[3] * y), back)), 
						wide, high, red, green, blue, alpha, true, false, false)
				end
			end
		end
	end
end
