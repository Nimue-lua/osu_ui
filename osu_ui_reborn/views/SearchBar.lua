local View = require("gui.View")
local Painter = require("gui.Painter")

local Localization = require("osu_ui_reborn.Localization")
local Resources = require("osu_ui_reborn.Resources")

local LABEL_COLOR = {0.68, 1, 0.18, 1}
local TEXT_COLOR = {1, 1, 1, 1}
-- Text position in the strip, from the legacy osu_ui.
local TEXT_X = 15
local TEXT_Y = 5

---The "Search: type to search!" strip below the sort controls.
---@class osu_ui_reborn.views.SearchBar : gui.View
---@operator call: osu_ui_reborn.views.SearchBar
---@field text string
---@field font osu_ui_reborn.Font
---@field formatted table
---@field hint string
local SearchBar = View + {}

---@param localization osu_ui_reborn.Localization?
function SearchBar:new(localization)
	View.new(self)
	localization = localization or Localization()
	self.font = Resources.getFont(18, "bold")
	self.text = ""
	self.hint = localization:get("SongSelection_TypeToBegin")
	self:setClip(true)
	self.formatted = {LABEL_COLOR, localization:get("SongSelection_Search") .. " ", TEXT_COLOR, self.hint}
end

---@param text string
function SearchBar:setText(text)
	self.text = text
	self.formatted[4] = text ~= "" and text or self.hint
end

function SearchBar:draw()
	Painter.setColorRgb(0, 0, 0, 0.5)
	Resources.sprites.pixel:draw(0, 0, 0, self.width, self.height)
	Painter.setColorRgb(1, 1, 1)
	self.font:print(self.formatted, TEXT_X, TEXT_Y)
end

return SearchBar
