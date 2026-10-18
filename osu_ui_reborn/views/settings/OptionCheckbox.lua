local View = require("gui.View")
local Painter = require("gui.Painter")

local Resources = require("osu_ui_reborn.Resources")

local HEIGHT = 37
local BOX_X = 10
local TEXT_X = 26
local COLOR = {0.92, 0.45, 0.54, 1}
-- The box grows back from this scale after a click.
local POP_SCALE = 0.6
local POP_DURATION = 0.1

---A box and a label; the whole row toggles.
---@class osu_ui_reborn.views.settings.OptionCheckbox : gui.View
---@operator call: osu_ui_reborn.views.settings.OptionCheckbox
---@field element osu_ui_reborn.SettingsSections.Element
---@field font osu_ui_reborn.Font
---@field click_time number
local OptionCheckbox = View + {}

---@param element osu_ui_reborn.SettingsSections.Element
---@param width number
function OptionCheckbox:new(element, width)
	View.new(self)
	self.element = element
	self.font = Resources.getFont(16)
	self.click_time = -math.huge
	self.handles_mouse_input = true
	self:setSize(width, HEIGHT)
end

---@return string?
function OptionCheckbox:getTooltip()
	return self.element.tooltip
end

---@param e gui.MouseClickEvent
function OptionCheckbox:onMouseClick(e)
	if e.button ~= 1 then return end
	self.element.value = not self.element.value
	self.click_time = love.timer.getTime()
	return true
end

function OptionCheckbox:draw()
	local sprite = Resources.sprites[self.element.value and "menu-checkbox-on" or "menu-checkbox-off"]
	local w, h = sprite:getDimensions()
	local pop = math.min(1, (love.timer.getTime() - self.click_time) / POP_DURATION)
	local scale = POP_SCALE + (1 - POP_SCALE) * pop
	Painter.setColorTable(COLOR)
	sprite:draw(BOX_X, HEIGHT / 2, 0, scale, scale, w / 2, h / 2)

	Painter.setColorRgb(1, 1, 1)
	self.font:print(self.element.label, TEXT_X, (HEIGHT - self.font:getHeight()) / 2)
end

return OptionCheckbox
