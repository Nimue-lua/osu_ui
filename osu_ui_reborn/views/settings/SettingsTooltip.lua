local View = require("gui.View")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")

local Resources = require("osu_ui_reborn.Resources")

-- Distance from the pointer to the tooltip's top left corner.
local POINTER_OFFSET = 10
-- The box reaches this far left and right of the text.
local PADDING_X = 3
local ROUNDING = 4
-- Space kept between the tooltip and the right and bottom screen edges.
local EDGE_MARGIN = 4

local lg = love.graphics

---The legacy osu_ui tooltip: text in a black rounded box with a faint outline, next to the pointer
---and kept on screen. It fades in and out. Lines break only at "\n".
---@class osu_ui_reborn.views.settings.SettingsTooltip : gui.View
---@operator call: osu_ui_reborn.views.settings.SettingsTooltip
---@field font osu_ui_reborn.Font
---@field text string Last text shown; kept while it fades out.
---@field text_width number
---@field text_height number
---@field alpha gui.anim.TweenValue
local SettingsTooltip = View + {}

function SettingsTooltip:new()
	View.new(self)
	self.font = Resources.getFont(14)
	self.text = ""
	self.text_width = 0
	self.text_height = 0
	self.alpha = TweenValue({duration = 0.2, easing = "outQuad"})
end

---@param text string? Fades out without text.
---@param x number Pointer position in the parent's space.
---@param y number
function SettingsTooltip:show(text, x, y)
	if text and text ~= self.text then
		self.text = text
		self.text_width = 0
		local lines = 0
		for line in (text .. "\n"):gmatch("(.-)\n") do
			self.text_width = math.max(self.text_width, self.font:getWidth(line))
			lines = lines + 1
		end
		self.text_height = lines * self.font:getHeight()
	end
	local alpha = text and 1 or 0
	if self.alpha.target ~= alpha then self.alpha:set(alpha) end

	local root = self.screen and self.screen.root
	local width = root and root.width or math.huge
	local height = root and root.height or math.huge
	x = math.min(math.max(x + POINTER_OFFSET, 2), width - EDGE_MARGIN - self.text_width)
	y = math.min(math.max(y + POINTER_OFFSET, 0), height - EDGE_MARGIN - self.text_height)
	self:setOffset(x, y)
end

---@param dt number
function SettingsTooltip:update(dt)
	self.alpha:update(dt)
end

function SettingsTooltip:draw()
	local alpha = self.alpha:get()
	if alpha <= 0 then return end
	local w, h = self.text_width + PADDING_X * 2, self.text_height
	Painter.setColorRgb(0, 0, 0, alpha)
	lg.rectangle("fill", -PADDING_X, 0, w, h, ROUNDING, ROUNDING)
	Painter.setColorRgb(1, 1, 1, 0.5 * alpha)
	local line_width = lg.getLineWidth()
	lg.setLineWidth(1)
	lg.rectangle("line", -PADDING_X, 0, w, h, ROUNDING, ROUNDING)
	lg.setLineWidth(line_width)
	Painter.setColorRgb(1, 1, 1, alpha)
	self.font:print(self.text, 0, 0)
end

return SettingsTooltip
