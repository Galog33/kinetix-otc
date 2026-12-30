-- window, tabs and life cycle

local TABS = {
    { id = 'list', title = 'For Sale', icon = '/game_cyclopedia/images/tabs/icon-cyclopedia-characterinfo',
        tooltip = 'Characters that are on sale now.' },
    { id = 'history', title = 'History', icon = '/game_forge/images/tabs/icon-history',
        tooltip = 'Auctions of the last 30 days.' },
    { id = 'bids', title = 'My Bids', icon = '/game_guild/images/tab-bank',
        tooltip = 'Auctions you have bid for.' },
    { id = 'mine', title = 'My Auctions', icon = '/game_social/images/icon-friends-friendlist',
        tooltip = 'Characters you are selling or have sold in the last 30 days.' },
    { id = 'watched', title = 'Watched', icon = '/game_taskboard/assets/images/icon-weeklytasks',
        tooltip = 'Auctions you marked with a star, here or on the website.' },
}

-- why the server did not answer; what is about bids and stars is in bidding.lua
local PROBLEMS = {
    disabled = 'The Char Bazaar is not available on this game world.',
    unavailable = 'The Char Bazaar is not available on this game world.',
    closed = 'This auction is over.',
    later = 'The Char Bazaar does not answer. Try again in a moment.',
}
local WATCHED_PROBLEM = 'Watching auctions is not available on this game world.'

local REFRESH_TIME = 30000 -- bids of others

local window, button
local tabs = {} -- by id: what each shows
local details -- of the character that is looked at, over the tab it came from
local currentTab
local clockEvent, refreshEvent

function isBazaarWindowOpen()
    return window ~= nil and window:isVisible()
end

-- why a view was not answered; without a key there is no problem any more
function setBazaarProblem(verb, key)
    if window then
        local text = verb == 'watched' and key == 'unavailable' and WATCHED_PROBLEM or PROBLEMS[key] or PROBLEMS.later
        window.problem:setText(key and tr(text) or '')
        window.problem:setVisible(key ~= nil)
    end
end

local function closeDetails()
    details:close()
    tabs[currentTab].panel:show()
    window.backButton:hide()
    setBazaarProblem()
end

-- from the button of a card
function openBazaarDetails(sale)
    tabs[currentTab].panel:hide()
    window.backButton:show()
    details:open(sale)
end

-- something was done with an auction: what is on the screen shows it at once
function refreshBazaarSale(id)
    if not isBazaarWindowOpen() then
        return
    end
    if details:isOpen() then
        askBazaarSale(id, function(sale)
            if details and details:isOpen() and details.sale.id == id then
                details:setSale(sale)
            end
        end)
    else
        askBazaar(tabs[currentTab])
    end
end

function updateBazaarStars()
    if not window then
        return
    end
    for _, tab in pairs(tabs) do
        tab:updateStars()
    end
    details:updateStars()
    if currentTab == 'watched' and not details:isOpen() then
        askBazaar(tabs.watched)
    end
end

local function goBack()
    if details:isOpen() then
        closeDetails()
        -- bids of others came meanwhile
        askBazaar(tabs[currentTab])
    else
        hide()
    end
end

local function selectTab(id)
    closeDetails()
    currentTab = id
    window.tabBar:setActiveTab(id)
    for name, tab in pairs(tabs) do
        tab.panel:setVisible(name == id)
    end
    askBazaar(tabs[id])
end

local function createWindow()
    window = g_ui.createWidget('BazaarWindow', rootWidget)
    window:hide()
    window.onEscape = goBack
    window.backButton.onClick = goBack
    window.closeButton.onClick = hide
    -- the official window; this one is behind it and comes back after it
    window.sellButton.onClick = function() modules.game_charactertrade.show() end
    for _, tab in ipairs(TABS) do
        window.tabBar:addTab(tab.id, tr(tab.title), tab.icon, {
            tooltip = tr(tab.title) .. '\n' .. tr(tab.tooltip),
            onSelect = function() selectTab(tab.id) end,
        })
        local hasFilters = tab.id == 'list' or tab.id == 'history'
        local panel = g_ui.createWidget(hasFilters and 'BazaarListTab' or 'BazaarShelfTab', window.content)
        panel:setId(tab.id)
        panel:hide()
        tabs[tab.id] = (hasFilters and BazaarList or BazaarShelf).new(panel, tab.id, askBazaar)
    end
    local panel = g_ui.createWidget('BazaarDetailsPanel', window.content)
    panel:setId('details')
    details = BazaarDetails.new(panel, askBazaar)
    currentTab = TABS[1].id
end

local function stopClocks()
    for _, event in pairs({ clockEvent, refreshEvent }) do
        removeEvent(event)
    end
    clockEvent, refreshEvent = nil, nil
end

local function startClocks()
    stopClocks()
    clockEvent = cycleEvent(function()
        tabs[currentTab]:updateTimes()
        details:updateTimes()
    end, 1000)
    refreshEvent = cycleEvent(function()
        -- what is over does not change
        if currentTab ~= 'history' and not details:isOpen() and not isBazaarBusy() then
            askBazaar(tabs[currentTab])
        end
    end, REFRESH_TIME)
end

function show()
    if not g_game.isOnline() or not isBazaarEnabled() then
        return
    end
    if not window then
        createWindow()
    end
    window:show()
    window:raise()
    window:focus()
    if button then
        button:setOn(true)
    end
    startClocks()
    selectTab(currentTab)
    askBazaarStars()
end

function hide()
    stopClocks()
    forgetBazaarViews()
    closeBazaarDialogs()
    if window then
        window:hide()
    end
    if button then
        button:setOn(false)
    end
end

function toggle()
    if window and UIDialogStack.bringToFront(window) then
        return
    end
    if isBazaarWindowOpen() then
        hide()
    else
        show()
    end
end

function destroyBazaarWindow()
    hide()
    forgetBazaarRequests()
    forgetBazaarStars()
    if window then
        window:destroy()
        window = nil
    end
    tabs, details, currentTab = {}, nil, nil
    if button then
        button:destroy()
        button = nil
    end
end

-- The rules come right after the login. Without them, or with the window switched off, there is no button.
function onBazaarRules()
    destroyBazaarWindow()
    if isBazaarEnabled() then
        button = modules.game_mainpanel.addToggleButton('bazaarButton', tr('Open Char Bazaar'),
            '/images/options/button_empty', toggle, false)
        g_ui.createWidget('BazaarButtonIcon', button)
        button:setOn(false)
    end
end
