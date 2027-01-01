-- what opens over the window

local dialogs = {}

local function track(dialog)
    dialogs[#dialogs + 1] = dialog
    return dialog
end

function closePassDialogs()
    for _, dialog in ipairs(dialogs) do
        if not dialog:isDestroyed() then
            dialog:destroy()
        end
    end
    dialogs = {}
end

local function newDialog(style)
    closePassDialogs()
    local dialog = track(g_ui.createWidget(style, rootWidget))
    local function close() dialog:destroy() end
    dialog.onEscape = close
    dialog.closeButton.onClick = close
    dialog:raise()
    dialog:focus()
    return dialog
end

-- of a TibiaDialog: what is above the content, and the line with the buttons and the border below it
local TOP, BOTTOM = 29, 57
local PLATE = 84
local SUM = 24

-- sums: { label, icon, value }, or { label } for the gold of the player
local function fillDialog(dialog, title, caption, name, note, warning, sums)
    dialog:setText(title)
    dialog.caption:setText(caption)
    dialog.name:setText(name)
    dialog.note:setText(note)
    dialog.warning:setText(warning)
    for _, sum in ipairs(sums) do
        local row = g_ui.createWidget(sum.icon and 'PassSumRow' or 'PassGoldRow', dialog.sums)
        row.label:setText(sum.label)
        if sum.icon then
            row.value:setIconId(sum.icon)
            row.value:setText(comma_value(sum.value))
        end
    end
    local text = 36 + 6 + dialog.note:getHeight() + (warning ~= '' and 6 + dialog.warning:getHeight() or 0)
    local height = #sums * SUM
    dialog.sums:setHeight(height)
    dialog:setHeight(TOP + math.max(PLATE, text) + (height > 0 and height + 14 or 0) + BOTTOM)
end

-- a question with its answers: Enter says yes, Esc says no
local function ask(dialog, answer, onYes)
    local function yes()
        dialog:destroy()
        onYes()
    end
    dialog.actionButton:setText(answer)
    dialog.actionButton.onClick = yes
    dialog.onEnter = yes
    dialog.closeButton:setText(tr('Cancel'))
end

function confirmExchange(mission, price)
    local dialog = newDialog('PassDialog')
    fillPlate(dialog.plate, missionLook(mission), 0, '')
    local rank = PassRanks[mission.rank]
    fillDialog(dialog, tr('Exchange Mission'), tr(rank and rank.title or mission.rank), trServer(mission.name),
        tr('You get another mission in its place.') .. (price == 0 and ' ' .. tr('This exchange is free.') or ''),
        mission.current > 0 and tr('What you did of it is lost.') or '',
        price > 0 and { { label = tr('Price'), icon = 'GoldCoin', value = price }, { label = tr('You have') } } or {})
    ask(dialog, tr('Exchange'), function() askPass('exchange', mission.week, mission.key, price) end)
end

function confirmPurchase(place, ware)
    local dialog = newDialog('PassDialog')
    showPlate(dialog.plate, ware)
    local purse = PassState.state.purse and PassState.state.purse.points or 0
    fillDialog(dialog, tr('Confirm Purchase'), ware.season > 0 and tr('Season %d', ware.season) or tr('Pass Shop'),
        wareName(ware), wareNote(ware), '', {
            { label = tr('Price'), icon = 'BattlePassPoints', value = ware.price },
            { label = tr('You have'), icon = 'BattlePassPoints', value = purse },
            { label = tr('Left after the purchase'), icon = 'BattlePassPoints', value = math.max(0, purse - ware.price) },
        })
    ask(dialog, tr('Buy'), function() askPass('buy', place - 1, ware.price) end)
end

function showPrize(prize, kind)
    local dialog = newDialog('PassDialog')
    showPlate(dialog.plate, prize)
    dialog.plate.check:setVisible(kind == 'taken')
    fillDialog(dialog, tr('Level %d', prize.level), prize.premium and tr('Premium') or tr('Free'), wareName(prize),
        prizeNote(prize), chestStateText(kind, prize.level), {})
    local offer = PassState.state.offer
    local isSold = prize.premium and not PassState.state.road.premium and offer ~= nil
    dialog.actionButton:setVisible(isSold)
    dialog.actionButton:setText(tr('Get the Premium'))
    dialog.actionButton.onClick = function()
        dialog:destroy()
        openPremiumOffer()
    end
end

local HISTORY_LINE, MOST_LINES = 58, 5

function showPassHistory(past)
    local dialog = newDialog('PassHistoryDialog')
    for i = #past, 1, -1 do
        local season = past[i]
        local line = g_ui.createWidget('PassHistoryLine', dialog.list)
        line.name:setText(tr('Season %d', season.season) .. (season.name ~= '' and ' - ' .. trServer(season.name) or ''))
        line.premium:setVisible(season.premium)
        line.points:setText(tr('%s points', comma_value(season.points)))
        line.level.value:setText(season.level)
        -- how long the road was is not known of a season whose file is gone
        line.progress:setVisible(season.levels > 0)
        line.progress:setValue(season.level, 0, math.max(season.levels, 1))
        line.progress.label:setText(tr('Level %d of %d', season.level, season.levels))
        if season.levels > 0 and season.level >= season.levels then
            line.progress:setFillSource('/images/bars/progressbar-green-large')
        end
    end
    local lines = math.min(math.max(#past, 1), MOST_LINES)
    dialog:setHeight(TOP + lines * (HISTORY_LINE + 4) - 4 + BOTTOM)
end
