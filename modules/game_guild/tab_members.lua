-- the members, with what the leader and those above them may do

local list
local search, order = '', 'rank'

Tabs.members = { style = 'GuildMembersTab' }

-- by column of the table
local ORDERS = { 'rank', 'name', 'vocation', 'level', 'rank', nil, nil, 'presence' }

local function whyNotBelow(member)
    return not isBelowMe(member) and tr('You may only do this to members below you.') or nil
end

local function whyNot(action, member)
    if not member then
        return tr('Choose a member first.')
    elseif action == 'rank' then
        return whyNotBelow(member) or #ranksIMayGive() == 0 and tr('There is no rank you may give.') or nil
    elseif action == 'title' then
        return onlyLeader()
    elseif action == 'exclude' then
        return onlyOfficers() or whyNotBelow(member)
    elseif action == 'promotion' then
        return guildRule('promotion') ~= 1 and tr('Automatic promotion is not available on this game world.') or onlyLeader()
            or member.rankLevel ~= GuildLevel.Member and tr('Only members below the vice leaders are promoted automatically.')
            or nil
    end
    if onlyLeader() then
        return onlyLeader()
    elseif member.id == guildState.own.me.id then
        return tr('You are the leader already.')
    end
end

local function changeRank(member)
    local options = {}
    for i, rank in ipairs(ranksIMayGive()) do
        options[i] = { rank.name, rank.id }
    end
    askGuildChoice(tr('Change Rank'), tr('Which rank should %s have?', member.name), options, member.rank,
        function(rank)
            if rank ~= member.rank then
                sendGuildRequest('give-rank', member.id, rank)
            end
        end)
end

local function changeTitle(member)
    askGuildText(tr('Change Title'), tr('Which title should %s have? Without a text the title is taken away.', member.name),
        member.title, GuildLimit.Title, function(title) sendGuildRequest('give-title', member.id, title) end)
end

local function changePromotion(member)
    askGuildChoice(tr('Automatic Promotion'), tr('Should %s get the ranks whose conditions are fulfilled?', member.name),
        { { tr('Yes, automatically'), 0 }, { tr('No, only from other members'), 1 } }, member.held and 1 or 0,
        function(held)
            if (held == 1) ~= member.held then
                sendGuildRequest('hold-member', member.id, held)
            end
        end)
end

local function exclude(member)
    askGuild(tr('Exclude'), tr('Do you really want to exclude %s from the guild?', member.name), function()
        sendGuildRequest('exclude', member.id)
    end)
end

local function passLeadership(member)
    askGuildName(tr('Pass Leadership'), tr('%s will be the leader of the guild and you will be a vice leader.', member.name),
        function(name) sendGuildRequest('pass-leadership', member.id, name) end)
end

local function menu(member)
    local options = {}
    local function add(action, text, callback)
        if not whyNot(action, member) then
            options[#options + 1] = { tr(text), function() callback(member) end }
        end
    end
    if member.id ~= guildState.own.me.id then
        options[1] = { tr('Message to %s', member.name), function() g_game.openPrivateChannel(member.name) end }
    end
    options[#options + 1] = { tr('Copy Name'), function() g_window.setClipboardText(member.name) end }
    if #options > 0 then
        options[#options + 1] = '-'
    end
    add('rank', 'Change Rank', changeRank)
    add('title', 'Change Title', changeTitle)
    add('promotion', 'Automatic Promotion', changePromotion)
    add('exclude', 'Exclude', exclude)
    add('leader', 'Pass Leadership', passLeadership)
    if options[#options] == '-' then
        options[#options] = nil
    end
    return options
end

local function updateButtons(member)
    local panel = guildPanel('members')
    if not panel or not guildState.own or not guildState.own.me then
        return
    end
    panel.rankButton:setDisabledReason(whyNot('rank', member))
    panel.titleButton:setDisabledReason(whyNot('title', member))
    panel.promotionButton:setDisabledReason(whyNot('promotion', member))
    panel.excludeButton:setDisabledReason(whyNot('exclude', member))
    panel.leaderButton:setDisabledReason(whyNot('leader', member))
end

local function memberTooltip(member)
    local lines = { tr('Member since: %s', formatDay(member.joinedAt)) }
    if member.held then
        lines[#lines + 1] = tr('This character is not promoted automatically.')
    end
    if member.leavesAt > 0 then
        lines[#lines + 1] = tr('This character will be deleted on %s.', formatDay(member.leavesAt))
    end
    if member.rankLevel >= GuildLevel.ViceLeader and guildRule('premium') == 1 and not member.premium then
        lines[#lines + 1] = tr('This character has no Premium account and does not count as a vice leader.')
    end
    return table.concat(lines, '\n')
end

function Tabs.members.create(panel)
    list = GuildList.new(panel.table, panel.pager, {
        columns = { { width = MARK_COLUMN, sortable = true }, { text = 'Name', width = 160, sortable = true },
            { text = 'Vocation', width = 115, sortable = true },
            { text = 'Level', width = 52, sortable = true }, { text = 'Guild Rank', sortable = true }, { text = 'Title', width = 114 },
            { text = 'Joined', width = 86 }, { text = 'Status', width = 65, sortable = true } },
        cells = function(member)
            return { markCell(), { text = member.name, style = member.leavesAt > 0 and 'TibiaTableCellWarning' or nil },
                vocationName(member.vocation), tostring(member.level), member.rankName, member.title,
                formatDay(member.joinedAt), { text = member.online and tr('Online') or tr('Offline'),
                    style = member.online and 'GuildOnlineCell' or nil } }
        end,
        mark = function(member) return GuildMarks[member.rankLevel] end,
        tooltip = memberTooltip,
        menu = menu,
        open = function(member)
            if not whyNot('rank', member) then
                changeRank(member)
            end
        end,
        onSelect = updateButtons,
        ask = function(page) sendGuildRequest('members', ownGuild().id, page, order, search) end,
    })
    -- The server sorts each column in one direction only.
    panel.table.onSortChange = function(view, column)
        view.sortType = TABLE_SORTING_ASC
        view.headerColumns[column].sortIndicator:setRotation(0)
        order = ORDERS[column] or 'rank'
        if ownGuild() then
            list:turnTo(0)
        end
    end
    delayedSearch(panel.search, function(text)
        search = trimmed(text)
        if ownGuild() then
            list:turnTo(0)
        end
    end)
    panel.rankButton.onClick = function() changeRank(list:getSelected()) end
    panel.titleButton.onClick = function() changeTitle(list:getSelected()) end
    panel.promotionButton.onClick = function() changePromotion(list:getSelected()) end
    panel.excludeButton.onClick = function() exclude(list:getSelected()) end
    panel.leaderButton.onClick = function() passLeadership(list:getSelected()) end
end

function Tabs.members.ask()
    list:ask()
end

function Tabs.members.update(answer)
    local panel, guild = guildPanel('members'), ownGuild()
    if answer then
        list:show(answer)
    else
        updateButtons(list:getSelected())
    end
    if guild then
        local maximum = guildRule('maximum-members')
        panel.total:setText(maximum > 0 and tr('Members: %d of %d', guild.members, maximum)
            or tr('Members: %d', guild.members))
    end
end

function Tabs.members.reset()
    search, order = '', 'rank'
end
