---Pure helpers for reading an osu! skin folder: case-insensitive file lookup
---(osu! runs on Windows, skin files vary in case), skin.ini values and label
---shortening. No LÖVE calls, so this is headless-testable.
local SkinFiles = {}

local EXTENSIONS = {"png", "jpg", "jpeg", "bmp", "tga"}

---@param path string
---@return string
local function normalize(path)
	return (path:gsub("\\", "/"))
end

---Indexes relative skin paths by their lowercase normalized form. Values keep
---the original case so they still open on a case-sensitive filesystem.
---@param paths string[]
---@return {[string]: string}
function SkinFiles.index(paths)
	local map = {} ---@type {[string]: string}
	for _, path in ipairs(paths) do
		local normalized = normalize(path)
		map[normalized:lower()] = normalized
	end
	return map
end

---Finds a sprite by name, preferring `@2x` within each extension in the order
---png, jpg, jpeg, bmp, tga, as the legacy plugin's asset loader did.
---@param map {[string]: string}
---@param name string Sprite name, any case, optional subdirectory and extension.
---@return string? path Relative path with its original case.
---@return number ratio Source pixels per logical pixel (2 for `@2x`, else 1).
function SkinFiles.find(map, name)
	local stem = normalize(name):gsub("^/+", ""):lower()
	for _, ext in ipairs(EXTENSIONS) do
		local suffix = "." .. ext
		if stem:sub(-#suffix) == suffix then
			stem = stem:sub(1, -#suffix - 1)
			break
		end
	end
	for _, ext in ipairs(EXTENSIONS) do
		local path = map[stem .. "@2x." .. ext]
		if path then return path, 2 end
		path = map[stem .. "." .. ext]
		if path then return path, 1 end
	end
	return nil, 1
end

---Caps dimensions at `limit`, keeping the top-left corner: osu!stable crops
---oversized textures to the maximum texture size instead of scaling them.
---@param width integer
---@param height integer
---@param limit integer
---@return integer
---@return integer
function SkinFiles.limitDimensions(width, height, limit)
	return math.min(width, limit), math.min(height, limit)
end

---The UI values of a skin.ini: the score digit prefix (backslash paths become
---relative paths), the menu glow colour (nil when it does not parse) and the
---animation framerate (-1 when unset, as osu!stable's SkinOsu defaults it).
---@param data rizu.skin.OsuSkinIni.Data
---@return string
---@return number[]?
---@return number
function SkinFiles.iniSettings(data)
	local prefix = data.Fonts.ScorePrefix
	if prefix then
		prefix = prefix:gsub("^%s+", ""):gsub("%s+$", ""):gsub("\\", "/"):gsub("^/+", ""):gsub("/+$", "")
		for _, ext in ipairs(EXTENSIONS) do
			local suffix = "." .. ext
			if prefix:lower():sub(-#suffix) == suffix then
				prefix = prefix:sub(1, -#suffix - 1)
				break
			end
		end
	end
	if not prefix or prefix == "" then prefix = "score" end

	---@type number[]?
	local glow
	local raw = data.Colours.MenuGlow
	if raw then
		local r, g, b = raw:match("^%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)%s*$")
		if r then
			r, g, b = tonumber(r), tonumber(g), tonumber(b)
			assert(r and g and b)
			if r <= 255 and g <= 255 and b <= 255 then
				glow = {r / 255, g / 255, b / 255}
			end
		end
	end
	local framerate = tonumber(data.General.AnimationFramerate) or -1
	return prefix, glow, framerate
end

---Shortens a label to at most `max_bytes` bytes with a trailing "..", never
---splitting a multi-byte UTF-8 sequence. Skin names are often very long.
---@param label string
---@param max_bytes integer
---@return string
function SkinFiles.shorten(label, max_bytes)
	if #label <= max_bytes then return label end
	local cut = math.max(0, max_bytes - 2)
	while cut > 0 do
		local byte = label:byte(cut + 1)
		if byte and byte >= 128 and byte < 192 then
			cut = cut - 1
		else
			break
		end
	end
	return label:sub(1, cut) .. ".."
end

return SkinFiles
