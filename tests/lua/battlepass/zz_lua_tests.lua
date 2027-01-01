-- Window of the battle pass (extended opcode 236): its button, the missions, the road with the chests, what each button
-- asks for and the way to the Store. The session is a recording and the messages of the server are simulated.
--   powershell -File tools\run_lua_tests.ps1 -Suite battlepass
-- Each result goes to the log as "LUATEST PASS|FAIL <name>". Nothing here talks to a real server.

local RECORD = 'records/zz_battlepass.txt'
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

local handler, window
local sent = {}
local protocolOriginal, openOfferOriginal
local offer

local function say(text)
    handler(nil, 236, text)
end

local function button()
    return modules.game_mainpanel.getButton('battlePassButton')
end

local function click(widget)
    sent = {}
    widget.onClick(widget)
    return sent[1]
end

local function chest(level, premium)
    for _, stop in ipairs(window.content.road.view:getChildren()) do
        for _, child in ipairs(stop:getChildren()) do
            if child.prize and child.prize.level == level and child.prize.premium == premium then
                return child
            end
        end
    end
end

local function missions()
    return window.content:recursiveGetChildById('cards'):getChildren()
end

local function box()
    for _, child in ipairs(rootWidget:getChildren()) do
        if child:getStyleName() == 'PassDialog' and child:isVisible() then
            return child
        end
    end
end

local function shot(name)
    g_app.doScreenshot('wtest_battlepass_' .. name .. '.png')
end

local function prepare()
    local register = ProtocolGame.registerExtendedOpcode
    ProtocolGame.registerExtendedOpcode = function(opcode, callback)
        if opcode == 236 then handler = callback end
        return register(opcode, callback)
    end
    g_modules.getModule('game_battlepass'):reload()
    ProtocolGame.registerExtendedOpcode = register
end

local PAST = { { 1, 'The Dragon Road', 60, 60, 6400, 1 }, { 2, '', 12, 0, 1250, 0 } }
local HALF = { points = 1560, level = 15, taken = { { 2, false }, { 4, false }, { 6, false } }, past = PAST, levels = 2527481 }

step(function()
    g_minimap.saveOtmm = function() end -- the explored minimap of the user stays as it is
    g_game.setClientVersion(g_game.getFixedClientVersion())
    g_game.setProtocolVersion(g_game.getFixedClientVersion())
    modules.client_locales.setLocale('en')
    if EnterGame and EnterGame.hide then EnterGame.hide() end
    prepare()
    local file = assert(io.open(RECORD, 'w'))
    file:write('< 100 0017' .. '01000010' .. '3200' .. ('0300000080'):rep(3) .. '0000' .. '0000' .. '1900' .. '00' .. '0F\n< 200000 1D\n')
    file:close()
    g_game.playRecord('zz_battlepass.txt')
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
    openOfferOriginal = modules.game_store.openOffer
    modules.game_store.openOffer = function(number, name) offer = number .. ' ' .. name end
    g_game.getLocalPlayer():setOutfit({ type = 128, head = 78, body = 69, legs = 58, feet = 76, addons = 3 })
end)
step(function()
    test('without a pass there is no button and no window', function()
        eq(button(), nil)
        say('notice\t0\t0')
        eq(button(), nil)
        modules.game_battlepass.toggle()
        eq(rootWidget:getChildById('battlePassWindow'), nil)
    end)
    test('the button tells of the chests that wait', function()
        say('notice\t1\t3')
        assert(button(), 'no button')
        eq(button().highlight:isExplicitlyVisible(), true)
        eq(button():getTooltip(), 'Battle Pass\n3 chests are waiting for you.')
        say('notice\t1\t0')
        eq(button().highlight:isExplicitlyVisible(), false)
    end)
    test('the button opens the window, which asks for all', function()
        sent = {}
        modules.game_battlepass.toggle()
        eq(sent[1], '236 open')
        window = rootWidget:getChildById('battlePassWindow')
        eq(window:isVisible(), true)
        say(PassPrizes)
        say(passState(HALF))
    end)
end)
step(function()
    test('the missions of now are shown', function()
        local cards = missions()
        eq(#cards, 6, 'cards')
        eq(cards[1].name:getText(), 'Clean Camp')
        eq(cards[1].goal:getText():gsub('\n', ' '), 'Kill 250 creatures of the class Vermin.')
        eq(cards[1].points:getText(), '100 points')
        eq(cards[2].progress.label:getText(), '40 / 500')
        eq(cards[6]:getText(), 'Week 2')
        eq(cards[6].points:getText(), '0 of 900 points')
        eq(cards[6].progress.label:getText(), '0 of 5 missions')
        local daily = window.content:recursiveGetChildById('list'):getChildren()
        eq(#daily, 2, 'daily')
        eq(daily[1].name:getText(), 'Back to the Grave')
        eq(daily[2].padlock:isVisible(), true, 'the second one is of the premium pass')
        local progress = window.content:recursiveGetChildById('progress')
        eq(progress.level.value:getText(), '15')
        eq(progress.points.label:getText(), '60 / 100 points')
    end)
    test('the exchange tells its price and asks first', function()
        eq(missions()[2].exchange:getTooltip(), 'Another mission in its place. This exchange is free.')
        sent = {}
        missions()[2].exchange.onClick(missions()[2].exchange)
        eq(#sent, 0, 'nothing sent before the answer')
        assert(box(), 'no question')
        eq(box().name:getText(), 'Steady Hands')
        eq(box().warning:getText(), 'What you did of it is lost.')
        signalcall(box().onEnter, box())
        eq(box(), nil, 'the question goes away')
        eq(sent[1], '236 exchange|2|bronze-training|0')
    end)
end)
step(function() shot('missions') end)
step(function()
    local weeks = window.content:recursiveGetChildById('weeks'):getChildren()
    test('a past week is finished in part', function()
        eq(#weeks, 8)
        eq(weeks[1]:getText(), 'Week 1  1/5')
        weeks[1].onClick(weeks[1])
        eq(missions()[1].progress.label:getText(), 'Finished')
        eq(missions()[1].exchange:isVisible(), false)
        eq(missions()[3].picture.creature:isVisible(), true, 'the dragon lord')
    end)
end)
step(function() shot('week1') end)
step(function()
    local weeks = window.content:recursiveGetChildById('weeks'):getChildren()
    test('a week to come is locked and tells when it begins', function()
        weeks[3].onClick(weeks[3])
        eq(#missions(), 6)
        eq(missions()[1].name:getText(), 'Locked mission')
        eq(missions()[1].exchange:isVisible(), false)
        eq(missions()[1].goal:getText(), 'It begins in 4 days and 0 h.')
    end)
end)
step(function() shot('locked') end)
step(function()
    test('the road shows each chest as it is', function()
        window.tabBar:selectTab('road')
        eq(chest(2, false).item:getItemId(), 32601, 'taken')
        eq(chest(8, false).glow:isExplicitlyVisible(), true, 'ready')
        eq(chest(8, true).padlock:isExplicitlyVisible(), true, 'premium')
        eq(chest(20, false).glow:isExplicitlyVisible(), false, 'far')
        eq(chest(1, false), nil, 'no free chest there')
        eq(chest(8, false):getTooltip(), 'Level 8 - Free\nExercise Sword\n500 charges, for your vocation.\n' ..
            'It goes to your Store Inbox and cannot be traded.\n\nClick to open the chest.')
        eq(chest(8, false).plate:getTooltip(), chest(8, false):getTooltip(), 'the prize tells the same')
        eq(chest(2, false).plate.check:isExplicitlyVisible(), true, 'what was taken is marked')
        local below = window.content.road.great:getChildren()
        eq(#below, 3, 'the next chest and two great prizes')
        eq(below[1].level:getText(), 'Next chest - Level 16')
        eq(below[1].progress.label:getText(), '40 points to go')
        eq(below[2].progress.label:getText(), 'Level 15 of 30')
        eq(window.content.road.collectAll:getText(), 'Collect All (4)')
        eq(window.tabBar:getTab('road').captionText or window.tabBar:getTab('road').caption, 'Prizes (4)')
    end)
end)
step(function()
    test('the road begins where the player is', function()
        local view = window.content.road.view
        local rect, own = view:getRect(), chest(15, true):getRect()
        assert(math.abs((own.x + own.width / 2) - (rect.x + rect.width / 2)) < 3, own.x .. ' in ' .. rect.x)
    end)
    test('levels wait for the last weeks', function()
        local buy = window.content.road.buyLevel
        eq(buy:isEnabled(), false)
        eq(buy:getTooltip(), 'Levels are sold near the end of the season: in 29 days and 6 h.')
        local late = table.copy(HALF)
        late.levels = 0
        say(passState(late))
        eq(buy:isEnabled(), true)
        buy.onClick()
        eq(offer, '2162688 Battle Pass Level')
        offer = nil
        late.levels = nil
        say(passState(late))
        eq(buy:isVisible(), false, 'a server that sells none')
        say(passState(HALF))
    end)
    test('the chests are asked for', function()
        eq(click(chest(8, false)), '236 collect|8|0')
        eq(click(window.content.road.collectAll), '236 collect-all')
    end)
    shot('road')
end)
step(function()
    test('nothing covers a chest', function()
        local rect = chest(14, false):getRect()
        local middle = { x = rect.x + rect.width / 2, y = rect.y + rect.height / 2 }
        eq(rootWidget:recursiveGetChildByPos(middle, false), chest(14, false))
    end)
    test('a locked chest tells what is in it and leads to the Store', function()
        eq(click(chest(8, true)), nil)
        local dialog = rootWidget:recursiveGetChildById('actionButton'):getParent()
        eq(dialog.name:getText(), '60 minutes of XP Boost')
        eq(dialog.actionButton:isVisible(), true)
        dialog.actionButton.onClick()
        eq(offer, '2097152 Premium Battle Pass')
        offer = nil
        window.premiumButton.onClick()
        eq(offer, '2097152 Premium Battle Pass')
    end)
    test('what was done is told, and what did not fit', function()
        say('done\tcollect-all\t2')
        local after = table.copy(HALF)
        after.taken = { { 2, false }, { 4, false }, { 6, false }, { 8, false }, { 10, false } }
        say(passState(after))
        eq(window.negative:getText(), '2 chests opened. Make room for the other 2.')
        say('problem\tcollect\tYour Store Inbox is full.')
        eq(window.negative:getText(), 'Your Store Inbox is full.')
    end)
    local view = window.content.road.view
    local bar = window.content.road.viewScrollBar
    test('the wheel goes along the road and "Go to Me" comes back', function()
        local before = bar:getValue()
        view.onMouseWheel(view, {}, MouseWheelDown)
        assert(bar:getValue() > before, 'it did not move')
        bar:setValue(0)
        window.content.road.here:onClick()
        eq(bar:getValue(), before)
    end)
    test('news walk the creature to the next level', function()
        local more = table.copy(HALF)
        more.points, more.level = 1720, 17
        say(passState(more))
    end)
end, 400)
step(function() shot('walking') end, 3000)
step(function()
    chest(30, true).onClick(chest(30, true))
end)
step(function() shot('prize') end)
step(function()
    rootWidget:recursiveGetChildById('actionButton'):getParent():destroy()
    window.tabBar:selectTab('missions')
    window.content:recursiveGetChildById('history').onClick()
end)
step(function() shot('history') end)
step(function()
    local premium = { points = 6000, level = 60, premium = true, week = 8, price = 100000, left = 1, past = PAST }
    for _, child in ipairs(rootWidget:getChildren()) do
        if child:getText() == 'Past Seasons' then child:destroy() end
    end
    test('the end of the road with the premium pass', function()
        say(passState(premium))
        eq(window.premiumButton:isEnabled(), false)
        eq(window.premiumButton:getText(), 'Premium Active')
        eq(window.content:recursiveGetChildById('progress').points.label:getText(), 'Complete')
        eq(#window.content:recursiveGetChildById('list'):getChildren(), 2)
        window.tabBar:selectTab('road')
        window.content.road.here:onClick()
    end)
end)
step(function()
    window.content.road.here:onClick()
end)
step(function()
    shot('end')
    test('the road goes no further than its picture', function()
        local bar = window.content.road.viewScrollBar
        eq(bar:getMaximum(), 160 + 60 * 128 - window.content.road.view:getWidth())
    end)
end)
step(function()
    local late = { points = 6300, level = 60, premium = true, week = 8, past = PAST, purse = 350, levels = 0 }
    test('at the end no level is sold', function()
        say(passState(late))
        eq(window.content.road.buyLevel:isEnabled(), false)
        eq(window.content.road.buyLevel:getTooltip(), 'You are at the end of the road.')
    end)
    test('the shop shows what the points buy', function()
        say(PassWares)
        window.tabBar:selectTab('shop')
        local cards = window.content.shop.list:getChildren()
        eq(#cards, 6)
        eq(cards[1].saved.label:getText(), '1,450 points to go')
        eq(cards[2].stage.check:isExplicitlyVisible(), true, 'one that the player has')
        eq(cards[4].saved.label:getText(), 'You have enough points')
        eq(window.purse:getText(), '350')
        eq(cards[1]:getText(), 'Full Frost Tracer Outfit')
        eq(cards[1].price:getText(), '1,800')
        eq(cards[1].buy:isEnabled(), false)
        eq(cards[1].buy:getTooltip(), 'You need 1,450 more points.')
        eq(cards[2].note:getText(), 'You already have it.')
        eq(cards[2].buy:isEnabled(), false)
        eq(cards[4].buy:isEnabled(), true)
    end)
    test('a purchase is asked first and leads the price', function()
        eq(click(window.content.shop.list:getChildren()[4].buy), nil)
        assert(box(), 'no question')
        local sums = box().sums:getChildren()
        eq(sums[1].value:getText(), '300', 'the price')
        eq(sums[2].value:getText(), '350', 'what one has')
        eq(sums[3].value:getText(), '50', 'what is left')
        signalcall(box().onEnter, box())
        eq(sent[1], '236 buy|3|300')
        late.purse = 50
        say('done\tbuy\t0\t0')
        say(passState(late))
        eq(window.positive:getText(), 'It is yours.')
        eq(window.purse:getText(), '50')
        eq(window.content.shop.list:getChildren()[4].buy:isEnabled(), false)
        late.purse = 2050
        say(passState(late))
    end)
end)
step(function() end, 800)
step(function()
    shot('shop')
end)
step(function() click(window.content.shop.list:getChildren()[6].buy) end)
step(function()
    shot('buy')
    box().closeButton.onClick()
end)
step(function()
    test('what came back from another season is apart', function()
        window.content.shop.past:onClick()
        local cards = window.content.shop.list:getChildren()
        eq(#cards, 1)
        eq(cards[1].note:getText():gsub('\n', ' '), 'Of season 1. This character keeps it for good.')
        click(cards[1].buy)
        signalcall(box().onEnter, box())
        eq(sent[1], '236 buy|6|900', 'its place in the whole shop')
        say('shop')
        eq(window.content.shop.empty:isVisible(), true)
        say(PassWares)
    end)
end)
step(function() shot('shop_past') end)
step(function()
    test('without a season the window says so', function()
        say('state')
        eq(window.content:isVisible(), false)
        eq(window.empty:isVisible(), true)
    end)
    test('the pass turned off takes the window and the button away', function()
        say('notice\t0\t0')
        eq(rootWidget:getChildById('battlePassWindow'), nil)
        eq(button(), nil)
    end)
    test('texts of who knows what break nothing', function()
        for _, text in ipairs({ '', '\t\t', 'state\nmission', 'state\nseason\tx', 'prizes\nprize', 'done', 'notice',
            'what\tis this' }) do
            say(text)
        end
    end)
    modules.client_locales.setLocale('pt')
    prepare()
    say('notice\t1\t4')
    test('the messages of the chat are in Portuguese', function()
        for _, text in ipairs({ "Battle Pass: you finished the mission 'Clean Camp' and got 100 points.",
            'You are now at level 12 of the battle pass.', 'You have the Premium Battle Pass of "The Dragon Road".', 'Battle Pass: you got 3 prizes that you left in a past season.',
            'Battle Pass: 3 prizes of a past season do not fit yet. Make room for them and log in again.' }) do
            assert(trServerMessage(text) ~= text, text)
        end
        assert(not trServerMessage("Battle Pass: you finished the mission 'Clean Camp' and got 100 points."):find('Clean Camp'),
            'the name of the mission')
    end)
    modules.game_battlepass.toggle()
    window = rootWidget:getChildById('battlePassWindow')
    say(PassPrizes)
    HALF.price = 50000
    say(passState(HALF))
end)
step(function() shot('pt_missions') end)
step(function() click(missions()[2].exchange) end)
step(function()
    shot('pt_exchange')
    box().closeButton.onClick()
end)
step(function()
    window.tabBar:selectTab('road')
end)
step(function() shot('pt_road') end)
step(function()
    say(PassWares)
    window.tabBar:selectTab('shop')
end)
step(function() shot('pt_shop') end)
step(function()
    modules.client_locales.setLocale('en')
    test('the end of the game forgets all', function()
        signalcall(g_game.onGameEnd)
        eq(rootWidget:getChildById('battlePassWindow'), nil)
        eq(button(), nil)
    end)
    modules.game_store.openOffer = openOfferOriginal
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
