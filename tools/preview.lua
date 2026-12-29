-- Writes down all sprites of an explosion, for preview.py: lua5.1 tools/preview.lua world preset haze frame,frame,... [option=value ...]
dofile("tools/game.lua")

local world, preset, haze = arg[1], arg[2], tonumber(arg[3])
local wanted, last = {}, 0
for number in arg[4]:gmatch("%d+") do
	wanted[tonumber(number)] = true
	last = math.max(last, tonumber(number))
end
HAZE = haze
newGame(world)
loadPresetById(preset)
assert(activePreset.id == preset, "there's no preset "..preset)
local options = {}
for i = 5, #arg do options[#options + 1] = arg[i] end
setOptions(options)
-- far away in proportion, so sprites that are near the eyes don't fade
cameraPos = Vec(0, 20, 120)
plantBombs({{0, world == "ground" and 0.1 or 0.5, 0}})
detonateAll()
local number = 0
onSprite = function(path, transform, width, _, r, g, b, alpha)
	if wanted[number] and alpha > 0.01 then
		local pos = transform.pos
		print(string.format("%d %s %.2f %.2f %.2f %.3f %.3f %.3f %.3f %.0f", number, path:match("([^/]+)%.png$"), pos[1], pos[2], width, r, g, b, alpha, transform.rot[1]))
	end
end
for i = 1, last do
	number = i
	frame()
end
