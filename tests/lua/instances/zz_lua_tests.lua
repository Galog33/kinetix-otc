-- Copies of hunts and boss rooms (extended opcode 235): the bar, what it asks for, the line around the hunt and the
-- passage. The session is a recording and the messages of the server are simulated.
--   powershell -File tools\run_lua_tests.ps1 -Suite instances
-- Each result goes to the log as "LUATEST PASS|FAIL <name>". Nothing here talks to a real server.

local RECORD = 'records/zz_instances.txt'
local HERE = { x = 1000, y = 1000, z = 7 }

local passed, failed = 0, 0
local steps = {}

local function report(name, ok, detail)
    if ok then
        passed = passed + 1
        g_logger.info('LUATEST PASS ' .. name)
    else
        failed = failed + 1
        g_logger.info('LUATEST FAIL ' .. name .. ' ' .. tostring(detail or ''))
    end
end

local function test(name, fn)
    report(name, pcall(fn))
end

local function eq(actual, expected, label)
    if actual ~= expected then
        error((label or 'value') .. ': expected ' .. tostring(expected) .. ', got ' .. tostring(actual), 2)
    end
end

local function step(fn, wait)
    steps[#steps + 1] = { fn, wait or 500 }
end

local handler, bar
local sent = {}
local protocolOriginal, addOutlineOriginal
local pieces = {}

local function say(...)
    handler(nil, 235, table.concat({ ... }, '\t'))
end

local function at(x, y)
    return g_map.getTile({ x = HERE.x + x, y = HERE.y + y, z = HERE.z })
end

local function sidesAt(x, y)
    local tile = at(x, y)
    for sides = 1, 15 do
        if tile:getAttachedEffectById(61000 + sides) then
            return sides
        end
    end
    return 0
end

local function sideWindow()
    return rootWidget:recursiveGetChildById('instanceWindow')
end

local function windowButton()
    return modules.game_mainpanel.getButton('instanceButton')
end

local function shot(name)
    g_app.doScreenshot('wtest_instances_' .. name .. '.png')
end

step(function()
    g_minimap.saveOtmm = function() end -- the explored minimap of the user stays as it is
    g_game.setClientVersion(g_game.getFixedClientVersion())
    g_game.setProtocolVersion(g_game.getFixedClientVersion())
    modules.client_locales.setLocale('en')
    if EnterGame and EnterGame.hide then EnterGame.hide() end

    local register = ProtocolGame.registerExtendedOpcode
    ProtocolGame.registerExtendedOpcode = function(opcode, callback)
        if opcode == 235 then handler = callback end
        return register(opcode, callback)
    end
    g_modules.getModule('game_instance'):reload()
    -- it is loaded again with another language at the end, so what it registers goes on being taken

    local file = assert(io.open(RECORD, 'w'))
    file:write('< 100 0017' .. '01000010' .. '3200' .. ('0300000080'):rep(3) .. '0000' .. '0000' .. '1900' .. '00' .. '0F\n< 200000 1D\n')
    file:close()
    g_game.playRecord('zz_instances.txt')
end)
step(function() end)
step(function()
    os.remove(RECORD)
    test('simulated session', function() eq(g_game.isOnline(), true, 'online') end)
    test('the module listens to its opcode', function() assert(handler, 'no handler') end)
    protocolOriginal = g_game.getProtocolGame
    g_game.getProtocolGame = function()
        return { sendExtendedOpcode = function(_, opcode, text) sent[#sent + 1] = opcode .. ' ' .. text:gsub('\t', '|') end,
            send = function() end }
    end
    g_map.setCentralPosition(HERE)
    for x = -10, 10 do for y = -8, 8 do
        g_map.addThing(Item.create(4515, 1), { x = HERE.x + x, y = HERE.y + y, z = HERE.z }, 0)
    end end
    local player = g_game.getLocalPlayer()
    player:setOutfit({ type = 128, head = 78, body = 69, legs = 58, feet = 76, addons = 3 })
    g_map.addThing(player, HERE, -1)
    modules.game_interface.getMapPanel():setCameraPosition(HERE)
    local protocol = ProtocolGame.create()
    protocol:parseTestBuffer(string.char(0x82, 255, 215)) -- light of the world: day
    for _, child in ipairs(rootWidget:getChildren()) do
        if child ~= modules.game_interface.getRootPanel() then child:hide() end
    end
    bar = modules.game_interface.getMapPanel():recursiveGetChildById('visit'):getParent()
end)
step(function()
    test('nothing is shown before the edge of a hunt', function() eq(bar:isVisible(), false) end)
    test('the edge offers the copy', function()
        say('edge', '2', 'Cyclops Thais', '1', '7200', '7200', '0', '20', '0', '')
        eq(bar:isVisible(), true, 'visible')
        eq(bar.visit.text:getText(), 'Do you want to enter your instance?')
        eq(bar.portal:getTooltip(), 'Cyclops Thais')
        eq(bar.visit.go:getText(), 'Enter')
        eq(bar.visit.go:isEnabled(), true, 'enter')
        eq(bar.visit.day.time.label:getText(), '2:00:00')
        eq(bar.visit.day.losses.experience:isVisible(), false, 'experience')
        eq(sidesAt(0, -2), 0, 'no line outside')
    end)
    test('the button asks to enter', function()
        sent = {}
        bar.visit.go.onClick(bar.visit.go)
        eq(sent[1], '235 enter')
    end)
    test('nothing covers the button', function()
        local rect = bar.visit.go:getRect()
        local middle = { x = rect.x + rect.width / 2, y = rect.y + rect.height / 2 }
        eq(rootWidget:recursiveGetChildByPos(middle, false), bar.visit.go)
    end)
end)
step(function() shot('edge') end)
step(function()
    test('a refusal turns the button off and is told', function()
        say('edge', '2', 'Cyclops Thais', '1', '0', '7200', '0', '20', '0', 'Your hunting time in instances is over for today.')
        eq(bar.visit.go:isEnabled(), false)
        eq(bar.visit.go:getTooltip(), 'Your hunting time in instances is over for today.')
        eq(bar.visit.text:getText(), 'Your hunting time in instances is over for today.')
    end)
    test('the wait runs down and then the button works', function()
        say('edge', '2', 'Cyclops Thais', '1', '60', '7200', '0', '20', '1', 'You may enter the instance again in 1 seconds.')
        eq(bar.visit.go:isEnabled(), false)
        eq(bar.visit.text:getText(), 'You may enter again in 1 seconds.')
    end)
end, 1500)
step(function()
    test('the wait is over', function()
        eq(bar.visit.go:isEnabled(), true)
        eq(bar.visit.day.time.label:getText(), '0:01:00', 'the time only runs inside')
    end)
    addOutlineOriginal = UIMinimap.addOutline
    test('the executable draws the outline', function() assert(addOutlineOriginal, 'an older one') end)
    -- the hunt: 9 x 5 tiles around the player with a hole in the middle, and one tile of another floor
    say('area', '2', '1', '2', '7,998,996,1004;7,999,996,1004;7,1000,996,999')
    test('nothing is drawn before all the parts came', function()
        eq(sidesAt(-4, -2), 0)
    end)
    say('area', '2', '2', '2', '7,1000,1001,1004;7,1001,996,1004;7,1002,996,1004;8,1000,1000,1000')
    say('inside', '2', 'Cyclops Thais', '1', '3500', '7200', '30', '20', '0', '')
end, 1700)
step(function()
    test('inside, the line goes along the border', function()
        eq(sidesAt(-4, -2), 1 + 8, 'corner')
        eq(sidesAt(4, 2), 2 + 4, 'other corner')
        eq(sidesAt(0, -2), 1, 'north')
        eq(sidesAt(0, -1), 4, 'above the hole')
        eq(sidesAt(1, 0), 8, 'right of the hole')
        eq(sidesAt(0, 0), 0, 'the hole')
        eq(sidesAt(2, 1), 0, 'middle')
        eq(sidesAt(5, 0), 0, 'outside')
    end)
    test('inside, the bar has the losses and the time', function()
        eq(bar.visit.text:getText(), 'You are in your own Cyclops Thais.')
        eq(bar.visit.day.losses.experience:isVisible(), true)
        eq(bar.visit.go:getText(), 'Leave')
        eq(bar.visit.go:isEnabled(), true)
    end)
    test('following twice marks each tile once', function()
        signalcall(LocalPlayer.onPositionChange, g_game.getLocalPlayer(), HERE, HERE)
        eq(#at(-4, -2):getAttachedEffects(), 1)
    end)
end)
step(function()
    test('still once after the events', function() eq(#at(-4, -2):getAttachedEffects(), 1) end)
    test('the time runs', function()
        local text = bar.visit.day.time.label:getText()
        assert(text < '0:58:20' and text > '0:58:00', text)
    end)
    modules.game_minimap.getMiniMapUi():setZoom(2)
    shot('inside')
    test('the button of the window comes with the first day', function()
        eq(windowButton(), nil)
        say('day', '3400', '7200', '30', '20', '1', '5', '5', '1', '10000,15000', '1', '0', '7500,10000', '1')
        assert(windowButton(), 'no button')
        local window = sideWindow()
        eq(window ~= nil and window:isExplicitlyVisible(), false, 'closed')
    end)
    test('a click on the time opens the window', function()
        sent = {}
        bar.visit.day.onClick(bar.visit.day)
        eq(sideWindow():isVisible(), true)
        eq(windowButton():isOn(), true)
    end)
    test('the window has the situation, the time and what is sold', function()
        local body = sideWindow().contentsPanel
        eq(body.situation.value:getText(), 'In use')
        eq(body.time.value:getText(), '56m 40s')
        eq(body.full.last.experience:isVisible(), true)
        eq(body.full.first:getPercent(), 0, 'first half')
        eq(body.full.hours.button:isEnabled(), true)
        eq(body.full.experience.button:isEnabled(), true)
    end)
end)
step(function()
    test('opening asks the server for the day', function() eq(sent[1], '235 day') end)
    shot('window')
    local player = g_game.getLocalPlayer()
    player:setLevel(200, 0)
    player:setResourceBalance(ResourceTypes.BANK_BALANCE, 2900000)
    player:setResourceBalance(ResourceTypes.GOLD_EQUIPPED, 0)
    test('to buy asks first, with every price of the day', function()
        sent = {}
        local button = sideWindow().contentsPanel.full.hours.button
        button.onClick(button)
        local box = rootWidget:getChildById('instancePurchase')
        assert(box, 'no question')
        eq(#sent, 0, 'asks first')
        eq(box.prices:getChildCount(), 2)
        eq(box.prices:getChildByIndex(1).price:getText(), '2,000,000')
        eq(box.prices:getChildByIndex(2).price:getText(), '3,000,000')
        eq(box.buy:isEnabled(), false, 'not enough gold')
        eq(box.buy:getTooltip(), 'You need 100,000 more gold.')
        signalcall(box.onEnter, box)
        eq(#sent, 0, 'enter does not buy without gold')
    end)
end)
step(function() shot('buy_poor') end)
step(function()
    test('see more has the rules and the hunts', function()
        say('hunts', '32449,32066,8,20,Cyclops Thais', '33000,32000,7,15,Asura, Mirror')
        modules.game_instance.InstanceDay.closePurchase()
        modules.game_instance.showMore()
        local window = rootWidget:getChildById('instanceMore')
        eq(window.hunts:getChildCount(), 2)
        eq(window.hunts:getChildByIndex(1).name:getText(), 'Asura, Mirror')
    end)
end)
step(function() shot('more') end)
step(function()
    test('the map shows the hunt', function()
        modules.game_instance.showOnMap()
        eq(rootWidget:getChildById('instanceMore'), nil)
        local map = modules.game_cyclopedia.controllerCyclopedia.ui:recursiveGetChildById('minimap')
        eq(map:getCameraPosition().x, 32449, 'the closest one')
    end)
end)
step(function()
    modules.game_cyclopedia.hide()
    modules.game_instance.buyHours()
end)
step(function()
    test('with the gold it buys for the price that was shown', function()
        g_game.getLocalPlayer():setResourceBalance(ResourceTypes.GOLD_EQUIPPED, 200000)
        signalcall(g_game.onResourcesBalanceChange)
        local box = rootWidget:getChildById('instancePurchase')
        eq(box.buy:isEnabled(), true)
        sent = {}
        signalcall(box.onEnter, box)
        eq(sent[1], '235 hours|3000000')
        eq(rootWidget:getChildById('instancePurchase'), nil, 'closed')
    end)
    test('the experience has its own purchase', function()
        modules.game_instance.buyExperience()
        local box = rootWidget:getChildById('instancePurchase')
        eq(box.name:getText(), 'Remove the Loss of Experience')
        eq(box.prices:getChildByIndex(1).price:getText(), '1,500,000')
    end)
end)
step(function()
    shot('buy_experience')
end)
step(function()
    test('what is no longer sold closes the question', function()
        say('day', '3300', '7200', '30', '20', '0', '31', '5', '1', '10000,15000', '1', '1', '7500,10000', '0')
        eq(rootWidget:getChildById('instancePurchase'), nil)
        eq(sideWindow().contentsPanel.full.last.experience:isVisible(), false, 'the loss is gone')
        eq(sideWindow().contentsPanel.full.experience.button:isEnabled(), false)
    end)
    test('without the blessings the bar shows them', function()
        say('day', '3300', '7200', '30', '20', '0', '5', '5', '2', '10000,15000', '0', '0', '7500,10000', '0')
        say('edge', '2', 'Cyclops Thais', '1', '3300', '7200', '0', '20', '0', 'You need 5 blessings to enter the instance.')
        eq(bar.visit.day:isVisible(), false)
        eq(bar.visit.blessings:getChildCount(), 5)
        eq(bar.visit.blessings:getChildByIndex(2).missing:isVisible(), false)
        eq(bar.visit.blessings:getChildByIndex(3).missing:isVisible(), true)
        eq(sideWindow().contentsPanel.situation.value:getText(), '2 of 5 blessings')
    end)
end)
step(function()
    shot('blessings')
end)
step(function()
    test('the bar folds and unfolds', function()
        say('day', '3300', '7200', '30', '20', '0', '31', '5', '2', '10000,15000', '0', '0', '7500,10000', '0')
        say('inside', '2', 'Cyclops Thais', '1', '3300', '7200', '30', '20', '0', '')
        local before = bar:getWidth()
        bar.visit.fold.onClick(bar.visit.fold)
        assert(bar:getWidth() < before)
        eq(bar.visit.text:isVisible(), false)
        eq(bar.visit.go:isVisible(), true)
    end)
end)
step(function()
    modules.game_instance.setCompact(true)
end)
step(function()
    shot('folded')
    modules.game_instance.setCompact(false)
    bar.visit.fold.onClick(bar.visit.fold)
    test('unfolded again', function() eq(bar.visit.text:isVisible(), true) end)
    test('the button asks to leave', function()
        sent = {}
        bar.visit.go.onClick(bar.visit.go)
        eq(sent[1], '235 leave')
    end)
    test('the passage plays on the game view', function()
        say('crossed', '1')
        eq(bar.visit.text:getText(), 'Entering your instance...')
        eq(bar.visit.go:isEnabled(), false)
    end)
end, 80)
step(function() shot('crossing0') end, 350)
step(function() shot('crossing1') end, 700)
step(function() shot('crossing1b') end, 350)
step(function()
    shot('crossing2')
    test('the passage is being drawn', function() assert(modules.game_interface.getMapPanel():getShader()) end)
end, 1700)
step(function()
    test('the passage ends', function() eq(modules.game_interface.getMapPanel():getShader(), nil) end)
    test('back at the edge there is no line', function()
        say('edge', '2', 'Cyclops Thais', '1', '3400', '7200', '0', '20', '10', 'You may enter the instance again in 10 seconds.')
        eq(sidesAt(-4, -2), 0)
        eq(#at(-4, -2):getAttachedEffects(), 0)
    end)
    test('the area is remembered for the next time', function()
        say('inside', '2', 'Cyclops Thais', '1', '3400', '7200', '0', '20', '0', '')
        eq(sidesAt(-4, -2), 9)
        say('none')
        eq(bar:isVisible(), false)
        eq(sidesAt(-4, -2), 0)
    end)
    test('the lever of a boss asks for the room', function()
        say('rooms', 'Ahau', '', '', '0')
        eq(bar:isVisible(), true)
        eq(bar.rooms:isVisible(), true)
        eq(bar.visit:isVisible(), false)
        eq(bar.rooms.text:getText(), 'Ahau: where do you want to fight?')
        eq(bar.rooms.copy:isEnabled(), true)
    end)
end)
step(function() shot('rooms') end)
step(function()
    test('the answer goes to the server and closes the question', function()
        sent = {}
        bar.rooms.copy.onClick(bar.rooms.copy)
        eq(sent[1], '235 room|copy')
        eq(bar:isVisible(), false)
        say('rooms', 'Ahau', 'Someone is fighting there.', '', '0')
        eq(bar.rooms.common:isEnabled(), false)
        eq(bar.rooms.common:getTooltip(), 'Someone is fighting there.')
        sent = {}
        bar.rooms.cancel.onClick(bar.rooms.cancel)
        eq(sent[1], '235 room')
        say('rooms', 'Ahau', '', '', '0')
        say('rooms')
        eq(bar:isVisible(), false, 'taken back')
    end)
    test('with a difficulty the window of it asks', function()
        say('rooms', 'Yvara', '', '', '1')
        eq(bar:isVisible(), false)
    end)
    -- the window as it comes for the leader: id, leader, race, lowest, group, personal, bonus, names, level, two lists
    local protocol = ProtocolGame.create()
    local function name(text) return string.char(#text, 0) .. text end
    protocol:parseTestBuffer(string.char(0x2F, 0, 1, 0, 0, 0, 0, 77, 0, 0, 0, 5, 0, 5, 0, 0, 0, 0, 0) ..
        name('Yvara') .. name('') .. name('') .. name('') .. name('') .. string.char(1, 0, 0, 0))
end)
step(function()
    local window = modules.game_bossdifficulty.bossDifficultyController.ui
    local box = window.content.instance
    test('the checkbox is there for the leader and tells the server', function()
        eq(window:isVisible(), true, 'window')
        eq(box:isVisible(), true, 'box')
        eq(box:isEnabled(), true)
        sent = {}
        box:setChecked(true)
        eq(sent[1], '235 room|copy')
        box:setChecked(false)
        eq(sent[2], '235 room|common')
        say('rooms', 'Yvara', 'Someone is fighting there.', '', '1')
        eq(box:isChecked(), true, 'only the copy is left')
    end)
    shot('difficulty')
end)
step(function()
    local window = modules.game_bossdifficulty.bossDifficultyController.ui
    test('without the question there is no checkbox', function()
        say('rooms')
        eq(window.content.instance:isVisible(), false)
    end)
    modules.game_bossdifficulty.bossDifficultyController:requestClose()
    modules.client_locales.setLocale('pt')
    g_modules.getModule('game_instance'):reload()
    bar = modules.game_interface.getMapPanel():recursiveGetChildById('visit'):getParent()
    say('inside', '2', 'Cyclops Thais', '1', '300', '7200', '30', '20', '0', '')
    say('day', '300', '7200', '30', '20', '1', '31', '5', '1', '10000,15000', '1', '0', '7500,10000', '1')
    if not modules.game_mainpanel.getButton('instanceButton'):isOn() then modules.game_instance.toggleWindow() end
    modules.game_instance.buyHours()
end, 1200)
step(function() shot('pt') end)
step(function()
    say('rooms', 'Ahau', '', '', '0')
end)
step(function() shot('pt_rooms') end)
step(function()
    modules.client_locales.setLocale('en')
    test('the end of the game forgets all', function()
        say('rooms')
        signalcall(g_game.onGameEnd)
        eq(bar:isVisible(), false)
        eq(windowButton(), nil)
        eq(rootWidget:getChildById('instancePurchase'), nil)
    end)
    g_game.getProtocolGame = protocolOriginal
end, 2500)

local function run(index)
    local current = steps[index]
    if not current then
        g_logger.warning(string.format('LUATEST SUMMARY passed=%d failed=%d', passed, failed))
        return scheduleEvent(function() g_app.exit() end, 300)
    end
    local ok, err = pcall(current[1])
    if not ok then report('step ' .. index, false, err) end
    scheduleEvent(function() run(index + 1) end, current[2])
end

function init()
    scheduleEvent(function() run(1) end, 3000)
end
