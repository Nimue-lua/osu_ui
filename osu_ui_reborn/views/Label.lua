local View = require("gui.View")
local Painter = require("gui.Painter")

---A single line of text. The view is as tall as the font; text is aligned
---inside the view width.
---@class osu_ui_reborn.views.Label : gui.View
---@operator call: osu_ui_reborn.views.Label
---@field text string
---@field font love.Font
---@field color gui.Color
---@field align "left"|"center"|"right"
---@field shadow boolean
local Label = View + {}

---@param font love.Font
---@param text string?
---@param color gui.Color?
---@param align ("left"|"center"|"right")?
function Label:new(font, text, color, align)
	View.new(self)
	self.font = font
	self.text = text or ""
	self.color = color or {1, 1, 1, 1}
	self.align = align or "left"
	self.shadow = false
	self:setSize(0, font:getHeight())
end

---@param text string
---@return osu_ui_reborn.views.Label
function Label:setText(text)
	self.text = text
	return self
end

---@param color gui.Color
---@return osu_ui_reborn.views.Label
function Label:setColor(color)
	self.color = color
	return self
end

---@param shadow boolean
---@return osu_ui_reborn.views.Label
function Label:setShadow(shadow)
	self.shadow = shadow
	return self
end

---@return number
function Label:getTextWidth()
	return self.font:getWidth(self.text)
end

function Label:draw()
	if self.text == "" then return end
	-- Zero-width labels grow to their text and extend away from the anchor.
	local limit = self.width
	local x = 0
	if limit <= 0 then
		limit = self.font:getWidth(self.text)
		if self.align == "right" then x = -limit elseif self.align == "center" then x = -limit / 2 end
	end
	if self.shadow then
		Painter.setColorRgb(0, 0, 0, 0.5 * (self.color[4] or 1))
		love.graphics.printf(self.text, self.font, x + 1, 1, limit, self.align)
	end
	Painter.setColorTable(self.color)
	love.graphics.printf(self.text, self.font, x, 0, limit, self.align)
end

return Label
