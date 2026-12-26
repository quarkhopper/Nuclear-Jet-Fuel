#include "Utils.lua"
#include "Defs.lua"

-------------------------------------------------
-- Enums
-------------------------------------------------

function enum(source)
	local enumTable = {}
    for i = 1, #source do
        local value = source[i]
        enumTable[value] = i
    end

    return enumTable
end

option_type = enum {
	"numeric",
	"color",
	"vec"
}
