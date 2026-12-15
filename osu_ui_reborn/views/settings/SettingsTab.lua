local View = require("gui.View")
local Painter = require("gui.Painter")

local Resources = require("osu_ui_reborn.Resources")

local SIZE = 64
local LIGHT_WIDTH = 6
local LIGHT_COLOR = {0.92, 0.46, 0.55}
local IDLE_ALPHA = 0.6
-- Alpha change per second, as the legacy osu_ui tabs.
local FADE_SPEED = 5

---A section icon in the left column. The section in view is lit with a bar on the right.
---@class osu_ui_reborn.views.settings.SettingsTab : gui.View
---@operator call: osu_ui_reborn.views.settings.SettingsTab
---@field icon string
---@field font osu_ui_reborn.Font
---@field on_click fun()
---@field active boolean
---@field icon_alpha number
---@field light_alpha number
local SettingsTab = View + {}

SettingsTab.SIZE = SIZE

---@param icon string
---@param on_click fun()
function SettingsTab:new(icon, on_click)
	View.new(self)
	self.icon = icon
	self.font = Resources.getIconFont(24)
	self.on_click = on_click
	self.active = false
	self.icon_alpha = IDLE_ALPHA
	self.light_alpha = 0
	self.handles_mouse_input = true
	self:setSize(SIZE, SIZE)
end

---@param active boolean
function SettingsTab:setActive(active)
	self.active = active
end

---@param e gui.MouseClickEvent
function SettingsTab:onMouseClick(e)
	if e.button ~= 1 then return end
	self.on_click()
	return true
end

---@param dt number
function SettingsTab:update(dt)
	local step = dt * FADE_SPEED
	if self.active then
		self.icon_alpha = math.min(1, self.icon_alpha + step)
		self.light_alpha = math.min(1, self.light_alpha + step)
	else
		self.icon_alpha = math.max(IDLE_ALPHA, self.icon_alpha - step)
		self.light_alpha = math.max(0, self.light_alpha - step)
	end
end

function SettingsTab:draw()
	Painter.setColorRgb(1, 1, 1, self.mouse_over and 1 or self.icon_alpha)
	self.font:printf(self.icon, 0, (SIZE - self.font:getHeight()) / 2, SIZE, "center")

	Painter.setColorRgb(LIGHT_COLOR[1], LIGHT_COLOR[2], LIGHT_COLOR[3], self.light_alpha)
	Resources.sprites.pixel:draw(SIZE - LIGHT_WIDTH, 0, 0, LIGHT_WIDTH, SIZE)
end

return SettingsTab
