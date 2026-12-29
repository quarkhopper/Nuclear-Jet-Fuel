-- How much faster it is than another copy:
--     lua5.1 tools/speed.lua ../old-copy
-- Only the Lua code of the mod counts. Raycasts and so on are left out, because the stand-in says nothing about how fast the
-- game does those (same.lua counts them). It takes turns and uses the fastest of five, single runs differ by 10%.
local other = arg[1]

if os.getenv("SPEED") then
	dofile("tools/game.lua")
	local inGame = 0
	for _, name in ipairs({"QueryRaycast", "QueryClosestPoint", "QueryAabbBodies"}) do
		local real = _G[name]
		_G[name] = function(...)
			local start = os.clock()
			local a, b, c, d = real(...)
			inGame = inGame + os.clock() - start
			return a, b, c, d
		end
	end
	for _, case in ipairs({{"ground", 1000}, {"houses", 5000}}) do
		newGame(case[1])
		loadPresetById("default")
		setOptions({"damage=0", "fuel="..case[2]})
		plantBombs({{0, 0.4, 0}})
		detonateAll()
		inGame = 0
		local start = os.clock()
		frame(60)
		print(os.clock() - start - inGame)
	end
	return
end

local folders = {".", (assert(other, "needs the folder of the other copy"))}
local best = {{}, {}}
for _ = 1, 5 do
	for i = 1, 2 do
		local pipe = assert(io.popen("SPEED=1 MOD="..folders[i].." lua5.1 tools/speed.lua"))
		for case = 1, 2 do best[i][case] = math.min(best[i][case] or 1e9, tonumber(pipe:read("*l"))) end
		pipe:close()
	end
end
print(string.format("normal bomb: %.0f%% of the time, largest bomb: %.0f%%", best[1][1] / best[2][1] * 100, best[1][2] / best[2][2] * 100))
