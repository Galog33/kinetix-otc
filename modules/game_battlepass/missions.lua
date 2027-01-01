-- the tab of the missions: those of the day at the left, those of the week that is looked at

PassMissions = {}

local tab
local shownWeek -- none: the one of now

local function exchangeTip(exchange)
    if exchange.left == 0 then
        return tr('You cannot exchange more missions today.')
    end
    return exchange.price == 0 and tr('Another mission in its place. This exchange is free.') or
        tr('Another mission in its place, for %s gold.', comma_value(exchange.price))
end

-- what is locked stays readable, but steps back
local function fade(card, isLocked)
    card.points:setOpacity(isLocked and 0.6 or 1)
    card.coin:setOpacity(isLocked and 0.6 or 1)
    card.padlock:setVisible(isLocked)
    card.name:setOpacity(isLocked and 0.6 or 1)
    card.progress:setOpacity(isLocked and 0.6 or 1)
    if card.medal then
        card.medal:setOpacity(isLocked and 0.4 or 1)
    end
end

local function showMission(card, mission, state)
    local rank = state.ranks[mission.rank]
    card.mission = mission
    showPassPicture(card.picture, missionLook(mission))
    card.points:setText(tr('%d points', rank and rank.points or 0))
    card.name:setText(trServer(mission.name))
    card.goal:setText(missionText(mission))
    card.progress:setValue(mission.done and 1 or mission.current, 0, mission.done and 1 or math.max(mission.amount, 1))
    card.progress.label:setText(mission.done and tr('Finished') or
        comma_value(mission.current) .. ' / ' .. comma_value(mission.amount))
    card.progress:setTooltip(not mission.done and
        tr('%d%% done', math.floor(mission.current * 100 / math.max(mission.amount, 1))) or '')
    card.check:setVisible(mission.done)
    card.exchange:setVisible(not mission.done)
    card.exchange:setEnabled(state.exchange.left > 0)
    card.exchange:setTooltip(exchangeTip(state.exchange))
    card.exchange.onClick = function() confirmExchange(card.mission, PassState.state.exchange.price) end
    fade(card, false)
end

-- one that is not there yet: nobody knows which it will be
local function showLocked(card, points, text)
    card.mission = nil
    showPassPicture(card.picture, {})
    card.points:setText(tr('%d points', points))
    card.name:setText(tr('Locked mission'))
    card.goal:setText(text)
    card.progress:setValue(0, 0, 1)
    card.progress.label:setText('? / ?')
    card.progress:setTooltip('')
    card.check:hide()
    card.exchange:hide()
    fade(card, true)
end

local function missionsOf(state, week)
    local list = {}
    for _, mission in ipairs(state.missions) do
        if mission.week == week then
            list[#list + 1] = mission
        end
    end
    return list
end

local function showDaily(state)
    local missions, rank = missionsOf(state, 0), state.ranks.daily
    if not rank then
        return
    end
    local count = math.max(rank.count + rank.premiumCount, #missions)
    for i, card in ipairs(passChildren(tab.daily.list, 'PassDailyCard', count)) do
        local mission = missions[i]
        if mission then
            showMission(card, mission, state)
        else
            showLocked(card, rank.points, state.road.premium and '' or tr('One more each day with the Premium Battle Pass.'))
        end
    end
    tab.daily.time:setValue(86400 - state.season.dayLeft, 0, 86400)
    tab.daily.time.label:setText(tr('New ones in %s', passTime(state.season.dayLeft)))
    tab.daily.time:setTooltip(tr('Those of today are lost when the new ones come.'))
end

local function doneIn(missions)
    local done = 0
    for _, mission in ipairs(missions) do
        done = done + (mission.done and 1 or 0)
    end
    return done
end

local function countOfWeek(state)
    local count, points = 0, 0
    for _, name in ipairs(WeekRanks) do
        local rank = state.ranks[name]
        if rank then
            count, points = count + rank.count, points + rank.count * rank.points
        end
    end
    return count, points
end

local function showWeeks(state)
    local weeks, count = state.season.weeks, countOfWeek(state)
    -- they fill the whole row, whatever their number: what does not divide goes to the first ones
    local room = tab.weeks:getWidth() - 4 * (weeks - 1)
    local width = math.floor(room / math.max(weeks, 1))
    for week, button in ipairs(passChildren(tab.weeks, 'PassWeekButton', weeks)) do
        local isLocked = week > state.season.week
        local done = doneIn(missionsOf(state, week))
        local isDone = not isLocked and done >= count
        button:setWidth(width + (week <= room - width * weeks and 1 or 0))
        button:setText((isLocked or isDone) and tr('Week %d', week) or
            string.format('%s  %d/%d', tr('Week %d', week), done, count))
        button.mark:setImageSource(isLocked and '/images/icons/icon-lock-grey' or isDone and '/images/icons/icon-yes' or '')
        button.mark:setOpacity(isLocked and 0.7 or 1)
        button:setOn(isLocked)
        button:setChecked(week == shownWeek)
        button:setTooltip(isLocked and tr('It begins in %s.', passTime(PassMissions.timeUntil(state, week))) or
            tr('%d of %d missions finished.', done, count) .. '\n' .. tr('Its missions stay open until the season ends.'))
        button.onClick = function()
            shownWeek = week
            PassMissions.show(PassState.state)
        end
    end
end

-- until a week begins; the day of now ends first
function PassMissions.timeUntil(state, week)
    return math.max(0, state.season.left - (state.season.weeks - week + 1) * 7 * 86400)
end

-- the last card: what the whole week has and how much of it is done
local function showSummary(card, state, missions, isLocked, wait)
    local count, points = countOfWeek(state)
    local got = 0
    card:setText(tr('Week %d', shownWeek))
    local names = {}
    for _, name in ipairs(WeekRanks) do
        if state.ranks[name] and state.ranks[name].count > 0 then
            names[#names + 1] = name
        end
    end
    for i, widget in ipairs(passChildren(card.ranks, 'PassRankCount', #names)) do
        local rank, look = state.ranks[names[i]], PassRanks[names[i]]
        local ofRank = {}
        for _, mission in ipairs(missions) do
            if mission.rank == names[i] then
                ofRank[#ofRank + 1] = mission
            end
        end
        local done = doneIn(ofRank)
        got = got + done * rank.points
        widget:setWidth(math.floor(card.ranks:getWidth() / #names))
        widget.medal:setImageSource(look.medal)
        widget.medal:setOpacity(isLocked and 0.4 or 1)
        widget.count:setText(done .. ' / ' .. rank.count)
        widget:setTooltip(tr(look.title) .. '\n' .. tr('%d points for each mission.', rank.points))
    end
    card.points:setText(tr('%s of %s points', comma_value(got), comma_value(points)))
    card.progress:setValue(got, 0, math.max(points, 1))
    card.progress.label:setText(tr('%d of %d missions', doneIn(missions), count))
    card.text:setText(isLocked and wait or shownWeek < state.season.week and tr('Open until the season ends.') or
        shownWeek < state.season.weeks and tr('The next missions come in %s.',
            passTime(PassMissions.timeUntil(state, shownWeek + 1))) or tr('This is the last week.'))
end

local function showWeek(state)
    local missions = missionsOf(state, shownWeek)
    local isLocked = shownWeek > state.season.week
    local ranks = {}
    for _, name in ipairs(WeekRanks) do
        for _ = 1, state.ranks[name] and state.ranks[name].count or 0 do
            ranks[#ranks + 1] = name
        end
    end
    local wait = tr('It begins in %s.', passTime(PassMissions.timeUntil(state, shownWeek)))
    local count = isLocked and #ranks or #missions
    local summary = tab.cards.summary
    if not summary or tab.cards:getChildCount() ~= count + 1 then
        tab.cards:destroyChildren()
        for _ = 1, count do
            g_ui.createWidget('PassMissionCard', tab.cards)
        end
        summary = g_ui.createWidget('PassWeekCard', tab.cards)
        tab.cards.summary = summary
    end
    for i, card in ipairs(tab.cards:getChildren()) do
        if i > count then
            break
        end
        local mission = missions[i]
        local rank = not isLocked and mission.rank or ranks[i]
        local look = PassRanks[rank]
        card:setText(tr(look and look.title or rank))
        card.medal:setImageSource(look and look.medal or '')
        card.medal:setTooltip(tr('%d points for each mission.', state.ranks[rank] and state.ranks[rank].points or 0))
        if isLocked then
            showLocked(card, state.ranks[rank].points, wait)
        else
            showMission(card, mission, state)
        end
        -- the bar takes the place of the button that is not there
        card.progress:setMarginRight(card.exchange:isExplicitlyVisible() and 91 or 9)
    end
    showSummary(summary, state, missions, isLocked, wait)
end

function PassMissions.create(panel)
    tab = g_ui.createWidget('PassMissionsTab', panel)
    shownWeek = nil
    tab.season.history.onClick = function() showPassHistory(PassState.state.past) end
    return tab
end

function PassMissions.show(state)
    if not tab or not state or not state.season then
        return
    end
    local season, road = state.season, state.road
    shownWeek = shownWeek and shownWeek <= season.weeks and shownWeek or season.week
    tab.season.view.road:setImageSource((roadImages(season.number)))
    showPlayer(tab.season.view.creature)
    tab.season.shade.name:setText(trServer(season.name))
    tab.season.shade.week:setText(tr('Season %d', season.number) .. ' - ' ..
        tr('Week %d of %d', season.week, season.weeks))
    tab.season.history:setVisible(#state.past > 0)
    showRoadProgress(tab.progress.level, tab.progress.points, road)
    local whole = season.weeks * 7 * 86400
    tab.progress['end']:setValue(whole - season.left, 0, whole)
    tab.progress['end'].label:setText(passTime(season.left))
    tab.progress['end']:setTooltip(tr('A season has %d weeks.', season.weeks))
    showDaily(state)
    showWeeks(state)
    showWeek(state)
end

function PassMissions.destroy()
    tab = nil
    shownWeek = nil
end
