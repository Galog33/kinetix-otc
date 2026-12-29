-- Misc Analyser and Bonus Analyser (extensions of the project): extended opcodes 231 and 232 through the real reader,
-- rows, times, menu, saved state, new session. Simulated session.
--   powershell -File tools\run_lua_tests.ps1 -Suite miscbonus
-- The captures wtest_miscbonus_*.png are checked by eye.

local passed, failed = 0, 0
local function report(name, ok, detail)
    if ok then passed = passed + 1; g_logger.info('LUATEST PASS ' .. name)
    else failed = failed + 1; g_logger.info('LUATEST FAIL ' .. name .. ' ' .. tostring(detail or '')) end
end
local function test(name, fn) report(name, pcall(fn)) end
local function eq(a, b, label)
    if a ~= b then error((label or 'value') .. ': expected ' .. tostring(b) .. ', got ' .. tostring(a), 2) end
end
local function has(text, part, label)
    if not tostring(text):find(part, 1, true) then
        error((label or 'text') .. ': "' .. part .. '" not in "' .. tostring(text) .. '"', 2)
    end
end

local RECORD = 'records/zz_miscbonus.txt'
local A = modules.game_analyser
local M, B = A.MiscAnalyser, A.BonusAnalyser
local steps, language, saved = {}, nil, {}
local function step(fn) steps[#steps + 1] = fn end
local function shot(name) step(function() end); step(function() g_app.doScreenshot('wtest_miscbonus_' .. name .. '.png') end); step(function() end) end

-- 0x32 u8 opcode, string16
local function extended(opcode, text)
    local hex = text:gsub('.', function(c) return string.format('%02X', c:byte()) end)
    return string.format('32%02X%02X%02X', opcode, #text % 256, math.floor(#text / 256)) .. hex
end
local function line(...) return table.concat({ ... }, '\t') end

local MISC = table.concat({
    line('C', 'Dodge', 3, 1250), line('C', 'Low Blow', 1240, 0), line('C', 'Wound', 0, 700),
    line('I', 'Vampirism', 88, 15400), line('I', 'Strike', 20, 0), line('U', 'Onslaught', 7, 0), line('U', 'Momentum', 2, 0),
    'garbage', line('Z', 'Unknown', 1, 1), line('C', 'Broken', 'x', 1), '',
}, '\n')
local BONUS = table.concat({
    line('E', 'Double Skill', 0, 4290, 86400, 1), line('E', 'Winterlight Solstice', 0, 9 * 86400 + 7200, 20 * 86400, 1),
    line('P', 'Kooldown-Aid', 36723, 1800, 3600, 1), line('P', 'wealth duplex', 36727, 600, 3600, 0),
    line('C', 'Kooldown-Aid', 36723, 80000, 86400, 1),
    line('F', 'blueberry cupcake', 28484, 599, 600, 1), line('F', 'lemon cupcake', 28486, 30, 600, 1),
    line('F', 'roasted dragon wings', 9081, 300, 600, 1), 'garbage', line('E', 'x', 1),
}, '\n')

local function place(id, x, height)
    local window = A.openedWindows[id]
    window:setParent(g_ui.getRootWidget())
    window:show(); window:open()
    window:setPosition({ x = x, y = 60 })
    window:setHeight(height)
    return window
end
local function section(owner, id) return owner.window.contentsPanel[id] end
local function rows(owner, id)
    local list = {}
    for _, row in ipairs(section(owner, id).rows:getChildren()) do
        list[#list + 1] = row.entryName:getText() .. '=' .. row.entryValue:getText()
    end
    return table.concat(list, '|')
end
local function configure(id)
    local button = A.openedWindows[id]:getChildById('contextMenuButton')
    signalcall(button.onClick, button, { x = 700, y = 120 })
    for _, w in ipairs(g_ui.getRootWidget():getChildren()) do
        if w:getClassName() == 'UIPopupMenu' then return w end
    end
    error('no menu')
end
local function choose(menu, text)
    for _, w in ipairs(menu:getChildren()) do
        if w:getText() == text then signalcall(w.onClick, w, { x = 700, y = 200 }); return end
    end
    error('no option ' .. text)
end

step(function()
    g_minimap.saveOtmm = function() end
    language = modules.client_locales.getCurrentLocale().name
    modules.client_locales.changeLocale('en')
end)
step(function()
    A = modules.game_analyser
    M, B = A.MiscAnalyser, A.BonusAnalyser
    g_game.setClientVersion(g_game.getFixedClientVersion())
    if EnterGame and EnterGame.hide then EnterGame.hide() end
    test('selector: the two buttons after Boss Cooldowns', function()
        local selector = A.analyserMiniWindow
        local before = selector:recursiveGetChildById('bossButton')
        before:getParent():getLayout():update()
        for _, id in ipairs({ 'miscButton', 'bonusButton' }) do
            local button = selector:recursiveGetChildById(id)
            eq(button:getY() - before:getY(), 22, id)
            before = button
        end
        eq(before:getText(), 'Bonus Analyser')
    end)
    test('misc empty: "No data yet" in the three sections', function()
        M:updateWindow(true)
        for _, id in ipairs({ 'charm', 'imbuement', 'itemUpgrade' }) do eq(rows(M, id), 'No data yet=', id) end
    end)
    test('bonus empty: the notice and no section', function()
        B:updateWindow(true)
        eq(B.window.contentsPanel.noBonus:isExplicitlyVisible(), true)
        eq(section(B, 'event'):isExplicitlyVisible(), false)
    end)
    place('miscButton', 300, 225); place('bonusButton', 500, 120)
end)
shot('vazio')
step(function()
    local file = assert(io.open(RECORD, 'w'))
    file:write('< 100 000F\n< 300 ' .. extended(231, MISC) .. '\n< 300 ' .. extended(232, BONUS) .. '\n< 400 1D\n< 200000 1D\n')
    file:close()
    g_game.playRecord('zz_miscbonus.txt')
end)
step(function() end); step(function() end); step(function() end)
step(function()
    assert(g_game.isOnline(), 'not online')
    os.remove(RECORD)
    g_map.getSpectators = function() return {} end
    -- the exit of a previous run saves the state again
    g_resources.deleteFile('/characterdata/' .. g_game.getLocalPlayer():getId() .. '/bonusanalyser.json')
    B:loadConfigJson()
    place('miscButton', 300, 225); place('bonusButton', 500, 520)
    M:updateWindow(true); B:updateWindow(true)
    test('misc: rows of the packet, most used first, bad lines ignored', function()
        eq(rows(M, 'charm'), 'Low Blow=1,240|Dodge=3')
        eq(rows(M, 'imbuement'), 'Vampirism=88|Strike=20')
        eq(rows(M, 'itemUpgrade'), 'Onslaught=7|Momentum=2')
        eq(section(M, 'charm').rows:getChildByIndex(2):getTooltip(), 'Dodge\nActivations: 3\nTotal value: 1,250')
        eq(section(M, 'imbuement').rows:getChildByIndex(2):getTooltip(), 'Strike\nActivations: 20')
    end)
    test('misc: a new packet adds up and reorders', function()
        M:onData(line('C', 'Dodge', 2000, 50) .. '\n' .. line('C', 'Wound', 1, 0) .. '\n')
        eq(rows(M, 'charm'), 'Dodge=2,003|Low Blow=1,240|Wound=1')
        eq(section(M, 'charm').rows:getChildByIndex(3):getTooltip(), 'Wound\nActivations: 1\nTotal value: 700')
    end)
    test('misc: session time', function()
        M.launchTime = g_clock.millis() - (3600 + 11 * 60) * 1000
        M:updateSession()
        eq(M.window.contentsPanel.sessionRow.session:getText(), '01:11h')
    end)
    test('bonus: rows of the packet, soonest first', function()
        eq(rows(B, 'event'), '-Double Skill=|-Winterlight Solstice=')
        eq(rows(B, 'potion'), '-Wealth Duplex=|-Kooldown-Aid=')
        eq(rows(B, 'potionCooldown'), '-Kooldown-Aid=')
        eq(B.window.contentsPanel.noBonus:isExplicitlyVisible(), false)
        eq(section(B, 'xpBoost'):isExplicitlyVisible(), false)
        has(rows(B, 'foodCooldown'), '-Roasted Dragon Wings=|-Blueberry Cupcake=')
        local row = section(B, 'event').rows:getChildByIndex(1)
        has(row.entryTime:getText(), '01:1'); eq(row:getHeight(), 30)
        has(section(B, 'potion').rows:getChildByIndex(1):getTooltip(), 'The time only runs as you gain experience.')
        eq(section(B, 'potion').rows:getChildByIndex(1).entryTime:getText(), '10:00')
    end)
    test('bonus: time formats', function()
        local f = B.formatTime
        eq(f(9 * 86400 + 7200), '9d 02h'); eq(f(86400), '1d 00h'); eq(f(86399), '23:59h'); eq(f(3600), '01:00h')
        eq(f(3599), '59:59'); eq(f(5), '00:05'); eq(f(-3), '00:00')
    end)
end)
step(function()
    saved.store, saved.daily = LocalPlayer.getStoreExpBoostTime, LocalPlayer.getDailyExpBoostTime
    local store, daily = 2700, 0
    LocalPlayer.getStoreExpBoostTime = function() return store end
    LocalPlayer.getDailyExpBoostTime = function() return daily end
    local rate = modules.game_skills.onExperienceRateChange
    local player = g_game.getLocalPlayer()
    test('bonus: XP boosts of the player, running, paused and without time', function()
        rate(player, ExperienceRate.XP_BOOST, 50); rate(player, ExperienceRate.STAMINA_MULTIPLIER, 150)
        rate(player, ExperienceRate.CALENDAR, 0); rate(player, ExperienceRate.DAILY_REWARD_BOOST, 0)
        B:updateWindow(true)
        eq(rows(B, 'xpBoost'), '-Store=+50%|-Stamina=+50%')
        local row = section(B, 'xpBoost').rows:getChildByIndex(1)
        has(row:getTooltip(), 'Store XP Boost\nTime left: 45min'); eq(row.entryTime:getText(), '45:00'); eq(row.entryBar:getPercent(), 75)
        -- a server with the base rate at 575x
        rate(player, ExperienceRate.BASE, 57500); rate(player, ExperienceRate.XP_BOOST, 28750)
        B:updateWindow(true)
        eq(rows(B, 'xpBoost'), '-Store=+50%|-Stamina=+50%')
        rate(player, ExperienceRate.BASE, 100)
        rate(player, ExperienceRate.XP_BOOST, 0); rate(player, ExperienceRate.STAMINA_MULTIPLIER, 50)
        B:updateWindow(true)
        eq(rows(B, 'xpBoost'), '-Store=Paused')
        store = 0; B:updateWindow(true)
        eq(section(B, 'xpBoost'):isExplicitlyVisible(), false)
        store = 2700; rate(player, ExperienceRate.XP_BOOST, 50); rate(player, ExperienceRate.STAMINA_MULTIPLIER, 150)
        B:updateWindow(true)
    end)
end)
shot('dados')
step(function()
    test('bonus: the lemon cooldown ended by itself', function()
        for _, entry in ipairs(B.entries) do
            if entry.itemId == 28486 then entry.endsAt = os.time() end
        end
        B:updateWindow(true)
        eq(rows(B, 'foodCooldown'), '-Roasted Dragon Wings=|-Blueberry Cupcake=')
    end)
    test('bonus: the arrow collapses and opens the section', function()
        local event = section(B, 'event')
        local open = event:getHeight()
        signalcall(event.header.onClick, event.header)
        eq(event:isCollapsed(), true); eq(event.header.arrow:isOn(), true); eq(event.rows:isExplicitlyVisible(), false)
        has(event.header.arrow:getImageSource(), 'arrow7x7-right')
        saved.open = open
    end)
    test('bonus: the menu hides a section', function()
        local menu = configure('bonusButton')
        choose(menu, 'Potion Cooldown')
        eq(section(B, 'potionCooldown'):isExplicitlyVisible(), false)
        eq(section(B, 'potion'):isExplicitlyVisible(), true)
    end)
end)
step(function() end)
step(function()
    test('bonus: a collapsed section takes less room', function()
        assert(section(B, 'event'):getHeight() < saved.open, section(B, 'event'):getHeight() .. ' x ' .. saved.open)
    end)
    test('bonus: state saved for the character and read again', function()
        B:saveConfigJson()
        B.hidden = {}; section(B, 'event'):setCollapsed(false)
        B:loadConfigJson()
        eq(B.hidden.potionCooldown, true); eq(B.hidden.potion, nil)
        eq(section(B, 'event'):isCollapsed(), true); eq(section(B, 'potion'):isCollapsed(), false)
        g_resources.writeFileContents('/characterdata/' .. g_game.getLocalPlayer():getId() .. '/bonusanalyser.json', '{bad')
        B:loadConfigJson()
        eq(B.hidden.potionCooldown, nil); eq(section(B, 'event'):isCollapsed(), false)
        section(B, 'event'):setCollapsed(true)
    end)
    test('bonus: asks the server when it opens and every 5 minutes after an answer', function()
        local real, sent = g_game.getProtocolGame, {}
        g_game.getProtocolGame = function() return { sendExtendedOpcode = function(_, opcode, text) sent[#sent + 1] = opcode .. text end } end
        local ok, err = pcall(function()
            B:request(); eq(table.concat(sent, ','), '232')
            B:checkTicks(); eq(#sent, 1)
            B.lastRequest = os.time() - 301; B:checkTicks(); eq(#sent, 2)
            B.answered = false; B.lastRequest = 0; B:checkTicks(); eq(#sent, 2, 'a server without the feature')
        end)
        g_game.getProtocolGame = real
        if not ok then error(err) end
    end)
    B.window:setHeight(200)
end)
shot('recolhido')
step(function()
    test('misc: Reset Data', function()
        choose(configure('miscButton'), 'Reset Data')
        eq(rows(M, 'charm'), 'No data yet='); eq(M.window.contentsPanel.sessionRow.session:getText(), '00:00h')
    end)
    test('moveChildAnalyser knows the two types', function()
        for _, kind in ipairs({ 'miscAnalyser', 'bonusAnalyser' }) do
            assert(A.moveChildAnalyser(kind, g_ui.getRootWidget(), 200, false), kind)
        end
    end)
    LocalPlayer.getStoreExpBoostTime, LocalPlayer.getDailyExpBoostTime = saved.store, saved.daily
    M:onData(line('U', 'Momentum', 2, 0))
    modules.client_locales.changeLocale('pt')
    test('live language change: empty row, names and tooltips', function()
        eq(rows(M, 'charm'), 'Sem dados ainda=')
        eq(section(M, 'itemUpgrade').rows:getChildByIndex(1):getTooltip(), 'Momentum\nAtiva\231\245es: 2')
        has(section(B, 'potion').rows:getChildByIndex(1):getTooltip(), 'Tempo restante')
        has(section(B, 'potion').rows:getChildByIndex(1):getTooltip(), 'O tempo s')
    end)
end)
step(function() end)
step(function()
    A = modules.game_analyser
    M, B = A.MiscAnalyser, A.BonusAnalyser
    M:reset(); M:onData(MISC); B:onData(BONUS)
    place('miscButton', 300, 225); place('bonusButton', 500, 420)
    M:updateWindow(true); B:updateWindow(true)
    local selector = A.analyserMiniWindow
    selector:setParent(g_ui.getRootWidget()); selector:open(); selector:setPosition({ x = 700, y = 60 })
end)
shot('pt')
step(function()
    test('pt: titles translated', function()
        eq(section(M, 'itemUpgrade').header.title:getText(), tr('Item Upgrade'))
        assert(tr('Item Upgrade') ~= 'Item Upgrade', 'no translation')
    end)
    g_resources.deleteFile('/characterdata/' .. g_game.getLocalPlayer():getId() .. '/bonusanalyser.json')
    B.hidden = {}
    modules.client_locales.changeLocale(language)
    g_logger.warning(string.format('LUATEST SUMMARY passed=%d failed=%d', passed, failed))
    g_app.exit()
end)

function init()
    local i = 0
    local function nextStep()
        i = i + 1
        if steps[i] then
            local ok, err = pcall(steps[i])
            if not ok then report('step ' .. i, false, err) end
            scheduleEvent(nextStep, 350)
        end
    end
    scheduleEvent(nextStep, 3000)
end
