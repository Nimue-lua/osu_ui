local Projection = require("osu_ui_reborn.ChartTreeProjection")

local test = {}

function test.flattens_one_expanded_set(t)
	local p = Projection(10, 20)
	p:setItems(3, 2, 2)

	t:eq(p:count(), 4)
	t:eq(p:getHeight(), 60)
	local expected = {
		{"set", 1, 0},
		{"chart", 1, 10},
		{"chart", 2, 30},
		{"set", 3, 50},
	}
	for i, values in ipairs(expected) do
		local row = assert(p:getRow(i))
		t:eq(row.kind, values[1])
		t:eq(row.source_index, values[2])
		t:eq(row.top, values[3])
	end
end

function test.open_gap_surrounds_the_expanded_charts(t)
	local p = Projection(10, 20, 5)
	p:setItems(3, 2, 2)
	t:eq(p:getHeight(), 70)
	t:eq(assert(p:getRow(1)).top, 0)
	t:eq(assert(p:getRow(2)).top, 15)
	t:eq(assert(p:getRow(3)).top, 35)
	t:eq(assert(p:getRow(4)).top, 60)
	t:eq(p:findRowStartingBefore(12), 1, "a gap belongs to the row above it")
	t:eq(p:findRowStartingBefore(60), 4)
	t:tdeq({p:getRange(12, 13)}, {1, 2})
	t:tdeq({p:getRange(36, 100)}, {2, 4})
end

function test.no_charts_means_nothing_expanded(t)
	local p = Projection(10, 20, 5)
	p:setItems(3, 2, 0)
	t:eq(p.expanded_set_index, nil)
	t:eq(p:count(), 3)
	t:eq(p:getHeight(), 30)
end

function test.collapsed_projection_contains_only_sets(t)
	local p = Projection(10, 20)
	p:setItems(3, nil, 99)
	t:eq(p:count(), 3)
	t:eq(p:getHeight(), 30)
	t:eq(assert(p:getRow(3)).source_index, 3)
end

return test
