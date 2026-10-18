local View = require("gui.View")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")
local Easing = require("gui.anim.Easing")

---@class osu_ui_reborn.views.LogoButton : gui.View
---@operator call: osu_ui_reborn.views.LogoButton
---@field idle gui.Sprite
---@field hover_sprite gui.Sprite
---@field on_click fun()?
---@field hover gui.anim.TweenValue
local LogoButton = View + {}

---@param idle gui.Sprite
---@param hover_sprite gui.Sprite
---@param on_click fun()?
function LogoButton:new(idle, hover_sprite, on_click)
	View.new(self)
	self.idle = idle
	self.hover_sprite = hover_sprite
	self.on_click = on_click
	self:setSize(idle:getDimensions())
	self.handles_mouse_input = true
	self.hover = TweenValue({duration = 0.7, easing = Easing.resolve("OutElastic")})
end

function LogoButton:onHover()
	self.hover:configure({duration = 0.7, easing = Easing.resolve("OutElastic")})
	self.hover:set(1)
end

function LogoButton:onHoverLost()
	self.hover:configure({duration = 0.4, easing = "outCubic"})
	self.hover:set(0)
end

---@param e gui.MouseClickEvent
function LogoButton:onMouseClick(e)
	if e.button ~= 1 then
		return
	end
	if self.on_click then
		self.on_click()
	end
	return true
end

---@param dt number
function LogoButton:update(dt)
	-- Inputs may clear mouse_over directly when an ancestor becomes disabled or
	-- non-present. Reconcile the animation target here rather than relying only
	-- on HoverLost, which is not dispatched during that cleanup.
	local target = self.mouse_over and 1 or 0
	if self.hover.target ~= target then
		if target == 1 then
			self.hover:configure({duration = 0.7, easing = Easing.resolve("OutElastic")})
		else
			self.hover:configure({duration = 0.4, easing = "outCubic"})
		end
		self.hover:set(target)
	end
	self.hover:update(dt)
end

function LogoButton:draw()
	local progress = self.hover:get()
	Painter.setColorRgb(1, 1, 1)
	self.idle:draw(10 + progress * 35, 0)
	local alpha = math.max(0, math.min(1, progress))
	if alpha > 0.001 then
		Painter.setOpacity(alpha)
		self.hover_sprite:draw(10 + progress * 35, 0)
	end
end

return LogoButton
