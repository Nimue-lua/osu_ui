local utf8 = require("utf8")
local Screen = require("gui.Screen")
local Painter = require("gui.Painter")
local View = require("gui.View")
local ChartviewFormatter = require("ui.formatters.ChartviewFormatter")
local BgaPreview = require("ui.views.BgaPreview")

local Localization = require("osu_ui_reborn.Localization")
local BottomBar = require("osu_ui_reborn.views.BottomBar")
local ChartPreview = require("osu_ui_reborn.views.ChartPreview")
local ChartTreeList = require("osu_ui_reborn.views.ChartTreeList")
local Rectangle = require("osu_ui_reborn.views.Rectangle")
local ScoreList = require("osu_ui_reborn.views.ScoreList")
local SelectBackground = require("osu_ui_reborn.views.SelectBackground")
local ScrollBar = require("osu_ui_reborn.views.ScrollBar")
local SelectLogo = require("osu_ui_reborn.views.SelectLogo")
local Spectrum = require("osu_ui_reborn.views.Spectrum")
local TopBar = require("osu_ui_reborn.views.TopBar")
local Resources = require("osu_ui_reborn.Resources")

-- Everything below is positioned in osu!'s 768-high sprite space, using the
-- coordinates of the legacy osu_ui select screen.
local SLIDE_DISTANCE = 176
local TREE_SLIDE_DISTANCE = 640
-- The score list slides in from the left by this much, as in the legacy select screen.
local SCORE_SLIDE_DISTANCE = 450
local ENTER_TIME = 0.7
local EXIT_TIME = 0.4
-- osu!stable dims the background to BackgroundAlpha 0.6 on entering a mode
-- (blackness 0.4, approached 4% of the remaining difference per 60fps frame)
-- and flashes an additive white overlay at 0.1 alpha on Chart change, fading
-- linearly over 500 ms.
local DIM_TARGET = 0.4
local DIM_RATE = 0.04
local FLASH_ALPHA = 0.1
local FLASH_TIME = 0.5
-- The chart list scrolls back to the selection when the pointer returns to
-- the left part of the screen.
local RETURN_AREA_WIDTH = 502
local SCROLL_TRACK_Y = 117
local SCROLL_TRACK_HEIGHT = 561

---@class osu_ui_reborn.screens.SongSelect : gui.Screen
---@operator call: osu_ui_reborn.screens.SongSelect
---@field ui osu_ui_reborn.UserInterface
---@field localization osu_ui_reborn.Localization
---@field chartview_formatter ui.formatters.ChartviewFormatter
---@field chart_tree osu_ui_reborn.views.ChartTreeList
---@field score_list osu_ui_reborn.views.ScoreList
---@field top gui.View The top bar; slides on entry and exit.
---@field top_bar osu_ui_reborn.views.TopBar
---@field search string
---@field bottom gui.View The bottom bar; slides on entry and exit.
---@field bottom_bar osu_ui_reborn.views.BottomBar
---@field background osu_ui_reborn.views.SelectBackground
---@field background_video ui.views.BgaPreview
---@field chart_preview osu_ui_reborn.views.ChartPreview
---@field dim osu_ui_reborn.views.Rectangle
---@field dim_alpha number
---@field flash gui.View
---@field flash_age number
---@field in_return_area boolean
---@field unsubscribers (fun())[]
---@field logo osu_ui_reborn.views.SelectLogo
local SongSelect = Screen + {}

---@param ui osu_ui_reborn.UserInterface
function SongSelect:new(ui)
	Screen.new(self)
	self.ui = ui
	self.localization = ui.localization or Localization()
	local api = ui.api
	self.chartview_formatter = ChartviewFormatter(api.charts:getSelectedChart(), api.settings)
	self.flash_age = math.huge
	self.dim_alpha = 0
	self.in_return_area = false
	self.unsubscribers = {}

	self.background = self.root:add(SelectBackground(api.media)):anchorFill(0, 0, 0, 0)
	-- The Chart's video, fullscreen over the background image. The dim above
	-- darkens the image and the video together; the notes preview window
	-- added below sits above it undimmed.
	self.background_video = self.root:add(BgaPreview(api.media)):anchorFill(0, 0, 0, 0)
	self.dim = self.root:add(Rectangle({0, 0, 0, 0}))
	self.dim:anchorFill(0, 0, 0, 0)

	self:createCenter()
	self.bottom_bar = self.root:add(BottomBar(ui, {
		on_back = function() self:back() end,
		on_mods = function() self.ui.transition_overlay:showMods() end,
		on_random = function() self:random() end,
		on_options = function() self.ui.transition_overlay:showSettings() end,
	}))
	self.bottom = self.bottom_bar
	self.top_bar = self.root:add(TopBar(api, {
		on_sort = function(value)
			self.chart_tree:fadeOut()
			api.charts:setSort(value)
			self.top_bar:syncSort()
		end,
		on_group = function(value)
			self.chart_tree:fadeOut()
			api.charts:setLocationsInCollections(value)
		end,
		on_collection = function(value)
			self.chart_tree:fadeOut()
			api.charts:selectCollection(value)
		end,
	}, self.localization))
	self.top = self.top_bar
	self.search = api.charts:getSearch()
	self.top_bar:setSearchText(self.search)

	-- Over everything: the logo sits on top of the bottom bar.
	local logo = self.root:add(SelectLogo(function() self:play() end, function() return ui:getBeat() end))
	local logo_width, logo_height = Resources.sprites.logo:getDimensions()
	-- Centered 64 from the right and 49 from the bottom edge.
	logo:setAlignment(1, 1):addPosition(logo_width / 2 - 64, logo_height / 2 - 49)
	-- Child of the logo, so the ring rides its slide and hover scale.
	logo:add(Spectrum(api.media, logo_width * 0.47)):setAlignment(0.5, 0.5)
	self.logo = logo

	-- The Chart's notes preview in a small floating window above the dim
	-- and the panels, so it stays draggable over them: drag its interior to
	-- move it, an edge or corner to resize it. The video is not in here; it
	-- stays in the fullscreen background above.
	self.chart_preview = self.root:add(ChartPreview(api.media)):anchorFixed(452, 176, 320, 240)

	-- Additive white, as osu!stable's whiteOverlay; the renderer resets the blend mode per view.
	self.flash = self.root:add(View())
	self.flash:anchorFill(0, 0, 0, 0):setOpacity(0)
	self.flash:setDraw(function()
		love.graphics.setBlendMode("add")
		Painter.setColorRgb(1, 1, 1, 1)
		Resources.sprites.pixel:draw(0, 0, 0, self.flash.width, self.flash.height)
		love.graphics.setBlendMode("alpha")
	end)
end

---@private
function SongSelect:createCenter()
	local api = self.ui.api
	self.chart_tree = self.root:add(ChartTreeList(api.charts, function() self:play() end))
	-- osu!stable positions the tree 340 units from the right in its 480-high
	-- space, which is 544 units in this package's 768-high coordinate space.
	self.chart_tree:anchorFixed(0, 0, 544, 0):setAlignmentX(1):fillHeight(0, 0)

	self.score_list = self.root:add(ScoreList(api.scores, function() return self:getUsername() end, function(index)
		self.ui:openScore(index)
	end))
	self.score_list:anchorFixed(5, 145, ScoreList.VIEW_WIDTH, 430)

	local scroll_bar = self.root:add(ScrollBar(self.chart_tree))
	scroll_bar:anchorFixed(0, SCROLL_TRACK_Y, 5, SCROLL_TRACK_HEIGHT):setAlignmentX(1)
end

---@return string
function SongSelect:getUsername()
	return self.ui.api.online:getUsername() or self.localization:get("UserProfile_Guest")
end

---@private
---@param chart rizu.api.Chart?
function SongSelect:bindChartview(chart)
	-- The selected Chart is first announced as a row that is not loaded yet.
	if not chart or not chart.hash then return end
	local formatter = self.chartview_formatter
	local rate = self.ui.api.play:getRate()
	formatter:setChartview(chart)
	formatter:setTimeRate(rate)
	self.top_bar.header:bind(formatter)
	self.bottom_bar.diff_table:bind(formatter, self.ui.api.charts:getSelectedPatterns())
	self.bottom_bar:syncModsLine()
end

function SongSelect:enter()
	local api = self.ui.api
	self.unsubscribers = {
		api.charts:on("selection_changed", function(chart)
			self:bindChartview(chart)
			self.flash_age = 0
		end),
		api.scores:on("scores_changed", function(loading)
			self.score_list:setLoading(loading)
			if not loading then
				self.score_list:reload()
			end
		end),
		api.play:on("rate_changed", function() self:bindChartview(api.charts:getSelectedChart()) end),
		api.play:on("mods_changed", function() self.bottom_bar:syncModsLine() end),
		api.charts:on("collections_changed", function() self.top_bar:syncCollections() end),
		api.online:on("account_changed", function() self.bottom_bar.player_info:setUsername(self:getUsername()) end),
	}

	love.keyboard.setTextInput(true)
	love.keyboard.setKeyRepeat(true)

	self.search = api.charts:getSearch()
	self.top_bar:setSearchText(self.search)
	self.bottom_bar.player_info:setUsername(self:getUsername())
	self.chart_tree:prepareForEnter()
	api.media:startPreview()
	api.scores:refresh()
	self.score_list:reload()
	self:bindChartview(api.charts:getSelectedChart())
	self.dim_alpha = 0
	self.flash_age = 0
	self.top_bar:syncSort()
	self.top_bar:syncCollections()

	-- The legacy screen tied every part to its fading alpha: the top and bottom bars slide in
	-- vertically, the tree from the right and the score list from the left, all over 0.7 s.
	self.root:setOpacity(0):fadeIn(ENTER_TIME, "OutCubic")
	self.top:setOffset(0, -SLIDE_DISTANCE):moveTo(0, 0, ENTER_TIME, "OutCubic")
	self.bottom:setOffset(0, SLIDE_DISTANCE):moveTo(0, 0, ENTER_TIME, "OutCubic")
	self.logo:setOffset(0, SLIDE_DISTANCE):moveTo(0, 0, ENTER_TIME, "OutCubic")
	self.chart_tree:setOffset(TREE_SLIDE_DISTANCE, 0):moveTo(0, 0, ENTER_TIME, "OutCubic")
	self.score_list:setOffset(-SCORE_SLIDE_DISTANCE, 0):moveTo(0, 0, ENTER_TIME, "OutCubic")
	self.score_list:restartAnimation()
end

function SongSelect:exit()
	for _, unsubscribe in ipairs(self.unsubscribers) do
		unsubscribe()
	end
	self.unsubscribers = {}
	Screen.exit(self)
	-- Reverse of enter(): everything slides back out while the screen fades, as the legacy
	-- alpha-tied transitOut did. The manager keeps this screen visible until the fade ends.
	self.root:fadeOut(EXIT_TIME, "InQuad")
	self.top:moveTo(0, -SLIDE_DISTANCE, EXIT_TIME, "InQuad")
	self.bottom:moveTo(0, SLIDE_DISTANCE, EXIT_TIME, "InQuad")
	self.logo:moveTo(0, SLIDE_DISTANCE, EXIT_TIME, "InQuad")
	self.chart_tree:moveTo(TREE_SLIDE_DISTANCE, 0, EXIT_TIME, "InQuad")
	self.score_list:moveTo(-SCORE_SLIDE_DISTANCE, 0, EXIT_TIME, "InQuad")
	return true
end

function SongSelect:unload()
	if self.unsubscribers[1] then
		self:exit()
	end
	Screen.unload(self)
end

function SongSelect:back()
	self:setSearch("")
	local ui = self.ui
	ui.transition_overlay:fadeToBlack(function()
		ui:setScreen(ui:ensureScreen("main_screen"))
		ui.transition_overlay:fadeFromBlack()
	end)
end

---@param autoplay boolean?
function SongSelect:play(autoplay)
	if self.ui.api.charts:canPlaySelectedChart() then
		self.ui:loadSelectedChart(autoplay or false)
	end
end

function SongSelect:random()
	local charts = self.ui.api.charts
	if love.keyboard.isDown("lshift", "rshift") then
		charts:undoRandomSet()
	else
		charts:selectRandomSet()
	end
end

---@param text string
function SongSelect:setSearch(text)
	if text == self.search then return end
	self.search = text
	self.top_bar:setSearchText(text)
	self.chart_tree:fadeOut()
	self.ui.api.charts:setSearch(text)
end

---@param event {name: string, [integer]: any}
---@param modifiers gui.ModifierKeys?
function SongSelect:receive(event, modifiers)
	-- A modal in the overlay owns the keyboard while it is open. Stay out of
	-- the way (without consuming the event, so it still dispatches to the modal).
	-- The settings overlay is not a modal: only the keys it handles (typing
	-- into its search, Backspace, Escape) are left to it via view dispatch;
	-- everything else (Enter, arrows, F2/F6/F7) still acts on this screen.
	local overlay = self.ui.transition_overlay
	if overlay and overlay.active_modal then return end
	local panel = overlay and overlay.settings_panel
	if panel and panel.open and (event.name == "textinput"
		or event.name == "keypressed" and (event[1] == "escape" or event[1] == "backspace")) then
		return
	end
	if event.name == "textinput" then
		if modifiers and (modifiers.control or modifiers.alt) then return end
		self:setSearch(self.search .. event[1])
		return true
	elseif event.name ~= "keypressed" then
		return
	end

	local key = event[1]
	if key == "escape" then
		if self.search == "" then
			self:back()
		else
			self:setSearch("")
		end
		return true
	elseif key == "backspace" then
		local offset = utf8.offset(self.search, -1)
		if offset then
			self:setSearch(self.search:sub(1, offset - 1))
		end
		return true
	elseif key == "return" or key == "kpenter" then
		-- Ctrl+Enter plays with autoplay, as in osu!.
		self:play(modifiers and modifiers.control)
		return true
	elseif key == "f2" then
		self:random()
		return true
	elseif key == "f6" or key == "f7" then
		self.ui.api.play:changeRate(key == "f6" and -1 or 1)
		return true
	end
end

---@param dt number
function SongSelect:update(dt)
	Screen.update(self, dt)

	self.dim_alpha = self.dim_alpha + (DIM_TARGET - self.dim_alpha) * DIM_RATE * math.min(1, dt * 60)
	self.dim.color[4] = self.dim_alpha

	self.flash_age = self.flash_age + dt
	self.flash:setOpacity(math.max(0, 1 - self.flash_age / FLASH_TIME) * FLASH_ALPHA)

	-- While a modal covers this screen, neither the return-area focus nor the
	-- right-button scrub may act on the list behind it. The settings overlay
	-- covers the return area, so entering it must not refocus the list, but
	-- the scrub still works over the exposed list (its mouse_over is false
	-- while the pointer is over the panel itself).
	local overlay = self.ui.transition_overlay
	if overlay and overlay.active_modal then
		self.in_return_area = false
		return
	end

	local mouse_x, mouse_y = love.mouse.getPosition()
	local local_x, local_y = self.root.world_transform:inverseTransformPoint(mouse_x, mouse_y)
	local in_return_area = local_x >= 0 and local_x < RETURN_AREA_WIDTH
	local settings_open = overlay and overlay.settings_panel and overlay.settings_panel.open
	if in_return_area and not self.in_return_area and not settings_open then
		self.chart_tree:focusSelectedChart()
	end
	self.in_return_area = in_return_area

	-- Holding the right button over the list scrubs through it.
	local tree = self.chart_tree
	if tree.mouse_over and love.mouse.isDown(2) then
		local fraction = math.min(math.max((local_y - SCROLL_TRACK_Y) / SCROLL_TRACK_HEIGHT, 0), 1)
		tree:stopScrollMotion()
		tree:scrollTo(tree:getMaxScroll() * fraction, true)
	end
end

return SongSelect
