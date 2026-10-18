local View = require("gui.View")
local Painter = require("gui.Painter")
local Easing = require("gui.anim.Easing")

local Resources = require("osu_ui_reborn.Resources")
local ScoreFont = require("osu_ui_reborn.ScoreFont")

-- The legacy osu_ui result screen: osu!stable's ranking positions times 1.6.
local PANEL_Y = 102
local SCORE_X, SCORE_Y = 352, 150.4
local SCORE_SCALE = 1.3
local VALUE_SCALE = 1.12
local VALUE_X = 64
local VALUE_Y = -25.6
local STEP_DELAY = 0.06
local POP_TIME = 0.3
local COUNT_TIME = 1.2
local SCORE_COUNT_TIME = 1
local CHANGE_TIME = 0.4
local ease_in = Easing.resolve("InCubic")
local ease_out = Easing.resolve("OutCubic")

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

---The left half of osu!'s ranking screen: the panel, the score and the judge counts.
---@class osu_ui_reborn.views.RankingPanel : gui.View
---@operator call: osu_ui_reborn.views.RankingPanel
---@field elements osu_ui_reborn.views.RankingPanel.Element[]
---@field score osu_ui_reborn.views.RankingPanel.Element
---@field time number
---@field enter_time number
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
		x = x, y = y, sprite = sprite, sprite_scale = 0.5, format = "%dx", delay = STEP_DELAY * step,
		get = function(values) return getJudge(values, slot) end,
	})
end

function RankingPanel:new()
	View.new(self)
	self.time = 0
	self.enter_time = 0
	self.panel = Resources.sprites["ranking-panel"]
	self.elements = {
		judge(64, 256, "mania-hit300", 2, 1),
		judge(384, 256, "mania-hit300g", 1, 2),
		judge(64, 352, "mania-hit200", 3, 3),
		judge(384, 352, "mania-hit100", 4, 4),
		judge(64, 448, "mania-hit50", 5, 5),
		judge(384, 448, "mania-hit0", 6, 6),
		newElement({
			x = 8, y = 480, sprite = "ranking-maxcombo", sprite_scale = 1, corner = true,
			value_x = -40, value_y = 553.5, format = "%dx", delay = STEP_DELAY * 7,
			get = function(values) return values.combo end,
		}),
		newElement({
			x = 291.2, y = 480, sprite = "ranking-accuracy", sprite_scale = 1, corner = true,
			value_x = 246.5, value_y = 553.5, format = "%0.2f%%", delay = STEP_DELAY * 8,
			get = function(values) return values.accuracy * 100 end,
		}),
	}
	self.score = newElement({x = SCORE_X, y = SCORE_Y, delay = 0, sprite_scale = 1, format = "%07d"})
end

---@param values osu_ui_reborn.views.RankingPanel.Values
---@param animate boolean Count up from zero and pop the elements in, as after a play.
function RankingPanel:bind(values, animate)
	self.enter_time = animate and self.time or -math.huge
	for _, element in ipairs(self.elements) do
		local value = element.get(values)
		element.shown = value ~= nil
		element.alpha = element.shown and 1 or 0
		element.from = animate and 0 or value or 0
		element.to = value or 0
		element.start = self.time + element.delay
		element.duration = COUNT_TIME
	end
	local score = self.score
	score.from, score.to = animate and 0 or values.score, values.score
	score.start, score.duration = self.time, SCORE_COUNT_TIME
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
	for _, element in ipairs(self.elements) do
		local value = element.get(values)
		element.shown = value ~= nil
		move(element, value)
	end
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
	local text = formatValue(score, self:getValue(score))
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

			local text_pop = ease_out(pop)
			Painter.setColorRgb(1, 1, 1, text_pop * element.alpha)
			ScoreFont.draw(formatValue(element, self:getValue(element)),
				(element.value_x or element.x) + VALUE_X * text_pop, (element.value_y or element.y) + VALUE_Y, VALUE_SCALE)
		end
	end
end

return RankingPanel
