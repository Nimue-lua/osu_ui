local utf8 = require("utf8")
local View = require("gui.View")
local ScrollView = require("gui.ScrollView")
local Painter = require("gui.Painter")
local Easing = require("gui.anim.Easing")
local TweenValue = require("gui.anim.TweenValue")

local BackButton = require("osu_ui_reborn.views.BackButton")
local Label = require("osu_ui_reborn.views.Label")
local MouseBlocker = require("osu_ui_reborn.views.MouseBlocker")
local Rectangle = require("osu_ui_reborn.views.Rectangle")
local OptionButton = require("osu_ui_reborn.views.settings.OptionButton")
local OptionCheckbox = require("osu_ui_reborn.views.settings.OptionCheckbox")
local OptionDropdown = require("osu_ui_reborn.views.settings.OptionDropdown")
local OptionSlider = require("osu_ui_reborn.views.settings.OptionSlider")
local OptionText = require("osu_ui_reborn.views.settings.OptionText")
local OptionTextbox = require("osu_ui_reborn.views.settings.OptionTextbox")
local SettingsTab = require("osu_ui_reborn.views.settings.SettingsTab")
local SettingsTooltip = require("osu_ui_reborn.views.settings.SettingsTooltip")
local Resources = require("osu_ui_reborn.Resources")
local SettingsSearch = require("osu_ui_reborn.SettingsSearch")
local SettingsSections = require("osu_ui_reborn.SettingsSections")

-- Positions in the panel, from the legacy osu_ui options panel.
local TABS_WIDTH = 64
local PANEL_WIDTH = 438
local WIDTH = TABS_WIDTH + PANEL_WIDTH
local TITLE_Y = 60
local BLURB_Y = 100
local SECTIONS_Y = 270
local SECTION_HEADER_HEIGHT = 60
local SECTION_NAME_RIGHT = 15
local GROUP_X = 24
local GROUP_LINE_WIDTH = 5
local GROUP_LABEL_X = 12
local GROUP_LABEL_HEIGHT = 25
local GROUP_SPACING = 24
local ELEMENT_X = GROUP_X + GROUP_LABEL_X
local ELEMENT_WIDTH = 388
local BOTTOM_PADDING = 100
-- The search line scrolls with the header until it docks at the top.
local SEARCH_Y = 160
local SEARCH_DOCKED_Y = 20
local HEADER_HEIGHT = 200
local HEADER_SCROLL = 140
local HEADER_FADE_SCROLL = 110
-- A tab scrolls its section to this far below the top, under the docked search line.
local SECTION_SCROLL_MARGIN = 112
local HIGHLIGHT_FADE_SPEED = 5

local SEARCH_ICON_COLOR = {1, 1, 1, 1}
local SEARCH_TEXT_COLOR = {1, 1, 1, 1}
local SEARCH_HINT_COLOR = {1, 1, 1, 0.65}
local SEARCH_HINT = "Type to search!"

local ELEMENT_VIEWS = {
	checkbox = OptionCheckbox,
	slider = OptionSlider,
	dropdown = OptionDropdown,
	textbox = OptionTextbox,
	button = OptionButton,
	text = OptionText,
}

---osu!'s options panel: section tabs on the left, the searchable list of options on the right.
---Typing filters the options; Escape closes an open list, then clears the search, then closes the panel.
---@class osu_ui_reborn.views.SettingsOverlay : gui.View
---@operator call: osu_ui_reborn.views.SettingsOverlay
---@field reveal gui.anim.TweenValue
---@field open boolean
---@field search string
---@field search_line table LÖVE coloured text: icon, then the search or the hint.
---@field search_font osu_ui_reborn.Font
---@field scroll gui.ScrollView
---@field header_background osu_ui_reborn.views.Rectangle
---@field search_view gui.View
---@field tooltip osu_ui_reborn.views.settings.SettingsTooltip
---@field clipper gui.View
---@field inner gui.View Holds the panel; offset against `clipper` while it opens.
---@field section_names {[osu_ui_reborn.SettingsSections.Section]: osu_ui_reborn.views.Label}
---@field section_y {[osu_ui_reborn.SettingsSections.Section]: number}
---@field tabs {[osu_ui_reborn.SettingsSections.Section]: osu_ui_reborn.views.settings.SettingsTab}
---@field group_lines {[osu_ui_reborn.SettingsSections.Group]: osu_ui_reborn.views.Rectangle}
---@field group_names {[osu_ui_reborn.SettingsSections.Group]: osu_ui_reborn.views.Label}
---@field element_views {[osu_ui_reborn.SettingsSections.Element]: gui.View}
---@field visible {[table]: true}
---@field hovered gui.View?
---@field highlight_y gui.anim.TweenValue
---@field highlight_height gui.anim.TweenValue
---@field highlight_alpha number
---@field scoped boolean The panel holds a keyboard focus scope.
---@field content_height number Height of the visible options, without an open list's overflow.
local SettingsOverlay = View + {}

function SettingsOverlay:new()
	View.new(self)
	self:anchorFixed(0, 0, WIDTH, 0):fillHeight(0, 0)
	self:setOpacity(0)
	self:setEnabled(false)
	-- Opening widens the visible part instead of scaling, as in osu!: `clipper` clips to its rect
	-- and slides left, while `inner` slides right by the same distance to keep the options in place.
	self.clipper = self:add(View())
	self.clipper:anchorFill(0, 0, 0, 0):setClip(true):setOffset(-WIDTH, 0)
	self.inner = self.clipper:add(View())
	self.inner:anchorFill(0, 0, 0, 0):setOffset(WIDTH, 0)
	self.handles_mouse_input = true
	self.handles_keyboard_input = true
	self.keyboard_input_fallback = true
	self.open = false
	self.scoped = false
	self.search = ""
	self.reveal = TweenValue({duration = 0.5, easing = "outQuad"})
	local elastic = Easing.resolve("OutElastic")
	self.highlight_y = TweenValue({duration = 0.6, easing = elastic})
	self.highlight_height = TweenValue({duration = 0.6, easing = elastic})
	self.highlight_alpha = 0
	self.section_names = {}
	self.section_y = {}
	self.tabs = {}
	self.group_lines = {}
	self.group_names = {}
	self.element_views = {}
	self.visible = {}
	self.content_height = 0

	self.inner:add(Rectangle({0, 0, 0, 1})):anchorFixed(0, 0, TABS_WIDTH, 0):fillHeight(0, 0)
	self.inner:add(Rectangle({0, 0, 0, 0.6})):anchorFixed(TABS_WIDTH, 0, PANEL_WIDTH, 0):fillHeight(0, 0)

	self.scroll = self.inner:add(ScrollView())
	self.scroll:anchorFixed(TABS_WIDTH, 0, PANEL_WIDTH, 0):fillHeight(0, 0)
	self:createContent(self.scroll.content)

	-- Darkens the docked search line once the options scroll under it.
	self.header_background = self.inner:add(Rectangle({0, 0, 0, 0.5}))
	self.header_background:anchorFixed(TABS_WIDTH, 0, PANEL_WIDTH, HEADER_HEIGHT):setOpacity(0)
	self.header_background:add(MouseBlocker()):anchorFill(0, 0, 0, 0)

	self.search_font = Resources.getFont(25)
	self.search_line = {SEARCH_ICON_COLOR, "\u{f002} ", SEARCH_HINT_COLOR, SEARCH_HINT}
	self.search_view = self.inner:add(View())
	self.search_view:anchorFixed(TABS_WIDTH, 0, PANEL_WIDTH, self.search_font:getHeight())
	self.search_view:setDraw(function(view)
		Painter.setColorRgb(1, 1, 1)
		self.search_font:printf(self.search_line, 0, 0, view.width, "center")
	end)

	local tab_column = self.inner:add(View())
	tab_column:anchorFixed(0, 0, TABS_WIDTH, #SettingsSections * SettingsTab.SIZE):setAlignmentY(0.5)
	for i, section in ipairs(SettingsSections) do
		local tab = tab_column:add(SettingsTab(section.icon, function() self:scrollToSection(section) end))
		tab:setPosition(0, (i - 1) * SettingsTab.SIZE)
		self.tabs[section] = tab
	end

	self.inner:add(BackButton(Resources.getFont(20), function() self:hide() end)):setAlignment(0, 1)
	-- Outside the clip: the tooltip may reach past the panel.
	self.tooltip = self:add(SettingsTooltip())

	self:applySearch()
end

---@private
---@param content gui.View
function SettingsOverlay:createContent(content)
	content:anchorFixed(0, 0, PANEL_WIDTH, 0)
	content:setDraw(function() self:drawHighlight() end)

	content:add(Label(Resources.getFont(28, "light"), "Options", {1, 1, 1, 1}, "center"))
		:setWidth(PANEL_WIDTH):setPosition(0, TITLE_Y)
	content:add(Label(Resources.getFont(19, "light"), "Change the way Rizu behaves", {0.83, 0.38, 0.47, 1}, "center"))
		:setWidth(PANEL_WIDTH):setPosition(0, BLURB_Y)

	local section_font = Resources.getFont(33)
	local group_font = Resources.getFont(16, "bold")
	for _, section in ipairs(SettingsSections) do
		self.section_names[section] = content:add(Label(section_font, section.name:upper(), {0.13, 0.6, 0.73, 1}, "right"))
			:setWidth(PANEL_WIDTH - SECTION_NAME_RIGHT)
		for _, group in ipairs(section.groups) do
			self.group_lines[group] = content:add(Rectangle({1, 1, 1, 0.2}))
			self.group_names[group] = content:add(Label(group_font, group.name:upper()))
			for _, element in ipairs(group.elements) do
				local class = assert(ELEMENT_VIEWS[element.type], "unknown option type")
				self.element_views[element] = content:add(class(element, ELEMENT_WIDTH))
			end
		end
	end
end

---Shows the options that match the search and places them one under another.
---@private
function SettingsOverlay:layout()
	local visible = self.visible
	local y = SECTIONS_Y
	for _, section in ipairs(SettingsSections) do
		local name = self.section_names[section]
		name:setVisible(visible[section] == true)
		self.tabs[section]:setAvailable(visible[section] == true)
		if visible[section] then
			name:setPosition(0, y)
			self.section_y[section] = y
			y = y + SECTION_HEADER_HEIGHT
		end
		for _, group in ipairs(section.groups) do
			local line = self.group_lines[group]
			local group_name = self.group_names[group]
			line:setVisible(visible[group] == true)
			group_name:setVisible(visible[group] == true)
			local top = y
			if visible[group] then
				group_name:setPosition(GROUP_X + GROUP_LABEL_X, y)
				y = y + GROUP_LABEL_HEIGHT
			end
			for _, element in ipairs(group.elements) do
				local view = self.element_views[element]
				view:setVisible(visible[element] == true)
				if visible[element] then
					view:setPosition(ELEMENT_X, y)
					y = y + view:getAuthoredHeight()
				end
			end
			if visible[group] then
				line:anchorFixed(GROUP_X, top, GROUP_LINE_WIDTH, y - top)
				y = y + GROUP_SPACING
			end
		end
	end
	self.content_height = y + BOTTOM_PADDING
	self.scroll.content:setHeight(self.content_height)
end

---Filters the options. A search that matches nothing loses its last characters until it matches,
---as in osu!.
---@private
---@return boolean trimmed The search had to be shortened.
function SettingsOverlay:applySearch()
	local visible, any = SettingsSearch.filter(SettingsSections, self.search)
	local trimmed = false
	while not any and self.search ~= "" do
		local offset = utf8.offset(self.search, -1) or 1
		self.search = self.search:sub(1, offset - 1)
		visible, any = SettingsSearch.filter(SettingsSections, self.search)
		trimmed = true
	end
	self.visible = visible
	if self.search == "" then
		self.search_line[3] = SEARCH_HINT_COLOR
		self.search_line[4] = SEARCH_HINT
	else
		self.search_line[3] = SEARCH_TEXT_COLOR
		self.search_line[4] = self.search
	end
	self:layout()
	return trimmed
end

---@param text string
function SettingsOverlay:setSearch(text)
	if text == self.search then return end
	self.search = text
	if self:applySearch() then
		self.search_view:setOffset(8, self.search_view.offset_y)
		self.search_view:moveToX(0, 0.4, "OutElastic")
	end
	self.scroll:scrollTo(0)
	self.hovered = nil
	self.highlight_alpha = 0
end

---@private
---@param section osu_ui_reborn.SettingsSections.Section
function SettingsOverlay:scrollToSection(section)
	local y = self.section_y[section]
	if y and self.visible[section] then
		self.scroll:scrollTo(y - SECTION_SCROLL_MARGIN)
	end
end

function SettingsOverlay:show()
	self.open = true
	self:setEnabled(true)
	self.reveal:set(1)
	love.keyboard.setTextInput(true)
	love.keyboard.setKeyRepeat(true)
	local inputs = self.screen and self.screen.inputs
	if inputs and not self.scoped and self.flat_index then
		-- Keeps the keys of the screen below, like the song list's arrows, while the panel is open.
		inputs:pushFocusScope(self)
		self.scoped = true
	end
end

function SettingsOverlay:hide()
	self.open = false
	self.reveal:set(0)
	for _, view in pairs(self.element_views) do
		if OptionDropdown * view then
			---@cast view osu_ui_reborn.views.settings.OptionDropdown
			view.combo:close()
		elseif OptionTextbox * view then
			---@cast view osu_ui_reborn.views.settings.OptionTextbox
			view:blur()
		end
	end
	local inputs = self.screen and self.screen.inputs
	local scopes = inputs and inputs.focus_scopes
	if self.scoped and scopes and scopes[#scopes] and scopes[#scopes].root == self then
		inputs:popFocusScope(self)
	end
	self.scoped = false
end

function SettingsOverlay:unload()
	self.scoped = false
end

function SettingsOverlay:onMouseDown()
	return true
end

function SettingsOverlay:onMouseUp()
	return true
end

function SettingsOverlay:onScroll()
	return true
end

---@param e gui.MouseClickEvent
function SettingsOverlay:onMouseClick(e)
	if e.button == 1 then
		return true
	end
end

---@param e gui.TextInputEvent
function SettingsOverlay:onTextInput(e)
	if not self.open or e.control_pressed or e.alt_pressed then return end
	self:setSearch(self.search .. (e.text or ""))
	return true
end

---@param e gui.KeyDownEvent
function SettingsOverlay:onKeyDown(e)
	if not self.open then return end
	local key = e.key
	if key == "escape" then
		local open_dropdown = self:findOpenDropdown()
		if open_dropdown then
			open_dropdown.combo:close()
		elseif self.search ~= "" then
			self:setSearch("")
		else
			self:hide()
		end
		return true
	elseif key == "backspace" then
		local offset = utf8.offset(self.search, -1)
		if offset then
			self:setSearch(self.search:sub(1, offset - 1))
		end
		return true
	elseif (key == "left" or key == "right") and self.hovered and OptionSlider * self.hovered then
		---@type osu_ui_reborn.views.settings.OptionSlider
		local slider = self.hovered
		slider:nudge(key == "left" and -1 or 1)
		return true
	end
end

---@private
---@return osu_ui_reborn.views.settings.OptionDropdown?
function SettingsOverlay:findOpenDropdown()
	for _, view in pairs(self.element_views) do
		if view.visible and OptionDropdown * view then
			---@cast view osu_ui_reborn.views.settings.OptionDropdown
			if view.combo.open then return view end
		end
	end
end

---@private
---@param open_dropdown osu_ui_reborn.views.settings.OptionDropdown?
---@return gui.View?
function SettingsOverlay:findHovered(open_dropdown)
	local mouse_x, mouse_y = love.mouse.getPosition()
	if not self.open or not self.scroll:isPointerOver(mouse_x, mouse_y)
		or self.header_background.present and self.header_background:isPointerOver(mouse_x, mouse_y)
	then
		return
	end
	-- The open list covers the options below it.
	if open_dropdown and open_dropdown.combo.popup:isMouseOver(mouse_x, mouse_y) then
		return open_dropdown
	end
	for _, view in pairs(self.element_views) do
		if view.visible and view:isMouseOver(mouse_x, mouse_y) then
			return view
		end
	end
end

---Moves the black bar behind the option under the pointer.
---@private
---@param dt number
---@param open_dropdown osu_ui_reborn.views.settings.OptionDropdown?
function SettingsOverlay:updateHighlight(dt, open_dropdown)
	local hovered = self:findHovered(open_dropdown)
	if hovered and hovered ~= self.hovered then
		if self.highlight_alpha == 0 then
			self.highlight_y:snap(hovered.y)
			self.highlight_height:snap(hovered.height)
		else
			self.highlight_y:set(hovered.y)
			self.highlight_height:set(hovered.height)
		end
	end
	if hovered then self.hovered = hovered end
	local step = dt * HIGHLIGHT_FADE_SPEED
	self.highlight_alpha = math.min(math.max(self.highlight_alpha + (hovered and step or -step), 0), 1)
	if self.highlight_alpha == 0 then self.hovered = nil end
	self.highlight_y:update(dt)
	self.highlight_height:update(dt)

	local tooltip = hovered and hovered.getTooltip and hovered:getTooltip()
	local mouse_x, mouse_y = self.world_transform:inverseTransformPoint(love.mouse.getPosition())
	self.tooltip:show(tooltip, mouse_x, mouse_y)
end

---@private
function SettingsOverlay:drawHighlight()
	if self.highlight_alpha == 0 then return end
	Painter.setColorRgb(0, 0, 0, self.highlight_alpha)
	Resources.sprites.pixel:draw(0, self.highlight_y:get(), 0, PANEL_WIDTH, self.highlight_height:get())
end

---@private
function SettingsOverlay:updateHeader()
	local scroll = self.scroll:getScrollPosition()
	self.header_background:setOffset(0, -math.min(scroll, HEADER_SCROLL))
	self.header_background:setOpacity(math.min(scroll / HEADER_FADE_SCROLL, 1))
	self.search_view:setOffset(self.search_view.offset_x, math.max(SEARCH_DOCKED_Y, SEARCH_Y - scroll))

	-- The tab of the last section whose top has scrolled past the margin is lit. The last sections
	-- cannot scroll that far, so at the end any section whose top is in view counts.
	local reached = scroll + SECTION_SCROLL_MARGIN + 1
	if scroll >= self.scroll:getMaxScroll() - 1 then
		reached = scroll + self.scroll.height
	end
	local active ---@type osu_ui_reborn.SettingsSections.Section?
	for _, section in ipairs(SettingsSections) do
		if self.visible[section] and (not active or self.section_y[section] <= reached) then
			active = section
		end
	end
	for section, tab in pairs(self.tabs) do
		tab:setActive(section == active)
	end
end

---@param dt number
function SettingsOverlay:update(dt)
	local reveal = self.reveal:update(dt)
	local hidden = (1 - reveal) * WIDTH
	if hidden ~= self.inner.offset_x then
		self.clipper:setOffset(-hidden, 0)
		self.inner:setOffset(hidden, 0)
		self:setOpacity(math.min(math.max(reveal, 0), 1))
		-- The scroll view culls its options against its clip rect, which the panel's clip changes.
		self.scroll:afterLayout()
	end
	if not self.open and not self.reveal:isAnimating() then
		self:setEnabled(false)
	end

	local open_dropdown = self:findOpenDropdown()
	self:updateHeader()
	self:updateHighlight(dt, open_dropdown)

	-- An open list near the bottom can be scrolled into view, as osu!'s overflowing dropdowns.
	local height = self.content_height
	if open_dropdown then
		local combo = open_dropdown.combo
		local rows = math.min(#combo.options, #combo.rows)
		height = math.max(height, open_dropdown.y + combo.y + combo.height * (rows + 1) + BOTTOM_PADDING)
	end
	self.scroll.content:setHeight(height)
end

return SettingsOverlay
