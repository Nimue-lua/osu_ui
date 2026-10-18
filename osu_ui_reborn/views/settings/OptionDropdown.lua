local View = require("gui.View")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")

local Resources = require("osu_ui_reborn.Resources")

local HEIGHT = 37
-- The legacy combo is two thirds of the row plus its border.
local BOX_HEIGHT = 28
local BOX_Y = 5
local LABEL_GAP = 10
local ROUNDING = 4
local TEXT_X = 3
local ARROW_RIGHT = 8
local ITEM_TEXT_X = 15
local ITEM_ARROW_X = 4
local HOVER_COLOR = {0.72, 0.06, 0.46}
local CHEVRON_DOWN = "\u{f078}"
local CHEVRON_RIGHT = "\u{f054}"

local lg = love.graphics

---@class osu_ui_reborn.views.settings.OptionDropdown.Item : gui.View
---@operator call: osu_ui_reborn.views.settings.OptionDropdown.Item
---@field dropdown osu_ui_reborn.views.settings.OptionDropdown
---@field index integer
local Item = View + {}

---@param dropdown osu_ui_reborn.views.settings.OptionDropdown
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
	local visibility = dropdown.visibility:get()
	-- Items sit at their open positions for input and slide out from under the box.
	lg.push()
	lg.translate(0, -(1 - visibility) * BOX_HEIGHT * self.index)
	Painter.setOpacity(visibility)
	if self.mouse_over and dropdown.open then
		Painter.setColorRgb(HOVER_COLOR[1], HOVER_COLOR[2], HOVER_COLOR[3])
	else
		Painter.setColorRgb(0, 0, 0)
	end
	lg.rectangle("fill", 0, 0, self.width, self.height, ROUNDING, ROUNDING)
	local font = dropdown.font
	local text_y = (self.height - font:getHeight()) / 2
	Painter.setColorRgb(0, 0, 0)
	dropdown.item_arrow_font:print(CHEVRON_RIGHT, ITEM_ARROW_X, (self.height - dropdown.item_arrow_font:getHeight()) / 2)
	Painter.setColorRgb(1, 1, 1)
	font:print(dropdown.element.options[self.index].label, ITEM_TEXT_X, text_y)
	Painter.setOpacity(1)
	lg.pop()
end

---A label followed by the legacy osu_ui combo: a rounded box with a chevron, whose list of every
---option slides out from under it.
---@class osu_ui_reborn.views.settings.OptionDropdown : gui.View
---@operator call: osu_ui_reborn.views.settings.OptionDropdown
---@field element osu_ui_reborn.SettingsSections.Element
---@field font osu_ui_reborn.Font
---@field arrow_font osu_ui_reborn.Font
---@field item_arrow_font osu_ui_reborn.Font
---@field box_x number
---@field box_width number
---@field items osu_ui_reborn.views.settings.OptionDropdown.Item[]
---@field open boolean
---@field visibility gui.anim.TweenValue
---@field hover gui.anim.TweenValue
---@field was_down boolean
local OptionDropdown = View + {}

---@param element osu_ui_reborn.SettingsSections.Element
---@param width number
function OptionDropdown:new(element, width)
	View.new(self)
	self.element = element
	self.font = Resources.getFont(16)
	self.arrow_font = Resources.getFont(18)
	self.item_arrow_font = Resources.getFont(15)
	self.box_x = self.font:getWidth(element.label) + LABEL_GAP
	self.box_width = width - self.box_x
	self.open = false
	self.was_down = false
	self.visibility = TweenValue({duration = 0.35, easing = "outCubic"})
	self.hover = TweenValue({duration = 0.12, easing = "outQuad"})
	self.handles_mouse_input = true
	self:setSize(width, HEIGHT)

	self.items = {}
	for i in ipairs(element.options) do
		local item = self:add(Item(self, i))
		item:anchorFixed(self.box_x, BOX_Y + BOX_HEIGHT * i, self.box_width, BOX_HEIGHT)
		item:setVisible(false)
		self.items[i] = item
	end
	-- After the items, so they slide out from under the box.
	local box = self:add(View())
	box:anchorFixed(self.box_x, BOX_Y, self.box_width, BOX_HEIGHT)
	box:setDraw(function() self:drawBox() end)
end

---Height of the open list below the row.
---@return number
function OptionDropdown:getListHeight()
	return BOX_Y + BOX_HEIGHT * (#self.items + 1) - HEIGHT
end

---@return string
function OptionDropdown:getText()
	for _, option in ipairs(self.element.options) do
		if option.value == self.element.value then
			return option.label
		end
	end
	return tostring(self.element.value)
end

---@param index integer
function OptionDropdown:choose(index)
	self.element.value = self.element.options[index].value
	self:close()
end

function OptionDropdown:openList()
	self.open = true
	self.visibility:set(1)
	for _, item in ipairs(self.items) do
		item:setVisible(true)
	end
end

function OptionDropdown:close()
	self.open = false
	self.visibility:set(0)
end

---@param x number
---@param y number
---@return boolean
function OptionDropdown:isOverBox(x, y)
	local local_x, local_y = self.world_transform:inverseTransformPoint(x, y)
	return local_x >= self.box_x and local_x < self.box_x + self.box_width
		and local_y >= BOX_Y and local_y < BOX_Y + BOX_HEIGHT
end

---@param e gui.MouseDownEvent
function OptionDropdown:onMouseDown(e)
	return e.button == 1 and self:isOverBox(e.x, e.y)
end

---@param e gui.MouseClickEvent
function OptionDropdown:onMouseClick(e)
	if e.button ~= 1 or not self:isOverBox(e.x, e.y) then return end
	if self.open then self:close() else self:openList() end
	return true
end

---@param dt number
function OptionDropdown:update(dt)
	local mouse_x, mouse_y = love.mouse.getPosition()
	local hover = self.mouse_over and self:isOverBox(mouse_x, mouse_y) and 1 or 0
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
	if self.open and down and not self.was_down and not self:isOverBox(mouse_x, mouse_y) then
		local over_item = false
		for _, item in ipairs(self.items) do
			over_item = over_item or item:isPointerOver(mouse_x, mouse_y)
		end
		if not over_item then self:close() end
	end
	self.was_down = down

	-- The open list is drawn and hit first only when this row is the last one in the panel.
	local parent = self.parent
	if self.open and parent and parent.children[#parent.children] ~= self then
		parent:move(self, #parent.children)
	end
end

function OptionDropdown:draw()
	Painter.setColorRgb(1, 1, 1)
	self.font:print(self.element.label, 0, (HEIGHT - self.font:getHeight()) / 2)
end

---Draws in the box's own space.
---@private
function OptionDropdown:drawBox()
	local font = self.font
	local hover = self.hover:get()
	Painter.setColorRgb(HOVER_COLOR[1] * hover, HOVER_COLOR[2] * hover, HOVER_COLOR[3] * hover)
	lg.rectangle("fill", 0, 0, self.box_width, BOX_HEIGHT, ROUNDING, ROUNDING)
	Painter.setColorRgb(0, 0, 0)
	local line_width = lg.getLineWidth()
	lg.setLineWidth(1)
	lg.rectangle("line", 0, 0, self.box_width, BOX_HEIGHT, ROUNDING, ROUNDING)
	lg.setLineWidth(line_width)

	Painter.setColorRgb(1, 1, 1)
	font:print(self:getText(), TEXT_X, (BOX_HEIGHT - font:getHeight()) / 2)
	local arrow = self.arrow_font
	arrow:printf(CHEVRON_DOWN, 0, (BOX_HEIGHT - arrow:getHeight()) / 2,
		self.box_width - ARROW_RIGHT, "right")
end

return OptionDropdown
