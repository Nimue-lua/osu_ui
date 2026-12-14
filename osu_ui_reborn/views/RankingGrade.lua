local View = require("gui.View")
local Painter = require("gui.Painter")
local Easing = require("gui.anim.Easing")

local Resources = require("osu_ui_reborn.Resources")

local OVERLAY_X = -8
-- osu!stable rotates the overlay once per 20 s (Ranking.Initialize).
local OVERLAY_SPEED = math.pi * 2 / 20
local FADE_TIME = 0.4
-- osu!stable's LoadRanking: the letter pops in last, 300 ms start offset plus
-- 8 elements * 300 ms of cascade, scaling 2 -> 1 over 1 s. Grades better than
-- C then leave an additive ghost growing to 1.05 over 2.4 s.
local ENTER_DELAY = 3
local ENTER_TIME = 1
local GHOST_DELAY = 1
local GHOST_TIME = 2.4
local GHOST_GRADES = {X = true, S = true, A = true, B = true}
local ease_in = Easing.resolve("InQuad")
local ease_out = Easing.resolve("OutQuad")

---The big grade letter on its slowly turning ranking-background-overlay. The view's position is
---the letter's centre; a new grade fades in over the old one.
---@class osu_ui_reborn.views.RankingGrade : gui.View
---@operator call: osu_ui_reborn.views.RankingGrade
---@field grade string?
---@field previous string?
---@field fade number 0 when the change starts, 1 when it is done.
---@field angle number
---@field time number
---@field enter_time number When the entrance pop began, -inf when finished.
---@field enter_delay number Seconds from entering until the pop starts.
local RankingGrade = View + {}

function RankingGrade:new()
	View.new(self)
	self.fade = 1
	self.angle = 0
	self.time = 0
	self.enter_time = -math.huge
	self.enter_delay = ENTER_DELAY
end

---@param grade "X"|"S"|"A"|"B"|"C"|"D"
---@param animate boolean Crossfade from the old grade, as after a rescore.
function RankingGrade:setGrade(grade, animate)
	if grade == self.grade then return end
	self.previous = animate and self.grade or nil
	self.grade = grade
	self.fade = animate and self.previous and 0 or 1
	if animate then
		self.enter_time = -math.huge
	end
end

---Starts the entrance pop; the letter stays hidden until the cascade ends.
---@param delay number? Seconds until the pop, shorter when the judging system has fewer judges.
function RankingGrade:beginEntrance(delay)
	self.enter_time = self.time
	self.enter_delay = delay or ENTER_DELAY
end

---Skips the entrance pop.
function RankingGrade:finishEntrance()
	self.enter_time = -math.huge
end

---@param dt number
function RankingGrade:update(dt)
	self.time = self.time + dt
	self.angle = (self.angle + dt * OVERLAY_SPEED) % (math.pi * 2)
	self.fade = math.min(1, self.fade + dt / FADE_TIME)
end

---@param grade string?
---@param alpha number
---@param scale number
local function drawGrade(grade, alpha, scale)
	if not grade or alpha <= 0 then return end
	local sprite = Resources.sprites["ranking-" .. grade]
	local w, h = sprite:getDimensions()
	Painter.setColorRgb(1, 1, 1, alpha)
	sprite:draw(0, 0, 0, scale, scale, w / 2, h / 2)
end

function RankingGrade:draw()
	local overlay = Resources.sprites["ranking-background-overlay"]
	local w, h = overlay:getDimensions()
	Painter.setColorRgb(1, 1, 1)
	overlay:draw(OVERLAY_X, 0, self.angle, 1, 1, w / 2, h / 2)

	local age = self.time - self.enter_time - self.enter_delay
	local t = math.min(math.max(age / ENTER_TIME, 0), 1)
	local eased = ease_in(t)
	-- OutCubic, as the legacy crossfade.
	local crossfade = 1 - (1 - self.fade) ^ 3
	drawGrade(self.previous, (1 - crossfade) * eased, 2 - eased)
	drawGrade(self.grade, crossfade * eased, 2 - eased)

	if GHOST_GRADES[self.grade] then
		local ghost_t = math.min(math.max((age - GHOST_DELAY) / GHOST_TIME, 0), 1)
		if ghost_t > 0 and ghost_t < 1 then
			local ghost = ease_out(ghost_t)
			love.graphics.setBlendMode("add")
			drawGrade(self.grade, 1 - ghost, 1 + 0.05 * ghost)
			love.graphics.setBlendMode("alpha")
		end
	end
end

return RankingGrade
