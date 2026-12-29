-- Run against the client's real UI in a simulated session, without a server.
-- Kinetix streams an 18 x 14 tile area, including the movement margin.
local passed, failed = 0, 0
local steps = {}
local gi = modules.game_interface
local map = gi.getMapPanel()
local record = 'records/zz_viewport.txt'

local function step(fn) steps[#steps + 1] = fn end
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
        g_logger.info('LUATEST PASS ' .. name)
    else
        failed = failed + 1
        g_logger.error('LUATEST FAIL ' .. name .. ': ' .. tostring(err))
    end
end

local function checkExtended()
    assert(map:isLimitVisibleRangeEnabled(), 'extended view must keep the standard tile ratio')
    assert(map:getMaxZoomOut() == 11, 'extended view must cap the zoom')
    local dimension = map:getVisibleDimension()
    assert(dimension.width <= 15 and dimension.height <= 11,
        'visible range exceeds streamed tiles: ' .. dimension.width .. ' x ' .. dimension.height)
end

step(function()
    g_minimap.saveOtmm = function() end
    local version = g_game.getFixedClientVersion()
    g_game.setClientVersion(version)
    g_game.setProtocolVersion(g_game.getClientProtocolVersion(version))
    if EnterGame and EnterGame.hide then EnterGame.hide() end
    local file = assert(io.open(record, 'w'))
    file:write('< 100 000F\n< 200000 1D\n')
    file:close()
    g_game.playRecord('zz_viewport.txt')
end)
step(function()
    os.remove(record)
    test('simulated session', function() assert(g_game.isOnline()) end)
    gi.setupViewMode(0)
    gi.setupViewMode(1)
    gi.setupViewMode(2)
end)
step(function()
    test('extended mode at standard size', checkExtended)
    -- Exercise the real map widget at an ultrawide aspect ratio. Geometry change
    -- used to recalculate the visible dimension far beyond the server's range.
    map:setSize({ width = 3840, height = 2000 })
    test('extended mode at 4K width', function()
        assert(map:getWidth() == 3840 and map:getHeight() == 2000, 'test geometry did not apply')
        checkExtended()
    end)
    test('moving the camera retains the streamed viewport', function()
        for _, position in ipairs({ { x = 1000, y = 1000, z = 7 },
                { x = 1001, y = 1000, z = 7 }, { x = 1001, y = 1001, z = 7 } }) do
            g_map.setCentralPosition(position)
            map:setCameraPosition(position)
            checkExtended()
        end
    end)
    test('zooming out cannot expose unloaded tiles', function()
        assert(not map:zoomOut(), 'zoom should already be at its limit')
        map:setZoom(99)
        assert(map:getZoom() == 11)
        checkExtended()
    end)
    test('zooming in remains available', function()
        assert(map:zoomIn())
        assert(map:getZoom() < 11)
        checkExtended()
    end)
    gi.setupViewMode(0)
end)
step(function()
    test('normal mode restores its zoom policy', function()
        assert(not map:isLimitVisibleRangeEnabled())
        assert(map:getMaxZoomOut() == 513)
    end)
    gi.setupViewMode(1)
    test('second view retains its fixed ratio and zoom range', function()
        assert(map:isLimitVisibleRangeEnabled())
        assert(map:getMaxZoomOut() == 513)
    end)
    gi.setupViewMode(2)
    test('re-entering extended view reapplies the limit', checkExtended)
    g_logger.warning(string.format('LUATEST SUMMARY passed=%d failed=%d', passed, failed))
    g_app.exit()
end)

function init()
    local i = 0
    local function nextStep()
        i = i + 1
        if steps[i] then
            local ok, err = pcall(steps[i])
            if not ok then
                failed = failed + 1
                g_logger.error('LUATEST FAIL step ' .. i .. ': ' .. tostring(err))
            end
            scheduleEvent(nextStep, 1000)
        end
    end
    scheduleEvent(nextStep, 3000)
end
