-- the form of a new guild and what it takes to found one

local emblem = DefaultEmblem

Tabs.found = { style = 'GuildFoundTab' }

local function addNeed(list, text, isMet)
    local row = g_ui.createWidget('GuildNeedRow', list)
    row.icon:setImageSource(isMet and '/images/icons/icon-yes' or '/images/icons/icon-no')
    row.label:setText(text)
    return isMet
end

local function mayFound(panel)
    local me = guildState.own and guildState.own.me
    if not me then
        return false
    end
    local list = panel.needs.list
    list:destroyChildren()
    local isMet = true
    if guildRule('level') > 0 then
        isMet = addNeed(list, tr('Level %d', guildRule('level')), me.level >= guildRule('level')) and isMet
    end
    if guildRule('premium') == 1 then
        isMet = addNeed(list, tr('Premium account'), me.premium) and isMet
    end
    if guildRule('cost') > 0 then
        isMet = addNeed(list, tr('%s gold in your bank account', formatGold(guildRule('cost'))),
            me.bank >= guildRule('cost')) and isMet
    end
    if list:getChildCount() == 0 then
        addNeed(list, tr('You can found a guild.'), true)
    end
    return isMet
end

function Tabs.found.create(panel)
    local form = panel.form
    form.name:setMaxLength(GuildLimit.Name)
    form.motto:setMaxLength(GuildLimit.Motto)
    form.description:setMaxLength(GuildLimit.Description)
    form.emblem:setEmblem(emblem)
    form.emblemButton.onClick = function()
        chooseGuildEmblem(emblem, function(chosen)
            emblem = chosen
            form.emblem:setEmblem(chosen)
        end)
    end
    local text = tr('The name can never be changed.')
    if guildRule('vice-leaders') > 0 then
        text = tr('After founding the guild you have %d days to find %d vice leaders with a Premium account. Without them ' ..
            'the guild is disbanded.', guildRule('days-to-form'), guildRule('vice-leaders')) .. '\n\n' .. text
    end
    if guildRule('one-office') == 1 then
        text = text .. '\n\n' .. tr('Only one character of an account may be the leader or a vice leader of a guild.')
    end
    panel.needs.info:setText(text)
    panel.foundButton.onClick = function()
        local name = trimmed(form.name:getText())
        if name == '' then
            showGuildMessage(tr(GuildProblems['name-length']), 'error')
            form.name:focus()
            return
        end
        local question = tr('Do you want to found the guild %s? The name can never be changed.', name)
        if guildRule('cost') > 0 then
            question = question .. '\n' .. tr('This costs %s gold from your bank account.', formatGold(guildRule('cost')))
        end
        askGuild(tr('Found Guild'), question, function()
            sendGuildRequest('found', name, trimmed(form.motto:getText()), trimmed(form.description:getText()), emblem)
        end)
    end
end

function Tabs.found.update()
    local panel = guildPanel('found')
    panel.foundButton:setDisabledReason(not mayFound(panel) and tr('You do not meet the requirements.') or nil)
end

-- the form is empty the next time
function Tabs.found.done()
    local form = guildPanel('found').form
    form.name:clearText()
    form.motto:clearText()
    form.description:clearText()
end

function Tabs.found.reset()
    emblem = DefaultEmblem
end
