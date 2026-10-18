local class = require("class")

---@class osu_ui_reborn.ChartTreeProjection.Row
---@field kind "set"|"chart"
---@field source_index integer
---@field top number
---@field height number

---A flat projection of primary set rows with one expanded run of Chart rows.
---The expanded run takes the place of its set row and has `open_gap` before and after it.
---@class osu_ui_reborn.ChartTreeProjection
---@operator call: osu_ui_reborn.ChartTreeProjection
---@field set_count integer
---@field chart_count integer
---@field expanded_set_index integer?
---@field set_height number
---@field chart_height number
---@field open_gap number
local ChartTreeProjection = class()

---@param set_height number
---@param chart_height number
---@param open_gap number?
function ChartTreeProjection:new(set_height, chart_height, open_gap)
	self.set_height = set_height
	self.chart_height = chart_height
	self.open_gap = open_gap or 0
	self.set_count = 0
	self.chart_count = 0
	self.expanded_set_index = nil
end

---@param set_count integer
---@param expanded_set_index integer?
---@param chart_count integer
function ChartTreeProjection:setItems(set_count, expanded_set_index, chart_count)
	assert(set_count >= 0 and chart_count >= 0, "row counts must be non-negative")
	if expanded_set_index then
		assert(expanded_set_index >= 1 and expanded_set_index <= set_count, "expanded set index is out of range")
	end
	self.set_count = set_count
	self.expanded_set_index = chart_count > 0 and expanded_set_index or nil
	self.chart_count = self.expanded_set_index and chart_count or 0
end

---@return integer
function ChartTreeProjection:count()
	return self.set_count - (self.expanded_set_index and 1 or 0) + self.chart_count
end

---@return number
function ChartTreeProjection:getHeight()
	if not self.expanded_set_index then
		return self.set_count * self.set_height
	end
	return (self.set_count - 1) * self.set_height + self.chart_count * self.chart_height + self.open_gap * 2
end

---@param flat_index integer
---@return osu_ui_reborn.ChartTreeProjection.Row?
function ChartTreeProjection:getRow(flat_index)
	if flat_index < 1 or flat_index > self:count() then
		return
	end
	local expanded = self.expanded_set_index
	if not expanded or flat_index < expanded then
		return {
			kind = "set",
			source_index = flat_index,
			top = (flat_index - 1) * self.set_height,
			height = self.set_height,
		}
	end
	local chart_end = expanded + self.chart_count - 1
	if flat_index <= chart_end then
		local chart_index = flat_index - expanded + 1
		return {
			kind = "chart",
			source_index = chart_index,
			top = (expanded - 1) * self.set_height + self.open_gap + (chart_index - 1) * self.chart_height,
			height = self.chart_height,
		}
	end
	local set_index = flat_index - self.chart_count + 1
	return {
		kind = "set",
		source_index = set_index,
		top = (set_index - 2) * self.set_height + self.chart_count * self.chart_height + self.open_gap * 2,
		height = self.set_height,
	}
end

---@param offset number
---@return integer index The last row that starts at or above `offset`, or 1.
function ChartTreeProjection:findRowStartingBefore(offset)
	local low, high = 1, self:count()
	local found = 1
	while low <= high do
		local middle = math.floor((low + high) / 2)
		if assert(self:getRow(middle)).top <= offset then
			found = middle
			low = middle + 1
		else
			high = middle - 1
		end
	end
	return found
end

---@param first_offset number
---@param last_offset number
---@return integer first
---@return integer last
function ChartTreeProjection:getRange(first_offset, last_offset)
	local count = self:count()
	if count == 0 then
		return 1, 0
	end
	local first = self:findRowStartingBefore(first_offset)
	local last = self:findRowStartingBefore(last_offset)
	return math.max(1, first - 1), math.min(count, last + 1)
end

return ChartTreeProjection
