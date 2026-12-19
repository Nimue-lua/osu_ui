local SkinFiles = require("osu_ui_reborn.SkinFiles")
local OsuSkinIni = require("rizu.skin.OsuSkinIni")

local test = {}

function test.index_and_find_prefer_dense_png(t)
	local map = SkinFiles.index({
		"Menu-Button-Play@2x.png",
		"menu-button-play.png",
		"Cursor.PNG",
		"fonts\\score-5.png",
		"menu-background.jpg",
	})

	local path, ratio = SkinFiles.find(map, "menu-button-play")
	t:eq(path, "Menu-Button-Play@2x.png")
	t:eq(ratio, 2)

	path, ratio = SkinFiles.find(map, "CURSOR")
	t:eq(path, "Cursor.PNG")
	t:eq(ratio, 1)

	-- Subdirectory names arrive from skin.ini with backslashes.
	path = SkinFiles.find(map, "Fonts\\score-5")
	t:eq(path, "fonts/score-5.png")

	-- An explicit extension is stripped, and jpg backgrounds are found.
	path, ratio = SkinFiles.find(map, "menu-background.jpg")
	t:eq(path, "menu-background.jpg")
	t:eq(ratio, 1)

	t:eq(SkinFiles.find(map, "no-such-sprite"), nil)
	t:eq(SkinFiles.find(map, ""), nil)
end

function test.limit_dimensions_crops_oversized(t)
	local w, h = SkinFiles.limitDimensions(4698, 4864, 4094)
	t:eq(w, 4094)
	t:eq(h, 4094)
	w, h = SkinFiles.limitDimensions(100, 50, 4094)
	t:eq(w, 100)
	t:eq(h, 50)
end

function test.ini_settings_parse_prefix_and_glow(t)
	local data = OsuSkinIni.parse([[
[General]
Name: Test
AnimationFramerate: 30
[Colours]
MenuGlow: 145, 191, 255
[Fonts]
ScorePrefix: Fonts\digits
]])
	local prefix, glow, framerate = SkinFiles.iniSettings(data)
	t:eq(prefix, "Fonts/digits")
	t:tdeq(glow, {145 / 255, 191 / 255, 1})
	t:eq(framerate, 30)

	local bare = OsuSkinIni.parse("[General]\nName: Bare\n")
	prefix, glow, framerate = SkinFiles.iniSettings(bare)
	t:eq(prefix, "score")
	t:eq(glow, nil)
	t:eq(framerate, -1)

	local bad_glow = OsuSkinIni.parse("[Colours]\nMenuGlow: soon\n")
	local _, glow2 = SkinFiles.iniSettings(bad_glow)
	t:eq(glow2, nil)
	local oversized_glow = OsuSkinIni.parse("[Colours]\nMenuGlow: 300,0,0\n")
	local _, glow3 = SkinFiles.iniSettings(oversized_glow)
	t:eq(glow3, nil)
	local bad_framerate = OsuSkinIni.parse("[General]\nAnimationFramerate: soon\n")
	local _, _, framerate2 = SkinFiles.iniSettings(bad_framerate)
	t:eq(framerate2, -1)
end

function test.shorten_never_splits_utf8(t)
	t:eq(SkinFiles.shorten("short", 36), "short")
	t:eq(SkinFiles.shorten("12345678901234567890", 10), "12345678..")
	-- Each "é" is two bytes (0xC3 0xA9): an 8-byte cut lands inside the 4th.
	local shortened = SkinFiles.shorten("éééééé", 9)
	t:eq(shortened, "ééé..")
	t:assert(#shortened <= 9, "within the byte budget: " .. #shortened)
end

return test
