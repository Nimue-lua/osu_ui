local View = require("gui.View")
local Painter = require("gui.Painter")

local Resources = require("osu_ui_reborn.Resources")

local OVERLAY_X = -8
local OVERLAY_SPEED = 0.5
local FADE_TIME = 0.4

---The big grade letter on its slowly turning ranking-background-overlay. The view's position is
---the letter's centre; a new grade fades in over the old one.
---@class osu_ui_reborn.views.RankingGrade : gui.View
---@operator call: osu_ui_reborn.views.RankingGrade
---@field grade string?
---@field previous string?
---@field fade number 0 when the change starts, 1 when it is done.
---@field angle number
local RankingGrade = View + {}

function RankingGrade:new()
	View.new(self)
	self.fade = 1
	self.angle = 0
end

---@param grade "X"|"S"|"A"|"B"|"C"|"D"
---@param animate boolean
function RankingGrade:setGrade(grade, animate)
	if grade == self.grade then return end
	self.previous = animate and self.grade or nil
	self.grade = grade
	self.fade = animate and self.previous and 0 or 1
end

---@param dt number
function RankingGrade:update(dt)
	self.angle = (self.angle + dt * OVERLAY_SPEED) % (math.pi * 2)
	self.fade = math.min(1, self.fade + dt / FADE_TIME)
end

---@param grade string?
---@param alpha number
local function drawGrade(grade, alpha)
	if not grade or alpha <= 0 then return end
	local sprite = Resources.sprites["ranking-" .. grade]
	local w, h = sprite:getDimensions()
	Painter.setColorRgb(1, 1, 1, alpha)
	sprite:draw(0, 0, 0, 1, 1, w / 2, h / 2)
end

function RankingGrade:draw()
	local overlay = Resources.sprites["ranking-background-overlay"]
	local w, h = overlay:getDimensions()
	Painter.setColorRgb(1, 1, 1)
	overlay:draw(OVERLAY_X, 0, self.angle, 1, 1, w / 2, h / 2)
	-- OutCubic, as the legacy crossfade.
	local t = 1 - (1 - self.fade) ^ 3
	drawGrade(self.previous, 1 - t)
	drawGrade(self.grade, t)
end

return RankingGrade
