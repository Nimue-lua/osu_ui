local Screen = require("gui.Screen")
local Painter = require("gui.Painter")
local ScrollView = require("gui.ScrollView")
local View = require("gui.View")
local Background = require("ui.views.Background")
local Image = require("ui.views.Image")
local ScoreSystemFormatter = require("ui.formatters.ScoreSystemFormatter")
local Settings = require("rizu.config.Settings")

local Localization = require("osu_ui_reborn.Localization")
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
-- osu!stable's scrollable page (Ranking.Initialize): the content is one screen
-- plus the ranking dialog below it, 840 units of its 480-high space times 1.6.
-- For now the dialog is only its background sprites; the info goes there later.
local CONTENT_HEIGHT = 1344
local DIALOG_Y = 768
local DIALOG_SCALE = 1.6
local DIALOG_COLOR = {1, 1, 1, 220 / 255}
-- osu!stable's additive white flash after the grade pops in: alpha 0.5 fading
-- out over 1.4 s, starting 1 s after the grade (FLASH_DELAY when it starts at 3 s).
local FLASH_DELAY = 4
local FLASH_TIME = 1.4
local FLASH_ALPHA = 0.5

-- Values a judging system takes when counted again, and the one it starts at: min, max, default.
local JUDGE_VALUES = {
	osuod = {0, 10, 8},
	etternaj = {1, 9, 4},
	bmsrank = {0, 3, 2},
}

---osu!'s ranking screen for the last play or a score opened from song select.
---Left and Right change the judge (OD, J, rank), Up and Down count the play with another system.
---Space, Enter or a click skips the entrance animation.
---@class osu_ui_reborn.screens.Result : gui.Screen
---@operator call: osu_ui_reborn.screens.Result
---@field ui osu_ui_reborn.UserInterface
---@field localization osu_ui_reborn.Localization
---@field from_play boolean The last play is shown, not a score from the list.
---@field busy boolean A retry or replay is loading.
---@field content gui.View The scrolling page: the ranking above, the dialog sprites below.
---@field scroll gui.ScrollView
---@field flash gui.View
---@field retry_button osu_ui_reborn.views.ImageButton
---@field replay_button osu_ui_reborn.views.ImageButton
---@field time number
---@field enter_time number When the entrance began, -inf when finished or skipped.
---@field flash_delay number Seconds from entering until the white flash starts.
local Result = Screen + {}

---@param ui osu_ui_reborn.UserInterface
function Result:new(ui)
	Screen.new(self)
	self.ui = ui
	self.localization = ui.localization or Localization()
	self.from_play = false
	self.busy = false
	self.time = 0
	self.enter_time = -math.huge
	self.flash_delay = FLASH_DELAY

	local bg = self.root:add(Background(ui.api.media))
	bg:setBrightness(0.65, true)
	bg:anchorFill(0, 0, 0, 0)
	self.dim = self.root:add(Rectangle({0, 0, 0, 0}))
	self.dim:anchorFill(0, 0, 0, 0)

	self.content = View()
	self.content:anchorFixed(0, 0, 0, CONTENT_HEIGHT):fillWidth(0, 0)
	self.scroll = self.root:add(ScrollView(self.content)):anchorFill(0, 0, 0, 0)

	self.grade = self.content:add(RankingGrade())
	self.grade:setAlignment(1, 0):addPosition(-GRADE_RIGHT, GRADE_Y)
	self.panel = self.content:add(RankingPanel())
	self.panel:anchorFill(0, 0, 0, 0)
	self.hit_graph = self.content:add(HitGraph())
	self.hit_graph:setPosition(GRAPH_X, GRAPH_Y)

	---@param sprite string
	---@param y number
	---@param on_click fun()
	---@return osu_ui_reborn.views.ImageButton
	local function addSideButton(sprite, y, on_click)
		local button = self.content:add(ImageButton(Resources.sprites[sprite], on_click, {alpha = 0.5, hover_lighten = 0.3}))
		-- osu!'s buttons are centred on their row (Origins.CentreRight): the row is the centre, not the top.
		button:setAlignment(1, 0):setPivot(1, 0.5):addPosition(0, y - button:getAuthoredHeight() / 2)
		return button
	end
	self.retry_button = addSideButton("pause-retry", RETRY_Y, function() self:play(ui.api.result.retry) end)
	self.replay_button = addSideButton("pause-replay", REPLAY_Y, function() self:play(ui.api.result.watch) end)

	self:createHeader()
	self:createDialog()
	-- Fixed, not scrolling, as osu!'s back button and white flash sit above the page.
	self.flash = self.root:add(View()):anchorFill(0, 0, 0, 0):setOpacity(0)
	self.flash:setDraw(function()
		love.graphics.setBlendMode("add")
		Painter.setColorRgb(1, 1, 1, 1)
		Resources.sprites.pixel:draw(0, 0, 0, self.flash.width, self.flash.height)
		love.graphics.setBlendMode("alpha")
	end)
	self.root:add(BackButton(Resources.getFont(20), function() self:back() end)):setAlignment(0, 1)
	self.root:setOpacity(0)
end

---@private
function Result:createHeader()
	self.content:add(Rectangle({0, 0, 0, 0.8})):anchorFixed(0, 0, 0, HEADER_HEIGHT):fillWidth(0, 0)
	self.chart_name = self.content:add(Label(Resources.getFont(30, "light"), ""))
	self.chart_name:setPosition(5, 0)
	self.chart_source = self.content:add(Label(Resources.getFont(22), ""))
	self.chart_source:setPosition(5, 33)
	self.play_info = self.content:add(Label(Resources.getFont(22), ""))
	self.play_info:setPosition(5, 54)
	local title = self.content:add(Image(Resources.sprites["ranking-title"]))
	title:setAlignment(1, 0):setPivot(1, 0):addPosition(-TITLE_RIGHT, 0)
end

---The ranking dialog's background below the fold: left and right caps with the
---one-pixel middle stretched between them, as in osu!stable's RankingDialog.
---@private
function Result:createDialog()
	local left_sprite = Resources.sprites["ranking-dialog-left"]
	local left_w, left_h = left_sprite:getDimensions()
	self.content:add(Image(left_sprite, "fit", DIALOG_COLOR)):anchorFixed(0, DIALOG_Y, left_w * DIALOG_SCALE, left_h * DIALOG_SCALE)

	local right_sprite = Resources.sprites["ranking-dialog-right"]
	local right_w, right_h = right_sprite:getDimensions()
	self.content:add(Image(right_sprite, "fit", DIALOG_COLOR))
		:anchorFixed(0, DIALOG_Y, right_w * DIALOG_SCALE, right_h * DIALOG_SCALE):setAlignmentX(1)

	self.content:add(Image(Resources.sprites["ranking-dialog-middle"], "fit", DIALOG_COLOR))
		:anchorFixed(0, DIALOG_Y, 0, left_h * DIALOG_SCALE):fillWidth(left_w * DIALOG_SCALE, right_w * DIALOG_SCALE)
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
	local player = score and score.user_name or api.online:getUsername() or self.localization:get("UserProfile_Guest")
	local time = score and score.created_at or os.time()
	self.play_info:setText(self.localization:get("RankingDialog_PlayedBy"):format(player, os.date("%d/%m/%Y %H:%M:%S.", time)))
end

---@private
---@param animate boolean Play the entrance, or show the final values at once.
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
	local grade = Grade.get(judging.timings and judging.timings.name, accuracy)
	if rescored then
		self.grade:setGrade(grade, true)
		self.grade:finishEntrance()
	elseif animate then
		self.grade:setGrade(grade, false)
		self.grade:beginEntrance(self.panel.grade_delay)
		self.flash_delay = self.panel.grade_delay + 1
	else
		self.grade:setGrade(grade, false)
		self.grade:finishEntrance()
	end
	local early, late = result:getHitWindow()
	self.hit_graph:bind(result:getHits(), early, late, function(judge)
		return formatter:getJudgeColor(judge)
	end, formatter:getName(), animate and not rescored)
end

---Skips the entrance animation, as osu!'s Progress does on click, Space or Enter.
---@private
function Result:finishEntrance()
	self.panel:finishEntrance()
	self.grade:finishEntrance()
	self.hit_graph:finishEntrance()
	self.enter_time = -math.huge
	self.flash:setOpacity(0)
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
			ui:setScreen(ui:ensureScreen("gameplay"))
		elseif err then
			self:enter(false)
			print("[osu_ui_reborn] Loading the play failed: " .. err)
		end
	end)
end

function Result:back()
	local ui = self.ui
	-- Fade to black and back, like the main menu <-> song select trip.
	if ui.transition_overlay:fadeToBlack(function()
		ui.api.result:close()
		ui:setScreen(ui:ensureScreen("song_select"))
		ui.transition_overlay:fadeFromBlack()
	end) then
		return
	end
	ui.api.result:close()
	ui:setScreen(ui:ensureScreen("song_select"), true)
end

---@param animate boolean? Play osu!stable's entrance in, as after a play. False snaps to the end.
function Result:enter(animate)
	local api = self.ui.api
	-- Gameplay stops the preview; this brings back the selected Chart's audio and background.
	api.media:startPreview()
	self.dim.color[4] = api.settings:getNumber(Settings.keys.graphics.dim_result)
	self:bindHeader()
	self:bindScore(animate ~= false)
	self.scroll:scrollTo(0, true)
	self.enter_time = animate ~= false and self.time or -math.huge
	self.flash:setOpacity(0)
	self.root:clearTransforms():setOffset(0, 0):setOpacity(1)
end

function Result:exit()
	Screen.exit(self)
	-- Fades out while sliding down, as the legacy transitToSelect/transitToGameplay did.
	self.root:fadeOut(0.5, "OutQuad"):moveTo(0, 100, 0.5, "OutQuad")
	return true
end

---@param dt number
function Result:update(dt)
	Screen.update(self, dt)
	self.time = self.time + dt
	local age = self.time - self.enter_time - self.flash_delay
	local alpha = age >= 0 and age < FLASH_TIME and FLASH_ALPHA * (1 - age / FLASH_TIME) or 0
	self.flash:setOpacity(alpha)
end

---@param event {name: string, [integer]: any}
function Result:receive(event)
	if event.name == "mousepressed" then
		self:finishEntrance()
		return
	end
	if event.name ~= "keypressed" then return end
	local key = event[1]
	if key == "escape" then
		self:back()
	elseif key == "space" or key == "return" or key == "kpenter" then
		self:finishEntrance()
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
