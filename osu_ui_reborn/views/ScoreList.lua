local VirtualizedList = require("gui.VirtualizedList")
local Painter = require("gui.Painter")
local Easing = require("gui.anim.Easing")
local ModifierModel = require("sphere.models.ModifierModel")

local Resources = require("osu_ui_reborn.Resources")

-- Values come from the legacy osu_ui score list, which used the same 768-high space.
local PANEL_HEIGHT = 58
local ROW_STEP = 53
local PANEL_WIDTH = 385
-- osu!stable's SongSelection.DisplayScorePanel: each row slides 200 (of 480) from the left with
-- OutBack in 400 ms and fades in over 200 ms, 50 ms after the row above.
local SLIDE_DISTANCE = 320
local SLIDE_DELAY = 0.05
local SLIDE_DURATION = 0.4
local FADE_DURATION = 0.2
local ease_out_back = Easing.resolve("OutBack")
-- OutBack overshoots by 10% of the slide; the view is this much wider so its clip keeps the panels whole.
local OVERSHOOT_ROOM = 40

---@class osu_ui_reborn.views.ScoreList.Item
---@field rank integer
---@field grade string
---@field username string
---@field score_line string
---@field mods string
---@field accuracy string
---@field improvement string

---@class osu_ui_reborn.views.ScoreList : gui.VirtualizedList
---@operator call: osu_ui_reborn.views.ScoreList
---@field scores rizu.api.Scores
---@field username fun(): string
---@field on_select fun(index: integer)?
---@field items osu_ui_reborn.views.ScoreList.Item[]
---@field hover_index integer?
---@field age number Seconds since the last reload, drives the slide-in.
---@field loading boolean
---@field empty_alpha number
local ScoreList = VirtualizedList + {}

---@param scores rizu.api.Scores
---@param username fun(): string
---@param on_select fun(index: integer)?
function ScoreList:new(scores, username, on_select)
	VirtualizedList.new(self)
	self.scores = scores
	self.username = username
	self.on_select = on_select
	self.items = {}
	self.hover_index = nil
	self.age = math.huge
	self.loading = false
	self.empty_alpha = 0
	self.item_height = PANEL_HEIGHT
	self.gap = ROW_STEP - PANEL_HEIGHT
	self.name_font = Resources.getFont(21)
	self.score_font = Resources.getFont(16)
	self.small_font = Resources.getFont(14)
	self.rank_font = Resources.getFont(28)
end

---@param n number
---@return string
local function commaValue(n)
	local left, num, right = tostring(math.floor(n + 0.5)):match("^([^%d]*%d)(%d*)(.-)$")
	return left .. num:reverse():gsub("(%d%d%d)", "%1,"):reverse() .. right
end

---@param score number
---@return string
local function getGrade(score)
	if score > 9800 then return "X" end
	if score > 8000 then return "S" end
	if score > 7000 then return "A" end
	if score > 6000 then return "B" end
	if score > 5000 then return "C" end
	return "D"
end

---@param loading boolean
function ScoreList:setLoading(loading)
	self.loading = loading
end

function ScoreList:reload()
	local scores = self.scores
	local items = {} ---@type osu_ui_reborn.views.ScoreList.Item[]
	local fallback_name = self.username()
	for i = 1, scores:getCount() do
		local score = assert(scores:get(i))
		local mods = ModifierModel:getString(score.modifiers or {})
		local rate = score.rate
		if rate and rate ~= 1 and rate ~= 0 then
			mods = ("%s %0.02fx"):format(mods, rate)
		end
		local value = score.score or 0
		local next_score = scores:get(i + 1)
		local improvement = "-"
		if next_score and value > (next_score.score or 0) then
			improvement = ("+%i"):format(value - (next_score.score or 0))
		end
		items[i] = {
			rank = i,
			grade = getGrade(value),
			username = type(score.user_name) == "string" and score.user_name ~= "" and score.user_name or fallback_name,
			score_line = ("Score: %s (%ix)"):format(commaValue(value), score.max_combo or 0),
			mods = mods,
			accuracy = ("%0.02fNS"):format((score.accuracy or 0) * 1000),
			improvement = improvement,
		}
	end
	self.items = items
	self.age = 0
	self:scrollTo(0, true)
end

---Rows slide in again; used when the list is shown after being hidden.
function ScoreList:restartAnimation()
	self.age = 0
end

---@return integer
function ScoreList:getItemCount()
	return #self.items
end

---@param e gui.MouseClickEvent
function ScoreList:onMouseClick(e)
	if e.button == 1 and self.hover_index and self.on_select then
		self.on_select(self.hover_index)
		return true
	end
end

---@param row integer
---@return number slide 0..1 position progress
---@return number alpha
function ScoreList:getRowAnimation(row)
	local t = self.age - SLIDE_DELAY * (row - 1)
	if t <= 0 then return 0, 0 end
	return ease_out_back(math.min(1, t / SLIDE_DURATION)), math.min(1, t / FADE_DURATION)
end

---@param dt number
function ScoreList:update(dt)
	VirtualizedList.update(self, dt)
	self.age = self.age + dt

	local target = (#self.items == 0 and not self.loading) and 1 or 0
	self.empty_alpha = self.empty_alpha + (target - self.empty_alpha) * math.min(1, dt * 8)

	self.hover_index = nil
	if self.mouse_over then
		local mouse_x, mouse_y = love.mouse.getPosition()
		local local_x, local_y = self.world_transform:inverseTransformPoint(mouse_x, mouse_y)
		local scroll = self:getVisualScrollPosition()
		local row = math.floor((local_y + scroll) / ROW_STEP) + 1
		local panel_y = (local_y + scroll) - (row - 1) * ROW_STEP
		if self.items[row] and local_x >= 0 and local_x < PANEL_WIDTH and panel_y <= PANEL_HEIGHT then
			self.hover_index = row
		end
	end
end

function ScoreList:draw()
	local sprites = Resources.sprites
	if self.empty_alpha > 0.01 then
		local empty = sprites["selection-norecords"]
		local ew, eh = empty:getDimensions()
		Painter.setColorRgb(1, 1, 1, self.empty_alpha)
		empty:draw((PANEL_WIDTH - ew) / 2, (self.height - eh) / 2)
	end

	local scroll = self:getVisualScrollPosition()
	local first = math.max(1, math.floor(scroll / ROW_STEP))
	local last = math.min(#self.items, math.ceil((scroll + self.height) / ROW_STEP) + 1)
	local background = sprites["menu-button-background"]
	local bw, bh = background:getDimensions()
	-- Later rows are drawn first so each row overlaps the one below it.
	for index = last, first, -1 do
		local item = self.items[index]
		local slide, alpha = self:getRowAnimation(index)
		if alpha > 0.001 then
			local x = (slide - 1) * SLIDE_DISTANCE
			local y = (index - 1) * ROW_STEP - scroll
			local hover = index == self.hover_index and 0.2 or 0
			Painter.setColorRgb(0, 0, 0, (0.588 + hover) * alpha)
			background:draw(x, y + 4, 0, PANEL_WIDTH / bw, 0.555)

			-- Rank, in place of the avatar.
			Painter.setColorRgb(0.1, 0.1, 0.1, alpha)
			sprites.pixel:draw(x + 6, y + 10, 0, 46, 46)
			Painter.setColorRgb(1, 1, 1, alpha)
			love.graphics.printf(tostring(item.rank), self.rank_font, x + 6, y + 10 + (46 - self.rank_font:getHeight()) / 2,
				46, "center")

			local grade = sprites["ranking-" .. item.grade .. "-small"]
			local gw, gh = grade:getDimensions()
			grade:draw(x + 73 - gw / 2, y + 32 - gh / 2)

			love.graphics.print(item.username, self.name_font, x + 96, y + 9)
			love.graphics.print(item.score_line, self.score_font, x + 96, y + 33)
			local right = x
			love.graphics.printf(item.mods, self.small_font, right, y + 8, 375, "right")
			love.graphics.printf(item.accuracy, self.small_font, right, y + 23, 375, "right")
			love.graphics.printf(item.improvement, self.small_font, right, y + 38, 375, "right")
		end
	end
end

---Width to lay the list out with: the panels and the room their slide-in overshoots into.
ScoreList.VIEW_WIDTH = PANEL_WIDTH + OVERSHOOT_ROOM

return ScoreList