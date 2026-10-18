local View = require("gui.View")
local TweenValue = require("gui.anim.TweenValue")

local Rectangle = require("osu_ui_reborn.views.Rectangle")

local TABS_WIDTH = 64
local PANEL_WIDTH = 438
local WIDTH = TABS_WIDTH + PANEL_WIDTH

---@class osu_ui_reborn.views.SettingsOverlay : gui.View
---@operator call: osu_ui_reborn.views.SettingsOverlay
---@field reveal gui.anim.TweenValue
---@field open boolean
local SettingsOverlay = View + {}

function SettingsOverlay:new()
	View.new(self)
	self:anchorFixed(0, 0, WIDTH, 0):fillHeight(0, 0)
	self:setPivot(0, 0)
	self:setScale(0, 1)
	self:setEnabled(false)
	self.handles_mouse_input = true
	self.handles_keyboard_input = true
	self.keyboard_input_fallback = true
	self.open = false
	self.reveal = TweenValue({duration = 0.5, easing = "outQuad"})

	self:add(Rectangle({0, 0, 0, 1})):anchorFixed(0, 0, TABS_WIDTH, 0):fillHeight(0, 0)
	self:add(Rectangle({0, 0, 0, 0.6})):anchorFixed(TABS_WIDTH, 0, PANEL_WIDTH, 0):fillHeight(0, 0)
end

function SettingsOverlay:show()
	self.open = true
	self:setEnabled(true)
	self.reveal:set(1)
end

function SettingsOverlay:hide()
	self.open = false
	self.reveal:set(0)
end

function SettingsOverlay:onMouseDown()
	return true
end

function SettingsOverlay:onMouseUp()
	return true
end

function SettingsOverlay:onScroll()
	return true
end

---@param e gui.MouseClickEvent
function SettingsOverlay:onMouseClick(e)
	if e.button == 1 then
		return true
	end
end

---@param e gui.KeyDownEvent
function SettingsOverlay:onKeyDown(e)
	if self.open and e.key == "escape" then
		self:hide()
		return true
	end
end

---@param dt number
function SettingsOverlay:update(dt)
	local reveal = self.reveal:update(dt)
	self:setScale(reveal, 1)
	if not self.open and not self.reveal:isAnimating() then
		self:setEnabled(false)
	end
end

return SettingsOverlay
