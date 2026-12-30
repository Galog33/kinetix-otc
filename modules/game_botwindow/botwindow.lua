-- Bot window: what is common to every tab (on/off, profiles, terms, shortcuts). The state is in `data` (data.lua) and in
-- BotEngine; refresh() draws the window from them.
botWindowController = Controller:new()

local KEY_CATEGORY = 'Misc.'
local KEY_TOGGLE = 'Turn bot on/off'
local KEY_PROFILE = 'Next bot profile'
local KEY_ATTACK = 'Bot attack on/off'
local KEY_TARGET = 'Bot target on/off'
local KEY_BOTH = 'Bot attack and target on/off'
local KEY_CAVEBOT = 'Cavebot on/off'
local KEY_WINDOW_CATEGORY = 'Dialogs'
local KEY_WINDOW = 'Open Bot'

local REFRESH_MS = 500 -- what changes by itself in the window and in the status panel
local SAVE_DELAY = 500

local TABS = { 'healing', 'combat', 'cavebot', 'supplies', 'automation', 'settings' }

-- in the order of the Settings tab
local SHORTCUTS = { { KEY_WINDOW_CATEGORY, KEY_WINDOW }, { KEY_CATEGORY, KEY_TOGGLE }, { KEY_CATEGORY, KEY_PROFILE },
    { KEY_CATEGORY, KEY_ATTACK }, { KEY_CATEGORY, KEY_TARGET }, { KEY_CATEGORY, KEY_BOTH }, { KEY_CATEGORY, KEY_CAVEBOT } }

-- how each tab is used: keys of tr(), at the foot of the window
local SLOT_HINT = 'Click a slot to choose, right click to empty it. A red edge means that the row cannot act.'
local HINTS = {
    healing = SLOT_HINT, combat = SLOT_HINT, supplies = 'Click a slot to choose the item, right click to empty it.',
    cavebot = 'Right click on a point for more options. A point in red will not work.',
    automation = 'Everything here works with the bot turned on, except Reconnect.',
    settings = 'The profiles are of this character; the routes are of all of them.'
}

-- they come and go while playing: told in the row, but not in the tab
local PASSING = { ['You do not have enough mana.'] = true, ['You must be in a protection zone.'] = true,
    ['There is no exercise dummy in reach.'] = true }

-- keys of tr(): translated when shown
local STOP_TEXTS = {
    death = 'Turned off: your character died.',
    scripts = 'Turned off: the advanced scripts were turned on.',
    error = 'Turned off by an error. See the client log.'
}

local TERMS_TEXT = "The bot plays for you: it uses spells, potions and runes, attacks and walks with your character.\n\nEach server has its own rules. Some of them forbid any kind of automation and punish the account that uses it. Before turning the bot on, make sure that your server allows it.\n\nYou are responsible for your account and for everything your character does while the bot is on, including lost items, deaths and penalties.\n\nThe bot always starts turned off. It turns itself off when you die or leave the game."

local window
local termsWindow
local nameWindow
local confirmBox
local toolWindow -- import
local button
local data
local playerId
local updating = false
local saveEvent
local refreshEvent
local extras = BotExtras.newState()

-- ---------------------------------------------------------------- old bot (advanced scripts)

local busyReason

local function getScripts()
    local module = modules.game_bot
    return module and module.isRunning and module or nil
end

-- ---------------------------------------------------------------- drawing

local function statusText()
    if BotEngine.isRunning() then
        return tr('The bot is on.')
    end
    local text = STOP_TEXTS[BotEngine.stopReason]
    return text and tr(text) or tr('The bot is off.')
end

local ROW_ORDER = { 'healSpells1', 'healSpells2', 'healSpells3', 'potions1', 'potions2', 'potions3', 'friend', 'shield',
    'support', 'manaTraining', 'exercise', 'stance', 'aura', 'attacks1', 'attacks2', 'attacks3', 'attacks4', 'attacks5',
    'attacks6', 'attacks7' }

-- tab of each row that is not of the Healing tab nor of the Combat tab
local AUTOMATION = { manaTraining = true, exercise = true }

-- what is on and cannot act: the first of all of them, and for each tab { [key of tr()] = true }
local function findProblems(profile)
    local picture, first, tabs = BotGame.picture(), nil, {}
    if not picture then return nil, tabs end
    local function add(tab, key)
        if not key then return end
        first = first or tr(key)
        if not PASSING[key] then
            tabs[tab] = tabs[tab] or {}
            tabs[tab][key] = true
        end
    end
    local healing, combat = BotHealing.problems(profile, picture), BotCombat.problems(profile, picture)
    for _, id in ipairs(ROW_ORDER) do
        add(AUTOMATION[id] and 'automation' or healing[id] and 'healing' or 'combat', healing[id] or combat[id])
    end
    local hunt = BotExtras.problems(profile, picture)
    add('automation', hunt.skin)
    add('automation', hunt.stake)
    for _, key in pairs(BotSuppliesTab.problems(profile)) do add('supplies', key) end
    return first, tabs
end

local notices = {} -- text shown in each tab: written again only when it changes

local function refreshNotices(tabs)
    for _, id in ipairs(TABS) do
        local lines = {}
        for key in pairs(tabs[id] or {}) do lines[#lines + 1] = tr(key) end
        table.sort(lines)
        local wrong = id == 'cavebot' and BotCavebotTab.problemCount() or 0
        if wrong > 0 then lines[1] = tr('Points of the route that will not work: %d.', wrong) end
        local text = table.concat(lines, '\n')
        if notices[id] ~= text then
            notices[id] = text
            window.tabBar:setTabNotice(id, text ~= '' and '/images/icons/icon-inline-warning' or nil, text)
        end
    end
end

local function detailText()
    if BotEngine.isRunning() then
        if BotCavebot.active then return tr('Cavebot:') .. ' ' .. BotCavebot.describe() end
        return BotEngine.lastAction and tr('Last:') .. ' ' .. BotEngine.lastAction or tr('Waiting for something to do.')
    end
    local key = BotSettingsTab.keyText(KEY_CATEGORY, KEY_TOGGLE)
    return key and tr('Press the button or %s to turn it on.', key) or tr('Press the button to turn it on.')
end

-- what changes by itself in the window and in the status panel
local function refreshStatus()
    if not data then return end
    local open, panel = window:isVisible(), BotStatusPanel.isVisible()
    if not open and not panel then return end
    local profile = BotData.currentProfile(data)
    local first, tabs = findProblems(profile)
    if open then
        refreshNotices(tabs)
        window.statusBox.detail:setText(detailText())
        window.page.settings.shareBox.importButton:setDisabledReason(busyReason())
    end
    if panel then BotStatusPanel.refresh(statusText(), profile.name, first) end
end

local PAGES = { healing = BotHealingTab, combat = BotCombatTab, cavebot = BotCavebotTab, supplies = BotSuppliesTab,
    automation = BotAutomationTab }

local function refresh()
    if not window or not data then
        return
    end
    updating = true

    local running = BotEngine.isRunning()
    local toggle = window.statusBox.toggleButton
    toggle:setOn(running)
    toggle:setText(running and tr('Bot: On') or tr('Bot: Off'))
    window.statusBox.status:setText(statusText())
    window.statusBox.status:setChecked(running)

    local box = window.profileBox
    box.profiles:clearOptions()
    for index, profile in ipairs(data.profiles) do
        box.profiles:addOption(profile.name, index)
    end
    box.profiles:setCurrentOptionByData(data.current, true)

    local full = #data.profiles >= BotData.MAX_PROFILES and
        tr('You can have at most %d profiles.', BotData.MAX_PROFILES) or nil
    box.newButton:setDisabledReason(full)
    box.copyButton:setDisabledReason(full)
    box.deleteButton:setDisabledReason(#data.profiles <= 1 and tr('You cannot delete the last profile.') or nil)

    window.page.settings.scriptsBox:setVisible(getScripts() ~= nil)
    window.hint:setText(tr(HINTS[window.tabBar:getActiveTab()]))
    updating = false
    BotSettingsTab.refreshKeys()
    -- the route in use belongs to the bot too, with its tab hidden; the other tabs are drawn when they are opened
    local active = PAGES[window.tabBar:getActiveTab()]
    if active then active.refresh() end
    if active ~= BotCavebotTab then BotCavebotTab.refresh() end
    notices = {} -- the language may be another
    refreshStatus()
end

local function save()
    removeEvent(saveEvent)
    saveEvent = nil
    if data and playerId then
        BotData.save(playerId, data)
    end
end

-- a number held down changes many times: one write at the end
local function profileEdited()
    refresh()
    removeEvent(saveEvent)
    saveEvent = scheduleEvent(save, SAVE_DELAY)
end

function selectTab(tabId)
    window.tabBar:setActiveTab(tabId)
    for _, id in ipairs(TABS) do
        window.page[id]:setVisible(id == tabId)
    end
    window.hint:setText(tr(HINTS[tabId]))
    -- the hidden tabs are not kept up to date
    if data and PAGES[tabId] then PAGES[tabId].refresh() end
end

-- ---------------------------------------------------------------- dialogs of the window

local function closeDialogs()
    for _, dialog in ipairs({ termsWindow or false, nameWindow or false, confirmBox or false, toolWindow or false }) do
        if dialog and not dialog:isDestroyed() then
            dialog:destroy()
        end
    end
    termsWindow, nameWindow, confirmBox, toolWindow = nil, nil, nil, nil
end

local function termsAccepted()
    return data ~= nil and data.terms >= BotData.TERMS_VERSION
end

-- afterAccept: what the player was trying to do
local function showTerms(afterAccept)
    closeDialogs()
    termsWindow = g_ui.createWidget('BotTermsWindow', rootWidget)
    termsWindow.text:setText(tr(TERMS_TEXT))
    local function update()
        termsWindow.continueButton:setDisabledReason(not termsWindow.agree:isChecked() and
            tr('Read the terms and mark "I agree" to continue.') or nil)
    end
    termsWindow.agree.onCheckChange = update
    termsWindow.continueButton.onClick = function()
        data.terms = BotData.TERMS_VERSION
        save()
        closeDialogs()
        afterAccept()
    end
    termsWindow.closeButton.onClick = closeDialogs
    termsWindow.onEscape = closeDialogs
    update()
    termsWindow:show()
    termsWindow:raise()
    termsWindow:focus()
end

-- options: title, label, text, maxLength, problem(text) -> why it cannot be used or nil, accept(text)
local function askText(options)
    closeDialogs()
    nameWindow = g_ui.createWidget('BotProfileNameWindow', rootWidget)
    nameWindow:setText(options.title)
    nameWindow.label:setText(options.label)
    local field = nameWindow.name
    field:setMaxLength(options.maxLength)
    local function update()
        nameWindow.okButton:setDisabledReason(options.problem(field:getText()))
    end
    local function confirm()
        local text = field:getText()
        if options.problem(text) then
            return
        end
        closeDialogs()
        options.accept(text)
    end
    field.onTextChange = update
    field:setText(options.text)
    field:setCursorPos(#options.text)
    nameWindow.okButton.onClick = confirm
    nameWindow.cancelButton.onClick = closeDialogs
    nameWindow.onEnter = confirm
    nameWindow.onEscape = closeDialogs
    update()
    nameWindow:show()
    nameWindow:raise()
    nameWindow:focus()
    field:focus()
end

-- ignoreIndex: the profile that keeps its own name (rename)
local function askName(title, text, ignoreIndex, accept)
    askText({
        title = title, label = tr('Profile name:'), text = text, maxLength = BotData.MAX_NAME_LENGTH,
        problem = function(name) return BotData.nameError(data, name, ignoreIndex) end,
        accept = function(name)
            accept(name)
            save()
            refresh()
        end
    })
end

local function askYesNo(title, text, accept)
    closeDialogs()
    local function yes()
        closeDialogs()
        accept()
    end
    confirmBox = displayGeneralBox(title, text,
        { { text = tr('Yes'), callback = yes }, { text = tr('No'), callback = closeDialogs } }, yes, closeDialogs)
end

local function openTool(style)
    closeDialogs()
    toolWindow = g_ui.createWidget(style, rootWidget)
    toolWindow.onEscape = closeDialogs
    toolWindow:show()
    toolWindow:raise()
    toolWindow:focus()
    return toolWindow
end

-- files: as BotImporter.files()
local function chooseFile(files, accept)
    local dialog, chosen = openTool('BotImportWindow'), nil
    local function import()
        if not chosen then return end
        closeDialogs()
        accept(chosen)
    end
    dialog.files:setColumns({ { text = tr('Route'), width = 210 }, { text = tr('Folder') } })
    for _, file in ipairs(files) do
        local row = dialog.files:addRow({ { text = file.name, tooltip = file.name }, { text = file.group } })
        row.onClick = function()
            chosen = file
            dialog.files:selectRow(row)
            dialog.okButton:setDisabledReason(nil)
        end
        row.onDoubleClick = import
    end
    dialog.okButton:setDisabledReason(tr('Choose a route first.'))
    dialog.okButton.onClick, dialog.onEnter = import, import
    dialog.cancelButton.onClick = closeDialogs
end

-- a request made for one profile is not sent by another, nor its route walked by it
local function profileChanged()
    BotCavebot.stop()
    BotCavebotTab.stopRecording()
    BotEngine.getQueue():clear()
end

-- first free name: "Hunt 2", "Hunt 3"...
local function freeName(base)
    if not BotData.nameError(data, base) then
        return base
    end
    for number = 2, BotData.MAX_PROFILES + 1 do
        local suffix = ' ' .. number
        local name = base:sub(1, BotData.MAX_NAME_LENGTH - #suffix) .. suffix
        if not BotData.nameError(data, name) then
            return name
        end
    end
    return ''
end

function newProfile()
    askName(tr('New Profile'), freeName(tr('Profile')), nil, function(name)
        BotData.addProfile(data, name)
        profileChanged()
    end)
end

function copyProfile()
    local source = data.current
    askName(tr('Copy Profile'), freeName(data.profiles[source].name), nil, function(name)
        BotData.addProfile(data, name, source)
        profileChanged()
    end)
end

-- why nothing can come in now
busyReason = function()
    return BotCavebot.active and tr('Stop the cavebot first.') or BotRecorder.active and tr('Stop recording first.') or nil
end

local function copyCode(code, name)
    if not code then return end
    g_window.setClipboardText(code)
    closeDialogs()
    confirmBox = displayInfoBox(tr('Export'), tr('The code of "%s" was copied. Paste it wherever you want; in the other client, copy it and press Import.', name))
end

function exportCode()
    if not data then return end
    local menu, from = g_ui.createWidget('PopupMenu'), window.page.settings.shareBox.exportButton
    local profile, route = BotData.currentProfile(data), BotCavebotTab.getRoute()
    if route and #route.steps == 0 then route = nil end
    menu:setGameMenu(true)
    menu:addOption(tr('Profile: %s', profile.name), function() copyCode(BotShare.fromProfile(profile), profile.name) end)
    menu:addOption(route and tr('Route: %s', route.name) or tr('Route: none with points'), function() copyCode(BotShare.fromRoute(route), route.name) end, nil, not route)
    menu:display({ x = from:getX(), y = from:getY() + from:getHeight() })
end

local function importProfile(profile)
    if #data.profiles >= BotData.MAX_PROFILES then
        return displayInfoBox(tr('Import'), tr('You can have at most %d profiles.', BotData.MAX_PROFILES))
    end
    profile.name = freeName(profile.name)
    -- the route is not in the code of the profile
    if not table.contains(BotRoutes.list(), profile.route) then profile.route = '' end
    askYesNo(tr('Import'), tr('Do you want to add the profile "%s"?', profile.name), function()
        table.insert(data.profiles, profile)
        data.current = #data.profiles
        profileChanged()
        save()
        refresh()
    end)
end

local function importRoute(route)
    local text, services = tr('Do you want to add the route "%s", with %d points?', route.name, #route.steps), BotShare.countServices(route)
    if services > 0 then
        text = text .. '\n\n' .. tr('Points that speak, trade or use your money: %d. Look at them before you start it.', services)
    end
    askYesNo(tr('Import'), text, function() BotCavebotTab.addRoute(route) end)
end

function importCode()
    if not data or busyReason() then return end
    local kind, value = BotShare.read(g_window.getClipboardText())
    if not kind then
        closeDialogs()
        confirmBox = displayInfoBox(tr('Import'), tr(value))
    elseif kind == 'profile' then
        importProfile(value)
    else
        importRoute(value)
    end
end

function renameProfile()
    local index = data.current
    askName(tr('Rename Profile'), data.profiles[index].name, index, function(name)
        BotData.renameProfile(data, index, name)
    end)
end

function deleteProfile()
    local index = data.current
    askYesNo(tr('Delete Profile'), tr('Do you want to delete the profile "%s"?', data.profiles[index].name), function()
        if BotData.removeProfile(data, index) then
            profileChanged()
            save()
            refresh()
        end
    end)
end

local function selectProfile(index)
    if updating or not data or index == data.current then
        return
    end
    data.current = index
    profileChanged()
    save()
    refresh()
end

-- ---------------------------------------------------------------- actions (window and shortcuts)

local function setRunning(on)
    if not on then
        BotEngine.stop('player')
        return
    end
    -- the two bots would fight for the same actions
    local scripts = getScripts()
    if scripts then
        scripts.stopScripts()
    end
    BotEngine.start()
end

function toggleRunning()
    if not data then
        return
    end
    if BotEngine.isRunning() then
        setRunning(false)
    elseif termsAccepted() then
        setRunning(true)
    else
        showTerms(function() setRunning(true) end)
    end
end

local function tell(text)
    modules.game_textmessage.displayStatusMessage(text)
end

function stopCavebot()
    if BotCavebot.stop() then refresh() end
end

-- index: point to start from, nil for the nearest one
function startCavebot(index)
    local route = data and BotCavebotTab.getRoute()
    if not route or #route.steps == 0 then
        return tell(tr('Choose a route with points in the Cavebot tab.'))
    end
    index = index or BotCavebot.nearestStep(route, g_game.getLocalPlayer():getPosition())
    if not index then
        return tell(tr('You are too far from the route: go to one of its points first.'))
    end
    local function start()
        BotCavebotTab.stopRecording()
        if not BotEngine.isRunning() then setRunning(true) end
        if BotEngine.isRunning() then BotCavebot.start(route, index, BotGame.owned()) end
        refresh()
    end
    if termsAccepted() then start() else showTerms(start) end
end

local function toggleCavebotByKey()
    local before = BotCavebot.active
    if before then stopCavebot() else startCavebot() end
    if BotCavebot.active ~= before then
        tell(before and tr('Cavebot turned off.') or tr('Cavebot turned on.'))
    end
end

-- the cavebot decides the walking and, while it runs, when a target may be chosen
local function decideCavebot(profile, picture)
    if not BotCavebot.active then return end
    local state = BotCavebot.state
    local action = BotCavebot.decide(BotCavebot.route, profile, picture, state)
    picture.mayTarget = state.fighting == true
    if not state.stop then return action end
    local detail = state.detail
    if type(detail) == 'number' then
        detail = BotCavebotTab.itemName(detail)
    elseif state.stop == 'supplies' then
        detail = tr(detail)
    elseif detail == '' then
        detail = tr('The NPC')
    end
    BotCavebot.stop(state.stop, detail)
    tell(BotCavebot.stopText())
    addEvent(refresh)
end

-- the shortcuts work with the window closed: the player is told on the screen
local function toggleByKey()
    local before = BotEngine.isRunning()
    toggleRunning()
    if BotEngine.isRunning() ~= before then
        modules.game_textmessage.displayStatusMessage(BotEngine.isRunning() and tr('Bot turned on.') or
            tr('Bot turned off.'))
    end
end

local function nextProfileByKey()
    if not data or #data.profiles <= 1 then
        return
    end
    BotData.nextProfile(data)
    profileChanged()
    save()
    refresh()
    modules.game_textmessage.displayStatusMessage(tr('Bot profile: %s', BotData.currentProfile(data).name))
end

-- fields: 'autoAttack', 'autoTarget'. both together: any of them on turns the two off
local function toggleByKeyOf(fields)
    if not data then
        return
    end
    local profile, on = BotData.currentProfile(data), false
    for _, field in ipairs(fields) do
        on = on or profile[field]
    end
    for _, field in ipairs(fields) do
        profile[field] = not on
    end
    profileEdited()
    local text = #fields == 2 and 'Bot attack and target' or fields[1] == 'autoAttack' and 'Bot attack' or 'Bot target'
    modules.game_textmessage.displayStatusMessage(tr(text) .. ': ' .. (on and tr('Off') or tr('On')))
end

function toggleStatus()
    BotStatusPanel.toggle()
    refreshStatus()
end

function openKeys()
    modules.client_options.openOptionsCategory('Controls', 'General Hotkeys')
end

-- from the Settings tab: only to read them again
function readTerms()
    closeDialogs()
    confirmBox = displayInfoBox(tr('Bot: Terms of Use'), tr(TERMS_TEXT))
end

function openScripts()
    local scripts = getScripts()
    if scripts then
        hide()
        scripts.show()
    end
end

-- for the advanced scripts: called when they are turned on
function stopForScripts()
    BotEngine.stop('scripts')
end

function show()
    if not data then
        return
    end
    if not termsAccepted() then
        showTerms(show)
        return
    end
    window:show()
    window:raise()
    window:focus()
    refresh()
end

function hide()
    closeDialogs()
    window:hide()
end

function toggle()
    if UIDialogStack.bringToFront(window) then
        return
    end
    if window:isVisible() then
        hide()
    else
        show()
    end
end

-- ---------------------------------------------------------------- module

function botWindowController:onInit()
    g_ui.importStyle('styles')
    g_ui.importStyle('healing')
    g_ui.importStyle('combat')
    g_ui.importStyle('cavebot')
    g_ui.importStyle('supplies')
    g_ui.importStyle('automation')
    g_ui.importStyle('settings')
    window = g_ui.displayUI('botwindow')
    window:hide()
    window.profileBox.profiles.keepLanguage = true
    window.profileBox.profiles.onOptionChange = function(_, _, index) selectProfile(index) end
    -- connect, not an assignment: UIWindow has its own handlers (dialog stack, raise)
    connect(window, {
        onVisibilityChange = function(_, visible)
            if button and not button:isDestroyed() then
                button:setOn(visible)
            end
        end,
        -- back from the Options: the shortcuts may have changed
        onFocusChange = function(_, focused)
            if focused and data then
                BotSettingsTab.refreshKeys()
                window.statusBox.detail:setText(detailText())
            end
        end
    })
    selectTab(TABS[1])
    local function profile() return BotData.currentProfile(data) end
    BotHealingTab.setup(window.page.healing, profile, profileEdited)
    BotCombatTab.setup(window.page.combat, profile, profileEdited)
    BotCavebotTab.setup(window.page.cavebot, profile, profileEdited, {
        askText = askText, confirm = askYesNo, start = startCavebot, stop = stopCavebot,
        chooseFile = chooseFile,
        routeRenamed = function(old, new)
            for _, other in ipairs(data.profiles) do
                if other.route == old then other.route = new end
            end
            BotCavebotTab.refresh(true)
            profileEdited()
        end
    })
    BotSuppliesTab.setup(window.page.supplies, profile, profileEdited)
    BotAutomationTab.setup(window.page.automation, profile, profileEdited)
    BotSettingsTab.setup(window.page.settings, SHORTCUTS)
    BotStatusPanel.setup()
    refreshEvent = cycleEvent(function()
        if data and window:isVisible() then
            local page = PAGES[window.tabBar:getActiveTab()]
            if page then page.refreshState() end
        end
        refreshStatus()
    end, REFRESH_MS)
    BotEngine.addRule(function(queue)
        local picture = BotGame.picture()
        if data and picture then
            local step = decideCavebot(profile(), picture)
            picture.looting = BotCavebot.active and profile().caveLoot
            local hunt, hold = BotExtras.decide(profile(), picture, extras)
            -- it stays beside the corpse for as long as the tool is being used
            if hold and step and step.id == 'walk' then
                step, BotCavebot.state.move = nil, nil
            end
            local wanted = BotHealing.decide(profile(), picture)
            for _, action in ipairs(BotCombat.decide(profile(), picture)) do
                wanted[#wanted + 1] = action
            end
            for _, action in ipairs(hunt) do wanted[#wanted + 1] = action end
            wanted[#wanted + 1] = step
            BotGame.request(queue, wanted)
        end
    end)

    button = modules.game_mainpanel.addToggleButton('botButton', tr('Bot'), '/images/options/bot', toggle, false, 99999)
    button:setOn(false)

    Keybind.new(KEY_WINDOW_CATEGORY, KEY_WINDOW, '', '')
    Keybind.bind(KEY_WINDOW_CATEGORY, KEY_WINDOW, { { type = KEY_DOWN, callback = toggle } })
    Keybind.new(KEY_CATEGORY, KEY_TOGGLE, '', '')
    Keybind.bind(KEY_CATEGORY, KEY_TOGGLE, { { type = KEY_DOWN, callback = toggleByKey } })
    Keybind.new(KEY_CATEGORY, KEY_PROFILE, '', '')
    Keybind.bind(KEY_CATEGORY, KEY_PROFILE, { { type = KEY_DOWN, callback = nextProfileByKey } })

    for action, fields in pairs({ [KEY_ATTACK] = { 'autoAttack' }, [KEY_TARGET] = { 'autoTarget' },
        [KEY_BOTH] = { 'autoAttack', 'autoTarget' } }) do
        Keybind.new(KEY_CATEGORY, action, '', '')
        Keybind.bind(KEY_CATEGORY, action, { { type = KEY_DOWN, callback = function() toggleByKeyOf(fields) end } })
    end

    Keybind.new(KEY_CATEGORY, KEY_CAVEBOT, '', '')
    Keybind.bind(KEY_CATEGORY, KEY_CAVEBOT, { { type = KEY_DOWN, callback = toggleCavebotByKey } })

    BotEngine.onChange = function()
        if not BotEngine.isRunning() then BotCavebot.stop() end
        refresh()
    end
    -- names and reasons kept in the slots are written again in the new language
    self:registerEvents(g_app, { onLanguageChanged = refresh })
    self:registerEvents(g_game, {
        onDeath = function() BotEngine.stop('death') end,
        onUseWith = function(...)
            BotGame.onUseWith(...)
            BotRecorder.onUseWith(...)
        end,
        onUse = BotRecorder.onUse,
        onWalk = BotRecorder.onWalk,
        onAutoWalk = function(...)
            BotGame.onAutoWalk(...)
            BotRecorder.onAutoWalk(...)
        end,
        onAttackingCreatureChange = BotGame.onAttackingCreatureChange,
        onTextMessage = BotGame.onTextMessage,
        onTalkSent = BotGame.onTalkSent,
        onTalk = BotGame.onTalk,
        onSpellCooldown = BotGame.onSpellCooldown
    })
    self:registerEvents(LocalPlayer, { onPositionChange = BotRecorder.onPosition })
    self:registerEvents(Creature, { onDeath = BotGame.onCreatureDeath })
end

function botWindowController:onGameStart()
    local player = g_game.getLocalPlayer()
    if not player then
        return
    end
    playerId = player:getId()
    BotEngine.stopReason, BotCavebot.stopReason = nil, nil
    local backup
    data, backup = BotData.load(playerId)
    BotGame.reset()
    extras = BotExtras.newState()
    BotStatusPanel.online()
    refresh()
    if backup then
        displayInfoBox(tr('Bot'), tr('The bot profiles of this character could not be read. A copy was kept in %s and an empty profile was created.', backup))
    end
end

function botWindowController:onGameEnd()
    BotEngine.stop('logout')
    BotCavebotTab.offline()
    hide()
    if saveEvent then
        save()
    end
    BotStatusPanel.offline()
    data, playerId = nil, nil
end

function botWindowController:onTerminate()
    BotEngine.onChange = nil
    BotEngine.stop('logout')
    if saveEvent then
        save()
    end
    removeEvent(refreshEvent)
    BotHealingTab.terminate()
    BotCombatTab.terminate()
    BotCavebotTab.terminate()
    BotSuppliesTab.terminate()
    BotAutomationTab.terminate()
    BotSettingsTab.terminate()
    BotStatusPanel.terminate()
    closeDialogs()
    Keybind.delete(KEY_WINDOW_CATEGORY, KEY_WINDOW)
    Keybind.delete(KEY_CATEGORY, KEY_TOGGLE)
    for _, action in ipairs({ KEY_PROFILE, KEY_ATTACK, KEY_TARGET, KEY_BOTH, KEY_CAVEBOT }) do
        Keybind.delete(KEY_CATEGORY, action)
    end
    if button then
        button:destroy()
        button = nil
    end
    if window then
        window:destroy()
        window = nil
    end
end
