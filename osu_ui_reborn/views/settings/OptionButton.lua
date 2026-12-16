local View = require("gui.View")
local Painter = require("gui.Painter")

local Resources = require("osu_ui_reborn.Resources")

local HEIGHT = 37
local BUTTON_WIDTH = 180
local BUTTON_HEIGHT = 29
local COLOR = {0.89, 0.47, 0.56, 1}

---A label followed by a button on the right; the whole row activates it.
---@class osu_ui_reborn.views.settings.OptionButton : gui.View
---@operator call: osu_ui_reborn.views.settings.OptionButton
---@field element osu_ui_reborn.SettingsSections.Element
---@field font osu_ui_reborn.Font
local OptionButton = View + {}

---@param element osu_ui_reborn.SettingsSections.Element
---@param width number
function OptionButton:new(element, width)
	View.new(self)
	self.element = element
	self.font = Resources.getFont(16)
	self.handles_mouse_input = true
	self:setSize(width, HEIGHT)
end

---@return string?
function OptionButton:getTooltip()
	return self.element.tooltip
end

---@param e gui.MouseClickEvent
function OptionButton:onMouseClick(e)
	if e.button ~= 1 then return end
	if self.element.action then self.element.action() end
	return true
end

function OptionButton:draw()
	local element = self.element
	Painter.setColorRgb(1, 1, 1)
	self.font:print(element.label, 0, (HEIGHT - self.font:getHeight()) / 2)

	local x = self.width - BUTTON_WIDTH
	local y = (HEIGHT - BUTTON_HEIGHT) / 2
	local lighten = self.mouse_over and 0.15 or 0
	Painter.setColorRgb(
		math.min(COLOR[1] + lighten, 1), math.min(COLOR[2] + lighten, 1), math.min(COLOR[3] + lighten, 1), 1)
	Resources.sprites.pixel:draw(x, y, 0, BUTTON_WIDTH, BUTTON_HEIGHT)
	Painter.setColorRgb(1, 1, 1)
	local text = element.button or ""
	self.font:print(text, x + (BUTTON_WIDTH - self.font:getWidth(text)) / 2, (HEIGHT - self.font:getHeight()) / 2)
end

return OptionButton
