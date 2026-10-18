local View = require("gui.View")

local Rectangle = require("osu_ui_reborn.views.Rectangle")

-- 54 in osu!stable's 480-high layout space.
local BAR_HEIGHT = 54 * (768 / 480)
local BAR_ALPHA = 0.4

---@class osu_ui_reborn.views.MenuBars : gui.View
---@operator call: osu_ui_reborn.views.MenuBars
---@field header osu_ui_reborn.views.Rectangle
---@field footer osu_ui_reborn.views.Rectangle
local MenuBars = View + {}

function MenuBars:new()
	View.new(self)

	self.header = self:add(Rectangle({0, 0, 0, BAR_ALPHA}))
	self.header:anchorFixed(0, 0, 0, BAR_HEIGHT):fillWidth(0, 0)

	self.footer = self:add(Rectangle({0, 0, 0, BAR_ALPHA}))
	self.footer:anchorFixed(0, 0, 0, BAR_HEIGHT):fillWidth(0, 0):setAlignmentY(1)
end

return MenuBars
