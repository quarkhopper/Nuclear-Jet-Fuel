#include "Defs.lua"
#include "Air.lua"

-- For comparing how things look. Fires over and over in the same place, each time with other 
-- values from Air.lua. It doesn't use the presets yet. What's being tested is shown on the screen, so it's 
-- also in a video. Nothing breaks, burns or gets pushed, so the place stays the same.
TEST_SERIES = {
	{name = "Destruction", values = {}}
}
-- For a blind test: which of them comes when, in each round. Only the number is shown. Without 
-- it they come in the order above, with their names.
TEST_BLIND = nil
TEST_ROUNDS = 1 -- how many times it goes through all of them, each time with other random numbers
TEST_GAP = 1 -- seconds, after the last smoke is gone

testNumber = 0 -- the one that's going on, 0 when there's none
testRound = 1 -- and its round
testNext = 1 -- the one that comes next, counted through all rounds
testTimer = 0
testPlace = nil -- where it will be, once that's chosen
testOriginals = {} -- the values it changed
testSeed = 0

-- The place and what comes next are saved, so the level can be started again in between, when 
-- there's not much left of it.
function loadTests()
	testNext = tonumber(GetString(REG.TEST_NEXT)) or 1
	if testNext > #TEST_SERIES * TEST_ROUNDS then testNext = 1 end
	local place = {}
	for number in string.gmatch(GetString(REG.TEST_PLACE), "%S+") do place[#place + 1] = tonumber(number) end
	if #place == 3 then testPlace = place end
end

function setTestNext(number)
	testNext = (number - 1) % (#TEST_SERIES * TEST_ROUNDS) + 1
	SetString(REG.TEST_NEXT, testNext)
end

-- The first time it chooses the place, so there's time to go stand somewhere else and look the 
-- right way. After that it starts, and stops when it's going on.
function nextTestStep()
	if testNumber > 0 then
		pauseTests()
	elseif testPlace ~= nil then
		smoothPuffs = true
		testSeed = math.floor(GetTime() * 1000)
		startTest()
	else
		local camera = GetPlayerCameraTransform()
		local dir = TransformToParentVec(camera, Vec(0, 0, -1))
		local hit, dist, normal = QueryRaycast(camera.pos, dir, 300)
		if hit then 
			testPlace = VecAdd(VecAdd(camera.pos, VecScale(dir, dist)), VecScale(normal, 0.3)) 
			SetString(REG.TEST_PLACE, testPlace[1].." "..testPlace[2].." "..testPlace[3])
		end
	end
end

-- back or forward to another one
function switchTest(step)
	if testPlace == nil then return end
	pauseTests()
	setTestNext(testNext + step)
end

function pauseTests()
	restoreTestValues()
	testNumber = 0
	air = nil
end

-- forgets the place too, and starts over
function stopTests()
	pauseTests()
	testPlace = nil
	SetString(REG.TEST_PLACE, "")
	setTestNext(1)
end

function restoreTestValues()
	for key, value in pairs(testOriginals) do AIR[key] = value end
	testOriginals = {}
end

function startTest()
	restoreTestValues()
	testRound, testNumber = testParts(testNext)
	testTimer = TEST_GAP
	for key, value in pairs(testLook(testRound, testNumber).values) do
		testOriginals[key] = AIR[key]
		AIR[key] = value
	end
	harmless = AIR.DAMAGE == 0
	-- it already counts as seen, in case the level is started again before it's over
	setTestNext(testNext + 1)
	-- No two explosions are the same, and that's often more of a difference than the values make. In
	-- each round they all start with the same random numbers. Those have to be new for each series, or 
	-- the same explosion comes back forever, and leans the same way everywhere.
	math.randomseed(testSeed + testRound)
	createAir(testPlace)
	PlaySound(boomSound, testPlace, 5)
end

-- the round, and the number in it
function testParts(number)
	return math.floor((number - 1) / #TEST_SERIES) + 1, (number - 1) % #TEST_SERIES + 1
end

function testLook(round, number)
	local order = TEST_BLIND and TEST_BLIND[round]
	return TEST_SERIES[order and order[number] or number]
end

function testName(round, number)
	-- a letter, so it can't be mixed up with the round
	return "Round "..round.." of "..TEST_ROUNDS..": "..(TEST_BLIND and string.sub("ABCDEFGH", number, number) or testLook(round, number).name)
end

function testTick(dt)
	if testNumber == 0 then
		-- not before the last fire is gone
		if harmless and #allSparks == 0 then harmless = false end
		return
	end
	if air ~= nil then return end
	testTimer = testTimer - dt
	if testTimer > 0 then return end
	if testNumber == #TEST_SERIES and testRound == TEST_ROUNDS then pauseTests() else startTest() end
end

function drawTest()
	if testPlace == nil then return end
	local key = "["..string.upper(KEY.TEST.key).."]"
	local text, help
	if testNumber > 0 then
		text = testName(testRound, testNumber)
		help = key.." stops"
	else
		text = "Next is "..testName(testParts(testNext))
		help = key.." starts     Left and right arrow: another one     ["..string.upper(KEY.CLEAR.key).."] forgets the place"
	end
	UiPush()
		UiFont("bold.ttf", 32)
		UiTextOutline(0, 0, 0, 1, 0.5)
		UiColor(1, 1, 1)
		UiAlign("center middle")
		UiPush()
			UiTranslate(UiCenter(), 60)
			UiText(text)
			UiTranslate(0, 34)
			UiFont("bold.ttf", 20)
			UiText(help)
			UiTranslate(0, 28)
			UiText(airWork())
		UiPop()
		if testNumber == 0 then
			local x, y, away = UiWorldToPixel(testPlace)
			if away > 0 then
				UiTranslate(x, y)
				UiText("+")
			end
		end
	UiPop()
end
