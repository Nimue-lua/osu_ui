local View = require("gui.View")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")

local Resources = require("osu_ui_reborn.Resources")

local ROUNDING = 4
local TEXT_X = 3
local ARROW_RIGHT = 8
local ITEM_TEXT_X = 15
local ITEM_ARROW_X = 4
local CHEVRON_DOWN = "\u{f078}"
local CHEVRON_RIGHT = "\u{f054}"

local lg = love.graphics

---@class osu_ui_reborn.views.Dropdown.Option
---@field label string
---@field value any

---@class osu_ui_reborn.views.Dropdown.Item : gui.View
---@operator call: osu_ui_reborn.views.Dropdown.Item
---@field dropdown osu_ui_reborn.views.Dropdown
---@field index integer
local Item = View + {}

---@param dropdown osu_ui_reborn.views.Dropdown
---@param index integer
function Item:new(dropdown, index)
	View.new(self)
	self.dropdown = dropdown
	self.index = index
	self.handles_mouse_input = true
end

---@param e gui.MouseDownEvent
function Item:onMouseDown(e)
	return e.button == 1
end

---@param e gui.MouseClickEvent
function Item:onMouseClick(e)
	if e.button ~= 1 then return end
	self.dropdown:choose(self.index)
	return true
end

function Item:draw()
	local dropdown = self.dropdown
	local option = dropdown.options[self.index]
	if not option then return end
	local visibility = dropdown.visibility:get()
	-- Items sit at their open positions for input and slide out from under the box.
	lg.push()
	lg.translate(0, -(1 - visibility) * self.height * self.index)
	Painter.setOpacity(visibility)
	local color = (self.mouse_over and dropdown.open) and dropdown.hover_color or {0, 0, 0}
	Painter.setColorRgb(color[1], color[2], color[3])
	lg.rectangle("fill", 0, 0, self.width, self.height, ROUNDING, ROUNDING)
	local arrow = dropdown.item_arrow_font
	Painter.setColorRgb(0, 0, 0)
	arrow:print(CHEVRON_RIGHT, ITEM_ARROW_X, (self.height - arrow:getHeight()) / 2)
	Painter.setColorRgb(1, 1, 1)
	dropdown.font:print(option.label, ITEM_TEXT_X, (self.height - dropdown.font:getHeight()) / 2)
	Painter.setOpacity(1)
	lg.pop()
end

---The legacy osu_ui combo: a rounded box with a chevron, whose list of every option slides out from
---under it. The view is the box; the list hangs below it.
---@class osu_ui_reborn.views.Dropdown : gui.View
---@operator call: osu_ui_reborn.views.Dropdown
---@field font osu_ui_reborn.Font
---@field arrow_font osu_ui_reborn.Font
---@field item_arrow_font osu_ui_reborn.Font
---@field border_color gui.Color
---@field hover_color gui.Color
---@field on_select fun(option: osu_ui_reborn.views.Dropdown.Option)
---@field options osu_ui_reborn.views.Dropdown.Option[]
---@field text string
---@field items osu_ui_reborn.views.Dropdown.Item[]
---@field face gui.View Draws the box above the items.
---@field open boolean
---@field visibility gui.anim.TweenValue
---@field hover gui.anim.TweenValue
---@field was_down boolean
local Dropdown = View + {}

---@param font osu_ui_reborn.Font
---@param border_color gui.Color
---@param hover_color gui.Color
---@param on_select fun(option: osu_ui_reborn.views.Dropdown.Option)
function Dropdown:new(font, border_color, hover_color, on_select)
	View.new(self)
	self.font = font
	self.arrow_font = Resources.getIconFont(18)
	self.item_arrow_font = Resources.getIconFont(15)
	self.border_color = border_color
	self.hover_color = hover_color
	self.on_select = on_select
	self.options = {}
	self.text = ""
	self.items = {}
	self.open = false
	self.was_down = false
	self.visibility = TweenValue({duration = 0.35, easing = "outCubic"})
	self.hover = TweenValue({duration = 0.12, easing = "outQuad"})
	self.handles_mouse_input = true
	self.face = self:add(View())
	self.face:anchorFill(0, 0, 0, 0)
	self.face:setDraw(function() self:drawBox() end)
end

---The legacy combo's box is two thirds of the height it is given, plus its border.
---@param height number Height the legacy layout gives the combo.
---@return number
function Dropdown.boxHeight(height)
	return math.floor(height / 1.5) + 4
end

---@param width number
---@param height number Height of the box and of each item.
---@return osu_ui_reborn.views.Dropdown
function Dropdown:setBoxSize(width, height)
	self:setSize(width, height)
	self:layoutItems()
	return self
end

---@private
function Dropdown:layoutItems()
	local width, height = self:getAuthoredWidth(), self:getAuthoredHeight()
	for i, item in ipairs(self.items) do
		item:anchorFixed(0, height * i, width, height)
	end
end

---@param options osu_ui_reborn.views.Dropdown.Option[]
---@param selected any? Value whose label becomes the shown text.
function Dropdown:setOptions(options, selected)
	self.options = options
	for i = #self.items + 1, #options do
		-- Before the face, so the items slide out from under the box.
		self.items[i] = self:insert(#self.children, Item(self, i))
	end
	for i, item in ipairs(self.items) do
		item:setVisible(self.open and i <= #options)
	end
	self:layoutItems()
	self:setSelected(selected)
end

---@param value any
function Dropdown:setSelected(value)
	for _, option in ipairs(self.options) do
		if option.value == value then
			self.text = option.label
			return
		end
	end
end

---@param index integer
function Dropdown:choose(index)
	local option = self.options[index]
	self.text = option.label
	self:close()
	self.on_select(option)
end

---Height of the open list below the box.
---@return number
function Dropdown:getListHeight()
	return self.height * #self.options
end

function Dropdown:openList()
	if #self.options == 0 then return end
	self.open = true
	self.visibility:set(1)
	for i, item in ipairs(self.items) do
		item:setVisible(i <= #self.options)
	end
end

function Dropdown:close()
	self.open = false
	self.visibility:set(0)
end

function Dropdown:toggle()
	if self.open then self:close() else self:openList() end
end

---@param x number
---@param y number
---@return boolean
function Dropdown:isPointerOverList(x, y)
	for i, item in ipairs(self.items) do
		if i <= #self.options and item:isPointerOver(x, y) then
			return true
		end
	end
	return false
end

---@param e gui.MouseDownEvent
function Dropdown:onMouseDown(e)
	return e.button == 1
end

---@param e gui.MouseClickEvent
function Dropdown:onMouseClick(e)
	if e.button ~= 1 then return end
	self:toggle()
	return true
end

---@param dt number
function Dropdown:update(dt)
	local hover = self.mouse_over and 1 or 0
	if self.hover.target ~= hover then self.hover:set(hover) end
	self.hover:update(dt)
	self.visibility:update(dt)
	if not self.open and self.visibility:get() == 0 and self.items[1] and self.items[1].visible then
		for _, item in ipairs(self.items) do
			item:setVisible(false)
		end
	end

	-- A press anywhere else closes the list.
	local down = love.mouse.isDown(1)
	if self.open and down and not self.was_down then
		local mouse_x, mouse_y = love.mouse.getPosition()
		if not self:isPointerOver(mouse_x, mouse_y) and not self:isPointerOverList(mouse_x, mouse_y) then
			self:close()
		end
	end
	self.was_down = down
end

---Draws in the face's space, which is the box.
---@private
function Dropdown:drawBox()
	local width, height = self.width, self.height
	local hover = self.hover:get()
	local color = self.hover_color
	Painter.setColorRgb(color[1] * hover, color[2] * hover, color[3] * hover)
	lg.rectangle("fill", 0, 0, width, height, ROUNDING, ROUNDING)
	Painter.setColorTable(self.border_color)
	local line_width = lg.getLineWidth()
	lg.setLineWidth(1)
	lg.rectangle("line", 0, 0, width, height, ROUNDING, ROUNDING)
	lg.setLineWidth(line_width)

	local font = self.font
	Painter.setColorRgb(1, 1, 1)
	font:print(self.text, TEXT_X, (height - font:getHeight()) / 2)
	local arrow = self.arrow_font
	arrow:printf(CHEVRON_DOWN, 0, (height - arrow:getHeight()) / 2, width - ARROW_RIGHT, "right")
end

return Dropdown
