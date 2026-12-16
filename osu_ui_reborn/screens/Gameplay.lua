local Screen = require("gui.Screen")
local View = require("gui.View")
local CompositeView = require("gui.CompositeView")

local Label = require("osu_ui_reborn.views.Label")
local PauseOverlay = require("osu_ui_reborn.views.PauseOverlay")
local Rectangle = require("osu_ui_reborn.views.Rectangle")
local Resources = require("osu_ui_reborn.Resources")

-- Seconds between the end of the chart and the result screen.
local RESULT_DELAY = 1
-- Black that fades out after a retry, as the legacy osu_ui's screenFade.
local RETRY_FADE_TIME = 0.7
local NOTICE_TIME = 1.5

---The play: the skin draws the playfield and its HUD, this screen pauses, retries and leaves.
---Keys are the default UI's defaults: Escape pauses, Shift+Escape quits, ` retries (hold),
---Space skips the intro, F3/F4 change the scroll speed, - and = the offset, Delete resets it.
---@class osu_ui_reborn.screens.Gameplay : gui.Screen
---@operator call: osu_ui_reborn.screens.Gameplay
---@field ui osu_ui_reborn.UserInterface
---@field gameplay rizu.api.Gameplay
---@field pause_overlay osu_ui_reborn.views.PauseOverlay
---@field fade osu_ui_reborn.views.Rectangle
---@field notice osu_ui_reborn.views.Label
---@field summary osu_ui_reborn.views.Label
---@field is_unscored boolean
---@field is_playing boolean
---@field finished_for number? Seconds since the chart ended.
---@field retry_fade number
---@field notice_time number
local Gameplay = Screen + {}

---@param ui osu_ui_reborn.UserInterface
function Gameplay:new(ui)
	Screen.new(self)
	self.ui = ui
	self.gameplay = ui.api.gameplay
	self.is_unscored = false
	self.is_playing = false
	self.retry_fade = 0
	self.notice_time = -math.huge

	-- The skin draws with its own colours and ignores the screen opacity. As one layer it fades
	-- through a canvas.
	local skin_layer = self.root:add(CompositeView()):anchorFill(0, 0, 0, 0)
	skin_layer:add(View()):anchorFill(0, 0, 0, 0):setDraw(function()
		self:drawSkin(self.gameplay.drawPlayfield)
	end)
	skin_layer:add(View()):anchorFill(0, 0, 0, 0):setDraw(function()
		self:drawSkin(self.gameplay.drawHud)
	end)

	local font = Resources.getFont(24)
	self.notice = self.root:add(Label(font, "", {1, 1, 1, 1}, "center"):setShadow(true))
	self.notice:setAlignment(0.5, 0):addPosition(0, 40)
	self.summary = self.root:add(Label(font, "", {1, 1, 1, 1}, "center"):setShadow(true))
	self.summary:setAlignment(0.5, 0.5)

	self.pause_overlay = self.root:add(PauseOverlay(
		function() self.gameplay:resume() end,
		function() self.gameplay:retry() end,
		function() self:quit() end
	))
	self.pause_overlay:anchorFill(0, 0, 0, 0)
	self.fade = self.root:add(Rectangle({0, 0, 0, 1}))
	self.fade:anchorFill(0, 0, 0, 0):setOpacity(0)
	self.root:setOpacity(0)
end

---Skins draw in drawable pixels over the whole window, outside the UI's scale.
---@private
---@param draw fun(gameplay: rizu.api.Gameplay, width: number, height: number, transform: love.Transform)
function Gameplay:drawSkin(draw)
	self.transform = self.transform or love.math.newTransform()
	love.graphics.push("all")
	love.graphics.scale(1 / self.ui_scale)
	draw(self.gameplay, self.width, self.height, self.transform)
	love.graphics.pop()
end

function Gameplay:enter()
	assert(self.gameplay:isLoaded(), "gameplay playfield is not ready")
	self.is_unscored = not self.gameplay:hasScoring()
	self.is_playing = true
	self.finished_for = nil
	self.retry_fade = 0
	self.summary:setText("")
	self.notice:setText("")
	self.pause_overlay:setReveal(0)
	love.keyboard.setKeyRepeat(false)
	love.keyboard.setTextInput(false)
	love.mouse.setVisible(false)
	self.root:fadeIn(0.5, "OutQuad")
	if self.gameplay:usesPointer() then
		self:flush()
		local x, y = love.mouse.getPosition()
		self.gameplay:movePointer(x, y, self.width, self.height, self.transform or love.math.newTransform())
	end
end

function Gameplay:exit()
	self.is_playing = false
	-- A resize replaces the screens; the play goes on in the new one.
	if not self.ui.rebuilding then
		self.gameplay:close()
	end
	love.keyboard.setKeyRepeat(true)
	love.keyboard.setTextInput(true)
	love.mouse.setVisible(true)
	Screen.exit(self)
	self.root:fadeOut(0.3, "OutQuad")
	return true
end

function Gameplay:quit()
	local ui = self.ui
	-- Fade to black and back, like the main menu <-> song select trip.
	if ui.transition_overlay:fadeToBlack(function()
		ui:setScreen(ui:ensureScreen("song_select"))
		ui.transition_overlay:fadeFromBlack()
	end) then
		return
	end
	ui:setScreen(ui:ensureScreen("song_select"), true)
end

---@param text string
function Gameplay:showNotice(text)
	self.notice:setText(text)
	self.notice_time = love.timer.getTime()
end

---@private
---@param key string
---@param modifiers gui.ModifierKeys?
---@return boolean? handled
function Gameplay:keyPressed(key, modifiers)
	local gameplay = self.gameplay
	local state = gameplay:getState()
	if self.pause_overlay:keyPressed(key) then
		return true
	elseif key == "escape" and modifiers and modifiers.shift then
		self:quit()
	elseif key == "escape" then
		if state == "play" or state == "pause-play" then
			gameplay:pause()
		elseif state == "pause" then
			gameplay:resume()
		end
	elseif key == "`" then
		if state == "play" or state == "pause" then
			gameplay:retry()
		end
	elseif key == "space" then
		gameplay:skipIntro()
	elseif key == "f3" or key == "f4" then
		gameplay:changeScrollSpeed(key == "f3" and -1 or 1)
		self:showNotice("Scroll speed: " .. gameplay:getScrollSpeedText())
	elseif key == "-" or key == "=" or key == "delete" then
		if key == "delete" then
			gameplay:resetLocalOffset()
		else
			gameplay:changeLocalOffset(key == "-" and -0.001 or 0.001)
		end
		self:showNotice(("Local offset: %dms"):format(math.floor(gameplay:getLocalOffset() * 1000 + 0.5)))
	else
		return
	end
	return true
end

---Releasing a held pause or retry before it completes cancels it.
---@private
---@param key string
function Gameplay:keyReleased(key)
	local gameplay = self.gameplay
	local state = gameplay:getState()
	if key == "escape" and state == "play-pause" then
		gameplay:resume()
	elseif key == "`" and state == "play-retry" then
		gameplay:resume()
	elseif key == "`" and state == "pause-retry" then
		gameplay:pause()
	end
end

---@param event {name: string, time: number, [integer]: any}
---@param modifiers gui.ModifierKeys?
function Gameplay:receive(event, modifiers)
	if self.is_unscored and not self.is_playing and event.name == "keypressed" then
		return self:summaryKeyPressed(event[1])
	end
	if event.name == "keypressed" and self:keyPressed(event[1], modifiers) then
		return true
	elseif event.name == "keyreleased" then
		self:keyReleased(event[1])
	end
	if self.gameplay:usesPointer()
		and (event.name == "mousemoved" or event.name == "mousepressed" or event.name == "mousereleased")
	then
		self.gameplay:movePointer(event[1], event[2], self.width, self.height, self.transform, event.time)
	end
	self.gameplay:receive(event)
end

---Gamemodes without scoring have no result screen: a summary takes its place.
---@private
---@param key string
---@return boolean handled
function Gameplay:summaryKeyPressed(key)
	if key == "return" or key == "escape" then
		self:quit()
	elseif key == "r" then
		local ok, err = self.gameplay:watchLocalReplay()
		if ok then
			self.is_playing = true
			self.summary:setText("")
		else
			self.summary:setText(tostring(err) .. "\nEnter: back")
		end
	elseif key == "`" then
		self.gameplay:retry()
		self.is_playing = true
		self.summary:setText("")
	end
	return true
end

---@private
---@param dt number
function Gameplay:observeCompletion(dt)
	local gameplay = self.gameplay
	if self.finished_for then
		self.finished_for = self.finished_for + dt
		if self.finished_for >= RESULT_DELAY then
			self.is_playing = false
			local ui = self.ui
			-- Fade to black and back, like the other screen trips.
			if not ui.transition_overlay:fadeToBlack(function()
				ui:showResult(true, false)
				ui.transition_overlay:fadeFromBlack()
			end) then
				ui:showResult(true)
			end
		end
		return
	elseif gameplay:getProgress() < 1 then
		return
	end
	if not self.is_unscored then
		self.finished_for = 0
		return
	end
	self.is_playing = false
	local status = gameplay:finish()
	local hits, misses = gameplay:getHitCounts()
	self.summary:setText(("Hit %d / Miss %d\n%s\nEnter: back | R: replay | `: retry"):format(
		hits, misses, status or "Autoplay or replay, no score saved"))
end

---@param dt number
function Gameplay:update(dt)
	Screen.update(self, dt)
	local gameplay = self.gameplay
	local state = gameplay:getState()
	local progress = gameplay:getStateProgress()

	if state == "pause-play" then
		self.pause_overlay:setReveal(1 - progress)
	elseif state == "pause" or state == "pause-retry" then
		self.pause_overlay:setReveal(1)
	else
		self.pause_overlay:setReveal(0)
	end

	-- Holding retry darkens the screen; the black then fades out over the restarted chart.
	if state == "play-retry" or state == "pause-retry" then
		self.retry_fade = progress
	else
		self.retry_fade = math.max(0, self.retry_fade - dt / RETRY_FADE_TIME)
	end
	self.fade:setOpacity(self.retry_fade)

	local notice_age = love.timer.getTime() - self.notice_time
	self.notice:setOpacity(math.min(1, math.max(0, (NOTICE_TIME - notice_age) / 0.3)))

	if state == "play" and not love.window.hasFocus() and not self.ui.autoplay then
		gameplay:pause()
	end

	if self.is_unscored and gameplay:isLoaded() then
		gameplay:update(dt)
		if not self.is_playing and gameplay:getProgress() < 1 then
			self.is_playing = true
			self.summary:setText("")
		end
	end
	if self.is_playing then
		self:observeCompletion(dt)
	end
end

return Gameplay
