local View = require("gui.View")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")

local PackageConfig = require("osu_ui_reborn.Config")
local Resources = require("osu_ui_reborn.Resources")

local WIDTH = 330
local HEIGHT = 86
local AVATAR_X = 6
local AVATAR_SIZE = 74
local NAME_X = 86
local NAME_Y = 4
local STATS_X = 86
local PERFORMANCE_Y = 26
local ACCURACY_Y = 42
local LEVEL_Y = 58
local LEVEL_BAR_X = 126
local LEVEL_BAR_Y = 69
local RANK_Y = 15
local RANK_RIGHT = WIDTH - 7
local MODE_MARGIN = 6
local MODE_ALPHA = 0.15
-- The card's background and border show only on hover, in this grey.
local CARD_GREY = 40 / 255
local LEVEL_COLOUR = {252 / 255, 184 / 255, 6 / 255, 1}
-- Total score needed to reach each level, from the legacy osu_ui's formula:
-- score(k) = 5000/3 * (4k^3 - 3k^2 - k) + 1.25 * 1.8^(k-60), k = 1..100.
local LEVEL_THRESHOLDS = {0}
for k = 1, 100 do
	LEVEL_THRESHOLDS[k + 1] = 5000 / 3 * (4 * k ^ 3 - 3 * k ^ 2 - k) + 1.25 * 1.8 ^ (k - 60)
end

---@param rank integer
---@return number[] colour
local function rankColour(rank)
	if rank > 200000 then
		return {1, 1, 1, 40 / 255}
	elseif rank > 100000 then
		return {1, 1, 1, 80 / 255}
	elseif rank > 50000 then
		return {1, 1, 1, 100 / 255}
	elseif rank > 1000 then
		return {1, 1, 1, 110 / 255}
	elseif rank > 10 then
		return {1, 1, 1, 120 / 255}
	elseif rank > 1 then
		return {244 / 255, 218 / 255, 73 / 255, 120 / 255}
	end
	return {88 / 255, 171 / 255, 248 / 255, 120 / 255}
end

---@param value number
---@return string
local function thousands(value)
	local digits = ("%d"):format(math.floor(value + 0.5))
	return digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
end

---@param rating number
---@param calc string
---@return string
local function performanceText(rating, calc)
	if calc == "pp" then
		return ("Performance:%spp"):format(thousands(rating))
	end
	return ("Performance:%.2f %s"):format(rating, calc:upper())
end

---@param play_count integer
---@return integer level
---@return number percent 0..1 towards the next level
local function levelFor(play_count)
	-- There is no total score for the sea leaderboards; fake it from the
	-- play count, as the legacy osu_ui did.
	local score = play_count * 1000000
	local level = 1
	while level < 100 and score >= LEVEL_THRESHOLDS[level + 1] do
		level = level + 1
	end
	local this = LEVEL_THRESHOLDS[level]
	local next_threshold = LEVEL_THRESHOLDS[level + 1]
	local percent = next_threshold and (score - this) / (next_threshold - this) or 0
	return level, math.max(0, math.min(1, percent))
end

---The player card in song select's bottom bar: avatar, name and the player's
---standing on the leaderboard picked in the options (a global leaderboard by
---keymode, or their local profile), independent of the selected Chart and
---the score source.
---@class osu_ui_reborn.views.PlayerInfo : gui.View
---@operator call: osu_ui_reborn.views.PlayerInfo
---@field online rizu.api.Online
---@field scores rizu.api.Scores
---@field config osu_ui_reborn.Config
---@field username string
---@field font osu_ui_reborn.Font
---@field stats_font osu_ui_reborn.Font
---@field rank_font osu_ui_reborn.Font
---@field hover gui.anim.TweenValue
---@field has_stats boolean
---@field performance_text string
---@field accuracy_text string
---@field level_text string
---@field level_percent number
---@field rank_text string
---@field rank_colour number[]
---@field generation integer Bumped per refresh; stale local-profile replies are dropped.
---@field unsubscribers (fun())[]
local PlayerInfo = View + {}

---@param online rizu.api.Online
---@param scores rizu.api.Scores
---@param config osu_ui_reborn.Config
function PlayerInfo:new(online, scores, config)
	View.new(self)
	self.online = online
	self.scores = scores
	self.config = config
	self.username = ""
	self.font = Resources.getFont(18)
	self.stats_font = Resources.getFont(13)
	self.rank_font = Resources.getFont(50, "light")
	self.hover = TweenValue({duration = 0.25, easing = "outQuad"})
	self.handles_mouse_input = true
	self:setSize(WIDTH, HEIGHT)
	self.has_stats = false
	self.performance_text = ""
	self.accuracy_text = ""
	self.level_text = ""
	self.level_percent = 0
	self.rank_text = ""
	self.rank_colour = {1, 1, 1, 1}
	self.generation = 0
	self.unsubscribers = {
		config:subscribeString(PackageConfig.keys.stats_source, function() self:refresh() end),
		online:on("account_changed", function() self:refresh() end),
		online:on("leaderboards_changed", function() self:refresh() end),
	}
	self:refresh()
end

function PlayerInfo:unload()
	for _, unsubscribe in ipairs(self.unsubscribers) do
		unsubscribe()
	end
	self.unsubscribers = {}
end

---@param username string
function PlayerInfo:setUsername(username)
	self.username = username
end

function PlayerInfo:clearStats()
	self.has_stats = false
	self.performance_text = ""
	self.accuracy_text = ""
	self.level_text = ""
	self.level_percent = 0
	self.rank_text = ""
end

---@param rating number
---@param calc string
---@param accuracy number 0..1
---@param play_count integer
---@param rank integer?
function PlayerInfo:setStats(rating, calc, accuracy, play_count, rank)
	self.has_stats = true
	self.performance_text = performanceText(rating, calc)
	self.accuracy_text = ("Accuracy:%.2f%%"):format(accuracy * 100)
	local level, percent = levelFor(play_count)
	self.level_text = ("Lv%d"):format(level)
	self.level_percent = percent
	if rank and rank > 0 then
		self.rank_text = ("#%d"):format(rank)
		self.rank_colour = rankColour(rank)
	else
		self.rank_text = ""
	end
end

---Re-reads the statistics for the source picked in the options.
function PlayerInfo:refresh()
	self.generation = self.generation + 1
	local source = self.config:getString(PackageConfig.keys.stats_source)
	if source == "hidden" then
		self:clearStats()
		return
	end
	if source ~= "local" then
		local boards = self.online:getLeaderboards()
		local wanted = tonumber(source:match("^online:(%d+)$"))
		local board = boards[1]
		for _, candidate in ipairs(boards) do
			if candidate.id == wanted then board = candidate end
		end
		local stats = board and self.online:getLeaderboardStats(board.id)
		if stats then
			self:setStats(stats.rating, board.rating_calc, stats.accuracy, stats.play_count, stats.rank)
			return
		end
		if wanted then
			-- The picked board has no entry (or is not loaded yet): nothing to show.
			self:clearStats()
			return
		end
	end
	-- Local profile of the first inputmode, so it never follows the Chart.
	local generation = self.generation
	self.scores:getLocalProfile(self.scores:getLocalProfileModes()[1], function(profile)
		if generation ~= self.generation then return end
		if profile then
			self:setStats(profile.rating, "rizu", profile.accuracy, profile.play_count)
		else
			self:clearStats()
		end
	end)
end

---@param dt number
function PlayerInfo:update(dt)
	local hover = self.mouse_over and 1 or 0
	if self.hover.target ~= hover then self.hover:set(hover) end
	self.hover:update(dt)
end

function PlayerInfo:draw()
	local hover = self.hover:get()
	if hover > 0 then
		Painter.setColorRgb(CARD_GREY, CARD_GREY, CARD_GREY, hover)
		Resources.sprites["user-bg"]:draw(0, 0)
		Resources.sprites["user-border"]:draw(0, 0)
	end

	-- Rank and mode icon under the name and stats, as osu!stable's user-card
	-- depths have them (rank/mode below name/info).
	if self.has_stats and self.rank_text ~= "" then
		Painter.setColorTable(self.rank_colour)
		self.rank_font:printf(self.rank_text, 0, RANK_Y, RANK_RIGHT, "right")
	end

	local avatar = self.online:getAvatar(self.online:getAvatarUrl())
	if avatar then
		local w, h = avatar:getDimensions()
		Painter.setColorRgb(1, 1, 1)
		love.graphics.draw(avatar, AVATAR_X, AVATAR_X, 0, AVATAR_SIZE / w, AVATAR_SIZE / h)
	end

	local mode = Resources.sprites["mode-mania-small-for-charts"]
	Painter.setColorRgb(1, 1, 1, MODE_ALPHA)
	mode:draw(WIDTH - MODE_MARGIN - mode:getWidth(), MODE_MARGIN)

	Painter.setColorRgb(1, 1, 1)
	self.font:print(self.username, NAME_X, NAME_Y)

	if self.has_stats then
		self.stats_font:print(self.performance_text, STATS_X, PERFORMANCE_Y)
		self.stats_font:print(self.accuracy_text, STATS_X, ACCURACY_Y)
		self.stats_font:print(self.level_text, STATS_X, LEVEL_Y)

		local bar_bg = Resources.sprites["levelbar-bg"]
		local bar = Resources.sprites.levelbar
		local bar_width, bar_height = bar:getDimensions()
		Painter.setColorRgb(1, 1, 1, 0.5)
		bar_bg:draw(LEVEL_BAR_X, LEVEL_BAR_Y)
		local px, py, pw, ph = Painter.addScissor(LEVEL_BAR_X, LEVEL_BAR_Y, bar_width * self.level_percent, bar_height)
		Painter.setColorTable(LEVEL_COLOUR)
		bar:draw(LEVEL_BAR_X, LEVEL_BAR_Y)
		Painter.restoreScissor(px, py, pw, ph)
	end
end

return PlayerInfo
