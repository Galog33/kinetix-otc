-- all guilds of the game world

local list
local search = ''

Tabs.search = { style = 'GuildSearchTab' }

local function whyNoWar(guild)
    if guildRule('wars') ~= 1 then
        return tr('Guild wars are not available on this game world.')
    elseif guild and ownGuild() and guild.id == ownGuild().id then
        return tr('This is your own guild.')
    end
    return onlyLeader()
end

local function updateButtons(guild)
    local panel = guildPanel('search')
    if not panel then
        return
    end
    local none = not guild and tr('Choose a guild first.') or nil
    panel.viewButton:setDisabledReason(none)
    panel.applyButton:setDisabledReason(none or whyNotApply(guild))
    panel.warButton:setVisible(ownGuild() ~= nil)
    panel.warButton:setDisabledReason(none or whyNoWar(guild))
    panel.applyButton:setVisible(ownGuild() == nil)
end

function Tabs.search.create(panel)
    list = GuildList.new(panel.table, panel.pager, {
        columns = { { width = 34 }, { text = 'Name' }, { text = 'Members', width = 80 },
            { text = 'Online', width = 70 }, { text = 'Status', width = 110 },
            { text = 'Applications', width = 110 } },
        rowHeight = EMBLEM_ROW,
        cells = function(guild)
            return { emblemCell(), guild.name, tostring(guild.members), tostring(guild.online),
                guild.active and tr('Currently active') or tr('In formation'), guild.takesApplications and tr('Yes') or tr('No') }
        end,
        open = function(guild) openGuildPage(guild.id) end,
        onSelect = updateButtons,
        ask = function(page) sendGuildRequest('list', page, panel.open:isChecked(), search) end,
    })
    delayedSearch(panel.search, function(text)
        search = trimmed(text)
        list:turnTo(0)
    end)
    panel.open.onCheckChange = function() list:turnTo(0) end
    panel.open:setVisible(guildRule('applications') == 1)
    panel.viewButton.onClick = function() openGuildPage(list:getSelected().id) end
    panel.applyButton.onClick = function() applyToGuild(list:getSelected()) end
    panel.warButton.onClick = function() chooseWarTerms(list:getSelected().name) end
end

function Tabs.search.ask()
    list:ask()
end

function Tabs.search.update(answer)
    if answer then
        list:show(answer)
        guildPanel('search').total:setText(tr('Guilds: %d', answer.total))
    else
        updateButtons(list:getSelected())
    end
end

function Tabs.search.reset()
    search = ''
end
