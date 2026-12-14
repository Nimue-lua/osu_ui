local View = require("gui.View")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")

local Resources = require("osu_ui_reborn.Resources")

local WIDTH = 330
local HEIGHT = 86
local AVATAR_X = 6
local AVATAR_SIZE = 74
local NAME_X = 86
local NAME_Y = 4
local MODE_MARGIN = 6
local MODE_ALPHA = 0.15
-- The card's background and border show only on hover, in this grey.
local CARD_GREY = 40 / 255

---The player card in song select's bottom bar, as the legacy osu_ui draws it while no leaderboard
---is selected: avatar, name and a faint mode icon.
---@class osu_ui_reborn.views.PlayerInfo : gui.View
---@operator call: osu_ui_reborn.views.PlayerInfo
---@field online rizu.api.Online
---@field username string
---@field font osu_ui_reborn.Font
---@field hover gui.anim.TweenValue
local PlayerInfo = View + {}

---@param online rizu.api.Online
function PlayerInfo:new(online)
	View.new(self)
	self.online = online
	self.username = ""
	self.font = Resources.getFont(18)
	self.hover = TweenValue({duration = 0.25, easing = "outQuad"})
	self.handles_mouse_input = true
	self:setSize(WIDTH, HEIGHT)
end

---@param username string
function PlayerInfo:setUsername(username)
	self.username = username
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

	local avatar = self.online:getAvatar(self.online:getAvatarUrl())
	if avatar then
		local w, h = avatar:getDimensions()
		Painter.setColorRgb(1, 1, 1)
		love.graphics.draw(avatar, AVATAR_X, AVATAR_X, 0, AVATAR_SIZE / w, AVATAR_SIZE / h)
	end

	Painter.setColorRgb(1, 1, 1)
	self.font:print(self.username, NAME_X, NAME_Y)

	local mode = Resources.sprites["mode-mania-small-for-charts"]
	Painter.setColorRgb(1, 1, 1, MODE_ALPHA)
	mode:draw(WIDTH - MODE_MARGIN - mode:getWidth(), MODE_MARGIN)
end

return PlayerInfo
