-- A stand-in for Teardown, to run the mod without the game. It loads the mod like the game does, in a small world of boxes that
-- break. It's not the real thing: loose objects are cubes that fall and slide but don't turn or hit each other, and the numbers
-- are only good to compare one version with another.
--
-- newGame(world) starts over, frame(n) goes on for n frames of 1/30 second. Set MOD to test another copy of the mod.

ROOT = (os.getenv("MOD") or ".").."/"
TOOL_IN_HAND = "nuclearjetfuel"
HAZE = 0.6 -- brightness of the fog in the map, 0.05 is a dark night

local random, floor, max, min = math.random, math.floor, math.max, math.min

-------------------------------------------------
-- VECTORS
-------------------------------------------------

function Vec(x, y, z) return {x or 0, y or 0, z or 0} end
function VecCopy(a) return {a[1], a[2], a[3]} end
function VecAdd(a, b) return {a[1] + b[1], a[2] + b[2], a[3] + b[3]} end
function VecSub(a, b) return {a[1] - b[1], a[2] - b[2], a[3] - b[3]} end
function VecScale(a, s) return {a[1] * s, a[2] * s, a[3] * s} end
function VecDot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
function VecLength(a) return math.sqrt(VecDot(a, a)) end
function VecNormalize(a) return VecScale(a, 1 / VecLength(a)) end
function VecLerp(a, b, t) return VecAdd(a, VecScale(VecSub(b, a), t)) end
function VecCross(a, b) return {a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1]} end
-- the camera never turns, so all that's left of a rotation is how far a picture is turned
function Transform(pos, rot) return {pos = pos and VecCopy(pos) or Vec(), rot = rot} end
function Quat() return {0} end
function QuatLookAt() return {0} end
function QuatAlignXZ(x) return {math.deg(math.atan2(x[2], x[1]))} end
function TransformToParentVec(_, v) return v end
function TransformToParentPoint(t, p) return VecAdd(t.pos, p) end

-------------------------------------------------
-- THE WORLD
-------------------------------------------------

local HARDNESS = {glass = 1, wood = 1, dirt = 1, plaster = 1, masonry = 2, metal = 2, hardmetal = 3, hardmasonry = 3, rock = 9}
local boxes, holes, holeCells

function addBox(material, x0, y0, z0, x1, y1, z1) boxes[#boxes + 1] = {x0, y0, z0, x1, y1, z1, material = material} end

-- with a door on one side, and a window on the other if it has any
local function addRoom(material, w, h, d, t, window)
	addBox(material, -w, 0, -d - t, w, h, -d)
	addBox(material, -w, 0, d, w, h, d + t)
	if window then
		addBox(material, w, 0, -d, w + t, 1, d)
		addBox(material, w, 2.5, -d, w + t, h, d)
		addBox(material, w, 1, -d, w + t, 2.5, -1)
		addBox(material, w, 1, 1, w + t, 2.5, d)
		addBox("glass", w + 0.1, 1, -1, w + 0.2, 2.5, 1)
	else
		addBox(material, w, 0, -d, w + t, h, d)
	end
	addBox(material, -w - t, 0, 1, -w, h, d)
	addBox(material, -w - t, 0, -d, -w, h, -1)
	addBox(material, -w - t, h, -d - t, w + t, h + t, d + t)
end

WORLDS = {
	space = function() end,
	ground = function() addBox("rock", -60, -20, -60, 60, -1.5, 60) addBox("dirt", -60, -1.5, -60, 60, 0, 60) end,
	wood = function() WORLDS.ground() addRoom("wood", 4, 3, 4, 0.2, true) end,
	brick = function() WORLDS.ground() addRoom("masonry", 4, 3, 4, 0.4, true) end,
	yard = function() addBox("dirt", -12, -8, -12, 12, 0, 12) addRoom("masonry", 4, 3, 4, 0.4, true) end,
	bunker = function() WORLDS.ground() addRoom("hardmetal", 4, 3, 4, 0.5, false) end,
	-- a street between two rows of houses
	houses = function()
		WORLDS.ground()
		for _, wall in ipairs({{8, "wood"}, {16, "wood"}, {-8, "masonry"}, {-16, "masonry"}}) do
			local x, material = wall[1], wall[2]
			addBox(material, x - 0.15, 0, -6, x + 0.15, 4, -1)
			addBox(material, x - 0.15, 0, 1, x + 0.15, 4, 6)
			addBox("glass", x - 0.05, 0, -1, x + 0.05, 4, 1)
		end
	end,
	-- a corridor with a corner and no way out, for what happens far from the fire
	hall = function()
		WORLDS.ground()
		addBox("rock", -2, 3, -2, 32, 4, 32) -- above it
		addBox("rock", -3, 0, -3, 33, 4, -2) addBox("rock", -3, 0, -2, -2, 4, 2) addBox("rock", -3, 0, 2, 28, 4, 3)
		addBox("rock", 32, 0, -2, 33, 4, 33) addBox("rock", 27, 0, 3, 28, 4, 33) addBox("rock", 28, 0, 32, 32, 4, 33)
	end
}

local function holeKey(x, y, z) return floor(x / 1.5) * 1e6 + floor(y / 1.5) * 1e3 + floor(z / 1.5) end

local function isGone(x, y, z, hardness)
	local list = holeCells[holeKey(x, y, z)]
	for i = 1, list and #list or 0 do
		local hole = list[i]
		local r = hole[3 + hardness] or 0
		if r > 0 and (x - hole[1]) ^ 2 + (y - hole[2]) ^ 2 + (z - hole[3]) ^ 2 < r * r then return true end
	end
	return false
end

function QueryRequire() end
function QueryRejectShape() end

function QueryRaycast(from, dir, dist)
	local best, found, normal = dist, nil, nil
	for i = 1, #boxes do
		local box = boxes[i]
		local first, last, side = 0, best, 0
		for axis = 1, 3 do
			local d = dir[axis]
			if d < 1e-9 and d > -1e-9 then
				if from[axis] < box[axis] or from[axis] > box[axis + 3] then first = 1e9 break end
			else
				local a, b = (box[axis] - from[axis]) / d, (box[axis + 3] - from[axis]) / d
				if a > b then a, b = b, a end
				if a > first then first, side = a, axis end
				last = min(last, b)
			end
		end
		if first < last then
			local hardness = HARDNESS[box.material]
			local t = first + 0.001
			while t < last do
				if not isGone(from[1] + dir[1] * t, from[2] + dir[2] * t, from[3] + dir[3] * t, hardness) then
					best, found, normal = t - 0.001, box, VecScale(dir, -1)
					if t == first + 0.001 then
						normal = Vec()
						if first == 0 then best = 0 else normal[side] = dir[side] > 0 and -1 or 1 end
					end
					break
				end
				t = t + 0.05
			end
		end
	end
	if found then return true, best, normal, found end
	return false, 0, Vec(), 0
end

-- holes don't count, so it can be further away than this
function QueryClosestPoint(pos, dist)
	local best, nearest = dist * dist, nil
	for i = 1, #boxes do
		local box = boxes[i]
		local x = max(box[1], min(pos[1], box[4]))
		local y = max(box[2], min(pos[2], box[5]))
		local z = max(box[3], min(pos[3], box[6]))
		local far = (x - pos[1]) ^ 2 + (y - pos[2]) ^ 2 + (z - pos[3]) ^ 2
		if far < best then best, nearest = far, Vec(x, y, z) end
	end
	return nearest ~= nil, nearest
end

function QueryAabbShapes() return boxes end
function IsPointInBoundaries() return true end
function IsPointInWater() return false end
function GetShapeMaterialAtPosition(box) return box.material end

function MakeHole(pos, soft, medium, hard)
	COUNT.holes = COUNT.holes + 1
	local hole = {pos[1], pos[2], pos[3], soft, medium or 0, hard or 0}
	-- a few random spots are enough to see if there was anything
	local broken = 0
	for _ = 1, 60 do
		local spot = VecAdd(pos, VecScale(random_vec(1), soft))
		for b = 1, #boxes do
			local box = boxes[b]
			local hardness = HARDNESS[box.material]
			if hardness < 4 and spot[1] > box[1] and spot[1] < box[4] and spot[2] > box[2] and spot[2] < box[5] and spot[3] > box[3] and spot[3] < box[6]
				and VecLength(VecSub(spot, pos)) < hole[3 + hardness] and not isGone(spot[1], spot[2], spot[3], hardness) then broken = broken + 1 end
		end
	end
	for x = floor((pos[1] - soft) / 1.5), floor((pos[1] + soft) / 1.5) do
		for y = floor((pos[2] - soft) / 1.5), floor((pos[2] + soft) / 1.5) do
			for z = floor((pos[3] - soft) / 1.5), floor((pos[3] + soft) / 1.5) do
				local key = x * 1e6 + y * 1e3 + z
				holeCells[key] = holeCells[key] or {}
				table.insert(holeCells[key], hole)
			end
		end
	end
	return broken
end

function Explosion(pos, size)
	COUNT.explosions = COUNT.explosions + 1
	-- the game takes a moment
	later[#later + 1] = {3, pos, size * 0.8}
end
function Paint() COUNT.paint = COUNT.paint + 1 end

function GetFireCount() return #fires end
function SpawnFire(pos) fires[#fires + 1] = pos end
function RemoveAabbFires() fires = {} return 0 end
function QueryClosestFire(pos, dist)
	for i = 1, #fires do
		if VecLength(VecSub(fires[i], pos)) < dist then return true, fires[i] end
	end
	return false
end

-------------------------------------------------
-- LOOSE OBJECTS
-------------------------------------------------

-- a cube with its middle here
function addObject(x, y, z, size, mass)
	local object = {pos = Vec(x, y, z), start = Vec(x, y, z), velocity = Vec(), size = size, mass = mass, fastest = 0}
	objects[#objects + 1] = object
	return object
end

-- closes an opening, and the air knows that. It feels a push, but the opening stays closed.
function addDoor(x0, y0, z0, x1, y1, z1, mass)
	local door = addObject((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2, 1, mass)
	door.low, door.high = Vec(x0, y0, z0), Vec(x1, y1, z1)
	addBox("hardmetal", x0, y0, z0, x1, y1, z1)
	boxes[#boxes].body = #objects
	return door
end

function QueryAabbBodies(low, high)
	local list = {}
	for i = 1, #objects do
		local pos = objects[i].pos
		if pos[1] > low[1] and pos[1] < high[1] and pos[2] > low[2] and pos[2] < high[2] and pos[3] > low[3] and pos[3] < high[3] then list[#list + 1] = i end
	end
	return list
end
function GetBodyBounds(i)
	if objects[i].low then return objects[i].low, objects[i].high end
	local half = objects[i].size / 2
	return VecSub(objects[i].pos, Vec(half, half, half)), VecAdd(objects[i].pos, Vec(half, half, half))
end
function GetBodyMass(i) return objects[i].mass end
function GetBodyVelocity(i) return VecCopy(objects[i].velocity) end
function GetBodyTransform(i) return Transform(objects[i].pos) end
function GetBodyCenterOfMass() return Vec() end
function IsBodyActive(i) return VecLength(objects[i].velocity) > 0.5 or objects[i].pos[2] > objects[i].size / 2 + 0.05 end
function ApplyBodyImpulse(i, _, impulse)
	local object = objects[i]
	assert(impulse[1] == impulse[1] and impulse[2] == impulse[2] and impulse[3] == impulse[3], "impulse is not a number")
	object.velocity = VecAdd(object.velocity, VecScale(impulse, 1 / object.mass))
	object.fastest = max(object.fastest, VecLength(object.velocity))
end
function GetGravity() return Vec(0, -9.8, 0) end
function IsHandleValid() return true end
function GetShapeBody(shape) return type(shape) == "table" and shape.body or 0 end

local function moveObjects()
	for i = 1, #objects do
		local object = objects[i]
		if not object.low then
		local velocity, speed = object.velocity, VecLength(object.velocity)
		velocity[2] = velocity[2] - 9.8 / 30
		-- a wall stops it
		if speed > 0.5 then
			local hit, dist, normal = QueryRaycast(object.pos, VecScale(velocity, 1 / VecLength(velocity)), speed / 30 + object.size / 2)
			if hit and dist > 0 and normal[2] == 0 then velocity = VecSub(velocity, VecScale(normal, 1.3 * VecDot(velocity, normal))) end
		end
		object.velocity = velocity
		object.pos = VecAdd(object.pos, VecScale(velocity, 1 / 30))
		if object.pos[2] < object.size / 2 and #boxes > 0 then
			object.pos[2] = object.size / 2
			object.velocity = Vec(velocity[1] * 0.9, -velocity[2] * 0.3, velocity[3] * 0.9)
		end
		end
	end
end

-------------------------------------------------
-- BOMBS AND A FUEL TANK
-------------------------------------------------

-- a shape that createBomb takes
function newBomb(pos)
	bombShapes[#bombShapes + 1] = {pos = pos}
	return 1000 + #bombShapes
end
function plantBombs(places)
	bombs = {}
	for i = 1, #places do bombs[i] = createBomb(newBomb(places[i]), Vec(0, 1, 0)) end
end
function Spawn(_, transform)
	local shape = newBomb(transform.pos)
	return {shape, shape}
end
function SetBodyTransform(shape, transform) bombShapes[shape - 1000].pos = transform.pos end
function SetBodyDynamic() end
function GetShapeSize() return 5, 5, 15, 0.1 end
function GetShapeLocalTransform() return Transform(Vec(-0.25, 0, -0.75)) end
function GetShapeVoxelCount(shape) return bombShapes[shape - 1000].gone and 0 or 5 end
function GetShapeBounds(shape)
	if type(shape) == "table" then return Vec(shape[1], shape[2], shape[3]), Vec(shape[4], shape[5], shape[6]) end
	local pos = shape == TANK and tankPos or bombShapes[shape - 1000].pos
	return VecSub(pos, Vec(0.1, 0.1, 0.1)), VecAdd(pos, Vec(0.1, 0.1, 0.1))
end
function IsShapeBroken(shape) return bombShapes[shape - 1000].broken end
function HasTag(shape) return type(shape) == "number" end
function Delete(shape) if type(shape) == "number" then bombShapes[shape - 1000].gone = true end end
TANK = 999
function FindShapes(tag)
	if tag == "explosive" then return {TANK} end
	local list = {}
	for i = 1, #bombShapes do
		if not bombShapes[i].gone then list[#list + 1] = 1000 + i end
	end
	return list
end
function GetShapeClosestPoint()
	COUNT.tank = COUNT.tank + 1
	return true, tankPos
end

-------------------------------------------------
-- THE PLAYER, KEYS AND SETTINGS
-------------------------------------------------

function GetPlayerTransform() return Transform(player.pos) end
function GetPlayerVelocity() return VecCopy(player.velocity) end
function SetPlayerVelocity(velocity)
	player.velocity = velocity
	player.fastest = max(player.fastest, VecLength(velocity))
end
function GetPlayerHealth() return player.health end
function SetPlayerHealth(health) player.health = health end
function IsPlayerGrounded() return player.pos[2] < 0.01 end
function GetPlayerVehicle() return 0 end
function GetPlayerGrabShape() return 0 end
function GetCameraTransform() return Transform(cameraPos, {0}) end
GetPlayerCameraTransform = GetCameraTransform

-- set press.x = true, it's pressed for one frame
function InputPressed(key) return press[string.lower(key)] or false end
InputDown = InputPressed
function InputReleased() return false end
function InputLastPressedKey() return "" end

-- what's saved stays when the game starts over with keepSaved
function GetString(key) return key == "game.player.tool" and TOOL_IN_HAND or saved[key] or "" end
function SetString(key, value) saved[key] = tostring(value) end
function ClearKey(key)
	for k in pairs(saved) do
		if k == key or k:sub(1, #key + 1) == key.."." then saved[k] = nil end
	end
end
function GetBool() return true end
function GetInt() return 0 end
function SetBool() end
function SetFloat() end
function SetInt() end
function RegisterTool() end
function GetTime() return clock end
function GetFps() return 30 end
function GetEnvironmentProperty() return HAZE, HAZE, HAZE end

-------------------------------------------------
-- PICTURES, SOUND AND THE MENU
-------------------------------------------------

local function mustExist(path)
	local file = assert(io.open(ROOT..path:gsub("^MOD/", ""), "rb"), path.." is missing")
	file:close()
end
function LoadSound(path) mustExist(path) return 1 end
function PlaySound() COUNT.sounds = COUNT.sounds + 1 end
function LoadSprite(path)
	mustExist(path)
	sprites[#sprites + 1] = path
	return #sprites
end
-- onSprite can be set to see all of them
function DrawSprite(sprite, transform, width, height, r, g, b, alpha)
	assert(sprites[sprite] and r == r and alpha == alpha and width > 0, "wrong sprite")
	COUNT.sprites = COUNT.sprites + 1
	if onSprite then onSprite(sprites[sprite], transform, width, height, r, g, b, alpha) end
end
function PointLight(_, _, _, _, power) assert(power == power, "wrong light") end
function SpawnParticle(pos) assert(pos[1] == pos[1], "wrong particle") COUNT.particles = COUNT.particles + 1 end
function DrawShapeOutline() end
function DrawShapeHighlight() end

for _, name in ipairs({"ParticleReset", "ParticleType", "ParticleTile", "ParticleColor", "ParticleEmissive", "ParticleAlpha", "ParticleRadius", "ParticleDrag", "UiPush", "UiPop", "UiFont", "UiTextOutline", "UiColor", "UiAlign", "UiTranslate", "UiRect", "UiWordWrap", "UiMakeInteractive"}) do
	_G[name] = function() end
end
function UiCenter() return 960 end
function UiMiddle() return 540 end
function UiHeight() return 1080 end
function UiGetMousePos() return 50, 0 end
function UiIsMouseInRect() return false end
-- all that was on the screen in the last frame, buttons are <like this>. Set click to the text of one to press it.
function UiText(text) screen[#screen + 1] = tostring(text) end
function UiTextButton(text)
	screen[#screen + 1] = "<"..text..">"
	if click ~= text then return false end
	click = nil
	return true
end

-------------------------------------------------
-- STARTING AND RUNNING
-------------------------------------------------

-- with everything it includes, each file once
local function loadFile(path, loaded)
	if loaded[path] then return end
	loaded[path] = true
	local file = assert(io.open(ROOT..path), ROOT..path.." is missing")
	local source = file:read("*a")
	file:close()
	local folder = path:match("^(.*/)") or ""
	for name in source:gmatch('#include "([^"]+)"') do
		local near = io.open(ROOT..folder..name)
		if near then near:close() end
		loadFile(near and folder..name or name, loaded)
	end
	-- the first line stays the first line, for errors
	assert(loadstring((source:gsub("#include[^\n]*", "")), "="..path))()
end

function newGame(world, keepSaved)
	boxes, holes, holeCells, fires, objects, bombShapes, later = {}, {}, {}, {}, {}, {}, {}
	COUNT = {holes = 0, explosions = 0, paint = 0, sounds = 0, sprites = 0, tank = 0, particles = 0}
	player = {pos = Vec(8, 0, 6), velocity = Vec(), health = 1, fastest = 0}
	cameraPos, tankPos = Vec(0, 10, 60), Vec(8, 0.5, 0)
	press, click, screen, sprites, clock, onSprite = {}, nil, {}, {}, 0, nil
	if not keepSaved then saved = {} end
	WORLDS[world or "ground"]()
	math.randomseed(7)
	loadFile("main.lua", {})
	init()
end

function frame(count)
	for _ = 1, count or 1 do
		for i = #later, 1, -1 do
			later[i][1] = later[i][1] - 1
			if later[i][1] == 0 then
				local blast = table.remove(later, i)
				MakeHole(blast[2], blast[3], blast[3], blast[3])
			end
		end
		clock = clock + 1 / 30
		tick(1 / 30)
		screen = {}
		draw()
		press = {}
		moveObjects()
		player.pos = VecAdd(player.pos, VecScale(player.velocity, 1 / 30))
		player.velocity[2] = player.velocity[2] - 9.8 / 30
		if player.pos[2] < 0 then
			player.pos[2] = 0
			player.velocity = Vec(player.velocity[1] * 0.7, 0, player.velocity[3] * 0.7)
		end
	end
end

-- "key=value ..." changes an option of the preset, or "AIR.KEY=value" something of the air
function setOptions(list)
	for i = 1, #list do
		local key, value = list[i]:match("^([%w_.]+)=(.+)$")
		assert(key, list[i].." is not key=value")
		value = tonumber(value)
		if key:sub(1, 4) == "AIR." then AIR[key:sub(5)] = value
		elseif key == "humidity" then humidity.value = value
		else assert(TOOL[key], "there's no option "..key).value = value end
	end
end
