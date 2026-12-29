-- who was invited and who would like to join

local invited
local applied

Tabs.candidates = { style = 'GuildCandidatesTab' }

local FACE = { { text = 'Name' }, { text = 'Vocation', width = 130 }, { text = 'Level', width = 60 },
    { text = 'Status', width = 70 }, { text = 'Date', width = 90 } }

local function faceCells(entry)
    return { entry.name, vocationName(entry.vocation), tostring(entry.level),
        { text = entry.online and tr('Online') or tr('Offline'), style = entry.online and 'GuildOnlineCell' or nil },
        formatDay(entry.at) }
end

local function menu(entry)
    return { { tr('Message to %s', entry.name), function() g_game.openPrivateChannel(entry.name) end },
        { tr('Copy Name'), function() g_window.setClipboardText(entry.name) end } }
end

local function none(entry)
    return not entry and tr('Choose a character first.') or nil
end

local function updateButtons()
    local panel = guildPanel('candidates')
    if not panel or not invited or not applied then
        return
    end
    local state = guildState.own and guildState.own.state
    local box = panel.invitationsBox
    box.name:setEnabled(isOfficer())
    box.inviteButton:setDisabledReason(onlyOfficers() or state and state.closedByWar and tr(GuildProblems['at-war']) or nil)
    box.cancelButton:setDisabledReason(onlyOfficers() or none(invited:getSelected()))
    local application = applied:getSelected()
    box = panel.applicationsBox
    box.message:setText(application and application.message or '')
    box.acceptButton:setDisabledReason(onlyOfficers() or none(application))
    box.rejectButton:setDisabledReason(onlyOfficers() or none(application))
end

function Tabs.candidates.create(panel)
    local box = panel.invitationsBox
    invited = GuildList.new(box.table, box.pager, {
        columns = FACE, cells = faceCells, menu = menu, onSelect = updateButtons,
        ask = function(page) sendGuildRequest('invitations', page) end,
    })
    local function invite()
        local name = trimmed(box.name:getText())
        if name ~= '' and box.inviteButton:isEnabled() then
            sendGuildRequest('invite', name)
            box.name:clearText()
        end
    end
    box.name:setMaxLength(GuildLimit.Name)
    box.name.onEnter = invite
    box.name.onKeyPress = function(_, keyCode)
        if keyCode == KeyEnter or keyCode == KeyNumEnter then
            invite()
            return true
        end
        return false
    end
    box.inviteButton.onClick = invite
    box.cancelButton.onClick = function() sendGuildRequest('uninvite', invited:getSelected().id) end

    local other = panel.applicationsBox
    applied = GuildList.new(other.table, other.pager, {
        columns = FACE, cells = faceCells, menu = menu, onSelect = updateButtons,
        ask = function(page) sendGuildRequest('applications', page) end,
    })
    other.acceptButton.onClick = function() sendGuildRequest('answer', applied:getSelected().id, true) end
    other.rejectButton.onClick = function()
        local entry = applied:getSelected()
        askGuild(tr('Reject'), tr('Do you want to reject the application of %s?', entry.name), function()
            sendGuildRequest('answer', entry.id, false)
        end)
    end
end

function Tabs.candidates.ask()
    invited:ask()
    applied:ask()
end

function Tabs.candidates.update(answer, what)
    if what == 'invitations' then
        invited:show(answer)
    elseif what == 'applications' then
        applied:show(answer)
    end
    updateButtons()
end
