local View = require("gui.View")
local Painter = require("gui.Painter")

local Resources = require("osu_ui_reborn.Resources")

-- Inside ranking-graph.png, as the legacy osu_ui placed it.
local GRAPH_X, GRAPH_Y = 9, 9
local GRAPH_WIDTH, GRAPH_HEIGHT = 300, 135
local NAME_X, NAME_Y = 12, 114
local NAME_HEIGHT = 28
local MISS_COLOR = {1, 0, 0, 1}
-- osu!stable draws the graph line over the first 4 s (HealthGraph lengthMs).
local DRAW_TIME = 4

---@class osu_ui_reborn.views.HitGraph.Point
---@field x number
---@field y number
---@field fraction number Position along the play, 0..1.
---@field color gui.Color

---Every hit of the play by time and how early or late it was, over osu!'s ranking-graph.
---@class osu_ui_reborn.views.HitGraph : gui.View
---@operator call: osu_ui_reborn.views.HitGraph
---@field points osu_ui_reborn.views.HitGraph.Point[]
---@field judge_name string
---@field time number
---@field enter_time number When the progressive draw began, -inf when finished.
local HitGraph = View + {}

function HitGraph:new()
	View.new(self)
	self.points = {}
	self.judge_name = ""
	self.time = 0
	self.enter_time = -math.huge
	self.background = Resources.sprites["ranking-graph"]
	self.font = Resources.getFont(20)
	self:setSize(self.background:getDimensions())
end

---@param hits rizu.api.Result.Hit[]
---@param early number? Seconds, the earliest a tap is hit. No points without it.
---@param late number?
---@param judge_colors fun(judge: integer): gui.Color
---@param judge_name string
---@param animate boolean? Draw the points progressively, as in osu!stable.
function HitGraph:bind(hits, early, late, judge_colors, judge_name, animate)
	self.judge_name = judge_name
	self.points = {}
	self.enter_time = animate and self.time or -math.huge
	local last = hits[#hits]
	if not early or not late or not last or last.time <= 0 then
		return
	end
	local range = late - early
	for i, hit in ipairs(hits) do
		local delta = math.min(math.max(hit.delta, early), late)
		self.points[i] = {
			x = GRAPH_X + hit.time / last.time * GRAPH_WIDTH,
			y = GRAPH_Y + (delta - early) / range * GRAPH_HEIGHT,
			fraction = hit.time / last.time,
			color = hit.kind == "hit" and hit.judge and judge_colors(hit.judge) or MISS_COLOR,
		}
	end
end

---Skips the progressive draw.
function HitGraph:finishEntrance()
	self.enter_time = -math.huge
end

---@param dt number
function HitGraph:update(dt)
	self.time = self.time + dt
end

function HitGraph:draw()
	Painter.setColorRgb(1, 1, 1)
	self.background:draw(0, 0)
	local progress = math.min(math.max((self.time - self.enter_time) / DRAW_TIME, 0), 1)
	for _, point in ipairs(self.points) do
		if point.fraction <= progress then
			Painter.setColorTable(point.color)
			love.graphics.circle("fill", point.x, point.y, 1.5)
		end
	end

	if self.judge_name ~= "" then
		local width = self.font:getWidth(self.judge_name) + 10
		Painter.setColorRgb(0, 0, 0, 0.5)
		love.graphics.rectangle("fill", NAME_X, NAME_Y, width, NAME_HEIGHT, 5, 5)
		Painter.setColorRgb(1, 1, 1)
		self.font:print(self.judge_name, NAME_X + 5, NAME_Y + (NAME_HEIGHT - self.font:getHeight()) / 2)
	end
end

return HitGraph
