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
local SettingsTab = require("osu_ui_reborn.views.settings.SettingsTab")
local SettingsTooltip = require("osu_ui_reborn.views.settings.SettingsTooltip")
local Localization = require("osu_ui_reborn.Localization")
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
-- Each type's x from ELEMENT_X in the legacy panel.
local ELEMENT_OFFSETS = {checkbox = 5, button = -5}
-- The search line scrolls with the header until it docks at the top.
local SEARCH_Y = 160
local SEARCH_DOCKED_Y = 20
local HEADER_HEIGHT = 200
local HEADER_SCROLL = 140
local HEADER_FADE_SCROLL = 110
-- A section's tab is lit from this far above its top.
local SECTION_ACTIVE_MARGIN = 20
local HIGHLIGHT_FADE_SPEED = 5

local SEARCH_ICON_COLOR = {1, 1, 1, 1}
local SEARCH_TEXT_COLOR = {1, 1, 1, 1}
local SEARCH_HINT_COLOR = {1, 1, 1, 0.7}

local ELEMENT_VIEWS = {
	checkbox = OptionCheckbox,
	slider = OptionSlider,
	dropdown = OptionDropdown,
	button = OptionButton,
}

---osu!'s options panel: section tabs on the left, the searchable list of options on the right.
---Typing filters the options; Escape closes an open list, then clears the search, then closes the panel.
---@class osu_ui_reborn.views.SettingsOverlay : gui.View
---@operator call: osu_ui_reborn.views.SettingsOverlay
---@field api rizu.api.GameApi
---@field localization osu_ui_reborn.Localization
---@field sections osu_ui_reborn.SettingsSections.Section[]
---@field reveal gui.anim.TweenValue
---@field open boolean
---@field search string
---@field search_icon_font osu_ui_reborn.Font
---@field search_font osu_ui_reborn.Font
---@field scroll gui.ScrollView
---@field header_background osu_ui_reborn.views.Rectangle
---@field search_view gui.View
---@field tooltip osu_ui_reborn.views.settings.SettingsTooltip
---@field clipper gui.View
---@field inner gui.View Holds the panel; offset against `clipper` while it opens.
---@field section_names {[osu_ui_reborn.SettingsSections.Section]: osu_ui_reborn.views.Label}
---@field section_y {[osu_ui_reborn.SettingsSections.Section]: number}
---@field section_height {[osu_ui_reborn.SettingsSections.Section]: number}
---@field tab_column gui.View
---@field tabs {[osu_ui_reborn.SettingsSections.Section]: osu_ui_reborn.views.settings.SettingsTab}
---@field group_lines {[osu_ui_reborn.SettingsSections.Group]: osu_ui_reborn.views.Rectangle}
---@field group_names {[osu_ui_reborn.SettingsSections.Group]: osu_ui_reborn.views.Label}
---@field element_views {[osu_ui_reborn.SettingsSections.Element]: gui.View}
---@field shown_sections {[table]: true} Sections/groups/elements matching the search. (Not `visible`: that is View's own flag.)
---@field hovered gui.View?
---@field highlight_y gui.anim.TweenValue
---@field highlight_height gui.anim.TweenValue
---@field highlight_alpha number
---@field on_close_requested fun()? Set by the host overlay; closing goes through it so focus and capture are restored.
---@field sections_height number Height of the visible sections, which is also how far they scroll.
local SettingsOverlay = View + {}

---@param api rizu.api.GameApi
---@param config osu_ui_reborn.Config
---@param on_open_bindings fun()? Opens the gameplay key binding modal.
---@param localization osu_ui_reborn.Localization?
function SettingsOverlay:new(api, config, on_open_bindings, localization)
	View.new(self)
	self.api = api
	self.localization = localization or Localization()
	self.sections = SettingsSections.build(api, config, on_open_bindings, self.localization)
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
	self.search = ""
	self.reveal = TweenValue({duration = 0.5, easing = "outQuad"})
	local elastic = Easing.resolve("OutElastic")
	self.highlight_y = TweenValue({duration = 0.6, easing = elastic})
	self.highlight_height = TweenValue({duration = 0.6, easing = elastic})
	self.highlight_alpha = 0
	self.section_names = {}
	self.section_y = {}
	self.section_height = {}
	self.tabs = {}
	self.group_lines = {}
	self.group_names = {}
	self.element_views = {}
	self.shown_sections = {}
	self.sections_height = 0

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
	self.search_icon_font = Resources.getIconFont(25)
	self.search_view = self.inner:add(View())
	self.search_view:anchorFixed(TABS_WIDTH, 0, PANEL_WIDTH, self.search_font:getHeight())
	self.search_view:setDraw(function(view)
		-- Icon and query are in different fonts now; keep the pair centred as one line.
		local searching = self.search ~= ""
		local text = searching and self.search or self.localization:get("SongSelection_TypeToBegin")
		local icon = "\u{f002}"
		local icon_width = self.search_icon_font:getWidth(icon)
		local gap = self.search_font:getWidth(" ")
		local width = icon_width + gap + self.search_font:getWidth(text)
		local x = (view.width - width) / 2
		Painter.setColorTable(SEARCH_ICON_COLOR)
		self.search_icon_font:print(icon, x, 0)
		Painter.setColorTable(searching and SEARCH_TEXT_COLOR or SEARCH_HINT_COLOR)
		self.search_font:print(text, x + icon_width + gap, 0)
	end)

	self.tab_column = self.inner:add(View())
	self.tab_column:anchorFixed(0, 0, TABS_WIDTH, 0):setAlignmentY(0.5)
	for _, section in ipairs(self.sections) do
		self.tabs[section] = self.tab_column:add(SettingsTab(section.icon, function() self:scrollToSection(section) end))
	end

	-- Not skinnable, like osu!stable's options back button.
	self.inner:add(BackButton(Resources.getFont(20), function() self:requestClose() end, false)):setAlignment(0, 1)
	-- Outside the clip: the tooltip may reach past the panel.
	self.tooltip = self:add(SettingsTooltip())

	self:applySearch()
end

---@private
---@param content gui.View
function SettingsOverlay:createContent(content)
	content:anchorFixed(0, 0, PANEL_WIDTH, 0)
	content:setDraw(function() self:drawHighlight() end)

	content:add(Label(Resources.getFont(28, "light"), self.localization:get("Options_Options"), {1, 1, 1, 1}, "center"))
		:setWidth(PANEL_WIDTH):setPosition(0, TITLE_Y)
	content:add(Label(Resources.getFont(19, "light"), self.localization:get("Options_HeaderBlurb"), {0.83, 0.38, 0.47, 1}, "center"))
		:setWidth(PANEL_WIDTH):setPosition(0, BLURB_Y)

	local section_font = Resources.getFont(33)
	local group_font = Resources.getFont(16, "bold")
	for _, section in ipairs(self.sections) do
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
	local visible = self.shown_sections
	local y = SECTIONS_Y
	local tabs = 0
	for _, section in ipairs(self.sections) do
		local name = self.section_names[section]
		local tab = self.tabs[section]
		local top = y
		name:setVisible(visible[section] == true)
		-- Tabs of sections the search hides are left out and the rest close up, as in the legacy panel.
		tab:setVisible(visible[section] == true)
		if visible[section] then
			name:setPosition(0, y)
			tab:setPosition(0, tabs * SettingsTab.SIZE)
			tabs = tabs + 1
			self.section_y[section] = y
			y = y + SECTION_HEADER_HEIGHT
		end
		for _, group in ipairs(section.groups) do
			local line = self.group_lines[group]
			local group_name = self.group_names[group]
			line:setVisible(visible[group] == true)
			group_name:setVisible(visible[group] == true)
			local group_top = y
			if visible[group] then
				group_name:setPosition(GROUP_X + GROUP_LABEL_X, y)
				y = y + GROUP_LABEL_HEIGHT
			end
			for _, element in ipairs(group.elements) do
				local view = self.element_views[element]
				view:setVisible(visible[element] == true)
				if visible[element] then
					view:setPosition(ELEMENT_X + (ELEMENT_OFFSETS[element.type] or 0), y)
					y = y + view:getAuthoredHeight()
				end
			end
			if visible[group] then
				line:anchorFixed(GROUP_X, group_top, GROUP_LINE_WIDTH, y - group_top)
				y = y + GROUP_SPACING
			end
		end
		self.section_height[section] = y - top
	end
	self.tab_column:setHeight(tabs * SettingsTab.SIZE)
	self.sections_height = y - SECTIONS_Y
end

---Filters the options. A search that matches nothing loses its last characters until it matches,
---as in osu!.
---@private
function SettingsOverlay:applySearch()
	local visible, any = SettingsSearch.filter(self.sections, self.search)
	while not any and self.search ~= "" do
		local offset = utf8.offset(self.search, -1) or 1
		self.search = self.search:sub(1, offset - 1)
		visible, any = SettingsSearch.filter(self.sections, self.search)
	end
	self.shown_sections = visible
	self:layout()
end

---@param text string
function SettingsOverlay:setSearch(text)
	if text == self.search then return end
	self.search = text
	self:applySearch()
	self.scroll:scrollTo(0)
	self.hovered = nil
	self.highlight_alpha = 0
end

---Scrolls the section's top to where the first section starts.
---@private
---@param section osu_ui_reborn.SettingsSections.Section
function SettingsOverlay:scrollToSection(section)
	if self.shown_sections[section] then
		self.scroll:scrollTo(self.section_y[section] - SECTIONS_Y)
	end
end

---Re-reads the bound settings, which may have changed while the panel was closed (scroll speed and
---offsets change during gameplay, for example). Slider thumbs and checkboxes follow on their own.
---@private
function SettingsOverlay:refreshBound()
	for element, view in pairs(self.element_views) do
		if element.get then
			element.value = element.get()
			if OptionDropdown * view then
				---@cast view osu_ui_reborn.views.settings.OptionDropdown
				if element.refresh_options then
					element.options = element.refresh_options()
					view.dropdown:setOptions(element.options, element.value)
				end
				view:refresh()
			end
		end
	end
end

function SettingsOverlay:show()
	self:refreshBound()
	self.open = true
	self:setEnabled(true)
	self.reveal:set(1)
end

function SettingsOverlay:hide()
	self.open = false
	self.reveal:set(0)
	for _, view in pairs(self.element_views) do
		if OptionDropdown * view then
			---@cast view osu_ui_reborn.views.settings.OptionDropdown
			view.dropdown:close()
		end
	end
end

---Asks the host overlay to close this panel (which restores focus and text input).
function SettingsOverlay:requestClose()
	if self.on_close_requested then
		self.on_close_requested()
	else
		self:hide()
	end
end

---Toggles the panel, for Ctrl+O.
function SettingsOverlay:toggle()
	if self.open then
		self:hide()
	else
		self:show()
	end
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
			open_dropdown.dropdown:close()
		elseif self.search ~= "" then
			self:setSearch("")
		else
			self:requestClose()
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
			if view.dropdown.open then return view end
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
	if open_dropdown and open_dropdown.dropdown:isPointerOverList(mouse_x, mouse_y) then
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

	-- A tab is lit while its section's top has scrolled to where the first section starts.
	local position = math.min(scroll, self.sections_height - SECTION_ACTIVE_MARGIN)
	for section, tab in pairs(self.tabs) do
		local top = (self.section_y[section] or 0) - SECTIONS_Y - SECTION_ACTIVE_MARGIN
		tab:setActive(self.shown_sections[section] == true and position >= top
			and position <= top + self.section_height[section])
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

	-- The sections scroll until the last one's end reaches where the first one starts, and further
	-- by an open list's height, as in the legacy panel.
	local scroll_range = self.sections_height + (open_dropdown and open_dropdown:getListHeight() or 0)
	self.scroll.content:setHeight(scroll_range + self.scroll.height)
end

return SettingsOverlay
