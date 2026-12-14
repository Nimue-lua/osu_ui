local View = require("gui.View")
local Painter = require("gui.Painter")

local Dropdown = require("osu_ui_reborn.views.Dropdown")
local Resources = require("osu_ui_reborn.Resources")

local HEIGHT = 37
local BOX_Y = 5
local LABEL_GAP = 10
local BORDER_COLOR = {0, 0, 0, 1}
local HOVER_COLOR = {0.72, 0.06, 0.46, 1}

---A label followed by a dropdown that fills the rest of the row.
---@class osu_ui_reborn.views.settings.OptionDropdown : gui.View
---@operator call: osu_ui_reborn.views.settings.OptionDropdown
---@field element osu_ui_reborn.SettingsSections.Element
---@field font osu_ui_reborn.Font
---@field dropdown osu_ui_reborn.views.Dropdown
local OptionDropdown = View + {}

---@param element osu_ui_reborn.SettingsSections.Element
---@param width number
function OptionDropdown:new(element, width)
	View.new(self)
	self.element = element
	self.font = Resources.getFont(16)
	self:setSize(width, HEIGHT)

	local x = self.font:getWidth(element.label) + LABEL_GAP
	self.dropdown = self:add(Dropdown(self.font, BORDER_COLOR, HOVER_COLOR, function(option)
		element.value = option.value
		if element.set then element.set(element.value) end
	end):setBoxSize(width - x, Dropdown.boxHeight(HEIGHT)))
	self.dropdown:setPosition(x, BOX_Y)
	self.dropdown:setOptions(element.options, element.value)
end

---Shows the element's current value again, after it was re-read from the settings.
function OptionDropdown:refresh()
	self.dropdown:setSelected(self.element.value)
end

---Height of the open list below the row.
---@return number
function OptionDropdown:getListHeight()
	return BOX_Y + self.dropdown.height + self.dropdown:getListHeight() - HEIGHT
end

---@param dt number
function OptionDropdown:update(dt)
	-- The open list is drawn and hit first only when this row is the last one in the panel.
	local parent = self.parent
	if self.dropdown.open and parent and parent.children[#parent.children] ~= self then
		parent:move(self, #parent.children)
	end
end

function OptionDropdown:draw()
	Painter.setColorRgb(1, 1, 1)
	self.font:print(self.element.label, 0, (HEIGHT - self.font:getHeight()) / 2)
end

return OptionDropdown
