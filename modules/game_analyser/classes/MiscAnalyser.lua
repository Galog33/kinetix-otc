-- Misc Analyser (project extension): how many times the charms, the imbuements and the item upgrades (tiers) of the
-- player acted in this session. The server sends what is new about once per second in the extended opcode 231, one line
-- per entry: group (C charm, I imbuement, U item upgrade), name, activations and value (damage, healing, mana...).
if not MiscAnalyser then
	MiscAnalyser = {
		OPCODE = 231,
		launchTime = 0,
		data = {},
		-- private
		window = nil,
	}
	MiscAnalyser.__index = MiscAnalyser
end

local SECTIONS = {
	{ group = 'C', id = 'charm', title = 'Charm' },
	{ group = 'I', id = 'imbuement', title = 'Imbuement' },
	{ group = 'U', id = 'itemUpgrade', title = 'Item Upgrade' },
}

local function newData()
	return { C = {}, I = {}, U = {} }
end

function MiscAnalyser:create()
	MiscAnalyser.launchTime = g_clock.millis()
	MiscAnalyser.data = newData()
	MiscAnalyser.window = openedWindows['miscButton']
	if not MiscAnalyser.window then
		return
	end
	for _, info in ipairs(SECTIONS) do
		local section = MiscAnalyser.window.contentsPanel[info.id]
		section:setTitle(tr(info.title))
		section:setEmptyText('No data yet')
	end
	setupAnalyserHeader(MiscAnalyser.window, tr('Click here to configure the Misc Analyser.'), onMiscExtra)
end

function onMiscExtra(mousePosition)
	local menu = g_ui.createWidget('PopupMenu')
	menu:setGameMenu(true)
	menu:addOption(tr('Reset Data'), function() MiscAnalyser:reset() end)
	menu:display(mousePosition)
	return true
end

function MiscAnalyser:reset()
	MiscAnalyser.launchTime = g_clock.millis()
	MiscAnalyser.data = newData()
	MiscAnalyser:updateWindow(true)
end

function MiscAnalyser:onData(buffer)
	local changed = false
	for line in buffer:gmatch('[^\n]+') do
		local group, name, count, value = line:match('^(%a)\t([^\t]+)\t(%d+)\t(%d+)$')
		local entries = group and MiscAnalyser.data[group]
		if entries then
			local entry = entries[name] or { count = 0, value = 0 }
			entry.count = entry.count + tonumber(count)
			entry.value = entry.value + tonumber(value)
			entries[name] = entry
			changed = true
		end
	end
	if changed then
		MiscAnalyser:updateWindow()
	end
end

function MiscAnalyser:updateSession()
	if not MiscAnalyser.window or not MiscAnalyser.window:isVisible() then
		return
	end
	local minutes = math.floor((g_clock.millis() - MiscAnalyser.launchTime) / 60000)
	MiscAnalyser.window.contentsPanel.sessionRow.session:setText(string.format('%02d:%02dh', math.floor(minutes / 60), minutes % 60))
end

function MiscAnalyser:updateWindow(ignoreVisible)
	if not MiscAnalyser.window or (not MiscAnalyser.window:isVisible() and not ignoreVisible) then
		return
	end
	MiscAnalyser:updateSession()
	for _, info in ipairs(SECTIONS) do
		local rows = {}
		for name, entry in pairs(MiscAnalyser.data[info.group]) do
			-- the damage of a charm can come after a reset that dropped its activation
			if entry.count > 0 then
				local tooltip = tr(name) .. '\n' .. tr('Activations: %s', comma_value(tostring(entry.count)))
				if entry.value > 0 then
					tooltip = tooltip .. '\n' .. tr('Total value: %s', comma_value(tostring(entry.value)))
				end
				rows[#rows + 1] = { key = name, name = tr(name), count = entry.count, value = comma_value(tostring(entry.count)), tooltip = tooltip }
			end
		end
		table.sort(rows, function(a, b)
			if a.count ~= b.count then
				return a.count > b.count
			end
			return a.key < b.key
		end)
		MiscAnalyser.window.contentsPanel[info.id]:setEntries(rows)
	end
end
