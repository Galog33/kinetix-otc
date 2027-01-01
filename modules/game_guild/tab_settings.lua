-- the page of the guild, its emblem and how it ends

local emblem = 0
local shown = {} -- the texts as the server has them

Tabs.settings = { style = 'GuildSettingsTab' }

local function setupText(box, name, longest, verb, why)
    box.text:setMaxLength(longest)
    local function update()
        local text = trimmed(box.text:getText())
        box.count:setText(string.format('%d / %d', #box.text:getText(), longest))
        box.saveButton:setDisabledReason(why() or text == shown[name] and tr('Nothing has been changed.') or nil)
    end
    box.text.onTextChange = update
    box.saveButton.onClick = function() sendGuildRequest(verb, trimmed(box.text:getText())) end
    box.showText = function(_, text)
        -- what is being written stays, even if something else of the guild changes
        if shown[name] == nil or trimmed(box.text:getText()) == shown[name] then
            shown[name] = text
            box.text:setText(text)
        end
        shown[name] = text
        box.text:setEditable(why() == nil)
        update()
    end
end

function Tabs.settings.create(panel)
    setupText(panel.mottoBox, 'motto', GuildLimit.Motto, 'motto', onlyOfficers)
    setupText(panel.descriptionBox, 'description', GuildLimit.Description, 'describe', onlyLeader)
    panel.emblemBox.emblemButton.onClick = function()
        chooseGuildEmblem(emblem, function(chosen)
            if chosen ~= emblem then
                sendGuildRequest('emblem', chosen)
            end
        end)
    end
    panel.applicationsBox.takes.onCheckChange = function(widget, checked)
        if not widget.updating then
            sendGuildRequest('take-applications', checked)
        end
    end
    panel.applicationsBox.info:setText(tr('All members can read the applications. The leader and the vice leaders answer ' ..
        'them. Unanswered ones end after %d days.', guildRule('application-days')))
    panel.endBox.info:setText(tr('To pass on the leadership, choose a member in the list of members. A guild that is ' ..
        'disbanded is gone at once, and its guildhall is cleared with the next server save.'))
    panel.endBox.leaderButton.onClick = function() selectGuildTab('members') end
    panel.endBox.disbandButton.onClick = function()
        askGuildName(tr('Disband Guild'), tr('This cannot be undone. All members lose their guild, and the ' ..
            'gold left in its bank account is lost. Withdraw it first.'), function(name)
            sendGuildRequest('disband', name)
        end)
    end
end

function Tabs.settings.update()
    local own = guildState.own
    if not own or not own.guild then
        return
    end
    local panel = guildPanel('settings')
    emblem = own.guild.emblem
    panel.mottoBox:showText(own.motto or '')
    panel.descriptionBox:showText(own.description or '')
    panel.emblemBox.emblem:setEmblem(emblem)
    panel.emblemBox.emblemButton:setDisabledReason(onlyLeader())
    local takes = panel.applicationsBox.takes
    takes.updating = true
    takes:setChecked(own.guild.takesApplications)
    takes.updating = false
    takes:setEnabled(isOfficer() and guildRule('applications') == 1)
    panel.endBox.leaderButton:setDisabledReason(onlyLeader())
    panel.endBox.disbandButton:setDisabledReason(onlyLeader())
end

function Tabs.settings.reset()
    shown = {}
end
