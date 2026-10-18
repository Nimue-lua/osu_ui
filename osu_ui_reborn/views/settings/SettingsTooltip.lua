local View = require("gui.View")
local Painter = require("gui.Painter")

local Resources = require("osu_ui_reborn.Resources")

local MAX_WIDTH = 300
local PADDING = 6
-- Distance from the pointer to the tooltip's top left corner.
local POINTER_OFFSET = 16

---Text in a dark box next to the pointer. The owner moves it with `show`.
---@class osu_ui_reborn.views.settings.SettingsTooltip : gui.View
---@operator call: osu_ui_reborn.views.settings.SettingsTooltip
---@field font osu_ui_reborn.Font
---@field text string?
---@field private wrapped string?
---@field private lines string[]
---@field private text_width number
local SettingsTooltip = View + {}

function SettingsTooltip:new()
	View.new(self)
	self.font = Resources.getFont(14)
	self.text = nil
	self.wrapped = nil
	self.lines = {}
	self.text_width = 0
end

---@param text string? Nothing is drawn without text.
---@param x number Pointer position in the parent's space.
---@param y number
function SettingsTooltip:show(text, x, y)
	self.text = text
	self:setOffset(x + POINTER_OFFSET, y + POINTER_OFFSET)
end

function SettingsTooltip:draw()
	local text = self.text
	if not text or text == "" then return end
	local font = self.font
	if text ~= self.wrapped then
		self.wrapped = text
		self.lines = font:getWrap(text, MAX_WIDTH)
		self.text_width = 0
		for _, line in ipairs(self.lines) do
			self.text_width = math.max(self.text_width, font:getWidth(line))
		end
	end
	local width = self.text_width + PADDING * 2
	local height = #self.lines * font:getHeight() + PADDING * 2
	Painter.setColorRgb(0, 0, 0, 0.8)
	Resources.sprites.pixel:draw(0, 0, 0, width, height)
	Painter.setColorRgb(1, 1, 1)
	font:printf(text, PADDING, PADDING, MAX_WIDTH, "left")
end

return SettingsTooltip
