local View = require("gui.View")
local Painter = require("gui.Painter")

local Resources = require("osu_ui_reborn.Resources")

local LABEL_COLOR = {0.68, 1, 0.18, 1}
local TEXT_COLOR = {1, 1, 1, 1}
local PADDING = 12

---The "Search: type to search!" strip below the sort controls.
---@class osu_ui_reborn.views.SearchBar : gui.View
---@operator call: osu_ui_reborn.views.SearchBar
---@field text string
---@field font love.Font
---@field formatted table
local SearchBar = View + {}

function SearchBar:new()
	View.new(self)
	self.font = Resources.getFont(18, "bold")
	self.text = ""
	self:setClip(true)
	self.formatted = {LABEL_COLOR, "Search: ", TEXT_COLOR, "Type to search!"}
end

---@param text string
function SearchBar:setText(text)
	self.text = text
	self.formatted[4] = text ~= "" and text or "Type to search!"
end

function SearchBar:draw()
	Painter.setColorRgb(0, 0, 0, 0.5)
	Resources.sprites.pixel:draw(0, 0, 0, self.width, self.height)
	Painter.setColorRgb(1, 1, 1)
	-- Right aligned; clipping keeps the end of long searches visible.
	local x = self.width - PADDING - self.font:getWidth("Search: " .. self.formatted[4])
	love.graphics.print(self.formatted, self.font, x, (self.height - self.font:getHeight()) / 2)
end

return SearchBar
