local test = {}

-- Needs a real LÖVE window and the package resources. Run from the repository
-- root, where the package is not mounted: put it on the require path and load
-- the resources from the working tree. Inside the game both are already set up.
local function loadResources()
	if not love.graphics.isActive() then assert(love.window.setMode(1600, 900)) end
	if not pcall(require, "osu_ui_reborn.Resources") then
		package.path = package.path .. ";userdata/pkg/osu_ui_reborn/?.lua"
	end
	local Resources = require("osu_ui_reborn.Resources")
	if not Resources.loaded then Resources.load("userdata/pkg/osu_ui_reborn") end
	return Resources
end

-- The corrupted artist from a real chart ("ZHRO"), kept as hex pairs so the
-- original bytes survive: U+FFFD replacement characters among combining marks.
local ARTIST_HEX = "efbfbdefbfbdefbfbdd782cc94de95efbfbdefbfbdefbfbdefbfbd6fefbfbdefbfbdefbfbdefbfbdefbfbdefbfbd"
	.. "202f20efbfbd63efbfbddd82c68f64efbfbddd82c996e382a6efbfbdefbfbd46efbfbdefbfbdcc91efbfbdefbfbdefbfbd"
local function artistText()
	return (ARTIST_HEX:gsub("..", function(h) return string.char(tonumber(h, 16)) end))
end

local FONT_FILES = {
	regular = {"Aller_Rg.ttf", "NotoSansJP-Regular.ttf"},
	light = {"Aller_Lt.ttf", "NotoSansJP-Light.ttf"},
	bold = {"Aller_Bd.ttf", "NotoSansJP-Bold.ttf"},
}

---@param Resources osu_ui_reborn.Resources
---@param size integer
---@return Path
local function fontsPath(Resources)
	local Path = require("Path")
	return (Path(Resources.mount_path) .. "resources") .. "fonts"
end

---@param Resources osu_ui_reborn.Resources
---@param size integer
---@return integer pixels
local function pixelsFor(Resources, size)
	return math.max(1, math.floor(size * Resources.ui_scale + 0.5))
end

-- The candidate chain built by hand: Aller with only the matching Noto Sans JP
-- fallback, rasterised exactly as Resources.getFont does.
---@param Resources osu_ui_reborn.Resources
---@param size integer
---@param weight osu_ui_reborn.FontWeight
---@return love.Font
local function rawFont(Resources, size, weight)
	local files = FONT_FILES[weight]
	local fonts_path = fontsPath(Resources)
	local pixels = pixelsFor(Resources, size)
	local font = love.graphics.newFont(tostring(fonts_path .. files[1]), pixels, "normal", 1)
	font:setFallbacks(love.graphics.newFont(tostring(fonts_path .. files[2]), pixels, "normal", 1))
	return font
end

---@param Resources osu_ui_reborn.Resources
---@param size integer
---@return love.Font
local function rawIconFont(Resources, size)
	return love.graphics.newFont(tostring(fontsPath(Resources) .. "FontAwesome.ttf"), pixelsFor(Resources, size), "normal", 1)
end

---@param t testing.T
---@param Resources osu_ui_reborn.Resources
---@param size integer
---@param weight osu_ui_reborn.FontWeight
---@param text string
local function checkAgainstRaw(t, Resources, size, weight, text)
	local wrapper = Resources.getFont(size, weight)
	local raw = rawFont(Resources, size, weight)
	local scale = Resources.ui_scale
	t:aeq(wrapper:getWidth(text), raw:getWidth(text) / scale, 0.001,
		("wrapper width matches raw %s %d"):format(weight, size))

	local limit = 200
	local _, raw_lines = raw:getWrap(text, limit * scale)
	local lines = wrapper:getWrap(text, limit)
	t:eq(#lines, #raw_lines, "wrapper wrap line count matches raw")
	for i = 1, #raw_lines do
		t:eq(lines[i], raw_lines[i], "wrapper wrap line matches raw")
	end

	-- Drawing must not crash, coloured text included. Present so shaping runs now.
	local y = 0
	wrapper:print(text, 0, y)
	y = y + wrapper:getHeight()
	wrapper:printf(text, 0, y, 400, "left")
	y = y + wrapper:getHeight()
	wrapper:print({{1, 0, 0, 1}, text, {1, 1, 1, 1}, " - ZHRO"}, 0, y)
	love.graphics.present()
	raw:release()
end

---@param t testing.T
function test.fixture_artist_matches_raw_candidate_font(t)
	local Resources = loadResources()
	local artist = artistText()
	for _, weight in ipairs({"regular", "light", "bold"}) do
		for _, size in ipairs({16, 25}) do
			checkAgainstRaw(t, Resources, size, weight, artist)
			checkAgainstRaw(t, Resources, size, weight, artist .. " // creator")
			checkAgainstRaw(t, Resources, size, weight, artist .. " - ZHRO")
		end
	end
	-- Silent substitution would show up here: the "?"-replaced artist is a
	-- different width from the raw fixture at 16 regular.
	local wrapper = Resources.getFont(16)
	local raw = rawFont(Resources, 16, "regular")
	local substituted = (artist:gsub("\xEF\xBF\xBD", "?"))
	t:assert(wrapper:getWidth(artist) ~= raw:getWidth(substituted) / Resources.ui_scale,
		"fixture is not silently substituted with '?'")
	raw:release()
end

---@param t testing.T
function test.cjk_accents_and_icons(t)
	local Resources = loadResources()
	checkAgainstRaw(t, Resources, 16, "regular", "こんにちは世界")
	checkAgainstRaw(t, Resources, 25, "regular", "café naïve Zürich")

	-- Private-use glyphs come from the icon font, never the text fallback chain.
	for _, size in ipairs({15, 18, 24, 25}) do
		local icons = Resources.getIconFont(size)
		local raw = rawIconFont(Resources, size)
		for _, glyph in ipairs({"\u{f002}", "\u{f013}", "\u{f054}", "\u{f078}"}) do
			t:aeq(icons:getWidth(glyph), raw:getWidth(glyph) / Resources.ui_scale, 0.001,
				("icon width matches raw FontAwesome %d"):format(size))
			icons:print(glyph, 0, 0)
		end
		love.graphics.present()
		raw:release()
	end
end

---@param t testing.T
function test.fractional_ui_scale_resizes(t)
	local Resources = loadResources()
	local previous = Resources.ui_scale
	Resources.setUIScale(900 / 768)
	checkAgainstRaw(t, Resources, 16, "regular", artistText())
	checkAgainstRaw(t, Resources, 25, "bold", artistText() .. " - ZHRO")
	Resources.setUIScale(previous)
end

return test
