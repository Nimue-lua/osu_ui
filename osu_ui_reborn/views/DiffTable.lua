local View = require("gui.View")
local Painter = require("gui.Painter")
local Color = require("ui.Color")
local MsdFormatter = require("ui.formatters.MsdFormatter")

local Resources = require("osu_ui_reborn.Resources")

local WIDTH = 375
local DECAY = 0.69
local FRAME_TIME = 1 / 60
local FADE_TIME = 0.7

---The MSD overview under the chart list: overall MSD, the two strongest
---patterns, the long note ratio and the chart format.
---@class osu_ui_reborn.views.DiffTable : gui.View
---@operator call: osu_ui_reborn.views.DiffTable
---@field msd number
---@field msd_visual number
---@field first_pattern string
---@field second_pattern string?
---@field ln_percent string
---@field ln_color gui.Color
---@field format_level string
---@field age number
local DiffTable = View + {}

function DiffTable:new()
	View.new(self)
	self.msd = 0
	self.msd_visual = 0
	self.first_pattern = "NO PATTERNS"
	self.second_pattern = nil
	self.ln_percent = "0"
	self.ln_color = {1, 1, 1, 1}
	self.format_level = ""
	self.age = FADE_TIME
	self.msd_color = {1, 1, 1, 1}
	self.msd_font = Resources.getFont(32)
	self.big_font = Resources.getFont(20)
	self.small_font = Resources.getFont(16)
	local _, height = Resources.sprites["menu-button-background"]:getDimensions()
	self:setSize(WIDTH, height * 0.555)
end

---@param cvf ui.formatters.ChartviewFormatter
---@param time_rate number
function DiffTable:bind(cvf, time_rate)
	local chartview = cvf.chartview
	self.msd = 0
	if chartview.msd_diff_data and chartview.msd_diff_rates then
		local overall = MsdFormatter(chartview.msd_diff_data, chartview.msd_diff_rates):getOverall(time_rate)
		self.msd = overall == overall and overall or 0
	end
	local patterns = cvf:getPatterns()
	self.first_pattern = (patterns.top_full or "No patterns"):upper()
	self.second_pattern = patterns.second_full and patterns.second_full:upper() or nil
	local ln = cvf:getLongNoteRatio()
	self.ln_percent = ln.value:gsub("%%$", "")
	self.ln_color = ln.color
	local format = cvf:getFormat()
	if format == "BMS" or format == "KSH" or format == "OJN" then
		self.format_level = ("%s LV.%s"):format(format, cvf:getLevel())
	else
		self.format_level = format
	end
	self.age = 0
end

---@param dt number
function DiffTable:update(dt)
	self.age = self.age + dt
	local difference = (self.msd - self.msd_visual) * DECAY ^ (dt / FRAME_TIME)
	self.msd_visual = self.msd - difference
	Color.msdToColor(self.msd_visual, self.msd_color)
end

function DiffTable:draw()
	local background = Resources.sprites["menu-button-background"]
	Painter.setColorRgb(0, 0, 0, 0.7 + (self.mouse_over and 0.1 or 0))
	background:draw(0, 0, 0, WIDTH / background:getWidth(), 0.555)

	local t = 1 - math.min(1, self.age / FADE_TIME)
	local alpha = 1 - t * t * t
	local big, small = self.big_font, self.small_font
	local height = self.height

	Painter.setColorTable(self.msd_color)
	love.graphics.printf(("%05.2f"):format(self.msd_visual), self.msd_font, WIDTH - 90, (height - self.msd_font:getHeight()) / 2, 90, "center")

	local pattern_width = WIDTH - 100
	Painter.setColorRgb(1, 1, 1, alpha)
	if self.second_pattern then
		love.graphics.printf(self.first_pattern, big, 0, height / 2 - 11 - big:getHeight() / 2, pattern_width, "right")
		love.graphics.printf(self.second_pattern, small, 0, height / 2 + 11 - small:getHeight() / 2, pattern_width, "right")
	else
		love.graphics.printf(self.first_pattern, big, 0, (height - big:getHeight()) / 2, pattern_width, "right")
	end

	Painter.setColorRgb(self.ln_color[1], self.ln_color[2], self.ln_color[3], alpha)
	love.graphics.print(self.ln_percent, big, 15, height / 2 - 11 - big:getHeight() / 2)
	Painter.setColorRgb(1, 1, 1, alpha)
	love.graphics.print("% LN", big, 15 + big:getWidth(self.ln_percent), height / 2 - 11 - big:getHeight() / 2)
	love.graphics.print(self.format_level, big, 15, height / 2 + 11 - big:getHeight() / 2)
end

return DiffTable
