local View = require("gui.View")
local Painter = require("gui.Painter")

local Resources = require("osu_ui_reborn.Resources")

-- Inside ranking-graph.png, as the legacy osu_ui placed it.
local GRAPH_X, GRAPH_Y = 9, 9
local GRAPH_WIDTH, GRAPH_HEIGHT = 300, 135
local NAME_X, NAME_Y = 12, 114
local NAME_HEIGHT = 28
local MISS_COLOR = {1, 0, 0, 1}

---@class osu_ui_reborn.views.HitGraph.Point
---@field x number
---@field y number
---@field color gui.Color

---Every hit of the play by time and how early or late it was, over osu!'s ranking-graph.
---@class osu_ui_reborn.views.HitGraph : gui.View
---@operator call: osu_ui_reborn.views.HitGraph
---@field points osu_ui_reborn.views.HitGraph.Point[]
---@field judge_name string
local HitGraph = View + {}

function HitGraph:new()
	View.new(self)
	self.points = {}
	self.judge_name = ""
	self.background = Resources.sprites["ranking-graph"]
	self.font = Resources.getFont(20)
	self:setSize(self.background:getDimensions())
end

---@param hits rizu.api.Result.Hit[]
---@param early number? Seconds, the earliest a tap is hit. No points without it.
---@param late number?
---@param judge_colors fun(judge: integer): gui.Color
---@param judge_name string
function HitGraph:bind(hits, early, late, judge_colors, judge_name)
	self.judge_name = judge_name
	self.points = {}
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
			color = hit.kind == "hit" and hit.judge and judge_colors(hit.judge) or MISS_COLOR,
		}
	end
end

function HitGraph:draw()
	Painter.setColorRgb(1, 1, 1)
	self.background:draw(0, 0)
	for _, point in ipairs(self.points) do
		Painter.setColorTable(point.color)
		love.graphics.circle("fill", point.x, point.y, 1.5)
	end

	if self.judge_name ~= "" then
		local width = self.font:getWidth(self.judge_name) + 10
		Painter.setColorRgb(0, 0, 0, 0.5)
		love.graphics.rectangle("fill", NAME_X, NAME_Y, width, NAME_HEIGHT, 5, 5)
		Painter.setColorRgb(1, 1, 1)
		love.graphics.print(self.judge_name, self.font, NAME_X + 5, NAME_Y + (NAME_HEIGHT - self.font:getHeight()) / 2)
	end
end

return HitGraph
