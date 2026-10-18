local View = require("gui.View")
local Painter = require("gui.Painter")

local ComboBox = require("osu_ui_reborn.views.ComboBox")
local Resources = require("osu_ui_reborn.Resources")

local HEIGHT = 37
local BOX_HEIGHT = 28
local LABEL_GAP = 10
local BORDER_COLOR = {0, 0, 0, 1}
local HOVER_COLOR = {0.72, 0.06, 0.46, 1}

---A label followed by a combo box that fills the rest of the row.
---@class osu_ui_reborn.views.settings.OptionDropdown : gui.View
---@operator call: osu_ui_reborn.views.settings.OptionDropdown
---@field element osu_ui_reborn.SettingsSections.Element
---@field font osu_ui_reborn.Font
---@field combo osu_ui_reborn.views.ComboBox
local OptionDropdown = View + {}

---@param element osu_ui_reborn.SettingsSections.Element
---@param width number
function OptionDropdown:new(element, width)
	View.new(self)
	self.element = element
	self.font = Resources.getFont(16)
	self:setSize(width, HEIGHT)

	local x = self.font:getWidth(element.label) + LABEL_GAP
	self.combo = self:add(ComboBox(self.font, BORDER_COLOR, HOVER_COLOR, function(option)
		element.value = option.value
	end):setBoxSize(width - x, BOX_HEIGHT))
	self.combo:setPosition(x, (HEIGHT - BOX_HEIGHT) / 2)
	self.combo:setOptions(element.options, element.value)
end

---@param dt number
function OptionDropdown:update(dt)
	-- The open list is drawn and hit first only when this row is the last one in the panel.
	local parent = self.parent
	if self.combo.open and parent and parent.children[#parent.children] ~= self then
		parent:move(self, #parent.children)
	end
end

function OptionDropdown:draw()
	Painter.setColorRgb(1, 1, 1)
	self.font:print(self.element.label, 0, (HEIGHT - self.font:getHeight()) / 2)
end

return OptionDropdown
