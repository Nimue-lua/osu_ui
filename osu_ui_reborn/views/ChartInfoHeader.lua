local View = require("gui.View")
local Painter = require("gui.Painter")

local Localization = require("osu_ui_reborn.Localization")
local Resources = require("osu_ui_reborn.Resources")

-- osu!stable reveals each line with a linear fade that starts after a delay:
-- details..details6 start at 0/100/200/200/300/300 ms and take 400/400/400/500/500/500 ms.
local REVEAL = {
	{delay = 0, duration = 0.4},
	{delay = 0.1, duration = 0.4},
	{delay = 0.2, duration = 0.4},
	{delay = 0.2, duration = 0.5},
	{delay = 0.3, duration = 0.5},
}
local ICON_FADE = 0.4
local lg = love.graphics

---The Chart name, source and facts in the top left corner.
---@class osu_ui_reborn.views.ChartInfoHeader : gui.View
---@operator call: osu_ui_reborn.views.ChartInfoHeader
---@field lines string[]
---@field ranked boolean
---@field age number
---@field alphas number[]
---@field localization osu_ui_reborn.Localization
local ChartInfoHeader = View + {}

---@param localization osu_ui_reborn.Localization?
function ChartInfoHeader:new(localization)
	View.new(self)
	self.localization = localization or Localization()
	self.lines = {"", "", "", "", ""}
	self.ranked = false
	self.age = math.huge
	self.alphas = {1, 1, 1, 1, 1}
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

	local text = self.localization
	local creator = chartview.creator
	if not creator or creator == "" then creator = "Unknown" end
	local source = text:get("SongSelection_BeatmapInfoCreator"):format(creator)
	if chartview.format == "stepmania" then
		local pack = (chartview.set_dir or "Not in a pack"):match("([^/]*)/*$")
		source = text:get("SongSelection_BeatmapInfoPack"):format(creator, pack)
	end

	local notes = chartview.notes_count or 0
	local objects = chartview.judges_count or notes
	local difficulty = cvf:getDifficulty()
	local calc = ({["★"] = "Star rate"})[difficulty.postfix] or difficulty.postfix

	self.lines = {
		title,
		source,
		text:get("SongSelection_BeatmapInfo"):format(cvf:getDuration(), tonumber(cvf:getTempo().avg) or 0, objects),
		text:get("SongSelection_NotesInfo"):format(notes, math.max(0, objects - notes)),
		text:get("SongSelection_KeysInfo"):format(cvf:getMode(), chartview.osu_hp or 8, calc, difficulty.value),
	}
	self.ranked = cvf:isRanked()
	self.age = 0
	self.alphas = {0, 0, 0, 0, 0}
end

---@param dt number
function ChartInfoHeader:update(dt)
	self.age = self.age + dt
	for i, reveal in ipairs(REVEAL) do
		self.alphas[i] = math.max(0, math.min(1, (self.age - reveal.delay) / reveal.duration))
	end
end

function ChartInfoHeader:draw()
	local icon = Resources.sprites[self.ranked and "selection-ranked" or "selection-unranked"]
	local iw, ih = icon:getDimensions()
	Painter.setColorRgb(1, 1, 1, math.min(1, self.age / ICON_FADE))
	-- osu!stable pops the ranked icon: scale 0.92 -> 1.4 over 200 ms, then 1.4 -> 1
	-- over another 200 ms, both with InQuad easing.
	local scale = 1
	if self.ranked and self.age < 0.2 then
		local t = self.age / 0.2
		scale = 0.92 + 0.48 * t * t
	elseif self.ranked and self.age < 0.4 then
		local t = (self.age - 0.2) / 0.2
		scale = 1.4 - 0.4 * t * t
	end
	lg.push("transform")
	lg.translate(19, 19)
	lg.scale(scale, scale)
	lg.translate(-19, -19)
	icon:draw(19 - iw / 2, 19 - ih / 2)
	lg.pop()

	for i, line in ipairs(self.lines) do
		Painter.setColorRgb(1, 1, 1, self.alphas[i])
		self.fonts[i]:print(line, self.xs[i], self.ys[i])
	end
end

return ChartInfoHeader
