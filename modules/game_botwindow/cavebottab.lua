-- Cavebot tab: the list and the map of the route, its editing and the start button. The route in use is kept here, in
-- `route`, and in its file; the profile only knows its name.
BotCavebotTab = {}

local page
local getProfile, changed, tools
local updating = false
local route
local routeName -- of the profile when `route` was read
local problem -- key of tr(): why there is no route
local selected -- index of the chosen point
local shown -- index marked as the current one
local wrong = 0 -- points of the route that will not work
local marks = {}

local CHECKS = { 'caveLoot', 'caveRepeat', 'caveFields' }
local MODE_TEXTS = { fight = 'Stop and fight', pass = 'Pass by' }
local KIND_TEXTS = { walk = 'Walk', stairs = 'Change floor', use = 'Use', useWith = 'Use item', label = 'Label', jump = 'Go to label', wait = 'Wait',
    npc = 'Talk to NPC', bank = 'Bank', buy = 'Buy supplies', sell = 'Sell loot', travel = 'Travel', deposit = 'Depot', check = 'Check supplies', say = 'Say' }

local function edit(change)
    if updating then return end
    change(getProfile())
    changed()
end

local function child(id) return page:recursiveGetChildById(id) end

local function itemName(id)
    local kind = g_things.getThingType(id, ThingCategoryItem)
    local name = kind and kind:getName() or ''
    return name ~= '' and name or tr('item %d', id)
end

BotCavebotTab.itemName = itemName

function BotCavebotTab.getRoute() return route end

-- ---------------------------------------------------------------- list and map

local function detail(step)
    if step.kind == 'useWith' then
        return itemName(step.item) .. ': ' .. BotRoutes.placeText(step)
    elseif step.kind == 'npc' then
        return (step.npc ~= '' and step.npc .. ': ' or '') .. step.text
    elseif step.kind == 'bank' then
        return step.npc .. ': ' .. (step.amount == 0 and tr('deposit all') or tr('withdraw %d', step.amount))
    elseif step.kind == 'travel' then
        return step.city .. ' (' .. step.npc .. ')'
    elseif step.npc then
        return step.npc
    elseif step.kind == 'say' then
        return step.text
    elseif BotRoutes.isPlace(step) then
        return BotRoutes.placeText(step)
    elseif step.kind == 'wait' then
        return tr('%d seconds', step.seconds)
    end
    return step.name
end

local function centerMap(place)
    child('map'):setCameraPosition({ x = place.x, y = place.y, z = place.z })
end

local function select(index, center)
    selected = route and route.steps[index] and index or nil
    local rows = child('points').rows
    if selected and rows[selected] then child('points'):selectRow(rows[selected]) end
    for other, mark in pairs(marks) do mark:setChecked(other == selected) end
    if center and selected and BotRoutes.isPlace(route.steps[selected]) then centerMap(route.steps[selected]) end
    BotCavebotTab.refreshButtons()
end

local function updateMark(mark)
    local camera = child('map'):getCameraPosition()
    mark:setVisible(camera ~= nil and camera.z == mark.pos.z)
end

local function addMark(index, step)
    local mark = g_ui.createWidget('BotRouteMark', child('map'))
    mark.pos = { x = step.x, y = step.y, z = step.z }
    child('map'):centerInPosition(mark, mark.pos)
    updateMark(mark)
    marks[index] = mark
end

local function addRow(index, step, reason)
    local text = reason and tr(reason) or nil
    local cells = { { text = tostring(index) }, { text = tr(KIND_TEXTS[step.kind]) }, { text = detail(step), tooltip = detail(step) } }
    for _, cell in ipairs(reason and cells or {}) do cell.style, cell.tooltip = 'TibiaTableCellWarning', text end
    local row = child('points'):addRow(cells)
    row.onClick = function() select(index, true) end
    row.onMouseRelease = function(_, position, button)
        if button == MouseRightButton then
            select(index, true)
            BotCavebotTab.showMenu(position)
            return true
        end
    end
    if BotRoutes.isPlace(step) then addMark(index, step) end
end

local function markCurrent()
    local index = BotCavebot.active and BotCavebot.state.index or nil
    if index == shown then return end
    local rows = child('points').rows
    for _, change in ipairs({ { shown or 0, false }, { index or 0, true } }) do
        local row, mark = rows[change[1]], marks[change[1]]
        if row then row:getChildByIndex(1):setText((change[2] and '> ' or '') .. change[1]) end
        if mark then mark:setOn(change[2]) end
    end
    shown = index
end

local function drawRoute()
    for _, mark in pairs(marks) do mark:destroy() end
    marks, shown = {}, nil
    child('points'):clearData()
    local steps = route and route.steps or {}
    local problems = route and BotRoutes.problems(route, getProfile().caveRepeat, not BotServices.hasSupplies(getProfile())) or {}
    wrong = table.size(problems)
    for index, step in ipairs(steps) do addRow(index, step, problems[index]) end
    select(selected and math.min(selected, #steps) or nil)
    markCurrent()
end

-- how many points of the route in use will not work
function BotCavebotTab.problemCount() return route and wrong or 0 end

local function scrollToEnd()
    local bar = child('points'):getChildById('data').verticalScrollBar
    if bar then bar:setValue(bar:getMaximum()) end
end

-- ---------------------------------------------------------------- editing

local function store()
    BotRoutes.save(route)
    drawRoute()
end

-- while the bot walks the route the numbers cannot change under it
local function lockReason()
    if not route then return tr('Create or choose a route first.') end
    if BotCavebot.active then return tr('Stop the cavebot first.') end
end

local function editReason() return lockReason() or BotRecorder.active and tr('Stop recording first.') or nil end

local function insert(step)
    if editReason() then return end
    local index = BotRoutes.add(route, step, selected)
    if index then
        selected = index
        store()
    end
end

local function here(kind)
    local place = g_game.getLocalPlayer():getPosition()
    return { kind = kind or 'walk', x = place.x, y = place.y, z = place.z }
end

local function labelError(name, own)
    name = name:trim()
    if name == '' then return tr('Enter a name.') end
    local found = BotRoutes.findLabel(route, name)
    if found and found ~= own then return tr('There is already a label with this name.') end
end

local function missingLabel(name)
    if not BotRoutes.findLabel(route, name:trim()) then return tr('There is no label with this name.') end
end

local function secondsError(text)
    local value = tonumber(text)
    if not text:match('^%d+$') or value < 1 or value > BotRoutes.MAX_WAIT then
        return tr('Enter a number from 1 to %d.', BotRoutes.MAX_WAIT)
    end
end

local function emptyError(text) return text:trim() == '' and tr('Write something.') or nil end

local function goldError(text)
    local value = tonumber(text)
    if not text:match('^%d+$') or value < 1 or value > BotRoutes.MAX_GOLD then
        return tr('Enter a number from 1 to %d.', BotRoutes.MAX_GOLD)
    end
end

-- step: the one being changed, with its index; without index it is a new one
local function askStep(step, index)
    local function accept(new)
        new.kind = step.kind
        for _, field in ipairs({ 'x', 'y', 'z', 'dir', 'item', 'npc', 'text', 'amount', 'city' }) do
            if new[field] == nil then new[field] = step[field] end
        end
        if index then
            BotRoutes.replace(route, index, new)
            store()
        else
            insert(new)
        end
    end
    local title = index and tr('Edit Point') or tr('Add Point')
    if step.kind == 'label' then
        tools.askText({ title = title, label = tr('Label name:'), text = step.name or '', maxLength = BotRoutes.MAX_LABEL_LENGTH,
            problem = function(text) return labelError(text, index) end, accept = function(text)
                local old = index and route.steps[index].name
                -- the jumps follow the label
                for _, other in ipairs(old and route.steps or {}) do
                    if (other.kind == 'jump' or other.kind == 'check') and other.name:lower() == old:lower() then other.name = text:trim() end
                end
                accept({ name = text:trim() })
            end })
    elseif step.kind == 'jump' or step.kind == 'check' then
        tools.askText({ title = title, label = step.kind == 'jump' and tr('Go to the label:') or tr('With enough supplies, go to the label:'), text = step.name or '', maxLength = BotRoutes.MAX_LABEL_LENGTH,
            problem = missingLabel, accept = function(text) accept({ name = text:trim() }) end })
    elseif step.kind == 'wait' then
        tools.askText({ title = title, label = tr('Seconds to wait:'), text = tostring(step.seconds or 5), maxLength = 3,
            problem = secondsError, accept = function(text) accept({ seconds = tonumber(text) }) end })
    elseif step.kind == 'say' or step.kind == 'npc' then
        tools.askText({ title = title, label = step.kind == 'say' and tr('Text to say:') or tr('Lines, separated by commas:'),
            text = step.text or 'hi, ', maxLength = BotRoutes.MAX_TEXT_LENGTH, problem = emptyError,
            accept = function(text) accept({ text = text:trim() }) end })
    elseif step.kind == 'travel' then
        tools.askText({ title = title, label = tr('City, as said to the NPC:'), text = step.city or '', maxLength = BotRoutes.MAX_NPC_LENGTH,
            problem = emptyError, accept = function(text) accept({ city = text:trim() }) end })
    elseif step.kind == 'bank' and step.amount ~= 0 then
        tools.askText({ title = title, label = tr('Gold to withdraw:'), text = tostring(step.amount or 10000), maxLength = 9,
            problem = goldError, accept = function(text) accept({ amount = tonumber(text) }) end })
    else
        tools.askText({ title = title, label = tr('Position (x, y, floor):'), text = BotRoutes.placeText(step), maxLength = 20,
            problem = function(text) return not BotRoutes.parsePlace(text) and tr('Write it as 32369, 32241, 7.') or nil end,
            accept = function(text)
                accept(BotRoutes.parsePlace(text))
            end })
    end
end

local function editSelected()
    if not editReason() and selected then askStep(route.steps[selected], selected) end
end

local function removeSelected()
    if editReason() or not selected then return end
    BotRoutes.remove(route, selected)
    store()
end

local function moveSelected(offset)
    if editReason() or not selected then return end
    selected = BotRoutes.move(route, selected, offset)
    store()
end

local function showAddMenu()
    local menu, button = g_ui.createWidget('PopupMenu'), child('addButton')
    menu:setGameMenu(true)
    menu:addOption(tr('Walk to here'), function() insert(here()) end)
    menu:addOption(tr('Label...'), function() askStep({ kind = 'label' }) end)
    menu:addOption(tr('Go to label...'), function() askStep({ kind = 'jump' }) end)
    menu:addOption(tr('Wait...'), function() askStep({ kind = 'wait' }) end)
    menu:addOption(tr('Say...'), function() askStep({ kind = 'say', text = '' }) end)
    menu:addOption(tr('Check supplies...'), function() askStep({ kind = 'check' }) end)
    menu:addSeparator()
    -- the steps with an NPC are made beside it
    local npc = BotGame.nearestNpc()
    local function beside(kind, fields)
        local step = here(kind)
        step.npc = npc
        for field, value in pairs(fields or {}) do step[field] = value end
        return step
    end
    menu:addOption(npc and tr('With %s:', npc) or tr('Stand beside an NPC for these:'), function() end, nil, true)
    menu:addOption(tr('Talk to NPC...'), function() askStep(beside('npc')) end, nil, not npc)
    menu:addOption(tr('Deposit all the gold'), function() insert(beside('bank', { amount = 0 })) end, nil, not npc)
    menu:addOption(tr('Withdraw gold...'), function() askStep(beside('bank')) end, nil, not npc)
    menu:addOption(tr('Buy supplies'), function() insert(beside('buy')) end, nil, not npc)
    menu:addOption(tr('Sell loot'), function() insert(beside('sell')) end, nil, not npc)
    menu:addOption(tr('Travel...'), function() askStep(beside('travel')) end, nil, not npc)
    menu:addSeparator()
    menu:addOption(tr('Store loot in the depot'), function() insert(here('deposit')) end, nil, not BotGame.besideLocker())
    menu:display({ x = button:getX(), y = button:getY() + button:getHeight() })
end

function BotCavebotTab.showMenu(position)
    local step, locked = route.steps[selected], editReason() ~= nil
    local menu = g_ui.createWidget('PopupMenu')
    menu:setGameMenu(true)
    menu:addOption(tr('Start from here'), function() tools.start(selected) end, nil, locked)
    menu:addSeparator()
    menu:addOption(tr('Edit...'), editSelected, nil, locked)
    if BotRoutes.isPlace(step) then
        menu:addOption(tr('Move to where I am'), function()
            local new = here(step.kind)
            for field, value in pairs(step) do
                if new[field] == nil then new[field] = value end
            end
            BotRoutes.replace(route, selected, new)
            store()
        end, nil, locked)
    end
    menu:addOption(tr('Remove'), removeSelected, nil, locked)
    menu:display(position)
end

-- ---------------------------------------------------------------- recording

local recorded = 0 -- points not saved yet

function BotCavebotTab.stopRecording()
    if not BotRecorder.active then return end
    local player = g_game.getLocalPlayer()
    BotRecorder.stop(player and player:getPosition())
    BotRoutes.save(route)
    recorded = 0
    if page then
        drawRoute()
        BotCavebotTab.refreshState()
    end
end

local function write(step)
    local index = BotRoutes.add(route, step)
    if not index then
        -- full: after this point, not in the middle of it
        addEvent(function()
            BotCavebotTab.stopRecording()
            modules.game_textmessage.displayStatusMessage(tr('The route is full: %d points.', BotRoutes.MAX_STEPS))
        end)
        return
    end
    addRow(index, step)
    scrollToEnd()
    if BotRoutes.isPlace(step) then centerMap(step) end
    recorded = recorded + 1
    if recorded >= 10 then
        recorded = 0
        BotRoutes.save(route)
    end
end

local function dropLast()
    local index = #route.steps
    BotRoutes.remove(route, index)
    if marks[index] then
        marks[index]:destroy()
        marks[index] = nil
    end
    child('points'):removeRow(child('points').rows[index])
end

local function toggleRecording()
    if BotRecorder.active then
        BotCavebotTab.stopRecording()
    elseif not lockReason() then
        select(nil)
        BotRecorder.start(write, dropLast, g_game.getLocalPlayer():getPosition())
        BotCavebotTab.refreshState()
    end
end

-- ---------------------------------------------------------------- routes

local function chooseRoute(name)
    BotCavebotTab.stopRecording()
    edit(function(profile) profile.route = name end)
end

local function askRoute(title, text, own, accept)
    tools.askText({ title = title, label = tr('Route name:'), text = text, maxLength = BotRoutes.MAX_NAME_LENGTH,
        problem = function(name) return BotRoutes.nameError(name, own) end, accept = accept })
end

local function newEmptyRoute()
    askRoute(tr('New Route'), '', nil, function(name)
        BotRoutes.save(BotRoutes.new(name:trim()))
        chooseRoute(name:trim())
    end)
end

local function importRoute(file)
    local ok, contents = pcall(g_resources.readFileContents, file.path)
    local new, left, floors = BotImporter.read(ok and contents or '')
    if #new.steps == 0 then
        return displayInfoBox(tr('Import Route'), tr('There is nothing in "%s" that can be used here.', file.name))
    end
    new.name = BotImporter.freeName(file.name)
    BotRoutes.save(new)
    chooseRoute(new.name)
    local lines, names = { tr('"%s" was imported with %d points.', new.name, #new.steps) }, {}
    for name, count in pairs(left) do names[#names + 1] = name .. ' (' .. count .. ')' end
    table.sort(names)
    if #names > 0 then lines[#lines + 1] = tr('Left out: %s.', table.concat(names, ', ')) end
    if floors > 0 then lines[#lines + 1] = tr('Changes of floor to check: %d. The old route does not tell the direction of the stairs.', floors) end
    displayInfoBox(tr('Import Route'), table.concat(lines, '\n\n'))
end

-- a route that came from another player
function BotCavebotTab.addRoute(new)
    if not BotRoutes.save(new) then return false end
    chooseRoute(new.name)
    return true
end

local function newRoute()
    local files, menu, button = BotImporter.files(), g_ui.createWidget('PopupMenu'), child('newRoute')
    menu:setGameMenu(true)
    menu:addOption(tr('Empty route...'), newEmptyRoute)
    menu:addOption(tr('Import from the old bot...'), function() tools.chooseFile(files, importRoute) end, nil, #files == 0)
    menu:display({ x = button:getX(), y = button:getY() + button:getHeight() })
end

local function renameRoute()
    askRoute(tr('Rename Route'), route.name, route.name, function(name)
        local old = route.name
        if BotRoutes.rename(route, name) then tools.routeRenamed(old, route.name) end
    end)
end

local function deleteRoute()
    local name = getProfile().route
    tools.confirm(tr('Delete Route'), tr('Do you want to delete the route "%s"? The other characters use it too.', name), function()
        BotCavebotTab.stopRecording()
        BotRoutes.delete(name)
        chooseRoute('')
    end)
end

-- ---------------------------------------------------------------- drawing

function BotCavebotTab.refreshButtons()
    local locked, editing = lockReason(), editReason()
    local none = editing or not selected and tr('Choose a point first.') or nil
    child('recordButton'):setDisabledReason(locked)
    child('hereButton'):setDisabledReason(editing)
    child('addButton'):setDisabledReason(editing)
    for _, id in ipairs({ 'editButton', 'removeButton', 'upButton', 'downButton' }) do child(id):setDisabledReason(none) end
    local busy = BotCavebot.active and tr('Stop the cavebot first.') or BotRecorder.active and tr('Stop recording first.') or nil
    child('newRoute'):setDisabledReason(busy)
    child('renameRoute'):setDisabledReason(busy or not route and tr('Create or choose a route first.') or nil)
    child('deleteRoute'):setDisabledReason(busy or getProfile().route == '' and tr('Create or choose a route first.') or nil)
    child('routes'):setEnabled(busy == nil)
    child('startButton'):setDisabledReason(not BotCavebot.active and (editing or #route.steps == 0 and tr('The route has no points.')) or nil)
end

local function clockText(ms)
    local seconds = math.floor(ms / 1000)
    return string.format('%02d:%02d:%02d', math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
end

-- what changes by itself while the window is open
function BotCavebotTab.refreshState()
    if not page or not g_game.isOnline() then return end
    local active, start = BotCavebot.active, child('startButton')
    start:setOn(active)
    start:setText(active and tr('Stop') or tr('Start'))
    child('recordButton'):setText(BotRecorder.active and tr('Stop Recording') or tr('Record'))
    child('state'):setText(not route and problem and tr(problem) or BotCavebot.describe())
    child('laps'):setText(active and tr('Lap %d, %s', BotCavebot.state.laps + 1, clockText(g_clock.millis() - BotCavebot.state.started)) or '')
    local count = route and #route.steps or 0
    child('progress'):setPercent(active and count > 0 and 100 * math.min(BotCavebot.state.index, count) / count or 0)
    child('pointsEmpty'):setVisible(count == 0)
    child('pointsEmpty'):setText(route and tr('This route is empty. Press Record and walk: the points are written by themselves.') or
        tr('To begin, press New and give the route a name. Then press Record and walk.'))
    markCurrent()
    BotCavebotTab.refreshButtons()
    local map, place = child('map'), g_game.getLocalPlayer():getPosition()
    local camera = map:getCameraPosition()
    if camera and camera.z == place.z then map:setCrossPosition({ x = place.x, y = place.y, z = place.z }) end
    if map.cross then map.cross:setVisible(camera ~= nil and camera.z == place.z) end
    if active and BotRoutes.isPlace(BotCavebot.route.steps[BotCavebot.state.index]) then centerMap(place) end
end

local function readRoute(name)
    route, problem, selected, routeName = nil, nil, nil, name
    if name == '' then
        problem = 'Create a route and press Record.'
        return
    end
    local unreadable
    route, unreadable = BotRoutes.load(name)
    if not route then
        problem = unreadable and 'This route could not be read.' or 'This route does not exist any more.'
    end
end

function BotCavebotTab.refresh(force)
    if not page then return end
    updating = true
    local profile = getProfile()
    if force or routeName ~= profile.route then
        readRoute(profile.route)
        local first
        for _, step in ipairs(route and route.steps or {}) do first = first or BotRoutes.isPlace(step) and step or nil end
        local player = g_game.getLocalPlayer()
        if first or player then centerMap(first or player:getPosition()) end
    end
    local combo, listed = child('routes'), false
    combo:clearOptions()
    combo:addOption(tr('None'), '')
    for _, name in ipairs(BotRoutes.list()) do
        combo:addOption(name, name)
        listed = listed or name == profile.route
    end
    if profile.route ~= '' and not listed then combo:addOption(profile.route, profile.route) end
    combo:setCurrentOptionByData(profile.route, true)
    for _, field in ipairs(CHECKS) do child(field):setChecked(profile[field]) end
    child('caveMonsters'):setCurrentOptionByData(profile.caveMonsters, true)
    child('caveStopAt'):setValue(profile.caveStopAt)
    child('caveStopAt'):setEnabled(profile.caveMonsters == 'fight')
    child('stopLabel'):setEnabled(profile.caveMonsters == 'fight')
    updating = false
    if not BotRecorder.active then drawRoute() end
    BotCavebotTab.refreshState()
end

-- helpers: askText, confirm(title, text, accept), start(index), stop(), routeRenamed(old, new), chooseFile(files, accept)
function BotCavebotTab.setup(widget, profile, onChange, helpers)
    page, getProfile, changed, tools = widget, profile, onChange, helpers

    child('points'):setColumns({ { text = '#', width = 42 }, { text = tr('Type'), width = 150 }, { text = tr('Destination') } })
    local map = child('map')
    map:setZoom(2)
    -- this map only shows the route: a click does not walk and there are no marks to edit
    map.onMouseRelease = function(_, position, button)
        if button ~= MouseLeftButton or not map.allowNextRelease then return true end
        map.allowNextRelease = false
        local place, best, length = map:getTilePosition(position), nil, nil
        for index, mark in pairs(marks) do
            if place and mark.pos.z == place.z then
                local far = math.max(math.abs(mark.pos.x - place.x), math.abs(mark.pos.y - place.y))
                if far <= 3 and (not length or far < length) then best, length = index, far end
            end
        end
        if best then select(best) end
        return true
    end
    map.onCameraPositionChange = function(self, position)
        UIMinimap.onCameraPositionChange(self, position)
        for _, mark in pairs(marks) do updateMark(mark) end
    end

    child('routes').keepLanguage = true
    child('routes').onOptionChange = function(_, _, name)
        if not updating and name ~= getProfile().route then chooseRoute(name) end
    end
    for _, field in ipairs(CHECKS) do
        child(field).onCheckChange = function(_, checked) edit(function(data) data[field] = checked end) end
    end
    for _, mode in ipairs(BotCavebot.MONSTER_MODES) do child('caveMonsters'):addOption(tr(MODE_TEXTS[mode]), mode) end
    child('caveMonsters').onOptionChange = function(_, _, value) edit(function(data) data.caveMonsters = value end) end
    child('caveStopAt').onValueChange = function(_, value) edit(function(data) data.caveStopAt = value end) end

    for id, callback in pairs({
        newRoute = newRoute, renameRoute = renameRoute, deleteRoute = deleteRoute, recordButton = toggleRecording,
        hereButton = function() insert(here()) end, addButton = showAddMenu, editButton = editSelected, removeButton = removeSelected,
        upButton = function() moveSelected(-1) end, downButton = function() moveSelected(1) end,
        startButton = function() if BotCavebot.active then tools.stop() else tools.start() end end
    }) do
        child(id).onClick = callback
    end
end

function BotCavebotTab.offline()
    BotCavebotTab.stopRecording()
    route, routeName = nil, nil
end

function BotCavebotTab.terminate()
    BotCavebotTab.stopRecording()
    page, marks, route = nil, {}, nil
end
