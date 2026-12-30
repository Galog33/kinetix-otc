-- the gold of the guild and what happened in it

local list
local MOST_GOLD = 9007199254740991 -- the numbers of Lua are exact up to here

Tabs.bank = { style = 'GuildBankTab' }

local function updateButtons()
    local panel, own = guildPanel('bank'), guildState.own
    if not panel or not own or not own.guild then
        return
    end
    local box = panel.bankBox
    local gold = box.amount:getGold()
    local none = gold == 0 and tr('Enter an amount first.') or nil
    box.depositButton:setDisabledReason(none or gold > own.me.bank and tr(GuildProblems.gold) or nil)
    box.withdrawButton:setDisabledReason(onlyOfficers() or none or gold > own.bank and tr(GuildProblems.gold) or nil)
end

function Tabs.bank.create(panel)
    local box = panel.bankBox
    setupGoldField(box.amount, MOST_GOLD)
    box.amount.onGoldChange = updateButtons
    local function send(verb)
        sendGuildRequest(verb, box.amount:getGold())
        box.amount:clearText()
    end
    box.depositButton.onClick = function() send('deposit') end
    box.withdrawButton.onClick = function() send('withdraw') end

    list = GuildList.new(panel.newsBox.table, panel.newsBox.pager, {
        columns = { { width = MARK_COLUMN }, { text = 'Date', width = 125 }, { text = 'Event' } },
        cells = function(news) return { markCell(), formatMoment(news.at), newsText(news) } end,
        mark = function(news) return GuildNews[news.kind] and GuildNews[news.kind].icon end,
        tooltip = newsText,
        ask = function(page) sendGuildRequest('news', page) end,
    })
end

function Tabs.bank.ask()
    list:ask()
end

function Tabs.bank.update(answer)
    if answer then
        list:show(answer)
    end
    local own = guildState.own
    if own and own.guild then
        local box = guildPanel('bank').bankBox
        box.guildGold:setText(formatGold(own.bank))
        box.ownGold:setText(formatGold(own.me.bank))
        updateButtons()
    end
end
