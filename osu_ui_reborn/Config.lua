local Config = require("rizu.config.Config")

---@class osu_ui_reborn.Config.Keys
local keys = {
	-- "hidden", "local", or "online:<leaderboard id>".
	stats_source = "stats_source",
	-- "" for the builtin skin, else an osu! skin folder path from the skin registry.
	ui_skin = "ui_skin",
	spectrum_mode = "spectrum_mode",
	-- A file from resources/localization/list.lua ("en.txt", "es.txt", ...).
	language = "language",
}

---The package's own settings, saved to config.json in the package folder.
---@class osu_ui_reborn.Config : rizu.config.Config
---@overload fun(fs: fs.IFilesystem, path: string): osu_ui_reborn.Config
---@field keys osu_ui_reborn.Config.Keys
local PackageConfig = Config + {}

PackageConfig.keys = keys

---@param fs fs.IFilesystem
---@param path string
function PackageConfig:new(fs, path)
	Config.new(self, fs, path)
	self:setDefaultString(keys.stats_source, "online:1")
	self:setDefaultString(keys.ui_skin, "")
	self:setDefaultString(keys.spectrum_mode, "stable")
	self:setDefaultString(keys.language, "en.txt")
end

return PackageConfig
