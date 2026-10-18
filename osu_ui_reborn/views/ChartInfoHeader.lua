local View = require("gui.View")
local Painter = require("gui.Painter")

local Resources = require("osu_ui_reborn.Resources")

-- Seconds each line takes to fade in after the Chart changes, as in the legacy UI.
local FADE_TIMES = {0.2, 0.25, 0.3, 0.4, 0.5}

---The Chart name, source and facts in the top left corner.
---@class osu_ui_reborn.views.ChartInfoHeader : gui.View
---@operator call: osu_ui_reborn.views.ChartInfoHeader
---@field lines string[]
---@field ranked boolean
---@field age number
local ChartInfoHeader = View + {}

function ChartInfoHeader:new()
	View.new(self)
	self.lines = {"", "", "", "", ""}
	self.ranked = false
	self.age = math.huge
	self.fonts = {
		Resources.getFont(25),
		Resources.getFont(16),
		Resources.getFont(16, "bold"),
		Resources.getFont(16),
		Resources.getFont(11),
	}
	-- Baselines are the legacy label tops: y = -5, 20, 39, 59, 76.
	self.ys = {-5, 20, 39, 59, 76}
	self.xs = {38, 40, 5, 5, 4}
end

---@param cvf ui.formatters.ChartviewFormatter
function ChartInfoHeader:bind(cvf)
	local chartview = cvf.chartview
	local name = cvf:getName()
	local title = ("%s - %s%s"):format(cvf:getArtist(), cvf:getTitle(), name and (" [" .. name .. "]") or "")

	local creator = chartview.creator
	if not creator or creator == "" then creator = "Unknown" end
	local source = ("Mapped by %s"):format(creator)
	if chartview.format == "stepmania" then
		local pack = (chartview.set_dir or "Not in a pack"):match("([^/]*)/*$")
		source = ("Mapped by %s (From %s)"):format(creator, pack)
	end

	local notes = chartview.notes_count or 0
	local objects = chartview.judges_count or notes
	local difficulty = cvf:getDifficulty()
	local calc = ({["★"] = "Star rate"})[difficulty.postfix] or difficulty.postfix

	self.lines = {
		title,
		source,
		("Length: %s BPM: %s Objects: %i"):format(cvf:getDuration(), cvf:getTempo().avg, objects),
		("Notes: %i Long notes: %i"):format(notes, math.max(0, objects - notes)),
		("Keys: %s HP:%g %s: %s"):format(cvf:getMode(), chartview.osu_hp or 8, calc, difficulty.value),
	}
	self.ranked = cvf:isRanked()
	self.age = 0
end

---@param dt number
function ChartInfoHeader:update(dt)
	self.age = self.age + dt
end

function ChartInfoHeader:draw()
	local icon = Resources.sprites[self.ranked and "selection-ranked" or "selection-unranked"]
	local iw, ih = icon:getDimensions()
	Painter.setColorRgb(1, 1, 1, math.min(1, self.age / FADE_TIMES[1]))
	icon:draw(19 - iw / 2, 19 - ih / 2)

	for i, line in ipairs(self.lines) do
		Painter.setColorRgb(1, 1, 1, math.min(1, self.age / FADE_TIMES[i]))
		love.graphics.print(line, self.fonts[i], self.xs[i], self.ys[i])
	end
end

return ChartInfoHeader
