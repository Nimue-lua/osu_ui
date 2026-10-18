local View = require("gui.View")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")

---A button drawn as an idle sprite with a hover sprite faded in over it.
---@class osu_ui_reborn.views.SpriteButton : gui.View
---@operator call: osu_ui_reborn.views.SpriteButton
---@field idle gui.Sprite
---@field hover_sprite gui.Sprite
---@field on_click fun()?
---@field hover gui.anim.TweenValue
local SpriteButton = View + {}

---@param idle gui.Sprite
---@param hover_sprite gui.Sprite
---@param on_click fun()?
function SpriteButton:new(idle, hover_sprite, on_click)
	View.new(self)
	self.idle = idle
	self.hover_sprite = hover_sprite
	self.on_click = on_click
	self.handles_mouse_input = true
	self.hover = TweenValue({duration = 0.15, easing = "outQuad"})
	self:setSize(idle:getDimensions())
end

function SpriteButton:onHover()
	self.hover:set(1)
end

function SpriteButton:onHoverLost()
	self.hover:set(0)
end

---@param e gui.MouseClickEvent
function SpriteButton:onMouseClick(e)
	if e.button ~= 1 then return end
	if self.on_click then self.on_click() end
	return true
end

---@param dt number
function SpriteButton:update(dt)
	-- HoverLost is not dispatched when an ancestor becomes disabled.
	local target = self.mouse_over and 1 or 0
	if self.hover.target ~= target then
		self.hover:set(target)
	end
	self.hover:update(dt)
end

function SpriteButton:draw()
	Painter.setColorRgb(1, 1, 1)
	self.idle:draw()
	local alpha = math.max(0, math.min(1, self.hover:get()))
	if alpha > 0.001 then
		Painter.setOpacity(alpha)
		self.hover_sprite:draw()
		Painter.setOpacity(1)
	end
end

return SpriteButton
