local utf8 = require("utf8")
local Screen = require("gui.Screen")
local Painter = require("gui.Painter")
local Image = require("ui.views.Image")
local View = require("gui.View")
local ChartviewFormatter = require("ui.formatters.ChartviewFormatter")
local ModifierModel = require("sphere.models.ModifierModel")

local BackButton = require("osu_ui_reborn.views.BackButton")
local ChartInfoHeader = require("osu_ui_reborn.views.ChartInfoHeader")
local ChartPreview = require("osu_ui_reborn.views.ChartPreview")
local ChartTreeList = require("osu_ui_reborn.views.ChartTreeList")
local ComboBox = require("osu_ui_reborn.views.ComboBox")
local Dropdown = require("osu_ui_reborn.views.Dropdown")
local DiffTable = require("osu_ui_reborn.views.DiffTable")
local Label = require("osu_ui_reborn.views.Label")
local MouseBlocker = require("osu_ui_reborn.views.MouseBlocker")
local PlayerInfo = require("osu_ui_reborn.views.PlayerInfo")
local Rectangle = require("osu_ui_reborn.views.Rectangle")
local ScoreList = require("osu_ui_reborn.views.ScoreList")
local SelectBackground = require("osu_ui_reborn.views.SelectBackground")
local ScrollBar = require("osu_ui_reborn.views.ScrollBar")
local SearchBar = require("osu_ui_reborn.views.SearchBar")
local SelectLogo = require("osu_ui_reborn.views.SelectLogo")
local SettingsOverlay = require("osu_ui_reborn.views.SettingsOverlay")
local Spectrum = require("osu_ui_reborn.views.Spectrum")
local SpriteButton = require("osu_ui_reborn.views.SpriteButton")
local TabButton = require("osu_ui_reborn.views.TabButton")
local Resources = require("osu_ui_reborn.Resources")

-- Everything below is positioned in osu!'s 768-high sprite space, using the
-- coordinates of the legacy osu_ui select screen.
local TOP_HEIGHT = 155
local TOP_BLOCK_HEIGHT = 82
local BOTTOM_HEIGHT = 101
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
local TABS_SPACING = 118
-- The chart list scrolls back to the selection when the pointer returns to
-- the left part of the screen.
local RETURN_AREA_WIDTH = 502
local SCROLL_TRACK_Y = 117
local SCROLL_TRACK_HEIGHT = 561

local SORT_LABELS = {
	title = "By Title",
	artist = "By Artist",
	difficulty = "By Difficulty",
	level = "By Level",
	["notes count"] = "By Object Count",
	duration = "By Length",
	tempo = "By BPM",
	modtime = "By Date Added",
	["last played"] = "By Recently Played",
}
-- Sort functions that the legacy list did not offer.
local HIDDEN_SORTS = {id = true, ["set modtime"] = true}

---@type {text: string, sort: string?}[]
local TABS = {
	{text = "No Grouping", sort = "title"},
	{text = "By Difficulty", sort = "difficulty"},
	{text = "By Artist", sort = "artist"},
	{text = "Recently Played", sort = "last played"},
	{text = "Collections"},
}

local SCORE_SOURCES = {
	{label = "Normalscore", value = "local"},
	{label = "Global Ranking", value = "online"},
}

---@class osu_ui_reborn.screens.SongSelect : gui.Screen
---@operator call: osu_ui_reborn.screens.SongSelect
---@field ui osu_ui_reborn.UserInterface
---@field chartview_formatter ui.formatters.ChartviewFormatter
---@field chart_tree osu_ui_reborn.views.ChartTreeList
---@field score_list osu_ui_reborn.views.ScoreList
---@field top gui.View
---@field tab_layer gui.View
---@field player_info osu_ui_reborn.views.PlayerInfo
---@field sort_options osu_ui_reborn.views.Dropdown.Option[]
---@field search string
---@field bottom gui.View
---@field background osu_ui_reborn.views.SelectBackground
---@field chart_preview osu_ui_reborn.views.ChartPreview
---@field dim osu_ui_reborn.views.Rectangle
---@field dim_alpha number
---@field flash gui.View
---@field flash_age number
---@field header osu_ui_reborn.views.ChartInfoHeader
---@field diff_table osu_ui_reborn.views.DiffTable
---@field search_bar osu_ui_reborn.views.SearchBar
---@field mods_line osu_ui_reborn.views.Label
---@field sort_combo osu_ui_reborn.views.Dropdown
---@field group_combo osu_ui_reborn.views.Dropdown
---@field score_source_combo osu_ui_reborn.views.Dropdown
---@field collection_combo osu_ui_reborn.views.ComboBox
---@field tabs osu_ui_reborn.views.TabButton[]
---@field in_return_area boolean
---@field error_box osu_ui_reborn.views.Rectangle
---@field error_label osu_ui_reborn.views.Label
---@field error_time number
---@field unsubscribers (fun())[]
---@field logo osu_ui_reborn.views.SelectLogo
---@field settings_overlay osu_ui_reborn.views.SettingsOverlay
local SongSelect = Screen + {}

---@param ui osu_ui_reborn.UserInterface
function SongSelect:new(ui)
	Screen.new(self)
	self.ui = ui
	local api = ui.api
	self.chartview_formatter = ChartviewFormatter(api.charts:getSelectedChart(), api.settings)
	self.flash_age = math.huge
	self.dim_alpha = 0
	self.in_return_area = false
	self.unsubscribers = {}

	self.background = self.root:add(SelectBackground(api.media)):anchorFill(0, 0, 0, 0)
	-- The Chart's video and notes preview, stretched over the background
	-- image; the dim above it darkens all three together.
	self.chart_preview = self.root:add(ChartPreview(api.media)):anchorFill(0, 0, 0, 0)
	self.dim = self.root:add(Rectangle({0, 0, 0, 0}))
	self.dim:anchorFill(0, 0, 0, 0)

	self:createCenter()
	self:createBottom()
	self:createTop()

	-- Over everything: the logo sits on top of the bottom bar.
	local logo = self.root:add(SelectLogo(function() self:play() end, function() return ui:getBeat() end))
	local logo_width, logo_height = Resources.sprites.logo:getDimensions()
	-- Centered 64 from the right and 49 from the bottom edge.
	logo:setAlignment(1, 1):addPosition(logo_width / 2 - 64, logo_height / 2 - 49)
	-- Child of the logo, so the ring rides its slide and hover scale.
	logo:add(Spectrum(api.media, logo_width * 0.47)):setAlignment(0.5, 0.5)
	self.logo = logo

	self.error_box = self.root:add(Rectangle({0, 0, 0, 0.8}))
	self.error_box:setAlignment(0.5, 0.5):setPivot(0.5, 0.5):setOpacity(0)
	self.error_label = self.error_box:add(Label(Resources.getFont(24), "", {1, 0.6, 0.55, 1}, "center"))
	self.error_label:anchorFill(24, 12, 24, 12)
	self.error_time = -math.huge

	-- Additive white, as osu!stable's whiteOverlay; the renderer resets the blend mode per view.
	self.flash = self.root:add(View())
	self.flash:anchorFill(0, 0, 0, 0):setOpacity(0)
	self.flash:setDraw(function()
		love.graphics.setBlendMode("add")
		Painter.setColorRgb(1, 1, 1, 1)
		Resources.sprites.pixel:draw(0, 0, 0, self.flash.width, self.flash.height)
		love.graphics.setBlendMode("alpha")
	end)

	self.settings_overlay = self.root:add(SettingsOverlay(api, ui.config))
end

---Shows why a Chart or a score could not be loaded, for a few seconds.
---@param err string
function SongSelect:showError(err)
	local text = err:match("[^\n]+") or err
	local font = self.error_label.font
	self.error_label:setText(text)
	self.error_box:setSize(font:getWidth(text) + 48, font:getHeight() + 24)
	self.error_time = love.timer.getTime()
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

---@private
function SongSelect:createBottom()
	local bottom = self.root:add(View())
	bottom:anchorFixed(0, 0, 0, BOTTOM_HEIGHT):fillWidth(0, 0):setAlignmentY(1)
	self.bottom = bottom

	bottom:add(Image(Resources.sprites["songselect-bottom"], "fit")):anchorFill(0, 0, 0, 0)
	bottom:add(MouseBlocker()):anchorFill(0, 0, 0, 0)

	bottom:add(BackButton(Resources.getFont(20), function() self:back() end)):setAlignment(0, 1)

	local mode_icon = Resources.sprites["mode-mania-small"]
	local mode_width, mode_height = mode_icon:getDimensions()
	bottom:add(SpriteButton(Resources.sprites["selection-mode"], Resources.sprites["selection-mode-over"])):setAlignment(0, 1)
		:addPosition(224, 0)
	bottom:add(Image(mode_icon)):setAlignment(0, 1):addPosition(224 + 46 - mode_width / 2, -(56 - mode_height / 2))
	bottom:add(SpriteButton(Resources.sprites["selection-mods"], Resources.sprites["selection-mods-over"])):setAlignment(0, 1)
		:addPosition(316, 0)
	bottom:add(SpriteButton(Resources.sprites["selection-random"], Resources.sprites["selection-random-over"], function()
		self:random()
	end)):setAlignment(0, 1):addPosition(393, 0)
	bottom:add(SpriteButton(Resources.sprites["selection-options"], Resources.sprites["selection-options-over"], function()
		self.settings_overlay:show()
	end)):setAlignment(0, 1):addPosition(470, 0)

	-- Its bottom is 4 below the screen's, as in the legacy osu_ui.
	self.player_info = bottom:add(PlayerInfo(self.ui.api.online, self.ui.api.scores, self.ui.config))
	self.player_info:setAlignment(0, 1):addPosition(624, 4)

	-- Children of the bottom bar, as in the legacy screen, so they slide with it on entry and exit.
	-- Alignment is to the bar's bottom edge, which is the screen's: the same offsets as on the root.
	self.diff_table = bottom:add(DiffTable())
	self.diff_table:setAlignment(0, 1):addPosition(5, -105)

	local mods_x = 104 + 290
	local font = Resources.getFont(41)
	self.mods_line = bottom:add(Label(font, "", {1, 1, 1, 0.75}))
	-- 633 from the top of the 768-high space; the bar's top edge is at 667, i.e. -34 from it.
	self.mods_line:setSize(500, font:getHeight()):setAlignment(0, 0):addPosition(mods_x, -34)
end

---@private
function SongSelect:createTop()
	local api = self.ui.api
	local top = self.root:add(View())
	top:anchorFixed(0, 0, 0, TOP_HEIGHT):fillWidth(0, 0)
	self.top = top

	top:add(Image(Resources.sprites["songselect-top"], "fit")):anchorFill(0, 0, 0, 0)
	top:add(MouseBlocker()):anchorFixed(0, 0, 0, TOP_BLOCK_HEIGHT):fillWidth(0, 0)

	self.header = top:add(ChartInfoHeader())
	self.header:anchorFixed(0, 0, 500, 100)

	-- Tabs: the right-most one is the first and overlaps the ones to its left.
	-- They have their own layer so the active tab can come forward without
	-- covering the combo lists.
	self.tab_layer = top:add(View())
	self.tab_layer:anchorFill(0, 0, 0, 0)
	self.tabs = {}
	for i, definition in ipairs(TABS) do
		local tab = TabButton(definition.text, Resources.getFont(13), function() self:selectTab(i) end)
		tab:setAlignment(1, 0):addPosition(-15 - TABS_SPACING * (i - 1), 54)
		self.tabs[i] = tab
	end
	for i = #TABS, 1, -1 do
		self.tab_layer:add(self.tabs[i])
	end

	local search_bar = top:add(SearchBar())
	search_bar:anchorFixed(0, 82, 364, 35):setAlignmentX(1)
	self.search_bar = search_bar
	self.search = api.charts:getSearch()
	search_bar:setText(self.search)

	top:add(Image(Resources.sprites["rank-forum"])):setPosition(330, 117)

	-- The combos are added last so their lists open above the other controls.
	local combo_font = Resources.getFont(17)
	self.score_source_combo = top:add(Dropdown(combo_font, {0.08, 0.51, 0.7, 1}, {0.08, 0.51, 0.7, 1}, function(option)
		api.scores:setSource(option.value)
	end):setBoxSize(307, Dropdown.boxHeight(29)))
	self.score_source_combo:setPosition(8, 118)
	self.score_source_combo:setOptions(SCORE_SOURCES, api.scores:getSource())

	local label_font = Resources.getFont(29, "light")
	local sort_combo_right = 16
	local sort_label_right = sort_combo_right + 191 + 7
	top:add(Label(label_font, "Sort", {0.68, 0.82, 0.54, 1}, "right")):setAlignment(1, 0):addPosition(-sort_label_right, 24)
	local group_combo_right = sort_label_right + label_font:getWidth("Sort") + 18
	local group_label_right = group_combo_right + 191 + 6
	top:add(Label(label_font, "Group", {0.57, 0.76, 0.9, 1}, "right")):setAlignment(1, 0):addPosition(-group_label_right, 24)

	local sort_options = {}
	for _, name in ipairs(api.charts:getSortNames()) do
		if not HIDDEN_SORTS[name] then
			sort_options[#sort_options + 1] = {label = SORT_LABELS[name] or name, value = name}
		end
	end
	self.sort_options = sort_options
	self.sort_combo = top:add(Dropdown(combo_font, {0.68, 0.82, 0.54, 1}, {0.68, 0.82, 0.54, 1}, function(option)
		self.chart_tree:fadeOut()
		api.charts:setSort(option.value)
		self:syncSort()
	end):setBoxSize(191, Dropdown.boxHeight(28)))
	self.sort_combo:setAlignment(1, 0):addPosition(-sort_combo_right, 30)

	self.group_combo = top:add(Dropdown(combo_font, {0.57, 0.76, 0.9, 1}, {0.57, 0.76, 0.9, 1}, function(option)
		self.chart_tree:fadeOut()
		api.charts:setLocationsInCollections(option.value)
	end):setBoxSize(191, Dropdown.boxHeight(28)))
	self.group_combo:setAlignment(1, 0):addPosition(-group_combo_right, 30)
	self.group_combo:setOptions({
		{label = "By Games", value = true},
		{label = "By Folders", value = false},
	}, api.charts:getLocationsInCollections())

	-- Collection name in the top right corner; clicking it opens the list.
	self.collection_combo = top:add(ComboBox(Resources.getFont(23, "light"), {0, 0, 0, 0}, {0, 0, 0, 0}, function(option)
		self.chart_tree:fadeOut()
		api.charts:selectCollection(option.value)
	end):setBoxSize(300, 30):setFlat(true))
	self.collection_combo:setAlignment(1, 0):addPosition(-15, 0)
end

---@return string
function SongSelect:getUsername()
	return self.ui.api.online:getUsername() or "Guest"
end

---Selects what the legacy tabs stood for: a sort function, or the collection list.
---@private
---@param index integer
function SongSelect:selectTab(index)
	local sort = TABS[index].sort
	if sort then
		self.chart_tree:fadeOut()
		self.ui.api.charts:setSort(sort)
		self:syncSort()
	else
		self.collection_combo:toggle()
	end
end

---Updates the sort combo and the tabs from the current sort function.
---@private
function SongSelect:syncSort()
	local current = self.ui.api.charts:getSort()
	self.sort_combo:setOptions(self.sort_options, current)
	local active ---@type osu_ui_reborn.views.TabButton?
	for i, definition in ipairs(TABS) do
		self.tabs[i]:setActive(definition.sort == current)
		if definition.sort == current then active = self.tabs[i] end
	end
	-- The active tab is drawn in front of its neighbours.
	if active then
		self.tab_layer:move(active, #self.tab_layer.children)
	end
end

---@private
function SongSelect:syncCollections()
	local charts = self.ui.api.charts
	local collections = charts:getCollections()
	if not collections[1] then return end
	local options = {} ---@type osu_ui_reborn.views.ComboBox.Option[]
	for i, collection in ipairs(collections) do
		options[i] = {label = i == 1 and "All songs" or collection.label, value = collection}
	end
	self.collection_combo:setOptions(options, charts:getSelectedCollection())
end

---@private
function SongSelect:syncModsLine()
	local play = self.ui.api.play
	local mods = ModifierModel:getString(play:getMutators())
	local rate = play:getRate()
	if rate ~= 1 then
		mods = ("%gx %s"):format(rate, mods)
	end
	self.mods_line:setText(mods)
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
	self.header:bind(formatter)
	self.diff_table:bind(formatter, self.ui.api.charts:getSelectedPatterns())
	self:syncModsLine()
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
		api.play:on("mods_changed", function() self:syncModsLine() end),
		api.charts:on("collections_changed", function() self:syncCollections() end),
		api.online:on("account_changed", function() self.player_info:setUsername(self:getUsername()) end),
	}

	love.keyboard.setTextInput(true)
	love.keyboard.setKeyRepeat(true)

	self.search = api.charts:getSearch()
	self.search_bar:setText(self.search)
	self.player_info:setUsername(self:getUsername())
	self.chart_tree:prepareForEnter()
	api.media:startPreview()
	api.scores:refresh()
	self.score_list:reload()
	self:bindChartview(api.charts:getSelectedChart())
	self.dim_alpha = 0
	self.flash_age = 0
	self:syncSort()
	self:syncCollections()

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
		ui:setScreen(ui.main_screen)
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
	self.search_bar:setText(text)
	self.chart_tree:fadeOut()
	self.ui.api.charts:setSearch(text)
end

---@param event {name: string, [integer]: any}
---@param modifiers gui.ModifierKeys?
function SongSelect:receive(event, modifiers)
	-- Ctrl+O toggles the options panel, open or closed. The screen manager does not pass the
	-- modifiers through, so fall back to the keyboard state.
	if event.name == "keypressed" and event[1] == "o" and not event[3]
		and ((modifiers and modifiers.control) or love.keyboard.isDown("lctrl", "rctrl")) then
		self.settings_overlay:toggle()
		return true
	end
	-- The open settings panel takes the keyboard through the views.
	if self.settings_overlay.open then return end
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
	self.error_box:setOpacity(math.min(1, math.max(0, 4 - (love.timer.getTime() - self.error_time))))

	local mouse_x, mouse_y = love.mouse.getPosition()
	local local_x, local_y = self.root.world_transform:inverseTransformPoint(mouse_x, mouse_y)
	local in_return_area = local_x >= 0 and local_x < RETURN_AREA_WIDTH
	if in_return_area and not self.in_return_area then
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
