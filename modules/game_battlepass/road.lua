-- the tab of the prizes: a road with a stop for each level, the free chests above it and the premium ones below

PassRoad = {}

local STEP = 128 -- between two levels
local START = 160 -- the part before the first
local PIECE = 1280 -- of the picture that goes on
local HEIGHT = 352
local CHEST_FREE, CHEST_PREMIUM, CHEST_OPEN = 2480, 29436, 32601
local PLATE_FREE, PLATE_PREMIUM = 120, 267 -- where those above the road end and those below it begin
local WALK_TIME = 500 -- of a step, while the creature walks along the road
local LONGEST_WALK = 3000

local tab, walker
local chests = {} -- by chestKey
local stops, ways = {}, {}
local shownPrizes, shownSeason
local walkedTo -- the level at which the creature stands
local walk -- { from, to, start, time, event }

-- the picture of the road and its beginning; a season without its own has those of the first
function roadImages(season)
    local path = '/game_battlepass/images/roads/'
    if not g_resources.fileExists('/modules' .. path .. season .. '.png') then
        season = 1
    end
    return path .. season, path .. season .. '-start'
end

function showPlayer(creature)
    local player = g_game.getLocalPlayer()
    if player then
        local outfit = player:getOutfit()
        outfit.mount = 0
        creature:setOutfit(outfit)
        creature:setDirection(South)
    end
end

function showRoadProgress(level, bar, road)
    level.value:setText(road.level)
    if road.level >= road.levels then
        bar:setValue(1, 0, 1)
        bar.label:setText(tr('Complete'))
    else
        local points = road.points - road.level * road.levelPoints
        bar:setValue(points, 0, road.levelPoints)
        bar.label:setText(tr('%d / %d points', points, road.levelPoints))
    end
    bar:setTooltip(tr('%s points in this season. Each level takes %d.', comma_value(road.points), road.levelPoints))
end

-- 'taken', 'ready', 'premium' (reached, but not of who has no premium pass) or 'far'
function chestState(state, prize)
    if state.taken[chestKey(prize.level, prize.premium)] then
        return 'taken'
    elseif prize.level > state.road.level then
        return 'far'
    end
    return prize.premium and not state.road.premium and 'premium' or 'ready'
end

function countReadyChests(state, prizes)
    local count = 0
    for _, prize in ipairs(prizes) do
        count = count + (chestState(state, prize) == 'ready' and 1 or 0)
    end
    return count
end

local function placeOf(level)
    return level == 0 and START / 2 or START + (level - 1) * STEP + 80
end

-- ---------------------------------------------------------------- the creature

local function placeWalker(level)
    walker:setMarginLeft(math.floor(placeOf(0) + 0.5))
    local whole = math.floor(level)
    local from, to = placeOf(whole), placeOf(whole + 1)
    walker:setMarginLeft(math.floor(from + (to - from) * (level - whole) - walker:getWidth() / 2))
end

local function endWalk()
    if walk then
        removeEvent(walk.event)
        walk = nil
    end
end

local function setWalking(time)
    local creature = walker:getCreature()
    if creature and creature.setStaticWalking then
        creature:setStaticWalking(time)
    end
end

local function stand(level)
    endWalk()
    walkedTo = level
    walker:setDirection(South)
    setWalking(0)
    placeWalker(level)
end

local function stepWalk()
    local part = math.min(1, (g_clock.millis() - walk.start) / walk.time)
    placeWalker(walk.from + (walk.to - walk.from) * part)
    if part == 1 then
        stand(walk.to)
    else
        walk.event = scheduleEvent(stepWalk, 20)
    end
end

local function walkTo(level)
    if walkedTo == nil or level < walkedTo or not tab:isVisible() then
        return stand(level)
    elseif walk and walk.to == level or level == walkedTo then
        return
    end
    endWalk()
    walk = { from = walkedTo, to = level, start = g_clock.millis(),
        time = math.min(LONGEST_WALK, (level - walkedTo) * STEP / 32 * WALK_TIME) }
    walker:setDirection(East)
    setWalking(WALK_TIME)
    stepWalk()
end

-- ---------------------------------------------------------------- the view

function PassRoad.goTo(level)
    local bar = tab.viewScrollBar
    bar:setValue(math.max(bar:getMinimum(), math.min(bar:getMaximum(), placeOf(level) - tab.view:getWidth() / 2)))
end

-- down and right go on along the road; the common area does it the other way round
local function onWheel(view, _, wheel)
    local bar = tab.viewScrollBar
    if wheel == MouseWheelUp then
        bar:decrement()
    else
        bar:increment()
    end
    return true
end

local function onDrag(view)
    view.onDragEnter = function(self, position)
        self.dragFrom = { x = position.x, value = tab.viewScrollBar:getValue() }
        return true
    end
    view.onDragMove = function(self, position)
        tab.viewScrollBar:setValue(self.dragFrom.value - (position.x - self.dragFrom.x))
        return true
    end
end

local function onChest(chest)
    local state = PassState.state
    local kind = chestState(state, chest.prize)
    if kind == 'ready' then
        askPass('collect', chest.prize.level, chest.prize.premium)
    else
        showPrize(chest.prize, kind)
    end
end

local STATES = {
    taken = 'You already have it.',
    ready = 'Click to open the chest.',
    premium = 'It needs the Premium Battle Pass.',
}

function chestStateText(kind, level)
    return STATES[kind] and tr(STATES[kind]) or tr('Reach level %d to open it.', level)
end

local function showChest(chest, state)
    local prize = chest.prize
    local kind = chestState(state, prize)
    chest.item:setItemId(kind == 'taken' and CHEST_OPEN or prize.premium and CHEST_PREMIUM or CHEST_FREE)
    chest.item:setOpacity(kind == 'far' and 0.7 or 1)
    chest.padlock:setVisible(prize.premium and not state.road.premium)
    chest.glow:setVisible(kind == 'ready')
    chest.plate.glow:setVisible(kind == 'ready')
    chest.plate.check:setVisible(kind == 'taken')
    fadePlate(chest.plate, kind == 'taken' and 0.35 or 1)
    local tip = tr('Level %d', prize.level) .. ' - ' .. (prize.premium and tr('Premium') or tr('Free')) .. '\n' ..
        prizeName(prize) .. '\n' .. prizeNote(prize) .. '\n\n' .. chestStateText(kind, prize.level)
    if chest.tip ~= tip then
        chest.tip = tip
        chest:setTooltip(tip)
        chest.plate:setTooltip(tip)
    end
end

local function addChest(stop, prize)
    local isGreat = isGreatPrize(prize)
    local chest = g_ui.createWidget('PassChest', stop)
    chest:addAnchor(AnchorTop, 'parent', AnchorTop)
    chest:addAnchor(AnchorHorizontalCenter, 'parent', AnchorHorizontalCenter)
    chest:setMarginTop(prize.premium and 218 or 118)
    local plate = g_ui.createWidget('PassPlate', stop)
    plate:setOn(isGreat)
    plate:addAnchor(AnchorTop, 'parent', AnchorTop)
    plate:addAnchor(AnchorHorizontalCenter, 'parent', AnchorHorizontalCenter)
    plate:setMarginTop(prize.premium and PLATE_PREMIUM or PLATE_FREE - (isGreat and 80 or 50))
    showPlate(plate, prize)
    chest.prize, chest.plate = prize, plate
    chest.onClick = onChest
    plate.onClick = function() onChest(chest) end
    chests[chestKey(prize.level, prize.premium)] = chest
end

local function build(state, prizes)
    endWalk()
    walkedTo = nil
    chests, stops, ways = {}, {}, {}
    local view = tab.view
    view:destroyChildren()
    local road, start = roadImages(state.season.number)
    local levels = state.road.levels
    local length = START + levels * STEP
    local function picture(source, left, width)
        local widget = g_ui.createWidget('UIWidget', view)
        widget:setPhantom(true)
        widget:addAnchor(AnchorTop, 'parent', AnchorTop)
        widget:addAnchor(AnchorLeft, 'parent', AnchorLeft)
        widget:setMarginLeft(left)
        widget:setSize({ width = width, height = HEIGHT })
        widget:setImageSource(source)
        widget:setImageClip({ x = 0, y = 0, width = width, height = HEIGHT })
    end
    picture(start, 0, START)
    for left = START, length - 1, PIECE do
        picture(road, left, math.min(PIECE, length - left))
    end
    for level = 1, levels do
        local way = g_ui.createWidget('PassWay', view)
        way:addAnchor(AnchorTop, 'parent', AnchorTop)
        way:addAnchor(AnchorLeft, 'parent', AnchorLeft)
        way:setMarginTop(188)
        way:setMarginLeft(placeOf(level - 1))
        way:setWidth(placeOf(level) - placeOf(level - 1))
        ways[level] = way
    end
    for level = 1, levels do
        local stop = g_ui.createWidget('PassStop', view)
        stop:setMarginLeft(placeOf(level) - STEP / 2)
        -- the last one must not make the road longer than its picture
        stop:setWidth(math.min(STEP, 2 * (length - placeOf(level))))
        stop:setMarginLeft(placeOf(level) - stop:getWidth() / 2)
        stop.mark:setText(level)
        stops[level] = stop
    end
    for _, prize in ipairs(prizes) do
        if stops[prize.level] then
            addChest(stops[prize.level], prize)
        end
    end
    walker = g_ui.createWidget('UICreature', view)
    walker:setPhantom(true)
    walker:setSize({ width = 64, height = 64 })
    walker:addAnchor(AnchorTop, 'parent', AnchorTop)
    walker:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    walker:setMarginTop(134)
    showPlayer(walker)
end

-- the looks of the season, to see what one plays for, and before them the next chest that one can open
local function showGreat(state, prizes)
    local road = state.road
    local list = {}
    for _, prize in ipairs(prizes) do
        if prize.level > road.level and (not prize.premium or road.premium) and
            (not list[1] or prize.level < list[1].level) then
            list[1] = prize
        end
    end
    local nextOne = list[1]
    for _, prize in ipairs(prizes) do
        if isGreatPrize(prize) and prize ~= nextOne and #list < 4 then
            list[#list + 1] = prize
        end
    end
    local room = tab.great:getWidth() - 6 * (#list - 1)
    for i, card in ipairs(passChildren(tab.great, 'PassGreatPrize', #list)) do
        local prize = list[i]
        card:setWidth(math.floor(room / #list) + (i <= room % #list and 1 or 0))
        if card.prize ~= prize then
            card.prize = prize
            showPlate(card.plate, prize)
            card.name:setText(prizeName(prize))
            card:setTooltip(prizeName(prize) .. '\n' .. prizeNote(prize) .. '\n\n' .. tr('Shows it on the road.'))
        end
        local kind = chestState(state, prize)
        card.level:setText((prize == nextOne and tr('Next chest') or prize.premium and tr('Premium') or tr('Free')) ..
            ' - ' .. tr('Level %d', prize.level))
        card.plate.check:setVisible(kind == 'taken')
        fadePlate(card.plate, kind == 'taken' and 0.35 or 1)
        if prize == nextOne then
            local from = (prize.level - 1) * road.levelPoints
            card.progress:setValue(math.max(0, road.points - from), 0, road.levelPoints)
            card.progress.label:setText(tr('%s points to go', comma_value(prize.level * road.levelPoints - road.points)))
        else
            card.progress:setValue(math.min(road.level, prize.level), 0, prize.level)
            card.progress.label:setText(kind == 'taken' and tr('Collected') or kind == 'ready' and tr('Ready') or
                kind == 'premium' and tr('Needs the Premium') or tr('Level %d of %d', road.level, prize.level))
        end
        card.progress:setFillSource('/images/bars/progressbar-' ..
            ((kind == 'taken' or kind == 'ready') and 'green' or 'orange') .. '-large')
        card.onClick = function() PassRoad.goTo(prize.level) end
    end
end

-- a level for Tibia Coins; the server that sells none does not tell of them
local function showLevelSale(state)
    local levels, button = state.levels, tab.buyLevel
    button:setVisible(levels ~= nil)
    if not levels then
        return
    end
    local isOver = state.road.level >= state.road.levels
    button:setEnabled(levels.left == 0 and not isOver)
    button:setTooltip(isOver and tr('You are at the end of the road.') or
        levels.left > 0 and tr('Levels are sold near the end of the season: in %s.', passTime(levels.left)) or
        tr('Opens the Store, where the next levels are sold for Tibia Coins.'))
end

function PassRoad.create(panel)
    tab = g_ui.createWidget('PassRoadTab', panel)
    shownPrizes, shownSeason = nil, nil
    tab.view.onMouseWheel = onWheel
    onDrag(tab.view)
    tab.here.onClick = function() PassRoad.goTo(PassState.state.road.level) end
    tab.buyLevel.onClick = openLevelOffer
    tab.collectAll.onClick = function() askPass('collect-all') end
    return tab
end

function PassRoad.show(state, prizes)
    if not tab or not state or not state.season or not prizes then
        return
    end
    local isNew = shownPrizes ~= prizes or shownSeason ~= state.season.number
    if isNew then
        shownPrizes, shownSeason = prizes, state.season.number
        build(state, prizes)
    end
    showRoadProgress(tab.level, tab.points, state.road)
    for _, chest in pairs(chests) do
        showChest(chest, state)
    end
    for level, stop in ipairs(stops) do
        stop.mark:setOn(level <= state.road.level)
        ways[level]:setOn(level <= state.road.level)
    end
    showGreat(state, prizes)
    walkTo(state.road.level)
    showLevelSale(state)
    local ready = countReadyChests(state, prizes)
    tab.collectAll:setText(ready > 0 and tr('Collect All (%d)', ready) or tr('Collect All'))
    tab.collectAll:setEnabled(ready > 0)
    if isNew then
        -- how far the bar goes is only known once the road was laid out
        addEvent(function()
            if tab then
                PassRoad.goTo(PassState.state and PassState.state.road and PassState.state.road.level or 0)
            end
        end)
    end
end

function PassRoad.destroy()
    endWalk()
    tab, walker = nil, nil
    chests, stops, ways = {}, {}, {}
    shownPrizes, shownSeason, walkedTo = nil, nil, nil
end
