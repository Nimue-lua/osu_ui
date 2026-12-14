local Screen = require("gui.Screen")
local Background = require("ui.views.Background")
local Image = require("ui.views.Image")
local ScoreSystemFormatter = require("ui.formatters.ScoreSystemFormatter")
local Settings = require("rizu.config.Settings")

local BackButton = require("osu_ui_reborn.views.BackButton")
local Grade = require("osu_ui_reborn.Grade")
local HitGraph = require("osu_ui_reborn.views.HitGraph")
local ImageButton = require("osu_ui_reborn.views.ImageButton")
local Label = require("osu_ui_reborn.views.Label")
local RankingGrade = require("osu_ui_reborn.views.RankingGrade")
local RankingPanel = require("osu_ui_reborn.views.RankingPanel")
local Rectangle = require("osu_ui_reborn.views.Rectangle")
local Resources = require("osu_ui_reborn.Resources")

-- The legacy osu_ui result screen, in osu!'s 768-high sprite space.
local HEADER_HEIGHT = 96
local GRAPH_X, GRAPH_Y = 256, 608
local GRADE_RIGHT, GRADE_Y = 192, 320
local RETRY_Y, REPLAY_Y = 576, 672
local TITLE_RIGHT = 32

-- Values a judging system takes when counted again, and the one it starts at: min, max, default.
local JUDGE_VALUES = {
	osuod = {0, 10, 8},
	etternaj = {1, 9, 4},
	bmsrank = {0, 3, 2},
}

---osu!'s ranking screen for the last play or a score opened from song select.
---Left and Right change the judge (OD, J, rank), Up and Down count the play with another system.
---@class osu_ui_reborn.screens.Result : gui.Screen
---@operator call: osu_ui_reborn.screens.Result
---@field ui osu_ui_reborn.UserInterface
---@field from_play boolean The last play is shown, not a score from the list.
---@field busy boolean A retry or replay is loading.
local Result = Screen + {}

---@param ui osu_ui_reborn.UserInterface
function Result:new(ui)
	Screen.new(self)
	self.ui = ui
	self.from_play = false
	self.busy = false

	self.root:add(Background(ui.api.media)):anchorFill(0, 0, 0, 0)
	self.dim = self.root:add(Rectangle({0, 0, 0, 0}))
	self.dim:anchorFill(0, 0, 0, 0)

	self.grade = self.root:add(RankingGrade())
	self.grade:setAlignment(1, 0):addPosition(-GRADE_RIGHT, GRADE_Y)
	self.panel = self.root:add(RankingPanel())
	self.panel:anchorFill(0, 0, 0, 0)
	self.hit_graph = self.root:add(HitGraph())
	self.hit_graph:setPosition(GRAPH_X, GRAPH_Y)

	local function addSideButton(sprite, y, on_click)
		local button = self.root:add(ImageButton(Resources.sprites[sprite], on_click, {alpha = 0.5, hover_lighten = 0.3}))
		button:setAlignment(1, 0):setPivot(1, 0.5):addPosition(0, y)
	end
	addSideButton("pause-retry", RETRY_Y, function() self:play(ui.api.result.retry) end)
	addSideButton("pause-replay", REPLAY_Y, function() self:play(ui.api.result.watch) end)

	self:createHeader()
	self.root:add(BackButton(Resources.getFont(20), function() self:back() end)):setAlignment(0, 1)
	self.root:setOpacity(0)
end

---@private
function Result:createHeader()
	self.root:add(Rectangle({0, 0, 0, 0.8})):anchorFixed(0, 0, 0, HEADER_HEIGHT):fillWidth(0, 0)
	self.chart_name = self.root:add(Label(Resources.getFont(30, "light"), ""))
	self.chart_name:setPosition(5, 0)
	self.chart_source = self.root:add(Label(Resources.getFont(22), ""))
	self.chart_source:setPosition(5, 33)
	self.play_info = self.root:add(Label(Resources.getFont(22), ""))
	self.play_info:setPosition(5, 54)
	local title = self.root:add(Image(Resources.sprites["ranking-title"]))
	title:setAlignment(1, 0):setPivot(1, 0):addPosition(-TITLE_RIGHT, 0)
end

---@private
function Result:bindHeader()
	local api = self.ui.api
	local chart = api.charts:getSelectedChart()
	local rate = api.result:getRate()
	local name = chart and chart.name or ""
	if rate ~= 1 then
		name = ("%s %gx"):format(name, rate)
	end
	self.chart_name:setText(chart and ("%s - %s [%s]"):format(chart.artist or "", chart.title or "", name) or "")
	self.chart_source:setText(chart and ("Beatmap by %s"):format(chart.creator or "") or "")

	local score = not self.from_play and api.scores:getSelected()
	local player = score and score.user_name or api.online:getUsername() or "Guest"
	local time = score and score.created_at or os.time()
	self.play_info:setText(("Played by %s on %s."):format(player, os.date("%d/%m/%Y %H:%M:%S", time)))
end

---@private
---@param animate boolean Count up and pop in, or move from the values shown, after a rescore.
---@param rescored boolean?
function Result:bindScore(animate, rescored)
	local result = self.ui.api.result
	local has_score = result:hasScore()
	self.panel:setVisible(has_score)
	self.hit_graph:setVisible(has_score)
	self.grade:setVisible(has_score)
	if not has_score then return end

	local accuracy = result:getAccuracy()
	local values = {
		score = (result:getScore()),
		judges = result:getJudgeCounts(),
		combo = (result:getMaxCombo()),
		accuracy = accuracy,
	}
	if rescored then
		self.panel:change(values)
	else
		self.panel:bind(values, animate)
	end

	local judging = result:getJudging()
	local formatter = ScoreSystemFormatter(judging --[[@as rizu.ScoreSystem]])
	self.grade:setGrade(Grade.get(judging.timings and judging.timings.name, accuracy), rescored or false)
	local early, late = result:getHitWindow()
	self.hit_graph:bind(result:getHits(), early, late, function(judge)
		return formatter:getJudgeColor(judge)
	end, formatter:getName())
end

---Counts the play again with `system`, keeping the osu!mania score version.
---@private
---@param system string
---@param value number?
function Result:rescore(system, value)
	local result = self.ui.api.result
	local subtimings = result:getJudging().subtimings
	local ok, err = result:rescore(system, value, subtimings and subtimings.data)
	if ok then
		self:bindScore(false, true)
	elseif err then
		print("[osu_ui_reborn] Rescore failed: " .. err)
	end
end

---@private
---@param offset integer
function Result:changeJudge(offset)
	local timings = self.ui.api.result:getJudging().timings
	local range = timings and JUDGE_VALUES[timings.name]
	if not timings or not range then return end
	local value = math.min(math.max(math.floor(timings.data + 0.5) + offset, range[1]), range[2])
	if value ~= timings.data then
		self:rescore(timings.name, value)
	end
end

---@private
---@param offset integer
function Result:changeSystem(offset)
	local result = self.ui.api.result
	local systems = result:getRescoreSystems()
	local timings = result:getJudging().timings
	local index = 1
	for i, name in ipairs(systems) do
		if timings and name == timings.name then index = i end
	end
	local system = systems[(index - 1 + offset) % #systems + 1]
	self:rescore(system, JUDGE_VALUES[system] and JUDGE_VALUES[system][3])
end

---Retries or watches the replay; `load` is `result.retry` or `result.watch`.
---@private
---@param load fun(result: rizu.api.Result, f: fun(ok: boolean, err: string?))
function Result:play(load)
	if self.busy or not self.ui.api.charts:canPlaySelectedChart() then return end
	self.busy = true
	local ui = self.ui
	local overlay = ui.transition_overlay
	if not overlay:beginLoading() then
		self.busy = false
		return
	end
	-- The exit animation (slide down and fade) plays under the spinner.
	self:exit()
	load(ui.api.result, function(ok, err)
		self.busy = false
		overlay:fadeFromBlack()
		if ok then
			ui.autoplay = false
			ui:setScreen(ui.gameplay)
		elseif err then
			self:enter()
			print("[osu_ui_reborn] Loading the play failed: " .. err)
		end
	end)
end

function Result:back()
	self.ui.api.result:close()
	self.ui:setScreen(self.ui.song_select, true)
end

function Result:enter()
	local api = self.ui.api
	-- Gameplay stops the preview; this brings back the selected Chart's audio and background.
	api.media:startPreview()
	self.dim.color[4] = api.settings:getNumber(Settings.keys.graphics.dim_result)
	self:bindHeader()
	self:bindScore(self.from_play)
	self.root:clearTransforms():setOffset(0, 0):fadeIn(0.5, "OutQuad")
end

function Result:exit()
	Screen.exit(self)
	-- Fades out while sliding down, as the legacy transitToSelect/transitToGameplay did.
	self.root:fadeOut(0.5, "OutQuad"):moveTo(0, 100, 0.5, "OutQuad")
	return true
end

---@param event {name: string, [integer]: any}
function Result:receive(event)
	if event.name ~= "keypressed" then return end
	local key = event[1]
	if key == "escape" then
		self:back()
	elseif key == "left" or key == "right" then
		self:changeJudge(key == "left" and -1 or 1)
	elseif key == "up" or key == "down" then
		self:changeSystem(key == "up" and -1 or 1)
	else
		return
	end
	return true
end

return Result
