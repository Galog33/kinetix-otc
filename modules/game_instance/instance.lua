-- Own copy of a hunt or of the room of a boss ("instance"), an extension of our server (extended opcode 235, fields
-- separated by tabs). At the edge of a hunt a bar under the game view offers the copy; inside, it shows the time left.
-- A leader who pulls the lever of a boss without difficulty is asked for the room there. The time of the day and what
-- can be bought are in day.lua.

instanceController = Controller:new()

local OPCODE = 235
local SHADER = 'Map - Instance'
local CROSSING_TIME = 2550 -- instance.frag is done by then
local WIDTH, FOLDED_WIDTH = 500, 262
local LOW_TIME = 600 -- seconds from which the time turns red

local bar
local visit -- { inside, area, name, hasHours, left, whole, experienceLoss, lootLoss, wait, problem }
local rooms -- { boss, commonProblem, copyProblem }
local crossing -- { event, inside } while the passage plays
local isFolded = g_settings.getBoolean('instanceBarFolded', false)

-- ---------------------------------------------------------------- sending

local function send(...)
    local protocol = g_game.getProtocolGame()
    if protocol then
        protocol:sendExtendedOpcode(OPCODE, table.concat({ ... }, '\t'))
    end
end

-- ---------------------------------------------------------------- drawing

local function clock(seconds)
    return string.format('%d:%02d:%02d', math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
end

local function setTip(widget, text)
    if text and text ~= '' then
        widget:setTooltip(text)
    else
        widget:removeTooltip()
    end
end

local function textOfVisit()
    if crossing then
        return crossing.inside and tr('Entering your instance...') or tr('Leaving the instance...')
    elseif visit.inside then
        return tr('You are in your own %s.', visit.name)
    elseif visit.wait > 0 then
        return tr('You may enter again in %d seconds.', visit.wait)
    elseif visit.problem ~= '' then
        return trServer(visit.problem)
    end
    local player = g_game.getLocalPlayer()
    if player and player:isPartyMember() then
        return tr('Do you want to enter the instance of your party?')
    end
    return tr('Do you want to enter your instance?')
end

local function drawBlessings(panel)
    local owned, needed = InstanceDay.blessings()
    local isShown = visit.hasHours and not visit.inside and owned < needed
    panel.blessings:setVisible(isShown)
    if isShown then
        panel.blessings:destroyChildren()
        for _, one in ipairs(InstanceDay.blessingList()) do
            local icon = g_ui.createWidget('InstanceBlessing', panel.blessings)
            icon:setImageClip({ x = one.number * 64, y = 0, width = 64, height = 64 })
            icon:setOpacity(one.isOwned and 1 or 0.45)
            icon.missing:setVisible(not one.isOwned)
        end
    end
    return isShown
end

local function drawVisit()
    local panel = bar.visit
    local text = textOfVisit()
    bar:setWidth(isFolded and FOLDED_WIDTH or WIDTH)
    panel.text:setVisible(not isFolded)
    panel.beforeDay:setVisible(not isFolded)
    panel.text:setText(text)
    panel.fold:setIcon('/images/ui/icon-arrow7x7-' .. (isFolded and 'right' or 'down'))
    panel.fold:setTooltip(isFolded and tr('Show the whole bar.') or tr('Make the bar smaller.'))
    setTip(bar.portal, visit.name .. (isFolded and '\n' .. text or ''))
    bar.portal.image:setImageSource('/game_instance/images/portal' ..
        ((visit.inside or crossing or visit.problem == '') and '' or '-off'))

    -- the time runs here between two messages of the server
    panel.day:setVisible(visit.hasHours and not drawBlessings(panel))
    panel.day.losses.experience:setVisible(visit.experienceLoss > 0)
    panel.day.time.label:setText(clock(visit.left))
    panel.day.time.label:setColor(visit.left <= LOW_TIME and '#ff5a5a' or '#c0c0c0')
    panel.day:setTooltip(tr('Time left today in instances: %s of %s.', clock(visit.left), clock(visit.whole)) .. '\n' ..
        (visit.experienceLoss > 0 and tr('XP -%d%%, loot -%d%%', visit.experienceLoss, visit.lootLoss) or
            tr('Loot -%d%%', visit.lootLoss)) .. '\n' .. tr('Click to see what can be restored.'))

    panel.go:setText(visit.inside and tr('Leave') or tr('Enter'))
    panel.go:setEnabled(not crossing and (visit.inside or visit.wait == 0 and visit.problem == ''))
    setTip(panel.go, not visit.inside and visit.problem ~= '' and trServer(visit.problem) or
        visit.inside and tr('Back to the hunt that everyone sees, at the same place.') or
        tr('Go to a copy of this hunt that is only yours or of your party.'))
end

local function drawRooms()
    local panel = bar.rooms
    bar:setWidth(WIDTH)
    bar.portal.image:setImageSource('/game_instance/images/portal')
    setTip(bar.portal, rooms.boss)
    panel.text:setText(tr('%s: where do you want to fight?', rooms.boss))
    panel.common:setEnabled(rooms.commonProblem == '')
    setTip(panel.common, trServer(rooms.commonProblem))
    panel.copy:setEnabled(rooms.copyProblem == '')
    setTip(panel.copy, trServer(rooms.copyProblem))
end

local function draw()
    if not bar then
        return
    end
    bar.rooms:setVisible(rooms ~= nil)
    bar.visit:setVisible(not rooms and visit ~= nil)
    bar:setVisible(rooms ~= nil or visit ~= nil)
    if rooms then
        drawRooms()
    elseif visit then
        drawVisit()
    end
    if bar:isVisible() then
        bar:raise()
    end
end

-- ---------------------------------------------------------------- the passage

local function endCrossing()
    if crossing then
        removeEvent(crossing.event)
        crossing = nil
        modules.game_interface.getMapPanel():setShader('')
    end
end

local function playCrossing(inside)
    local map = modules.game_interface.getMapPanel()
    -- an older executable does not tell the tiles to the effect; an effect the player chose for the map stays
    if not UIMinimap.addOutlinedRow or map:getShader() and not crossing then
        return
    end
    endCrossing()
    map:setShader(SHADER)
    crossing = { inside = inside }
    crossing.event = scheduleEvent(function()
        endCrossing()
        draw()
    end, CROSSING_TIME)
    draw()
end

-- ---------------------------------------------------------------- messages

local function fieldsOf(text)
    local fields = {}
    for field in (text .. '\t'):gmatch('([^\t]*)\t') do
        fields[#fields + 1] = field
    end
    return fields
end

local handlers = {}

function handlers.none()
    visit = nil
    InstanceLine.hide()
    InstanceDay.setPlace(nil)
    draw()
end

local function readVisit(fields)
    local number = function(at) return tonumber(fields[at]) end
    visit = {
        inside = fields[1] == 'inside',
        area = number(2) or 0,
        name = fields[3] or '',
        hasHours = fields[4] == '1',
        left = number(5) or 0,
        whole = number(6) or 0,
        experienceLoss = number(7) or 0,
        lootLoss = number(8) or 0,
        wait = number(9) or 0,
        problem = fields[10] or ''
    }
    InstanceDay.setPlace(visit.hasHours and fields[1] or nil, visit.hasHours and visit.lootLoss or nil)
    if visit.inside then
        InstanceLine.show(visit.area)
    else
        InstanceLine.hide()
    end
    draw()
end
handlers.edge = readVisit
handlers.inside = readVisit

function handlers.area(fields)
    local number, part, parts = tonumber(fields[2]), tonumber(fields[3]), tonumber(fields[4])
    if number and part and parts then
        InstanceLine.read(number, part, parts, fields[5] or '')
    end
end

function handlers.crossed(fields)
    playCrossing(fields[2] == '1')
end

function handlers.hunts(fields)
    InstanceDay.readHunts(fields)
end

function handlers.day(fields)
    InstanceDay.read(fields)
    if visit then
        draw() -- the blessings
    end
end

function handlers.rooms(fields)
    if not fields[2] then
        rooms = nil
        modules.game_bossdifficulty.setInstance(nil)
        return draw()
    end
    local asked = { boss = fields[2], commonProblem = fields[3] or '', copyProblem = fields[4] or '' }
    if fields[5] == '1' then
        -- the window of the difficulty of the boss asks for it
        rooms = nil
        modules.game_bossdifficulty.setInstance(asked)
    else
        rooms = asked
    end
    draw()
end

local function onMessage(_, _, buffer)
    local fields = fieldsOf(buffer)
    local handler = handlers[fields[1]]
    if handler then
        handler(fields)
    end
end

-- ---------------------------------------------------------------- user input

function toggle()
    if visit then
        send(visit.inside and 'leave' or 'enter')
    end
end

function fold()
    isFolded = not isFolded
    g_settings.set('instanceBarFolded', isFolded)
    draw()
end

-- also asked by the window of the difficulty of a boss, where it only takes effect when the fight starts
function sendRoom(room)
    send('room', room)
end

function chooseRoom(room)
    if room then
        send('room', room)
    else
        send('room')
    end
    rooms = nil
    draw()
end

-- ---------------------------------------------------------------- lifecycle

local function tick()
    InstanceDay.tick()
    if not visit then
        return
    end
    if visit.inside and visit.hasHours and visit.left > 0 then
        visit.left = visit.left - 1
    end
    if visit.wait > 0 then
        visit.wait = visit.wait - 1
        if visit.wait == 0 then
            visit.problem = ''
        end
    end
    draw()
end

local function reset()
    visit, rooms = nil, nil
    endCrossing()
    InstanceDay.forget()
    InstanceLine.forget()
    draw()
end

local function onPositionChange()
    -- the row of the map that came into sight is read after the move
    addEvent(InstanceLine.follow)
    scheduleEvent(InstanceLine.follow, 150)
end

function instanceController:onInit()
    g_ui.importStyle('instance')
    bar = g_ui.createWidget('InstanceBar', modules.game_interface.getMapPanel())
    bar:hide()
    InstanceLine.init()
    InstanceDay.init(send)
    g_shaders.createFragmentShader(SHADER, '/game_instance/shaders/instance.frag')
    g_shaders.setupMapShader(SHADER)
    pcall(ProtocolGame.unregisterExtendedOpcode, OPCODE)
    ProtocolGame.registerExtendedOpcode(OPCODE, onMessage)
    connect(LocalPlayer, { onPositionChange = onPositionChange })
    self.clock = cycleEvent(tick, 1000)
end

function instanceController:onGameStart()
    draw()
end

function instanceController:onGameEnd()
    reset()
end

function instanceController:onTerminate()
    pcall(ProtocolGame.unregisterExtendedOpcode, OPCODE)
    disconnect(LocalPlayer, { onPositionChange = onPositionChange })
    removeEvent(self.clock)
    reset()
    InstanceLine.terminate()
    InstanceDay.terminate()
    if bar then
        bar:destroy()
        bar = nil
    end
end
