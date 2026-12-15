local View = require("gui.View")
local Image = require("ui.views.Image")

local ChartInfoHeader = require("osu_ui_reborn.views.ChartInfoHeader")
local ComboBox = require("osu_ui_reborn.views.ComboBox")
local Dropdown = require("osu_ui_reborn.views.Dropdown")
local Label = require("osu_ui_reborn.views.Label")
local MouseBlocker = require("osu_ui_reborn.views.MouseBlocker")
local Resources = require("osu_ui_reborn.Resources")
local SearchBar = require("osu_ui_reborn.views.SearchBar")
local TabButton = require("osu_ui_reborn.views.TabButton")

local TOP_HEIGHT = 155
local TOP_BLOCK_HEIGHT = 82
local TABS_SPACING = 118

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

---@class osu_ui_reborn.views.TopBar.Callbacks
---@field on_sort fun(value: string) Fade the list and apply the sort.
---@field on_group fun(value: boolean) Fade the list and apply the grouping.
---@field on_collection fun(value: any) Fade the list and select the collection.

---Song select's top bar: the Chart header, grouping tabs, search field and
---the score-source, sort, group and collection controls, with their
---synchronization. Applying a choice is the screen's job (the callbacks);
---keeping the controls in step with the game is this view's.
---@class osu_ui_reborn.views.TopBar : gui.View
---@operator call: osu_ui_reborn.views.TopBar
---@field api rizu.api.GameApi
---@field callbacks osu_ui_reborn.views.TopBar.Callbacks
---@field header osu_ui_reborn.views.ChartInfoHeader
---@field tab_layer gui.View
---@field tabs osu_ui_reborn.views.TabButton[]
---@field search_bar osu_ui_reborn.views.SearchBar
---@field sort_options osu_ui_reborn.views.Dropdown.Option[]
---@field sort_combo osu_ui_reborn.views.Dropdown
---@field group_combo osu_ui_reborn.views.Dropdown
---@field score_source_combo osu_ui_reborn.views.Dropdown
---@field collection_combo osu_ui_reborn.views.ComboBox
local TopBar = View + {}

---@param api rizu.api.GameApi
---@param callbacks osu_ui_reborn.views.TopBar.Callbacks
function TopBar:new(api, callbacks)
	View.new(self)
	self.api = api
	self.callbacks = callbacks
	self:anchorFixed(0, 0, 0, TOP_HEIGHT):fillWidth(0, 0)

	self:add(Image(Resources.sprites["songselect-top"], "fit")):anchorFill(0, 0, 0, 0)
	self:add(MouseBlocker()):anchorFixed(0, 0, 0, TOP_BLOCK_HEIGHT):fillWidth(0, 0)

	self.header = self:add(ChartInfoHeader())
	self.header:anchorFixed(0, 0, 500, 100)

	-- Tabs: the right-most one is the first and overlaps the ones to its left.
	-- They have their own layer so the active tab can come forward without
	-- covering the combo lists.
	self.tab_layer = self:add(View())
	self.tab_layer:anchorFill(0, 0, 0, 0)
	self.tabs = {}
	for i, definition in ipairs(TABS) do
		local tab = TabButton(definition.text, Resources.getFont(13), function() self:selectTab(i) end)
		tab:setAlignment(1, 0):addPosition(-15 - TABS_SPACING * (i - 1), 54)
		self.tabs[i] = tab
	end
	for i = #self.tabs, 1, -1 do
		self.tab_layer:add(self.tabs[i])
	end

	local search_bar = self:add(SearchBar())
	search_bar:anchorFixed(0, 82, 364, 35):setAlignmentX(1)
	self.search_bar = search_bar

	self:add(Image(Resources.sprites["rank-forum"])):setPosition(330, 117)

	-- The combos are added last so their lists open above the other controls.
	local combo_font = Resources.getFont(17)
	self.score_source_combo = self:add(Dropdown(combo_font, {0.08, 0.51, 0.7, 1}, {0.08, 0.51, 0.7, 1}, function(option)
		api.scores:setSource(option.value)
	end):setBoxSize(307, Dropdown.boxHeight(29)))
	self.score_source_combo:setPosition(8, 118)
	self.score_source_combo:setOptions(SCORE_SOURCES, api.scores:getSource())

	local label_font = Resources.getFont(29, "light")
	local sort_combo_right = 16
	local sort_label_right = sort_combo_right + 191 + 7
	self:add(Label(label_font, "Sort", {0.68, 0.82, 0.54, 1}, "right")):setAlignment(1, 0):addPosition(-sort_label_right, 24)
	local group_combo_right = sort_label_right + label_font:getWidth("Sort") + 18
	local group_label_right = group_combo_right + 191 + 6
	self:add(Label(label_font, "Group", {0.57, 0.76, 0.9, 1}, "right")):setAlignment(1, 0):addPosition(-group_label_right, 24)

	local sort_options = {}
	for _, name in ipairs(api.charts:getSortNames()) do
		if not HIDDEN_SORTS[name] then
			sort_options[#sort_options + 1] = {label = SORT_LABELS[name] or name, value = name}
		end
	end
	self.sort_options = sort_options
	self.sort_combo = self:add(Dropdown(combo_font, {0.68, 0.82, 0.54, 1}, {0.68, 0.82, 0.54, 1}, function(option)
		callbacks.on_sort(option.value)
	end):setBoxSize(191, Dropdown.boxHeight(28)))
	self.sort_combo:setAlignment(1, 0):addPosition(-sort_combo_right, 30)

	self.group_combo = self:add(Dropdown(combo_font, {0.57, 0.76, 0.9, 1}, {0.57, 0.76, 0.9, 1}, function(option)
		callbacks.on_group(option.value)
	end):setBoxSize(191, Dropdown.boxHeight(28)))
	self.group_combo:setAlignment(1, 0):addPosition(-group_combo_right, 30)
	self.group_combo:setOptions({
		{label = "By Games", value = true},
		{label = "By Folders", value = false},
	}, api.charts:getLocationsInCollections())

	-- Collection name in the top right corner; clicking it opens the list.
	self.collection_combo = self:add(ComboBox(Resources.getFont(23, "light"), {0, 0, 0, 0}, {0, 0, 0, 0}, function(option)
		callbacks.on_collection(option.value)
	end):setBoxSize(300, 30):setFlat(true))
	self.collection_combo:setAlignment(1, 0):addPosition(-15, 0)
end

---@param text string
function TopBar:setSearchText(text)
	self.search_bar:setText(text)
end

---Selects what the legacy tabs stood for: a sort function, or the collection list.
---@private
---@param index integer
function TopBar:selectTab(index)
	local sort = TABS[index].sort
	if sort then
		self.callbacks.on_sort(sort)
	else
		self.collection_combo:toggle()
	end
end

---Updates the sort combo and the tabs from the current sort function.
function TopBar:syncSort()
	local current = self.api.charts:getSort()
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

function TopBar:syncCollections()
	-- With no collections there is nothing to show but the current name.
	local collections = self.api.charts:getCollections()
	if not collections[1] then return end
	local options = {} ---@type osu_ui_reborn.views.ComboBox.Option[]
	for i, collection in ipairs(collections) do
		options[i] = {label = i == 1 and "All songs" or collection.label, value = collection}
	end
	self.collection_combo:setOptions(options, self.api.charts:getSelectedCollection())
end

return TopBar
