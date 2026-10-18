local View = require("gui.View")
local Painter = require("gui.Painter")

local Resources = require("osu_ui_reborn.Resources")

-- Space below the last line, so the next option does not touch the text.
local PADDING_BOTTOM = 8

---Wrapped text, as tall as its lines.
---@class osu_ui_reborn.views.settings.OptionText : gui.View
---@operator call: osu_ui_reborn.views.settings.OptionText
---@field element osu_ui_reborn.SettingsSections.Element
---@field font osu_ui_reborn.Font
local OptionText = View + {}

---@param element osu_ui_reborn.SettingsSections.Element
---@param width number
function OptionText:new(element, width)
	View.new(self)
	self.element = element
	self.font = Resources.getFont(16)
	local lines = #self.font:getWrap(element.label, width)
	self:setSize(width, lines * self.font:getHeight() + PADDING_BOTTOM)
end

function OptionText:draw()
	Painter.setColorRgb(1, 1, 1)
	self.font:printf(self.element.label, 0, 0, self.width, "left")
end

return OptionText
