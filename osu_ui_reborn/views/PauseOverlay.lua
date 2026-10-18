local View = require("gui.View")

local ImageButton = require("osu_ui_reborn.views.ImageButton")
local MouseBlocker = require("osu_ui_reborn.views.MouseBlocker")
local Rectangle = require("osu_ui_reborn.views.Rectangle")
local Resources = require("osu_ui_reborn.Resources")

-- The legacy osu_ui pause screen: osu!stable's buttons at 140, 250 and 360 of 480, times 1.6.
local BUTTON_Y = {224, 400, 576}

---osu!'s pause screen: a blue tint and continue, retry and back. The game decides when it shows:
---the gameplay screen sets how far it is revealed.
---@class osu_ui_reborn.views.PauseOverlay : gui.View
---@operator call: osu_ui_reborn.views.PauseOverlay
---@field buttons osu_ui_reborn.views.ImageButton[]
---@field cursor integer? Button chosen with the arrow keys.
local PauseOverlay = View + {}

---@param on_continue fun()
---@param on_retry fun()
---@param on_back fun()
function PauseOverlay:new(on_continue, on_retry, on_back)
	View.new(self)
	self:add(Rectangle({0.05, 0.05, 0.8, 0.2})):anchorFill(0, 0, 0, 0)
	self:add(MouseBlocker()):anchorFill(0, 0, 0, 0)
	self.buttons = {}
	for i, item in ipairs({
		{"pause-continue", on_continue},
		{"pause-retry", on_retry},
		{"pause-back", on_back},
	}) do
		local button = self:add(ImageButton(Resources.sprites[item[1]], item[2], {hover_scale = 0.1}))
		button:setAlignment(0.5, 0):setPivot(0.5, 0.5):addPosition(0, BUTTON_Y[i])
		self.buttons[i] = button
	end
	self:setOpacity(0)
	self:setEnabled(false)
end

---@param reveal number 0 hidden, 1 shown and clickable.
function PauseOverlay:setReveal(reveal)
	self:setOpacity(reveal)
	local enabled = reveal >= 1
	if enabled ~= self.enabled then
		self:setEnabled(enabled)
		love.mouse.setVisible(enabled)
		if not enabled then self:select(nil) end
	end
end

---@param index integer?
function PauseOverlay:select(index)
	self.cursor = index
	for i, button in ipairs(self.buttons) do
		button.selected = i == index
	end
end

---Arrow keys choose a button and Enter presses it.
---@param key string
---@return boolean handled
function PauseOverlay:keyPressed(key)
	if not self.enabled then return false end
	if key == "up" or key == "down" then
		local offset = key == "up" and -1 or 1
		self:select(math.min(math.max((self.cursor or (offset > 0 and 0 or 4)) + offset, 1), #self.buttons))
		return true
	elseif (key == "return" or key == "kpenter") and self.cursor then
		self.buttons[self.cursor].on_click()
		return true
	end
	return false
end

return PauseOverlay
