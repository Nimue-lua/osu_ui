local View = require("gui.View")
local Painter = require("gui.Painter")

local Resources = require("osu_ui_reborn.Resources")

local WIDTH = 375
local DECAY = 0.69
local FRAME_TIME = 1 / 60
local FADE_TIME = 0.7

---Difficulty, patterns, long note ratio and format for the selected chart.
---@class osu_ui_reborn.views.DiffTable : gui.View
---@operator call: osu_ui_reborn.views.DiffTable
---@field difficulty number?
---@field difficulty_visual number
---@field difficulty_postfix string
---@field difficulty_color gui.Color
---@field first_pattern string
---@field second_pattern string?
---@field ln_percent string
---@field ln_color gui.Color
---@field format_level string
---@field age number
local DiffTable = View + {}

function DiffTable:new()
	View.new(self)
	self.difficulty_visual = 0
	self.difficulty_postfix = ""
	self.first_pattern = "NO PATTERNS"
	self.second_pattern = nil
	self.ln_percent = "0"
	self.ln_color = {1, 1, 1, 1}
	self.format_level = ""
	self.age = FADE_TIME
	self.difficulty_color = {1, 1, 1, 1}
	self.difficulty_font = Resources.getFont(32)
	self.big_font = Resources.getFont(20)
	self.small_font = Resources.getFont(16)
	self.postfix_font = Resources.getFont(11)
	local _, height = Resources.sprites["menu-button-background"]:getDimensions()
	self:setSize(WIDTH, height * 0.555)
end

---@param cvf ui.formatters.ChartviewFormatter
---@param chart_patterns rizu.library.ChartPatterns?
function DiffTable:bind(cvf, chart_patterns)
	local difficulty = cvf:getDifficulty()
	self.difficulty = tonumber(difficulty.value)
	self.difficulty_postfix = difficulty.postfix
	self.difficulty_color = difficulty.color

	local patterns = chart_patterns and chart_patterns.patterns
	local first = patterns and patterns[1]
	local second = patterns and patterns[2]
	self.first_pattern = first and first.pattern:gsub("_", " "):upper() or "NO PATTERNS"
	self.second_pattern = second and second.pattern:gsub("_", " "):upper() or nil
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
	if self.difficulty then
		local difference = (self.difficulty - self.difficulty_visual) * DECAY ^ (dt / FRAME_TIME)
		self.difficulty_visual = self.difficulty - difference
	else
		self.difficulty_visual = 0
	end
end

function DiffTable:draw()
	local background = Resources.sprites["menu-button-background"]
	Painter.setColorRgb(0, 0, 0, 0.7 + (self.mouse_over and 0.1 or 0))
	background:draw(0, 0, 0, WIDTH / background:getWidth(), 0.555)

	local t = 1 - math.min(1, self.age / FADE_TIME)
	local alpha = 1 - t * t * t
	local big, small = self.big_font, self.small_font
	local height = self.height

	Painter.setColorTable(self.difficulty_color)
	local value = self.difficulty and ("%.1f"):format(self.difficulty_visual) or "—"
	local difficulty_font = self.difficulty_font
	local postfix_font = self.postfix_font
	local y = (height - difficulty_font:getHeight() - postfix_font:getHeight()) / 2
	difficulty_font:printf(value, WIDTH - 90, y, 90, "center")
	postfix_font:printf(self.difficulty_postfix, WIDTH - 90, y + difficulty_font:getHeight(), 90, "center")

	local pattern_width = WIDTH - 100
	Painter.setColorRgb(1, 1, 1, alpha)
	if self.second_pattern then
		big:printf(self.first_pattern, 0, height / 2 - 11 - big:getHeight() / 2, pattern_width, "right")
		small:printf(self.second_pattern, 0, height / 2 + 11 - small:getHeight() / 2, pattern_width, "right")
	else
		big:printf(self.first_pattern, 0, (height - big:getHeight()) / 2, pattern_width, "right")
	end

	Painter.setColorRgb(self.ln_color[1], self.ln_color[2], self.ln_color[3], alpha)
	big:print(self.ln_percent, 15, height / 2 - 11 - big:getHeight() / 2)
	Painter.setColorRgb(1, 1, 1, alpha)
	big:print("% LN", 15 + big:getWidth(self.ln_percent), height / 2 - 11 - big:getHeight() / 2)
	big:print(self.format_level, 15, height / 2 + 11 - big:getHeight() / 2)
end

return DiffTable
