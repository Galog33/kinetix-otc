-- the own guild: its page, the place of the character in it and what its leadership lacks

Tabs.overview = { style = 'GuildOverviewTab' }

function Tabs.overview.create(panel)
    panel.seatBox.leaveButton.onClick = function()
        askGuild(tr('Leave Guild'), tr('Do you really want to leave the guild %s?', ownGuild().name), function()
            sendGuildRequest('leave')
        end)
    end
    panel.standingBox.voteButton.onClick = function()
        local option = panel.standingBox.vices:getCurrentOption()
        if option then
            sendGuildRequest('vote', option.data)
        end
    end
end

local function standingText(own)
    local guild, needed = own.guild, guildRule('vice-leaders')
    local lines = {}
    if own.state.electing then
        lines[1] = tr('The guild has no leader. Its vice leaders elect a new one among themselves.')
        if guild.endsAt > 0 then
            lines[2] = tr('The election ends on %s.', formatMoment(guild.endsAt))
        end
    elseif needed > 0 then
        lines[1] = tr('Leader and vice leaders with a Premium account: %d of %d.', own.state.officers, needed + 1)
    else
        lines[1] = tr('The leader and the vice leaders run the guild.')
    end
    if guild.endsAt > 0 and not own.state.electing then
        lines[#lines + 1] = guild.active
            and tr('The guild needs %d vice leaders. Without them it is disbanded on %s.', needed, formatMoment(guild.endsAt))
            or tr('The guild is still being formed. Without %d vice leaders it is disbanded on %s.', needed,
                formatMoment(guild.endsAt))
    end
    if own.state.closedByWar then
        lines[#lines + 1] = tr('The guild may not invite anyone during a war it has declared.')
    end
    return table.concat(lines, '\n')
end

local function updateElection(box, own)
    local mayVote = own.state.electing and own.seat.level == GuildLevel.ViceLeader
    box.vices:setVisible(mayVote)
    box.voteButton:setVisible(mayVote)
    if not mayVote then
        return
    end
    local option = box.vices:getCurrentOption()
    local chosen = option and option.data or own.seat.vote
    box.vices:clearOptions()
    for _, vice in ipairs(own.vices) do
        box.vices:addOption(vice.name, vice.id)
    end
    if chosen ~= 0 then
        box.vices:setCurrentOptionByData(chosen)
    end
end

-- the server sends the events in the order they begin
local function nextEvent()
    for _, event in ipairs(guildState.events or {}) do
        if event.guild == ownGuild().id and event.startsAt > serverTime() then
            return event
        end
    end
end

local function updateNextEvent(row)
    row:setVisible(guildRule('events') == 1)
    local event = nextEvent()
    row:setValue(event and formatMoment(event.startsAt) .. ' ' .. event.title or tr('None'))
    row:setTooltip(event and event.title .. '\n' .. formatMoment(event.startsAt) or tr('Nothing has been announced.'))
end

function Tabs.overview.ask()
    if ownGuild() and guildRule('events') == 1 then
        sendGuildRequest('events', 0)
    end
end

function Tabs.overview.update()
    local own = guildState.own
    if not own or not own.guild or not own.seat then
        return
    end
    local panel, guild = guildPanel('overview'), own.guild
    panel.head.emblem:setEmblem(guild.emblem)
    panel.head.name:setText(guild.name)
    panel.head.leader:setValue(own.leader ~= '' and own.leader or '-')
    panel.head.hall:setValue(own.hall or '-')
    panel.head.founded:setValue(formatDay(guild.foundedAt))
    panel.head.size:setValue(tr('%d (%d online)', guild.members, guild.online))
    panel.head.status:setValue(guildStatusText(guild))
    panel.mottoBox.text:setText(own.motto or '')
    panel.descriptionBox.text:setText(own.description or '')

    local box = panel.seatBox
    local place = ownPlace()
    box.rank:setValue(place and own.ranks[place].name or '')
    box.honour:setValue(own.seat.title ~= '' and own.seat.title or '-')
    box.rank:setValueIcon(GuildMarks[own.seat.level] or GuildIcons.Member)
    box.joined:setValue(formatDay(own.seat.joinedAt))
    box.bank:setValue(formatGold(own.bank))
    box.bank:setValueIcon('/images/icons/icon-goldcoin')
    box.wars:setValue(tostring(own.waiting.wars))
    box.candidates:setValue(tostring(own.waiting.applicants))
    updateNextEvent(box.event)
    box.leaveButton:setDisabledReason(isLeader() and tr(GuildProblems['is-leader']) or nil)

    panel.standingBox.info:setText(standingText(own))
    updateElection(panel.standingBox, own)
end
