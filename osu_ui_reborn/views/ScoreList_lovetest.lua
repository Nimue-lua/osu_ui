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
	local FakeScores = require("rizu.api.fake.FakeScores")
	local ScoreList = require("osu_ui_reborn.views.ScoreList")
	local scores = FakeScores()
	scores:setChart({chartfile_id = 5}) ---@type any
	local list = ScoreList(scores, function() return "Player" end)
	list:reload()
	return list
end

---@param t testing.T
function test.score_list_entrance_matches_stable(t)
	local list = setup()
	t:eq(list:getItemCount(), 5)

	-- osu!stable's DisplayScorePanel: 400 ms OutBack slide, 200 ms linear fade,
	-- each row starting 50 ms after the one above.
	list.age = 0.1
	local slide, alpha = list:getRowAnimation(1)
	t:aeq(slide, 0.817, 0.01, "row 1 a quarter through the OutBack slide")
	t:aeq(alpha, 0.5, 0.001, "row 1 halfway through the fade")
	local slide2, alpha2 = list:getRowAnimation(2)
	t:aeq(slide2, 0.493, 0.01, "row 2 trails row 1 by 50 ms")
	t:aeq(alpha2, 0.25, 0.001, "row 2 fade trails row 1")
	list.age = 10
	local done_slide, done_alpha = list:getRowAnimation(5)
	t:aeq(done_slide, 1, 0.001)
	t:aeq(done_alpha, 1, 0.001)
end

---@param t testing.T
function test.score_list_rank_shows_only_on_hover(t)
	local list = setup()
	list.age = 10
	-- The entrance finishing does not show the rank: in osu!stable it starts
	-- transparent and only fades in while its panel is hovered.
	t:eq(list:getRankAlpha(1), 0, "no rank before hover")
	list:draw()

	list.hover_index = 2
	list:updateHoverFades(0.05)
	t:aeq(list:getRankAlpha(2), 0.5, 0.001, "rank halfway in after 50 ms of the 100 ms fade")
	t:aeq(list:getHoverProgress(2), 0.25, 0.001, "panel halfway through its 200 ms brightening")
	t:eq(list:getRankAlpha(1), 0, "other rows stay rankless")
	list:draw()

	list:updateHoverFades(0.05)
	t:aeq(list:getRankAlpha(2), 1, 0.001, "rank fully in after 100 ms")
	list:updateHoverFades(0.1)
	t:aeq(list:getHoverProgress(2), 1, 0.001, "panel fully brightened after 200 ms")

	-- Moving to another row fades both ranks at once, like stable's
	-- OnHoverLost on the old panel and OnHover on the new one.
	list.hover_index = 3
	list:updateHoverFades(0.05)
	t:aeq(list:getRankAlpha(2), 0.5, 0.001, "old rank fading out")
	t:aeq(list:getRankAlpha(3), 0.5, 0.001, "new rank fading in")
	list:updateHoverFades(0.15)
	list.hover_index = nil
	list:updateHoverFades(0.1)
	t:aeq(list:getRankAlpha(3), 0, 0.001, "rank gone 100 ms after the pointer leaves")
	t:aeq(list:getHoverProgress(3), 0.5, 0.001, "panel still settling after 100 ms")
	list:updateHoverFades(0.1)
	t:eq(list.hover_fades[3], nil, "settled fade is dropped")
	list:draw()
end

---@param t testing.T
function test.score_list_reload_hides_rank(t)
	local list = setup()
	list.hover_index = 2
	list:updateHoverFades(0.05)
	t:assert(list:getRankAlpha(2) > 0, "rank showing before reload")
	list:reload()
	t:eq(list:getRankAlpha(2), 0, "reload starts with no rank showing")
	t:eq(list:getHoverProgress(2), 0, "reload starts unbrightened")
end

return test
