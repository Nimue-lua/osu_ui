local test = {}

-- Needs a real LÖVE window and the package resources. Run from the repository
-- root, where the package is not mounted: put it on the require path and load
-- the resources from the working tree. Inside the game both are already set up.
local function setup()
	if not love.graphics.isActive() then assert(love.window.setMode(1600, 900)) end
	if not pcall(require, "osu_ui_reborn.Resources") then
		package.path = package.path .. ";userdata/pkg/osu_ui_reborn/?.lua"
	end
	local Resources = require("osu_ui_reborn.Resources")
	if not Resources.loaded then Resources.load("userdata/pkg/osu_ui_reborn") end
	local FakeGameApi = require("rizu.api.fake.FakeGameApi")
	local ScreenManager = require("ui.ScreenManager")
	local MainScreen = require("osu_ui_reborn.screens.MainScreen")
	local manager = ScreenManager()
	local ui = {api = FakeGameApi(), screen_manager = manager}
	local PackageConfig = require("osu_ui_reborn.Config")
	local FakeFilesystem = require("fs.FakeFilesystem")
	ui.config = PackageConfig(FakeFilesystem(), "config.json")
	function ui:getBeat() return self.api.media:getBeat() end
	function ui:ensureScreen(name)
		local screen = self[name]
		assert(screen, name)
		return screen
	end
	function ui:setScreen(screen, keep)
		if ui.transition_overlay then ui.transition_overlay:hidePanels() end
		return manager:setScreen(screen, keep)
	end
	local main = MainScreen(ui)
	ui.main_screen = main
	manager:register(main)
	local TransitionOverlay = require("osu_ui_reborn.screens.TransitionOverlay")
	ui.transition_overlay = TransitionOverlay(ui.api, ui.config)
	manager:setOverlay(ui.transition_overlay)
	manager:resize(1600, 900, 900 / 768)
	love.mouse.setPosition(800, 450)
	return manager, ui, main
end

---@param manager any
---@param seconds number
local function step(manager, seconds)
	for _ = 1, math.ceil(seconds * 60) do
		manager:update(1 / 60)
		love.graphics.clear()
		manager:draw()
		love.graphics.present()
	end
end

---@param t testing.T
function test.main_menu_chrome_and_parallax(t)
	local manager, ui, main = setup()
	ui:setScreen(main)
	step(manager, 0.5)

	t:assert(main.player_info ~= nil, "player card from song select is on the main menu")
	t:eq(main.player_info.username, "Player")
	t:assert(main.general.text:find("beatmaps available", 1, true),
		"general information line: " .. main.general.text)
	t:assert(main.music_control ~= nil, "music controls are on the main menu")
	local chart = ui.api.charts:getSelectedChart()
	t:eq(main.music_control.np_text, ("%s - %s"):format(chart.artist, chart.title),
		"now-playing line names the previewed chart")

	-- The background parallaxes opposite the cursor, as song select's does.
	love.mouse.setPosition(1599, 450)
	step(manager, 0.1)
	t:assert(main.background.parallax_x < -3,
		("background moved opposite the cursor: %s"):format(main.background.parallax_x))
	t:aeq(math.abs(main.background.parallax_y), 0, 0.01)
end

---@param chrome gui.View
---@param sprite gui.Sprite
---@return gui.View?
local function findIcon(chrome, sprite)
	for _, child in ipairs(chrome.children) do
		if child.sprite == sprite then return child end
	end
end

function test.permission_icons_centered_on_bottom_bar(t)
	local manager, ui, main = setup()
	ui:setScreen(main)
	step(manager, 0.5)
	local Resources = require("osu_ui_reborn.Resources")
	local bat = findIcon(main.chrome, Resources.sprites["menu-bat"])
	local subscriber = findIcon(main.chrome, Resources.sprites["menu-subscriber"])
	t:assert(bat ~= nil, "BAT icon on the main menu")
	t:assert(subscriber ~= nil, "supporter icon on the main menu")
	-- Stable centres them 30 (480-high space) above the bottom edge: 48 here.
	-- Tolerance 0.5: layout resolves rects rounded to whole pixels.
	t:aeq(bat.x + bat.width / 2, main.root.width - 80, 0.5, "BAT icon centre x")
	t:aeq(bat.y + bat.height / 2, main.root.height - 48, 0.5, "BAT icon centre y")
	t:aeq(subscriber.x + subscriber.width / 2, main.root.width - 32, 0.5, "supporter icon centre x")
	t:aeq(subscriber.y + subscriber.height / 2, main.root.height - 48, 0.5, "supporter icon centre y")
end

---@param t testing.T
function test.afk_idle_hides_menu_and_wakes(t)
	local manager, ui, main = setup()
	ui:setScreen(main)
	step(manager, 0.5)
	t:eq(main.idle, false)
	t:eq(main.background.target_brightness, 0.4, "awake background dims to stable's 0.4")
	t:assert(main.background.brightness < 0.9, "dimming eased partway in")

	main:advanceMenu()
	t:eq(main.menu, "first")
	step(manager, 0.5)

	-- Six idle seconds: buttons slide away, logo drifts centre, chrome decays.
	step(manager, 6.5)
	t:eq(main.idle, true)
	t:eq(main.background.target_brightness, 1, "idle background is undimmed")
	t:eq(main.buttons_layer.enabled, false, "tier buttons take no input while idle")
	t:eq(main.logo.slide.target, 0, "logo heading back to the centre")
	t:assert(main.chrome_alpha < 1, "overlay decaying while idle")

	-- A logo click while idle only wakes (stable's CheckIdle), tier kept.
	main:advanceMenu()
	t:eq(main.idle, false)
	t:eq(main.menu, "first", "the waking click does not advance the tier")
	t:eq(main.buttons_layer.enabled, true)
	t:eq(main.logo.slide.target, 1, "logo returns to the open position")

	-- Idle again, then cursor movement wakes.
	step(manager, 6.5)
	t:eq(main.idle, true)
	love.mouse.setPosition(1000, 450)
	step(manager, 0.1)
	t:eq(main.idle, false, "cursor movement wakes")
end

---@param t testing.T
function test.music_control_buttons(t)
	local manager, ui, main = setup()
	ui:setScreen(main)
	step(manager, 0.5)
	local media = ui.api.media
	local control = main.music_control
	-- Buttons in stable's left-to-right order: prev, play, pause, stop, next, info, list.
	local prev, play, pause, stop, next_button = unpack(control.children)

	pause:onMouseClick({button = 1})
	t:eq(media:isPaused(), true, "pause button pauses the preview")
	pause:onMouseClick({button = 1})
	t:eq(media:isPaused(), true, "pausing a paused preview does nothing")
	play:onMouseClick({button = 1})
	t:eq(media:isPaused(), false, "play button resumes the preview")

	local random_calls = 0
	ui.api.charts.selectRandomSet = function() random_calls = random_calls + 1 end
	next_button:onMouseClick({button = 1})
	t:eq(random_calls, 1, "next button selects a random set")

	local _, _, finish = media:getPreviewTime()
	stop:onMouseClick({button = 1})
	t:eq(media:isPreviewActive(), false, "stop button stops the preview")
	play:onMouseClick({button = 1})
	t:eq(media:isPreviewActive(), true, "play restarts a stopped preview")

	-- Seeking the middle of the bar lands halfway through the preview.
	local px, py = control.world_transform:transformPoint(2 + 107, 68)
	control:seekAt(px, py)
	t:aeq(media:getPreviewTime(), finish / 2, 0.01, "seek to the middle of the bar")
	t:assert(control:isOverProgress(px, py), "middle of the bar is over the progress")

	local undo_calls = 0
	ui.api.charts.undoRandomSet = function() undo_calls = undo_calls + 1 end
	prev:onMouseClick({button = 1})
	t:eq(undo_calls, 1, "previous button undoes the random pick")
end

return test
