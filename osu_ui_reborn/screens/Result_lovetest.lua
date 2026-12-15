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
	local UserInterface = require("osu_ui_reborn.UserInterface")
	local ui = UserInterface({api = FakeGameApi()} --[[@as sphere.GameController]], "")
	ui:load()
	return ui, ui.screen_manager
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
function test.result_entrance_plays_stable_animation(t)
	local ui, manager = setup()
	local result = ui:ensureScreen("result")
	local panel = result.panel

	ui:showResult(true)
	step(manager, 1)
	-- osu!stable's cascade: first judge at 0.6 s, 300 ms each, in creation order.
	t:eq(panel.elements[1].sprite, "mania-hit300")
	t:aeq(panel.elements[1].delay, 0.6, 0.001)
	t:eq(panel.elements[4].sprite, "mania-hit300g")
	t:aeq(panel.elements[4].delay, 1.5, 0.001)
	t:aeq(panel.elements[8].delay, 2.7, 0.001)
	-- The score locks in one digit per 500 ms after the 300 ms start offset.
	local text = panel:getScoreText()
	t:eq(#text, 7)
	t:eq(text:sub(1, 1), "0")
	t:assert(result.grade.enter_time ~= -math.huge, "grade entrance started")
	t:assert(result.hit_graph.enter_time ~= -math.huge, "hit graph draw started")
	t:eq(result.flash.opacity, 0)

	step(manager, 2.2)
	-- 3.2 s in: the grade pop (3 s delay, 1 s long) is under way, no flash yet.
	local grade_age = result.grade.time - result.grade.enter_time
	t:assert(grade_age > 3 and grade_age < 4, "grade popping at 3.2 s")
	t:eq(result.flash.opacity, 0)

	step(manager, 1.5)
	-- 4.7 s in: the white flash (from 4 s, 0.5 over 1.4 s) is halfway out.
	t:aeq(result.flash.opacity, 0.25, 0.1)

	step(manager, 1.5)
	-- 6.2 s in: everything has settled.
	t:eq(result.flash.opacity, 0)
	t:eq(panel:getScoreText(), "0903714")

	-- Re-entering replays the entrance, and Space skips it, as osu!'s Progress does.
	ui:setScreen(ui:ensureScreen("song_select"))
	step(manager, 0.5)
	ui:showResult(true)
	step(manager, 0.2)
	t:assert(panel.enter_time ~= -math.huge, "entrance replaying on re-entry")
	t:eq(result:receive({name = "keypressed", "space"}), true)
	t:eq(panel.enter_time, -math.huge, "panel finished")
	t:eq(result.grade.enter_time, -math.huge, "grade finished")
	t:eq(result.hit_graph.enter_time, -math.huge, "hit graph finished")
	t:eq(result.enter_time, -math.huge, "flash finished")
	t:eq(panel:getScoreText(), "0903714", "score locked in")
end

---@param t testing.T
function test.side_buttons_centred_on_stable_rows(t)
	local ui, manager = setup()
	local result = ui:ensureScreen("result")
	ui:showResult(true)
	step(manager, 0.3)

	local scale = 900 / 768
	local x, top, w, h = result.retry_button:getWorldBounds()
	t:aeq(top + h / 2, 576 * scale, 2, "retry centred on its row")
	t:aeq(x + w, 1600, 2, "retry flush with the right edge")
	local _, top2, _, h2 = result.replay_button:getWorldBounds()
	t:aeq(top2 + h2 / 2, 672 * scale, 2, "replay centred on its row")
end

---@param t testing.T
function test.dialog_sprites_scroll_into_view(t)
	local ui, manager = setup()
	local result = ui:ensureScreen("result")
	ui:showResult(true)
	step(manager, 0.3)

	-- The page is 1344 units tall in a 768 viewport, as in osu!stable.
	t:aeq(result.scroll:getMaxScroll(), 1344 - 768, 1)
	-- The dialog's left cap is the third-from-last child of the content.
	local left = result.content.children[#result.content.children - 2]
	local _, y = left:getWorldPosition()
	t:aeq(y, 900, 2, "dialog starts below the fold")

	result.scroll:scrollTo(576, true)
	step(manager, 0.1)
	local _, y2 = left:getWorldPosition()
	t:aeq(y2, 192 * 900 / 768, 2, "dialog scrolled into view")

	-- A wheel notch scrolls by gui.ScrollView's step.
	result.scroll:scrollTo(0, true)
	result.scroll:onScroll({direction_y = -1})
	step(manager, 1)
	t:assert(result.scroll.scroll_current > 50, "wheel scrolled down")

	-- Re-entering starts back at the top.
	ui:setScreen(ui:ensureScreen("song_select"))
	step(manager, 0.5)
	ui:showResult(true)
	step(manager, 0.2)
	t:eq(result.scroll.scroll_current, 0, "scroll reset on entry")
end

---@param t testing.T
function test.missing_judges_compact_the_grid(t)
	local ui, manager = setup()
	local result = ui:ensureScreen("result")
	local panel = result.panel

	local function bySprite()
		local map = {}
		for _, element in ipairs(panel.elements) do
			map[element.sprite] = element
		end
		return map
	end

	-- A 5-judge system (LR2): there is no 50, so the judges after it move up
	-- into its cell and neither the cascade nor the grade waits for it.
	ui.api.result.getJudgeCounts = function() return {1479, 346, 15, 5, 17} end
	ui:showResult(true)
	step(manager, 0.2)
	local el = bySprite()
	t:eq(el["mania-hit50"].shown, false)
	t:eq(el["mania-hit300"].x, 64)
	t:eq(el["mania-hit300"].y, 256)
	t:eq(el["mania-hit300g"].x, 64)
	t:eq(el["mania-hit300g"].y, 448)
	t:aeq(el["mania-hit300g"].delay, 1.2, 0.001, "300g is the third judge shown")
	t:eq(el["mania-hit100"].x, 384)
	t:eq(el["mania-hit100"].y, 256)
	t:eq(el["mania-hit0"].x, 384)
	t:eq(el["mania-hit0"].y, 352)
	t:aeq(panel.grade_delay, 2.7, 0.001)
	t:aeq(result.grade.enter_delay, 2.7, 0.001)
	t:aeq(result.flash_delay, 3.7, 0.001)

	step(manager, 3.8)
	-- At 4 s the grade has popped (2.7 s + 1 s) and the flash is fading.
	t:assert(result.flash.opacity > 0.2, "flash follows the earlier grade")

	-- A 3-judge system (sphere): only 300g, 300 and the miss remain, compacted.
	ui.api.result.getJudgeCounts = function() return {500, 40, 7} end
	ui:setScreen(ui:ensureScreen("song_select"))
	step(manager, 0.5)
	ui:showResult(true)
	step(manager, 0.2)
	el = bySprite()
	t:eq(el["mania-hit200"].shown, false)
	t:eq(el["mania-hit100"].shown, false)
	t:eq(el["mania-hit300g"].x, 64)
	t:eq(el["mania-hit300g"].y, 352)
	t:eq(el["mania-hit0"].x, 64)
	t:eq(el["mania-hit0"].y, 448)
	t:aeq(panel.grade_delay, 2.1, 0.001)
end

return test
