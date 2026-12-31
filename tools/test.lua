-- Checks the mod without the game. From the folder of the mod: lua5.1 tools/test.lua [name of one test]
-- It takes a few minutes, because it works out real explosions. It ends with an error when something is wrong.
dofile("tools/game.lua")

local tests, failed = {}, 0

local function check(ok, text, value)
	print(string.format("  %s  %s%s", ok and "ok   " or "WRONG", text, value ~= nil and " ("..tostring(value)..")" or ""))
	if not ok then failed = failed + 1 end
end
local function round(value) return math.floor(value * 10 + 0.5) / 10 end
local function onScreen(text) return table.concat(screen, "|"):find(text, 1, true) ~= nil end
-- fewer bits, for when it's not about the fire
local function quick() AIR.BITS, AIR.MOST_BITS = 1000, 1500 end
-- until there's nothing left of it, returns the seconds
local function runOut(most)
	local start = clock
	repeat frame() until clock - start > 0.2 and #airs == 0 and #toDetonate == 0 or clock - start > (most or 40)
	return clock - start
end

tests[#tests + 1] = {"menu", function()
	newGame("ground")
	frame()
	check(onScreen("[O]") and onScreen("Menu"), "the keys are on the screen")
	press.o = true frame()
	check(editingOptions and onScreen("Humidity"), "the menu opens")
	click = "Gasoline" frame()
	check(activePreset.name == "Gasoline", "a preset can be chosen")
	TOOL.soot.value = 1.9
	savePresetEdits()
	click = "Save as new preset" frame()
	press.a = true frame()
	press["return"] = true frame()
	check(activePreset.name == "A" and TOOL.soot.value == 1.9, "it can be saved under another name", activePreset.name)
	click = "Done" frame()
	check(not editingOptions, "the menu closes")
	setGravityMode(GRAVITY_ZERO)
	humidity.value, scatterCount.value = 30, 25
	saveSliders()
	newGame("ground", true)
	check(activePreset.name == "A" and gravityMode == GRAVITY_ZERO and humidity.value == 30 and scatterCount.value == 25, "everything is still there the next time")
end}

tests[#tests + 1] = {"bombs", function()
	newGame("ground") quick()
	loadPresetById("smallcharge")
	plantBombs({{0, 0.1, 0}, {4, 0.1, 0}, {0, 0.1, 5}})
	press.x = true frame()
	runOut()
	check(COUNT.explosions == 3, "all of them go off", COUNT.explosions)
	bombSpacing.value = 2
	plantBombs({{0, 0.1, 0}, {4, 0.1, 0}, {2, 0.1, 4}})
	detonateAll()
	local start = clock
	repeat frame() until #toDetonate == 0
	check(math.abs(clock - start - 4) < 0.2, "2 seconds apart takes 4 seconds for three", round(clock - start))
	bombSpacing.value = 0
	runOut()
	plantBombs({{0, 0.1, 0}, {40, 0.1, 0}})
	detonateAll() frame(15)
	press.v = true frame()
	check(#airs == 0 and #waves == 0, "V clears everything")
	plantBombs({{0, -10, 0}})
	detonateAll()
	check(runOut(10) < 10, "one that's deep in the ground doesn't get stuck")
	check(next(airNormal) == nil, "the values of a bomb don't stay behind")
end}

tests[#tests + 1] = {"scatter", function()
	newGame("yard")
	scatterCount.value = 50
	press.n = true frame()
	check(#bombs + toScatter == 50 and toScatter > 0, "they come a few at a time")
	frame(300)
	check(#bombs == 50, "all of them find a place", #bombs)
	local inside, high, wrong = 0, 0, 0
	for i = 1, #bombs do
		local pos, away = get_shape_center(bombs[i].shape), bombs[i].dir
		if math.abs(pos[1]) < 4.01 and math.abs(pos[3]) < 4.01 and pos[2] < 3.01 then inside = inside + 1 end
		if pos[2] > 0.5 then high = high + 1 end
		-- in the open, with something right behind it that isn't glass
		local hit, dist, _, shape = QueryRaycast(VecAdd(pos, VecScale(away, 0.05)), VecScale(away, -1), 0.1)
		if not hit or dist == 0 or shape.material == "glass" or pos[2] < -0.01 then wrong = wrong + 1 end
	end
	check(wrong == 0, "they stick to the outside of something", wrong.." wrong")
	check(inside > 5 and inside < 50, "indoors and outdoors", inside.." indoors")
	check(high > 5, "on walls and the ceiling too", high)
	press.n = true frame()
	press.v = true frame(2)
	check(#bombs == 0 and toScatter == 0, "V stops it")
	newGame("space")
	press.n = true frame(200)
	check(#bombs == 0 and toScatter == 0, "it gives up when there's no place")
end}

tests[#tests + 1] = {"rockets", function()
	-- where it goes off, and how long that takes
	local function fire(meters, from, dir, world)
		newGame(world or "brick") quick()
		loadPresetById("smallcharge")
		fuse.value = meters
		local place, before, start = nil, detonate, clock
		detonate = function(bomb) place = VecCopy(bomb.pos) return before(bomb) end
		fireRocket(from, dir)
		repeat frame() until place or #rockets == 0
		detonate = before
		return place, clock - start
	end
	local out, wall = Vec(20, 1.7, -2.5), 4.4
	local west = Vec(-1, 0, 0)
	local pos, time = fire(0, out, west)
	check(pos and math.abs(pos[1] - wall) < 0.05, "0 is on impact", pos and round(pos[1]))
	check(math.abs(time - (20 - wall) / ROCKET.SPEED) < 0.05, "as fast as it should", round(time * 1000).." ms")
	check(#airs == 1 and COUNT.particles > 5, "it explodes, and leaves smoke behind")
	check(math.abs(fire(-3, out, west)[1] - wall - 3) < 0.05, "3 meters before the target")
	check(math.abs(fire(-3, Vec(6, 1.7, -2.5), west)[1] - 6) < 0.05, "right away when that's closer than the fuse")
	pos = fire(3, out, west)
	check(math.abs(pos[1] - wall + 3) < 0.05, "3 meters behind it", round(pos[1]))
	check(not QueryRaycast(out, west, 20 - pos[1]), "with a hole all the way there")
	check(airs[1] and #airs[1].bits > 100, "and it explodes in the room")
	pos = fire(9.5, out, west)
	check(math.abs(pos[1] - wall + 9.5) < 0.05, "through two walls", round(pos[1]))
	pos = fire(5, Vec(0, 1, 30), Vec(0, 0, -1), "hall")
	check(math.abs(pos[3] - 4) < 0.05 and #rockets == 0, "a meter before what it can't drill in to", round(pos[3]))
	check(airs[1] and #airs[1].bits > 100, "and it explodes there")
	local drill = MakeHole
	MakeHole = function(...) if #rockets > 0 then return 0 end return drill(...) end
	pos = fire(3, out, west)
	MakeHole = drill
	check(math.abs(pos[1] - wall - 1) < 0.05 and airs[1] and #airs[1].bits > 100, "the same when the drill cuts nothing", round(pos[1]))
	-- a thin floor that can't break, with grass on it and nothing below
	WORLDS.lawn = function() addBox("rock", -60, -0.3, -60, 60, 0, 60) addBox("dirt", -60, 0, -60, 60, 0.15, 60) end
	local below = 0
	for n = 1, 12 do
		local drills = n % 3 * 2
		pos = fire(drills, Vec(0, 6, 0), VecNormalize(Vec(n % 4 / 3, -1, n % 5 / 5)), "lawn")
		frame(10)
		if pos == nil or pos[2] < 0 or airs[1] == nil then below = below + 1 end
		for _, bit in ipairs(airs[1] and airs[1].bits or {}) do if bit.y < -0.3 then below = below + 1 end end
	end
	check(below == 0, "not under an unbreakable floor", below)
	-- walls that can't break, too close together for the cells of the air
	local duds = 0
	for n, wide in ipairs({0.3, 0.5, 0.8, 0.3, 0.5, 0.8}) do
		newGame("ground") quick()
		addBox("rock", -6, 0, -6, -wide / 2, 4, 6) addBox("rock", wide / 2, 0, -6, 6, 4, 6)
		if n > 3 then TOOL.fuel.value = 5000 end
		toDetonate[1] = {pos = Vec(0, 1.5, n / 2), now = true}
		frame(12)
		if airs[1] == nil or #airs[1].bits == 0 then duds = duds + 1 end
	end
	check(duds == 0, "no duds where it's narrow", duds)
	pos = fire(1.2, Vec(20, 8, 20), Vec(0, -1, 0))
	frame(8)
	check(math.abs(pos[2] + 1.2) < 0.05 and airs[1] and #airs[1].bits > 100, "in the ground", round(pos[2]))
	check(fire(0, Vec(0, 5, 0), Vec(0, 1, 0)) == nil and #airs == 0, "in to the sky it's just gone")
	newGame("ground") quick()
	setPlantMode(PLANT_ROCKET)
	press.lmb = true frame()
	check(#rockets == 1 and onScreen("goes off on impact"), "LMB fires one")
	fuse.value = 3 frame()
	check(onScreen("3 m into the target"), "the screen says how far")
	press.v = true frame()
	check(#rockets == 0 and bombShapes[1].gone, "V clears it")
end}

tests[#tests + 1] = {"fire", function()
	newGame("ground")
	loadPresetById("default")
	plantBombs({{0, 0.1, 0}})
	detonateAll()
	local burning, highest, x, count = 0, 0, 0, 0
	repeat
		frame()
		if airs[1] and airs[1].burning > 0 then burning = clock end
		for _, bit in ipairs(airs[1] and airs[1].bits or {}) do highest = math.max(highest, bit.y) end
		if clock > 1 and count == 0 and airs[1] then
			for _, bit in ipairs(airs[1].bits) do x, count = x + bit.x, count + 1 end
		end
	until #airs == 0 and clock > 1 or clock > 30
	check(burning > 1 and burning < 6, "the fire goes out by itself", round(burning).." s")
	check(highest > 12 and highest < 60, "it rises", round(highest).." m")
	check(math.abs(x / count) < 5, "it doesn't blow to one side", round(x / count).." m")
	check(clock < 15, "the smoke goes away", round(clock).." s")
	newGame("bunker")
	loadPresetById("default")
	plantBombs({{0, 0.5, 0}})
	detonateAll()
	burning = 0
	repeat frame() if airs[1] and airs[1].burning > 0 then burning = clock end until #airs == 0 and clock > 1 or clock > 30
	check(burning < 7, "trapped fire goes out too", round(burning).." s")
end}

tests[#tests + 1] = {"condensation", function()
	local function fog(percent)
		newGame("ground") quick()
		loadPresetById("default")
		humidity.value = percent
		local count = 0
		onSprite = function(path) if path:find("fog") then count = count + 1 end end
		plantBombs({{0, 0.1, 0}})
		detonateAll() frame(40)
		return count
	end
	local none, normal, most = fog(0), fog(35), fog(75)
	check(none == 0, "none when it's dry")
	check(normal > 0 and most > normal, "more when it's humid", normal..", "..most)
end}

tests[#tests + 1] = {"shock wave", function()
	local function shove(options)
		newGame("houses") quick()
		loadPresetById("default")
		setOptions(options)
		for x = 3, 6 do addObject(x, 0.4, 2, 0.8, 80) end
		plantBombs({{0, 0.1, 0}})
		detonateAll() frame(20)
		local fastest = 0
		for i = 1, #objects do fastest = math.max(fastest, objects[i].fastest) end
		return fastest
	end
	check(shove({}) > 1, "things get shoved")
	check(COUNT.tank == 1, "a fuel tank gets one dent", COUNT.tank)
	shove({"force=0"})
	check(COUNT.tank == 0, "not without force")
	check(shove({"wind=0"}) == 0, "nothing moves without wind")
	-- a lot of things, all of them get their part of it. Only the wave, without the air
	newGame("ground") quick()
	loadPresetById("default")
	for i = 1, 400 do
		local far = 4 + 14 * i / 400
		addObject(far * math.cos(i * 2.4), 0.35, far * math.sin(i * 2.4), 0.7, 40)
	end
	startWave(Vec(0, 0.1, 0), 1000, 1, 1, 1)
	local before = ApplyBodyImpulse
	local got, near, far = {}, 0, 0
	ApplyBodyImpulse = function(i, pos, impulse) got[i] = VecLength(impulse) / 40 before(i, pos, impulse) end
	frame(20)
	ApplyBodyImpulse = before
	local count = 0
	for i = 1, 400 do
		if got[i] then count = count + 1 end
		if i <= 50 then near = near + (got[i] or 0) / 50 elseif i > 350 then far = far + (got[i] or 0) / 50 end
	end
	check(count == 400, "the wave shoves everything that it gets to", count)
	check(near > 2 * far and far > 0.5, "less when it's further away", round(near)..", "..round(far).." m/s")
	shove({"damage=0"})
	check(COUNT.explosions == 0 and COUNT.tank == 0, "nothing breaks without damage")
end}

-- Light things may not turn around in the air, and what lies still far away may not jump when the explosion is almost over
tests[#tests + 1] = {"debris", function()
	local kinds = {{0.3, 0.7}, {0.5, 3}, {0.6, 10}, {0.5, 40}}
	local function count(world, place)
		newGame(world)
		loadPresetById("default")
		TOOL.fuel.value = 5000
		for i = 1, 120 do
			local kind = kinds[i % #kinds + 1]
			local x, z = place(i)
			addObject(x, kind[1] / 2, z, kind[1], kind[2])
		end
		plantBombs({{0, 0.5, 0}})
		detonateAll()
		local turns, jumps, moved = 0, 0, 0
		for _ = 1, 240 do
			local before = {}
			for i = 1, #objects do before[i] = objects[i].velocity end
			frame()
			for i = 1, #objects do
				local a, b, object = before[i], objects[i].velocity, objects[i]
				local was, is = VecLength(a), VecLength(b)
				-- bouncing off something is fine, and so is what the blast itself does
				if clock > 0.4 and object.pos[2] > object.size / 2 + 0.3 and was > 6 and is > 6 and VecDot(a, b) < 0.5 * was * is and not QueryClosestPoint(object.pos, object.size / 2 + was / 30 + 0.2) then turns = turns + 1 end
				if clock > 1.5 and was < 1 and VecLength(VecSub(a, b)) > 2.5 then jumps = jumps + 1 end
			end
		end
		for i = 1, #objects do moved = moved + VecLength(VecSub(objects[i].pos, objects[i].start)) / #objects end
		return turns, jumps, moved
	end
	local turns, jumps, moved = count("ground", function(i)
		local angle, far = i * 2.4, 3 + 22 * i / 120
		return far * math.cos(angle), far * math.sin(angle)
	end)
	check(turns <= 8, "sharp turns in the air, outside", turns)
	check(jumps <= 3, "late jumps, outside", jumps)
	check(moved > 2, "it still gets thrown", round(moved).." m")
	turns, jumps = count("hall", function(i)
		-- along the corridor and around the corner
		local along, across = i / 120 * 54, math.sin(i * 7) * 1.4
		if along < 28 then return along + 2, across end
		return 30 + across, along - 26
	end)
	check(turns <= 8, "sharp turns in the air, in a corridor", turns)
	check(jumps <= 3, "late jumps, in a corridor", jumps)
end}

-- With a lot of debris, one thing may not jump while the ones next to it stay where they are. And small things have to rain down.
tests[#tests + 1] = {"crowd", function()
	newGame("hall")
	loadPresetById("default")
	TOOL.fuel.value = 3000
	local kinds = {{0.3, 1.5}, {0.4, 4}, {0.5, 10}, {0.8, 60}}
	for i = 1, 600 do
		local kind, along, across = kinds[i % #kinds + 1], i / 600 * 54, (i * 7 % 31) / 31 * 2.6 - 1.3
		if along < 28 then addObject(along + 1, kind[1] / 2, across, kind[1], kind[2]) else addObject(30 + across, kind[1] / 2, along - 26, kind[1], kind[2]) end
	end
	plantBombs({{0, 0.4, 0}})
	detonateAll()
	local alone = 0
	for _ = 1, 150 do
		local before = {}
		for i = 1, #objects do before[i] = objects[i].velocity end
		frame()
		for i = 1, #objects do
			if VecLength(before[i]) < 1 and VecLength(VecSub(objects[i].velocity, before[i])) > 3 then
				local near, still = 0, 0
				for j = 1, #objects do
					local way = VecSub(objects[j].pos, objects[i].pos)
					if j ~= i and VecLength(way) < 2.5 then
						near = near + 1
						if VecLength(objects[j].velocity) < 1 then still = still + 1 end
					end
				end
				if near >= 3 and still > 0.7 * near then alone = alone + 1 end
			end
		end
	end
	check(alone <= 10, "things that jump alone", alone)

	newGame("ground")
	loadPresetById("default")
	for i = 1, 100 do
		local far = 1.5 + 8 * i / 100
		addObject(far * math.cos(i * 2.4), 0.15, far * math.sin(i * 2.4), 0.3, 1.5)
	end
	plantBombs({{0, 0.1, 0}})
	detonateAll()
	local flying = 0
	for _ = 1, 150 do
		frame()
		for i = 1, #objects do if objects[i].pos[2] > 2 then flying = flying + 1 / 30 / #objects end end
	end
	check(flying > 0.7, "small things fly", round(flying).." s each")

	newGame("hall") quick()
	loadPresetById("default")
	local door = addDoor(14, 0, -2, 14.4, 3, 2, 100)
	plantBombs({{0, 0.4, 0}})
	detonateAll() frame(30)
	check(door.velocity[1] > 5, "a closed door gets pushed open", round(door.velocity[1]).." m/s")
end}

local started = os.clock()
for i = 1, #tests do
	if arg[1] == nil or arg[1] == tests[i][1] then
		print(tests[i][1])
		local ok, message = pcall(tests[i][2])
		if not ok then check(false, message) end
	end
end
print(string.format("%s in %.0f s", failed == 0 and "All fine" or failed.." WRONG", os.clock() - started))
os.exit(failed == 0 and 0 or 1)
