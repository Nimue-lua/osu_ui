local Resources = require("osu_ui_reborn.Resources")

---Numbers drawn with the skin's score-*.png digits, like osu!'s pSpriteText.
local ScoreFont = {}

local suffixes = {
	[","] = "comma",
	["."] = "dot",
	["%"] = "percent",
	["x"] = "x",
}
for digit = 0, 9 do
	suffixes[tostring(digit)] = tostring(digit)
end

-- The skin's ScorePrefix glyphs win, with the builtin `score-` glyphs as the
-- per-character fallback, the way the legacy plugin layered its image font.
-- Sprites load lazily on access and a missing name errors, so resolution is
-- cached per glyph for the lifetime of one Resources.load().
---@type {[string]: gui.AtlasImage|false}
local resolved = {}
local resolved_generation = -1

---@param char string
---@return gui.AtlasImage?
local function getSprite(char)
	if Resources.generation ~= resolved_generation then
		resolved = {}
		resolved_generation = Resources.generation
	end
	local sprite = resolved[char]
	if sprite ~= nil then return sprite or nil end

	local suffix = suffixes[char]
	if not suffix then
		resolved[char] = false
		return nil
	end
	local ok, found = pcall(function()
		return Resources.sprites[Resources.score_prefix .. "-" .. suffix]
	end)
	if not ok then
		ok, found = pcall(function() return Resources.sprites["score-" .. suffix] end)
	end
	resolved[char] = ok and found or false
	return resolved[char] or nil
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
	local digit_width = assert(getSprite("5")):getWidth()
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
