local test = {}

-- Needs a real LÖVE window. The skin under test is written into the save
-- directory: sprite overrides (two oversized), a corrupt sprite that
-- must fall back to the builtin one, a custom score prefix, a menu glow and
-- a menu background.
local MOUNT = "userdata/pkg/osu_ui_reborn"
local SKIN = "osu_reborn_test_skin"

local function setup()
	if not love.graphics.isActive() then assert(love.window.setMode(320, 240)) end
	if not pcall(require, "osu_ui_reborn.Resources") then
		package.path = package.path .. ";userdata/pkg/osu_ui_reborn/?.lua"
	end
	return require("osu_ui_reborn.Resources")
end

---@param name string
---@param width integer
---@param height integer
local function writeSprite(name, width, height)
	local data = love.image.newImageData(width, height)
	data:mapPixel(function() return 1, 0, 0.5, 1 end)
	local encoded = data:encode("png")
	assert(love.filesystem.write(SKIN .. "/" .. name, encoded:getString()), "write " .. name)
end

local function removeSkin()
	for _, name in ipairs(love.filesystem.getDirectoryItems(SKIN)) do
		love.filesystem.remove(SKIN .. "/" .. name)
	end
	love.filesystem.remove(SKIN)
end

---@param t testing.T
function test.skin_sprites_override_builtin(t)
	local Resources = setup()
	local ScoreFont = require("osu_ui_reborn.ScoreFont")

	if Resources.loaded then Resources.unload() end
	removeSkin()
	assert(love.filesystem.createDirectory(SKIN))

	Resources.load(MOUNT)
	local builtin_logo_w = Resources.sprites.logo:getWidth()
	local builtin_score0_w, builtin_score0_h = Resources.sprites["score-0"]:getDimensions()
	local builtin_background_w = Resources.images.background:getWidth()
	-- Preload decodes the named sprites up front and skips missing names.
	t:eq(rawget(Resources.sprites, "ranking-A"), nil)
	Resources.loadSprites({"ranking-A", "no-such-sprite"})
	t:assert(rawget(Resources.sprites, "ranking-A") ~= nil, "ranking-A preloaded")
	Resources.unload()

	writeSprite("logo.png", 4, 2)
	writeSprite("star@2x.png", 5000, 10)
	writeSprite("ranking-A@2x.png", 2000, 1000)
	writeSprite("ranking-A.png", 700, 350)
	writeSprite("custom-5.png", 6, 8)
	writeSprite("menu-background.png", 8, 6)
	assert(love.filesystem.write(SKIN .. "/score-0.png", "not a png"))
	assert(love.filesystem.write(SKIN .. "/skin.ini", "[Fonts]\nScorePrefix: custom\n[Colours]\nMenuGlow: 255, 0, 128\n"))

	local ok, err = pcall(function()
		Resources.load(MOUNT, SKIN)
		t:eq(Resources.skin_path, SKIN)
		-- Nothing is decoded at load time: sprites arrive on first use.
		t:eq(Resources.diagnostics.skin_loaded, 0)
		t:eq(rawget(Resources.sprites, "ranking-B"), nil)
		-- The skin's logo replaces the builtin one at its own size and ratio.
		local w, h = Resources.sprites.logo:getDimensions()
		t:eq(w, 4)
		t:eq(h, 2)
		t:assert(w ~= builtin_logo_w, "logo is not the builtin one")
		-- Oversized sprites keep their natural logical size: the 5000x10 @2x
		-- star is logical 2500x5, decoded only now that it was touched.
		w, h = Resources.sprites.star:getDimensions()
		t:eq(w, 2500)
		t:eq(h, 5)
		-- The @2x ranking-A (2000x1000) wins over the 1x file: 1000x500 logical.
		w, h = Resources.sprites["ranking-A"]:getDimensions()
		t:eq(w, 1000)
		t:eq(h, 500)
		t:eq(rawget(Resources.sprites, "ranking-B"), nil)
		-- The corrupt score-0 keeps the builtin sprite.
		w, h = Resources.sprites["score-0"]:getDimensions()
		t:eq(w, builtin_score0_w)
		t:eq(h, builtin_score0_h)
		-- skin.ini values reach the score font and the spectrum colour.
		t:eq(Resources.score_prefix, "custom")
		t:tdeq(Resources.menu_glow, {1, 0, 128 / 255})
		t:eq(ScoreFont.getWidth("5", 1), 6)
		-- The skin's menu-background replaces the main menu background.
		t:eq(Resources.images.background:getWidth(), 8)
		t:assert(Resources.images.background:getWidth() ~= builtin_background_w, "background is not the builtin one")
		-- Load diagnostics record where the time went.
		local diagnostics = assert(Resources.diagnostics)
		t:eq(diagnostics.skin_files, 8)
		t:eq(diagnostics.skin_loaded, 4)
		t:eq(diagnostics.skin_failed, 1)
		t:assert(diagnostics.skin_slowest ~= nil, "a slowest sprite is recorded")
		t:assert(diagnostics.skin_slowest_ms >= 0, "slowest time recorded")
		t:assert(diagnostics.builtin_ms > 0, "builtin decode timed")
		t:assert(diagnostics.skin_ms > 0, "skin decode timed")
		t:assert(diagnostics.total_ms >= diagnostics.skin_ms, "total covers the skin phase")
	end)

	removeSkin()
	Resources.unload()
	Resources.load(MOUNT)
	if not ok then error(err, 0) end
end

---@param t testing.T
function test.skin_menu_back_animation_and_footer_hit_area(t)
	local Resources = setup()

	if Resources.loaded then Resources.unload() end
	removeSkin()
	assert(love.filesystem.createDirectory(SKIN))

	-- Footer sprites shaped like vivian's: a huge decorative idle, a small hover.
	writeSprite("selection-mode.png", 200, 160)
	writeSprite("selection-mode-over.png", 40, 30)
	-- A menu-back animation beside a single menu-back: the animation must win.
	writeSprite("menu-back-0.png", 50, 20)
	writeSprite("menu-back-1.png", 50, 20)
	writeSprite("menu-back-2.png", 50, 20)
	writeSprite("menu-back.png", 90, 90)
	assert(love.filesystem.write(SKIN .. "/skin.ini", "[General]\nAnimationFramerate: 10\n"))

	local ok, err = pcall(function()
		Resources.load(MOUNT, SKIN)
		t:eq(Resources.animation_framerate, 10)
		t:eq(Resources.getSprite("no-such-sprite"), nil)

		local frames = Resources.loadAnimation("menu-back")
		t:eq(#frames, 3)
		local fw, fh = frames[1]:getDimensions()
		t:eq(fw, 50)
		t:eq(fh, 20)

		local View = require("gui.View")
		local BackButton = require("osu_ui_reborn.views.BackButton")
		local back = BackButton(Resources.getFont(20), function() end)
		t:eq(back.width, 0) -- unresolved until laid out, like every view
		local bw, bh = back:getAuthoredSize()
		t:eq(bw, 50)
		t:eq(bh, 20)
		t:eq(back.frame_fps, 10)
		t:assert(back.frames ~= nil, "skin menu-back replaces the default button")

		local root = View()
		root:setSize(400, 400):add(back)
		root:relayout()
		t:eq(back.width, 50)
		back:update(0.25)
		t:assert(back.frames_time >= 0.25, "skin animation clock advances")
		back:draw()
		t:eq(love.graphics.getBlendMode(), "alpha")
		back.hover:snap(1)
		back:draw()
		t:eq(love.graphics.getBlendMode(), "alpha")

		local plain = BackButton(Resources.getFont(20), function() end, false)
		local pw, ph = plain:getAuthoredSize()
		t:eq(pw, 93)
		t:eq(ph, 58)
		t:eq(plain.frames, nil)

		local SpriteButton = require("osu_ui_reborn.views.SpriteButton")
		local button = SpriteButton(
			Resources.sprites["selection-mode"], Resources.sprites["selection-mode-over"], function() end)
		local root2 = View()
		root2:setSize(400, 400):add(button)
		root2:relayout()
		t:eq(button.width, 40)
		t:eq(button.height, 30)
		t:assert(button:isMouseOver(20, 15), "hover sprite area is hittable")
		t:assert(not button:isMouseOver(100, 80), "huge idle sprite area is not hittable")
		t:assert(not button:isMouseOver(20, -50), "idle overflow above the button is not hittable")
		button:draw()
		t:eq(love.graphics.getBlendMode(), "alpha")
	end)

	removeSkin()
	Resources.unload()
	Resources.load(MOUNT)
	if not ok then error(err, 0) end
end

return test
