local View = require("gui.View")
local ScrollView = require("gui.ScrollView")
local Painter = require("gui.Painter")

local Rectangle = require("osu_ui_reborn.views.Rectangle")
local OptionCheckbox = require("osu_ui_reborn.views.settings.OptionCheckbox")
local OptionSlider = require("osu_ui_reborn.views.settings.OptionSlider")
local Resources = require("osu_ui_reborn.Resources")
local TextButton = require("osu_ui_reborn.views.TextButton")

local WIDTH = 900
local HEIGHT = 552
local CONTENT_X = 30
local ROW_HEIGHT = 36
local LISTS_Y = 24
local LIST_WIDTH = 410
local LIST_HEIGHT = 270
local LEFT_X = CONTENT_X
local RIGHT_X = CONTENT_X + LIST_WIDTH + 20
local SPEED_Y = 308
local BUTTON_WIDTH = 620
local BUTTON_HEIGHT = 66
local BUTTONS_Y = SPEED_Y + 86
local OUTLINE = {0.89, 0.47, 0.56, 1}
local RED = {0.91, 0.19, 0, 1}
local GRAY = {0.42, 0.42, 0.42, 1}
local CATEGORY_COLOR = {0.7, 0.9, 1, 0.3}

-- The legacy modal's categorised available list.
local CATEGORIES = {
	{name = "KEYMODE MODIFIERS", mods = {"Automap", "Alternate", "Alternate2", "MultiplePlay", "MultiOverPlay", "NoScratch"}},
	{name = "CHART MODIFIERS", mods = {"FullLongNote", "NoLongNote", "MinLnLength", "BracketSwap", "MaxChord", "LessChord"}},
	{name = "COLUMN SWAP", mods = {"Mirror", "Shift"}},
	{name = "FUN", mods = {"WindUp", "Taiko"}},
}
-- Mutators that can only be applied once at a time.
local ONE_USE = {WindUp = true, NoScratch = true, NoLongNote = true, Custom = true}

---A row of the available list: clicking adds the mutator.
---@class osu_ui_reborn.views.ModsOverlay.AvailableRow : gui.View
---@operator call: osu_ui_reborn.views.ModsOverlay.AvailableRow
---@field overlay osu_ui_reborn.views.ModsOverlay
---@field name string
---@field available boolean
---@field shaded boolean
local AvailableRow = View + {}

---@param overlay osu_ui_reborn.views.ModsOverlay
---@param name string
---@param available boolean
---@param shaded boolean
function AvailableRow:new(overlay, name, available, shaded)
	View.new(self)
	self.overlay = overlay
	self.name = name
	self.available = available
	self.shaded = shaded
	self.handles_mouse_input = true
	self:setSize(LIST_WIDTH - 4, ROW_HEIGHT)
	self:setDraw(function()
		if self.shaded then
			Painter.setColorRgb(1, 1, 1, 0.06)
			Resources.sprites.pixel:draw(0, 0, 0, self.width, self.height)
		end
		if self.mouse_over and self.available then
			Painter.setColorRgb(1, 1, 1, 0.12)
			Resources.sprites.pixel:draw(0, 0, 0, self.width, self.height)
		end
		local font = self.overlay.row_font
		Painter.setColorRgb(1, 1, 1, self.available and 1 or 0.4)
		font:print(self.name, 10, (ROW_HEIGHT - font:getHeight()) / 2)
		if ONE_USE[self.name] then
			Painter.setColorRgb(1, 1, 1, self.available and 0.6 or 0.3)
			local text = "One use"
			font:print(text, self.width - 10 - font:getWidth(text), (ROW_HEIGHT - font:getHeight()) / 2)
		end
	end)
end

---@param e gui.MouseClickEvent
function AvailableRow:onMouseClick(e)
	if e.button ~= 1 then return end
	if self.available then
		self.overlay.play:addMutator(self.name)
	end
	return true
end

---A category header row of the available list.
---@class osu_ui_reborn.views.ModsOverlay.CategoryRow : gui.View
---@operator call: osu_ui_reborn.views.ModsOverlay.CategoryRow
---@field overlay osu_ui_reborn.views.ModsOverlay
---@field name string
local CategoryRow = View + {}

---@param overlay osu_ui_reborn.views.ModsOverlay
---@param name string
function CategoryRow:new(overlay, name)
	View.new(self)
	self.overlay = overlay
	self.name = name
	self:setSize(LIST_WIDTH - 4, ROW_HEIGHT)
	self:setDraw(function()
		Painter.setColorTable(CATEGORY_COLOR)
		Resources.sprites.pixel:draw(0, 0, 0, self.width, self.height)
		local font = self.overlay.category_font
		Painter.setColorRgb(1, 1, 1)
		font:print(self.name, (self.width - font:getWidth(self.name)) / 2, (ROW_HEIGHT - font:getHeight()) / 2)
	end)
end

---Steps one applied mutator's value.
---@class osu_ui_reborn.views.ModsOverlay.StepperButton : gui.View
---@operator call: osu_ui_reborn.views.ModsOverlay.StepperButton
---@field overlay osu_ui_reborn.views.ModsOverlay
---@field index integer
---@field direction integer
local StepperButton = View + {}

---@param overlay osu_ui_reborn.views.ModsOverlay
---@param index integer
---@param direction integer
function StepperButton:new(overlay, index, direction)
	View.new(self)
	self.overlay = overlay
	self.index = index
	self.direction = direction
	self.handles_mouse_input = true
	self:setSize(28, 26)
	self:setDraw(function()
		local lighten = self.pressed and -0.1 or self.mouse_over and 0.18 or 0
		Painter.setColorRgb(0.3 + lighten, 0.3 + lighten, 0.3 + lighten)
		Resources.sprites.pixel:draw(0, 0, 0, self.width, self.height)
		Painter.setColorRgb(1, 1, 1)
		local font = self.overlay.row_font
		local text = self.direction < 0 and "<" or ">"
		font:print(text, (self.width - font:getWidth(text)) / 2, (self.height - font:getHeight()) / 2)
	end)
end

---@param e gui.MouseDownEvent
function StepperButton:onMouseDown(e)
	if e.button == 1 then return true end
end

---@param e gui.MouseUpEvent
function StepperButton:onMouseUp(e)
	if e.button == 1 then return true end
end

---@param e gui.MouseClickEvent
function StepperButton:onMouseClick(e)
	if e.button ~= 1 then return end
	self.overlay.play:changeMutatorValue(self.index, self.direction)
	return true
end

---A row of the applied list: left-click moves the insertion point here,
---right-click removes the mutator.
---@class osu_ui_reborn.views.ModsOverlay.SelectedRow : gui.View
---@operator call: osu_ui_reborn.views.ModsOverlay.SelectedRow
---@field overlay osu_ui_reborn.views.ModsOverlay
---@field index integer
---@field mutator table
---@field shaded boolean
local SelectedRow = View + {}

---@param overlay osu_ui_reborn.views.ModsOverlay
---@param index integer
---@param mutator table
---@param shaded boolean
function SelectedRow:new(overlay, index, mutator, shaded)
	View.new(self)
	self.overlay = overlay
	self.index = index
	self.mutator = mutator
	self.shaded = shaded
	self.handles_mouse_input = true
	self:setSize(LIST_WIDTH - 4, ROW_HEIGHT)
	self:setDraw(function()
		if self.shaded then
			Painter.setColorRgb(1, 1, 1, 0.06)
			Resources.sprites.pixel:draw(0, 0, 0, self.width, self.height)
		end
		if self.mouse_over then
			Painter.setColorRgb(1, 1, 1, 0.12)
			Resources.sprites.pixel:draw(0, 0, 0, self.width, self.height)
		end
		local font = self.overlay.row_font
		local play = self.overlay.play
		Painter.setColorRgb(1, 1, 1)
		font:print(play:getMutatorName(self.mutator), 10, (ROW_HEIGHT - font:getHeight()) / 2)
		if play:hasMutatorValue(self.mutator) then
			local text = play:getMutatorValueText(self.mutator) or tostring(self.mutator.value or "")
			Painter.setColorRgb(1, 1, 1, 0.75)
			font:print(text, self.width - 96 - font:getWidth(text), (ROW_HEIGHT - font:getHeight()) / 2)
		end
	end)
	if overlay.play:hasMutatorValue(mutator) then
		local decrease = self:add(StepperButton(overlay, index, -1))
		decrease:setPosition(self.width - 96, (ROW_HEIGHT - 26) / 2)
		local increase = self:add(StepperButton(overlay, index, 1))
		increase:setPosition(self.width - 34, (ROW_HEIGHT - 26) / 2)
	end
end

---@param e gui.MouseClickEvent
function SelectedRow:onMouseClick(e)
	if e.button ~= 1 then return end
	self.overlay.play:setMutatorPosition(self.index)
	self.overlay:rebuildSelected()
	return true
end

---@param e gui.MouseDownEvent
function SelectedRow:onMouseDown(e)
	if e.button ~= 2 then return end
	self.overlay.play:removeMutator(self.index)
	return true
end

---Marks where the next added mutator will be inserted.
---@class osu_ui_reborn.views.ModsOverlay.InsertionMarker : gui.View
---@operator call: osu_ui_reborn.views.ModsOverlay.InsertionMarker
---@field overlay osu_ui_reborn.views.ModsOverlay
---@field position integer
local InsertionMarker = View + {}

---@param overlay osu_ui_reborn.views.ModsOverlay
---@param position integer
function InsertionMarker:new(overlay, position)
	View.new(self)
	self.overlay = overlay
	self.position = position
	self.handles_mouse_input = true
	self:setSize(LIST_WIDTH - 4, 12)
	self:setDraw(function()
		Painter.setColorRgb(OUTLINE[1], OUTLINE[2], OUTLINE[3], 1)
		love.graphics.polygon("fill", 2, 1, 12, 6, 2, 11)
		Resources.sprites.pixel:draw(14, 5, 0, self.width - 14, 2)
	end)
end

---@param e gui.MouseClickEvent
function InsertionMarker:onMouseClick(e)
	if e.button ~= 1 then return end
	self.overlay.play:setMutatorPosition(self.position)
	self.overlay:rebuildSelected()
	return true
end

---The empty space below the applied list; clicking it moves the insertion
---point after the last mutator.
---@class osu_ui_reborn.views.ModsOverlay.FillerRow : gui.View
---@operator call: osu_ui_reborn.views.ModsOverlay.FillerRow
---@field overlay osu_ui_reborn.views.ModsOverlay
local FillerRow = View + {}

---@param overlay osu_ui_reborn.views.ModsOverlay
function FillerRow:new(overlay)
	View.new(self)
	self.overlay = overlay
	self.handles_mouse_input = true
	self:setSize(LIST_WIDTH - 4, 48)
end

---@param e gui.MouseClickEvent
function FillerRow:onMouseClick(e)
	if e.button ~= 1 then return end
	self.overlay.play:setMutatorPosition(self.overlay.play:getMutatorCount() + 1)
	self.overlay:rebuildSelected()
	return true
end

---The mods panel: available and applied mutator lists, the rate and toggles,
---all backed by `api.play`. Opened from song select's Mods button and hosted
---by the overlay screen.
---@class osu_ui_reborn.views.ModsOverlay : gui.View
---@operator call: osu_ui_reborn.views.ModsOverlay
---@field play rizu.api.Play
---@field description_text string Shown by the host at the screen's top-left while open.
---@field open boolean
---@field on_close_requested fun()? Set by the host overlay; closing goes through it so focus and capture are restored.
---@field checkboxes {[string]: osu_ui_reborn.views.settings.OptionCheckbox}
---@field rate_slider osu_ui_reborn.views.settings.OptionSlider
---@field row_font osu_ui_reborn.Font
---@field category_font osu_ui_reborn.Font
---@field available_rows {[string]: osu_ui_reborn.views.ModsOverlay.AvailableRow}
---@field selected_rows osu_ui_reborn.views.ModsOverlay.SelectedRow[]
---@field private available_list gui.ScrollView
---@field private selected_list gui.ScrollView
---@field private unsubscribe_mods fun()
---@field reset_button osu_ui_reborn.views.TextButton
---@field cancel_button osu_ui_reborn.views.TextButton
---@field private unsubscribe_rate fun()
local ModsOverlay = View + {}

---@param play rizu.api.Play
---@param localization osu_ui_reborn.Localization
function ModsOverlay:new(play, localization)
	View.new(self)
	self.play = play
	self.description_text = localization:get("ModSelection_Title")
	self.open = false
	self.handles_mouse_input = true
	self.handles_keyboard_input = true
	self.keyboard_input_fallback = true
	self.row_font = Resources.getFont(18)
	self.category_font = Resources.getFont(16, "bold")
	self:setSize(WIDTH, HEIGHT):setAlignment(0.5, 0.5):setEnabled(false):setVisible(false)

	self.available_list = self:createList(LEFT_X)
	self.selected_list = self:createList(RIGHT_X)
	self.available_rows = {}
	self.selected_rows = {}

	local content = self:add(View()):setPosition(CONTENT_X, SPEED_Y)
	self.checkboxes = {}
	local function toggle(name, label, x, y)
		local element = {
			type = "checkbox", label = label, value = play:getToggle(name),
			get = function() return play:getToggle(name) end,
			set = function(value) play:setToggle(name, value) end,
		}
		local view = content:add(OptionCheckbox(element, LIST_WIDTH)):setPosition(x - CONTENT_X, y)
		self.checkboxes[name] = view
		return view
	end
	toggle("constant_scroll", localization:get("Options_Gameplay_ConstantScrollSpeed"), RIGHT_X, 0)
	toggle("taps_only", "Taps only", RIGHT_X, ROW_HEIGHT)

	local rate_value, rate_min, rate_max, rate_step = play:getRateValue()
	local rate_element = {
		type = "slider", label = "Music speed:", min = rate_min, max = rate_max, step = rate_step,
		format = function() return ("%gx"):format(play:getRate()) end,
		get = function() return (play:getRateValue()) end,
		set = function(value) play:setRateValue(value) end,
		value = rate_value,
	}
	self.rate_slider = content:add(OptionSlider(rate_element, LIST_WIDTH)):setPosition(0, 0)

	-- The legacy long option buttons, numbered with digit hotkeys (see onKeyDown).
	self.reset_button = self:add(TextButton(("1. %s"):format(localization:get("ModSelection_Reset")),
		RED, function() self:resetAll() end, 42))
	self.reset_button:setSize(BUTTON_WIDTH, BUTTON_HEIGHT)
		:setPosition((WIDTH - BUTTON_WIDTH) / 2, BUTTONS_Y)
	self.cancel_button = self:add(TextButton(("2. %s"):format(localization:get("General_Cancel")),
		GRAY, function() self:requestClose() end, 42))
	self.cancel_button:setSize(BUTTON_WIDTH, BUTTON_HEIGHT)
		:setPosition((WIDTH - BUTTON_WIDTH) / 2, BUTTONS_Y + BUTTON_HEIGHT + 12)

	self.unsubscribe_mods = play:on("mods_changed", function()
		if self.open then
			self:refreshBound()
			self:rebuildAvailable()
			self:rebuildSelected()
		end
	end)
	self.unsubscribe_rate = play:on("rate_changed", function()
		if self.open then self:refreshBound() end
	end)
end

function ModsOverlay:unload()
	self.unsubscribe_mods()
	self.unsubscribe_rate()
end

---@private
---@param x number
---@return gui.ScrollView
function ModsOverlay:createList(x)
	self:add(Rectangle({0, 0, 0, 0.7})):setSize(LIST_WIDTH, LIST_HEIGHT):setPosition(x, LISTS_Y)
	local outline = OUTLINE
	self:add(Rectangle(outline)):setSize(LIST_WIDTH, 2):setPosition(x, LISTS_Y)
	self:add(Rectangle(outline)):setSize(LIST_WIDTH, 2):setPosition(x, LISTS_Y + LIST_HEIGHT - 2)
	self:add(Rectangle(outline)):setSize(2, LIST_HEIGHT):setPosition(x, LISTS_Y)
	self:add(Rectangle(outline)):setSize(2, LIST_HEIGHT):setPosition(x + LIST_WIDTH - 2, LISTS_Y)
	local scroll = self:add(ScrollView())
	scroll:anchorFixed(x + 2, LISTS_Y + 2, LIST_WIDTH - 4, LIST_HEIGHT - 4)
	scroll.content:setWidth(LIST_WIDTH - 4)
	return scroll
end

---@private
---Removes every mutator and returns the rate to 1x, as the legacy Reset did.
function ModsOverlay:resetAll()
	local play = self.play
	for i = play:getMutatorCount(), 1, -1 do
		play:removeMutator(i)
	end
	local guard = 0
	while math.abs(play:getRate() - 1) > 1e-9 and guard < 200 do
		play:changeRate(play:getRate() > 1 and -1 or 1)
		guard = guard + 1
	end
end

---Rebuilds the available list from the API's mutators, in the legacy categories.
function ModsOverlay:rebuildAvailable()
	local content = self.available_list.content
	content:clear()
	self.available_rows = {}
	local available = {}
	for _, name in ipairs(self.play:getAvailableMutators()) do
		available[name] = true
	end
	local y = 0
	local shaded = false
	for _, category in ipairs(CATEGORIES) do
		local names = {}
		for _, name in ipairs(category.mods) do
			if available[name] then names[#names + 1] = name end
		end
		if #names > 0 then
			content:add(CategoryRow(self, category.name)):setPosition(0, y)
			y = y + ROW_HEIGHT
			for _, name in ipairs(names) do
				local row = AvailableRow(self, name, self.play:canAddMutator(name), shaded)
				content:add(row):setPosition(0, y)
				self.available_rows[name] = row
				y = y + ROW_HEIGHT
				shaded = not shaded
			end
			y = y + ROW_HEIGHT
		end
	end
	content:setHeight(y)
	self.available_list:afterLayout()
end

---Rebuilds the applied list, with the insertion marker at the API's position.
function ModsOverlay:rebuildSelected()
	local content = self.selected_list.content
	content:clear()
	self.selected_rows = {}
	local play = self.play
	local position = play:getMutatorPosition()
	local y = 0
	local shaded = false
	local function addMarker()
		content:add(InsertionMarker(self, position)):setPosition(0, y)
		y = y + 12
	end
	for index, mutator in ipairs(play:getMutators()) do
		if index == position then addMarker() end
		local row = SelectedRow(self, index, mutator, shaded)
		content:add(row):setPosition(0, y)
		self.selected_rows[#self.selected_rows + 1] = row
		y = y + ROW_HEIGHT
		shaded = not shaded
	end
	if position > play:getMutatorCount() then addMarker() end
	content:add(FillerRow(self)):setPosition(0, y)
	y = y + 48
	content:setHeight(y)
	self.selected_list:afterLayout()
end

---Re-reads the bound values, which may have changed while the panel was closed.
---@private
function ModsOverlay:refreshBound()
	for name, view in pairs(self.checkboxes) do
		view.element.value = self.play:getToggle(name)
	end
	local value, min, max, step = self.play:getRateValue()
	local element = self.rate_slider.element
	element.value, element.min, element.max, element.step = value, min, max, step
end

function ModsOverlay:show()
	self:refreshBound()
	self:rebuildAvailable()
	self:rebuildSelected()
	-- The option buttons slide in from alternate sides, as in the legacy modal.
	self.reset_button:setOffset(40, 0):moveTo(0, 0, 1.6, "OutElastic")
	self.cancel_button:setOffset(-40, 0):moveTo(0, 0, 1.6, "OutElastic")
	self.open = true
	self:setEnabled(true)
	self:setVisible(true)
	self:setOpacity(0):fadeIn(0.5, "OutQuad")
end

function ModsOverlay:hide()
	self.open = false
	self:setEnabled(false)
	if self.visible then
		self:transformTo("opacity", 0, 0.2, "OutQuad", function()
			self:setVisible(false)
		end)
	end
end

---Asks the host overlay to close this panel (which restores focus and text input).
function ModsOverlay:requestClose()
	if self.on_close_requested then
		self.on_close_requested()
	else
		self:hide()
	end
end

function ModsOverlay:onMouseDown()
	return true
end

---@param e gui.KeyDownEvent
function ModsOverlay:onKeyDown(e)
	if not self.open then return end
	if e.key == "escape" then
		self:requestClose()
		return true
	elseif e.key == "1" then
		self:resetAll()
		return true
	elseif e.key == "2" then
		self:requestClose()
		return true
	elseif (e.key == "left" or e.key == "right") and self.rate_slider.mouse_over then
		self.rate_slider:nudge(e.key == "left" and -1 or 1)
		return true
	end
end

return ModsOverlay
