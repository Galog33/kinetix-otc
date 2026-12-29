-- Slots of a spell or an item, common to the tabs of the bot window. edit(change) changes the profile and draws again;
-- row(profile) is the table of the profile the slot belongs to.
BotSlots = {}

function BotSlots.showSpell(slot, words)
    local info = words ~= '' and Spells.getSpellDataByWords(words) or nil
    slot.item:setVisible(false)
    slot.spell:setImageSource(info and SpelllistSettings.Default.iconFile or '')
    if info then
        slot.spell:setImageClip(Spells.getImageClip(info.clientId))
    end
    slot.title = info and info.name .. '\n' .. info.words or tr('Choose a spell.')
end

function BotSlots.showItem(slot, entry, emptyText)
    slot.item:setVisible(entry ~= nil)
    slot.item:setItemId(entry and entry.id or 0)
    slot.title = entry and entry.name or emptyText
end

-- red edge and the reason in the tooltip; problem: key of tr() or nil
function BotSlots.setProblem(slot, problem)
    slot:setOn(problem ~= nil)
    slot:setTooltip(problem and slot.title .. '\n' .. tr(problem) or slot.title)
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
