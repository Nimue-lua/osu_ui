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
	function ui:getBeat() return self.api.media:getBeat() end
	function ui:setScreen(screen, keep) return manager:setScreen(screen, keep) end
	function ui:loadSelectedChart() end
	function ui:openScore() end
	local main = MainScreen(ui)
	local select = SongSelect(ui)
	ui.main_screen, ui.song_select = main, select
	manager:registerAll({main, select})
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
function test.main_to_select_crossfades_and_slides(t)
	local manager, ui, main, select = setup()
	manager:setScreen(main)
	step(manager, 1)
	t:eq(main.root.opacity, 1)

	main:advanceMenu()
	main:openSongSelect()
	step(manager, 0.2)
	t:assert(manager:getVisibleIndex(main) ~= nil, "outgoing main screen stays visible")
	t:assert(main.root.opacity < 1, "main screen fades out")
	t:assert(select.root.opacity > 0 and select.root.opacity < 1, "select screen fades in")
	t:assert(select.top.offset_y < 0, "select top bar slides in from above")
	t:assert(select.bottom.offset_y > 0, "select bottom bar slides in from below")
	t:assert(select.logo.offset_y > 0, "select logo slides in with the bottom bar")
	t:assert(select.chart_tree.offset_x > 0, "chart tree slides in from the right")
	t:assert(select.score_list.offset_x < 0, "score list slides in from the left")
	t:eq(main.menu, "closed", "main menu closed on exit")

	step(manager, 1)
	t:eq(manager:getVisibleIndex(main), nil, "main screen hidden after its fade")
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
function test.select_back_to_main_slides_out(t)
	local manager, ui, main, select = setup()
	manager:setScreen(select)
	step(manager, 1)
	t:eq(select.root.opacity, 1)

	select:back()
	step(manager, 0.2)
	t:assert(manager:getVisibleIndex(select) ~= nil, "outgoing select screen stays visible")
	t:assert(select.root.opacity < 1, "select screen fades out")
	t:assert(select.top.offset_y < 0, "select top bar slides out upward")
	t:assert(select.chart_tree.offset_x > 0, "chart tree slides out to the right")
	t:assert(main.root.opacity > 0 and main.root.opacity < 1, "main screen fades in")

	step(manager, 1)
	t:eq(manager:getVisibleIndex(select), nil, "select screen hidden after its fade")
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
function test.select_background_dim_flash_and_reveal(t)
	local manager, ui, main, select = setup()
	manager:setScreen(select)

	-- The dim has not started yet on entry.
	t:eq(select.dim_alpha, 0)

	step(manager, 0.25)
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

return test
