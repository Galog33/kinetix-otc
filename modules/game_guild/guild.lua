-- window, tabs and life cycle of the guild window

Tabs = {} -- filled by the tab_*.lua files: Tabs.name = { create(panel), ask(), update(answer, what), fields }

local GuestTabs = {
    { id = 'home', title = 'My Guild', icon = '/game_social/images/icon-friends-invites' },
    { id = 'search', title = 'Guilds', icon = '/game_social/images/icon-friends-accountsearch' },
    { id = 'found', title = 'Found a Guild', icon = '/game_social/images/icon-createpartygroup' },
}
local MemberTabs = {
    { id = 'overview', title = 'My Guild', icon = '/game_social/images/icon-friends-badges' },
    { id = 'members', title = 'Members', icon = '/game_social/images/icon-friends-friendlist' },
    { id = 'candidates', title = 'Candidates', tooltip = 'Invitations and Applications',
        icon = '/game_social/images/icon-friends-invites' },
    { id = 'ranks', title = 'Ranks', icon = '/images/game/outfitmemorial/icon-crownsetoutfit' },
    { id = 'bank', title = 'Bank and Log', icon = '/images/game/depot/icon-marketchest' },
    { id = 'wars', title = 'Guild Wars', icon = '/game_bossdifficulty/images/bds_start_fight_icon_enabled' },
    { id = 'search', title = 'Guilds', icon = '/game_social/images/icon-friends-accountsearch' },
    { id = 'settings', title = 'Settings', icon = '/game_social/images/icon-friends-configuration' },
}

local MESSAGE_TIME = 8000
local NOTICE_ICON = '/images/icons/icon-exclamationmark'

local window
local button
local panels = {}
local currentTab
local shownAs -- 'guest' or 'member', once the first answer came
local isStale = false -- the lists are from before the window was closed
local messageEvent

local function barTabs(member)
    return member and MemberTabs or GuestTabs
end

local function hasTab(id, member)
    for _, tab in ipairs(barTabs(member)) do
        if tab.id == id then
            return not (id == 'wars' and guildRule('wars') ~= 1)
        end
    end
    return false
end

function isGuildWindowOpen()
    return window ~= nil and window:isVisible()
end

function isGuildEnabled()
    return guildState.rules ~= nil and guildState.rules.enabled == 1
end

function guildPanel(id)
    return panels[id]
end

-- a line at the bottom of the window: 'positive' or 'error'
function showGuildMessage(text, kind)
    if not window then
        return
    end
    removeEvent(messageEvent)
    window.positive:setVisible(kind == 'positive')
    window.negative:setVisible(kind == 'error')
    local label = kind == 'positive' and window.positive or window.negative
    elideLabelText(label, text)
    label:setTooltip(text)
    messageEvent = scheduleEvent(function()
        messageEvent = nil
        if window then
            window.positive:hide()
            window.negative:hide()
        end
    end, MESSAGE_TIME)
end

function onGuildProblem(verb, key)
    showGuildMessage(tr(GuildProblems[key] or 'This is not possible at the moment. Try again later.'), 'error')
end

function onGuildDone(verb)
    if GuildSuccess[verb] then
        showGuildMessage(tr(GuildSuccess[verb]), 'positive')
    end
    if window and Tabs.found.done and verb == 'found' then
        Tabs.found.done()
    end
end

function refreshCurrentTab()
    local tab = currentTab and Tabs[currentTab]
    if tab and tab.ask then
        tab.ask()
    end
end

-- an answer for a tab: kept out if the window went away meanwhile
function updateTab(id, answer, what)
    if window and panels[id] then
        Tabs[id].update(answer, what)
    end
end

-- whether something on the screen is about one of these guilds
function tabShowsGuilds(guilds)
    if currentTab == 'search' then
        return true
    end
    local own = ownGuild()
    return own ~= nil and guilds[own.id] == true
end

local function hideMessage()
    window.positive:hide()
    window.negative:hide()
end

function selectGuildTab(id)
    if not hasTab(id, ownGuild() ~= nil) then
        id = barTabs(ownGuild() ~= nil)[1].id
    end
    if currentTab ~= id then
        hideMessage()
    end
    currentTab = id
    local bar = ownGuild() and window.memberBar or window.guestBar
    bar:setActiveTab(id)
    for name, panel in pairs(panels) do
        panel:setVisible(name == id)
    end
    updateTab(id)
    refreshCurrentTab()
end

local function createBar(bar, tabs)
    for _, tab in ipairs(tabs) do
        bar:addTab(tab.id, tr(tab.title), tab.icon, {
            tooltip = tr(tab.tooltip or tab.title),
            disabled = tab.id == 'wars' and guildRule('wars') ~= 1,
            disabledTooltip = tr('Guild wars are not available on this game world.'),
            onSelect = function() selectGuildTab(tab.id) end,
        })
    end
end

local function createWindow()
    window = g_ui.createWidget('GuildWindow', rootWidget)
    window:hide()
    window.onEscape = hide
    window.closeButton.onClick = hide
    createBar(window.guestBar, GuestTabs)
    createBar(window.memberBar, MemberTabs)
    for id, tab in pairs(Tabs) do
        local panel = g_ui.createWidget(tab.style, window.content)
        panel:hide()
        panels[id] = panel
        tab.create(panel)
    end
end

function updateGuildNotice()
    local notice = guildState.notice
    if button then
        local highlight = button:getChildById('highlight')
        if highlight then
            highlight:setVisible(notice.invitations + notice.applications + notice.wars > 0 and not isGuildWindowOpen())
        end
    end
    if window then
        window.guestBar:setTabNotice('home', notice.invitations > 0 and NOTICE_ICON or nil,
            tr('You have been invited to a guild.'))
        window.memberBar:setTabNotice('candidates', notice.applications > 0 and NOTICE_ICON or nil,
            tr('Someone would like to join your guild.'))
        window.memberBar:setTabNotice('wars', notice.wars > 0 and NOTICE_ICON or nil,
            tr('A declaration of war waits for your answer.'))
    end
end

-- the first answer, and every one after something changed
function onOwnGuild()
    if not window then
        return
    end
    local member = ownGuild() ~= nil
    local now = member and 'member' or 'guest'
    if shownAs == now and not isStale then
        updateTab(currentTab)
        return
    end
    if shownAs and shownAs ~= now then
        closeGuildDialogs()
    end
    shownAs, isStale = now, false
    window.guestBar:setVisible(not member)
    window.memberBar:setVisible(member)
    selectGuildTab(currentTab)
end

function show()
    if not g_game.isOnline() or not isGuildEnabled() then
        return
    end
    if not window then
        createWindow()
    end
    isStale = true
    window:show()
    window:raise()
    window:focus()
    sendGuildRequest('open')
    if button then
        button:setOn(true)
    end
    updateGuildNotice()
end

-- game actions "Open Guild - ..."
function openTab(id)
    if not g_game.isOnline() or not isGuildEnabled() then
        return false
    end
    if isGuildWindowOpen() and guildState.own then
        selectGuildTab(id)
        window:raise()
        window:focus()
        return true
    end
    currentTab = id
    show()
    if guildState.own then
        selectGuildTab(id)
    end
    return true
end

function hide()
    closeGuildDialogs()
    if isGuildWindowOpen() then
        window:hide()
        sendGuildRequest('close')
    end
    if button then
        button:setOn(false)
    end
end

function toggle()
    if window and UIDialogStack.bringToFront(window) then
        return
    end
    if isGuildWindowOpen() then
        hide()
    else
        show()
    end
end

local function destroyWindow()
    removeEvent(messageEvent)
    messageEvent = nil
    closeGuildDialogs()
    if window then
        window:destroy()
        window = nil
    end
    panels = {}
    currentTab, shownAs = nil, nil
    for _, tab in pairs(Tabs) do
        if tab.reset then
            tab.reset()
        end
    end
end

-- The rules come right after the login, from a server that has guilds in the game at all. Without them, or with guilds
-- switched off, there is no button.
function onGuildRules(enabled)
    destroyWindow()
    if not enabled then
        if button then
            button:destroy()
            button = nil
        end
        return
    end
    if not button then
        button = modules.game_mainpanel.addToggleButton('guildButton', tr('Open Guild dialog'), '/images/options/button_empty',
            toggle, false)
        g_ui.createWidget('GuildButtonIcon', button)
    end
    button:setOn(false)
end

local function onGameEnd()
    destroyWindow()
    resetGuildState()
    if button then
        button:destroy()
        button = nil
    end
end

function init()
    g_ui.importStyle('styles')
    ProtocolGame.registerExtendedOpcode(GuildOpcode, onGuildAnswer)
    connect(g_game, { onGameEnd = onGameEnd })
end

function terminate()
    disconnect(g_game, { onGameEnd = onGameEnd })
    ProtocolGame.unregisterExtendedOpcode(GuildOpcode)
    onGameEnd()
end
