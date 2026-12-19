local View = require("gui.View")
local Painter = require("gui.Painter")
local Easing = require("gui.anim.Easing")
local TweenValue = require("gui.anim.TweenValue")

local Resources = require("osu_ui_reborn.Resources")

local INACTIVE = {238 / 255, 51 / 255, 153 / 255}
-- The colored layers are 45 high; the hit area extends 13 below them.
local CONTENT_HEIGHT = 45
local ACTIVE = {187 / 255, 17 / 255, 119 / 255}
-- A skin's menu-back hover overlay is additive and peaks at this alpha, as
-- osu!stable's BackButton draws it (its idle animation is plain alpha).
local SKIN_HOVER_ALPHA = 0.4

---@class osu_ui_reborn.views.BackButton : gui.View
---@operator call: osu_ui_reborn.views.BackButton
---@field font osu_ui_reborn.Font
---@field on_click fun()
---@field hover gui.anim.TweenValue
---@field frames gui.Sprite[]? The skin's menu-back animation; nil for the default button.
---@field frame_fps number
---@field frames_time number Time spent on the skin animation's clock.
local BackButton = View + {}

---@param font osu_ui_reborn.Font
---@param on_click fun()
---@param skinnable boolean? False for the default button even when the skin ships menu-back (osu!stable's options back button).
function BackButton:new(font, on_click, skinnable)
	View.new(self)
	self.font = font
	self.on_click = on_click
	self.handles_mouse_input = true
	self.frames_time = 0
	self.frame_fps = 0

	if skinnable ~= false then
		local frames = Resources.loadAnimation("menu-back")
		if #frames > 0 then
			self.frames = frames
			local framerate = Resources.animation_framerate
			-- Unset framerate (-1) plays a full loop per second, as stable.
			self.frame_fps = (framerate and framerate > 0) and framerate or #frames
		end
	end

	if self.frames then
		self.hover = TweenValue({duration = 0.25, easing = "outQuad"})
		self:setSize(self.frames[1]:getDimensions())
	else
		self.hover = TweenValue({duration = 0.7, easing = Easing.resolve("OutElastic")})
		self:setSize(93, 58)
	end
end

function BackButton:onHover()
	if not self.frames then
		self.hover:configure({duration = 0.7, easing = Easing.resolve("OutElastic")})
	end
	self.hover:set(1)
end

function BackButton:onHoverLost()
	if not self.frames then
		self.hover:configure({duration = 0.4, easing = "outCubic"})
	end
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
	if self.frames then
		self.frames_time = self.frames_time + dt
	end
	local target = self.mouse_over and 1 or 0
	if self.hover.target ~= target then
		self.hover:set(target)
	end
	self.hover:update(dt)
end

function BackButton:draw()
	if self.frames then
		self:drawSkin()
		return
	end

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
	self.font:print("back", text_x + 1, text_y + 1)
	Painter.setColorRgb(1, 1, 1)
	self.font:print("back", text_x, text_y)
end

---The skin's menu-back animation, bottom-left anchored like stable's sprites:
---the idle frames draw plain, hovered frames again over them, additive.
function BackButton:drawSkin()
	local frames = assert(self.frames)
	local frame = frames[1 + math.floor(self.frames_time * self.frame_fps) % #frames]
	local _, frame_height = frame:getDimensions()
	local y = self.height - frame_height

	Painter.setColorRgb(1, 1, 1)
	frame:draw(0, y)

	local alpha = math.max(0, math.min(1, self.hover:get())) * SKIN_HOVER_ALPHA
	if alpha > 0.001 then
		love.graphics.setBlendMode("add")
		Painter.setOpacity(alpha)
		frame:draw(0, y)
		Painter.setOpacity(1)
		love.graphics.setBlendMode("alpha")
	end
end

return BackButton
