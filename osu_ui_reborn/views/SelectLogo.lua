local View = require("gui.View")
local Painter = require("gui.Painter")
local Easing = require("gui.anim.Easing")

local Resources = require("osu_ui_reborn.Resources")

local SCALE = 0.4
local HOVER_SCALE = 0.47
local DECAY = 0.69
local FRAME_TIME = 1 / 60
local PULSE_ALPHA = 0.3
local ease_out_quad = Easing.resolve("OutQuad")

---The small logo in the bottom right corner; clicking it starts the Chart.
---@class osu_ui_reborn.views.SelectLogo : gui.View
---@operator call: osu_ui_reborn.views.SelectLogo
---@field on_click fun()
---@field get_beat_phase fun(): number?
---@field scale number
---@field pulse_phase number
local SelectLogo = View + {}

---@param on_click fun()
---@param get_beat_phase fun(): number?
function SelectLogo:new(on_click, get_beat_phase)
	View.new(self)
	self.on_click = on_click
	self.get_beat_phase = get_beat_phase
	self.scale = SCALE
	self.pulse_phase = 0
	self.handles_mouse_input = true
	local width, height = Resources.sprites.logo:getDimensions()
	self:setSize(width, height)
	self:setPivot(0.5, 0.5)
	self:setScale(SCALE, SCALE)
end

---@param mouse_x number
---@param mouse_y number
---@return boolean
function SelectLogo:isMouseOver(mouse_x, mouse_y)
	local x, y = self.world_transform:inverseTransformPoint(mouse_x, mouse_y)
	local dx = x - self.width / 2
	local dy = y - self.height / 2
	return dx * dx + dy * dy <= (self.width / 2) ^ 2
end

---@param e gui.MouseDownEvent
function SelectLogo:onMouseDown(e)
	return e.button == 1
end

---@param e gui.MouseClickEvent
function SelectLogo:onMouseClick(e)
	if e.button ~= 1 then return end
	self.on_click()
	return true
end

---@param dt number
function SelectLogo:update(dt)
	local destination = self.mouse_over and HOVER_SCALE or SCALE
	local difference = (destination - self.scale) * DECAY ^ (dt / FRAME_TIME)
	self.scale = destination - difference
	self:setScale(self.scale, self.scale)

	local phase = self.get_beat_phase()
	if phase then
		self.pulse_phase = phase % 1
	else
		self.pulse_phase = (self.pulse_phase + dt) % 1
	end
end

function SelectLogo:draw()
	local logo = Resources.sprites.logo
	Painter.setColorRgb(1, 1, 1)
	logo:draw()

	local progress = ease_out_quad(self.pulse_phase)
	local alpha = PULSE_ALPHA * (1 - progress)
	if alpha > 0.001 then
		-- Beat pulse: a translucent copy grows and fades over the logo.
		local scale = 1 + 0.08 * progress + 0.05
		love.graphics.push("transform")
		love.graphics.translate(self.width / 2, self.height / 2)
		love.graphics.scale(scale, scale)
		love.graphics.translate(-self.width / 2, -self.height / 2)
		Painter.setColorRgb(1, 1, 1, alpha)
		logo:draw()
		love.graphics.pop()
	end
end

return SelectLogo
