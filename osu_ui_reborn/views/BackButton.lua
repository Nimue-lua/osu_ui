local View = require("gui.View")
local Painter = require("gui.Painter")
local Easing = require("gui.anim.Easing")
local TweenValue = require("gui.anim.TweenValue")

local Resources = require("osu_ui_reborn.Resources")

local INACTIVE = {238 / 255, 51 / 255, 153 / 255}
-- The colored layers are 45 high; the hit area extends 13 below them.
local CONTENT_HEIGHT = 45
local ACTIVE = {187 / 255, 17 / 255, 119 / 255}

---@class osu_ui_reborn.views.BackButton : gui.View
---@operator call: osu_ui_reborn.views.BackButton
---@field font love.Font
---@field on_click fun()
---@field hover gui.anim.TweenValue
local BackButton = View + {}

---@param font love.Font
---@param on_click fun()
function BackButton:new(font, on_click)
	View.new(self)
	self.font = font
	self.on_click = on_click
	self.handles_mouse_input = true
	self.hover = TweenValue({duration = 0.7, easing = Easing.resolve("OutElastic")})
	self:setSize(93, 58)
end

function BackButton:onHover()
	self.hover:configure({duration = 0.7, easing = Easing.resolve("OutElastic")})
	self.hover:set(1)
end

function BackButton:onHoverLost()
	self.hover:configure({duration = 0.4, easing = "outCubic"})
	self.hover:set(0)
end

---@param e gui.MouseClickEvent
function BackButton:onMouseClick(e)
	if e.button ~= 1 then return end
	self.on_click()
	return true
end

---@param dt number
function BackButton:update(dt)
	local target = self.mouse_over and 1 or 0
	if self.hover.target ~= target then
		self.hover:set(target)
	end
	self.hover:update(dt)
end

function BackButton:draw()
	local p = self.hover:get()
	local layer = Resources.sprites["back-button-layer"]
	local y = 0

	Painter.setColorRgb(INACTIVE[1], INACTIVE[2], INACTIVE[3])
	layer:draw(42 * p - 64, y)

	local t = math.max(0, math.min(1, p))
	Painter.setColorRgb(
		INACTIVE[1] + (ACTIVE[1] - INACTIVE[1]) * t,
		INACTIVE[2] + (ACTIVE[2] - INACTIVE[2]) * t,
		INACTIVE[3] + (ACTIVE[3] - INACTIVE[3]) * t
	)
	layer:draw(28 * p - 124, y)

	local arrow = Resources.sprites["menu-back-arrow"]
	local aw, ah = arrow:getDimensions()
	Painter.setColorRgb(1, 1, 1)
	arrow:draw(14 + 12 * p - aw / 2, CONTENT_HEIGHT / 2 - ah / 2)

	local text_x = 40 + 34 * p
	local text_y = (CONTENT_HEIGHT - self.font:getHeight()) / 2
	Painter.setColorRgb(0, 0, 0, 0.5)
	love.graphics.print("back", self.font, text_x + 1, text_y + 1)
	Painter.setColorRgb(1, 1, 1)
	love.graphics.print("back", self.font, text_x, text_y)
end

return BackButton
