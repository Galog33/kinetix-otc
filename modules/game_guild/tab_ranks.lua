-- the ranks, from the highest to the lowest

local list

Tabs.ranks = { style = 'GuildRanksTab' }

local KINDS = { 'Member', 'Vice Leader', 'Leader' }

local function ranksOf(level)
    local count = 0
    for _, rank in ipairs(guildState.own.ranks) do
        count = count + (rank.level == level and 1 or 0)
    end
    return count
end

local function whyNotMove(rank, step)
    local place = rankPlace(rank.id)
    local other = place and guildState.own.ranks[place + step]
    if not other then
        return tr('This rank may not move further.')
    end
    return other.level ~= rank.level and tr(GuildProblems['rank-order']) or nil
end

local function whyNotRemove(rank)
    if rank.members > 0 then
        return tr(GuildProblems['rank-in-use'])
    end
    return ranksOf(rank.level) == 1 and tr(GuildProblems['last-rank']) or nil
end

local function updateButtons(rank)
    local panel = guildPanel('ranks')
    if not panel or not ownGuild() then
        return
    end
    local why = onlyLeader()
    local none = why or not rank and tr('Choose a rank first.') or nil
    panel.addButton:setDisabledReason(why
        or #guildState.own.ranks >= GuildLimit.Ranks and tr(GuildProblems['too-many-ranks']) or nil)
    panel.renameButton:setDisabledReason(none)
    panel.upButton:setDisabledReason(none or whyNotMove(rank, -1))
    panel.downButton:setDisabledReason(none or whyNotMove(rank, 1))
    panel.removeButton:setDisabledReason(none or whyNotRemove(rank))
end

local function rename(rank)
    askGuildText(tr('Rename'), tr('What should the rank %s be called?', rank.name), rank.name, GuildLimit.Rank,
        function(name)
            if name ~= '' and name ~= rank.name then
                sendGuildRequest('rename-rank', rank.id, name)
            end
        end)
end

function Tabs.ranks.create(panel)
    panel.info:setText(tr('Members may give others the ranks below their own. Only the leader changes the ranks. A new rank ' ..
        'is for members and begins at the lowest place.'))
    list = GuildList.new(panel.table, nil, {
        columns = { { text = '#', width = 34 }, { text = 'Guild Rank' }, { text = 'Kind', width = 200 },
            { text = 'Members', width = 90, align = AlignRight } },
        cells = function(rank, place)
            return { tostring(place), rank.name, tr(KINDS[rank.level] or KINDS[1]), tostring(rank.members) }
        end,
        open = function(rank)
            if isLeader() then
                rename(rank)
            end
        end,
        onSelect = updateButtons,
    })
    panel.addButton.onClick = function()
        askGuildText(tr('Add Rank'), tr('What should the new rank be called?'), '', GuildLimit.Rank, function(name)
            if name ~= '' then
                sendGuildRequest('add-rank', name)
            end
        end)
    end
    panel.renameButton.onClick = function() rename(list:getSelected()) end
    -- the server counts the places from 0
    panel.upButton.onClick = function()
        local rank = list:getSelected()
        sendGuildRequest('move-rank', rank.id, rankPlace(rank.id) - 2)
    end
    panel.downButton.onClick = function()
        local rank = list:getSelected()
        sendGuildRequest('move-rank', rank.id, rankPlace(rank.id))
    end
    panel.removeButton.onClick = function()
        local rank = list:getSelected()
        askGuild(tr('Remove'), tr('Do you want to remove the rank %s?', rank.name), function()
            sendGuildRequest('remove-rank', rank.id)
        end)
    end
end

function Tabs.ranks.update()
    if ownGuild() then
        list:show({ entries = guildState.own.ranks })
    end
end
