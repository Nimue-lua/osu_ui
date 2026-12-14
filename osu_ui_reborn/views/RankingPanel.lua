local View = require("gui.View")
local Painter = require("gui.Painter")
local Easing = require("gui.anim.Easing")

local Resources = require("osu_ui_reborn.Resources")
local ScoreFont = require("osu_ui_reborn.ScoreFont")

-- The legacy osu_ui result screen: osu!stable's ranking positions times 1.6.
-- Entrance timings are osu!stable's (Ranking.cs, RankingElement.cs): the mode
-- starts 300 ms after entering, each element pops in 300 ms after the previous
-- one, its text follows 200 ms later, and the score locks in one digit per 500 ms.
local PANEL_Y = 102
local SCORE_X, SCORE_Y = 352, 150.4
local SCORE_SCALE = 1.3
local VALUE_SCALE = 1.12
local VALUE_X = 64
local VALUE_Y = -25.6
local START_DELAY = 0.3
local STEP_TIME = 0.3
local TEXT_DELAY = 0.2
local POP_TIME = 0.3
local SCORE_DIGIT_TIME = 0.5
local CHANGE_TIME = 0.4
local ease_in = Easing.resolve("InQuad")
local ease_out = Easing.resolve("OutQuad")
-- The judge grid in creation order: the whole left column, then the right.
local CELLS = {{64, 256}, {64, 352}, {64, 448}, {384, 256}, {384, 352}, {384, 448}}

---@alias osu_ui_reborn.views.RankingPanel.Values {score: number, judges: integer[], combo: integer, accuracy: number}

---@class osu_ui_reborn.views.RankingPanel.Element
---@field x number
---@field y number
---@field sprite string?
---@field sprite_scale number Shrinks to this from 1 while it fades in.
---@field corner boolean? The sprite is placed by its top left corner instead of its centre.
---@field value_x number? Element position of the value, when it differs.
---@field value_y number?
---@field format string?
---@field get (fun(values: osu_ui_reborn.views.RankingPanel.Values): number?)? nil hides the element.
---@field delay number
---@field from number
---@field to number
---@field start number
---@field duration number
---@field alpha number
---@field shown boolean
---@field scramble_start number Score only: when the digit scramble began, -inf when finished.

---The left half of osu!'s ranking screen: the panel, the score and the judge counts.
---@class osu_ui_reborn.views.RankingPanel : gui.View
---@operator call: osu_ui_reborn.views.RankingPanel
---@field elements osu_ui_reborn.views.RankingPanel.Element[]
---@field score osu_ui_reborn.views.RankingPanel.Element
---@field time number
---@field enter_time number
---@field grade_delay number When the grade's entrance starts, after the last element.
local RankingPanel = View + {}

---@param values osu_ui_reborn.views.RankingPanel.Values
---@param slot integer 1 is the best judge. Slots 3 to 5 exist only when the system has that many judges before the miss.
---@return integer?
local function getJudge(values, slot)
	local judges = values.judges
	if slot == 6 then return judges[#judges] end
	if slot < #judges then return judges[slot] end
end

---Fills in the animation state of an element.
---@param fields table
---@return osu_ui_reborn.views.RankingPanel.Element
local function newElement(fields)
	fields.from, fields.to, fields.start, fields.duration = 0, 0, 0, 0
	fields.alpha, fields.shown = 0, false
	fields.scramble_start = -math.huge
	return fields
end

---@param x number
---@param y number
---@param sprite string
---@param slot integer
---@param step integer
---@return osu_ui_reborn.views.RankingPanel.Element
local function judge(x, y, sprite, slot, step)
	return newElement({
		x = x, y = y, sprite = sprite, sprite_scale = 0.5, format = "%dx", delay = START_DELAY + STEP_TIME * step,
		get = function(values) return getJudge(values, slot) end,
	})
end

function RankingPanel:new()
	View.new(self)
	self.time = 0
	self.enter_time = 0
	self.panel = Resources.sprites["ranking-panel"]
	-- Creation order in osu!stable's mania ranking: the whole left column, then the right.
	self.elements = {
		judge(64, 256, "mania-hit300", 2, 1),
		judge(64, 352, "mania-hit200", 3, 2),
		judge(64, 448, "mania-hit50", 5, 3),
		judge(384, 256, "mania-hit300g", 1, 4),
		judge(384, 352, "mania-hit100", 4, 5),
		judge(384, 448, "mania-hit0", 6, 6),
		newElement({
			x = 8, y = 480, sprite = "ranking-maxcombo", sprite_scale = 1, corner = true,
			value_x = -40, value_y = 553.5, format = "%dx", delay = START_DELAY + STEP_TIME * 7,
			get = function(values) return values.combo end,
		}),
		newElement({
			x = 291.2, y = 480, sprite = "ranking-accuracy", sprite_scale = 1, corner = true,
			value_x = 246.5, value_y = 553.5, format = "%0.2f%%", delay = START_DELAY + STEP_TIME * 8,
			get = function(values) return values.accuracy * 100 end,
		}),
	}
	self.score = newElement({x = SCORE_X, y = SCORE_Y, delay = 0, sprite_scale = 1, format = "%07d"})
	self.grade_delay = START_DELAY + STEP_TIME * 9
end

---Compacts the judges the system actually has into the grid, in creation order:
---a judge the system does not have (the 50 of a 5-judge system, say) leaves no
---cell behind, the next judges move up into it and the cascade does not wait
---for it. Combo and accuracy follow the judges that are there.
---@private
function RankingPanel:layoutJudges()
	local shown, corners = 0, 0
	for _, element in ipairs(self.elements) do
		if element.corner then
			corners = corners + 1
			element.delay = START_DELAY + STEP_TIME * (shown + corners)
		elseif element.shown then
			shown = shown + 1
			element.x, element.y = CELLS[shown][1], CELLS[shown][2]
			element.delay = START_DELAY + STEP_TIME * shown
		end
	end
	self.grade_delay = START_DELAY + STEP_TIME * (shown + corners + 1)
end

---@param values osu_ui_reborn.views.RankingPanel.Values
---@param animate boolean Pop the elements in and scramble the score, as in osu!stable.
function RankingPanel:bind(values, animate)
	self.enter_time = animate and self.time or -math.huge
	for _, element in ipairs(self.elements) do
		local value = element.get(values)
		element.shown = value ~= nil
		element.alpha = element.shown and 1 or 0
		element.from, element.to = value or 0, value or 0
	end
	self:layoutJudges()
	for _, element in ipairs(self.elements) do
		element.start, element.duration = self.time + element.delay, 0
	end
	local score = self.score
	score.from, score.to = values.score, values.score
	score.start, score.duration = self.time, 0
	score.scramble_start = animate and self.time or -math.huge
end

---Skips the entrance: every element shown, the score locked in.
function RankingPanel:finishEntrance()
	self.enter_time = -math.huge
	self.score.scramble_start = -math.huge
end

---The score as osu!stable shows it while it settles: digits lock in from the
---left, one per SCORE_DIGIT_TIME, the rest random every frame.
---@return string
function RankingPanel:getScoreText()
	local score = self.score
	local text = ("%07d"):format(math.ceil(self:getValue(score)))
	local visible = math.floor((self.time - score.scramble_start - START_DELAY) / SCORE_DIGIT_TIME)
	if visible >= #text then return text end
	local built = {}
	for i = 1, #text do
		built[i] = i <= visible and text:sub(i, i) or tostring(math.random(0, 9))
	end
	return table.concat(built)
end

---Moves every number to new values, as when the play is counted with another judging system.
---@param values osu_ui_reborn.views.RankingPanel.Values
function RankingPanel:change(values)
	---@param element osu_ui_reborn.views.RankingPanel.Element
	---@param value number?
	local function move(element, value)
		element.from = self:getValue(element)
		element.to = value or element.to
		element.start, element.duration = self.time, CHANGE_TIME
	end
	move(self.score, values.score)
	self.score.scramble_start = -math.huge
	for _, element in ipairs(self.elements) do
		local value = element.get(values)
		element.shown = value ~= nil
		move(element, value)
	end
	self:layoutJudges()
	self.enter_time = -math.huge
end

---@param element osu_ui_reborn.views.RankingPanel.Element
---@return number
function RankingPanel:getValue(element)
	local t = element.duration > 0 and (self.time - element.start) / element.duration or 1
	return element.from + (element.to - element.from) * ease_out(math.min(math.max(t, 0), 1))
end

---@param dt number
function RankingPanel:update(dt)
	self.time = self.time + dt
	for _, element in ipairs(self.elements) do
		local target = element.shown and 1 or 0
		element.alpha = element.alpha + (target - element.alpha) * math.min(1, dt / CHANGE_TIME * 4)
	end
end

---@param element osu_ui_reborn.views.RankingPanel.Element
---@param value number
---@return string
local function formatValue(element, value)
	if element.format == "%0.2f%%" then
		return element.format:format(value)
	end
	return element.format:format(math.ceil(value))
end

function RankingPanel:draw()
	Painter.setColorRgb(1, 1, 1)
	self.panel:draw(0, PANEL_Y)

	local score = self.score
	local text = self:getScoreText()
	local width = ScoreFont.getWidth(text, SCORE_SCALE, true, -2)
	ScoreFont.draw(text, score.x - width / 2, score.y - 46 * SCORE_SCALE / 2, SCORE_SCALE, true, -2)

	for _, element in ipairs(self.elements) do
		local age = self.time - self.enter_time - element.delay
		local pop = math.min(math.max(age / POP_TIME, 0), 1)
		if element.alpha > 0.001 and pop > 0 then
			local sprite = Resources.sprites[assert(element.sprite)]
			local image_pop = ease_in(pop)
			local scale = 1 + (element.sprite_scale - 1) * image_pop
			Painter.setColorRgb(1, 1, 1, image_pop * element.alpha)
			if element.corner then
				sprite:draw(element.x, element.y, 0, scale, scale)
			else
				local w, h = sprite:getDimensions()
				sprite:draw(element.x, element.y, 0, scale, scale, w / 2, h / 2)
			end

			local text_t = math.min(math.max((age - TEXT_DELAY) / POP_TIME, 0), 1)
			local text_pop = ease_out(text_t)
			Painter.setColorRgb(1, 1, 1, text_pop * element.alpha)
			ScoreFont.draw(formatValue(element, self:getValue(element)),
				(element.value_x or element.x) + VALUE_X * text_pop, (element.value_y or element.y) + VALUE_Y, VALUE_SCALE)
		end
	end
end

return RankingPanel
