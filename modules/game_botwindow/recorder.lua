-- Recorder: writes the route while the player walks it. It only listens; it never sends anything.
BotRecorder = { active = false }

local STRAIGHT = 8 -- squares between points in a straight line
local CORNER = 3 -- a turn closer than this to the last point is not worth another one
local USE_TIME = 10000 -- the server may walk to the thing before using it

local add, dropLast
local last -- last point written
local heading
local walked = {} -- direction of the last key and its time
local used -- place and time of the last thing used on the map

local function distance(from, to) return math.max(math.abs(from.x - to.x), math.abs(from.y - to.y)) end
local function same(from, to) return from ~= nil and from.x == to.x and from.y == to.y and from.z == to.z end
local function copy(place) return { x = place.x, y = place.y, z = place.z } end

local function addWalk(place)
    if same(last, place) then return end
    add({ kind = 'walk', x = place.x, y = place.y, z = place.z })
    last = copy(place)
end

-- write(step): puts it in the route; drop(): takes the last one away
function BotRecorder.start(write, drop, position)
    BotRecorder.active = true
    add, dropLast = write, drop
    last, heading, walked, used = nil, nil, {}, nil
    addWalk(position)
end

function BotRecorder.stop(position)
    if not BotRecorder.active then return end
    BotRecorder.active = false
    if position and last and last.z == position.z then addWalk(position) end
end

function BotRecorder.onWalk(direction) walked = { direction = direction, time = g_clock.millis() } end

function BotRecorder.onAutoWalk(_, directions)
    walked = { direction = directions[#directions], time = g_clock.millis() + 60000 } -- the last step of the path
end

function BotRecorder.onPosition(player, new, old)
    if not BotRecorder.active or not new or not old or new.x == 65535 or old.x == 65535 or same(old, new) then return end
    if new.z ~= old.z or distance(new, old) > 1 then
        local byUse = used and used.time + USE_TIME > g_clock.millis() and used.place.z == old.z and distance(used.place, old) <= 1
        if not byUse then
            -- the point written on the stairs themselves would be the same place twice
            if same(last, old) then dropLast() end
            local fresh = walked.direction and walked.time + 2000 > g_clock.millis()
            add({ kind = 'stairs', x = old.x, y = old.y, z = old.z, dir = fresh and walked.direction or player:getDirection() })
        end
        last, heading, used = nil, nil, nil
        addWalk(new)
        return
    end
    local step = (new.x - old.x) .. ',' .. (new.y - old.y)
    if heading and step ~= heading and last and distance(last, old) >= CORNER then
        addWalk(old)
    end
    heading = step
    if not last or distance(last, new) >= STRAIGHT then addWalk(new) end
end

local function addUse(kind, place, item)
    local position = g_game.getLocalPlayer():getPosition()
    addWalk(position)
    add({ kind = kind, x = place.x, y = place.y, z = place.z, item = item })
    used = { place = copy(place), time = g_clock.millis() }
    last = nil -- the way goes on from here, even on the same square
    heading = nil
end

-- a corpse or a box opened on the way is not part of the route
local function isBox(place, itemId)
    local tile = g_map.getTile(place)
    for _, item in ipairs(tile and tile:getItems() or {}) do
        if item:getId() == itemId and (item:isContainer() or item:isLyingCorpse()) then return true end
    end
    return false
end

function BotRecorder.onUse(place, itemId)
    if BotRecorder.active and place.x ~= 65535 and not isBox(place, itemId) then addUse('use', place, itemId) end
end

function BotRecorder.onUseWith(_, itemId, target)
    if not BotRecorder.active or not target or target:isCreature() or SpellRunesData[itemId] or
        BotHealing.getPotion(itemId) or BotHealing.getWeapon(itemId) then
        return
    end
    local place = target:getPosition()
    if place and place.x ~= 65535 then addUse('useWith', place, itemId) end
end
