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
local OPTIONS = { haste = 'movementBox', hasteInPz = 'movementBox', eat = 'functionsBox',
    changeGold = 'huntBox', skin = 'huntBox', stake = 'huntBox' }

local TABS = { 'healing', 'combat', 'cavebot' }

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
local toolWindow -- supplies or import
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

local function keyText(action)
    local key = Keybind.getKeybindKeys(KEY_CATEGORY, action).primary
    key = key and tostring(key) or ''
    return key ~= '' and key or tr('None')
end

local function statusText()
    if BotEngine.isRunning() then
        return tr('The bot is on.')
    end
    local text = STOP_TEXTS[BotEngine.stopReason]
    return text and tr(text) or tr('The bot is off.')
end

local function refreshKeys()
    local box = window.profileBox
    box.toggleKey.value:setText(keyText(KEY_TOGGLE))
    box.profileKey.value:setText(keyText(KEY_PROFILE))
end

local ROW_ORDER = { 'healSpells1', 'healSpells2', 'healSpells3', 'potions1', 'potions2', 'potions3', 'friend', 'shield',
    'support', 'manaTraining', 'exercise', 'stance', 'aura', 'attacks1', 'attacks2', 'attacks3', 'attacks4', 'attacks5',
    'attacks6', 'attacks7' }

local function firstProblem(profile)
    local picture = BotGame.picture()
    if not picture then return end
    local healing, combat = BotHealing.problems(profile, picture), BotCombat.problems(profile, picture)
    for _, id in ipairs(ROW_ORDER) do
        if healing[id] or combat[id] then
            return tr(healing[id] or combat[id])
        end
    end
    local hunt = BotExtras.problems(profile, picture)
    local problem = hunt.skin or hunt.stake
    return problem and tr(problem)
end

local function refreshStatus()
    if data and BotStatusPanel.isVisible() then
        local profile = BotData.currentProfile(data)
        BotStatusPanel.refresh(statusText(), profile.name, firstProblem(profile))
    end
end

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
    refreshKeys()

    window.functionsBox.reconnect:setChecked(g_settings.getBoolean('autoReconnect', false))
    window.scriptsButton:setVisible(getScripts() ~= nil)
    local profile = BotData.currentProfile(data)
    for option, group in pairs(OPTIONS) do
        window[group][option]:setChecked(profile[option])
    end
    window.movementBox.hasteInPz:setEnabled(profile.haste)
    window.importButton:setDisabledReason(busyReason())
    updating = false
    BotHealingTab.refresh()
    BotCombatTab.refresh()
    BotCavebotTab.refresh()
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

local supplies = {} -- rows of the open window

local function supplyEntries()
    local list, seen, picture = {}, {}, BotGame.picture()
    local function add(id, name)
        if not seen[id] then
            seen[id] = true
            list[#list + 1] = { id = id, name = name }
        end
    end
    for _, potion in ipairs(BotHealing.usablePotions(picture)) do add(potion.id, potion.name) end
    for _, rune in ipairs(BotCombat.RUNES) do add(rune.id, rune.name) end
    for index, id in ipairs(BotGame.carriedItems()) do
        if index <= 20 then add(id, BotCavebotTab.itemName(id)) end
    end
    return list
end

local function refreshSupplies()
    if not toolWindow or not toolWindow.rows then return end
    updating = true
    local profile = BotData.currentProfile(data)
    for index, line in ipairs(supplies) do
        local row = profile.supplies[index]
        local name = row.item > 0 and BotCavebotTab.itemName(row.item) or nil
        BotSlots.showItem(line.slot, name and { id = row.item, name = name } or nil, tr('Choose an item.'))
        BotSlots.setProblem(line.slot, name and row.max < row.min and 'It buys less than the minimum.' or nil)
        line.label:setText(name or tr('Choose an item.'))
        for _, field in ipairs({ 'min', 'max' }) do
            line[field]:setValue(row[field])
            line[field]:setEnabled(name ~= nil)
        end
    end
    for _, field in ipairs({ 'minCapacity', 'minStamina' }) do toolWindow[field].value:setValue(profile[field]) end
    updating = false
end

local function showSupplies()
    local dialog = openTool('BotSuppliesWindow')
    local function edit(change)
        if updating or not data then return end
        change(BotData.currentProfile(data))
        profileEdited()
        refreshSupplies()
    end
    supplies = {}
    for index = 1, BotServices.SUPPLY_ROWS do
        local line = g_ui.createWidget('BotSupplyRow', dialog.rows)
        local function row(profile) return profile.supplies[index] end
        BotSlots.bindItem(line.slot, supplyEntries, 'You have no item.', row, edit, function(target, entry)
            target.item = entry.id
            if target.max == 0 then target.min, target.max = 20, 100 end
        end)
        for _, field in ipairs({ 'min', 'max' }) do
            line[field].onValueChange = function(_, value) edit(function(profile) row(profile)[field] = value end) end
        end
        supplies[index] = line
    end
    dialog.minCapacity.label:setText(tr('Minimum capacity (oz):'))
    dialog.minCapacity.value:setMaximum(BotServices.MAX_CAPACITY)
    dialog.minStamina.label:setText(tr('Minimum stamina (hours):'))
    dialog.minStamina.value:setMaximum(BotServices.MAX_STAMINA)
    for _, field in ipairs({ 'minCapacity', 'minStamina' }) do
        dialog[field].value.onValueChange = function(_, value) edit(function(profile) profile[field] = value end) end
    end
    dialog.closeButton.onClick, dialog.onEnter = closeDialogs, closeDialogs
    refreshSupplies()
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
    local menu, from = g_ui.createWidget('PopupMenu'), window.exportButton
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

function setReconnect(checked)
    if not updating then
        g_settings.set('autoReconnect', checked)
    end
end

function setOption(option, checked)
    if updating or not data then
        return
    end
    BotData.currentProfile(data)[option] = checked
    profileEdited()
end

function toggleStatus()
    BotStatusPanel.toggle()
    refreshStatus()
end

function openKeys()
    modules.client_options.openOptionsCategory('Controls', 'General Hotkeys')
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
    refresh()
    window:show()
    window:raise()
    window:focus()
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
                refreshKeys()
            end
        end
    })
    selectTab(TABS[1])
    local function profile() return BotData.currentProfile(data) end
    BotHealingTab.setup(window.page.healing, profile, profileEdited)
    BotCombatTab.setup(window.page.combat, profile, profileEdited)
    BotCavebotTab.setup(window.page.cavebot, profile, profileEdited, {
        askText = askText, confirm = askYesNo, start = startCavebot, stop = stopCavebot,
        chooseFile = chooseFile, showSupplies = showSupplies,
        routeRenamed = function(old, new)
            for _, other in ipairs(data.profiles) do
                if other.route == old then other.route = new end
            end
            BotCavebotTab.refresh(true)
            profileEdited()
        end
    })
    BotStatusPanel.setup()
    refreshEvent = cycleEvent(function()
        if data and window:isVisible() then
            window.importButton:setDisabledReason(busyReason())
            if window.page.combat:isVisible() then
                BotCombatTab.refreshState()
            elseif window.page.cavebot:isVisible() then
                BotCavebotTab.refreshState()
            else
                BotHealingTab.refreshState()
            end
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
