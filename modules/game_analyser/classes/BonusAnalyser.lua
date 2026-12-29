-- Bonus Analyser (project extension): the bonuses of the player now. The global events, the potions and the cooldowns of
-- potions and foods come from the server in the extended opcode 232, one line per bonus: kind (E event, P potion, C potion
-- cooldown, F food cooldown), name, item id, seconds left, total seconds and 1 when the time runs by itself. The XP boosts
-- come from the player (0xA0): their time only runs as the player hunts, so it is never counted down here.
if not BonusAnalyser then
	BonusAnalyser = {
		OPCODE = 232,
		REQUEST_INTERVAL = 300, -- s: finds the events that start while the player is online
		entries = {},
		hidden = {},
		answered = false,
		lastRequest = 0,
		boostTotal = {},
		-- private
		window = nil,
	}
	BonusAnalyser.__index = BonusAnalyser
end

local SECTIONS = {
	{ kind = 'E', id = 'event', title = 'Global Event' },
	{ kind = 'X', id = 'xpBoost', title = 'XP Boost' },
	{ kind = 'P', id = 'potion', title = 'Potion' },
	{ kind = 'C', id = 'potionCooldown', title = 'Potion Cooldown' },
	{ kind = 'F', id = 'foodCooldown', title = 'Food Cooldown' },
}

local EVENT_ICON = '/images/icons/icon_seasonalevent'
local XP_ICON = '/images/game/bestiary/icons/monster-icon-experience'
local DEFAULT_BOOST_TIME = 3600

function BonusAnalyser:create()
	BonusAnalyser.entries = {}
	BonusAnalyser.window = openedWindows['bonusButton']
	if not BonusAnalyser.window then
		return
	end
	for _, info in ipairs(SECTIONS) do
		local section = BonusAnalyser.window.contentsPanel[info.id]
		section:setTitle(tr(info.title))
		section:setCollapsible(true)
	end
	setupAnalyserHeader(BonusAnalyser.window, tr('Click here to configure the Bonus Analyser.'), onBonusExtra)
end

function onBonusExtra(mousePosition)
	local menu = g_ui.createWidget('PopupMenu')
	menu:setGameMenu(true)
	for _, info in ipairs(SECTIONS) do
		local shown = not BonusAnalyser.hidden[info.id]
		menu:addCheckBox(tr(info.title), shown, function()
			BonusAnalyser.hidden[info.id] = shown or nil
			BonusAnalyser:updateWindow(true)
		end)
	end
	menu:display(mousePosition)
	return true
end

function BonusAnalyser:clear()
	BonusAnalyser.entries = {}
	BonusAnalyser.boostTotal = {}
	BonusAnalyser.answered = false
	BonusAnalyser.lastRequest = 0
end

function BonusAnalyser:request()
	local protocol = g_game.getProtocolGame()
	if not protocol or not g_game.isOnline() then
		return
	end
	BonusAnalyser.lastRequest = os.time()
	protocol:sendExtendedOpcode(BonusAnalyser.OPCODE, '')
end

function BonusAnalyser:onData(buffer)
	local now = os.time()
	local entries = {}
	for line in buffer:gmatch('[^\n]+') do
		local kind, name, itemId, left, total, running = line:match('^(%a)\t([^\t]+)\t(%d+)\t(%d+)\t(%d+)\t([01])$')
		if kind then
			entries[#entries + 1] = {
				kind = kind, name = name, itemId = tonumber(itemId), left = tonumber(left), total = tonumber(total),
				running = running == '1', endsAt = now + tonumber(left),
			}
		end
	end
	BonusAnalyser.answered = true
	BonusAnalyser.entries = entries
	BonusAnalyser:updateWindow()
end

-- "2d 03h" from one day on, "01:11h" from one hour on, "59:59" (minutes and seconds) below it
function BonusAnalyser.formatTime(seconds)
	seconds = math.max(0, math.floor(seconds))
	if seconds >= 86400 then
		return string.format('%dd %02dh', math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600))
	elseif seconds >= 3600 then
		return string.format('%02d:%02dh', math.floor(seconds / 3600), math.floor(seconds % 3600 / 60))
	end
	return string.format('%02d:%02d', math.floor(seconds / 60), seconds % 60)
end

-- "blueberry cupcake" -> "Blueberry Cupcake"
local function capitalize(text)
	return (text:gsub('(%a)([%w\']*)', function(first, rest) return first:upper() .. rest end))
end

local function timedRow(key, name, left, total, running, fullName)
	local tooltip = (fullName or name) .. '\n' .. tr('Time left: %s', UIBossCooldownRow.formatRemaining(left))
	if not running then
		tooltip = tooltip .. '\n' .. tr('The time only runs as you gain experience.')
	end
	return {
		key = key, name = '-' .. name, time = BonusAnalyser.formatTime(left), left = left,
		percent = total > 0 and left * 100 / total or 100, tooltip = tooltip,
	}
end

-- name: short, beside the rate; fullName: in the tooltip. rate and time (seconds) of the boosts; the total of the bar is the longest time seen, at least the hour of one boost
local function addBoost(rows, key, name, fullName, rate, left)
	if left and left > 0 then
		local total = math.max(BonusAnalyser.boostTotal[key] or DEFAULT_BOOST_TIME, left)
		BonusAnalyser.boostTotal[key] = total
		local row = timedRow(key, name, left, total, false, fullName)
		row.value = rate > 0 and '+' .. rate .. '%' or tr('Paused')
		row.icon = XP_ICON
		rows[#rows + 1] = row
	else
		BonusAnalyser.boostTotal[key] = nil
		if rate > 0 then
			rows[#rows + 1] = { key = key, name = '-' .. name, value = '+' .. rate .. '%', icon = XP_ICON, tooltip = fullName }
		end
	end
end

local function xpRows()
	local rows = {}
	local player = g_game.getLocalPlayer()
	local skills = modules.game_skills
	if not player or not g_game.isOnline() or not skills or not skills.getExpRating then
		return rows
	end
	-- the 0xA0 sends the boosts already multiplied by the base rate (100 on the official worlds, more on others)
	local base = math.max(1, skills.getExpRating(ExperienceRate.BASE, 100))
	local function boostRate(kind)
		return math.floor(skills.getExpRating(kind) * 100 / base + 0.5)
	end
	addBoost(rows, 'store', tr('Store'), tr('Store XP Boost'), boostRate(ExperienceRate.XP_BOOST), player:getStoreExpBoostTime())
	addBoost(rows, 'daily', tr('Daily'), tr('Daily Reward XP Boost'), boostRate(ExperienceRate.DAILY_REWARD_BOOST), player:getDailyExpBoostTime())
	addBoost(rows, 'calendar', tr('Calendar'), tr('Calendar XP Boost'), boostRate(ExperienceRate.CALENDAR))
	addBoost(rows, 'stamina', tr('Stamina'), tr('Stamina Bonus'), skills.getExpRating(ExperienceRate.STAMINA_MULTIPLIER, 100) - 100)
	return rows
end

local function serverRows(kind, now)
	local rows = {}
	for _, entry in ipairs(BonusAnalyser.entries) do
		local left = entry.running and entry.endsAt - now or entry.left
		if entry.kind == kind and left > 0 then
			-- item names come in lower case
			local name = entry.itemId > 0 and capitalize(tr(entry.name)) or tr(entry.name)
			local row = timedRow(kind .. entry.itemId .. entry.name, name, left, entry.total, entry.running)
			if entry.itemId > 0 then
				row.itemId = entry.itemId
			elseif kind == 'E' then
				row.icon = EVENT_ICON
			end
			rows[#rows + 1] = row
		end
	end
	table.sort(rows, function(a, b)
		if a.left ~= b.left then
			return a.left < b.left
		end
		return a.key < b.key
	end)
	return rows
end

-- every second while online
function BonusAnalyser:checkTicks()
	if BonusAnalyser.answered and os.time() - BonusAnalyser.lastRequest >= BonusAnalyser.REQUEST_INTERVAL then
		BonusAnalyser:request()
	end
	BonusAnalyser:updateWindow()
end

function BonusAnalyser:updateWindow(ignoreVisible)
	if not BonusAnalyser.window or (not BonusAnalyser.window:isVisible() and not ignoreVisible) then
		return
	end
	local now = os.time()
	local contentsPanel = BonusAnalyser.window.contentsPanel
	local any = false
	for _, info in ipairs(SECTIONS) do
		local rows = info.kind == 'X' and xpRows() or serverRows(info.kind, now)
		local shown = #rows > 0 and not BonusAnalyser.hidden[info.id]
		local section = contentsPanel[info.id]
		section:setEntries(rows)
		section:setVisible(shown)
		any = any or shown
	end
	contentsPanel.noBonus:setVisible(not any)
end

local function configFile()
	local player = g_game.getLocalPlayer()
	return player and '/characterdata/' .. player:getId() .. '/bonusanalyser.json'
end

function BonusAnalyser:loadConfigJson()
	local config = {}
	local file = configFile()
	if file and g_resources.fileExists(file) then
		local ok, result = pcall(function() return json.decode(g_resources.readFileContents(file)) end)
		if ok and type(result) == 'table' then
			config = result
		else
			g_logger.warning('Bonus Analyser: ' .. file .. ' could not be read, using the default settings')
		end
	end
	local hidden = type(config.hidden) == 'table' and config.hidden or {}
	local collapsed = type(config.collapsed) == 'table' and config.collapsed or {}
	BonusAnalyser.hidden = {}
	for _, info in ipairs(SECTIONS) do
		BonusAnalyser.hidden[info.id] = hidden[info.id] == true or nil
		BonusAnalyser.window.contentsPanel[info.id]:setCollapsed(collapsed[info.id] == true, true)
	end
end

function BonusAnalyser:saveConfigJson()
	local file = configFile()
	if not file or not BonusAnalyser.window then
		return
	end
	local config = { hidden = {}, collapsed = {} }
	for _, info in ipairs(SECTIONS) do
		config.hidden[info.id] = BonusAnalyser.hidden[info.id] == true
		config.collapsed[info.id] = BonusAnalyser.window.contentsPanel[info.id]:isCollapsed()
	end
	g_resources.writeFileContents(file, json.encode(config, 2))
end
