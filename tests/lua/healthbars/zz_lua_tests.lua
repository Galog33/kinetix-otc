-- Health, mana and mana shield in every place that shows them, at both sides of each step of the health colour:
-- name on the map, arcs, status bar on the four sides, side panel and Battle List. Simulated session, no server.
--   powershell -File tools\run_lua_tests.ps1 -Suite healthbars
-- The captures wtest_healthbars_*.png show the bar under the name, drawn by the C++; its pixels are checked by eye.

local passed, failed = 0, 0
local function report(name, ok, detail)
    if ok then passed = passed + 1; g_logger.info('LUATEST PASS ' .. name)
    else failed = failed + 1; g_logger.info('LUATEST FAIL ' .. name .. ' ' .. tostring(detail or '')) end
end
local function test(name, fn) report(name, pcall(fn)) end
local function eq(a, b, label)
    if a ~= b then error((label or 'value') .. ': expected ' .. tostring(b) .. ', got ' .. tostring(a), 2) end
end

local options = modules.client_options
local interface = modules.game_interface
local map = interface.getMapPanel()
local circle = modules.game_healthcircle
local side = modules.game_healthinfo.healthManaController
local RECORD = 'records/zz_healthbars.txt'
local HERE = { x = 1000, y = 1000, z = 7 }
local MAX = 1565
-- health, step of the image, colour
local CASES = {
    { 1565, 100, '#00C000' }, { 1487, 100, '#00C000' }, { 1486, 95, '#60C060' }, { 939, 95, '#60C060' },
    { 938, 60, '#C0C000' }, { 572, 60, '#C0C000' }, { 470, 60, '#C0C000' }, { 469, 30, '#C03030' },
    { 157, 30, '#C03030' }, { 156, 10, '#C00000' }, { 63, 10, '#C00000' }, { 62, 4, '#600000' }, { 0, 4, '#600000' }
}
local protocol
local steps = {}
local function step(fn) steps[#steps + 1] = fn end
local function b8(v) return string.char(v % 256) end
local function b16(v) return b8(v) .. b8(math.floor(v / 256)) end
local function b32(v) return b16(v % 65536) .. b16(math.floor(v / 65536)) end

local function arc(name) return circle.hudPanel:getChildById(name .. 'Arc') end
local function setHealth(health)
    local player = g_game.getLocalPlayer()
    player:setHealth(health, MAX)
    -- a dead character opens the death window: the map keeps the last value of a living one
    if health > 0 then
        protocol:parseTestBuffer(b8(0x8C) .. b32(player:getId()) .. b8(math.max(1, math.floor(health * 100 / MAX))))
    end
end
local function statusBar(place)
    if place == 'left' or place == 'right' then
        local found
        local panel = interface.getRootPanel():getChildById(place == 'left' and 'gameLeftStatsBarPanel' or 'gameRightStatsBarPanel')
        local function look(widget)
            if widget.statsType == 'health' then found = widget end
            for _, child in ipairs(widget:getChildren()) do look(child) end
        end
        look(panel)
        return found
    end
    return interface.StatsBar.getCurrentStatsBarWithPosition().health
end

step(function()
    g_minimap.saveOtmm = function() end
    g_game.setClientVersion(g_game.getFixedClientVersion())
    if EnterGame and EnterGame.hide then EnterGame.hide() end
    local file = assert(io.open(RECORD, 'w'))
    file:write('< 100 000F\n< 200000 1D\n')
    file:close()
    g_game.playRecord('zz_healthbars.txt')
end)
step(function() end)
step(function()
    os.remove(RECORD)
    test('simulated session', function() eq(g_game.isOnline(), true) end)
    protocol = ProtocolGame.create()
    for x = -10, 10 do for y = -8, 8 do
        g_map.addThing(Item.create(4515, 1), { x = HERE.x + x, y = HERE.y + y, z = HERE.z }, 0)
    end end
    local name = 'Player'
    protocol:parseTestBuffer(b8(0x6A) .. b16(HERE.x) .. b16(HERE.y) .. b8(HERE.z) .. b8(1) .. b16(0x61) ..
        b32(0) .. b32(101) .. b8(0) .. b16(#name) .. name .. b8(70) .. b8(2) ..
        b16(128) .. b8(1) .. b8(2) .. b8(3) .. b8(4) .. b8(0) .. b16(0) .. b8(0) .. b8(0) .. b16(100) ..
        b8(0) .. b8(0) .. b8(0) .. b8(0) .. b8(0) .. b8(0) .. b8(1) .. b8(0) .. b8(255) .. b8(0) .. b8(1))
    map:followCreature(g_game.getLocalPlayer())
    for _, key in ipairs({ 'playerHudEnabled', 'playerHudShowBars', 'playerShowName', 'playerShowHealth', 'displayMana' }) do
        options.setOption(key, true)
    end
    options.setOption('playerHudArcOpacity', 100)
    options.panels.interfaceHUD:recursiveGetChildById('healthCheckBox'):setChecked(true)
    options.panels.interfaceHUD:recursiveGetChildById('manaCheckBox'):setChecked(true)
    modules.game_healthinfo.setStatusBarsShown(true)
    g_game.getLocalPlayer():setMana(400, 1000)
end)

for _, style in ipairs({ 'compact', 'default', 'large', 'parallel' }) do
    for _, place in ipairs({ 'top', 'bottom', 'left', 'right' }) do
        step(function() interface.updateStatsBar(style, place) end)
        step(function()
            test('status bar ' .. style .. ' ' .. place, function()
                for _, case in ipairs(CASES) do
                    g_game.getLocalPlayer():setHealth(case[1], MAX)
                    local widget = statusBar(place)
                    local source = widget.bar:getImageSource():gsub('%-vertical$', '')
                    eq(tonumber(source:match('(%d+)$')), case[2], case[1])
                    eq(widget.bar:isExplicitlyVisible(), case[1] > 0, 'fill at ' .. case[1])
                end
                g_game.getLocalPlayer():setHealth(MAX, MAX)
            end)
        end)
    end
end
step(function() interface.updateStatsBar('default', 'top') end)

for _, case in ipairs(CASES) do
    step(function()
        setHealth(case[1])
        test('arc, panel and list at ' .. case[1], function()
            local seen
            local left = arc('left')
            local original = left.setBar
            left.setBar = function(self, index, rate, color)
                if index == 1 then seen = { rate, color } end
                return original(self, index, rate, color)
            end
            circle.refreshArcs()
            left.setBar = nil
            eq(seen[2], case[3], 'arc')
            eq(math.abs(seen[1] - case[1] / MAX) < 0.001, true, 'arc length')
            eq(getHealthPercentColor(case[1] * 100 / MAX), case[3], 'list')
            local health = side.ui.health
            eq(health.current:getWidth() == math.floor(health.total:getWidth() * case[1] / MAX + 0.5) or case[1] == 0, true, 'panel')
            eq(health.current:isExplicitlyVisible(), case[1] > 0, 'panel fill')
            eq(health.text:getText(), tostring(case[1]), 'panel text')
        end)
    end)
    if case[1] > 0 then
        step(function() g_app.doScreenshot('wtest_healthbars_' .. case[1] .. '.png') end)
    end
end

step(function()
    setHealth(MAX)
    local player = g_game.getLocalPlayer()
    test('mana and shield from empty to full', function()
        for _, mana in ipairs({ 0, 500, 1000 }) do
            player:setMana(mana, 1000)
            local bar = interface.StatsBar.getCurrentStatsBarWithPosition()
            eq(bar.mana.text:getText(), mana .. '/1000', 'text')
            eq(bar.mana.bar:isExplicitlyVisible(), mana > 0, 'fill at ' .. mana)
            eq(side.ui.mana.current:isExplicitlyVisible(), mana > 0, 'panel fill at ' .. mana)
        end
        for vocation = 0, 5 do
            player:setVocation(vocation)
            player:setManaShield(300, 600)
            eq(interface.StatsBar.getManaShield(player), 300, 'shield of vocation ' .. vocation)
        end
        player:setMana(0, 1000)
    end)
end)
step(function() g_app.doScreenshot('wtest_healthbars_mana0.png') end)
step(function()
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
