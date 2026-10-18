local View = require("gui.View")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")

local Resources = require("osu_ui_reborn.Resources")

local BORDER = 2
local MAX_VISIBLE_ROWS = 14
local TEXT_X = 6

---@class osu_ui_reborn.views.ComboBox.Option
---@field label string
---@field value any

---@class osu_ui_reborn.views.ComboBox.Row : gui.View
---@field combo osu_ui_reborn.views.ComboBox
---@field option osu_ui_reborn.views.ComboBox.Option?
---@field hover gui.anim.TweenValue
local Row = View + {}

---@param combo osu_ui_reborn.views.ComboBox
function Row:new(combo)
	View.new(self)
	self.combo = combo
	self.handles_mouse_input = true
	self.hover = TweenValue({duration = 0.12, easing = "outQuad"})
end

---@param dt number
function Row:update(dt)
	self.hover:set(self.mouse_over and 1 or 0)
	self.hover:update(dt)
end

---@param e gui.MouseClickEvent
function Row:onMouseClick(e)
	if e.button ~= 1 or not self.option then return end
	self.combo:choose(self.option)
	return true
end

---@param e gui.MouseDownEvent
function Row:onMouseDown(e)
	return true
end

function Row:draw()
	if not self.option then return end
	local combo = self.combo
	local hover = self.hover:get()
	local color = combo.hover_color
	Painter.setColorRgb(color[1] * hover, color[2] * hover, color[3] * hover, 0.95)
	Resources.sprites.pixel:draw(0, 0, 0, self.width, self.height)
	Painter.setColorRgb(1, 1, 1)
	love.graphics.printf(self.option.label, combo.font, TEXT_X, (self.height - combo.font:getHeight()) / 2,
		self.width - TEXT_X * 2, "left")
end

---A drop-down list: a closed box showing the current text and a popup of
---options below it.
---@class osu_ui_reborn.views.ComboBox : gui.View
---@operator call: osu_ui_reborn.views.ComboBox
---@field font love.Font
---@field text string
---@field options osu_ui_reborn.views.ComboBox.Option[]
---@field border_color gui.Color
---@field hover_color gui.Color
---@field on_select fun(option: osu_ui_reborn.views.ComboBox.Option)
---@field popup gui.View
---@field rows osu_ui_reborn.views.ComboBox.Row[]
---@field open boolean
---@field first_row integer
---@field hover gui.anim.TweenValue
---@field was_down boolean
---@field flat boolean Draw only the right-aligned text, without a box.
local ComboBox = View + {}

---@param font love.Font
---@param border_color gui.Color
---@param hover_color gui.Color
---@param on_select fun(option: osu_ui_reborn.views.ComboBox.Option)
function ComboBox:new(font, border_color, hover_color, on_select)
	View.new(self)
	self.font = font
	self.border_color = border_color
	self.hover_color = hover_color
	self.on_select = on_select
	self.text = ""
	self.options = {}
	self.open = false
	self.first_row = 1
	self.was_down = false
	self.flat = false
	self.handles_mouse_input = true
	self.hover = TweenValue({duration = 0.12, easing = "outQuad"})

	self.popup = self:add(View())
	self.popup:setVisible(false)
	self.rows = {}
	for i = 1, MAX_VISIBLE_ROWS do
		self.rows[i] = self.popup:add(Row(self))
	end
end

---@param flat boolean
---@return osu_ui_reborn.views.ComboBox
function ComboBox:setFlat(flat)
	self.flat = flat
	return self
end

---@param width number
---@param height number
---@return osu_ui_reborn.views.ComboBox
function ComboBox:setBoxSize(width, height)
	self:setSize(width, height)
	self.popup:anchorFixed(0, height + 1, width, 0)
	self:layoutRows()
	return self
end

---@private
function ComboBox:layoutRows()
	local height = self:getAuthoredHeight()
	local width = self:getAuthoredWidth()
	for i, row in ipairs(self.rows) do
		row:anchorFixed(0, (i - 1) * height, width, height)
	end
end

---@param options osu_ui_reborn.views.ComboBox.Option[]
---@param selected any? Value whose label becomes the shown text.
function ComboBox:setOptions(options, selected)
	self.options = options
	self.first_row = 1
	self:setSelected(selected)
	self:refreshRows()
end

---@param value any
function ComboBox:setSelected(value)
	for _, option in ipairs(self.options) do
		if option.value == value then
			self.text = option.label
			return
		end
	end
end

---@param text string
function ComboBox:setText(text)
	self.text = text
end

---@private
function ComboBox:refreshRows()
	local max_first = math.max(1, #self.options - MAX_VISIBLE_ROWS + 1)
	self.first_row = math.min(math.max(self.first_row, 1), max_first)
	for i, row in ipairs(self.rows) do
		row.option = self.options[self.first_row + i - 1]
		row:setVisible(row.option ~= nil)
	end
end

---@param option osu_ui_reborn.views.ComboBox.Option
function ComboBox:choose(option)
	self.text = option.label
	self:close()
	self.on_select(option)
end

function ComboBox:openList()
	if #self.options == 0 then return end
	self.open = true
	self:refreshRows()
	self.popup:setVisible(true)
end

function ComboBox:close()
	self.open = false
	self.popup:setVisible(false)
end

function ComboBox:toggle()
	if self.open then self:close() else self:openList() end
end

---@param e gui.MouseClickEvent
function ComboBox:onMouseClick(e)
	if e.button ~= 1 then return end
	self:toggle()
	return true
end

---@param e gui.MouseDownEvent
function ComboBox:onMouseDown(e)
	return e.button == 1
end

---@param e gui.ScrollEvent
function ComboBox:onScroll(e)
	if not self.open then return end
	self.first_row = self.first_row - e.direction_y
	self:refreshRows()
	return true
end

---@param dt number
function ComboBox:update(dt)
	self.hover:set((self.mouse_over or self.open) and 1 or 0)
	self.hover:update(dt)

	local down = love.mouse.isDown(1)
	if self.open and down and not self.was_down then
		local mouse_x, mouse_y = love.mouse.getPosition()
		if not self:isMouseOver(mouse_x, mouse_y) and not self.popup:isMouseOver(mouse_x, mouse_y)
			and not self:isPopupPointerOver(mouse_x, mouse_y)
		then
			self:close()
		end
	end
	self.was_down = down
end

---@private
---@param x number
---@param y number
---@return boolean
function ComboBox:isPopupPointerOver(x, y)
	for _, row in ipairs(self.rows) do
		if row.option and row:isMouseOver(x, y) then
			return true
		end
	end
	return false
end

function ComboBox:draw()
	local hover = self.hover:get()
	if self.flat then
		Painter.setColorRgb(1, 1, 1, 0.5 + 0.3 * hover)
		love.graphics.printf(self.text, self.font, 0, (self.height - self.font:getHeight()) / 2, self.width, "right")
		return
	end
	local color = self.hover_color
	Painter.setColorRgb(color[1] * hover, color[2] * hover, color[3] * hover, 1)
	Resources.sprites.pixel:draw(0, 0, 0, self.width, self.height)

	Painter.setColorTable(self.border_color)
	local border = BORDER
	local sprite = Resources.sprites.pixel
	sprite:draw(0, 0, 0, self.width, border)
	sprite:draw(0, self.height - border, 0, self.width, border)
	sprite:draw(0, 0, 0, border, self.height)
	sprite:draw(self.width - border, 0, 0, border, self.height)

	Painter.setColorRgb(1, 1, 1)
	love.graphics.printf(self.text, self.font, TEXT_X, (self.height - self.font:getHeight()) / 2,
		self.width - TEXT_X - 24, "left")
	local arrow = Resources.sprites["dropdown-arrow"]
	local aw, ah = arrow:getDimensions()
	arrow:draw(self.width - aw - 6, (self.height - ah) / 2)
end

return ComboBox
