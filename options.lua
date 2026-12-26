#include "script/Utils.lua"
#include "script/Defs.lua"
#include "script/Types.lua"
#include "script/GameOptions.lua"
#include "script/Init.lua"

updating_key = nil -- the keybind waiting for a new key
keys_released = false

function init()
end

function draw()
	UiPush()
	UiAlign("center middle")
	UiColor(1, 1, 1)
	UiTranslate(UiCenter(), 180)
	UiFont("bold.ttf", 40)
	UiText(TOOL_NAME.." keys")
	UiTranslate(0, 50)
	UiFont("bold.ttf", 22)
	if updating_key == nil then
		UiText("Click a key to change it")
	else
		UiText("Press the new key for \""..updating_key.name.."\", or esc to cancel")
	end
	UiTranslate(0, 60)

	read_new_key()
	for i = 1, #keybind_options do
		draw_keybind_line(keybind_options[i])
		UiTranslate(0, 52)
	end

	UiTranslate(0, 40)
	if key_button("Default keys", 300, false) then
		updating_key = nil
		reset_keybinds()
	end
	UiTranslate(0, 60)
	if key_button("Reset all presets", 300, false) then reset_preset_edits() end
	UiTranslate(0, 40)
	UiFont("bold.ttf", 18)
	UiText("Resetting presets removes your changes to them. Presets you saved yourself are kept.")
	UiPop()
end

function draw_keybind_line(keybind)
	UiPush()
		UiTranslate(-20, 0)
		UiAlign("right middle")
		UiText(keybind.name)
	UiPop()
	UiPush()
		UiTranslate(100, 0)
		local waiting = updating_key == keybind
		if key_button(waiting and "..." or string.upper(keybind.key), 180, waiting) and updating_key == nil then
			updating_key = keybind
			keys_released = false
		end
	UiPop()
	if is_key_shared(keybind) then
		UiPush()
			UiTranslate(210, 0)
			UiAlign("left middle")
			UiColor(1, 0.4, 0.3)
			UiText("also used for something else")
		UiPop()
	end
end

function is_key_shared(keybind)
	for i = 1, #keybind_options do
		local other = keybind_options[i]
		if other ~= keybind and string.lower(other.key) == string.lower(keybind.key) then return true end
	end
	return false
end

-- ignores the click that started it, by waiting until nothing is pressed
function read_new_key()
	if updating_key == nil then return end
	local key = InputLastPressedKey()
	if key == "" then
		keys_released = true
	elseif keys_released then
		if key ~= "esc" then
			updating_key.key = string.upper(key)
			SetString(REG.PREFIX_TOOL_KEYBIND..REG.DELIM..updating_key.reg, updating_key.key)
		end
		updating_key = nil
	end
end

function key_button(text, width, highlight)
	local pressed = false
	UiPush()
		UiAlign("center middle")
		if highlight then
			UiColor(0.75, 0.4, 0.1)
		else
			UiColor(0.3, 0.3, 0.36)
		end
		UiRect(width, 42)
		UiColor(1, 1, 1)
		UiFont("bold.ttf", 22)
		pressed = UiTextButton(text, width, 42)
	UiPop()
	return pressed
end
