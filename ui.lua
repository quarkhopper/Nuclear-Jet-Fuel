#include "script/Utils.lua"
#include "script/Defs.lua"
#include "script/Types.lua"
#include "script/GameOptions.lua"
#include "script/Init.lua"
#include "script/Simulation.lua"
#include "script/Presets.lua"

-- One screen: presets on the left, options of the preset in use on the right.
MENU = {}
MENU.WIDTH = 1400
MENU.HEIGHT = 940
MENU.SIDE_WIDTH = 310
MENU.ROW_HEIGHT = 44
MENU.ROWS_PER_PAGE = 14

menuPage = 1
menuMessage = ""
menuJustOpened = false
-- what the keyboard is typing in to: nil, "name" (of a new preset) or "value" (of an option)
typingIn = nil
typedText = ""
typingOption = nil
draggedSlider = nil -- the slider being dragged, until the mouse button is released
presetToDelete = nil -- id of a preset waiting for a second click

function draw()
	if not canInteract(false, true) then return end
	if editingOptions then drawMenu() end
	drawLegend()
	drawTest()
	drawGridNames()
end

-------------------------------------------------
-- LEGEND
-------------------------------------------------

function drawLegend()
	if editingOptions then return end
	UiPush()
		UiFont("bold.ttf", UI.LEGEND_TEXT_SIZE)
		UiTextOutline(0,0,0,1,0.5)
		UiColor(1,1,1)
		UiAlign("left")
		UiPush()
			UiTranslate(10, UI.LEGEND_TEXT_SIZE + 10)
			drawLegendLine(KEY.PLANT, "Plant: "..PLANT_MODES[plantMode].name)
			drawLegendLine(KEY.DETONATE, "Detonate: "..DETONATE_MODES[detonateMode].name)
			drawLegendLine(KEY.OPTIONS, "Menu")
			drawLegendLine(KEY.NEXT_PRESET, "Next preset")
			drawLegendLine(KEY.PLANT_MODE, "Change how to plant")
			drawLegendLine(KEY.DETONATE_MODE, "Change how to detonate")
			drawLegendLine(KEY.SMOOTH, "Smoke: "..(smoothPuffs and "Smooth" or "Particles"))
			drawLegendLine(KEY.TEST, "Test series: choose the place, start, stop")
			drawLegendLine(KEY.GRID, "Test grid: show and hide")
			drawLegendLine(KEY.CLEAR, "Clear all bombs and fire")
		UiPop()
		UiPush()
			UiTranslate(10, UiHeight() - 10)
			UiText("Bombs: "..(#bombs + #toDetonate).."   Sparks: "..#allSparks)
		UiPop()
		UiPush()
			UiAlign("center")
			-- above the name of the tool, that Teardown shows
			UiTranslate(UiCenter(), UiHeight() - 75)
			-- bigger for a moment after switching
			UiFont("bold.ttf", presetFlash > 0 and 40 or 24)
			UiText(activePreset.name)
		UiPop()
	UiPop()
end

function drawLegendLine(keybind, text)
	UiPush()
		UiColor(1, 1, 0.4)
		UiText("["..string.upper(keybind.key).."]")
	UiPop()
	UiPush()
		UiTranslate(75, 0)
		UiText(text)
	UiPop()
	UiTranslate(0, UI.LEGEND_TEXT_SIZE + 4)
end

-------------------------------------------------
-- MENU
-------------------------------------------------

function openMenu()
	editingOptions = true
	menuJustOpened = true
	menuPage = 1
	menuMessage = ""
	typingIn = nil
	draggedSlider = nil
	presetToDelete = nil
	rememberPresets() -- so changes can be undone
end

function closeMenu()
	finishTyping()
	finishDragging()
	editingOptions = false
	-- don't plant a bomb with the click that closed the menu
	waitForPlantRelease = true
end

function drawMenu()
	UiMakeInteractive()
	handleMenuKeys()
	if not editingOptions then return end
	if draggedSlider ~= nil and not InputDown("lmb") then finishDragging() end

	UiPush()
		UiTranslate(UiCenter() - MENU.WIDTH / 2, UiMiddle() - MENU.HEIGHT / 2)
		UiAlign("left top")
		UiColor(0.12, 0.12, 0.12, 0.95)
		UiRect(MENU.WIDTH, MENU.HEIGHT)
		UiColor(0.2, 0.2, 0.2)
		UiRect(MENU.SIDE_WIDTH, MENU.HEIGHT)
		UiPush()
			UiTranslate(15, 30)
			drawPresetList()
		UiPop()
		UiPush()
			UiTranslate(MENU.SIDE_WIDTH + 30, 0)
			drawMenuHeader()
			UiTranslate(0, 132)
			drawOptionRows()
		UiPop()
		UiPush()
			UiTranslate(MENU.SIDE_WIDTH + 30, 768)
			drawModeRow("Planting", PLANT_MODES, plantMode, setPlantMode)
			UiTranslate(0, 46)
			drawModeRow("Detonating", DETONATE_MODES, detonateMode, setDetonateMode)
			UiTranslate(0, 62)
			drawMenuButtons()
		UiPop()
	UiPop()
	menuJustOpened = false
end

function handleMenuKeys()
	if typingIn ~= nil then
		handleTyping()
	elseif not menuJustOpened and (InputPressed(KEY.OPTIONS.key) or InputPressed("return")) then
		closeMenu()
	end
end

function drawPresetList()
	menuText("Presets", 24)
	UiTranslate(0, 36)
	for i = 1, #SUGGESTED_PRESETS do
		drawPresetRow(SUGGESTED_PRESETS[i])
	end
	UiTranslate(0, 14)
	menuText("Yours", 24)
	UiTranslate(0, 36)
	if #userPresets == 0 then menuText("Use \"Save as new preset\"", 16) end
	local presets = userPresets -- the list is replaced if one is deleted
	for i = 1, #presets do
		drawPresetRow(presets[i])
	end
end

function drawPresetRow(preset)
	local width = MENU.SIDE_WIDTH - 30
	if preset.slot ~= nil then width = width - 75 end
	local label = preset.name
	if isPresetEdited(preset) then label = label.." *" end
	local active = preset.id == activePreset.id
	UiPush()
		UiTranslate(width / 2, 0)
		if menuButton(label, width, 32, active and 0.75 or 0.3, active and 0.4 or 0.3, active and 0.1 or 0.36) and not active then
			finishTyping()
			loadPreset(preset)
			menuPage = 1
			menuMessage = presetMessage
			presetToDelete = nil
		end
	UiPop()
	if preset.slot ~= nil then
		UiPush()
			UiTranslate(width + 40, 0)
			local confirming = presetToDelete == preset.id
			if menuButton(confirming and "Sure?" or "Delete", 70, 32, confirming and 0.7 or 0.35, 0.2, 0.2) then
				if confirming then
					presetToDelete = nil
					deleteUserPreset(preset)
					menuMessage = presetMessage
				else
					presetToDelete = preset.id
				end
			end
		UiPop()
	end
	UiTranslate(0, 36)
end

function drawMenuHeader()
	UiPush()
		UiTranslate(0, 40)
		menuText(activePreset.name, 36)
		UiTranslate(0, 36)
		menuText(activePreset.description, 18)
	UiPop()
	UiPush()
		UiTranslate(930, 45)
		if menuButton(showAllOptions and "Fewer options" or "All options", 180, 36, 0.3, 0.3, 0.36) then
			finishTyping()
			showAllOptions = not showAllOptions
			menuPage = 1
		end
	UiPop()
	local pages = menuPageCount()
	if pages > 1 then
		UiPush()
			UiTranslate(870, 90)
			if menuButton("<", 50, 32, 0.3, 0.3, 0.36) then changeMenuPage(-1) end
			UiTranslate(60, 0)
			menuText(menuPage.." / "..pages, 18, "center middle")
			UiTranslate(60, 0)
			if menuButton(">", 50, 32, 0.3, 0.3, 0.36) then changeMenuPage(1) end
		UiPop()
	end
end

function menuPageCount()
	return math.ceil(#getShownOptions() / MENU.ROWS_PER_PAGE)
end

-- goes around at both ends
function changeMenuPage(direction)
	finishTyping()
	menuPage = (menuPage - 1 + direction) % menuPageCount() + 1
end

function drawOptionRows()
	local shown = getShownOptions()
	local first = (menuPage - 1) * MENU.ROWS_PER_PAGE + 1
	for i = first, math.min(first + MENU.ROWS_PER_PAGE - 1, #shown) do
		drawOptionRow(shown[i])
		UiTranslate(0, MENU.ROW_HEIGHT)
	end
end

function drawOptionRow(option)
	if option.type == option_type.numeric then
		UiPush()
			UiWordWrap(500)
			menuText(option.friendly_name, 17)
		UiPop()
		UiPush()
			UiTranslate(520, 0)
			local value = drawSlider(option.key, option.value, OPTION_RANGES[option.key], 370)
			if value ~= nil then option.value = value end
			UiTranslate(450, 0)
			drawValueBox(option)
		UiPop()
		return
	end

	-- colors and directions have three parts
	local isColor = option.type == option_type.color
	local names = isColor and {"Hue", "Sat", "Val"} or {"X", "Y", "Z"}
	menuText(option.friendly_name, 17)
	for part = 1, 3 do
		UiPush()
			UiTranslate(190 + (part - 1) * 240, 0)
			menuText(names[part].." "..round_to_place(tonumber(option.value[part]), 2), 15)
			UiTranslate(85, 0)
			local range = isColor and COLOR_RANGES[part] or DIRECTION_RANGE
			local value = drawSlider(option.key..part, tonumber(option.value[part]), range, 130)
			if value ~= nil then option.value[part] = value end
		UiPop()
	end
	if isColor then
		UiPush()
			UiTranslate(970, 0)
			local color = HSVToRGB(option.value)
			UiAlign("center middle")
			UiColor(color[1], color[2], color[3])
			UiRect(110, 32)
		UiPop()
	end
end

-- Returns the new value while being dragged, otherwise nil. Changes are saved on release.
function drawSlider(id, value, range, width)
	local low, high, step = range[1], range[2], range[3]
	local newValue = nil
	UiPush()
		UiAlign("left middle")
		if draggedSlider == nil and InputPressed("lmb") then
			UiPush()
				-- a bit bigger than it looks, so it's easy to grab
				UiTranslate(-8, 0)
				if UiIsMouseInRect(width + 16, 36) then
					finishTyping()
					draggedSlider = id
				end
			UiPop()
		end
		if draggedSlider == id then
			local mouseX = UiGetMousePos()
			local fraction = bracket_value(mouseX / width, 1, 0)
			newValue = low + fraction * (high - low)
			newValue = low + math.floor((newValue - low) / step + 0.5) * step
			newValue = tonumber(string.format("%.4f", bracket_value(newValue, high, low)))
			value = newValue
		end
		local filled = bracket_value((value - low) / (high - low), 1, 0) * width
		UiColor(0.35, 0.35, 0.35)
		UiRect(width, 8)
		UiColor(0.9, 0.5, 0.15)
		if filled > 0 then UiRect(filled, 8) end
		UiTranslate(filled, 0)
		UiAlign("center middle")
		UiColor(1, 1, 1)
		UiRect(12, 26)
	UiPop()
	return newValue
end

function finishDragging()
	if draggedSlider == nil then return end
	draggedSlider = nil
	savePresetEdits()
end

-- shows a value, and can be clicked to type one
function drawValueBox(option)
	local typing = typingIn == "value" and typingOption == option
	if typing then
		UiPush()
			UiAlign("center middle")
			UiColor(0.95, 0.95, 0.95)
			UiRect(110, 34)
			UiColor(0, 0, 0)
			UiFont("bold.ttf", 20)
			UiText(typedText.."_")
		UiPop()
		if OPTION_RANGES[option.key][1] < 0 then
			UiPush()
				UiTranslate(80, 0)
				if menuButton("+/-", 40, 34, 0.3, 0.3, 0.36) then
					if string.sub(typedText, 1, 1) == "-" then
						typedText = string.sub(typedText, 2)
					else
						typedText = "-"..typedText
					end
				end
			UiPop()
		end
	elseif menuButton(tostring(round_to_place(option.value, 4)), 110, 34, 0.25, 0.25, 0.25) then
		finishTyping()
		typingIn = "value"
		typingOption = option
		typedText = ""
	end
end

function drawModeRow(title, modes, current, setMode)
	menuText(title, 18)
	-- the buttons fill the row
	local width = (900 - (#modes - 1) * 10) / #modes
	UiPush()
		UiTranslate(120 + width / 2, 0)
		for i = 1, #modes do
			local active = i == current
			if menuButton(modes[i].name, width, 36, active and 0.75 or 0.3, active and 0.4 or 0.3, active and 0.1 or 0.36) then
				setMode(i)
			end
			UiTranslate(width + 10, 0)
		end
	UiPop()
end

function drawMenuButtons()
	UiPush()
		if typingIn == "name" then
			UiPush()
				UiAlign("left middle")
				UiColor(0.95, 0.95, 0.95)
				UiRect(420, 40)
				UiTranslate(10, 0)
				UiColor(0, 0, 0)
				UiFont("bold.ttf", 22)
				UiText((typedText == "" and "Type a name" or typedText).."_")
			UiPop()
			UiTranslate(490, 0)
			if menuButton("Save", 120, 40, 0.2, 0.5, 0.2) then submitName() end
			UiTranslate(130, 0)
			if menuButton("Cancel", 120, 40, 0.35, 0.35, 0.35) then typingIn = nil end
		else
			UiTranslate(110, 0)
			if menuButton("Save as new preset", 220, 40, 0.2, 0.5, 0.2) then
				finishTyping()
				typingIn = "name"
				typedText = ""
				menuMessage = ""
			end
			UiTranslate(230, 0)
			if menuButton("Reset this preset", 220, 40, 0.35, 0.35, 0.35) then
				typingIn = nil
				resetActivePreset()
				menuMessage = "Put "..activePreset.name.." back to how it was saved"
			end
			UiTranslate(230, 0)
			if menuButton("Undo all changes", 220, 40, 0.35, 0.35, 0.35) then
				typingIn = nil
				restorePresets()
				menuPage = 1
				menuMessage = "Options are back to how they were when you opened the menu"
			end
		end
	UiPop()
	UiPush()
		UiTranslate(940, 0)
		if menuButton("Done", 160, 40, 0.75, 0.4, 0.1) then closeMenu() end
	UiPop()
	UiPush()
		UiTranslate(0, 38)
		menuText(menuMessage, 16)
	UiPop()
end

-------------------------------------------------
-- TYPING
-------------------------------------------------

-- everything that can be typed in a name, plus space
nameKeys = {}
for letter in string.gmatch("abcdefghijklmnopqrstuvwxyz0123456789", ".") do
	nameKeys[#nameKeys + 1] = letter
end
numberKeys = {"0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "."}

function handleTyping()
	if InputPressed("return") then
		if typingIn == "name" then
			submitName()
		else
			finishTyping()
		end
	elseif InputPressed("backspace") then
		typedText = string.sub(typedText, 1, -2)
	elseif typingIn == "name" then
		typeNameKey()
	else
		typeNumberKey()
	end
end

function typeNameKey()
	if string.len(typedText) >= MAX_PRESET_NAME then return end
	if InputPressed("space") then
		if typedText ~= "" then typedText = typedText.." " end
		return
	end
	for i = 1, #nameKeys do
		local key = nameKeys[i]
		if InputPressed(key) then
			-- words start with a capital letter
			if InputDown("shift") or typedText == "" or string.sub(typedText, -1) == " " then
				key = string.upper(key)
			end
			typedText = typedText..key
			return
		end
	end
end

function typeNumberKey()
	if string.len(typedText) >= 9 then return end
	for i = 1, #numberKeys do
		local key = numberKeys[i]
		if InputPressed(key) and not (key == "." and string.find(typedText, ".", 1, true)) then
			typedText = typedText..key
			return
		end
	end
end

function submitName()
	if saveUserPreset(typedText) then
		typingIn = nil
		menuPage = 1
	end
	menuMessage = presetMessage
end

-- sets the option if a value was typed. An unfinished name is dropped.
function finishTyping()
	if typingIn == "value" then
		local value = tonumber(typedText)
		if value ~= nil then
			typingOption.value = value
			savePresetEdits()
		end
	end
	typingIn = nil
	typingOption = nil
end

-------------------------------------------------
-- PARTS
-------------------------------------------------

function menuText(text, size, align)
	UiPush()
		UiAlign(align or "left middle")
		UiFont("bold.ttf", size)
		UiColor(1, 1, 1)
		UiText(text)
	UiPop()
end

-- centered on the current position
function menuButton(text, width, height, r, g, b)
	local pressed = false
	UiPush()
		UiAlign("center middle")
		UiColor(r, g, b)
		-- lighter under the mouse
		if draggedSlider == nil and UiIsMouseInRect(width, height) then UiColor(r + 0.12, g + 0.12, b + 0.12) end
		UiRect(width, height)
		UiColor(1, 1, 1)
		UiFont("bold.ttf", 18)
		pressed = UiTextButton(text, width, height)
	UiPop()
	return pressed and draggedSlider == nil
end
