-- Names, bars and icons stay over the creatures when the map changes place or size: status bar on each side and one more
-- side panel, with a simulated session where nothing moves (a scene that moves is drawn again and hides the defect).
--   powershell -File tools\run_lua_tests.ps1 -Suite hudposition
-- The captures wtest_hudposition_*.png are compared with each other: around a creature they must be equal.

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
local map = modules.game_interface.getMapPanel()
local RECORD = 'records/zz_hudposition.txt'
local HERE = { x = 1000, y = 1000, z = 7 }
local OWN = { 'playerHudEnabled', 'playerHudShowBars', 'playerShowName', 'playerShowHealth', 'displayMana',
    'playerShowMarks', 'displayHarmony' }
local OTHERS = { 'creatureHudEnabled', 'displayNames', 'displayHealth', 'creatureShowMarks', 'creatureShowNpcIcon' }
local protocol
local steps = {}
local function step(fn) steps[#steps + 1] = fn end
local function shot(name) step(function() g_app.doScreenshot('wtest_hudposition_' .. name .. '.png') end) end

local function b8(v) return string.char(v % 256) end
local function b16(v) return b8(v) .. b8(math.floor(v / 256)) end
local function b32(v) return b16(v % 65536) .. b16(math.floor(v / 65536)) end

local id = 100
-- 0x6A with a creature not known yet
local function creature(dx, dy, kind, name, marks)
    marks, id = marks or {}, id + 1
    local master = kind == 3 and b32(id - 1) or ''
    protocol:parseTestBuffer(b8(0x6A) .. b16(HERE.x + dx) .. b16(HERE.y + dy) .. b8(HERE.z) .. b8(1) .. b16(0x61) ..
        b32(0) .. b32(id) .. b8(kind) .. master .. b16(#name) .. name .. b8(70) .. b8(2) ..
        b16(128) .. b8(1) .. b8(2) .. b8(3) .. b8(4) .. b8(0) .. b16(0) .. b8(0) .. b8(0) .. b16(100) ..
        (marks.icon and b8(1) .. b8(marks.icon) .. b8(0) .. b16(3) .. b8(0) or b8(0)) .. b8(0) .. -- icons {u8, u8, u16, bool}, extra list (15.40)
        b8(marks.skull or 0) .. b8(marks.shield or 0) .. b8(marks.emblem or 0) .. b8(kind) .. master ..
        (kind == 0 and b8(1) or '') .. b8(marks.npc or 0) .. b8(255) .. b8(0) .. b8(1))
    return g_map.getCreatureById(id)
end

local function set(values)
    for _, list in ipairs({ OWN, OTHERS }) do
        for _, key in ipairs(list) do options.setOption(key, values[key] ~= false) end
    end
end

step(function()
    g_minimap.saveOtmm = function() end -- the explored minimap of the user stays as it is
    g_game.setClientVersion(g_game.getFixedClientVersion())
    if EnterGame and EnterGame.hide then EnterGame.hide() end
    local file = assert(io.open(RECORD, 'w'))
    file:write('< 100 000F\n< 200000 1D\n')
    file:close()
    g_game.playRecord('zz_hudposition.txt')
end)
step(function() end)
step(function()
    os.remove(RECORD)
    test('simulated session', function() eq(g_game.isOnline(), true, 'online') end)
    protocol = ProtocolGame.create()
    for x = -10, 10 do for y = -8, 8 do
        g_map.addThing(Item.create(4515, 1), { x = HERE.x + x, y = HERE.y + y, z = HERE.z }, 0)
    end end
    creature(0, 0, 0, 'Player', { skull = 3, shield = 4, emblem = 1 })
    test('the own character is the local player', function() eq(g_map.getCreatureById(id), g_game.getLocalPlayer(), 'id') end)
    map:followCreature(g_game.getLocalPlayer())
    creature(-3, -2, 0, 'Knight', { skull = 4, shield = 3, emblem = 2 })
    creature(3, -2, 1, 'Dragon', { icon = 1 })
    creature(-3, 2, 2, 'Merchant', { npc = 2 })
    creature(3, 2, 3, 'Summon')
    local player = g_game.getLocalPlayer()
    player:setHealth(600, 1000); player:setMana(400, 1000); player:setManaShield(300, 600)
    protocol:parseTestBuffer(b8(0x9F) .. b8(1) .. b32(0) .. b8(5) .. b8(0) .. b16(0) .. b8(0))
    protocol:parseTestBuffer(b8(0xC1) .. b8(0) .. b8(3))
    protocol:parseTestBuffer(b8(0xC1) .. b8(1) .. b8(1))
    set({})
end)


local interface = modules.game_interface
local places = {}
local function area(name)
    step(function() end)
    step(function()
        places[name] = map:getX() .. ' ' .. map:getY() .. ' ' .. map:getWidth() .. ' ' .. map:getHeight()
        g_logger.info('LUATEST AREA ' .. name .. ' ' .. places[name])
        g_app.doScreenshot('wtest_hudposition_' .. name .. '.png')
    end)
end
for _, place in ipairs({ 'top', 'left', 'right', 'bottom' }) do
    step(function() interface.updateStatsBar('default', place) end)
    area(place)
end
for _, option in ipairs({ 'showRightExtraPanel', 'showLeftPanel' }) do
    local before
    step(function() before = options.getOption(option); options.setOption(option, not before) end)
    area(option)
    step(function() options.setOption(option, before) end)
end
area('back')
step(function()
    test('the map changed place', function()
        eq(places.left ~= places.right, true, 'left and right'); eq(places.showRightExtraPanel ~= places.bottom, true, 'panel')
    end)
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
            scheduleEvent(nextStep, 800)
        end
    end
    scheduleEvent(nextStep, 3000)
end
