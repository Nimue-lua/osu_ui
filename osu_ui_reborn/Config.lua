local Config = require("rizu.config.Config")

---@class osu_ui_reborn.Config.Keys
local keys = {
	-- "hidden", "local", or "online:<leaderboard id>".
	stats_source = "stats_source",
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
end

return PackageConfig
