local Image = require("ui.views.Image")
local Easing = require("gui.anim.Easing")
local TweenValue = require("gui.anim.TweenValue")

local Resources = require("osu_ui_reborn.Resources")

local HOVER_COLOR = {1, 179 / 255, 59 / 255, 1}
local HOVER_SCALE = 1.15

---@class osu_ui_reborn.views.Copyright : ui.views.Image
---@operator call: osu_ui_reborn.views.Copyright
---@field hover gui.anim.TweenValue
local Copyright = Image + {}

function Copyright:new()
	Image.new(self, Resources.sprites.copyright, "fit")
	local width, height = Resources.sprites.copyright:getDimensions()
	self:setSize(width, height)
	self:setPivot(0, 1)
	self.handles_mouse_input = true
	self.hover = TweenValue({duration = 1, easing = Easing.resolve("OutElastic")})
end

function Copyright:onHover()
	self.hover:configure({duration = 1, easing = Easing.resolve("OutElastic")})
	self.hover:set(1)
end

function Copyright:onHoverLost()
	self.hover:configure({duration = 0.6, easing = Easing.resolve("OutElastic")})
	self.hover:set(0)
end

---@param e gui.MouseClickEvent
function Copyright:onMouseClick(e)
	if e.button ~= 1 then
		return
	end
	love.system.openURL("https://rizu.su")
	return true
end

---@param dt number
function Copyright:update(dt)
	local progress = self.hover:update(dt)
	local hover = math.max(0, math.min(1, progress))
	local scale = 1 + (HOVER_SCALE - 1) * progress
	self.color = {
		1,
		1 + (HOVER_COLOR[2] - 1) * hover,
		1 + (HOVER_COLOR[3] - 1) * hover,
		1,
	}
	self:setScale(scale, scale)
end

return Copyright
