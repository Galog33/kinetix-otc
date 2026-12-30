-- the dialogs over the guild window: questions, the page of a guild, emblems, terms of a war

local dialogs = {}
local page = {} -- dialog, id, members

local function track(dialog)
    dialogs[#dialogs + 1] = dialog
    return dialog
end

function closeGuildDialogs()
    for _, dialog in ipairs(dialogs) do
        if not dialog:isDestroyed() then
            dialog:destroy()
        end
    end
    dialogs = {}
    page = {}
end

local function newDialog(style)
    local dialog = track(g_ui.createWidget(style, rootWidget))
    dialog.onEscape = function() dialog:destroy() end
    if dialog.cancelButton then
        dialog.cancelButton.onClick = function() dialog:destroy() end
    end
    dialog:raise()
    dialog:focus()
    return dialog
end

function askGuild(title, text, onYes)
    local box
    local function close()
        if box then
            box:destroy()
            box = nil
        end
    end
    local function yes()
        close()
        onYes()
    end
    box = track(displayGeneralBox(title, text, {
        { text = tr('Yes'), callback = yes },
        { text = tr('No'), callback = close },
    }, yes, close))
end

function askGuildText(title, text, default, longest, onOk)
    track(displayInputBox(title, text, function(value) onOk(trimmed(value)) end, nil, default, longest))
end

-- what cannot be undone asks for the name of the guild
function askGuildName(title, text, onOk)
    askGuildText(title, text .. '\n\n' .. tr('To confirm, enter the name of your guild: %s', ownGuild().name), '',
        GuildLimit.Name, onOk)
end

-- one of a few things: options are { text, value }
function askGuildChoice(title, text, options, current, onOk)
    local dialog = newDialog('GuildChoiceDialog')
    dialog:setText(title)
    dialog.label:setText(text)
    for _, option in ipairs(options) do
        dialog.choice:addOption(option[1], option[2])
    end
    if current then
        dialog.choice:setCurrentOptionByData(current)
    end
    local function ok()
        local option = dialog.choice:getCurrentOption()
        dialog:destroy()
        if option then
            onOk(option.data)
        end
    end
    dialog.okButton.onClick = ok
    dialog.onEnter = ok
end

-- when members get a rank by themselves; onOk hears a 0 for never
function chooseRankGoal(rank, onOk)
    local dialog = newDialog('GuildGoalDialog')
    dialog.label:setText(tr('When should members get the rank %s automatically? They also have to fulfil the conditions of ' ..
        'all ranks below it. Nobody is demoted automatically.', rank.name))
    dialog.amount:setMinimum(1)
    dialog.amount:setMaximum(GuildLimit.Goal)
    dialog.kind.onOptionChange = function(_, _, kind)
        dialog.amount:setVisible(kind ~= 0)
        dialog.amountLabel:setVisible(kind ~= 0)
    end
    for _, option in ipairs({ { 'Never', 0 }, { 'Days in the guild', GuildGoal.Days }, { 'Level', GuildGoal.Level },
        { 'Achievement points', GuildGoal.AchievementPoints } }) do
        dialog.kind:addOption(tr(option[1]), option[2])
    end
    dialog.kind:setCurrentOptionByData(rank.goal)
    dialog.amount:setVisible(rank.goal ~= 0)
    dialog.amountLabel:setVisible(rank.goal ~= 0)
    dialog.amount:setValue(rank.goal ~= 0 and rank.goalAmount or 30)
    local function ok()
        local kind, amount = dialog.kind:getCurrentOption().data, dialog.amount:getValue()
        dialog:destroy()
        onOk(kind, kind ~= 0 and amount or 0)
    end
    dialog.okButton.onClick = ok
    dialog.onEnter = ok
end

-- a text of some lines
function askGuildLongText(title, text, default, longest, onOk)
    local dialog = newDialog('GuildTextDialog')
    dialog:setText(title)
    dialog.label:setText(text)
    dialog.field:setMaxLength(longest)
    dialog.field:setText(default or '')
    dialog.okButton.onClick = function()
        local value = trimmed(dialog.field:getText())
        dialog:destroy()
        onOk(value)
    end
    dialog.field:focus()
end

function applyToGuild(guild)
    askGuildLongText(tr('Apply to a Guild'),
        tr('Tell the leaders of %s why you would like to join. You can only apply to one guild at a time.', guild.name), '',
        GuildLimit.Message, function(message) sendGuildRequest('apply', guild.id, message) end)
end

function whyNotApply(guild)
    local own = guildState.own
    if ownGuild() then
        return tr('You are already a member of a guild.')
    elseif guildRule('applications') ~= 1 or not guild.takesApplications then
        return tr('This guild does not accept applications.')
    end
    for _, application in ipairs(own and own.applications or {}) do
        if application.refusedAt == 0 then
            return tr('You have already applied to a guild.')
        elseif application.id == guild.id then
            return tr('This guild has rejected you. You have to wait before you can apply again.')
        end
    end
end

-- emblem ------------------------------------------------------------------------------------------------------------

local function emblemButton(parent, emblem, onClick)
    local button = g_ui.createWidget('GuildEmblemButton', parent)
    button.emblem:setEmblem(emblem)
    button.onClick = onClick
    return button
end

local function outfitColors()
    local colors = {}
    for i = 0, 132 do
        colors[i + 1] = getOutfitColor(i)
    end
    return colors
end

DefaultEmblem = UIGuildEmblem.pack(2, 87, 79, 1)

function chooseGuildEmblem(current, onOk)
    local dialog = newDialog('GuildEmblemDialog')
    local pattern, first, second, symbol = UIGuildEmblem.unpack(current ~= 0 and current or DefaultEmblem)
    local patterns, symbols = {}, {}

    local function chosen()
        return UIGuildEmblem.pack(pattern, first, second, symbol)
    end

    local function update()
        for i, button in ipairs(patterns) do
            button.emblem:setEmblem(UIGuildEmblem.pack(i, first, second, 0))
            button:setChecked(i == pattern)
        end
        for number, button in pairs(symbols) do
            button:setChecked(number == symbol)
        end
        dialog.preview:setEmblem(chosen())
        dialog.previewSmall:setEmblem(chosen())
    end

    for i = 1, UIGuildEmblem.PATTERNS do
        patterns[i] = emblemButton(dialog.patterns.list, 0, function()
            pattern = i
            update()
        end)
    end
    local function addSymbol(number, name)
        local button = g_ui.createWidget('GuildSymbolButton', dialog.symbols.list)
        symbols[number] = button
        if UIGuildEmblem.isFigure(number) then
            button.symbol:setSize({ width = 48, height = 48 })
        end
        button.symbol:setSymbol(number)
        button:setTooltip(name and tr(name) or '')
        button.onClick = function()
            symbol = number
            update()
        end
    end
    -- the large ones, made for this, come first
    addSymbol(0, 'No symbol')
    for i, name in ipairs(UIGuildEmblem.FIGURES) do
        addSymbol(UIGuildEmblem.FIRST_FIGURE + i - 1, name)
    end
    for number = 1, UIGuildEmblem.FIRST_FIGURE - 1 do
        addSymbol(number)
    end
    local colors = outfitColors()
    dialog.firstColor.grid:setColors(colors)
    dialog.firstColor.grid:setSelectedColorIndex(first)
    dialog.firstColor.grid.onSelectedColorIndexChange = function(_, index)
        first = index
        update()
    end
    dialog.secondColor.grid:setColors(colors)
    dialog.secondColor.grid:setSelectedColorIndex(second)
    dialog.secondColor.grid.onSelectedColorIndexChange = function(_, index)
        second = index
        update()
    end
    update()

    local function ok()
        dialog:destroy()
        onOk(chosen())
    end
    dialog.okButton.onClick = ok
    dialog.onEnter = ok
end

-- page of a guild -----------------------------------------------------------------------------------------------------

function openGuildPage(guild)
    sendGuildRequest('page', guild)
end

function guildPageShown()
    return page.dialog and not page.dialog:isDestroyed() and page.id or nil
end

function guildStatusText(guild)
    if guild.active then
        return guild.endsAt > 0 and tr('Active, lacks vice leaders') or tr('Currently active')
    end
    return tr('In formation')
end

function showGuildPage(answer)
    local guild = answer.guild
    if not guild then
        return
    end
    local dialog = page.dialog
    if not guildPageShown() then
        dialog = newDialog('GuildPageDialog')
        page = { dialog = dialog }
        dialog.wars:setColumns({ { text = tr('Guild War'), width = 220 }, { text = tr('Score'), width = 110 },
            { text = tr('Ends'), width = 110 }, { text = tr('Kill Limit') } })
        page.members = GuildList.new(dialog.members, dialog.pager, {
            columns = { { text = 'Name', width = 180 }, { text = 'Vocation', width = 120 }, { text = 'Level', width = 50 },
                { text = 'Guild Rank' }, { text = 'Status', width = 65 } },
            cells = function(member)
                return { member.title ~= '' and member.name .. ' (' .. member.title .. ')' or member.name,
                    vocationName(member.vocation), tostring(member.level), member.rankName,
                    { text = member.online and tr('Online') or tr('Offline'),
                        style = member.online and 'GuildOnlineCell' or nil } }
            end,
            ask = function(number) sendGuildRequest('members', page.id, number, 'rank', '') end,
        })
        dialog.onEnter = dialog.onEscape
    end
    local isNew = page.id ~= guild.id
    page.id = guild.id
    dialog:setText(guild.name)
    dialog.emblem:setEmblem(guild.emblem)
    dialog.name:setText(guild.name)
    dialog.leader:setValue(answer.leader ~= '' and answer.leader or '-')
    dialog.founded:setValue(formatDay(guild.foundedAt))
    dialog.size:setValue(tr('%d (%d online)', guild.members, guild.online))
    dialog.hall:setValue(answer.hall or '-')
    dialog.status:setValue(guildStatusText(guild))
    dialog.description:setText(answer.description ~= '' and answer.description or tr('This guild has no description.'))
    dialog.applyButton:setDisabledReason(whyNotApply(guild))
    dialog.applyButton.onClick = function() applyToGuild(guild) end
    if isNew then
        page.members:clear()
        dialog.wars:clearData()
        sendGuildRequest('members', guild.id, 0, 'rank', '')
        sendGuildRequest('wars', guild.id)
    end
end

function showGuildPageMembers(list)
    page.members:show(list)
end

function showGuildPageWars(wars)
    local view = page.dialog.wars
    view:clearData()
    for _, war in ipairs(wars.wars) do
        view:addRow({ war.name, string.format('%d : %d', war.kills, war.deaths), formatDay(war.endsAt),
            tostring(war.limit) })
    end
    page.dialog.warsEmpty:setVisible(#wars.wars == 0)
end

-- events --------------------------------------------------------------------------------------------------------------

-- when an event begins and why not then. One that is changed may keep its time, also after it began.
local function eventTime(dialog, event)
    local year, month, day = dialog.date:getDate()
    local at = os.time({ year = year, month = month, day = day, hour = dialog.hour:getCurrentOption().data,
        min = dialog.minute:getCurrentOption().data })
    if event and math.floor(event.startsAt / 60) == math.floor(at / 60) then
        return event.startsAt
    elseif at <= serverTime() then
        return at, tr('This time is over.')
    elseif at > serverTime() + guildRule('event-days') * 86400 then
        return at, tr('Events may be announced up to %d days before they begin.', guildRule('event-days'))
    end
    return at
end

local function untilText(at)
    local left = at - serverTime()
    if left <= 0 then
        return tr('Has begun.')
    elseif left < 86400 then
        return tr('Begins in %d h %d min.', math.floor(left / 3600), math.floor(left % 3600 / 60))
    end
    return tr('Begins in %d days.', math.floor(left / 86400))
end

-- event: the one to change; without it a new one is announced
function writeGuildEvent(event)
    local dialog = newDialog('GuildEventDialog')
    dialog:setText(event and tr('Change Event') or tr('Announce Event'))
    dialog.title:setMaxLength(GuildLimit.EventTitle)
    dialog.text:setMaxLength(GuildLimit.Event)
    for combo, last in pairs({ [dialog.hour] = 23, [dialog.minute] = 59 }) do
        for i = 0, last do
            combo:addOption(string.format('%02d', i), i)
        end
    end
    local at = os.date('*t', event and event.startsAt or serverTime() + 86400)
    -- the component begins with the year of tomorrow, and an event may be today
    local years, first = dialog.date.yearPicker, math.min(at.year, os.date('*t', serverTime()).year)
    dialog.date.changing = true
    years:clearOptions()
    for year = first, first + 1 do
        years:addOption(tostring(year))
    end
    dialog.date.changing = false
    dialog.date:setDate(at.year, at.month, at.day)
    dialog.hour:setCurrentOptionByData(event and at.hour or 20)
    dialog.minute:setCurrentOptionByData(event and at.min or 0)
    dialog.title:setText(event and event.title or '')
    dialog.text:setText(event and event.text or '')
    dialog.public:setChecked(event ~= nil and event.public)

    local function update()
        local when, why = eventTime(dialog, event)
        dialog.hint:setText(why or untilText(when))
        if not why and trimmed(dialog.title:getText()) == '' then
            why = tr('Enter a title for the event.')
        end
        dialog.okButton:setDisabledReason(why)
    end
    dialog.date.onDateChange = update
    dialog.hour.onOptionChange = update
    dialog.minute.onOptionChange = update
    dialog.title.onTextChange = update
    update()

    dialog.okButton.onClick = function()
        local when, why = eventTime(dialog, event)
        local title, text = trimmed(dialog.title:getText()), trimmed(dialog.text:getText())
        local public = dialog.public:isChecked()
        if why or title == '' then
            return update()
        end
        dialog:destroy()
        if event then
            sendGuildRequest('change-event', event.id, when, public, title, text)
        else
            sendGuildRequest('announce', when, public, title, text)
        end
    end
    dialog.title:focus()
end

-- terms of a war ------------------------------------------------------------------------------------------------------

-- offer: the terms to answer; without it the war is declared to a guild whose name may still be missing
function chooseWarTerms(enemy, offer)
    local dialog = newDialog('GuildWarDialog')
    dialog:setText(offer and tr('Propose Other Terms') or tr('Declare War'))
    dialog.enemy:setMaxLength(GuildLimit.Name)
    dialog.enemy:setText(enemy or '')
    dialog.enemy:setEnabled(not offer)
    dialog.days:setMinimum(guildRule('minimum-days'))
    dialog.days:setMaximum(guildRule('maximum-days'))
    dialog.days:setValue(offer and offer.days or math.max(guildRule('minimum-days'), math.min(30, guildRule('maximum-days'))))
    dialog.kills:setMinimum(guildRule('minimum-kills'))
    dialog.kills:setMaximum(guildRule('maximum-kills'))
    dialog.kills:setValue(offer and offer.limit
        or math.max(guildRule('minimum-kills'), math.min(100, guildRule('maximum-kills'))))
    dialog.daysHint:setText(tr('%d to %d days', guildRule('minimum-days'), guildRule('maximum-days')))
    dialog.killsHint:setText(tr('%d to %d deaths', guildRule('minimum-kills'), guildRule('maximum-kills')))
    for _, field in ipairs({ dialog.fee, dialog.enemyFee }) do
        setupGoldField(field, guildRule('maximum-fee'))
    end
    dialog.feeHint:setText(tr('up to %s', formatGold(guildRule('maximum-fee'))))
    dialog.fee:setText(string.format('%.0f', offer and offer.fee or 0))
    dialog.enemyFee:setText(string.format('%.0f', offer and offer.enemyFee or 0))
    dialog.comment:setMaxLength(GuildLimit.Message)
    dialog.comment:setText(offer and offer.comment or '')
    dialog.note:setText(tr('Each guild pays its fee and %s gold when the war begins, with the server save after both agreed. ' ..
        'The gold comes from the bank account of the guild. The winner receives both fees.', formatGold(guildRule('war-cost'))))

    dialog.okButton.onClick = function()
        local name = trimmed(dialog.enemy:getText())
        if name == '' then
            dialog.enemy:focus()
            return
        end
        local terms = { dialog.days:getValue(), dialog.kills:getValue(), dialog.fee:getGold(), dialog.enemyFee:getGold(),
            trimmed(dialog.comment:getText()) }
        dialog:destroy()
        if offer then
            sendGuildRequest('change-terms', offer.id, unpack(terms))
        else
            sendGuildRequest('declare-war', name, unpack(terms))
        end
    end
    if not offer and not enemy then
        dialog.enemy:focus()
    end
end
