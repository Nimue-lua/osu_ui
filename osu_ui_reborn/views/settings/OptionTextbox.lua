local View = require("gui.View")
local Painter = require("gui.Painter")
local TextboxModel = require("ui.helpers.TextboxModel")
local utf8 = require("utf8")
local utf8validate = require("utf8validate")

local Resources = require("osu_ui_reborn.Resources")

local HEIGHT = 66
local LABEL_X = 2
local LABEL_Y = 12
local BOX_Y = 41
local BOX_WIDTH = 380
local BOX_HEIGHT = 20
local TEXT_X = 2

---@type gui.ModifierKeys
local NO_MODIFIERS = {control = false, shift = false, alt = false, super = false}

---A label above a text field. Clicking the field gives it the keyboard; Enter, Escape or a click
---elsewhere takes it away.
---@class osu_ui_reborn.views.settings.OptionTextbox : gui.View
---@operator call: osu_ui_reborn.views.settings.OptionTextbox
---@field element osu_ui_reborn.SettingsSections.Element
---@field label_font osu_ui_reborn.Font
---@field font osu_ui_reborn.Font
---@field model ui.helpers.TextboxModel
---@field was_down boolean
local OptionTextbox = View + {}

---@param element osu_ui_reborn.SettingsSections.Element
---@param width number
function OptionTextbox:new(element, width)
	View.new(self)
	self.element = element
	self.label_font = Resources.getFont(16)
	self.font = Resources.getFont(17)
	self.model = TextboxModel()
	self.model:setText(element.value)
	self.was_down = false
	self.handles_mouse_input = true
	self:setSize(width, HEIGHT)
end

function OptionTextbox:blur()
	if self.focused and self.screen and self.screen.inputs then
		self.screen.inputs:setKeyboardFocus(nil, NO_MODIFIERS)
	end
end

---@param e gui.MouseClickEvent
function OptionTextbox:onMouseClick(e)
	if e.button ~= 1 or not self.screen or not self.screen.inputs then return end
	self.screen.inputs:setKeyboardFocus(self, {
		control = e.control_pressed,
		shift = e.shift_pressed,
		alt = e.alt_pressed,
		super = e.super_pressed,
	})
	return true
end

---@private
function OptionTextbox:changed()
	self.element.value = self.model:getText()
end

---@param e gui.TextInputEvent
function OptionTextbox:onTextInput(e)
	if not self.focused then return end
	if self.model:insert(e.text or "") then self:changed() end
	return true
end

---@param e gui.KeyDownEvent
function OptionTextbox:onKeyDown(e)
	if not self.focused then return end
	local key = e.key
	local model = self.model
	if key == "escape" or key == "return" or key == "kpenter" or key == "tab" then
		self:blur()
	elseif key == "backspace" then
		if model:backspace() then self:changed() end
	elseif key == "delete" then
		if model:delete() then self:changed() end
	elseif key == "left" then
		model:moveLeft()
	elseif key == "right" then
		model:moveRight()
	elseif key == "home" then
		model:moveToStart()
	elseif key == "end" then
		model:moveToEnd()
	elseif key == "v" and e.control_pressed then
		if model:insert(utf8validate(love.system.getClipboardText())) then self:changed() end
	end
	-- Typing must not reach the panel's search.
	return true
end

---@param dt number
function OptionTextbox:update(dt)
	local down = love.mouse.isDown(1)
	if self.focused and down and not self.was_down and not self:isPointerOver(love.mouse.getPosition()) then
		self:blur()
	end
	self.was_down = down
end

---@param text string
---@return string
function OptionTextbox:getDisplayText(text)
	return self.element.password and ("*"):rep(utf8.len(text) or #text) or text
end

function OptionTextbox:draw()
	Painter.setColorRgb(1, 1, 1)
	self.label_font:print(self.element.label, LABEL_X, LABEL_Y)

	local focused = self.focused
	Painter.setColorRgb(0.15, 0.15, 0.15, focused and 1 or 0.5)
	Resources.sprites.pixel:draw(0, BOX_Y, 0, BOX_WIDTH, BOX_HEIGHT)
	local border = focused and 1 or 0.7
	Painter.setColorRgb(border, border, border, 1)
	Painter.rectangleLineFixed(0, BOX_Y, BOX_WIDTH, BOX_HEIGHT, 1)

	local text = self:getDisplayText(self.model:getText())
	local font = self.font
	-- Long text scrolls left so its end stays visible.
	local x = math.min(TEXT_X, BOX_WIDTH - TEXT_X - font:getWidth(text))
	local y = BOX_Y + (BOX_HEIGHT - font:getHeight()) / 2
	local sx, sy, sw, sh = Painter.addScissor(0, BOX_Y, BOX_WIDTH, BOX_HEIGHT)
	Painter.setColorRgb(1, 1, 1)
	font:print(text, x, y)
	if focused and love.timer.getTime() % 1 < 0.5 then
		local cursor_x = x + font:getWidth(self:getDisplayText((self.model:getSplit())))
		Resources.sprites.pixel:draw(cursor_x, y, 0, 1, font:getHeight())
	end
	Painter.restoreScissor(sx, sy, sw, sh)
end

return OptionTextbox
