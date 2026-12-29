-- without a guild: the invitations and applications of the character

local invitations
local applications

Tabs.home = { style = 'GuildHomeTab' }

local function applicationStatus(application)
    if application.refusedAt == 0 then
        return tr('Waiting for an answer')
    end
    return tr('Rejected on %s', formatDay(application.refusedAt))
end

local function join(guild)
    askGuild(tr('Join Guild'), tr('Do you want to join the guild %s?', guild.name), function()
        sendGuildRequest('join', guild.id)
    end)
end

function Tabs.home.create(panel)
    panel.info:setText(tr('You are not a member of a guild. Join one that has invited you, apply to one of the others, or ' ..
        'found your own guild.'))
    local box = panel.invitationsBox
    invitations = GuildList.new(box.table, nil, {
        columns = { { width = 34 }, { text = 'Guild' }, { text = 'Invited on', width = 150 } },
        rowHeight = EMBLEM_ROW,
        cells = function(entry) return { emblemCell(), entry.name, formatDay(entry.at) } end,
        open = function(entry) openGuildPage(entry.id) end,
        onSelect = function(entry)
            local none = not entry and tr('Choose a guild first.') or nil
            for _, button in ipairs({ box.acceptButton, box.declineButton, box.viewButton }) do
                button:setDisabledReason(none)
            end
        end,
    })
    box.acceptButton.onClick = function() join(invitations:getSelected()) end
    box.declineButton.onClick = function() sendGuildRequest('decline', invitations:getSelected().id) end
    box.viewButton.onClick = function() openGuildPage(invitations:getSelected().id) end

    local other = panel.applicationsBox
    applications = GuildList.new(other.table, nil, {
        columns = { { width = 34 }, { text = 'Guild', width = 220 }, { text = 'Sent on', width = 110 }, { text = 'Status' } },
        rowHeight = EMBLEM_ROW,
        cells = function(entry)
            return { emblemCell(), entry.name, formatDay(entry.at), applicationStatus(entry) }
        end,
        open = function(entry) openGuildPage(entry.id) end,
        tooltip = function(entry) return entry.message end,
        onSelect = function(entry)
            local none = not entry and tr('Choose a guild first.') or nil
            other.viewButton:setDisabledReason(none)
            other.withdrawButton:setDisabledReason(none
                or entry.refusedAt > 0 and tr('This application has already been rejected.') or nil)
        end,
    })
    other.withdrawButton.onClick = function() sendGuildRequest('unapply', applications:getSelected().id) end
    other.viewButton.onClick = function() openGuildPage(applications:getSelected().id) end
end

function Tabs.home.update()
    local own = guildState.own
    if own then
        invitations:show({ entries = own.invitations })
        applications:show({ entries = own.applications })
    end
end
