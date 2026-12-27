#include "Defs.lua"
#include "Puffs.lua"

-- A grid of single flames that don't move, to see on a screenshot how the game shows them. The 
-- columns are the moments of its life, and also each a different picture. The rows are the ways 
-- to put them together. The last rows are plain patches of known brightness.
GRID_PARTS = {0.08, 0.2, 0.35, 0.5, 0.6, 0.7, 0.8, 0.9} -- of its life
GRID_WIDE, GRID_HIGH = 6, 4.6 -- meters between them
GRID_AWAY = 55 -- meters
GRID_LIGHTS = {0.01, 0.03, 0.1, 0.3, 1, 3, 10, 30}
GRID_ROWS = {
	{name = "One flame", values = {AROUND = 0}},
	{name = "Dim flames around it", values = {AROUND_BILLOWS = 0}},
	{name = "Half of those are smoke shapes (now)", values = {}},
	{name = "In front of black smoke", smoke = -1.5, values = {}},
	{name = "Behind thin black smoke", smoke = 1.5, thin = 0.35, values = {}},
	{name = "Five flames in one place", count = 5, values = {}},
	{name = "Smoke", kind = 2, values = {}},
	{name = "White patches", light = {1, 1, 1}},
	{name = "Orange patches", light = {1, 0.35, 0.05}}
}

grid = nil -- where it is, while it's shown

function switchGrid()
	if grid ~= nil then
		grid = nil
		return
	end
	pauseTests()
	local camera = GetPlayerCameraTransform()
	local dir = TransformToParentVec(camera, Vec(0, 0, -1))
	grid = {
		center = VecAdd(camera.pos, VecScale(dir, GRID_AWAY)), 
		right = TransformToParentVec(camera, Vec(1, 0, 0)), 
		up = TransformToParentVec(camera, Vec(0, 1, 0)), 
		back = TransformToParentVec(camera, Vec(0, 0, 1)), 
		rot = camera.rot
	}
end

function gridPlace(row, column, closer)
	local across = (column - (#GRID_PARTS + 1) / 2) * GRID_WIDE
	local above = ((#GRID_ROWS + 1) / 2 - row) * GRID_HIGH
	return VecAdd(VecAdd(grid.center, VecScale(grid.back, closer or 0)), VecAdd(VecScale(grid.right, across), VecScale(grid.up, above)))
end

-- What a typical puff of the default explosion is like. It has all values that drawPuffs needs, but
-- its turn to look around never comes, so it stays what it's set to here.
function gridPuff(kind, pos, part, picture, thin)
	local smoke = kind == PUFF_SMOKE
	return {
		kind = kind, scale = 1, drawn = 0, rough = 0, 
		x = pos[1], y = pos[2], z = pos[3], vx = 0, vy = 0, vz = 0, 
		age = part, life = 1, drag = 0, 
		startSize = smoke and 1.4 or 1, endSize = smoke and 2.4 or 1.5, 
		alpha = (smoke and 0.71 or 0.63) * thin, fadeIn = smoke and 0.15 or 0.25, fadeOut = 0.5, 
		startColor = smoke and {0.06, 0.012, 0.001} or {0.147, 0.1, 0.033}, 
		endColor = smoke and {0.065, 0.065, 0.065} or {0.06, 0.013, 0.001}, 
		startGlow = smoke and 1.5 or 27, endGlow = smoke and 0 or 12, 
		sprite = puffSprites[kind][picture], picture = picture, 
		turn = 0.4, spin = 0, stretch = 0.3, new = false, 
		flowX = 0, flowY = 0, flowZ = 0, goX = 0, goY = 0, goZ = 0, 
		wait = 0, steady = 1, turning = 0, stretching = 0, outside = 0.5, lit = 0, 
		share = 1, glowTurn = -1, looked = true, alone = 1, seed = picture * 37, look = 1
	}
end

function gridTick()
	-- it needs the same code as the real ones, so not at the same time
	if grid == nil or #puffs > 0 or #allSparks > 0 then return end
	local room, drawn = aroundRoom, aroundDrawn
	for r=1, #GRID_ROWS do
		local row = GRID_ROWS[r]
		if row.light ~= nil then
			for c=1, #GRID_LIGHTS do
				local light = GRID_LIGHTS[c]
				DrawSprite(whiteSprite, Transform(gridPlace(r, c), grid.rot), 3, 2.5, row.light[1] * light, row.light[2] * light, row.light[3] * light, 1, true, false, false)
			end
		else
			local originals = {LARGE_FROM = VALUES.LARGE_FROM, LARGE_ALL = VALUES.LARGE_ALL}
			-- all of it at any distance
			VALUES.LARGE_FROM, VALUES.LARGE_ALL = -2, -1
			for key, value in pairs(row.values) do
				originals[key] = VALUES[key]
				VALUES[key] = value
			end
			for c=1, #GRID_PARTS do
				local part = GRID_PARTS[c]
				if row.smoke ~= nil then
					puffs[#puffs + 1] = gridPuff(PUFF_SMOKE, gridPlace(r, c, row.smoke), 0.3, c, row.thin or 1.3)
				end
				for i=1, row.count or 1 do
					local aside = i > 1 and VecAdd(VecScale(grid.right, math.sin(i * 2.1) * 0.7), VecScale(grid.up, math.cos(i * 2.1) * 0.7)) or Vec(0, 0, 0)
					puffs[#puffs + 1] = gridPuff(row.kind or PUFF_FIRE, VecAdd(gridPlace(r, c, i * 0.1), aside), part, (c + i * 3 - 4) % VALUES.SPRITES + 1, 1)
				end
			end
			aroundRoom, aroundDrawn = 1, 0
			drawPuffs(0)
			puffs = {}
			for key, value in pairs(originals) do VALUES[key] = value end
		end
	end
	aroundRoom, aroundDrawn = room, drawn
end

function drawGridNames()
	if grid == nil then return end
	UiPush()
		UiFont("bold.ttf", 20)
		UiTextOutline(0, 0, 0, 1, 0.5)
		UiColor(1, 1, 1)
		for r=1, #GRID_ROWS do
			local x, y, away = UiWorldToPixel(gridPlace(r, 0.3))
			if away > 0 then
				UiPush()
					UiAlign("right middle")
					UiTranslate(x, y)
					UiText(GRID_ROWS[r].name)
				UiPop()
			end
		end
		for c=1, #GRID_PARTS do
			local x, y, away = UiWorldToPixel(gridPlace(0.4, c))
			if away > 0 then
				UiPush()
					UiAlign("center middle")
					UiTranslate(x, y)
					UiText(math.floor(GRID_PARTS[c] * 100 + 0.5).."%")
				UiPop()
			end
			x, y, away = UiWorldToPixel(gridPlace(#GRID_ROWS + 0.6, c))
			if away > 0 then
				UiPush()
					UiAlign("center middle")
					UiTranslate(x, y)
					UiText(GRID_LIGHTS[c])
				UiPop()
			end
		end
	UiPop()
end
