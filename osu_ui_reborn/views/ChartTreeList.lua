local VirtualizedList = require("gui.VirtualizedList")
local Painter = require("gui.Painter")
local Easing = require("gui.anim.Easing")
local Format = require("sphere.views.Format")

local Projection = require("osu_ui_reborn.ChartTreeProjection")
local Resources = require("osu_ui_reborn.Resources")

-- osu!stable's song select tree (BeatmapTreeManager, BeatmapTreeItem). Its values are in a
-- 480-high space and are multiplied by 1.6 here.
local ROW_STEP = 77 -- 48
-- Before, between and after the Charts of the open set.
local OPEN_GAP = 16 -- 10
-- Rows above and below the hovered one move apart.
local HOVER_PUSH = 16 -- 10
local HOVER_X = -72 -- 45
local OPEN_X = -80 -- 50
-- Panels curve away from the middle of the screen.
local CURVE_MAX = 320 -- 200
local CURVE_SLOPE = 120 -- 75
-- Panel centre below the row's top, as in the legacy osu_ui entry.
local PANEL_CENTER = 45
-- The selected panel's centre stays 220 from the top (ReturnToHoveredItem).
local FOCUS_Y = 352
local FOCUS_TOP = FOCUS_Y - PANEL_CENTER
local FRAME_TIME = 1 / 60
local X_DECAY = 0.95
local Y_DECAY = 0.875
-- Scroll velocity, as BeatmapTreeManager models it: distance is the integral
-- of a velocity decaying by a per-millisecond factor nearest the target.
-- Velocities here are in stable's 480-high space (multiply by 1.6 for ours).
local UNIT = 768 / 480
local WHEEL_DECAY = 0.994
local THROWING_DECAY = 0.996
local FOCUS_DECAY = 0.99
local WHEEL_IMPULSE = 0.4
local FLASH_TIME = 1
local FLASH_AMOUNT = 0.3
local COLOR_RATE = 10
local FADE_IN_TIME = 0.2
local LIST_FADE_IN_TIME = 0.3
-- The legacy tree fades out in 0.15 s when the search, sort or grouping changes, then fades back
-- in over 0.3 s once the new list arrives. The list arriving is the `sets_changed` event below.
local LIST_FADE_OUT_TIME = 0.15
-- Safety: if no new list follows a fade-out, fade back in after this instead of staying invisible.
local LIST_FADE_OUT_MAX = 1
-- Rows outside the viewport that still move, so panels do not pop in at its edges.
local OVERSCAN = ROW_STEP * 4
local MAX_STARS = 10
local STAR_SCALE = 0.45
local STAR_SPACING = 27
local ease_out_back = Easing.resolve("OutBack")

---@param r integer
---@param g integer
---@param b integer
---@param a integer
---@return number[]
local function bytes(r, g, b, a)
	return {r / 255, g / 255, b / 255, a / 255}
end

local PINK = bytes(235, 73, 153, 240)
local ORANGE = bytes(233, 104, 0, 240)
local BLUE = bytes(0, 150, 236, 240)
local WHITE = bytes(255, 255, 255, 220)
local TEXT_INACTIVE = {1, 1, 1}
local TEXT_ACTIVE = {0, 0, 0}
local STAR_LAMP = {0.99, 0.98, 0.44}

---@class osu_ui_reborn.views.ChartTreeList.Panel
---@field x number
---@field y number Top of the row in content space.
---@field alpha number
---@field age number Seconds since it appeared, for the stars.
---@field flash number
---@field color number[]
---@field active number 0 for inactive text, 1 for active.

---The Chart carousel of osu!stable: one panel per set, and the selected set unfolded into one panel per Chart.
---Panels ease towards their rows on their own, so the list itself can change at once.
---@class osu_ui_reborn.views.ChartTreeList : gui.VirtualizedList
---@operator call: osu_ui_reborn.views.ChartTreeList
---@field charts rizu.api.Charts
---@field on_play fun()
---@field projection osu_ui_reborn.ChartTreeProjection
---@field panels {[integer|string]: osu_ui_reborn.views.ChartTreeList.Panel} Set rows by index, Chart rows by "c" .. index.
---@field children_set integer? Set index the Chart list was loaded for.
---@field last_set integer
---@field last_chart integer
---@field hover_index integer?
---@field first_row integer
---@field last_row integer
---@field list_alpha number
---@field list_fading_out boolean
---@field list_fade_out_age number
---@field snap_pending boolean
---@field pick_chart "first"|"last"|nil Which Chart to select once the newly selected set opens.
---@field scroll_v number Scroll velocity in stable units (480-space px/ms).
---@field scroll_decay number Per-millisecond velocity decay.
---@field unsubscribers (fun())[]
local ChartTreeList = VirtualizedList + {}

---@param charts rizu.api.Charts
---@param on_play fun() Called when the selected Chart is clicked again.
function ChartTreeList:new(charts, on_play)
	VirtualizedList.new(self)
	self:setClip(false)
	self.charts = charts
	self.on_play = on_play
	self.projection = Projection(ROW_STEP, ROW_STEP + OPEN_GAP, OPEN_GAP)
	self.panels = {}
	self.last_set = 0
	self.last_chart = 0
	self.first_row = 1
	self.last_row = 0
	self.list_alpha = 1
	self.list_fading_out = false
	self.list_fade_out_age = 0
	self.snap_pending = true
	self.scroll_v = 0
	self.scroll_decay = THROWING_DECAY
	self.handles_keyboard_input = true
	self.item_height = ROW_STEP
	self.panel_sprite = Resources.sprites["menu-button-background"]
	self.mode_sprite = Resources.sprites["mode-mania-small-for-charts"]
	self.star_sprite = Resources.sprites.star
	self.title_font = Resources.getFont(22)
	self.info_font = Resources.getFont(16)

	if charts:getChartCount() > 0 then
		self.children_set = charts:getSelectedSetIndex()
	end
	self.unsubscribers = {
		charts:on("charts_changed", function()
			self.children_set = charts:getSelectedSetIndex()
		end),
		charts:on("sets_changed", function()
			self.children_set = nil
			self.panels = {}
			self.hover_index = nil
			self.projection:setItems(0, nil, 0)
			self.list_alpha = 0
			self.list_fading_out = false
			self.snap_pending = true
		end),
	}
end

function ChartTreeList:unload()
	for _, unsubscribe in ipairs(self.unsubscribers) do
		unsubscribe()
	end
	self.unsubscribers = {}
end

---@return integer count
function ChartTreeList:getItemCount()
	return self.projection:count()
end

---Room above and below the rows so the first and the last one can be scrolled to the focus line.
---@return number size
function ChartTreeList:getScrollContentSize()
	local height = self.projection:getHeight()
	if height == 0 then
		return 0
	end
	return height - ROW_STEP + self.height
end

---@param set_index integer
---@return number? top Of the set's row, or of its first Chart when it is open.
function ChartTreeList:getSetTop(set_index)
	local p = self.projection
	if set_index < 1 or set_index > p.set_count then
		return
	end
	local flat_index = set_index
	if p.expanded_set_index and set_index > p.expanded_set_index then
		flat_index = set_index + p.chart_count - 1
	end
	return assert(p:getRow(flat_index)).top
end

---@return number? top Of the selected Chart's row, or of the selected set's while it is closed.
function ChartTreeList:getFocusTop()
	local p = self.projection
	local set_index = self.charts:getSelectedSetIndex()
	if p.expanded_set_index ~= set_index then
		return self:getSetTop(set_index)
	end
	local chart_index = math.min(math.max(self.charts:getSelectedChartIndex(), 1), p.chart_count)
	return assert(p:getRow(set_index + chart_index - 1)).top
end

---@param position number In this view's units.
---@param immediate boolean?
function ChartTreeList:scrollTo(position, immediate)
	position = self:clampScroll(position)
	if immediate then
		self.scroll_v = 0
		self.scroll_decay = THROWING_DECAY
		self.scroll_current = position
		self.scroll_target = position
		self.overscroll = 0
	else
		self:scrollToPosition(position, FOCUS_DECAY)
	end
end

---Scrolls so the camera glides to position: picks the velocity whose
---exponential decay travels exactly the remaining distance, as stable's
---ScrollToPosition does (dist = -v / ln(decay)).
---@private
---@param position number In this view's units.
---@param decay number Per-millisecond velocity decay.
function ChartTreeList:scrollToPosition(position, decay)
	self.scroll_decay = decay
	self.scroll_v = -(self:clampScroll(position) - self.scroll_current) / UNIT * math.log(decay)
	self.scroll_target = self:clampScroll(position)
end

function ChartTreeList:stopScrollMotion()
	VirtualizedList.stopScrollMotion(self)
	self.scroll_v = 0
	self.scroll_decay = THROWING_DECAY
end

---@param e gui.ScrollEvent
---@return boolean handled
function ChartTreeList:onScroll(e)
	-- Stable's wheel: each notch adds to the velocity, more the faster it
	-- already spins, so flicking the wheel accelerates through the list.
	local impulse = WHEEL_IMPULSE * (1 + math.min(math.abs(self.scroll_v) / 2, 5))
	self.scroll_v = self.scroll_v - e.direction_y * impulse
	self.scroll_decay = WHEEL_DECAY
	return true
end

---@param e gui.DragStartEvent
---@return boolean? handled
function ChartTreeList:onDragStart(e)
	local handled = VirtualizedList.onDragStart(self, e)
	-- Immediately stop scrolling as soon as dragging starts.
	self.scroll_v = 0
	return handled
end

---@param e gui.DragEndEvent
---@return boolean? handled
function ChartTreeList:onDragEnd(e)
	local handled = VirtualizedList.onDragEnd(self, e)
	-- Hand the fling over to the velocity model: stable converts the drag
	-- speed and decays it harder the slower the throw was.
	local v = self.scroll_velocity / (1000 * UNIT)
	self.scroll_v = v
	self.scroll_decay = v == 0 and 0.5 or math.max(0.5, THROWING_DECAY - 0.002 / math.abs(v))
	return handled
end

---Scrolls the selected Chart to the focus line.
---@param immediate boolean?
function ChartTreeList:focusSelectedChart(immediate)
	local top = self:getFocusTop()
	if top and not self.drag_active then
		if immediate then
			self:scrollTo(top, true)
		else
			self:scrollToPosition(top, FOCUS_DECAY)
		end
	end
end

---Settles the camera and every panel at once, so the previous visit's motion is not seen.
function ChartTreeList:prepareForEnter()
	self.snap_pending = true
	self.hover_index = nil
	self.list_alpha = 1
	self.list_fading_out = false
end

---Fades the panels out ahead of a new list (search, sort or grouping changed), as the legacy
---tree did; `sets_changed` then leaves them at zero fading back in.
function ChartTreeList:fadeOut()
	self.list_fading_out = true
	self.list_fade_out_age = 0
end

---@param x number
---@param y number
---@return osu_ui_reborn.views.ChartTreeList.Panel
local function newPanel(x, y)
	return {x = x, y = y, alpha = 1, age = math.huge, flash = 0, color = {1, 1, 1, 1}, active = 0}
end

---@param panel osu_ui_reborn.views.ChartTreeList.Panel
---@return osu_ui_reborn.views.ChartTreeList.Panel
local function copyPanel(panel)
	local copy = newPanel(panel.x, panel.y)
	copy.color = {panel.color[1], panel.color[2], panel.color[3], panel.color[4]}
	copy.active = panel.active
	return copy
end

---Opens `expanded` and closes the set that was open, as stable does: the new set's Charts start on
---its panel and fade in, the old set's panel comes back from where its selected Chart was.
---@private
---@param set_count integer
---@param expanded integer?
---@param chart_count integer
function ChartTreeList:openSet(set_count, expanded, chart_count)
	local p = self.projection
	local old_expanded = p.expanded_set_index
	local anchor = self.charts:getSelectedSetIndex()
	local old_top = self:getSetTop(anchor)
	p:setItems(set_count, expanded, chart_count)
	self.hover_index = nil

	-- Taken from osu!lazer (Carousel.cs): the selected set stays where it is on screen while
	-- rows above it open or close. Panels and camera move together, then ease to their places.
	local new_top = self:getSetTop(anchor)
	if old_top and new_top and new_top ~= old_top then
		local shift = new_top - old_top
		self.scroll_current = self.scroll_current + shift
		self.scroll_target = self.scroll_target + shift
		for _, panel in pairs(self.panels) do
			panel.y = panel.y + shift
		end
	end

	if old_expanded == expanded then
		return
	end
	local closing = self.panels["c" .. self.last_chart] or self.panels.c1
	local opening = expanded and self.panels[expanded]
	for key in pairs(self.panels) do
		if type(key) == "string" then
			self.panels[key] = nil
		end
	end
	if old_expanded and closing and old_expanded <= set_count then
		self.panels[old_expanded] = copyPanel(closing)
	end
	if opening and expanded then
		-- The clicked panel becomes the Chart that gets selected and stays visible; the others fade in.
		local leader = math.min(math.max(self.charts:getSelectedChartIndex(), 1), chart_count)
		if self.pick_chart == "last" then
			leader = chart_count
		elseif self.pick_chart then
			leader = 1
		end
		self.panels[expanded] = nil
		for j = 1, chart_count do
			local panel = copyPanel(opening)
			panel.alpha = j == leader and 1 or 0
			panel.age = 0
			self.panels["c" .. j] = panel
		end
	end
end

---@param row osu_ui_reborn.ChartTreeProjection.Row
---@return integer|string
local function getKey(row)
	if row.kind == "set" then
		return row.source_index
	end
	return "c" .. row.source_index
end

---@param row osu_ui_reborn.ChartTreeProjection.Row
---@return rizu.api.Chart?
function ChartTreeList:getItem(row)
	if row.kind == "set" then
		return self.charts:getSet(row.source_index)
	end
	return self.charts:getChart(row.source_index)
end

---@param panel osu_ui_reborn.views.ChartTreeList.Panel
---@param target number[]
---@param active number
---@param dt number
local function fadeColors(panel, target, active, dt)
	local k = 1 - math.exp(-COLOR_RATE * dt)
	local color = panel.color
	for i = 1, 4 do
		color[i] = color[i] + (target[i] - color[i]) * k
	end
	panel.active = panel.active + (active - panel.active) * k
end

---@param dt number
function ChartTreeList:update(dt)
	-- Scroll integration (stable's UpdateScrollPosition), replacing
	-- VirtualizedList's target-chasing. Dragging still sets scroll_current
	-- directly through VirtualizedList's drag handling.
	local max_scroll = self:getMaxScroll()
	self.scroll_current = math.min(math.max(self.scroll_current, 0), max_scroll)
	if not self.drag_active then
		local previous_v = self.scroll_v
		self.scroll_v = self.scroll_v * self.scroll_decay ^ (dt * 1000)
		local distance = previous_v ~= self.scroll_v
			and (self.scroll_v - previous_v) / math.log(self.scroll_decay) or previous_v
		if math.abs(self.scroll_v) < 0.01 then
			self.scroll_v = 0
			self.scroll_decay = THROWING_DECAY
		end
		self.scroll_current = math.min(math.max(self.scroll_current + distance * UNIT, 0), max_scroll)
	end
	self.scroll_target = self.scroll_current
	if not self.drag_active and self.overscroll ~= 0 then
		self.overscroll = self.overscroll * math.exp(-VirtualizedList.OVERSCROLL_RECOVERY_DECAY * dt)
		if math.abs(self.overscroll) < VirtualizedList.OVERSCROLL_EPSILON then
			self.overscroll = 0
		end
	end

	local charts = self.charts
	local p = self.projection
	local set_count = charts:getSetCount()
	local selected_set = charts:getSelectedSetIndex()
	local chart_count = self.children_set == selected_set and charts:getChartCount() or 0
	local expanded = chart_count > 0 and selected_set or nil
	-- The game reselects the last played or a random Chart of a set; osu! always opens a set at its
	-- first one. Not on entry or a new list, where the selection is the player's.
	if self.snap_pending then
		self.pick_chart = nil
	elseif selected_set ~= self.last_set then
		self.pick_chart = self.pick_chart or "first"
	end
	local opened = expanded ~= p.expanded_set_index
	if opened or set_count ~= p.set_count or chart_count ~= p.chart_count then
		self:openSet(set_count, expanded, chart_count)
	end

	if opened and expanded and self.pick_chart then
		local index = self.pick_chart == "last" and chart_count or 1
		self.pick_chart = nil
		if charts:getSelectedChartIndex() ~= index then
			charts:selectChart(index)
		end
	end

	local selected_chart = expanded and charts:getSelectedChartIndex() or 0
	if self.snap_pending then
		self.snap_pending = false
		self.panels = {}
		self:focusSelectedChart(true)
	elseif opened or selected_set ~= self.last_set or selected_chart ~= self.last_chart then
		self:focusSelectedChart()
	end
	self.last_set, self.last_chart = selected_set, selected_chart
	if self.list_fading_out then
		self.list_fade_out_age = self.list_fade_out_age + dt
		self.list_alpha = math.max(0, self.list_alpha - dt / LIST_FADE_OUT_TIME)
		if self.list_fade_out_age >= LIST_FADE_OUT_MAX then
			self.list_fading_out = false
		end
	else
		self.list_alpha = math.min(1, self.list_alpha + dt / LIST_FADE_IN_TIME)
	end

	local scroll = self:getVisualScrollPosition()
	local first, last = p:getRange(scroll - FOCUS_TOP - OVERSCAN, scroll - FOCUS_TOP + self.height + OVERSCAN)
	self.first_row, self.last_row = first, last

	local panels = {} ---@type {[integer|string]: osu_ui_reborn.views.ChartTreeList.Panel}
	local hover = self.hover_index
	local x_decay = X_DECAY ^ (dt / FRAME_TIME)
	local y_decay = Y_DECAY ^ (dt / FRAME_TIME)
	for index = first, last do
		local row = assert(p:getRow(index))
		local key = getKey(row)
		local target_y = row.top + FOCUS_TOP
		if hover and index < hover then
			target_y = target_y - HOVER_PUSH
		elseif hover and index > hover then
			target_y = target_y + HOVER_PUSH
		end

		local panel = self.panels[key]
		-- Where the panel ends up on screen once the camera stops.
		local center = (panel and panel.y or target_y) + PANEL_CENTER - self.scroll_target
		local target_x = math.min(CURVE_MAX, math.abs(center / self.height - 0.5) * CURVE_SLOPE)
		if row.kind == "chart" then
			target_x = target_x + OPEN_X
		end
		if index == hover then
			target_x = target_x + HOVER_X
		end

		local fresh = not panel
		if not panel then
			-- A row scrolled into view appears in place, without animation.
			panel = newPanel(target_x, target_y)
		else
			panel.x = target_x - (target_x - panel.x) * x_decay
			panel.y = target_y - (target_y - panel.y) * y_decay
			panel.alpha = math.min(1, panel.alpha + dt / FADE_IN_TIME)
			panel.age = panel.age + dt
			panel.flash = math.max(0, panel.flash - dt / FLASH_TIME)
		end

		local item = self:getItem(row)
		local color, active = item and item.lamp and ORANGE or PINK, 0
		if row.kind == "chart" then
			if row.source_index == selected_chart then
				color, active = WHITE, 1
			else
				color = BLUE
			end
		end
		fadeColors(panel, color, active, fresh and math.huge or dt)
		panels[key] = panel
	end
	self.panels = panels

	self:updateHover(scroll)
end

---@private
---@param scroll number
function ChartTreeList:updateHover(scroll)
	-- Stable keeps the hovered panel while the list is dragged or scrubbed.
	if self.drag_active or love.mouse.isDown(2) then
		return
	end
	local previous = self.hover_index
	self.hover_index = nil
	if self.mouse_over then
		local local_x, local_y = self.world_transform:inverseTransformPoint(love.mouse.getPosition())
		local width, height = self.panel_sprite:getDimensions()
		---@param index integer
		---@return boolean
		local function hits(index)
			local panel = self.panels[getKey(assert(self.projection:getRow(index)))]
			local top = panel and panel.y - scroll + PANEL_CENTER - height / 2
			return panel ~= nil and panel.alpha == 1 and local_x >= panel.x and local_x < panel.x + width
				and local_y >= top and local_y < top + height
		end
		-- In drawing order from the top: the selected Chart, then later rows before earlier ones.
		local p = self.projection
		local selected = p.expanded_set_index and self.last_chart > 0 and p.expanded_set_index + self.last_chart - 1
		if selected and selected >= self.first_row and selected <= self.last_row and hits(selected) then
			self.hover_index = selected
		else
			for index = self.last_row, self.first_row, -1 do
				if hits(index) then
					self.hover_index = index
					break
				end
			end
		end
	end
	if self.hover_index and self.hover_index ~= previous then
		local panel = self.panels[getKey(assert(self.projection:getRow(self.hover_index)))]
		panel.flash = 1
	end
end

---@param e gui.MouseClickEvent
function ChartTreeList:onMouseClick(e)
	if e.button ~= 1 or not self.hover_index then return end
	local row = assert(self.projection:getRow(self.hover_index))
	if row.kind == "set" then
		self.charts:selectSet(row.source_index)
	elseif row.source_index == self.charts:getSelectedChartIndex() then
		self.on_play()
	else
		self.charts:selectChart(row.source_index)
	end
	return true
end

---Left and right go through the sets, up and down through the Charts and on into the next set.
function ChartTreeList:onKeyDown(e)
	local charts = self.charts
	local key = e.key
	if key == "left" or key == "right" then
		charts:moveSet(key == "left" and -1 or 1)
		return true
	elseif key == "up" or key == "down" then
		local offset = key == "up" and -1 or 1
		local chart = charts:getSelectedChartIndex() + offset
		if chart < 1 or chart > charts:getChartCount() then
			-- Going up enters the previous set at its last Chart, as in stable.
			self.pick_chart = offset < 0 and "last" or "first"
			charts:moveSet(offset)
		else
			charts:selectChart(chart)
		end
		return true
	end
end

---@param panel osu_ui_reborn.views.ChartTreeList.Panel
---@param alpha number
local function setTextColor(panel, alpha)
	local t = panel.active
	Painter.setColorRgb(
		TEXT_INACTIVE[1] + (TEXT_ACTIVE[1] - TEXT_INACTIVE[1]) * t,
		TEXT_INACTIVE[2] + (TEXT_ACTIVE[2] - TEXT_INACTIVE[2]) * t,
		TEXT_INACTIVE[3] + (TEXT_ACTIVE[3] - TEXT_INACTIVE[3]) * t,
		alpha
	)
end

---@private
---@param item rizu.api.Chart
---@param panel osu_ui_reborn.views.ChartTreeList.Panel
---@param x number
---@param y number
---@param alpha number
function ChartTreeList:drawStars(item, panel, x, y, alpha)
	local stars = math.min(MAX_STARS, item.osu_diff or 0)
	if item.lamp then
		Painter.setColorRgb(STAR_LAMP[1], STAR_LAMP[2], STAR_LAMP[3], alpha)
	else
		setTextColor(panel, alpha)
	end
	local sprite = self.star_sprite
	local width, height = sprite:getDimensions()
	for i = 1, math.ceil(stars) do
		-- Stable grows each star with OutBack, one after the other, when the panel appears.
		local appear = ease_out_back(math.min(1, math.max(0, (panel.age - 0.05 - (i - 1) * 0.08) / 0.5)))
		local scale = STAR_SCALE * (math.min(math.max(stars - i + 1, 0.2), 1) + i * 0.03) * appear
		if scale > 0 then
			sprite:draw(x + (i - 1) * STAR_SPACING, y, 0, scale, scale, width / 2, height / 2)
		end
	end
end

---@private
---@param row osu_ui_reborn.ChartTreeProjection.Row
---@param panel osu_ui_reborn.views.ChartTreeList.Panel
---@param scroll number
function ChartTreeList:drawPanel(row, panel, scroll)
	local panel_height = self.panel_sprite:getHeight()
	local x, y = panel.x, panel.y - scroll
	local alpha = panel.alpha * self.list_alpha
	local color = panel.color
	local flash = 1 + panel.flash * FLASH_AMOUNT
	Painter.setColorRgb(math.min(1, color[1] * flash), math.min(1, color[2] * flash), math.min(1, color[3] * flash),
		color[4] * alpha)
	self.panel_sprite:draw(x, y + PANEL_CENTER - panel_height / 2)

	local item = self:getItem(row)
	if item and item.loaded ~= false then
		setTextColor(panel, alpha)
		self.title_font:print(item.title or "", x + 55, y + 5)
		self.info_font:print(("%s // %s"):format(item.artist or "", item.creator or ""), x + 55, y + 27)
		if row.kind == "chart" then
			local scale = 0.8
			self.mode_sprite:draw(x + 20, y + 7, 0, scale, scale)
			self.info_font:print(("%s (%s)"):format(item.name or "", Format.inputMode(item.inputmode)), x + 55, y + 45)
			self:drawStars(item, panel, x + 57 + STAR_SPACING / 2, y + 74, alpha)
		end
	end
end

function ChartTreeList:draw()
	local p = self.projection
	local scroll = self:getVisualScrollPosition()
	local selected = self.panels["c" .. self.last_chart]
	-- Panels still fading in go below the others, so they do not cover the clicked one,
	-- and the selected Chart goes above everything.
	for pass = 1, 2 do
		for index = self.first_row, self.last_row do
			local row = assert(p:getRow(index))
			local panel = self.panels[getKey(row)]
			if panel and panel ~= selected and (panel.alpha < 1) == (pass == 1) then
				self:drawPanel(row, panel, scroll)
			end
		end
	end
	if selected then
		self:drawPanel(assert(p:getRow(p.expanded_set_index + self.last_chart - 1)), selected, scroll)
	end
end

return ChartTreeList
