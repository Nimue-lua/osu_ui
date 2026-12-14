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
	local SongSelect = require("osu_ui_reborn.screens.SongSelect")
	local manager = ScreenManager()
	local ui = {api = FakeGameApi(), screen_manager = manager}
	local PackageConfig = require("osu_ui_reborn.Config")
	local FakeFilesystem = require("fs.FakeFilesystem")
	ui.config = PackageConfig(FakeFilesystem(), "config.json")
	function ui:getBeat() return self.api.media:getBeat() end
	function ui:setScreen(screen, keep) return manager:setScreen(screen, keep) end
	function ui:loadSelectedChart() end
	function ui:openScore() end
	local main = MainScreen(ui)
	local select = SongSelect(ui)
	ui.main_screen, ui.song_select = main, select
	manager:registerAll({main, select})
	local TransitionOverlay = require("osu_ui_reborn.screens.TransitionOverlay")
	ui.transition_overlay = TransitionOverlay()
	manager:setOverlay(ui.transition_overlay)
	manager:resize(1600, 900, 900 / 768)
	return manager, ui, main, select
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
function test.main_to_select_fades_to_black(t)
	local manager, ui, main, select = setup()
	local overlay = ui.transition_overlay
	manager:setScreen(main)
	step(manager, 1)
	t:eq(main.root.opacity, 1)
	t:eq(overlay.level, 0)

	main:advanceMenu()
	main:openSongSelect()
	step(manager, 0.1)
	-- Still on the menu, fading to black; select has not taken over yet.
	t:eq(manager.input_screen, main, "still on the main menu mid-fade")
	t:assert(overlay.level > 0.3 and overlay.level < 1, "fading to black")
	t:eq(main.root.opacity, 1, "no crossfade of the menu itself")

	step(manager, 0.2)
	t:eq(manager.input_screen, select, "switched to select at black")
	t:eq(manager:getVisibleIndex(main), nil, "main screen hidden after the switch")
	t:assert(overlay.level > 0 and overlay.level < 1, "fading back in")
	t:assert(select.root.opacity > 0 and select.root.opacity < 1, "select screen fades in")
	t:assert(select.top.offset_y < 0, "select top bar slides in from above")
	t:assert(select.bottom.offset_y > 0, "select bottom bar slides in from below")
	t:assert(select.logo.offset_y > 0, "select logo slides in with the bottom bar")
	t:assert(select.chart_tree.offset_x > 0, "chart tree slides in from the right")
	t:assert(select.score_list.offset_x < 0, "score list slides in from the left")
	t:eq(main.menu, "closed", "main menu closed on exit")

	step(manager, 1)
	t:eq(overlay.level, 0)
	t:eq(overlay.phase, "idle")
	t:eq(select.root.opacity, 1)
	t:eq(select.top.offset_y, 0)
	t:eq(select.bottom.offset_y, 0)
	t:eq(select.logo.offset_y, 0)
	t:eq(select.chart_tree.offset_x, 0)
	t:eq(select.score_list.offset_x, 0)
	-- The diff table and mods line ride the bottom bar and keep their places: the diff
	-- table's bottom edge is 663 and the mods line's top is 633 in the 768-high space,
	-- scaled to the 900-high window.
	local _, diff_y = select.diff_table:getWorldPosition()
	t:aeq(diff_y, (663 - select.diff_table.height) * 900 / 768, 1)
	local _, mods_y = select.mods_line:getWorldPosition()
	t:aeq(mods_y, 633 * 900 / 768, 1)
end

---@param t testing.T
function test.select_back_to_main_fades_to_black(t)
	local manager, ui, main, select = setup()
	local overlay = ui.transition_overlay
	manager:setScreen(select)
	step(manager, 1)
	t:eq(select.root.opacity, 1)

	select:back()
	step(manager, 0.1)
	t:eq(manager.input_screen, select, "still on select mid-fade")
	t:assert(overlay.level > 0.3 and overlay.level < 1, "fading to black")
	t:eq(overlay.blocker.visible, true, "input blocked while fading out")
	t:eq(overlay:receive({name = "keypressed"}), true)

	step(manager, 0.2)
	t:eq(manager.input_screen, main, "switched to the main menu at black")
	t:eq(manager:getVisibleIndex(select), nil, "select screen hidden after the switch")
	t:assert(overlay.level > 0 and overlay.level < 1, "fading back in")
	-- The entering screen is usable right away, not only once the fade ends.
	t:eq(overlay.phase, "in")
	t:eq(overlay.blocker.visible, false, "input passes during fade-in")
	t:eq(overlay:receive({name = "keypressed"}), false)
	t:assert(main.root.opacity > 0 and main.root.opacity < 1, "main screen fades in")

	step(manager, 1)
	t:eq(overlay.phase, "idle")
	t:eq(main.root.opacity, 1)
end

---@param t testing.T
function test.tree_fades_out_and_back(t)
	local manager, ui, main, select = setup()
	manager:setScreen(select)
	step(manager, 1)
	local tree = select.chart_tree
	t:eq(tree.list_alpha, 1)

	-- What a search, sort or grouping change triggers ahead of the new list.
	tree:fadeOut()
	step(manager, 0.2)
	t:eq(tree.list_alpha, 0, "tree faded out")

	-- No new list follows: it must fade back in, not stay invisible.
	step(manager, 1.5)
	t:assert(tree.list_alpha > 0.5, "tree faded back in without a sets_changed")
	t:eq(tree.list_fading_out, false)
end

---@param t testing.T
function test.chart_tree_wheel_matches_stable(t)
	local manager, ui, main, select = setup()
	local tree = select.chart_tree
	manager:setScreen(select)
	step(manager, 1)
	local before = tree.scroll_current

	-- One notch from rest: stable adds 0.4 (480-space px/ms) at decay 0.994/ms,
	-- which glides 0.4 / -ln(0.994) = 66.5 stable px = 106 of ours.
	tree:onScroll({direction_y = -1})
	t:aeq(tree.scroll_v, 0.4, 0.001)
	t:aeq(tree.scroll_decay, 0.994, 0.0001)
	step(manager, 1)
	t:aeq(tree.scroll_current - before, 106, 8, "one notch glides about 1.4 rows")
	t:eq(tree.scroll_v, 0, "velocity died out")

	-- Repeated notches accelerate: each adds 0.4 * (1 + min(|v| / 2, 5)).
	local before = tree.scroll_current
	for _ = 1, 10 do
		tree:onScroll({direction_y = -1})
	end
	t:assert(tree.scroll_v > 10, "wheel flicks build velocity")
	step(manager, 1.5)
	local travelled = tree.scroll_current - before
	t:assert(travelled > 2000, "flick travelled far: " .. travelled)

	-- Wheeling back up decelerates and returns towards the top.
	for _ = 1, 10 do
		tree:onScroll({direction_y = 1})
	end
	step(manager, 1.5)
	t:assert(tree.scroll_current < travelled, "wheeled back up")
	t:assert(tree.scroll_current >= 0, "clamped at the top")
end

---@param t testing.T
function test.select_background_dim_flash_and_reveal(t)
	local manager, ui, main, select = setup()
	manager:setScreen(select)

	-- The chart preview (video + notes) sits fullscreen above the background
	-- image, under the dim.
	local order = {}
	for i, child in ipairs(select.root.children) do
		order[child] = i
	end
	t:assert(select.chart_preview ~= nil, "chart preview exists")
	t:assert(order[select.background] < order[select.chart_preview], "preview above background")
	t:assert(order[select.chart_preview] < order[select.dim], "preview under dim")

	-- The dim has not started yet on entry.
	t:eq(select.dim_alpha, 0)

	step(manager, 0.25)
	t:assert(select.chart_preview.preview_canvas ~= nil, "chart preview canvas created")
	-- Dim eases toward osu!'s 0.4 but is not there yet; the flash (0.1 at entry) is halfway out.
	t:assert(select.dim_alpha > 0.12 and select.dim_alpha < 0.25, "dim eased partway")
	t:aeq(select.flash.opacity, 0.05, 0.01)
	-- The Chart info reveals line by line, each starting after its delay.
	local alphas = select.header.alphas
	t:aeq(alphas[1], 0.625, 0.02)
	t:aeq(alphas[2], 0.375, 0.02)
	t:aeq(alphas[3], 0.125, 0.02)
	t:aeq(alphas[4], 0.1, 0.02)
	t:eq(alphas[5], 0, "last line has not started revealing")

	step(manager, 1.25)
	t:aeq(select.dim_alpha, 0.4, 0.03, "dim reached osu!'s level")
	t:eq(select.flash.opacity, 0, "flash faded out")
	for i = 1, 5 do
		t:eq(select.header.alphas[i], 1, "line " .. i .. " revealed")
	end

	-- Parallax: 1.01 overscan, and the offset sits opposite the cursor.
	local background = select.background
	t:eq(background.parallax_scale, 1.01)
	local mouse_x, mouse_y = love.mouse.getPosition()
	local local_x, local_y = background.world_transform:inverseTransformPoint(mouse_x, mouse_y)
	local norm_x = math.max(-1, math.min(1, local_x / background.width * 2 - 1))
	local norm_y = math.max(-1, math.min(1, local_y / background.height * 2 - 1))
	t:aeq(background.parallax_x, -norm_x * (background.width / background.height) * 768 / 360, 0.01)
	t:aeq(background.parallax_y, -norm_y * 768 / 360, 0.01)
end

---@param t testing.T
function test.loading_spinner(t)
	local manager, ui, main, select = setup()
	local overlay = ui.transition_overlay
	manager:setScreen(select)
	step(manager, 0.5)

	t:assert(overlay:beginLoading(), "loading started")
	step(manager, 0.5)
	t:eq(overlay.level, 0, "no black fade for loading")
	t:eq(overlay.blocker.visible, true, "input blocked while loading")
	t:eq(overlay.spinner_alpha, 0, "spinner waits a second before fading in")

	step(manager, 1)
	t:assert(overlay.spinner_alpha > 0.5, "spinner faded in while loading")
	t:assert(overlay.spinner_angle > 4, "spinner rotated while loading")
	t:eq(overlay.spinner_scale, 1, "spinner scale intro finished")
	t:assert(overlay.spinner_colour ~= nil, "spinner has a colour")

	local alpha_before = overlay.spinner_alpha
	overlay:fadeFromBlack()
	step(manager, 0.25)
	t:assert(overlay.spinner_alpha < alpha_before, "spinner fading out")

	step(manager, 0.5)
	t:eq(overlay.phase, "idle")
	t:eq(overlay.level, 0)
	t:eq(overlay.spinner_alpha, 0)
	t:eq(overlay.spinner_active, false)
end

-- The real UserInterface on the fake API (FakePlay fails to start by default).
---@return any ui
---@return any manager
local function setupUi()
	setup() -- Loads the package resources from the working tree.
	local UserInterface = require("osu_ui_reborn.UserInterface")
	local FakeGameApi = require("rizu.api.fake.FakeGameApi")
	local ui = UserInterface({api = FakeGameApi()} --[[@as sphere.GameController]], "")
	ui:load()
	return ui, ui.screen_manager
end

---@param t testing.T
function test.main_logo_reappears_centred(t)
	local manager, ui, main, select = setup()
	manager:setScreen(main)
	step(manager, 1)

	main:advanceMenu()
	step(manager, 0.1)
	t:assert(main.logo.slide:get() > 0.1, "logo sliding to the open position")

	main:openSongSelect()
	step(manager, 1.5)
	select:back()
	step(manager, 0.25)
	t:eq(manager.input_screen, main)
	-- The slide spring froze when the menu was hidden; entering must snap it
	-- back to the centre instead of resuming the slide.
	t:aeq(main.logo.slide:get(), 0, 0.05, "logo centred on return")
end

---@param t testing.T
function test.player_info_online_stats(t)
	local manager, ui, main, select = setup()
	local info = select.player_info
	local PackageConfig = require("osu_ui_reborn.Config")
	manager:setScreen(select)
	step(manager, 0.5)

	-- Default source: the first global leaderboard, whatever the score
	-- source and selected Chart are.
	t:eq(info.has_stats, true)
	t:eq(info.performance_text, "Performance:31.70 RIZU")
	t:eq(info.accuracy_text, "Accuracy:96.50%")
	t:eq(info.level_text, "Lv52")
	t:eq(info.rank_text, "#42")

	ui.api.scores:setSource("online")
	ui.api.scores:setSource("local")
	step(manager, 0.2)
	t:eq(info.performance_text, "Performance:31.70 RIZU", "score source does not drive the card")
	t:eq(info.rank_text, "#42")

	-- The config picker can point the card at the local profile instead:
	-- no rank there, and the level faked from its play count.
	ui.config:setString(PackageConfig.keys.stats_source, "local")
	step(manager, 0.2)
	t:eq(info.performance_text, "Performance:32.87 RIZU")
	t:eq(info.accuracy_text, "Accuracy:96.84%")
	t:eq(info.level_text, "Lv86")
	t:eq(info.rank_text, "", "no rank on the local leaderboard")

	-- The Hidden source hides the statistics again.
	ui.config:setString(PackageConfig.keys.stats_source, "hidden")
	t:eq(info.has_stats, false)
	ui.config:setString(PackageConfig.keys.stats_source, "online:1")
	t:eq(info.has_stats, true, "statistics return when unhidden")
	t:eq(info.rank_text, "#42")
end

---@param t testing.T
function test.load_selected_chart_exits_select_under_spinner(t)
	local ui, manager = setupUi()
	local select = ui.song_select
	manager:setScreen(select)
	step(manager, 1)

	local Screen = require("gui.Screen")
	local DummyScreen = Screen + {}
	local dummy = DummyScreen()
	manager:register(dummy)
	ui.gameplay = dummy
	local finish_load ---@type fun(ok: boolean, err: string?)?
	ui.api.play.start = function(_, _, f) finish_load = f end

	ui:loadSelectedChart(false)
	step(manager, 0.1)
	-- No fade to black: select plays its exit animation under the spinner.
	t:eq(manager.input_screen, select, "still on select while it exits")
	t:eq(ui.transition_overlay.level, 0, "no black fade")
	t:assert(ui.transition_overlay.spinner_active, "spinner started")
	t:assert(select.root.opacity < 1, "select fading out")
	t:assert(select.top.offset_y < 0, "top bar sliding out upward")
	t:assert(select.chart_tree.offset_x > 0, "chart tree sliding out to the right")

	step(manager, 1.2)
	t:assert(ui.transition_overlay.spinner_alpha > 0.5, "spinner faded in while loading")

	finish_load(true)
	step(manager, 0.1)
	t:eq(manager.input_screen, dummy, "switched to gameplay once loaded")
	step(manager, 1)
	t:eq(ui.transition_overlay.phase, "idle")
	t:eq(ui.transition_overlay.level, 0)
end

---@param t testing.T
function test.load_selected_chart_error_reenters_select(t)
	local ui, manager = setupUi()
	local select = ui.song_select
	manager:setScreen(select)
	step(manager, 1)

	local finish_load ---@type fun(ok: boolean, err: string?)?
	ui.api.play.start = function(_, _, f) finish_load = f end

	ui:loadSelectedChart(false)
	step(manager, 0.5)
	finish_load(false, "no chart")
	step(manager, 0.1)
	-- Select re-enters (slides back in) and shows why the load failed.
	t:eq(manager.input_screen, select, "back on select after the failure")
	t:assert(select.root.opacity < 1, "select fading back in")
	t:assert(select.top.offset_y < 0, "top bar sliding back in from above")
	t:assert(select.error_label.text ~= "", "the failure is shown")
	step(manager, 1)
	t:eq(ui.transition_overlay.phase, "idle")
end

---@param t testing.T
function test.ctrl_o_toggles_settings(t)
	local manager, ui, main, select = setup()
	---@type gui.ModifierKeys
	local ctrl = {control = true, shift = false, alt = false, super = false}
	local ctrl_o = {name = "keypressed", "o"}

	manager:setScreen(main)
	step(manager, 0.5)
	t:eq(main.settings_overlay.open, false)
	main:receive(ctrl_o, ctrl)
	t:eq(main.settings_overlay.open, true, "Ctrl+O opens the panel in the main menu")
	main:receive(ctrl_o, ctrl)
	t:eq(main.settings_overlay.open, false, "Ctrl+O again closes it")

	main:receive(ctrl_o, ctrl)
	t:eq(main.settings_overlay.open, true)
	main:openSongSelect()
	t:eq(main.settings_overlay.open, false, "opening song select hides the main menu panel")
	step(manager, 1)
	t:eq(manager.input_screen, select)

	t:eq(select.settings_overlay.open, false)
	select:receive(ctrl_o, ctrl)
	t:eq(select.settings_overlay.open, true, "Ctrl+O opens the panel in song select")
	select:receive(ctrl_o, ctrl)
	t:eq(select.settings_overlay.open, false, "Ctrl+O again closes it")
end

return test
