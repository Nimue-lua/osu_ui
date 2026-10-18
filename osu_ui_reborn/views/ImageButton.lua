local View = require("gui.View")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")

---@class osu_ui_reborn.views.ImageButton.Params
---@field alpha number?
---@field hover_scale number? Grows by this much around its centre while hovered.
---@field hover_lighten number? Brightens by this much while hovered.

---A sprite that is a button, as the legacy osu_ui's ImageButton and pause buttons.
---@class osu_ui_reborn.views.ImageButton : gui.View
---@operator call: osu_ui_reborn.views.ImageButton
---@field sprite gui.AtlasImage
---@field on_click fun()
---@field alpha number
---@field hover_scale number
---@field hover_lighten number
---@field selected boolean Shown as hovered, for keyboard selection.
---@field hover gui.anim.TweenValue
local ImageButton = View + {}

---@param sprite gui.AtlasImage
---@param on_click fun()
---@param params osu_ui_reborn.views.ImageButton.Params?
function ImageButton:new(sprite, on_click, params)
	View.new(self)
	params = params or {}
	self.sprite = sprite
	self.on_click = on_click
	self.alpha = params.alpha or 1
	self.hover_scale = params.hover_scale or 0
	self.hover_lighten = params.hover_lighten or 0
	self.selected = false
	self.handles_mouse_input = true
	self.hover = TweenValue({duration = 0.12, easing = "outQuad"})
	self:setSize(sprite:getDimensions())
end

---@param e gui.MouseClickEvent
function ImageButton:onMouseClick(e)
	if e.button ~= 1 then return end
	self.on_click()
	return true
end

---@param dt number
function ImageButton:update(dt)
	local target = (self.mouse_over or self.selected) and 1 or 0
	if self.hover.target ~= target then
		self.hover:set(target)
	end
	self.hover:update(dt)
end

function ImageButton:draw()
	local p = self.hover:get()
	local light = 1 + p * self.hover_lighten
	Painter.setColorRgb(light, light, light, self.alpha)
	local scale = 1 + p * self.hover_scale
	local w, h = self.width, self.height
	self.sprite:draw(w / 2, h / 2, 0, scale, scale, w / 2, h / 2)
end

return ImageButton
