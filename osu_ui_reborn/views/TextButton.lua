local View = require("gui.View")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")

local Resources = require("osu_ui_reborn.Resources")

---A wide button in the legacy modal style: the button-left/middle/right
---sprites tinted by colour, with a centred shadowed label. Sized by the caller.
---@class osu_ui_reborn.views.TextButton : gui.View
---@operator call: osu_ui_reborn.views.TextButton
---@field text string
---@field color gui.Color
---@field on_click fun()
---@field font osu_ui_reborn.Font
---@field hover gui.anim.TweenValue
local TextButton = View + {}

---@param text string
---@param color gui.Color
---@param on_click fun()
---@param font_size integer?
function TextButton:new(text, color, on_click, font_size)
	View.new(self)
	self.text = text
	self.color = color
	self.on_click = on_click
	self.font = Resources.getFont(font_size or 20)
	self.hover = TweenValue({duration = 0.2, easing = "outQuad"})
	self.handles_mouse_input = true
	self:setSize(math.max(self.font:getWidth(text) + 64, 737), 65)
end

---@param e gui.MouseDownEvent
function TextButton:onMouseDown(e)
	if e.button == 1 then return true end
end

---@param e gui.MouseUpEvent
function TextButton:onMouseUp(e)
	if e.button == 1 then return true end
end

---@param e gui.MouseClickEvent
function TextButton:onMouseClick(e)
	if e.button ~= 1 then return end
	self.on_click()
	return true
end

---@param dt number
function TextButton:update(dt)
	local target = self.mouse_over and 1 or 0
	if self.hover.target ~= target then self.hover:set(target) end
	self.hover:update(dt)
end

function TextButton:draw()
	local sprites = Resources.sprites
	local left, middle, right = sprites["button-left"], sprites["button-middle"], sprites["button-right"]
	local height_scale = self.height / middle:getHeight()
	local borders_width = (left:getWidth() + right:getWidth()) * height_scale
	local middle_scale = math.max(0, self.width - borders_width) / middle:getWidth()

	local amount = self.hover:get() * 0.3
	local color = self.color
	Painter.setColorRgb(
		math.min(color[1] + amount, 1), math.min(color[2] + amount, 1), math.min(color[3] + amount, 1), color[4] or 1)
	left:draw(0, 0, 0, height_scale, height_scale)
	middle:draw(left:getWidth() * height_scale, 0, 0, middle_scale, height_scale)
	right:draw(self.width - right:getWidth() * height_scale, 0, 0, height_scale, height_scale)

	local font = self.font
	local x = (self.width - font:getWidth(self.text)) / 2
	local y = (self.height - font:getHeight()) / 2
	Painter.setColorRgb(0, 0, 0, 0.5)
	font:print(self.text, x + 1, y + 1)
	Painter.setColorRgb(1, 1, 1)
	font:print(self.text, x, y)
end

return TextButton
