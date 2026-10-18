---Which settings stay visible for a search, as in osu!stable: a matching section or group shows
---everything in it, and a matching option shows itself with its group and section.
local SettingsSearch = {}

---@param text string?
---@param query string Lowercase.
---@return boolean
local function contains(text, query)
	return text ~= nil and text:lower():find(query, 1, true) ~= nil
end

---@param element osu_ui_reborn.SettingsSections.Element
---@param query string Lowercase.
---@return boolean
function SettingsSearch.matchesElement(element, query)
	if contains(element.label, query) or contains(element.tooltip, query) then
		return true
	end
	for _, option in ipairs(element.options or {}) do
		if contains(option.label, query) then
			return true
		end
	end
	return false
end

---@param sections osu_ui_reborn.SettingsSections.Section[]
---@param query string
---@return {[table]: true} visible Sections, groups and elements to show.
---@return boolean any Whether anything matched.
function SettingsSearch.filter(sections, query)
	query = query:lower()
	local visible = {}
	local any = false
	for _, section in ipairs(sections) do
		local section_match = contains(section.name, query)
		for _, group in ipairs(section.groups) do
			local group_match = section_match or contains(group.name, query)
			for _, element in ipairs(group.elements) do
				if group_match or SettingsSearch.matchesElement(element, query) then
					visible[section] = true
					visible[group] = true
					visible[element] = true
					any = true
				end
			end
		end
	end
	return visible, any
end

return SettingsSearch
