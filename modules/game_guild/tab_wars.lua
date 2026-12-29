-- wars that are fought, that wait for an answer and that are over

local wars
local offers
local past

Tabs.wars = { style = 'GuildWarsTab' }

local RESULTS = { [0] = 'Draw', 'Won', 'Lost' }

local function none(entry)
    return not entry and tr('Choose a war first.') or nil
end

local function offerStatus(offer)
    if offer.accepted then
        return tr('Begins with the next server save')
    end
    return offer.ourTurn and tr('Waits for your answer') or tr('Waits for the other guild')
end

local function updateButtons()
    local panel = guildPanel('wars')
    if not panel or not wars or not offers then
        return
    end
    local why, war, offer = onlyLeader(), wars:getSelected(), offers:getSelected()
    panel.warsBox.declareButton:setDisabledReason(why)
    panel.warsBox.viewButton:setDisabledReason(none(war or offer))
    panel.warsBox.surrenderButton:setDisabledReason(why or none(war))
    local mayAnswer = why or none(offer)
    if not mayAnswer and (offer.accepted or not offer.ourTurn) then
        mayAnswer = tr('It is not your turn to answer.')
    end
    panel.offersBox.acceptButton:setDisabledReason(mayAnswer)
    panel.offersBox.termsButton:setDisabledReason(mayAnswer)
    panel.offersBox.refuseButton:setDisabledReason(mayAnswer)
    local mayCancel = why or none(offer)
    if not mayCancel and offer.ourTurn and not offer.accepted then
        mayCancel = tr('Reject this war instead.')
    end
    panel.offersBox.cancelButton:setDisabledReason(mayCancel)
    local comment = offer and offer.comment:gsub('\n', ' ') or ''
    panel.offersBox.comment:setText(comment)
end

local function offerTooltip(offer)
    return offer.comment ~= '' and offer.name .. ': ' .. offer.comment or ''
end

function Tabs.wars.create(panel)
    local box = panel.warsBox
    wars = GuildList.new(box.table, nil, {
        columns = { { width = 34 }, { text = 'Opponent' }, { text = 'Score', width = 90 }, { text = 'Kill Limit', width = 80 },
            { text = 'Ends', width = 125 }, { text = 'Fees', width = 200 } },
        rowHeight = EMBLEM_ROW,
        cells = function(war)
            return { emblemCell(), war.name, string.format('%d : %d', war.kills, war.deaths), tostring(war.limit),
                formatMoment(war.endsAt), formatGold(war.fee) .. ' / ' .. formatGold(war.enemyFee) }
        end,
        open = function(war) openGuildPage(war.enemy) end,
        onSelect = updateButtons,
    })
    box.declareButton.onClick = function() chooseWarTerms() end
    box.viewButton.onClick = function() openGuildPage((wars:getSelected() or offers:getSelected()).enemy) end
    box.surrenderButton.onClick = function()
        local war = wars:getSelected()
        askGuildName(tr('Surrender'), tr('The war ends at once and %s wins it with all the fees.', war.name), function(name)
            sendGuildRequest('surrender', war.id, name)
        end)
    end

    local other = panel.offersBox
    offers = GuildList.new(other.table, nil, {
        columns = { { width = 34 }, { text = 'Opponent', width = 170 }, { text = 'Days', width = 40 },
            { text = 'Kill Limit', width = 75 }, { text = 'Fees', width = 185 }, { text = 'Status' } },
        rowHeight = EMBLEM_ROW,
        cells = function(offer)
            return { emblemCell(), offer.name, tostring(offer.days), tostring(offer.limit),
                formatGold(offer.fee) .. ' / ' .. formatGold(offer.enemyFee), offerStatus(offer) }
        end,
        open = function(offer) openGuildPage(offer.enemy) end,
        tooltip = offerTooltip,
        onSelect = updateButtons,
    })
    other.acceptButton.onClick = function()
        local offer = offers:getSelected()
        askGuild(tr('Accept'), tr('Do you accept the war against %s? Your guild will pay %s gold when it begins.', offer.name,
            formatGold(offer.fee + guildRule('war-cost'))), function() sendGuildRequest('accept-war', offer.id) end)
    end
    other.termsButton.onClick = function()
        local offer = offers:getSelected()
        chooseWarTerms(offer.name, offer)
    end
    other.refuseButton.onClick = function()
        local offer = offers:getSelected()
        askGuild(tr('Reject'), tr('Do you want to reject the war against %s?', offer.name), function()
            sendGuildRequest('refuse-war', offer.id)
        end)
    end
    other.cancelButton.onClick = function()
        local offer = offers:getSelected()
        askGuild(tr('Cancel War'), tr('Do you want to cancel the war against %s?', offer.name), function()
            sendGuildRequest('cancel-war', offer.id)
        end)
    end

    past = GuildList.new(panel.pastBox.table, panel.pastBox.pager, {
        columns = { { text = 'Opponent' }, { text = 'Score', width = 80 }, { text = 'Result', width = 74 },
            { text = 'Reason', width = 120 }, { text = 'Received', width = 101 }, { text = 'Period', width = 175 } },
        cells = function(war)
            return { war.name, string.format('%d : %d', war.kills, war.deaths), tr(RESULTS[war.result] or RESULTS[0]),
                tr(WarEnds[war.how] or ''), formatGold(war.prize),
                formatDay(war.startedAt) .. ' - ' .. formatDay(war.endedAt) }
        end,
        ask = function(page)
            if ownGuild() then
                sendGuildRequest('past-wars', ownGuild().id, page)
            end
        end,
    })
    updateButtons()
end

function Tabs.wars.ask()
    if ownGuild() then
        sendGuildRequest('wars', ownGuild().id)
        past:ask()
    end
end

function Tabs.wars.update(answer)
    if answer then
        past:show(answer)
        -- the buttons that turn the pages take a line of the table only when they are there
        guildPanel('wars').pastBox.table:setMarginBottom(answer.pages > 1 and 34 or 7)
    elseif guildState.wars and ownGuild() and guildState.wars.guild == ownGuild().id then
        wars:show({ entries = guildState.wars.wars })
        offers:show({ entries = guildState.wars.offers })
    end
    updateButtons()
end
