local View = require("gui.View")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")

local Resources = require("osu_ui_reborn.Resources")

local HEIGHT = 45
local BUTTON_HEIGHT = 34
local DEFAULT_COLOR = {0.05, 0.52, 0.65, 1}
-- Hovering brightens the color by this fraction.
local HOVER_LIGHTEN = 0.3
local SHADOW_OFFSET = 0.6
local SHADOW_COLOR = 0.078
local SHADOW_ALPHA = 0.64

---osu!'s rounded button, stretched to the row width.
---@class osu_ui_reborn.views.settings.OptionButton : gui.View
---@operator call: osu_ui_reborn.views.settings.OptionButton
---@field element osu_ui_reborn.SettingsSections.Element
---@field font osu_ui_reborn.Font
---@field hover gui.anim.TweenValue
local OptionButton = View + {}

---@param element osu_ui_reborn.SettingsSections.Element
---@param width number
function OptionButton:new(element, width)
	View.new(self)
	self.element = element
	self.font = Resources.getFont(16)
	self.hover = TweenValue({duration = 0.2, easing = "outQuad"})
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

---@param dt number
function OptionButton:update(dt)
	local target = self.mouse_over and 1 or 0
	if self.hover.target ~= target then
		self.hover:set(target)
	end
	self.hover:update(dt)
end

function OptionButton:draw()
	local color = DEFAULT_COLOR
	local lighten = 1 + HOVER_LIGHTEN * self.hover:get()
	Painter.setColorRgb(
		math.min(1, color[1] * lighten),
		math.min(1, color[2] * lighten),
		math.min(1, color[3] * lighten),
		color[4]
	)

	local left = Resources.sprites["button-left"]
	local middle = Resources.sprites["button-middle"]
	local right = Resources.sprites["button-right"]
	local y = (HEIGHT - BUTTON_HEIGHT) / 2
	local scale = BUTTON_HEIGHT / middle:getHeight()
	local left_width = left:getWidth() * scale
	local right_width = right:getWidth() * scale
	local middle_width = math.max(0, self.width - left_width - right_width)
	left:draw(0, y, 0, scale, scale)
	middle:draw(left_width, y, 0, middle_width / middle:getWidth(), scale)
	right:draw(left_width + middle_width, y, 0, scale, scale)

	local text = self.element.button or self.element.label
	local text_y = y + (BUTTON_HEIGHT - self.font:getHeight()) / 2
	-- The legacy label shadow: four copies 0.6 pixels off each diagonal.
	local d = SHADOW_OFFSET / self.font.scale
	Painter.setColorRgb(SHADOW_COLOR, SHADOW_COLOR, SHADOW_COLOR, SHADOW_ALPHA)
	for _, dx in ipairs({-d, d}) do
		for _, dy in ipairs({-d, d}) do
			self.font:printf(text, dx, text_y + dy, self.width, "center")
		end
	end
	Painter.setColorRgb(1, 1, 1)
	self.font:printf(text, 0, text_y, self.width, "center")
end

return OptionButton
