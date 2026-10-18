local View = require("gui.View")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")

local Resources = require("osu_ui_reborn.Resources")

local SIZE = 64
local LIGHT_WIDTH = 6
local LIGHT_COLOR = {0.92, 0.46, 0.55}
local IDLE_ALPHA = 0.6
-- Sections hidden by the search keep their tab, dimmed, as in osu!.
local UNAVAILABLE_ALPHA = 0.2

---A section icon in the left column. The section in view is lit with a bar on the right.
---@class osu_ui_reborn.views.settings.SettingsTab : gui.View
---@operator call: osu_ui_reborn.views.settings.SettingsTab
---@field icon string
---@field font osu_ui_reborn.Font
---@field on_click fun()
---@field active boolean
---@field available boolean
---@field hover gui.anim.TweenValue
---@field light gui.anim.TweenValue
local SettingsTab = View + {}

SettingsTab.SIZE = SIZE

---@param icon string
---@param on_click fun()
function SettingsTab:new(icon, on_click)
	View.new(self)
	self.icon = icon
	self.font = Resources.getFont(24)
	self.on_click = on_click
	self.active = false
	self.available = true
	self.handles_mouse_input = true
	self.hover = TweenValue({duration = 0.1, easing = "outQuad"})
	self.light = TweenValue({duration = 0.3, easing = "outCubic"})
	self:setSize(SIZE, SIZE)
end

---@param active boolean
function SettingsTab:setActive(active)
	self.active = active
end

---@param available boolean
function SettingsTab:setAvailable(available)
	self.available = available
end

---@param e gui.MouseClickEvent
function SettingsTab:onMouseClick(e)
	if e.button ~= 1 or not self.available then return end
	self.on_click()
	return true
end

---@param dt number
function SettingsTab:update(dt)
	local hover = self.mouse_over and 1 or 0
	if self.hover.target ~= hover then self.hover:set(hover) end
	local light = self.active and 1 or 0
	if self.light.target ~= light then self.light:set(light) end
	self.hover:update(dt)
	self.light:update(dt)
end

function SettingsTab:draw()
	local alpha = UNAVAILABLE_ALPHA
	if self.available then
		alpha = IDLE_ALPHA + (1 - IDLE_ALPHA) * math.max(self.hover:get(), self.light:get())
	end
	Painter.setColorRgb(1, 1, 1, alpha)
	self.font:printf(self.icon, 0, (SIZE - self.font:getHeight()) / 2, SIZE, "center")

	Painter.setColorRgb(LIGHT_COLOR[1], LIGHT_COLOR[2], LIGHT_COLOR[3], self.light:get())
	Resources.sprites.pixel:draw(SIZE - LIGHT_WIDTH, 0, 0, LIGHT_WIDTH, SIZE)
end

return SettingsTab
