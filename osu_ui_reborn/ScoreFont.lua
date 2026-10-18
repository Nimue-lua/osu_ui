local Resources = require("osu_ui_reborn.Resources")

---Numbers drawn with the skin's score-*.png digits, like osu!'s pSpriteText.
local ScoreFont = {}

local glyphs = {
	[","] = "score-comma",
	["."] = "score-dot",
	["%"] = "score-percent",
	["x"] = "score-x",
}
for digit = 0, 9 do
	glyphs[tostring(digit)] = "score-" .. digit
end

---@param char string
---@return gui.AtlasImage?
local function getSprite(char)
	local name = glyphs[char]
	return name and Resources.sprites[name]
end

---Every digit takes the width of "5" when `constant` is set, as osu! does for the score; other
---characters keep their own width. `overlap` pulls characters together, negative spreads them.
---@param text string
---@param constant boolean?
---@param overlap number?
---@return number width Unscaled.
---@return number[] positions Unscaled left edge of each character.
local function layout(text, constant, overlap)
	overlap = overlap or 0
	local digit_width = Resources.sprites["score-5"]:getWidth()
	local positions = {} ---@type number[]
	local x = 0
	for i = 1, #text do
		local char = text:sub(i, i)
		local sprite = getSprite(char)
		if sprite then
			local width = sprite:getWidth()
			if constant and char:match("%d") then
				positions[i] = x + (digit_width - width) / 2
				width = digit_width
			else
				positions[i] = x
			end
			x = x + width - overlap
		end
	end
	return math.max(0, x + overlap), positions
end

---@param text string
---@param scale number
---@param constant boolean?
---@param overlap number?
---@return number
function ScoreFont.getWidth(text, scale, constant, overlap)
	return (layout(text, constant, overlap)) * scale
end

---@param text string
---@param x number Left edge.
---@param y number Top edge.
---@param scale number
---@param constant boolean?
---@param overlap number?
function ScoreFont.draw(text, x, y, scale, constant, overlap)
	local _, positions = layout(text, constant, overlap)
	for i = 1, #text do
		local sprite = getSprite(text:sub(i, i))
		if sprite then
			sprite:draw(x + positions[i] * scale, y, 0, scale, scale)
		end
	end
end

return ScoreFont
