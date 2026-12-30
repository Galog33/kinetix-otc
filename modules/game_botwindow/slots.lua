-- Rows and slots of a spell or an item, common to the tabs of the bot window. edit(change) changes the profile and draws
-- again; row(profile) is the table of the profile the row belongs to. A line is a widget with slot, title and info
-- (BotRow); line.normalInfo is what its second text says while nothing is wrong.
BotSlots = {}

-- what fits in the row; the whole reason is in the tooltip of the slot and in the status panel
local SHORT = {
    ['This spell cannot be used here.'] = 'Cannot be used here.',
    ['Your vocation cannot cast this spell.'] = 'Not for your vocation.',
    ['Your vocation cannot use this rune.'] = 'Not for your vocation.',
    ['Your level is too low for this spell.'] = 'Your level is too low.',
    ['Your level is too low for this rune.'] = 'Your level is too low.',
    ['Your magic level is too low for this rune.'] = 'Magic level too low.',
    ['Your character cannot drink this potion.'] = 'Not for your character.',
    ['You do not have enough mana.'] = 'Not enough mana.',
    ['Write the names, separated by commas.'] = 'Write the names below.'
}

-- field: function(row) -> name of the field of the limit; without it, "percent"
function BotSlots.bindRow(line, row, edit, field)
    line.on.onCheckChange = function(_, checked) edit(function(profile) row(profile).on = checked end) end
    if line.percent then
        line.percent.onValueChange = function(_, value)
            edit(function(profile) row(profile)[field and field(row(profile)) or 'percent'] = value end)
        end
    end
end

function BotSlots.showRow(line, row)
    line.on:setChecked(row.on)
    line.title:setChecked(row.on)
    if line.percent and row.percent then line.percent:setValue(row.percent) end
end

local function describe(line, title, info, chosen)
    line.title:setText(title)
    line.normalInfo = chosen and info or tr('Click the slot beside it.')
    line.slot.empty:setVisible(not chosen)
    line.empty = not chosen
end

-- info: translated text of the second line; without it, the words of the spell
function BotSlots.showSpell(line, words, info)
    local slot = line.slot
    local spell = words ~= '' and Spells.getSpellDataByWords(words) or nil
    slot.item:setVisible(false)
    slot.spell:setImageSource(spell and SpelllistSettings.Default.iconFile or '')
    if spell then
        slot.spell:setImageClip(Spells.getImageClip(spell.clientId))
    end
    describe(line, spell and spell.name or tr('Choose a spell.'), spell and (info or spell.words) or '', spell ~= nil)
    slot.title = spell and spell.name .. '\n' .. spell.words or tr('Choose a spell.')
end

-- emptyText, info: keys of tr()
function BotSlots.showItem(line, entry, emptyText, info)
    local slot = line.slot
    slot.item:setVisible(entry ~= nil)
    slot.item:setItemId(entry and entry.id or 0)
    describe(line, entry and entry.name or tr(emptyText), entry and info and tr(info) or '', entry ~= nil)
    slot.title = entry and entry.name or tr(emptyText)
end

-- red edge and the reason under the name; problem: key of tr() or nil
function BotSlots.setProblem(line, problem)
    local slot = line.slot
    slot:setOn(problem ~= nil)
    local help = slot.fixed and slot.title or
        slot.title .. '\n\n' .. tr('Click to choose, right click to empty.')
    slot:setTooltip(problem and slot.title .. '\n' .. tr(problem) or help)
    line.info:setOn(problem ~= nil)
    -- the name of an empty row already asks for a choice
    line.info:setText(problem and tr(line.empty and 'On, but with nothing chosen.' or SHORT[problem] or problem) or line.normalInfo)
end

local function emptyOnRightClick(slot, clear)
    slot.onMouseRelease = function(_, _, button)
        if button == MouseRightButton then
            clear()
            return true
        end
    end
end

-- field: name of the filter of the spells offered (BotHealing.FILTERS)
function BotSlots.bindSpell(slot, field, row, getProfile, edit)
    slot.onClick = function()
        local words = row(getProfile()).words
        modules.game_actionbar.assignCustomSpell(words ~= '' and words or nil, nil, function(chosen)
            edit(function(profile) row(profile).words = chosen end)
        end, function() end, BotHealing.FILTERS[field])
    end
    emptyOnRightClick(slot, function() edit(function(profile) row(profile).words = '' end) end)
end

-- entries: function() -> list of { id, name }; choose(row, entry)
function BotSlots.bindItem(slot, entries, emptyText, row, edit, choose)
    slot.onClick = function()
        local menu = g_ui.createWidget('PopupMenu')
        menu:setGameMenu(true)
        menu.keepLanguage = true
        local player = g_game.getLocalPlayer()
        local list = entries()
        for _, entry in ipairs(list) do
            menu:addOption(entry.name, function()
                edit(function(profile) choose(row(profile), entry) end)
            end, tostring(player:getInventoryCount(entry.id, 0)))
        end
        if #list == 0 then
            menu:addOption(tr(emptyText), function() end, nil, true)
        end
        menu:display({ x = slot:getX(), y = slot:getY() + slot:getHeight() })
    end
    emptyOnRightClick(slot, function() edit(function(profile) row(profile).item = 0 end) end)
end
