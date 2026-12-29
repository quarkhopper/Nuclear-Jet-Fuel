-- Shows if a change that should only make it faster changed anything else:
--     lua5.1 tools/same.lua ../old-copy
-- The same bombs with the same random numbers in both, and all of the air and all bits of fuel have to be the same to the last
-- digit. The stand-in finds holes a bit differently for longer rays, so there's no damage here.
local other = arg[1]

local cases = {
	{"ground", "default", {}}, {"houses", "default", {"fuel=3000"}}, {"brick", "gasoline", {}}, {"hall", "default", {"fuel=3000"}}, {"bunker", "smallcharge", {}}
}

-- run for one copy, prints what everything adds up to
if os.getenv("SAME") then
	dofile("tools/game.lua")
	local real, rays = QueryRaycast, 0
	QueryRaycast = function(...)
		rays = rays + 1
		return real(...)
	end
	for _, case in ipairs(cases) do
		newGame(case[1])
		loadPresetById(case[2])
		setOptions(case[3])
		setOptions({"damage=0"})
		for i = 1, 40 do addObject((i % 8 - 4) * 1.7, 0.3, (i % 5 - 2) * 1.9, 0.5, 10) end
		plantBombs({{0, 0.4, 0}})
		detonateAll()
		local line = {}
		rays = 0
		for number = 1, 105 do
			frame()
			if number % 15 == 0 and airs[1] then
				local a, sum = airs[1], 0
				for z = a.z0, a.z1 do for y = a.y0, a.y1 do
					local n, row = (z - 1) * AIR.HIGH + y, (y - 1) * AIR.WIDE + (z - 1) * AIR.WIDE * AIR.HIGH
					for i = row + (a.from[n] or 1), row + (a.to[n] or 0) do
						sum = (sum * 0.999 + a.u[i] + a.v[i] * 1.1 + a.w[i] * 1.2 + a.heat[i] * 10 + a.oxygen[i] + a.pressure[i] * 0.01)
					end
				end end
				for i = 1, #a.bits do sum = sum * 0.999 + a.bits[i].x + a.bits[i].y + a.bits[i].z + a.bits[i].heat end
				for i = 1, #objects do sum = sum + VecLength(objects[i].pos) end
				line[#line + 1] = string.format("%.12g", sum)
			end
		end
		print(case[1].." "..case[2].."|"..table.concat(line, " ").."|"..rays)
	end
	return
end

local function run(folder)
	local pipe = assert(io.popen("SAME=1 MOD="..folder.." lua5.1 tools/same.lua"))
	local results = {}
	for line in pipe:lines() do
		local name, sums, count = line:match("^(.-)|(.-)|(.*)$")
		results[#results + 1] = {name = name, sums = sums, rays = tonumber(count)}
	end
	pipe:close()
	return results
end
local new, old = run("."), run(assert(other, "needs the folder of the other copy"))
local different = false
for i = 1, #cases do
	local same = new[i] and old[i] and new[i].sums == old[i].sums
	different = different or not same
	print(string.format("%-22s %s, %.0f%% of the raycasts", new[i].name, same and "the same" or "DIFFERENT", new[i].rays / old[i].rays * 100))
end
os.exit(different and 1 or 0)
