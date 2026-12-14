local View = require("gui.View")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")

local Resources = require("osu_ui_reborn.Resources")

local HEIGHT = 37
local RADIUS = 8
local LABEL_GAP = 10
local COLOR = {0.89, 0.47, 0.56}

---A label followed by a track with a ring for the thumb. The value shows in the tooltip.
---@class osu_ui_reborn.views.settings.OptionSlider : gui.View
---@operator call: osu_ui_reborn.views.settings.OptionSlider
---@field element osu_ui_reborn.SettingsSections.Element
---@field font osu_ui_reborn.Font
---@field track_x number
---@field track_width number
---@field thumb gui.anim.TweenValue Drawn position of the thumb, 0 to 1; it glides to the value.
local OptionSlider = View + {}

---@param element osu_ui_reborn.SettingsSections.Element
---@param width number
function OptionSlider:new(element, width)
	View.new(self)
	assert(element.max > element.min, "slider max must be greater than min")
	assert(element.step > 0, "slider step must be positive")
	self.element = element
	self.font = Resources.getFont(16)
	self.track_x = self.font:getWidth(element.label) + LABEL_GAP
	-- The track ends where the dropdown boxes do.
	self.track_width = math.max(RADIUS * 2, width - self.track_x)
	self.thumb = TweenValue({duration = 0.1, easing = "outQuad"})
	self.thumb:snap(self:getProgress())
	self.handles_mouse_input = true
	self.drag_axis = "horizontal"
	self:setSize(width, HEIGHT)
end

---@param value number
function OptionSlider:setValue(value)
	local element = self.element
	value = element.min + math.floor((value - element.min) / element.step + 0.5) * element.step
	element.value = math.min(math.max(value, element.min), element.max)
	if element.set then element.set(element.value) end
end

---Moves the value by one step, for the arrow keys.
---@param direction integer
function OptionSlider:nudge(direction)
	self:setValue(self.element.value + direction * self.element.step)
end

---@return number
function OptionSlider:getProgress()
	local element = self.element
	return (element.value - element.min) / (element.max - element.min)
end

---Shown only over the track, as in the legacy osu_ui.
---@return string?
function OptionSlider:getTooltip()
	if self:getLocalX(love.mouse.getPosition()) < self.track_x - RADIUS then return end
	local format = self.element.format
	return format and format(self.element.value) or ("%g"):format(self.element.value)
end

---@param screen_x number
---@param screen_y number
---@return number
function OptionSlider:getLocalX(screen_x, screen_y)
	return (self.world_transform:inverseTransformPoint(screen_x, screen_y))
end

---@param x number Local x.
function OptionSlider:setValueAt(x)
	local element = self.element
	local travel = self.track_width - RADIUS * 2
	local p = math.min(math.max((x - self.track_x - RADIUS) / travel, 0), 1)
	self:setValue(element.min + p * (element.max - element.min))
end

---@param e gui.MouseEvent
---@return boolean
function OptionSlider:isOnTrack(e)
	return e.button == 1 and self:getLocalX(e.x, e.y) >= self.track_x - RADIUS
end

---@param e gui.MouseClickEvent
function OptionSlider:onMouseClick(e)
	if not self:isOnTrack(e) then return end
	self:setValueAt(self:getLocalX(e.x, e.y))
	return true
end

---@param e gui.DragStartEvent
function OptionSlider:onDragStart(e)
	if not self:isOnTrack(e) then return end
	self:setValueAt(self:getLocalX(e.x, e.y))
	return true
end

---@param e gui.DragEvent
function OptionSlider:onDrag(e)
	if e.button ~= 1 then return end
	self:setValueAt(self:getLocalX(e.x, e.y))
	return true
end

---@param dt number
function OptionSlider:update(dt)
	local progress = self:getProgress()
	if self.thumb.target ~= progress then self.thumb:set(progress) end
	self.thumb:update(dt)
end

function OptionSlider:draw()
	local element = self.element
	Painter.setColorRgb(1, 1, 1)
	self.font:print(element.label, 0, (HEIGHT - self.font:getHeight()) / 2)

	local x = self.track_x + RADIUS + (self.track_width - RADIUS * 2) * self.thumb:get()
	local y = HEIGHT / 2
	local pixel = Resources.sprites.pixel
	local track_end = self.track_x + self.track_width
	Painter.setColorRgb(COLOR[1], COLOR[2], COLOR[3], 1)
	-- One unit thick and centred on y, like love.graphics.line.
	pixel:draw(self.track_x, y - 0.5, 0, math.max(0, x - RADIUS - self.track_x), 1)
	local line_width = love.graphics.getLineWidth()
	love.graphics.setLineWidth(1)
	love.graphics.circle("line", x, y, RADIUS)
	love.graphics.setLineWidth(line_width)
	Painter.setColorRgb(COLOR[1], COLOR[2], COLOR[3], 0.6)
	pixel:draw(x + RADIUS, y - 0.5, 0, math.max(0, track_end - x - RADIUS), 1)
end

return OptionSlider
