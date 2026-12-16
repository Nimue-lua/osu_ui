local View = require("gui.View")
local Painter = require("gui.Painter")

local Resources = require("osu_ui_reborn.Resources")
local TextButton = require("osu_ui_reborn.views.TextButton")

local CELL_WIDTH = 60
local CELL_HEIGHT = 50
local CELL_SPACING = 4
local GRID_Y = 24
local ARROW_SIZE = 36
local BUTTON_HEIGHT = 65
local GRAY = {0.42, 0.42, 0.42, 1}

local COLOURS = {
	white = {1, 1, 1},
	pink = {0.99, 0.49, 1},
	yellow = {1, 0.87, 0.24},
}
local TINTED = {
	white = {0.65, 0.65, 0.65},
	pink = {0.69, 0.34, 0.7},
	yellow = {0.71, 0.62, 0.17},
}
local COLOUR_NAMES = {"white", "pink", "yellow"}
local PATTERNS = {
	{"yellow"},
	{"white", "pink"},
	{"white", "pink", "white"},
	{"white", "pink", "pink", "white"},
	{"white", "pink", "yellow", "pink", "white"},
	{},
	{"white", "pink", "white", "yellow", "white", "pink", "white"},
}
local MODIFIER_KEYS = {
	lalt = true, ralt = true, lctrl = true, rctrl = true,
	lgui = true, rgui = true, lshift = true, rshift = true,
}

---The column colours and labels of the legacy input map, by key count.
---@param columns string[]
---@return string[] colours
---@return string[] labels
local function columnColours(columns)
	local keys, scratches = 0, 0
	for _, column in ipairs(columns) do
		if column:match("^key%d+$") then
			keys = keys + 1
		elseif column:match("^scratch%d+$") then
			scratches = scratches + 1
		end
	end

	local struct
	if keys < 5 then
		struct = (keys - 1) % 4 + 1
	elseif keys % 5 == 0 then
		struct = 5
	elseif keys % 6 == 0 then
		struct = 3
	elseif keys % 7 == 0 then
		struct = 7
	else
		struct = keys % 2 == 0 and 4 or 3
	end

	local colours, labels = {}, {}
	local key = 1
	for _ = 1, keys / struct do
		for _, colour in ipairs(PATTERNS[struct]) do
			colours[#colours + 1] = colour
			labels[#labels + 1] = ("%dK"):format(key)
			key = key + 1
		end
	end
	if keys % 2 == 1 then
		colours[math.ceil(keys / 2)] = "yellow"
	end
	for i = 1, scratches do
		colours[#colours + 1] = "yellow"
		labels[#labels + 1] = ("%dS"):format(i)
	end

	if #colours ~= keys + scratches then
		colours, labels = {}, {}
		for i = 1, keys do
			colours[#colours + 1] = COLOUR_NAMES[i % 2 + 1]
			labels[#labels + 1] = ("%dK"):format(i)
		end
		for i = 1, scratches do
			colours[#colours + 1] = "yellow"
			labels[#labels + 1] = ("%dS"):format(i)
		end
	end
	return colours, labels
end

---One key-changing cell of the grid: click to focus it, right-click to clear.
---@class osu_ui_reborn.views.InputsOverlay.BindCell : gui.View
---@operator call: osu_ui_reborn.views.InputsOverlay.BindCell
---@field overlay osu_ui_reborn.views.InputsOverlay
---@field column_index integer
---@field column string
---@field slot integer
---@field highlighted boolean
---@field key_text string
local BindCell = View + {}

---@param overlay osu_ui_reborn.views.InputsOverlay
---@param column_index integer
---@param column string
---@param slot integer
function BindCell:new(overlay, column_index, column, slot)
	View.new(self)
	self.overlay = overlay
	self.column_index = column_index
	self.column = column
	self.slot = slot
	self.highlighted = false
	self.key_text = ""
	self.handles_mouse_input = true
	self:setSize(CELL_WIDTH, CELL_HEIGHT)
	self:refresh()
	self:setDraw(function()
		local inset_x, inset_y = 3, 8
		local bg = self.highlighted and COLOURS.white
			or self.mouse_over and {0.5, 0.87, 1} or {0, 0, 0, 0.4}
		Painter.setColorTable(bg)
		Resources.sprites.pixel:draw(inset_x, inset_y, 0, CELL_WIDTH - inset_x * 2, CELL_HEIGHT - inset_y * 2)
		local font = self.overlay.cell_font
		if self.highlighted then
			Painter.setColorRgb(0, 0, 0)
		else
			Painter.setColorRgb(1, 1, 1)
		end
		font:print(self.key_text, (CELL_WIDTH - font:getWidth(self.key_text)) / 2,
			(CELL_HEIGHT - font:getHeight()) / 2)
	end)
end

function BindCell:refresh()
	local overlay = self.overlay
	local key = overlay.input:getBinding(overlay.mode, self.column, self.slot)
	self.key_text = key and tostring(key):upper() or ""
end

---@param e gui.MouseClickEvent
function BindCell:onMouseClick(e)
	if e.button ~= 1 then return end
	self.overlay:setFocus(self.column_index, self.slot)
	return true
end

---@param e gui.MouseDownEvent
function BindCell:onMouseDown(e)
	if e.button ~= 2 then return end
	local overlay = self.overlay
	overlay.input:clearBinding(overlay.mode, self.column, self.slot)
	self:refresh()
	return true
end

---A column's tinted body with its bright label cell at the bottom.
---@class osu_ui_reborn.views.InputsOverlay.ColumnView : gui.View
---@operator call: osu_ui_reborn.views.InputsOverlay.ColumnView
---@field colour string
---@field label string
---@field height_cells integer Rows including the label row.
local ColumnView = View + {}

---@param colour string
---@param label string
---@param height_cells integer
function ColumnView:new(colour, label, height_cells)
	View.new(self)
	self.colour = colour
	self.label = label
	self.height_cells = height_cells
	self:setSize(CELL_WIDTH, height_cells * CELL_HEIGHT)
	self:setDraw(function()
		Painter.setColorTable(TINTED[self.colour])
		Resources.sprites.pixel:draw(0, 0, 0, CELL_WIDTH, self.height)
		Painter.setColorTable(COLOURS[self.colour])
		Resources.sprites.pixel:draw(0, (self.height_cells - 1) * CELL_HEIGHT, 0, CELL_WIDTH, CELL_HEIGHT)
		local font = Resources.getFont(16)
		Painter.setColorRgb(0, 0, 0)
		font:print(self.label, (CELL_WIDTH - font:getWidth(self.label)) / 2,
			(self.height_cells - 1) * CELL_HEIGHT + (CELL_HEIGHT - font:getHeight()) / 2)
	end)
end

---The key binding panel: one column per gameplay key of the selected chart's
---input mode. The highlighted cell captures the next key pressed and focus
---advances to the next column, as in the legacy Inputs modal.
---@class osu_ui_reborn.views.InputsOverlay : gui.View
---@operator call: osu_ui_reborn.views.InputsOverlay
---@field input rizu.api.Input
---@field description_text string Shown by the host at the screen's top-left while open.
---@field open boolean
---@field on_close_requested fun()? Set by the host overlay; closing goes through it so focus and capture are restored.
---@field mode string
---@field columns string[]
---@field cells osu_ui_reborn.views.InputsOverlay.BindCell[]
---@field focus_column integer
---@field focus_slot integer
---@field cell_font osu_ui_reborn.Font
---@field private grid gui.View
---@field private arrow gui.View
---@field close_button osu_ui_reborn.views.TextButton
---@field private unsubscribe fun()
local InputsOverlay = View + {}

---@param input rizu.api.Input
---@param localization osu_ui_reborn.Localization
function InputsOverlay:new(input, localization)
	View.new(self)
	self.input = input
	self.open = false
	self.mode = "4key"
	self.columns = {}
	self.cells = {}
	self.focus_column = 1
	self.focus_slot = 1
	self.cell_font = Resources.getFont(16)
	self.description_text = localization:get("Options_TabSkin_CustonKey")
	self.handles_mouse_input = true
	self.handles_keyboard_input = true
	self.keyboard_input_fallback = true
	self:setSize(400, 400):setAlignment(0.5, 0.5):setEnabled(false):setVisible(false)

	self.grid = self:add(View())

	self.arrow = self:add(View())
	self.arrow:setSize(ARROW_SIZE, ARROW_SIZE):setVisible(false)
	self.arrow:setDraw(function()
		local sprite = Resources.sprites["inputs-arrow"]
		local w, h = sprite:getDimensions()
		local scale = ARROW_SIZE / math.max(w, h)
		sprite:draw(ARROW_SIZE / 2, ARROW_SIZE / 2, 0, scale, scale, w / 2, h / 2)
	end)

	self.close_button = self:add(TextButton(localization:get("General_Back"),
		GRAY, function() self:requestClose() end, 32))

	self.unsubscribe = input:on("bindings_changed", function(mode)
		if self.open and mode == self.mode then
			for _, cell in ipairs(self.cells) do
				cell:refresh()
			end
		end
	end)
end

function InputsOverlay:unload()
	self.unsubscribe()
end

---@private
---@param mode string
function InputsOverlay:rebuild(mode)
	self.mode = mode
	self.columns = self.input:getColumns(mode)
	self.grid:clear()
	self.cells = {}

	local colours, labels = columnColours(self.columns)
	local max_slots = 1
	for _, column in ipairs(self.columns) do
		max_slots = math.max(max_slots, self.input:getSlotCount(column))
	end
	local count = #self.columns
	local grid_width = count > 0 and (count * CELL_WIDTH + (count - 1) * CELL_SPACING) or CELL_WIDTH
	local grid_height = (max_slots + 1) * CELL_HEIGHT
	local width = grid_width + 48
	local height = GRID_Y + grid_height + 40 + BUTTON_HEIGHT + 16
	self:setSize(width, height)
	self.grid:setSize(grid_width, grid_height):setPosition((width - grid_width) / 2, GRID_Y)
	local button_width = math.min(grid_width, 620)
	self.close_button:setSize(button_width, BUTTON_HEIGHT)
		:setPosition((width - button_width) / 2, GRID_Y + grid_height + 40)

	for i, column in ipairs(self.columns) do
		local x = (CELL_WIDTH + CELL_SPACING) * (i - 1)
		self.grid:add(ColumnView(colours[i] or "white", labels[i] or "", max_slots + 1)):setPosition(x, 0)
		for slot = 1, self.input:getSlotCount(column) do
			local cell = BindCell(self, i, column, slot)
			self.grid:add(cell):setPosition(x, (max_slots - slot) * CELL_HEIGHT)
			self.cells[#self.cells + 1] = cell
		end
	end

	self.arrow:clearTransforms():setOffset(0, 0)
	self:setFocus(1, 1)
end

---@param column integer
---@param slot integer
function InputsOverlay:setFocus(column, slot)
	self.focus_column = column
	self.focus_slot = slot
	for _, cell in ipairs(self.cells) do
		cell.highlighted = cell.column_index == column and cell.slot == slot
	end
	local arrow_y = GRID_Y + (self.grid.height or 0) + 2
	if column >= 1 and column <= #self.columns then
		local centre = self.grid.x + (CELL_WIDTH + CELL_SPACING) * (column - 1) + CELL_WIDTH / 2
		self.arrow:setVisible(true)
		if self.arrow.offset_x == 0 and self.arrow.x == 0 then
			self.arrow:setOffset(centre - ARROW_SIZE / 2, arrow_y)
		else
			self.arrow:moveTo(centre - ARROW_SIZE / 2, arrow_y, 0.23, "OutSine")
		end
	else
		self.arrow:setVisible(false)
	end
end

function InputsOverlay:show()
	self:rebuild(self.input:getInputMode() or "4key")
	self.open = true
	self:setEnabled(true)
	self:setVisible(true)
	self:setOpacity(0):fadeIn(0.5, "OutQuad")
end

function InputsOverlay:hide()
	self.open = false
	self:setEnabled(false)
	if self.visible then
		self:transformTo("opacity", 0, 0.2, "OutQuad", function()
			self:setVisible(false)
		end)
	end
end

---Asks the host overlay to close this panel (which restores focus and text input).
function InputsOverlay:requestClose()
	if self.on_close_requested then
		self.on_close_requested()
	else
		self:hide()
	end
end

function InputsOverlay:onMouseDown()
	return true
end

---@param e gui.KeyDownEvent
function InputsOverlay:onKeyDown(e)
	if not self.open then return end
	if e.key == "escape" then
		self:requestClose()
		return true
	end
	local column = self.columns[self.focus_column]
	if not column or e.is_repeated then return end
	-- Gameplay matches keyboard inputs by scancode, so bind the scancode.
	local key = e.scancode or e.key
	if not key then return end
	if not MODIFIER_KEYS[key]
		and (e.control_pressed or e.shift_pressed or e.alt_pressed or e.super_pressed) then
		return
	end
	self.input:setBinding(self.mode, column, self.focus_slot, key, e.device or "keyboard", e.device_id or 1)
	local next_column = self.focus_column + 1
	if self.columns[next_column] then
		local slot = math.min(self.focus_slot, self.input:getSlotCount(self.columns[next_column]))
		self:setFocus(next_column, slot)
	else
		self:setFocus(next_column, self.focus_slot)
	end
	return true
end

return InputsOverlay
