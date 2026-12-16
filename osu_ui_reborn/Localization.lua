local class = require("class")
local path_util = require("path_util")

local Resources = require("osu_ui_reborn.Resources")

-- The legacy osu_ui localization files, copied to resources/localization.
-- en.txt is the default (and the fallback for keys a translation lacks);
-- the chosen language's file is merged over it, as the legacy loader did.

---@class osu_ui_reborn.Localization.Language
---@field name string Display name in its own language ("Español").
---@field filepath string File in resources/localization ("es.txt").

local DEFAULT_FILE = "en.txt"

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

---@param filename string? A file from languages() ("es.txt"); nil, the default
---and an unreadable file all leave the English strings in place.
function Localization:new(filename)
	self.text = self:parse(DEFAULT_FILE)
	if filename and filename ~= DEFAULT_FILE then
		for key, value in pairs(self:parse(filename)) do
			self.text[key] = value
		end
	end
end

---The languages offered in the settings, from list.lua; English when it
---cannot be read.
---@return osu_ui_reborn.Localization.Language[]
function Localization.languages()
	local load_chunk = love.filesystem.load
	if load_chunk then
		local path = path_util.join(Resources.mount_path, "resources/localization", "list.lua")
		local chunk = load_chunk(path)
		if chunk then
			local ok, list = pcall(chunk)
			if ok and type(list) == "table" and list[1] then
				return list
			end
		end
	end
	return {{name = "English", filepath = DEFAULT_FILE}}
end

---The text for a key, or the key itself when missing.
---@param key string
---@return string
function Localization:get(key)
	return self.text[key] or key
end

return Localization
