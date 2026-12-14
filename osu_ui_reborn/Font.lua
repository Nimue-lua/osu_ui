local class = require("class")

local lg = love.graphics

---A font rasterised at the size it has on screen, drawn with the UI scale undone and its position
---rounded to whole pixels, so glyphs land on pixels instead of being resampled. Sizes and positions
---given to it and returned by it are logical units, like everything else in the UI.
---@class osu_ui_reborn.Font
---@operator call: osu_ui_reborn.Font
---@field font love.Font Rasterised at `size * scale` pixels.
---@field scale number Pixels per logical unit.
local Font = class()

---@param font love.Font
---@param scale number
function Font:new(font, scale)
	self.font = font
	self.scale = scale
end

---@return number
function Font:getHeight()
	return self.font:getHeight() / self.scale
end

-- U+FFFD crashes LÖVE's HarfBuzz shaping with fallback fonts (segfault in
-- computeGlyphPositions) on corrupted chart metadata. Show "?" instead.
---@param text string|table
---@return string|table
local function sanitize(text)
	if type(text) == "string" then
		return (text:gsub("\xEF\xBF\xBD", "?"))
	end
	local copy = {}
	for i, part in ipairs(text) do
		copy[i] = type(part) == "string" and (part:gsub("\xEF\xBF\xBD", "?")) or part
	end
	return copy
end

---@param text string
---@return number
function Font:getWidth(text)
	return self.font:getWidth(sanitize(text)) / self.scale
end

---@param text string
---@param limit number Logical width to wrap in, as given to `printf`.
---@return string[] lines
function Font:getWrap(text, limit)
	local _, lines = self.font:getWrap(sanitize(text), limit * self.scale)
	return lines
end

---Where (x, y) lands in pixels, and how much the current transform scales beyond the UI scale:
---1 except while a view animates its own scale. Rotation is not supported.
---@param self osu_ui_reborn.Font
---@param x number
---@param y number
---@return number x
---@return number y
---@return number scale
local function toPixels(self, x, y)
	local px, py = lg.transformPoint(x, y)
	local qx, qy = lg.transformPoint(x + 1, y)
	local scale = math.sqrt((qx - px) ^ 2 + (qy - py) ^ 2) / self.scale
	if math.abs(scale - 1) < 1e-3 then
		return math.floor(px + 0.5), math.floor(py + 0.5), 1
	end
	return px, py, scale
end

---@param text string|table A string, or LÖVE's coloured text: {color, string, color, string, ...}.
---@param x number
---@param y number
function Font:print(text, x, y)
	local px, py, scale = toPixels(self, x, y)
	lg.push()
	lg.origin()
	lg.print(sanitize(text), self.font, px, py, 0, scale, scale)
	lg.pop()
end

---@param text string
---@param x number
---@param y number
---@param limit number Logical width to wrap and align in.
---@param align love.AlignMode
function Font:printf(text, x, y, limit, align)
	local px, py, scale = toPixels(self, x, y)
	lg.push()
	lg.origin()
	lg.printf(sanitize(text), self.font, px, py, limit * self.scale, align, 0, scale, scale)
	lg.pop()
end

function Font:release()
	self.font:release()
end

return Font
