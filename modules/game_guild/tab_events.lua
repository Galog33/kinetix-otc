-- what the own guild announced, and what all guilds announced for everyone

local own
local public

Tabs.events = { style = 'GuildEventsTab' }

local OWN_HEIGHT = 215

local function shown()
    return own:getSelected() or public:getSelected()
end

local function updateDetails(panel)
    local box, event = panel.details, shown()
    for _, id in ipairs({ 'name', 'guild', 'when', 'by', 'whom', 'text', 'textScrollBar' }) do
        box[id]:setVisible(event ~= nil)
    end
    box.info:setVisible(event == nil)
    box.viewButton:setDisabledReason(not event and tr('Choose an event first.') or nil)
    if event then
        elideLabelText(box.name, event.title)
        box.name:setTooltip(event.title)
        box.guild:setValue(event.guildName)
        box.when:setValue(formatMoment(event.startsAt))
        box.by:setValue(event.by)
        box.whom:setValue(event.public and tr('Everyone') or tr('Only members'))
        box.text:setText(event.text ~= '' and event.text or tr('This event has no description.'))
    end
end

local function updateButtons()
    local panel = guildPanel('events')
    if not panel or not own or not public then
        return
    end
    updateDetails(panel)
    local box, why = panel.ownBox, onlyOfficers()
    local none = why or not own:getSelected() and tr('Choose an event of your guild first.') or nil
    box.announceButton:setDisabledReason(why
        or (own.total or 0) >= guildRule('maximum-events') and tr(GuildProblems['too-many']) or nil)
    box.changeButton:setDisabledReason(none)
    box.cancelButton:setDisabledReason(none)
end

-- an event is chosen in one of the tables only
local function choose(other)
    return function(event)
        if event and other():getSelected() then
            other().view:selectRow(nil)
        end
        updateButtons()
    end
end

local function dimmed(event)
    return event.startsAt <= serverTime()
end

local function mark(event)
    return dimmed(event) and GuildIcons.Hourglass or GuildIcons.Calendar
end

local function tooltip(event)
    return dimmed(event) and tr('This event has already begun.') or ''
end

function Tabs.events.create(panel)
    local box = panel.ownBox
    own = GuildList.new(box.table, box.pager, {
        columns = { { width = MARK_COLUMN }, { text = 'Begins', width = 125 }, { text = 'Event' }, { text = 'For', width = 105 } },
        cells = function(event)
            return { markCell(), formatMoment(event.startsAt), event.title,
                event.public and tr('Everyone') or tr('Only members') }
        end,
        mark = mark,
        dimmed = dimmed,
        tooltip = tooltip,
        open = function(event)
            if isOfficer() then
                writeGuildEvent(event)
            end
        end,
        onSelect = choose(function() return public end),
        ask = function(page) sendGuildRequest('events', page) end,
    })
    public = GuildList.new(panel.publicBox.table, panel.publicBox.pager, {
        columns = { { width = MARK_COLUMN }, { text = 'Begins', width = 125 }, { text = 'Event' }, { text = 'Guild', width = 140 } },
        cells = function(event)
            return { markCell(), formatMoment(event.startsAt), event.title, event.guildName }
        end,
        mark = mark,
        dimmed = dimmed,
        tooltip = tooltip,
        open = function(event) openGuildPage(event.guild) end,
        onSelect = choose(function() return own end),
        ask = function(page) sendGuildRequest('public-events', page) end,
    })
    box.announceButton.onClick = function() writeGuildEvent() end
    box.changeButton.onClick = function() writeGuildEvent(own:getSelected()) end
    box.cancelButton.onClick = function()
        local event = own:getSelected()
        askGuild(tr('Cancel Event'), tr('Do you want to cancel the event %s?', event.title), function()
            sendGuildRequest('cancel-event', event.id)
        end)
    end
    panel.details.viewButton.onClick = function() openGuildPage(shown().guild) end
    updateButtons()
end

function Tabs.events.ask()
    if ownGuild() then
        own:ask()
    end
    public:ask()
end

function Tabs.events.update(answer, what)
    local panel, isMember = guildPanel('events'), ownGuild() ~= nil
    -- who has no guild sees the others over the whole height
    panel.ownBox:setVisible(isMember)
    panel.ownBox:setHeight(isMember and OWN_HEIGHT or 0)
    panel.publicBox:setMarginTop(isMember and 7 or 0)
    if answer then
        local list, box = own, panel.ownBox
        if what == 'public' then
            list, box = public, panel.publicBox
            -- the buttons that turn the pages take a line of the table only when they are there
            box.table:setMarginBottom(answer.pages > 1 and 34 or 7)
        end
        list:show(answer)
    elseif not isMember and #own.entries > 0 then
        own:clear()
    end
    updateButtons()
end
