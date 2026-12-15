local ImageAtlasPacker = require("gui.packer.ImageAtlasPacker")
local Path = require("Path")
local Font = require("osu_ui_reborn.Font")

---@class osu_ui_reborn.Resources
---@field atlases love.Image[]
---@field sprites {[string]: gui.AtlasImage}
---@field images {[string]: love.Image}
---@field fonts {[string]: osu_ui_reborn.Font}
---@field icon_fonts {[string]: osu_ui_reborn.Font}
---@field ui_scale number
local Resources = {}

Resources.atlases = {}
Resources.sprites = {}
Resources.images = {}
Resources.fonts = {}
Resources.icon_fonts = {}
Resources.ui_scale = 1
Resources.loaded = false
Resources.mount_path = ""

---@param mount_path string
function Resources.load(mount_path)
	if Resources.loaded then
		return
	end

	Resources.mount_path = mount_path
	local resources_path = Path(mount_path) .. "resources"
	local sprites_path = resources_path .. "sprites"
	local image_datas = {} ---@type {[string]: love.ImageData}
	local pixel_ratios = {} ---@type {[string]: number}
	local pixel = love.image.newImageData(1, 1)
	pixel:setPixel(0, 0, 1, 1, 1, 1)
	image_datas.pixel = pixel
	pixel_ratios.pixel = 1

	for _, item in ipairs(love.filesystem.getDirectoryItems(tostring(sprites_path))) do
		local path = sprites_path .. item
		if path:getExtension() == "png" then
			local file_name = assert(path:getName(true))
			local name, ratio = file_name:match("^(.-)@(%d+)x$")
			name = name or file_name
			ratio = tonumber(ratio) or 1
			-- Prefer the denser source when both name.png and name@Nx.png exist.
			if not image_datas[name] or ratio > pixel_ratios[name] then
				image_datas[name] = love.image.newImageData(tostring(path))
				pixel_ratios[name] = ratio
			end
		end
	end

	Resources.atlases, Resources.sprites = ImageAtlasPacker():pack(image_datas, pixel_ratios)
	Resources.images.background = love.graphics.newImage(tostring(resources_path .. "background.jpg"))
	Resources.loaded = true

	setmetatable(Resources.sprites, {
		__index = function(_, key)
			error(("sprite `%s` does not exist"):format(key), 2)
		end,
	})
end

local function releaseFonts()
	for _, font in pairs(Resources.fonts) do
		font:release()
	end
	Resources.fonts = {}
	for _, font in pairs(Resources.icon_fonts) do
		font:release()
	end
	Resources.icon_fonts = {}
end

---@param ui_scale number
function Resources.setUIScale(ui_scale)
	assert(type(ui_scale) == "number" and ui_scale > 0 and ui_scale < math.huge,
		"ui_scale must be a positive finite number")
	if Resources.ui_scale == ui_scale then
		return
	end
	Resources.ui_scale = ui_scale
	releaseFonts()
end

---@alias osu_ui_reborn.FontWeight "regular"|"light"|"bold"

local FONT_FILES = {
	regular = {"Aller_Rg.ttf", "NotoSansJP-Regular.ttf"},
	light = {"Aller_Lt.ttf", "NotoSansJP-Light.ttf"},
	bold = {"Aller_Bd.ttf", "NotoSansJP-Bold.ttf"},
}

---@return Path
local function fontsPath()
	-- `..` is right-associative: without the parentheses the two names join as plain strings.
	return (Path(Resources.mount_path) .. "resources") .. "fonts"
end

---@param size integer Logical font size
---@return integer pixels
local function fontPixels(size)
	return math.max(1, math.floor(size * Resources.ui_scale + 0.5))
end

---Rasterised at the size it has on screen: `size` times the UI scale, in whole pixels.
---@param size integer Logical font size
---@param weight osu_ui_reborn.FontWeight?
---@return osu_ui_reborn.Font
function Resources.getFont(size, weight)
	weight = weight or "regular"
	local key = weight .. size
	local font = Resources.fonts[key]
	if not font then
		local files = assert(FONT_FILES[weight], "unknown font weight")
		local fonts_path = fontsPath()
		local pixels = fontPixels(size)
		local main = love.graphics.newFont(tostring(fonts_path .. files[1]), pixels, "normal", 1)
		-- Aller has no CJK glyphs. FontAwesome is not a fallback here: with it in the chain,
		-- shaping corrupted chart text (U+FFFD among it) crashes LÖVE. Icons use getIconFont.
		main:setFallbacks(love.graphics.newFont(tostring(fonts_path .. files[2]), pixels, "normal", 1))
		font = Font(main, Resources.ui_scale)
		Resources.fonts[key] = font
	end
	return font
end

---FontAwesome alone, for the private-use icon glyphs. Kept out of the text fallback
---chain above, whose shaping crashes on some chart metadata when it is part of the chain.
---@param size integer Logical font size
---@return osu_ui_reborn.Font
function Resources.getIconFont(size)
	local key = tostring(size)
	local font = Resources.icon_fonts[key]
	if not font then
		local main = love.graphics.newFont(tostring(fontsPath() .. "FontAwesome.ttf"), fontPixels(size), "normal", 1)
		font = Font(main, Resources.ui_scale)
		Resources.icon_fonts[key] = font
	end
	return font
end

function Resources.unload()
	if not Resources.loaded then
		return
	end

	releaseFonts()
	for _, sprite in pairs(Resources.sprites) do
		sprite:release()
	end
	for _, atlas in ipairs(Resources.atlases) do
		atlas:release()
	end
	for _, image in pairs(Resources.images) do
		image:release()
	end

	Resources.atlases = {}
	Resources.sprites = {}
	Resources.images = {}
	Resources.loaded = false
end

return Resources
