-- window, tabs and life cycle

local TABS = {
    { id = 'missions', title = 'Missions', icon = '/game_taskboard/assets/images/icon-weeklytasks',
        tooltip = 'What to do for the points of the battle pass.' },
    { id = 'road', title = 'Prizes', icon = '/images/game/depot/icon-marketchest',
        tooltip = 'The road with a prize at each level.' },
    { id = 'shop', title = 'Pass Shop', icon = '/game_taskboard/assets/images/icon-huntingtaskshop',
        tooltip = 'What the points beyond the last level buy.' },
}

local REFRESH_TIME = 10000 -- what one does meanwhile
local MESSAGE_TIME = 5000

local window
local panels = {}
local refreshEvent, messageEvent

local function isOpen()
    return window ~= nil and window:isVisible()
end

local function selectTab(id)
    window.tabBar:setActiveTab(id)
    for name, panel in pairs(panels) do
        panel:setVisible(name == id)
    end
    showPass()
end

local function stopClocks()
    removeEvent(refreshEvent)
    removeEvent(messageEvent)
    refreshEvent, messageEvent = nil, nil
end

local function refresh()
    refreshEvent = nil
    if isOpen() then
        askPass('look')
        refreshEvent = scheduleEvent(refresh, REFRESH_TIME)
    end
end

function tellPass(text, isGood)
    if not window then
        return
    end
    removeEvent(messageEvent)
    window.positive:setVisible(isGood)
    window.negative:setVisible(not isGood)
    window[isGood and 'positive' or 'negative']:setText(text)
    messageEvent = scheduleEvent(function()
        messageEvent = nil
        window.positive:hide()
        window.negative:hide()
    end, MESSAGE_TIME)
end

-- levels are a product of the store too, sold near the end of the season
function openLevelOffer()
    local levels = PassState.state and PassState.state.levels
    if levels then
        modules.game_store.openOffer(levels.number, levels.name)
    end
end

-- the premium pass is a product of the store, with its receipt there
function openPremiumOffer()
    local offer = PassState.state and PassState.state.offer
    if offer then
        modules.game_store.openOffer(offer.number, offer.name)
    end
end

function showPass()
    if not window then
        return
    end
    local state = PassState.state
    local season = state and state.season
    window.content:setVisible(season ~= nil)
    window.purse:setVisible(season ~= nil)
    window.purse:setText(comma_value(state and state.purse and state.purse.points or 0))
    window.empty:setVisible(state ~= nil and not season)
    window.empty:setText(tr('There is no battle pass right now.'))
    local isPremium = season and state.road.premium
    window.premiumButton:setVisible(season ~= nil and (isPremium or state.offer ~= nil))
    window.premiumButton:setEnabled(not isPremium)
    window.premiumButton:setText(isPremium and tr('Premium Active') or tr('Get the Premium'))
    window.premiumButton:setTooltip(tr('It opens the chests below the road and gives one more mission each day.\nThose of the levels you already reached are yours too.'))
    if not season then
        return
    end
    -- only what is on the screen is drawn
    if panels.missions:isExplicitlyVisible() then
        PassMissions.show(state)
    elseif panels.road:isExplicitlyVisible() then
        PassRoad.show(state, PassState.prizes)
    else
        PassShop.show(state, PassState.shop)
    end
    if PassState.prizes then
        local ready = countReadyChests(state, PassState.prizes)
        window.tabBar:getTab('road'):setCaption(ready > 0 and tr('Prizes (%d)', ready) or tr('Prizes'))
    end
end

local function create()
    window = g_ui.createWidget('PassWindow', rootWidget)
    window:hide()
    window.onEscape = hide
    window.closeButton.onClick = hide
    window.premiumButton.onClick = openPremiumOffer
    panels = { missions = PassMissions.create(window.content), road = PassRoad.create(window.content),
        shop = PassShop.create(window.content) }
    for id, panel in pairs(panels) do
        panel:setId(id)
    end
    for _, tab in ipairs(TABS) do
        window.tabBar:addTab(tab.id, tr(tab.title), tab.icon, {
            tooltip = tr(tab.tooltip),
            onSelect = function() selectTab(tab.id) end,
        })
    end
end

function show()
    if not PassState.enabled then
        return
    end
    if not window then
        create()
        selectTab(TABS[1].id)
    end
    window:show()
    UIDialogStack.bringToFront(window)
    askPass('open')
    stopClocks()
    refreshEvent = scheduleEvent(refresh, REFRESH_TIME)
    updatePassButton()
end

function hide()
    if window then
        closePassDialogs()
        stopClocks()
        window:hide()
        updatePassButton()
    end
end

function toggle()
    if isOpen() then
        hide()
    else
        show()
    end
end

function isPassWindowOpen()
    return isOpen()
end

function destroyPassWindow()
    closePassDialogs()
    stopClocks()
    PassMissions.destroy()
    PassRoad.destroy()
    PassShop.destroy()
    if window then
        window:destroy()
        window = nil
    end
    panels = {}
end
