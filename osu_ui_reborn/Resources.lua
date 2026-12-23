local AtlasImage = require("gui.AtlasImage")
local Path = require("Path")
local Font = require("osu_ui_reborn.Font")
local OsuSkinIni = require("rizu.skin.OsuSkinIni")
local SkinFiles = require("osu_ui_reborn.SkinFiles")
local path_util = require("path_util")

-- osu!stable's default MenuGlow colour, overridden by a skin's skin.ini.
local DEFAULT_MENU_GLOW = {0, 78 / 255, 155 / 255}
-- Fallback crop size when a texture is too large for the device to upload.
local TEXTURE_LIMIT = 4096
-- A single sprite decoding slower than this gets its own log line: huge skin
-- textures are usually the reason a skin switch stalls.
local SLOW_SPRITE_MS = 10

---@class osu_ui_reborn.Resources.Diagnostics Timings of the current load, printed to the log.
---@field total_ms number Initial load plus every lazy sprite decode.
---@field builtin_ms number Cumulative builtin sprite decode time.
---@field skin_ms number Cumulative skin sprite decode time.
---@field skin_files integer Files listed in the skin folder.
---@field skin_loaded integer Skin sprites decoded so far.
---@field skin_failed integer Skin sprites found but unreadable.
---@field skin_slowest string? Slowest decoded skin sprite.
---@field skin_slowest_ms number

---@class osu_ui_reborn.Resources
---@field atlases love.Image[] Unused: sprites load lazily as their own textures, nothing is packed.
---@field sprites {[string]: gui.AtlasImage}
---@field images {[string]: love.Image}
---@field fonts {[string]: osu_ui_reborn.Font}
---@field icon_fonts {[string]: osu_ui_reborn.Font}
---@field quicksand_fonts {[string]: osu_ui_reborn.Font}
---@field ui_scale number
---@field skin_path string Selected osu! skin folder, "" for the builtin skin.
---@field score_prefix string ScoreFont glyph prefix from the skin's skin.ini.
---@field menu_glow number[] Spectrum colour from the skin's skin.ini.
---@field animation_framerate number AnimationFramerate from the skin's skin.ini, -1 when unset.
---@field diagnostics osu_ui_reborn.Resources.Diagnostics?
---@field generation integer Bumped on every load(), so cached sprites can tell stale ones apart.
local Resources = {}

Resources.atlases = {}
Resources.sprites = {}
Resources.images = {}
Resources.fonts = {}
Resources.icon_fonts = {}
Resources.quicksand_fonts = {}
Resources.ui_scale = 1
Resources.loaded = false
Resources.mount_path = ""
Resources.skin_path = ""
Resources.score_prefix = "score"
Resources.menu_glow = {DEFAULT_MENU_GLOW[1], DEFAULT_MENU_GLOW[2], DEFAULT_MENU_GLOW[3]}
Resources.animation_framerate = -1
Resources.generation = 0

---@class osu_ui_reborn.Resources.BuiltinFile
---@field path string
---@field ratio number

---@type {[string]: osu_ui_reborn.Resources.BuiltinFile}?
local builtin_files
---@type {[string]: string}?
local skin_files
---@type {[gui.AtlasImage]: boolean}
local lazy_sprites = {}

---@param directory string
---@param relative string?
---@param files string[]
---@return string[]
local function listFiles(directory, relative, files)
	for _, name in ipairs(love.filesystem.getDirectoryItems(directory)) do
		local path = path_util.join(directory, name)
		local relative_path = relative and path_util.join(relative, name) or name
		local info = love.filesystem.getInfo(path)
		if info and info.type == "directory" then
			listFiles(path, relative_path, files)
		elseif info and info.type == "file" then
			files[#files + 1] = relative_path
		end
	end
	return files
end

---Crops an oversized image to the texture limit, top-left first, as
---osu!stable and the gameplay skin loader do. Only used when the device
---refuses to upload the image at its natural size.
---@param data love.ImageData
---@return love.ImageData
local function cropToTextureLimit(data)
	local width, height = data:getDimensions()
	local cropped_w, cropped_h = SkinFiles.limitDimensions(width, height, TEXTURE_LIMIT)
	if cropped_w == width and cropped_h == height then return data end
	local cropped = love.image.newImageData(cropped_w, cropped_h)
	cropped:paste(data, 0, 0, 0, 0, cropped_w, cropped_h)
	return cropped
end

---@param path string
---@return love.ImageData?
local function loadImageData(path)
	local ok, data = pcall(love.image.newImageData, path)
	return ok and data or nil
end

---Wraps decoded pixels as a sprite on their own texture. Takes ownership of
---`data` (released once the GPU copy exists).
---@param data love.ImageData
---@param ratio number
---@return gui.AtlasImage
local function wrapSprite(data, ratio)
	local ok, image = pcall(love.graphics.newImage, data)
	if not ok then
		local cropped = cropToTextureLimit(data)
		data:release()
		image = love.graphics.newImage(cropped)
		cropped:release()
	else
		data:release()
	end
	local width, height = image:getDimensions()
	local quad = love.graphics.newQuad(0, 0, width, height, width, height)
	return AtlasImage(image, quad, ratio)
end

---@param origin "skin"|"builtin"
---@param name string
---@param elapsed_ms number
local function recordDecode(origin, name, elapsed_ms)
	local diagnostics = Resources.diagnostics
	if not diagnostics then return end
	diagnostics.total_ms = diagnostics.total_ms + elapsed_ms
	if origin == "skin" then
		diagnostics.skin_ms = diagnostics.skin_ms + elapsed_ms
		diagnostics.skin_loaded = diagnostics.skin_loaded + 1
		if elapsed_ms > diagnostics.skin_slowest_ms then
			diagnostics.skin_slowest = name
			diagnostics.skin_slowest_ms = elapsed_ms
		end
	else
		diagnostics.builtin_ms = diagnostics.builtin_ms + elapsed_ms
	end
end

---Decodes one sprite on first use: the selected skin's file when it has one,
---else the builtin file. Skin authors export some textures at insane
---resolutions (a 4384px icon for a 64px slot, ~0.5 s to decode), so loading
---sprites only when a screen first touches them keeps those costs off the
---startup and skin-switch paths entirely.
---@param name string
---@return gui.AtlasImage?
local function loadSprite(name)
	local started = love.timer.getTime()
	---@type love.ImageData?
	local data
	---@type "skin"|"builtin"
	local origin
	local relative = name
	local ratio = 1

	if name == "pixel" then
		data = love.image.newImageData(1, 1)
		data:setPixel(0, 0, 1, 1, 1, 1)
		origin = "builtin"
	else
		if skin_files then
			local skin_relative, skin_ratio = SkinFiles.find(skin_files, name)
			if skin_relative then
				data = loadImageData(path_util.join(Resources.skin_path, skin_relative))
				if data then
					origin = "skin"
					relative = skin_relative
					ratio = skin_ratio
				else
					if Resources.diagnostics then
						Resources.diagnostics.skin_failed = Resources.diagnostics.skin_failed + 1
					end
					print(("[osu_ui_reborn] UI skin %q: could not load %s, using the builtin sprite")
						:format(Resources.skin_path, skin_relative))
				end
			end
		end
		if not data then
			local builtin = builtin_files and builtin_files[name]
			if builtin then
				data = loadImageData(builtin.path)
				if data then
					origin = "builtin"
					relative = builtin.path
					ratio = builtin.ratio
				end
			end
		end
	end
	if not data then return nil end

	local width, height = data:getDimensions()
	local sprite = wrapSprite(data, ratio)
	lazy_sprites[sprite] = true

	local elapsed_ms = (love.timer.getTime() - started) * 1000
	recordDecode(origin, name, elapsed_ms)
	if elapsed_ms > SLOW_SPRITE_MS then
		local note = (sprite.width ~= width or sprite.height ~= height)
			and (" -> %dx%d"):format(sprite.width, sprite.height) or ""
		print(("[osu_ui_reborn] slow %s sprite %s (%s, %dx%d@%dx%s): %.1f ms")
			:format(origin, name, relative, width, height, ratio, note, elapsed_ms))
	end
	return sprite
end

---The named sprite, or nil when neither the skin nor the builtin set has it.
---Unlike `Resources.sprites[name]`, a missing sprite is not an error: probing
---for optional skin sprites (animation frames) uses this.
---@param name string
---@return gui.AtlasImage?
function Resources.getSprite(name)
	local sprite = rawget(Resources.sprites, name)
	if sprite then return sprite end
	sprite = loadSprite(name)
	if sprite then
		rawset(Resources.sprites, name, sprite)
	end
	return sprite
end

---An animation's frames, as osu!stable's TextureManager.LoadAll: the numbered
---frames name-0, name-1, ... while consecutive frames exist, else the single
---name sprite. Empty when the skin has neither.
---@param name string
---@return gui.AtlasImage[]
function Resources.loadAnimation(name)
	local frames = {} ---@type gui.AtlasImage[]
	local frame = Resources.getSprite(name .. "-0")
	if frame then
		local index = 0
		while frame do
			frames[#frames + 1] = frame
			index = index + 1
			frame = Resources.getSprite(("%s-%d"):format(name, index))
		end
		return frames
	end
	local single = Resources.getSprite(name)
	if single then
		frames[1] = single
	end
	return frames
end

---Decodes the named sprites now, so a screen's first frame never stalls on
---them. Lazy loading alone still freezes when a sprite first appears during
---draw (the legacy plugin decoded every view's images at construction):
---screens preload their set on entry, under the transition fade. Missing
---names are reported and skipped; the lazy path remains as a fallback.
---@param names string[]
function Resources.loadSprites(names)
	for _, name in ipairs(names) do
		if name:sub(1, 6) == "score-" and Resources.score_prefix ~= "score" then
			local custom = Resources.score_prefix .. name:sub(6)
			pcall(function() return Resources.sprites[custom] end)
		else
			local ok = pcall(function() return Resources.sprites[name] end)
			if not ok then
				print(("[osu_ui_reborn] preload: sprite %q does not exist"):format(name))
			end
		end
	end
end

---@param mount_path string
---@param skin_path string? Selected osu! skin folder, "" or nil for the builtin skin.
function Resources.load(mount_path, skin_path)
	if Resources.loaded then
		return
	end

	Resources.mount_path = mount_path
	Resources.skin_path = skin_path or ""
	Resources.generation = Resources.generation + 1
	local started = love.timer.getTime()
	local resources_path = Path(mount_path) .. "resources"
	local sprites_path = resources_path .. "sprites"

	-- Index the builtin sprites by name without decoding any of them: they
	-- decode lazily on first use (see loadSprite).
	builtin_files = {}
	for _, item in ipairs(love.filesystem.getDirectoryItems(tostring(sprites_path))) do
		local path = sprites_path .. item
		if path:getExtension() == "png" then
			local file_name = assert(path:getName(true))
			local name, ratio = file_name:match("^(.-)@(%d+)x$")
			name = name or file_name
			ratio = tonumber(ratio) or 1
			-- Prefer the denser source when both name.png and name@Nx.png exist.
			local existing = builtin_files[name]
			if not existing or ratio > existing.ratio then
				builtin_files[name] = {path = tostring(path), ratio = ratio}
			end
		end
	end

	---@type osu_ui_reborn.Resources.Diagnostics
	local diagnostics = {
		total_ms = 0,
		builtin_ms = 0,
		skin_ms = 0,
		skin_files = 0,
		skin_loaded = 0,
		skin_failed = 0,
		skin_slowest_ms = 0,
	}
	Resources.diagnostics = diagnostics

	---@type love.Image?
	local skin_background
	skin_files = nil
	Resources.animation_framerate = -1
	if Resources.skin_path ~= "" then
		local info = love.filesystem.getInfo(Resources.skin_path)
		if not info or info.type ~= "directory" then
			print(("[osu_ui_reborn] UI skin %q not found, using the builtin skin"):format(Resources.skin_path))
		else
			local listed = listFiles(Resources.skin_path, nil, {})
			diagnostics.skin_files = #listed
			skin_files = SkinFiles.index(listed)

			local ini_path = skin_files["skin.ini"]
			if ini_path then
				local content = love.filesystem.read(path_util.join(Resources.skin_path, ini_path))
				if content then
					local ok, data = pcall(OsuSkinIni.parse, content)
					if ok then
						local prefix, glow, framerate = SkinFiles.iniSettings(data)
						Resources.score_prefix = prefix
						if glow then Resources.menu_glow = glow end
						Resources.animation_framerate = framerate
					end
				end
			end

			local background_path = SkinFiles.find(skin_files, "menu-background")
			if background_path then
				local ok, image = pcall(love.graphics.newImage,
					path_util.join(Resources.skin_path, background_path))
				if ok then
					skin_background = image
				else
					print(("[osu_ui_reborn] UI skin %q: could not load %s, using the builtin background")
						:format(Resources.skin_path, background_path))
				end
			end
		end
	end

	Resources.images.background = skin_background
		or love.graphics.newImage(tostring(resources_path .. "background.jpg"))
	Resources.sprites = {}
	lazy_sprites = {}
	setmetatable(Resources.sprites, {
		__index = function(sprites, key)
			local sprite = loadSprite(key)
			if sprite then
				rawset(sprites, key, sprite)
				return sprite
			end
			error(("sprite `%s` does not exist"):format(key), 2)
		end,
	})

	diagnostics.total_ms = (love.timer.getTime() - started) * 1000
	print(("[osu_ui_reborn] resources loaded in %.1f ms (%s; sprites load on demand)")
		:format(diagnostics.total_ms,
			Resources.skin_path ~= "" and (("skin %q, %d files indexed"):format(
				Resources.skin_path, diagnostics.skin_files)) or "builtin skin"))
	Resources.loaded = true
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
	for _, font in pairs(Resources.quicksand_fonts) do
		font:release()
	end
	Resources.quicksand_fonts = {}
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

---Quicksand Bold alone, for the song-select difficulty panel: the legacy
---osu_ui drew every label there in it, unlike the Aller used everywhere else.
---Noto Sans JP Bold covers glyphs Quicksand lacks, as in osu_ui.
---@param size integer Logical font size
---@return osu_ui_reborn.Font
function Resources.getQuicksandBoldFont(size)
	local key = tostring(size)
	local font = Resources.quicksand_fonts[key]
	if not font then
		local fonts_path = fontsPath()
		local pixels = fontPixels(size)
		local main = love.graphics.newFont(tostring(fonts_path .. "Quicksand-Bold.ttf"), pixels, "normal", 1)
		main:setFallbacks(love.graphics.newFont(tostring(fonts_path .. "NotoSansJP-Bold.ttf"), pixels, "normal", 1))
		font = Font(main, Resources.ui_scale)
		Resources.quicksand_fonts[key] = font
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
		if lazy_sprites[sprite] then
			sprite.atlas:release()
		end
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
	Resources.diagnostics = nil
	Resources.skin_path = ""
	Resources.score_prefix = "score"
	Resources.menu_glow = {DEFAULT_MENU_GLOW[1], DEFAULT_MENU_GLOW[2], DEFAULT_MENU_GLOW[3]}
	Resources.animation_framerate = -1
	builtin_files = nil
	skin_files = nil
	lazy_sprites = {}
end

return Resources
