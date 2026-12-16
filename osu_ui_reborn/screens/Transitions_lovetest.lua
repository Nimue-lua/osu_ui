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
	function ui:ensureScreen(name)
		local screen = self[name]
		assert(screen, name)
		return screen
	end
	-- As the real UserInterface does: navigation closes any panel.
	function ui:setScreen(screen, keep)
		if ui.transition_overlay then ui.transition_overlay:hidePanels() end
		return manager:setScreen(screen, keep)
	end
	function ui:loadSelectedChart() end
	function ui:openScore() end
	local main = MainScreen(ui)
	local select = SongSelect(ui)
	ui.main_screen, ui.song_select = main, select
	manager:registerAll({main, select})
	local TransitionOverlay = require("osu_ui_reborn.screens.TransitionOverlay")
	ui.transition_overlay = TransitionOverlay(ui.api, ui.config)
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
	local _, diff_y = select.bottom_bar.diff_table:getWorldPosition()
	t:aeq(diff_y, (663 - select.bottom_bar.diff_table.height) * 900 / 768, 1)
	local _, mods_y = select.bottom_bar.mods_line:getWorldPosition()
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

	-- The video stays fullscreen in the background, under the dim; the
	-- notes preview is a small window above the dim, so the dim does not
	-- darken the notes.
	local order = {}
	for i, child in ipairs(select.root.children) do
		order[child] = i
	end
	t:assert(select.background_video ~= nil, "background video exists")
	t:assert(order[select.background] < order[select.background_video], "video above background image")
	t:assert(order[select.background_video] < order[select.dim], "video under dim")
	t:assert(select.chart_preview ~= nil, "chart preview exists")
	t:assert(order[select.dim] < order[select.chart_preview], "preview above dim")
	t:eq(select.chart_preview.bga_renderer, nil, "preview window draws no video")

	-- The dim has not started yet on entry.
	t:eq(select.dim_alpha, 0)

	step(manager, 0.25)
	t:assert(select.chart_preview.preview_canvas ~= nil, "chart preview canvas created")
	t:aeq(select.background_video.width, select.root.width, 1, "video fills the screen width")
	t:aeq(select.background_video.height, select.root.height, 1, "video fills the screen height")
	t:assert(select.chart_preview.width < select.root.width, "preview window is smaller than the screen")
	-- Dim eases toward osu!'s 0.4 but is not there yet; the flash (0.1 at entry) is halfway out.
	t:assert(select.dim_alpha > 0.12 and select.dim_alpha < 0.25, "dim eased partway")
	t:aeq(select.flash.opacity, 0.05, 0.01)
	-- The Chart info reveals line by line, each starting after its delay.
	local alphas = select.top_bar.header.alphas
	t:aeq(alphas[1], 0.625, 0.02)
	t:aeq(alphas[2], 0.375, 0.02)
	t:aeq(alphas[3], 0.125, 0.02)
	t:aeq(alphas[4], 0.1, 0.02)
	t:eq(alphas[5], 0, "last line has not started revealing")

	step(manager, 1.25)
	t:aeq(select.dim_alpha, 0.4, 0.03, "dim reached osu!'s level")
	t:eq(select.flash.opacity, 0, "flash faded out")
	for i = 1, 5 do
		t:eq(select.top_bar.header.alphas[i], 1, "line " .. i .. " revealed")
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
function test.chart_preview_window_drags_and_resizes(t)
	local manager, _, _, select = setup()
	manager:setScreen(select)
	step(manager, 1)
	local preview = select.chart_preview
	t:assert(preview.handles_mouse_input, "preview window handles mouse input")

	local start_x, start_y = preview.x, preview.y
	local start_width, start_height = preview.width, preview.height
	t:assert(start_width > 0 and start_height > 0, "preview window has a size")

	---@param local_x number
	---@param local_y number
	---@return number screen_x
	---@return number screen_y
	local function toScreen(local_x, local_y)
		return preview.world_transform:transformPoint(local_x, local_y)
	end

	-- Dragging the interior moves the window.
	local cx, cy = toScreen(start_width / 2, start_height / 2)
	local tx, ty = toScreen(start_width / 2 + 40, start_height / 2 + 30)
	t:eq(preview:onMouseDown({button = 1, x = cx, y = cy}), true, "interior press starts a window drag")
	t:eq(preview:onDragStart({button = 1, x = tx, y = ty, press_x = cx, press_y = cy}), true)
	t:eq(preview:onDrag({button = 1, x = tx, y = ty}), true)
	preview:onDragEnd({button = 1, x = tx, y = ty})
	step(manager, 0.1)
	t:aeq(preview.x, start_x + 40, 1, "dragging the interior moves the window")
	t:aeq(preview.y, start_y + 30, 1)
	t:aeq(preview.width, start_width, 1, "moving keeps the size")

	-- Dragging the bottom-right corner resizes from that corner.
	local bx, by = toScreen(preview.width - 2, preview.height - 2)
	local rx, ry = toScreen(preview.width - 2 + 30, preview.height - 2 + 20)
	preview:onMouseDown({button = 1, x = bx, y = by})
	preview:onDragStart({button = 1, x = rx, y = ry, press_x = bx, press_y = by})
	preview:onDragEnd({button = 1, x = rx, y = ry})
	step(manager, 0.1)
	t:aeq(preview.width, start_width + 30, 1, "corner drag widens the window")
	t:aeq(preview.height, start_height + 20, 1, "corner drag heightens the window")
	t:aeq(preview.x, start_x + 40, 1, "corner resize keeps the position")

	-- Dragging the left edge (even diagonally) resizes while the right edge
	-- stays put and the vertical position and height do not move.
	local right = preview.x + preview.width
	local lx, ly = toScreen(2, preview.height / 2)
	local mx, my = toScreen(2 + 25, preview.height / 2 + 18)
	preview:onMouseDown({button = 1, x = lx, y = ly})
	preview:onDragStart({button = 1, x = mx, y = my, press_x = lx, press_y = ly})
	preview:onDragEnd({button = 1, x = mx, y = my})
	step(manager, 0.1)
	t:aeq(preview.x + preview.width, right, 1, "left edge resize keeps the right edge")
	t:aeq(preview.width, start_width + 30 - 25, 1, "left edge drag narrows the window")
	t:aeq(preview.y, start_y + 30, 1, "left edge drag does not move the window vertically")
	t:aeq(preview.height, start_height + 20, 1, "left edge drag keeps the height")

	-- Dragging the bottom edge (even diagonally) resizes while the
	-- horizontal position and width do not move.
	local ux, uy = toScreen(preview.width / 2, preview.height - 2)
	local vx, vy = toScreen(preview.width / 2 + 22, preview.height - 2 + 15)
	preview:onMouseDown({button = 1, x = ux, y = uy})
	preview:onDragStart({button = 1, x = vx, y = vy, press_x = ux, press_y = uy})
	preview:onDragEnd({button = 1, x = vx, y = vy})
	step(manager, 0.1)
	t:aeq(preview.height, start_height + 20 + 15, 1, "bottom edge drag heightens the window")
	t:aeq(preview.width, start_width + 30 - 25, 1, "bottom edge drag keeps the width")
	t:aeq(preview.x, right - (start_width + 30 - 25), 1, "bottom edge drag does not move the window horizontally")
	t:aeq(preview.y, start_y + 30, 1, "bottom edge resize keeps the position")

	-- The right button does not grab the window.
	t:eq(preview:onMouseDown({button = 2, x = cx, y = cy}), nil, "right button ignores the window")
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
	local info = select.bottom_bar.player_info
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
	local select = ui:ensureScreen("song_select")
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
	local select = ui:ensureScreen("song_select")
	manager:setScreen(select)
	step(manager, 1)

	local finish_load ---@type fun(ok: boolean, err: string?)?
	ui.api.play.start = function(_, _, f) finish_load = f end

	ui:loadSelectedChart(false)
	step(manager, 0.5)
	finish_load(false, "no chart")
	step(manager, 0.1)
	-- Select re-enters (slides back in) and the failure is posted as a notification.
	t:eq(manager.input_screen, select, "back on select after the failure")
	t:assert(select.root.opacity < 1, "select fading back in")
	t:assert(select.top.offset_y < 0, "top bar sliding back in from above")
	t:assert(ui.transition_overlay.notification_toast.text:find("no chart", 1, true),
		"the failure is shown: " .. ui.transition_overlay.notification_toast.text)
	step(manager, 1)
	t:eq(ui.transition_overlay.phase, "idle")
end

---@param t testing.T
function test.ctrl_o_toggles_settings(t)
	local manager, ui, main, select = setup()
	local panel = ui.transition_overlay.settings_panel
	---@type gui.ModifierKeys
	local ctrl = {control = true, shift = false, alt = false, super = false}
	local ctrl_o = {name = "keypressed", "o"}

	-- One shared panel, toggled by the overlay owner through the manager.
	manager:setScreen(main)
	step(manager, 0.5)
	t:eq(panel.open, false)
	manager:receive(ctrl_o, ctrl)
	t:eq(panel.open, true, "Ctrl+O opens the panel in the main menu")
	t:eq(ui.transition_overlay.active_modal, nil, "the settings panel is an overlay, not a modal")
	t:eq(ui.transition_overlay.modal_blocker.visible, false, "no full-screen blocker behind the settings overlay")
	manager:receive(ctrl_o, ctrl)
	t:eq(panel.open, false, "Ctrl+O again closes it")

	manager:receive(ctrl_o, ctrl)
	t:eq(panel.open, true)
	main:openSongSelect()
	step(manager, 1)
	t:eq(manager.input_screen, select)
	t:eq(panel.open, false, "navigation closes the panel")

	manager:receive(ctrl_o, ctrl)
	t:eq(panel.open, true, "Ctrl+O opens the panel in song select")
	manager:receive(ctrl_o, ctrl)
	t:eq(panel.open, false, "Ctrl+O again closes it")
end

---@param t testing.T
function test.settings_overlay_leaves_screen_below_usable(t)
	local ui, manager = setupUi()
	local select = ui:ensureScreen("song_select")
	local panel = ui.transition_overlay.settings_panel
	manager:setScreen(select)
	step(manager, 1)

	local starts = 0
	ui.api.play.start = function(_, _, f)
		starts = starts + 1
		f(false, "no chart")
	end
	---@type gui.ModifierKeys
	local ctrl = {control = true, shift = false, alt = false, super = false}
	---@type gui.ModifierKeys
	local none = {control = false, shift = false, alt = false, super = false}
	local function send(event, mods)
		ui:receive(event, mods)
		ui:update(1 / 60)
	end

	send({name = "keypressed", "o"}, ctrl)
	t:eq(panel.open, true, "Ctrl+O through the queue opens the shared panel")
	t:eq(ui.transition_overlay.active_modal, nil, "the settings panel is not a modal")
	step(manager, 0.6)

	send({name = "textinput", "vsync"}, none)
	t:eq(panel.search, "vsync", "typed into the panel search")
	t:eq(select.search, "", "chart search untouched")

	send({name = "keypressed", "return"}, none)
	t:eq(starts, 1, "Enter still starts play behind the overlay")
	-- The failed load re-enters select; let its slide-in finish so the tree
	-- is back at rest (off-screen views are culled from input).
	step(manager, 1)

	-- Down from the only chart of the first set moves on into the next set.
	local set_index = ui.api.charts:getSelectedSetIndex()
	send({name = "keypressed", "down"}, none)
	t:eq(ui.api.charts:getSelectedSetIndex(), set_index + 1, "arrows still navigate the list behind the overlay")

	-- Pointer outside the panel's rect (~40% of the width) reaches the chart
	-- list; inside it the panel itself is hit. Neither needs a blocker.
	local Inputs = require("gui.input.Inputs")
	local function hits_at(x, y)
		local inputs = Inputs()
		inputs:beginFrame(x, y)
		manager:acceptInputs(inputs)
		return inputs.mouse_hits
	end
	local function is_hit(hits, view)
		for _, hit in ipairs(hits) do
			if hit == view then return true end
		end
		return false
	end
	local outside = hits_at(1200, 450)
	t:assert(is_hit(outside, select.chart_tree), "chart list is hit outside the overlay")
	t:assert(not is_hit(outside, panel), "overlay is not hit outside its rect")
	t:assert(not is_hit(outside, ui.transition_overlay.modal_blocker), "no blocker outside the overlay")
	local inside = hits_at(100, 450)
	t:assert(is_hit(inside, panel), "overlay is hit inside its rect")
	t:assert(not is_hit(inside, ui.transition_overlay.modal_blocker), "no blocker inside the overlay either")

	send({name = "keypressed", "escape"}, none)
	t:eq(panel.search, "", "first Escape clears the panel search")
	t:eq(panel.open, true, "panel still open")
	t:eq(manager.input_screen, select, "still on select")

	send({name = "keypressed", "escape"}, none)
	t:eq(panel.open, false, "second Escape closes the panel")
	t:eq(manager.input_screen, select, "closing the panel does not navigate back")

	send({name = "keypressed", "escape"}, none)
	t:eq(ui.transition_overlay.phase, "out", "Escape now leaves select")
end

---@param t testing.T
function test.mods_modal_syncs_line_and_preview(t)
	local manager, ui, main, select = setup()
	manager:setScreen(select)
	step(manager, 0.5)
	local overlay = ui.transition_overlay
	local mods = overlay.mods_panel
	t:assert(mods ~= nil, "mods panel exists")

	local Localization = require("osu_ui_reborn.Localization")
	t:eq(Localization():get("General_Cancel"), "Cancel", "the legacy localization files load")
	t:eq(Localization("es.txt"):get("General_Cancel"), "Cancelar", "the Spanish file loads over English")

	overlay:showMods()
	t:eq(mods.open, true)
	t:eq(overlay.active_modal, mods)
	t:eq(overlay.modal_blocker.visible, true, "a true modal still blocks the screen behind it")
	t:eq(overlay.modal_dim.visible, true, "the dim covers the fullscreen behind a modal")
	t:eq(overlay.modal_description.visible, true, "the description shows at the top-left")
	t:eq(overlay.modal_description.text:sub(1, 4), "Mods")
	t:assert(mods.opacity < 1, "the panel fades in")
	t:assert(overlay.modal_dim.opacity < 1, "the dim fades in with the panel")
	t:assert(overlay.modal_description.opacity < 1, "the description fades in with the panel")

	t:eq(ui.api.play:getToggle("constant_scroll"), false)
	mods.checkboxes["constant_scroll"]:onMouseClick({button = 1})
	t:eq(ui.api.play:getToggle("constant_scroll"), true, "checkbox writes through to api.play")

	local slider = mods.rate_slider
	local _, _, _, step_value = ui.api.play:getRateValue()
	slider:setValue(slider.element.value + step_value)
	t:aeq(ui.api.play:getRate(), 1.05, 0.001)

	-- Available rows add mutators and the applied list follows.
	local mirror = mods.available_rows["Mirror"]
	t:assert(mirror ~= nil, "Mirror is offered")
	mirror:onMouseClick({button = 1})
	t:eq(ui.api.play:getMutatorCount(), 1, "available row adds the mutator")
	t:eq(mods.selected_rows[1].mutator, ui.api.play:getMutators()[1], "applied list shows it")

	mods.available_rows["Shift"]:onMouseClick({button = 1})
	t:eq(ui.api.play:getMutatorCount(), 2)
	local row = mods.selected_rows[2]
	local increase
	for _, child in ipairs(row.children) do
		if child.direction == 1 then increase = child end
	end
	t:assert(increase ~= nil, "Shift has a value stepper")
	increase:onMouseClick({button = 1})
	t:eq(ui.api.play:getMutators()[2].value, 2, "stepper changes the value")

	mods.selected_rows[2]:onMouseDown({button = 2})
	t:eq(ui.api.play:getMutatorCount(), 1, "right-click removes the mutator")

	mods.selected_rows[1]:onMouseClick({button = 1})
	t:eq(ui.api.play:getMutatorPosition(), 1, "left-click moves the insertion point")

	t:assert(select.bottom_bar.mods_line.text:sub(1, 4) == "1.05", "mods line shows the new rate: " .. select.bottom_bar.mods_line.text)

	mods:onKeyDown({key = "1"})
	t:eq(ui.api.play:getMutatorCount(), 0, "1 resets all mods")
	t:aeq(ui.api.play:getRate(), 1, 0.01, "and returns the rate to 1x")

	step(manager, 0.5)
	t:eq(mods.opacity, 1, "the panel finished fading in")
	t:eq(overlay.modal_dim.opacity, 1, "the dim finished fading in with the panel")
	t:eq(overlay.modal_description.opacity, 1, "the description finished fading in with the panel")

	mods:onKeyDown({key = "2"})
	t:eq(mods.open, false, "2 cancels")
	t:eq(overlay.modal_blocker.visible, false, "closing the modal lifts the blocker")
	step(manager, 0.3)
	t:eq(overlay.modal_dim.visible, false, "closing the modal lifts the fullscreen dim")
	t:eq(mods.visible, false, "the panel faded out")
end

---@param t testing.T
function test.inputs_modal_binds_and_clears(t)
	local manager, ui, main, select = setup()
	manager:setScreen(select)
	step(manager, 0.5)
	local overlay = ui.transition_overlay
	local inputs = overlay.inputs_panel
	t:assert(inputs ~= nil, "inputs panel exists")

	overlay:showInputs()
	t:eq(inputs.open, true)
	t:eq(overlay.active_modal, inputs)
	t:eq(overlay.modal_dim.visible, true, "the dim covers the fullscreen behind the modal")
	t:eq(inputs.mode, "4key")
	t:eq(#inputs.columns, 4)

	local function press(key, extra)
		local event = {key = key, scancode = key, device = "keyboard", device_id = 1}
		for name, value in pairs(extra or {}) do
			event[name] = value
		end
		inputs:onKeyDown(event)
	end

	press("d")
	t:eq(ui.api.input:getBinding("4key", "key1", 1), "d", "a press binds the highlighted cell by scancode")
	t:eq(inputs.focus_column, 2, "focus advances to the next column")
	press("f")
	t:eq(ui.api.input:getBinding("4key", "key2", 1), "f")

	inputs.cells[3]:onMouseClick({button = 1})
	t:eq(inputs.focus_column, 3, "clicking a cell focuses it")
	press("j")
	t:eq(ui.api.input:getBinding("4key", "key3", 1), "j")

	inputs.cells[1]:onMouseDown({button = 2})
	t:eq(ui.api.input:getBinding("4key", "key1", 1), nil, "right-click clears the cell")

	press("g", {is_repeated = true})
	t:eq(ui.api.input:getBinding("4key", "key4", 1), nil, "key repeats do not bind")
	press("h", {control_pressed = true})
	t:eq(ui.api.input:getBinding("4key", "key4", 1), nil, "key combinations do not bind")

	inputs.close_button:onMouseClick({button = 1})
	t:eq(inputs.open, false, "the long Back button closes the modal")
	t:eq(overlay.active_modal, nil)
	step(manager, 0.3)
	t:eq(overlay.modal_dim.visible, false, "closing lifts the fullscreen dim")

	overlay:showInputs()
	inputs:onKeyDown({key = "escape"})
	t:eq(inputs.open, false, "Escape closes the modal")
	t:eq(overlay.active_modal, nil)
end

---@param t testing.T
function test.settings_layout_button_opens_inputs(t)
	local manager, ui, main, select = setup()
	manager:setScreen(select)
	step(manager, 0.5)
	local overlay = ui.transition_overlay
	local settings = overlay.settings_panel
	local inputs = overlay.inputs_panel

	overlay:showSettings()
	t:eq(settings.open, true)
	step(manager, 0.5)

	local button_view
	for element, view in pairs(settings.element_views) do
		if element.type == "button" then button_view = view end
	end
	t:assert(button_view ~= nil, "the Input section has a button")
	button_view:onMouseClick({button = 1})
	t:eq(inputs.open, true, "the button opens the key modal")
	t:eq(settings.open, false, "the settings panel closes behind it")
	t:eq(overlay.active_modal, inputs)
	t:eq(overlay.modal_dim.visible, true, "the dim covers the fullscreen behind the modal")
end

---@param t testing.T
function test.loading_survives_rebuild(t)
	local ui, manager = setupUi()
	local select = ui:ensureScreen("song_select")
	manager:setScreen(select)
	step(manager, 1)

	local starts = 0
	local finish_load ---@type fun(ok: boolean, err: string?)?
	ui.api.play.start = function(_, _, f)
		starts = starts + 1
		finish_load = f
	end
	local posted_kind ---@type string?
	local real_post = ui.api.notifications.post
	ui.api.notifications.post = function(_, kind) posted_kind = kind end

	ui:loadSelectedChart(false)
	step(manager, 0.3)
	t:eq(ui.loading, true)

	ui:rebuild(1600, 900)
	local manager2 = ui.screen_manager
	t:eq(ui.loading, true, "load still pending across the rebuild")

	ui:loadSelectedChart(false)
	t:eq(starts, 1, "a second load cannot start during the first")

	finish_load(false, "no chart")
	t:eq(ui.loading, false)
	t:eq(posted_kind, "error", "failure posted as a notification")
	t:eq(manager2.input_screen, ui.song_select, "still on select after the failure")

	step(manager2, 0.5)
	t:eq(ui.transition_overlay.phase, "idle", "current overlay finished the fade")

	ui.api.notifications.post = real_post
end

---@param t testing.T
function test.sort_change_syncs_top_bar_during_refresh(t)
	local manager, ui, main, select = setup()
	manager:setScreen(select)
	step(manager, 0.5)
	local bar = select.top_bar

	-- A refresh is in flight (the tree faded out ahead of the new list).
	select.chart_tree:fadeOut()
	t:eq(select.chart_tree.list_fading_out, true)

	local option = assert(bar.sort_options[3])
	t:eq(option.value, "difficulty")
	bar.sort_combo:choose(3)
	t:eq(ui.api.charts:getSort(), "difficulty")
	t:eq(bar.sort_combo.text, "By Difficulty", "combo shows the new sort")
	t:eq(bar.tabs[2].active, true, "the difficulty tab is lit")
	t:eq(bar.tabs[1].active, false)
	step(manager, 0.5)

	-- No collections: syncing leaves the combo alone instead of clearing it.
	local before = bar.collection_combo.options
	ui.api.charts.getCollections = function() return {} end
	bar:syncCollections()
	t:eq(bar.collection_combo.options, before, "empty collections leave the combo alone")
	ui.api.charts.getCollections = nil
end

---@param t testing.T
function test.alt_wheel_volume_overlay(t)
	local manager, ui, main, select = setup()
	local overlay = ui.transition_overlay
	local volume = overlay.volume_overlay
	t:assert(volume ~= nil, "the overlay hosts the volume dials")
	local settings = ui.api.settings
	local keys = require("rizu.config.Settings").keys.audio
	---@type gui.ModifierKeys
	local alt = {control = false, shift = false, alt = true, super = false}
	---@type gui.ModifierKeys
	local none = {control = false, shift = false, alt = false, super = false}

	-- Hidden dials are inert: hovering, wheeling or dragging them does nothing and shows nothing.
	t:eq(volume.shown, false, "dials start hidden")
	t:eq(volume.dials.master.enabled, false, "hidden dials take no input")
	volume.dials.effect:onHover()
	t:eq(volume.shown, false, "hovering a hidden dial does not show the dials")
	t:eq(volume.active_dial, volume.dials.master, "hovering a hidden dial does not activate it")
	t:eq(volume.dials.master:onScroll({direction_y = 1}), nil, "wheel over a hidden dial is not consumed")
	t:aeq(settings:getNumber(keys.volume_master), 0.3, 0.000001, "wheel over a hidden dial changes nothing")
	t:eq(volume.dials.master:onDragStart({button = 1, y = 500}), nil, "a hidden dial cannot be dragged")

	settings:setNumber(keys.volume_master, 0.31)
	settings:setNumber(keys.volume_keysounds, 1)
	settings:setNumber(keys.volume_music, 1)
	manager:setScreen(main)
	step(manager, 1.5)
	t:eq(volume.shown, false, "dials hid again after the settings changes showed them")
	t:eq(volume.dials.master.bg.opacity, 0, "master dial faded out")
	t:eq(volume.dials.master.enabled, false, "dials are inert again once hidden")

	-- Plain wheel does nothing here: it belongs to the screen below (which ignores it).
	manager:receive({name = "wheelmoved", 0, 1}, none)
	t:aeq(settings:getNumber(keys.volume_master), 0.31, 0.000001, "plain wheel leaves the volume")

	-- Alt+wheel up: +5% on the active (master) dial, shown at once and swallowed.
	t:eq(manager:receive({name = "wheelmoved", 0, 1}, alt), true, "alt+wheel is consumed")
	t:aeq(settings:getNumber(keys.volume_master), 0.36, 0.000001, "alt+wheel up adds 5%")
	t:eq(volume.shown, true, "alt+wheel shows the dials")
	t:eq(volume.active_dial, volume.dials.master, "master is the active dial")

	step(manager, 0.1)
	t:eq(volume.dials.master.enabled, true, "shown dials take input")
	step(manager, 0.6)
	t:eq(volume.dials.master.percent.text, "36%", "the ring swept to the new value")
	t:assert(volume.dials.master.bg.opacity > 0.98, "master dial faded in")
	t:assert(volume.gradient.opacity > 0.98, "the gradient follows the master dial")
	t:eq(volume.dials.effect.active, false, "effect stays inactive and dimmed")

	-- Hovering a dial makes it active; alt+wheel then moves its volume, not the master's.
	volume.dials.effect:onHover()
	t:eq(volume.active_dial, volume.dials.effect, "hover activates the effect dial")
	manager:receive({name = "wheelmoved", 0, -1}, alt)
	t:aeq(settings:getNumber(keys.volume_keysounds), 0.95, 0.000001, "alt+wheel down is -5%")
	t:aeq(settings:getNumber(keys.volume_master), 0.36, 0.000001, "master untouched")

	-- Plain wheel over a dial also adjusts it (and only it).
	t:eq(volume.dials.effect:onScroll({direction_y = -1}), true, "wheel over a dial is consumed")
	t:aeq(settings:getNumber(keys.volume_keysounds), 0.9, 0.000001, "plain wheel down is -5%")

	-- Dragging a dial up 12 screen px at the 900/768 UI scale is about +6 stable px.
	local effect = volume.dials.effect
	t:eq(effect:onDragStart({button = 1, y = 500}), true, "drag starts on the dial")
	effect:onDrag({button = 1, y = 488})
	t:aeq(settings:getNumber(keys.volume_keysounds), 0.96, 0.001, "dragging up raises the volume")
	effect:onDragEnd()

	-- A change from elsewhere (the options sliders) shows the dials too.
	step(manager, 1.5)
	t:eq(volume.shown, false, "dials hid after a second of quiet")
	settings:setNumber(keys.volume_music, 0.5)
	t:eq(volume.shown, true, "changing the music volume shows the dials")

	-- Logarithmic scale: one notch is 1 dB, as in the default UI.
	local decibel = require("decibel")
	settings:setChoice(keys.volume_type, "logarithmic")
	settings:setNumber(keys.volume_master, decibel.lf_to_f(-20))
	volume.dials.master:onHover()
	step(manager, 1.5)
	manager:receive({name = "wheelmoved", 0, -1}, alt)
	t:aeq(settings:getNumber(keys.volume_master), decibel.lf_to_f(-21), 0.000001,
		"alt+wheel down is -1 dB when logarithmic")
	settings:setChoice(keys.volume_type, "linear")
end

---@param t testing.T
function test.select_to_result_fades_to_black(t)
	local ui, manager = setupUi()
	local select = ui:ensureScreen("song_select")
	local result = ui:ensureScreen("result")
	local overlay = ui.transition_overlay
	manager:setScreen(select)
	step(manager, 1)
	t:eq(select.root.opacity, 1)
	t:eq(ui.api.scores:getCount(), 1, "the fake chart has one score to open")

	ui:openScore(1)
	step(manager, 0.1)
	-- Still on song select, fading to black; the result has not taken over yet.
	t:eq(manager.input_screen, select, "still on song select mid-fade")
	t:assert(overlay.level > 0.3 and overlay.level < 1, "fading to black")
	t:eq(manager:getVisibleIndex(result), nil, "result not shown yet")

	step(manager, 0.2)
	t:eq(manager.input_screen, result, "switched to the ranking screen at black")
	t:eq(manager:getVisibleIndex(select), nil, "song select hidden after the switch")
	t:eq(overlay.phase, "in", "fading back in")
	t:assert(overlay.level > 0, "still black immediately after the switch")

	step(manager, 1)
	t:eq(overlay.level, 0)
	t:eq(overlay.phase, "idle")
	t:eq(result.root.opacity, 1)
end

---@param t testing.T
function test.result_back_to_select_fades_to_black(t)
	local ui, manager = setupUi()
	local select = ui:ensureScreen("song_select")
	local result = ui:ensureScreen("result")
	local overlay = ui.transition_overlay
	manager:setScreen(select)
	step(manager, 0.5)
	ui:showResult(false)
	step(manager, 0.5)
	t:eq(manager.input_screen, result)

	local closes = 0
	ui.api.result.close = function() closes = closes + 1 end
	result:back()
	step(manager, 0.1)
	-- Still on the ranking screen, fading to black; its score closes at black.
	t:eq(manager.input_screen, result, "still on the ranking screen mid-fade")
	t:eq(closes, 0, "result not closed until black")
	t:assert(overlay.level > 0.3 and overlay.level < 1, "fading to black")

	step(manager, 0.2)
	t:eq(manager.input_screen, select, "switched to song select at black")
	t:eq(closes, 1, "result closed once")
	t:eq(manager:getVisibleIndex(result), nil, "ranking screen hidden after the switch")
	t:eq(overlay.phase, "in", "fading back in")

	step(manager, 1)
	t:eq(overlay.level, 0)
	t:eq(overlay.phase, "idle")
	t:eq(select.root.opacity, 1)
end

---@param t testing.T
function test.gameplay_quit_to_select_fades_to_black(t)
	local ui, manager = setupUi()
	local select = ui:ensureScreen("song_select")
	manager:setScreen(select)
	step(manager, 1)

	ui.api.gameplay.isLoaded = function() return true end
	local finish_load ---@type fun(ok: boolean, err: string?)?
	ui.api.play.start = function(_, _, f) finish_load = f end
	ui:loadSelectedChart(false)
	step(manager, 0.3)
	finish_load(true)
	step(manager, 1)
	local gameplay = ui:ensureScreen("gameplay")
	local overlay = ui.transition_overlay
	t:eq(manager.input_screen, gameplay, "in the play")
	t:eq(overlay.phase, "idle", "loading spinner settled")

	gameplay:quit()
	step(manager, 0.1)
	-- Still in the play, fading to black; song select has not taken over yet.
	t:eq(manager.input_screen, gameplay, "still in the play mid-fade")
	t:assert(overlay.level > 0.3 and overlay.level < 1, "fading to black")

	step(manager, 0.2)
	t:eq(manager.input_screen, select, "switched to song select at black")
	t:eq(manager:getVisibleIndex(gameplay), nil, "gameplay hidden after the switch")
	t:eq(overlay.phase, "in", "fading back in")

	step(manager, 1)
	t:eq(overlay.level, 0)
	t:eq(overlay.phase, "idle")
	t:eq(select.root.opacity, 1)
end

---@param t testing.T
function test.gameplay_finish_to_result_fades_to_black(t)
	local ui, manager = setupUi()
	local select = ui:ensureScreen("song_select")
	local result = ui:ensureScreen("result")
	manager:setScreen(select)
	step(manager, 1)

	ui.api.gameplay.isLoaded = function() return true end
	local finish_load ---@type fun(ok: boolean, err: string?)?
	ui.api.play.start = function(_, _, f) finish_load = f end
	ui:loadSelectedChart(false)
	step(manager, 0.3)
	finish_load(true)
	step(manager, 1)
	local gameplay = ui:ensureScreen("gameplay")
	local overlay = ui.transition_overlay
	t:eq(manager.input_screen, gameplay, "in the play")
	t:eq(overlay.phase, "idle", "loading spinner settled")

	-- The chart ends: the result delay runs first, still in the play.
	ui.api.gameplay.getProgress = function() return 1 end
	step(manager, 0.5)
	t:eq(manager.input_screen, gameplay, "still in the play during the result delay")
	t:eq(overlay.phase, "idle", "no fade yet")
	t:eq(overlay.level, 0)

	step(manager, 0.6)
	-- The delay elapsed and the fade to black is under way.
	t:eq(manager.input_screen, gameplay, "still in the play mid-fade")
	t:eq(overlay.phase, "out", "fading to black")
	t:assert(overlay.level > 0.3 and overlay.level < 1, "fading to black")

	step(manager, 0.4)
	t:eq(manager.input_screen, result, "switched to the ranking screen at black")
	t:eq(manager:getVisibleIndex(gameplay), nil, "gameplay hidden after the switch")
	t:eq(overlay.phase, "in", "fading back in")

	step(manager, 1)
	t:eq(overlay.level, 0)
	t:eq(overlay.phase, "idle")
	t:eq(result.root.opacity, 1)
end

return test
