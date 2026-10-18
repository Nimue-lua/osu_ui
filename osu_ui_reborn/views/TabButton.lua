local View = require("gui.View")
local Painter = require("gui.Painter")

local Resources = require("osu_ui_reborn.Resources")

local INACTIVE_COLOR = {0.86, 0.08, 0.23, 1}
local WIDTH = 143

---@class osu_ui_reborn.views.TabButton : gui.View
---@operator call: osu_ui_reborn.views.TabButton
---@field text string
---@field font osu_ui_reborn.Font
---@field active boolean
---@field on_click fun()
local TabButton = View + {}

TabButton.WIDTH = WIDTH

---@param text string
---@param font osu_ui_reborn.Font
---@param on_click fun()
function TabButton:new(text, font, on_click)
	View.new(self)
	self.text = text
	self.font = font
	self.on_click = on_click
	self.active = false
	self.handles_mouse_input = true
	self:setSize(WIDTH, Resources.sprites["selection-tab"]:getHeight())
end

---@param active boolean
function TabButton:setActive(active)
	self.active = active
end

---@param e gui.MouseClickEvent
function TabButton:onMouseClick(e)
	if e.button ~= 1 then return end
	self.on_click()
	return true
end

function TabButton:draw()
	if self.active then
		Painter.setColorRgb(1, 1, 1)
	else
		Painter.setColorTable(INACTIVE_COLOR)
	end
	local sprite = Resources.sprites["selection-tab"]
	sprite:draw(0, 0, 0, WIDTH / sprite:getWidth(), 1)
	if self.active then
		Painter.setColorRgb(0, 0, 0)
	else
		Painter.setColorRgb(1, 1, 1)
	end
	self.font:printf(self.text, 0, (self.height - self.font:getHeight()) / 2, WIDTH, "center")
end

return TabButton
