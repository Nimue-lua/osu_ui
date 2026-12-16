local class = require("class")
local path_util = require("path_util")

local Resources = require("osu_ui_reborn.Resources")

-- The legacy osu_ui localization files, copied to resources/localization.
-- en.txt is the default; es.txt and list.lua are kept for a future language
-- setting (the game API exposes none yet).

---@class osu_ui_reborn.Localization
---@operator call: osu_ui_reborn.Localization
---@field text {[string]: string}
local Localization = class()

---@param filename string
---@return {[string]: string} strings
---@private
function Localization:parse(filename)
	local path = path_util.join(Resources.mount_path, "resources/localization", filename)
	local content = love.filesystem.read(path)
	local strings = {}
	if not content then return strings end
	for line in content:gmatch("[^\n]+") do
		line = line:gsub("#.*$", ""):gsub("%-%-.*$", "")
		line = line:match("^%s*(.-)%s*$") or ""
		if line ~= "" then
			local equal_pos = line:find("=", 1, true)
			if equal_pos then
				local key = line:sub(1, equal_pos - 1):match("^%s*(.-)%s*$")
				local value = line:sub(equal_pos + 1):match("^%s*(.-)%s*$")
				if key ~= "" then
					strings[key] = value ~= "" and value:gsub("\\n", "\n") or key
				end
			end
		end
	end
	return strings
end

function Localization:new()
	self.text = self:parse("en.txt")
end

---The text for a key, or the key itself when missing.
---@param key string
---@return string
function Localization:get(key)
	return self.text[key] or key
end

return Localization
