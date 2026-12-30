-- What is asked and understood about characters on sale, with the answers of the server written by hand. No server.
--   powershell -File tools\run_lua_tests.ps1 -Suite bazaar
-- The captures wtest_bazaar_*.png (of the user folder) are checked by eye, in English and Portuguese.

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1 end
    g_logger.warning('LUATEST ' .. (ok and 'PASS ' or 'FAIL ') .. name .. (ok and '' or ' ' .. tostring(err)))
end
local function eq(a, b, label)
    if a ~= b then error((label or 'value') .. ': expected ' .. tostring(b) .. ', got ' .. tostring(a), 2) end
end

local steps = {}
local function step(fn) steps[#steps + 1] = fn end

local function talk()
    local bazaar = modules.game_bazaar
    local function answer(...) bazaar.onBazaarAnswer(nil, 234, table.concat({ ... }, '\n')) end

    test('nothing before the server tells', function()
        eq(bazaar.isBazaarEnabled(), false)
        eq(bazaar.mayBidInBazaar(), false)
        eq(bazaar.bazaarReserve(1000), 0)
    end)
    test('the options', function()
        answer('rules', 'enabled\t1', 'bids\t0', 'reserve\t10\t51', 'highest-bid\t999999999', 'payment-days\t7',
            'most-watched\t100', 'something new\t1')
        eq(bazaar.isBazaarEnabled(), true)
        eq(bazaar.mayBidInBazaar(), false)
        answer('rules', 'enabled\t1', 'bids\t1', 'reserve\t10\t51', 'highest-bid\t999999999')
        eq(bazaar.mayBidInBazaar(), true)
        eq(bazaar.bazaarState.rules.highestBid, 999999999)
        eq(bazaar.bazaarReserve(57), 51)
        eq(bazaar.bazaarReserve(511), 52)
        eq(bazaar.bazaarReserve(1000), 100)
        answer('rules', 'enabled\t0')
        eq(bazaar.isBazaarEnabled(), false)
        eq(bazaar.mayBidInBazaar(), false)
    end)
    test('a list with what each one is announced with', function()
        local now = os.time() + 500
        answer('list\t0\t2\t26\t' .. now,
            'auction\t5\tFox\\tHunter\t100\t8\t1\t131\t1\t2\t3\t4\t3\t1\t300\t1\t10\t900\t0\t2\t0\t0',
            'item\t3031\t2\t7', 'item\t3032\t0\t1', 'store\t100\t1', 'text\t3\t300 dust',
            'auction\t6\tAna\t8\t0\t0\t136\t0\t0\t0\t0\t0\t1\t57\t0\t10\t900\t0\t0\t0\t0')
        local list = bazaar.bazaarState.answers.list
        eq(list.pages, 2)
        eq(list.total, 26)
        eq(#list.entries, 2)
        local fox, ana = list.entries[1], list.entries[2]
        eq(fox.name, 'Fox\tHunter')
        eq(fox.level, 100)
        eq(fox.addons, 3)
        eq(fox.price, 300)
        eq(fox.hasBid, true)
        eq(fox.role, bazaar.BazaarRole.Leader)
        eq(#fox.items, 2)
        eq(fox.items[1].tier, 2)
        eq(fox.items[1].amount, 7)
        eq(fox.storeItems[1].id, 100)
        eq(fox.arguments[1].text, '300 dust')
        eq(ana.hasBid, false)
        eq(#ana.items, 0)
        eq(math.abs(bazaar.bazaarTime() - now) <= 1, true, 'the time of the server')
    end)
    test('an empty list', function()
        answer('list\t0\t1\t0\t100')
        eq(#bazaar.bazaarState.answers.list.entries, 0)
    end)
    test('stars, bids and refusals', function()
        answer('stars\t5\t9')
        eq(bazaar.bazaarState.stars[9], true)
        answer('star\t9\t0')
        answer('star\t7\t1')
        eq(bazaar.bazaarState.stars[9], nil)
        eq(bazaar.bazaarState.stars[7], true)
        answer('stars')
        eq(next(bazaar.bazaarState.stars), nil)
        answer('placed\t5\t1\t301\t90')
        eq(bazaar.bazaarState.answers.placed.leads, true)
        eq(bazaar.bazaarState.answers.placed.reserved, 90)
        answer('withdrawn\t5\t50')
        eq(bazaar.bazaarState.answers.withdrawn.returned, 50)
        answer('problem\tbid\ttoo-low\t57')
        local problem = bazaar.bazaarState.answers.problem
        eq(problem.verb .. ' ' .. problem.key .. ' ' .. problem.number, 'bid too-low 57')
        answer('problem\tlist\tdisabled')
        eq(bazaar.bazaarState.answers.problem.number, 0)
    end)
    test('the details of a character', function()
        answer('details\t5\tgems\t0\t1\t2\t100', 'gem\t2\t1\t4\t3\t9\t0\t24\t1', 'gem\t0\t0\t7\t2', 'dance\t1')
        local details = bazaar.bazaarState.answers.details
        eq(details.id .. ' ' .. details.section .. ' ' .. details.total, '5 gems 2')
        eq(#details.entries, 2)
        eq(details.entries[1].isActive, true)
        eq(details.entries[1].mod3 .. ' ' .. details.entries[1].grade3, '24 1')
        eq(details.entries[2].mod2, '')
        eq(bazaar.bazaarDetailsText(7, 'store-items', 2, 'golden legs'), 'details\t7\tstore-items\t2\tgolden legs')
    end)
    test('the mods of a gem of any vocation', function()
        local wheel = modules.game_wheel
        for vocation, name in pairs({ [8] = 'Guardian Gem', [3] = 'Marksman Gem', [5] = 'Sage Gem', [6] = 'Mystic Gem' }) do
            local id, found = wheel.describeGem(vocation, 1)
            eq(found, name)
            assert(id > 0)
        end
        assert(wheel.describeGem(10, 2))
        eq(wheel.describeGem(0, 1), nil)
        assert(wheel.describeGemMod(8, 0, false, 3):find('1.5%', 1, true), wheel.describeGemMod(8, 0, false, 3))
        assert(wheel.describeGemMod(8, 8, true, 0) ~= '', 'of its vocation')
        eq(wheel.describeGemMod(5, 8, true, 0), '')
        eq(wheel.describeGemMod(5, 999, false, 0), '')
    end)
    test('what is not known is left alone', function()
        answer('dance\t1')
        answer('')
        answer('item\t1\t2\t3')
        answer('list', 'item\t1\t2\t3')
        eq(#bazaar.bazaarState.answers.list.entries, 0)
    end)
    -- The same texts that the server reads in its tests (crates/kinetix-protocol/src/sales.rs).
    test('requests as the server reads them', function()
        eq(bazaar.bazaarListText(0, {}), 'list\t0\tend\t0\t255\t0\t0\t0\t0\t255\t0\t0\t0\t0\t0\t0\t0\t0\t0\t')
        eq(bazaar.bazaarListText(2, { order = 'level', descending = true, vocation = 4, level = { 100, 200 },
            price = { 0, 5000 }, skill = 3, skillLevel = { 90, 0 }, magic = { 0, 10 }, charm = { 1, 2 }, boss = { 3, 4 },
            byItem = true, search = 'golden legs' }),
            'list\t2\tlevel\t1\t4\t100\t200\t0\t5000\t3\t90\t0\t0\t10\t1\t2\t3\t4\t1\tgolden legs')
        eq(bazaar.bazaarHistoryText(1, 'sold', { descending = true, search = 'fox' }),
            'history\t1\tsold\tend\t1\t255\t0\t0\t0\t0\t255\t0\t0\t0\t0\t0\t0\t0\t0\t0\tfox')
        eq(bazaar.WindowText.request('watch', 7, true), 'watch\t7\t1')
        eq(bazaar.WindowText.request('bid', 7, 999999999), 'bid\t7\t999999999')
    end)
    test('another server starts from nothing', function()
        answer('rules', 'enabled\t1', 'bids\t1')
        bazaar.onGameEnd()
        eq(bazaar.isBazaarEnabled(), false)
        eq(bazaar.bazaarState.answers.list, nil)
    end)
end

-- the window, with a simulated session
local RECORD = 'records/zz_bazaar.txt'
local NOW = os.time()
local DAY = 86400
local RULES = { 'rules', 'enabled\t1', 'bids\t1', 'reserve\t10\t51', 'highest-bid\t999999999', 'payment-days\t7',
    'most-watched\t100' }
local ANY_LIST = 'list\t0\tend\t0\t255\t0\t0\t0\t0\t255\t0\t0\t0\t0\t0\t0\t0\t0\t0\t'
local ANY_HISTORY = 'history\t0\tany\tend\t1\t255\t0\t0\t0\t0\t255\t0\t0\t0\t0\t0\t0\t0\t0\t0\t'
local bazaar
local sent = {}
local locale

local function answer(...) bazaar.onBazaarAnswer(nil, 234, table.concat({ ... }, '\n')) end
local function row(...) return table.concat({ ... }, '\t') end
local function window() return rootWidget:getChildById('bazaarWindow') end
local TABS = { 'list', 'history', 'details', 'bids', 'mine', 'watched' }
local function tab(number) return window().content:getChildById(TABS[number]) end
local function cards(number) return tab(number).frame.list:getChildren() end
local function getButton() return modules.game_mainpanel.getButton('bazaarButton') end
-- an auction and what the player has to do with it
local function own(id, name, state, price, hasBid, left, role, limit, reserved, due)
    return row('auction', id, name, 300, 8, 1, 131, 78, 69, 58, 76, 3, state, price, hasBid,
        state == 0 and NOW + 7500 or NOW - 2 * DAY, NOW + left, due and NOW + due or 0, role, limit, reserved)
end
local function coins(amount)
    g_game.getLocalPlayer():setResourceBalance(ResourceTypes.COIN_TRANSFERRABLE, amount)
end
-- the dialog with this style
local function find(style)
    for _, child in ipairs(rootWidget:getChildren()) do
        if child:getStyleName() == style and not child:isDestroyed() then return child end
    end
end
local function box() return find('MessageBoxWindow') end
local function press(text)
    for _, child in ipairs(box():recursiveGetChildren()) do
        if child:getClassName() == 'UIButton' and child:getText() == tr(text) then return signalcall(child.onClick, child) end
    end
    error('no button ' .. text)
end
local function boxText()
    local texts = {}
    for _, child in ipairs(box():recursiveGetChildren()) do texts[#texts + 1] = child:getText() end
    return table.concat(texts, ' ')
end
local function shot(name)
    step(function() g_app.doScreenshot('wtest_bazaar_' .. name .. '_' .. locale .. '.png') end)
end
-- id, name, level, vocation, sex, look; state, price, has a bid, ends in; role
local function auction(id, name, level, vocation, sex, look, state, price, hasBid, left, role)
    return row('auction', id, name, level, vocation, sex, look, 78, 69, 58, 76, 3, state, price, hasBid, NOW - 2 * DAY, NOW + left, 0,
        role, 0, 0)
end
local function sales(kind, page, pages, total, isPast)
    local lines = { row(kind, page, pages, total, NOW) }
    local function add(...) for _, line in ipairs({ ... }) do lines[#lines + 1] = line end end
    local sign = isPast and -1 or 1
    add(auction(5, 'Fox Hunter', 1234, 8, 1, 131, isPast and 3 or 1, 125000, 1, sign * (DAY + 7300), 2),
        'item\t3364\t0\t1', 'item\t3366\t2\t1', 'item\t3035\t0\t250', 'item\t3043\t0\t12',
        'text\t0\tAxe Fighting: 120 (Loyalty bonus not included)', 'store\t3035\t1', 'text\t2\tAchievement "Fire Lighter" accomplished',
        'text\t3\t300 dust', 'text\t1\tA very long argument that does not fit in half of a card at all')
    add(auction(6, 'Ana', 8, 0, 0, 136, isPast and 3 or 1, 57, 0, sign * 7500, 0))
    add(auction(7, 'Wizard With The Longest Name', 99999, 10, 1, 130, isPast and 4 or 1, 999999999, 1, sign * 65, 1),
        'item\t3364\t0\t1', 'text\t3\t300 dust')
    add(auction(8, 'Old Druid', 300, 6, 0, 138, isPast and 2 or 1, 4000, 1, sign * 3, 0), 'item\t3035\t0\t100')
    for i = 1, 21 do
        add(auction(100 + i, 'Hunter Number ' .. i, 100 + i, 3, 1, 129, isPast and 3 or 1, 100 * i, i % 2, sign * i * DAY, 0))
    end
    return unpack(lines)
end

step(function()
    talk()
    g_minimap.saveOtmm = function() end -- the explored minimap of the user stays as it is
    g_game.setClientVersion(g_game.getFixedClientVersion())
    g_game.setProtocolVersion(1540)
    if EnterGame and EnterGame.hide then EnterGame.hide() end
    local file = assert(io.open(RECORD, 'w'))
    file:write('< 100 0017' .. '01000010' .. '3200' .. ('0300000080'):rep(3) .. '0000' .. '0000' .. '1900' .. '00' ..
        '0F\n< 200000 1D\n')
    file:close()
    g_game.playRecord('zz_bazaar.txt')
end)
step(function() end)
step(function()
    os.remove(RECORD)
    bazaar = modules.game_bazaar
    bazaar.sendBazaarText = function(text) sent[#sent + 1] = text end
    for _, child in ipairs(rootWidget:getChildren()) do
        if child ~= modules.game_interface.getRootPanel() then child:hide() end
    end
    test('session', function() eq(g_game.isOnline(), true) end)
end)

-- each section: how it is drawn, what the server says, how many are drawn, pages and total
local function many(count, line)
    local lines = {}
    for i = 1, count do lines[i] = line(i) end
    return lines
end
local GENERAL = { 'fact\thealth\t18565\t0', 'fact\tmana\t6215\t0', 'fact\tcapacity\t31320\t0', 'fact\texperience\t31234567890\t0',
    'fact\tgold\t1234567890\t0', 'fact\tblessings\t5\t7', 'fact\ttitles\t12\t0', 'fact\tachievement-points\t789\t0',
    'fact\tcharm-expansion\t1\t0', 'fact\tcharm-points\t1200\t25000', 'fact\tcharm-echoes\t100\t2400', 'fact\tboss-points\t4500\t0',
    'fact\tanimus\t45\t0', 'fact\tareas\t20\t89', 'fact\tpromotion-points\t950\t0', 'fact\tbonus-promotion-points\t50\t0',
    'fact\tdust\t75\t225', 'fact\tstreak\t321\t0', 'fact\tprey-cards\t50\t0', 'fact\tprey-slots\t1\t0',
    'fact\thunting-points\t123456\t0', 'fact\tweekly-expansion\t0\t0', 'fact\tbounty-points\t4000\t0', 'fact\tbounty-rerolls\t3\t10',
    'fact\ttalisman-damage\t10\t650', 'fact\ttalisman-leech\t2\t350', 'fact\ttalisman-loot\t0\t250',
    'fact\ttalisman-bestiary\t5\t1000', 'fact\thirelings\t2\t0', 'fact\thireling-jobs\t3\t0', 'fact\tsomething-new\t3\t0',
    'skill\t0\t12\t4512', 'skill\t1\t20\t0', 'skill\t2\t10\t0', 'skill\t3\t15\t9999', 'skill\t4\t125\t8021', 'skill\t5\t30\t100',
    'skill\t6\t118\t3300', 'skill\t7\t45\t1000' }
local DETAILS = {
    { 'general', 'facts', GENERAL, 2 },
    { 'items', 'slots', many(160, function(i)
        return row('item', ({ 3364, 3366, 3035, 3031, 3043 })[i % 5 + 1], i % 5 < 2 and i % 11 or 0, ({ 1, 1, 250, 1534000, 12 })[i % 5 + 1])
    end), nil, 3, 400 },
    { 'store-items', 'slots', { 'item\t28559\t0\t2', 'item\t23398\t0\t1' } },
    { 'outfits', 'tiles', many(12, function(i) return row('look', 127 + i, i % 4, 'Outfit With A Long Name ' .. i) end) },
    { 'mounts', 'tiles', { 'look\t368\t0\tWidow Queen', 'look\t369\t0\tRacing Bird' } },
    { 'familiars', 'tiles', { 'look\t991\t0\tSkullfrost' } },
    { 'blessings', 'rows', { 'blessing\t1\tTwist of Fate', 'blessing\t2\tThe Wisdom of Solitude', 'blessing\t1\tThe Spark of the Phoenix',
        'blessing\t0\tThe Fire of the Suns', 'blessing\t1\tThe Spiritual Shielding', 'blessing\t0\tThe Embrace of Tibia',
        'blessing\t0\tHeart of the Mountain', 'blessing\t3\tBlood of the Mountain' } },
    { 'imbuements', 'rows', { 'imbuement\t3\tPowerful Strike', 'imbuement\t30\tPowerful Void' } },
    { 'charms', 'rows', { 'charm\t0\t3\t1800\t1\tWound', 'charm\t22\t1\t600\t1\tCarnage', 'charm\t10\t2\t225\t0\tNumb' } },
    { 'bestiary', 'rows', { 'beast\t21\t4\t1234\tRat', 'beast\t35\t2\t99\tDemon', 'beast\t34\t1\t1\tDragon' } },
    { 'animus', 'tiles', { 'animus\t35\tDemon', 'animus\t34\tDragon' } },
    { 'bosstiary', 'rows', { 'boss\t1759\t2\t3\t7\tGaz\'haragoth', 'boss\t1969\t1\t0\t12\tScarlett Etzel' } },
    { 'gems', 'rows', { 'gem\t2\t1\t4\t3\t9\t0\t24\t1', 'gem\t1\t1\t18\t2\t30\t1', 'gem\t0\t0\t7\t2', 'gem\t2\t0\t1\t0\t12\t0\t2\t3' } },
    { 'proficiency', 'rows', { 'weapon\t3364\t5\t7\t123456\t0\t5', 'weapon\t3366\t7\t7\t99999999\t1\t7' } },
    { 'map', 'rows', { 'area\t100\tAnkrahmun', 'area\t45\tEdron' } },
    { 'quests', 'rows', { 'quest\t1\tThe Inquisition', 'quest\t0\tWrath of the Emperor' } },
    { 'titles', 'rows', { 'title\tGold Hoarder\tEarned at least 1,000,000 gold.', 'title\tGlobetrotter\tDiscovered all the areas there are in the whole world and told everybody about it without end.' } },
    { 'achievements', 'rows', { 'achievement\t1\t3\tAllow Cookies?\tWith a perfectly harmless smile you fooled all of those wisecrackers into eating your exploding cookies. Consider a boy or girl scout outfit next time.' } },
    { 'hirelings', 'rows', { 'hireling\t1\t1108\t10\t20\t30\t40\tBob', 'job\tbanker', 'job\tcooker', 'dress\t1\tDragon Dress' } },
}

local function tour(name)
    step(function()
        locale = name
        modules.client_locales.setLocale(name)
        sent = {}
        bazaar.bazaarState.hasStars = false
        test(name .. ' switched off, no button', function()
            answer('rules', 'enabled\t0')
            eq(getButton(), nil)
            bazaar.show()
            eq(window(), nil)
        end)
        test(name .. ' the button asks for the list', function()
            answer(unpack(RULES))
            assert(getButton(), 'no button')
            bazaar.toggle()
            eq(window():isVisible(), true)
            eq(getButton():isOn(), true)
            eq(#sent, 1)
            eq(sent[1], ANY_LIST)
            eq(tab(1).frame.empty:isVisible(), true)
        end)
        test(name .. ' the cards', function()
            answer(sales('list', 0, 2, 26))
            local list = cards(1)
            eq(#list, 25)
            eq(list[1].name:getText(), 'Fox Hunter')
            eq(list[1].arguments:getChildCount(), 5)
            eq(list[1].own:isVisible(), true)
            eq(list[2].arguments:isVisible(), false)
            eq(list[2]:getHeight(), 84)
            eq(list[1].bidButton:isVisible(), true)
            eq(list[3].bidButton:isVisible(), false, 'the own one')
            eq(list[3].withdrawButton:isVisible(), false, 'has a bid')
            eq(list[1].star:isVisible(), false, 'not known yet')
            eq(list[1].items:getChildByIndex(2).item:getItemId(), 3366)
            eq(list[2].facts.price.label:getText(), tr('Minimum Bid') .. ':')
            eq(list[2].facts.status.value:getText():sub(1, 3), '2h ')
            eq(tab(1).pager:isVisible(), true)
            eq(tab(1).frame.empty:isVisible(), false)
        end)
        test(name .. ' the stars come after the list', function()
            eq(sent[2], 'stars')
            answer('stars\t6')
            eq(cards(1)[1].star:isVisible(), true)
            eq(cards(1)[1].star:isOn(), false)
            eq(cards(1)[2].star:isOn(), true)
        end)
    end)
    shot('list')
    step(function()
        test(name .. ' another page', function()
            tab(1).pager.forward:onClick()
            eq(sent[#sent], (ANY_LIST:gsub('^list\t0', 'list\t1')))
            answer(row('list', 1, 2, 26, NOW), auction(30, 'Last One', 20, 4, 1, 131, 1, 60, 0, DAY, 0))
            eq(#cards(1), 1)
            eq(cards(1)[1].name:getText(), 'Last One')
            eq(cards(1)[1].own:isVisible(), false)
            eq(cards(1)[1].items:getChildByIndex(1).item:getItemId(), 0)
        end)
        test(name .. ' what is seen without reading', function()
            local card = cards(1)[1]
            eq(card.vocation:isVisible(), true)
            eq(card.details:getText():find(card.vocation:getTooltip(), 1, true) ~= nil, true)
            for _, row in ipairs(tab(1).filters.rows:getChildren()) do
                if row.icon and row:isVisible() then
                    eq(row.icon.image:getImageSource() ~= '', true, row:getId())
                    eq((row:getTooltip() or '') ~= '', true, row:getId())
                end
            end
        end)
        test(name .. ' the coins of the account', function()
            local player = g_game.getLocalPlayer()
            local all, transferable, reserved = window().coins, window().transferable, window().reserved
            player:setResourceBalance(ResourceTypes.COIN_NORMAL, 1500)
            player:setResourceBalance(ResourceTypes.COIN_AUCTION, 90)
            coins(1000)
            eq(transferable:getText(), '1,000')
            eq(reserved:getText(), '90')
            eq(all:getText() ~= '0', true)
            eq(reserved:getTooltip():find(tr('Reserved Tibia Coins'), 1, true), 1)
        end)
        test(name .. ' the button to sell opens the window of it', function()
            window().sellButton:onClick()
            eq(find('CharacterTradeWindow') ~= nil, true)
        end)
    end)
    step(function()
        test(name .. ' and this one waits behind it', function()
            eq(UIDialogStack.isCovered(window()), true)
            modules.game_charactertrade.hide()
        end)
    end)
    step(function()
        test(name .. ' and comes back', function() eq(UIDialogStack.isCovered(window()), false) end)
        test(name .. ' filters, one request at a time', function()
            local count = #sent
            tab(1).filters.rows.vocation.choice:setCurrentIndex(2)
            eq(#sent, count + 1)
            eq(sent[#sent], (ANY_LIST:gsub('255', '4', 1)))
            tab(1).filters.rows.skill.choice:setCurrentIndex(4)
            tab(1).direction:setCurrentIndex(2)
            tab(1).order:setCurrentIndex(4)
            eq(#sent, count + 1, 'waits')
            answer('list\t0\t1\t0\t' .. NOW)
            eq(#sent, count + 2, 'the last one')
            eq(sent[#sent], 'list\t0\tlevel\t1\t4\t0\t0\t0\t0\t3\t0\t0\t0\t0\t0\t0\t0\t0\t0\t')
            answer('list\t0\t1\t0\t' .. NOW)
            eq(#sent, count + 2)
            eq(tab(1).frame.empty:getText(), tr('No auctions found.'))
            eq(tab(1).frame.empty:isVisible(), true)
            eq(tab(1).pager:isVisible(), true)
            eq(tab(1).pager.last:isEnabled(), false)
        end)
        test(name .. ' what is typed', function()
            sent = {}
            local rows = tab(1).filters.rows
            eq(rows.skillLevel.from:isEnabled(), true)
            rows.level.from:setText('200')
            rows.level.to:setText('100')
            rows.searchBy.byItem:onClick()
            window():recursiveGetChildById('search'):setText(' golden legs ')
            eq(#sent, 0)
        end)
    end)
    step(function() end)
    step(function()
        test(name .. ' a range that makes no sense is not asked for', function()
            eq(#sent, 0)
            eq(tab(1).filters.rows.level.from:isOn(), true)
            tab(1).filters.rows.level.to:setText('900')
        end)
    end)
    step(function() end)
    step(function()
        test(name .. ' it is asked for once the player stops', function()
            eq(#sent, 1)
            eq(sent[1], 'list\t0\tlevel\t1\t4\t200\t900\t0\t0\t3\t0\t0\t0\t0\t0\t0\t0\t0\t1\tgolden legs')
            eq(tab(1).filters.rows.level.from:isOn(), false)
            answer('list\t0\t1\t0\t' .. NOW)
        end)
    end)
    shot('filters')
    -- what a character has: one step for each section, as its picture is taken
    step(function()
        tab(1).filters.clearButton:onClick()
        answer(sales('list', 0, 2, 26))
        sent = {}
        cards(1)[1].detailsButton:onClick()
        test(name .. ' the details open', function()
            eq(sent[1], 'details\t5\tgeneral\t0\t')
            eq(tab(1):isVisible(), false)
            eq(tab(3):isVisible(), true)
            eq(window().backButton:isVisible(), true)
            eq(tab(3).card.name:getText(), 'Fox Hunter')
            eq(tab(3).search:isVisible(), false)
        end)
    end)
    for _, section in ipairs(DETAILS) do
        step(function()
            local id, shape, lines, count = section[1], section[2], section[3], section[4]
            if id ~= 'general' then
                sent = {}
                tab(3).sections.list:getChildById(id):onClick()
                test(name .. ' asks for ' .. id, function() eq(sent[1], 'details\t5\t' .. id .. '\t0\t') end)
            end
            answer(row('details', 5, id, 0, section[5] or 1, section[6] or #lines, NOW), unpack(lines))
            test(name .. ' shows ' .. id, function()
                eq(tab(3).frame[shape]:isVisible(), true)
                eq(tab(3).frame[shape]:getChildCount(), count or #lines)
                eq(tab(3).frame.empty:isVisible(), false)
                -- also with a single page: its place is never empty
                local pager, hasMore = tab(3).pager, (section[5] or 1) > 1
                eq(pager:isVisible(), true)
                eq(pager.label:getText(), '1 / ' .. (section[5] or 1))
                eq(pager.forward:isEnabled(), hasMore)
                eq(pager.first:isEnabled(), false)
                eq(tab(3).sections.list:getChildById(id).icon.image:getImageSource() ~= '', true)
                local first = tab(3).frame[shape]:getChildByIndex(1)
                if id == 'store-items' then
                    -- furniture says what it is, not that it is packed
                    eq(first.item:getItemId(), 28559)
                    eq(first:getTooltip():find(tr('Decoration: can be put up in an own house.'), 1, true) ~= nil, true)
                elseif id == 'items' then
                    eq(first:getTooltip():find(tr('Tier %d', 1), 1, true) ~= nil, true)
                elseif shape == 'tiles' then
                    eq((first:getTooltip() or '') ~= '', true)
                elseif shape == 'rows' then
                    eq(first.name:getText() ~= '', true)
                end
            end)
        end)
        shot('details_' .. section[1])
    end
    step(function()
        test(name .. ' a page and a search', function()
            tab(3).sections.list:getChildById('items'):onClick()
            answer(row('details', 5, 'items', 0, 3, 400, NOW), 'item\t3364\t0\t1')
            sent = {}
            tab(3).pager.forward:onClick()
            eq(sent[1], 'details\t5\titems\t1\t')
            answer(row('details', 5, 'items', 1, 3, 400, NOW), 'item\t3364\t0\t1')
            tab(3).search:setText(' legs ')
            eq(#sent, 1)
        end)
    end)
    step(function() end)
    step(function()
        test(name .. ' it is looked for once the player stops', function()
            eq(sent[2], 'details\t5\titems\t0\tlegs')
            answer(row('details', 5, 'items', 0, 1, 0, NOW))
            eq(tab(3).frame.empty:getText(), tr('Nothing found.'))
            eq(tab(3).pager.label:getText(), '1 / 1')
        end)
        test(name .. ' only the last section matters', function()
            sent = {}
            for _, id in ipairs({ 'map', 'quests', 'titles' }) do
                tab(3).sections.list:getChildById(id):onClick()
            end
            eq(#sent, 1)
            answer(row('details', 5, 'map', 0, 1, 1, NOW), 'area\t50\tEdron')
            eq(tab(3).frame.rows:getChildCount(), 0, 'of another section')
            eq(sent[2], 'details\t5\ttitles\t0\t')
            answer(row('details', 5, 'titles', 0, 1, 0, NOW))
            eq(tab(3).frame.empty:getText(), tr('This character has none.'))
        end)
        test(name .. ' the auction ended meanwhile', function()
            tab(3).sections.list:getChildById('gems'):onClick()
            answer('problem\tdetails\tclosed')
            eq(window().problem:getText(), tr('This auction is over.'))
        end)
        test(name .. ' back to the list', function()
            tab(3).sections.list:getChildById('map'):onClick()
            sent = {}
            window().backButton:onClick()
            eq(tab(3):isVisible(), false)
            eq(tab(1):isVisible(), true)
            eq(window().backButton:isVisible(), false)
            eq(window().problem:isVisible(), false)
            -- the answer of what was closed comes first
            eq(#sent, 0)
            answer(row('details', 5, 'map', 0, 1, 1, NOW), 'area\t50\tEdron')
            eq(sent[1], ANY_LIST)
            answer(sales('list', 0, 2, 26))
            eq(#cards(1), 25)
        end)
    end)
    step(function()
        test(name .. ' cleared', function()
            sent = {}
            tab(1).filters.clearButton:onClick()
            eq(#sent, 1)
            eq(sent[1], ANY_LIST)
            eq(tab(1).filters.rows.skillLevel.from:isEnabled(), false)
        end)
        test(name .. ' too much is asked again, the rest is told', function()
            answer('problem\tlist\tbusy')
            eq(window().problem:isVisible(), false)
            tab(1).order:setCurrentIndex(5)
            eq(#sent, 2)
            answer('problem\tlist\tlater')
            eq(window().problem:isVisible(), true)
            tab(1).order:setCurrentIndex(1)
            answer(sales('list', 0, 2, 26))
            eq(window().problem:isVisible(), false)
        end)
        test(name .. ' history', function()
            sent = {}
            window().tabBar:selectTab('history')
            eq(sent[1], ANY_HISTORY)
            eq(tab(1):isVisible(), false)
            eq(tab(2).filters.rows.searchBy:isVisible(), false)
            answer(sales('history', 0, 2, 26, true))
            local list = cards(2)
            eq(#list, 25)
            eq(list[1].own:getText(), tr('You won this auction.'))
            eq(list[1].facts.status.value:getText(), tr('Sold'))
            eq(list[2].facts.status.value:getText(), tr('Not sold'))
            eq(list[3].facts.status.value:getText(), tr('Cancelled'))
            eq(list[4].facts.status.value:getText(), tr('Processing'))
        end)
    end)
    shot('history')
    step(function()
        test(name .. ' what became of it', function()
            tab(2).filters.rows.ending.choice:setCurrentIndex(3)
            eq(sent[#sent], (ANY_HISTORY:gsub('any', 'unsold')))
            window().tabBar:selectTab('list')
            local count = #sent
            answer('history\t0\t1\t0\t' .. NOW)
            eq(#cards(2), 0)
            eq(#sent, count + 1, 'the tab asked for meanwhile')
            eq(sent[#sent], ANY_LIST)
        end)
        test(name .. ' closed, it asks for nothing', function()
            bazaar.toggle()
            eq(window():isVisible(), false)
            local count = #sent
            answer(sales('list', 0, 2, 26))
            eq(#sent, count)
            bazaar.toggle()
            eq(#sent, count + 1)
            answer(sales('list', 0, 2, 26))
            answer('stars\t6')
        end)
    end)
    step(function()
        coins(1000)
        test(name .. ' a bid asks how the auction is now', function()
            sent = {}
            cards(1)[2].bidButton:onClick()
            eq(sent[1], 'auction\t6')
            answer(row('auction', 0, 1, 1, NOW), own(6, 'Ana', 1, 57, 0, DAY, 0, 0, 0))
            local dialog = find('BazaarBidDialog')
            eq(dialog.limit:getText(), '57')
            eq(dialog.facts.reserve.value:getText(), '51')
            eq(dialog.okButton:isEnabled(), true)
        end)
    end)
    shot('bid')
    step(function()
        test(name .. ' what may be bid', function()
            local dialog = find('BazaarBidDialog')
            local function try(text, isRight, reserve)
                dialog.limit:setText(text)
                eq(dialog.okButton:isEnabled(), isRight, text)
                eq(dialog.problem:getText() == '', isRight, text)
                if reserve then eq(dialog.facts.reserve.value:getText(), reserve) end
            end
            try('', false)
            try('0', false)
            try('56', false)
            try('10010', false, '1,001')
            try('10000', true, '1,000')
            try('2000', true, '200')
            sent = {}
            dialog.okButton:onClick()
            eq(find('BazaarBidDialog'), nil)
            eq(#sent, 0, 'asks first')
        end)
    end)
    shot('confirm')
    step(function()
        test(name .. ' a bid goes on though the list is asked for', function()
            eq(box().title:getText(), tr('Confirm Bid'))
            window().tabBar:selectTab('history')
            eq(sent[1]:sub(1, 9), 'history\t0')
            press('Yes')
            tab(2).pager:setPage(0, 9)
            tab(2).pager.forward:onClick()
            eq(#sent, 1)
            answer('history\t0\t1\t0\t' .. NOW)
            eq(sent[2], 'bid\t6\t2000', 'before the page')
            answer('placed\t6\t1\t57\t200')
            eq(sent[3]:sub(1, 9), 'history\t1')
            eq(#sent, 3, 'once')
        end)
    end)
    shot('placed')
    step(function()
        test(name .. ' not the highest, and refused', function()
            press('Ok')
            answer('history\t0\t1\t0\t' .. NOW)
            for _, case in ipairs({ { 'placed\t6\t0\t2001\t0', '2,001' }, { 'problem\tbid\ttoo-low\t301', '301' },
                { 'problem\tbid\tclosed\t0', tr('This auction is over.') }, { 'problem\tbid\tdisabled', '' } }) do
                local limit = { role = 0, id = 6, name = 'Ana', state = 1, endAt = NOW + DAY, limit = 0, reserved = 0, price = 57 }
                bazaar.bidInBazaar(limit)
                eq(sent[#sent], 'auction\t6')
                answer(row('auction', 0, 1, 1, NOW), own(6, 'Ana', 1, 57, 0, DAY, 0, 0, 0))
                find('BazaarBidDialog').okButton:onClick()
                press('Yes')
                eq(sent[#sent], 'bid\t6\t57')
                answer(case[1])
                assert(boxText():find(case[2], 1, true), boxText())
                press('Ok')
                answer('history\t0\t1\t0\t' .. NOW)
            end
        end)
        test(name .. ' who leads raises the own limit', function()
            local sale = { role = 2, limit = 900, reserved = 90, price = 301, hasBid = true }
            eq(bazaar.bazaarLowestBid(sale), 901)
            eq((bazaar.checkBazaarBid(sale, 1000)), 10)
            eq(select(2, bazaar.checkBazaarBid(sale, 900)), 'too-low')
            eq(select(2, bazaar.checkBazaarBid(sale, 1000000000)), 'too-high')
        end)
        test(name .. ' over when it is asked for', function()
            bazaar.bidInBazaar({ id = 6 })
            answer(row('auction', 0, 1, 1, NOW), own(6, 'Ana', 2, 57, 1, -5, 0, 0, 0))
            eq(find('BazaarBidDialog'), nil)
            assert(boxText():find(tr('This auction is over.'), 1, true))
            press('Ok')
            answer('history\t0\t1\t0\t' .. NOW)
        end)
        test(name .. ' busy: a bid waits and is sent again', function()
            sent = {}
            bazaar.watchInBazaar(9)
            answer('problem\twatch\tbusy')
            eq(#sent, 1)
        end)
    end)
    for _ = 1, 5 do step(function() end) end
    step(function()
        test(name .. ' the star', function()
            eq(#sent, 2)
            eq(sent[2], 'watch\t9\t1')
            answer('star\t9\t1')
            sent = {}
            window().tabBar:selectTab('watched')
            eq(sent[1], 'watched\t0')
            answer(row('watched', 0, 1, 2, NOW), own(6, 'Ana', 1, 57, 0, DAY, 0, 0, 0),
                own(9, 'Old Druid', 3, 4000, 1, -DAY, 0, 0, 0))
            eq(cards(6)[2].star:isOn(), true)
            eq(cards(6)[2].bidButton:isVisible(), false)
            cards(6)[2].star:onClick()
            cards(6)[2].star:onClick()
            eq(sent[2], 'watch\t9\t0')
            answer('star\t9\t0')
            eq(sent[3], 'watched\t0')
            eq(#sent, 3, 'one click counts')
            answer(row('watched', 0, 1, 1, NOW), own(6, 'Ana', 1, 57, 0, DAY, 0, 0, 0))
            eq(#cards(6), 1)
            cards(6)[1].star:onClick()
            answer('problem\twatch\ttoo-many\t100')
            assert(boxText():find('100', 1, true))
            press('Ok')
        end)
    end)
    shot('watched')
    step(function()
        test(name .. ' my bids', function()
            sent = {}
            window().tabBar:selectTab('bids')
            eq(sent[1], 'bids\t0')
            answer(row('bids', 0, 1, 5, NOW), own(1, 'Ana', 1, 301, 1, DAY, 2, 900, 90), own(2, 'Fox Hunter', 1, 5000, 1, 7500, 3, 4000, 0),
                own(3, 'Old Druid', 2, 4000, 1, -60, 2, 5000, 500, 7 * DAY), own(4, 'Bought One', 3, 4000, 1, -DAY, 2, 5000, 0),
                own(5, 'Lost One', 3, 4000, 1, -DAY, 3, 3000, 0))
            local list = cards(4)
            assert(list[1].own:getText():find('900', 1, true))
            eq(list[1].own:isOn(), false)
            eq(list[2].own:isOn(), true)
            eq(list[3].own:isOn(), true)
            eq(list[3].detailsButton:isVisible(), true)
            eq(list[4].own:getText(), tr('You won this auction.'))
            eq(list[4].detailsButton:isVisible(), false)
            eq(list[2].bidButton:isVisible(), true)
        end)
    end)
    shot('bids')
    step(function()
        test(name .. ' my auctions', function()
            sent = {}
            window().tabBar:selectTab('mine')
            eq(sent[1], 'mine\t0')
            answer(row('mine', 0, 1, 4, NOW), own(1, 'Waits', 0, 57, 0, 9 * DAY, 1, 0, 0), own(2, 'Without Bids', 1, 57, 0, DAY, 1, 0, 0),
                own(3, 'With Bids', 1, 900, 1, DAY, 1, 0, 0), own(4, 'Not Paid Yet', 2, 900, 1, -60, 1, 0, 0, 7 * DAY))
            local list = cards(5)
            eq(list[1].withdrawButton:isVisible(), true)
            eq(list[1].detailsButton:isVisible(), false)
            eq(list[1].facts.status.label:getText(), tr('Starts In') .. ':')
            eq(list[2].withdrawButton:isVisible(), true)
            eq(list[3].withdrawButton:isVisible(), false)
            eq(list[3].bidButton:isVisible(), false)
            eq(list[4].own:isOn(), false)
            list[1].withdrawButton:onClick()
            assert(boxText():find(tr('The fee is returned, as the auction has not begun yet.'), 1, true))
            press('No')
            eq(#sent, 1)
            list[2].withdrawButton:onClick()
            assert(boxText():find(tr('The fee is not returned, as the auction has already begun.'), 1, true))
            press('Yes')
            eq(sent[2], 'withdraw\t2')
            answer('withdrawn\t2\t50')
            assert(boxText():find('50', 1, true))
            press('Ok')
            eq(sent[3], 'mine\t0')
            answer(row('mine', 0, 1, 4, NOW), own(1, 'Waits', 0, 57, 0, 9 * DAY, 1, 0, 0), own(2, 'Without Bids', 1, 57, 0, DAY, 1, 0, 0),
                own(3, 'With Bids', 1, 900, 1, DAY, 1, 0, 0), own(4, 'Not Paid Yet', 2, 900, 1, -60, 1, 0, 0, 7 * DAY))
        end)
    end)
    shot('mine')
    step(function()
        test(name .. ' a bid from the details', function()
            window().tabBar:selectTab('watched')
            answer(row('watched', 0, 1, 1, NOW), own(6, 'Ana', 1, 57, 0, DAY, 0, 0, 0))
            cards(6)[1].detailsButton:onClick()
            answer(row('details', 6, 'general', 0, 1, 0, NOW))
            eq(tab(3).card.bidButton:isVisible(), true)
            tab(3).card.bidButton:onClick()
            answer(row('auction', 0, 1, 1, NOW), own(6, 'Ana', 1, 57, 0, DAY, 0, 0, 0))
            find('BazaarBidDialog').okButton:onClick()
            press('Yes')
            answer('placed\t6\t1\t57\t51')
            press('Ok')
            eq(sent[#sent], 'auction\t6')
            answer(row('auction', 0, 1, 1, NOW), own(6, 'Ana', 1, 57, 1, DAY, 2, 57, 51))
            eq(tab(3).card.facts.price.label:getText(), tr('Current Bid') .. ':')
            window().backButton:onClick()
            answer(row('watched', 0, 1, 1, NOW), own(6, 'Ana', 1, 57, 1, DAY, 2, 57, 51))
        end)
        test(name .. ' closed, its dialogs go too', function()
            bazaar.bidInBazaar({ id = 6 })
            answer(row('auction', 0, 1, 1, NOW), own(6, 'Ana', 1, 57, 0, DAY, 0, 0, 0))
            assert(find('BazaarBidDialog'))
            bazaar.toggle()
            eq(find('BazaarBidDialog'), nil)
        end)
        test(name .. ' the news of the server', function()
            local isPt = name == 'pt'
            for text, translated in pairs({
                ['You were outbid in the auction of The Fox. The current bid is 1301 Tibia Coins.'] =
                    'Seu lance no leil\227o de The Fox foi superado. O lance atual \233 de 1301 Tibia Coins.',
                ['Fox was sold for 950 Tibia Coins. You received 836 of them.'] = 'Fox foi vendido por 950 Tibia Coins. Voc\234 recebeu 836.',
                ['Nobody bid for Fox. The character is back in your account.'] =
                    'Ningu\233m deu lance em Fox. O personagem voltou para a sua conta.',
            }) do
                eq(trServerMessage(text), isPt and translated or text)
            end
            for _, one in ipairs({
                'You bought Fox for 57 Tibia Coins. The character is now in your account.',
                'You won the auction of Fox for 950 Tibia Coins, but you do not have enough of them. ' ..
                    'The payment is taken as soon as you do, within 7 days.',
                'You did not pay for Fox in time. The auction was cancelled and what was reserved for your bid is lost.',
                'The auction of Fox ended at 57 Tibia Coins. You receive your share once the buyer has paid.',
                'The buyer of Fox did not pay in time. The character is back in your account and the fee was returned.',
                'The auction of Fox was cancelled. Your reserved Tibia Coins were returned.',
            }) do
                eq(trServerMessage(one) ~= one, isPt, one)
            end
        end)
    end)
    step(function()
        test(name .. ' the Store has a button to it', function()
            modules.game_store.show()
            eq(modules.game_store.getUI().btnBazaar:isVisible(), true)
        end)
    end)
    shot('store')
    step(function() modules.game_store.getUI():hide() end)
end

local original
step(function() original = modules.client_locales.getCurrentLocale().name end)
tour('en')
tour('pt')
step(function()
    modules.client_locales.setLocale(original)
    test('times', function()
        eq(bazaar.bazaarTimeLeft(2 * DAY + 3 * 3600 + 5), '2d 3h')
        eq(bazaar.bazaarTimeLeft(3 * 3600 + 125), '3h 2min')
        eq(bazaar.bazaarTimeLeft(125), '2min 5s')
        eq(bazaar.bazaarTimeLeft(9), '9s')
        eq(bazaar.bazaarTimeLeft(0), tr('Ended'))
    end)
    test('logout', function()
        signalcall(g_game.onGameEnd)
        eq(window(), nil)
        eq(getButton(), nil)
    end)
end)
step(function()
    g_logger.warning(string.format('LUATEST SUMMARY passed=%d failed=%d', passed, failed))
    scheduleEvent(function() g_app.exit() end, 500)
end)

function init()
    local i = 0
    local function nextStep()
        i = i + 1
        if steps[i] then
            local ok, err = pcall(steps[i])
            if not ok then test('step ' .. i, function() error(err, 0) end) end
            scheduleEvent(nextStep, 350)
        end
    end
    scheduleEvent(nextStep, 3000)
end
