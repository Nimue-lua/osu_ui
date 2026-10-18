local View = require("gui.View")
local Painter = require("gui.Painter")

local Resources = require("osu_ui_reborn.Resources")

---Thin track and thumb that mirror a VirtualizedList's scroll position.
---@class osu_ui_reborn.views.ScrollBar : gui.View
---@operator call: osu_ui_reborn.views.ScrollBar
---@field list gui.VirtualizedList
local ScrollBar = View + {}

---@param list gui.VirtualizedList
function ScrollBar:new(list)
	View.new(self)
	self.list = list
end

function ScrollBar:draw()
	local pixel = Resources.sprites.pixel
	Painter.setColorRgb(0, 0, 0, 0.5)
	pixel:draw(0, 0, 0, self.width, self.height)

	local list = self.list
	local content = list:getScrollContentSize()
	local viewport = list:getScrollViewportSize()
	if content <= viewport then return end
	local thumb = math.max(5, self.height * viewport / content)
	local progress = list:getScrollPosition() / list:getMaxScroll()
	Painter.setColorRgb(1, 1, 1, 1)
	pixel:draw(0, progress * (self.height - thumb), 0, self.width, thumb)
end

return ScrollBar
