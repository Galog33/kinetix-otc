-- Cavebot: walks the route, stops to fight, loots and gets itself free. decide() is a pure function of the route, the
-- profile, the picture of the game and `state`; game.lua sends what it returns.
--   picture, besides the fields of healing.lua and combat.lua: now, stepTime, handWalk (the player is walking), following,
--   strangers, hasCorpse(place), useState(step) ('ready', 'done' or 'missing')
-- One thing walks at a time: the player, then the fight, the loot and the route.
BotCavebot = { active = false }

BotCavebot.MONSTER_MODES = { 'fight', 'pass' }
BotCavebot.MAX_STOP_AT = 10
BotCavebot.PRIORITY = { halt = 65, release = 67, loot = 75, use = 78, walk = 80 }

local FIGHT_TIME = 10000 -- a target that loses no health for this long cannot be reached
local FREE_TIME = 10000 -- how long a monster in the way is attacked when they are being passed by
local CORPSE_AGE, CORPSE_LIFE, CORPSE_RANGE = 300, 60000, 9
local LOOT_WAIT, LOOT_STILL, LOOT_LIMIT = 600, 1500, 6000
local USE_WAIT, USE_LIMIT, USE_TRIES, USE_RANGE = 1000, 5000, 3, 5
local WALK_WAIT = 1200
local WALK_TRIES = 4
local MAX_SKIPS = 5
local START_RANGE = 100

BotData.addFields({
    route = '',
    caveMonsters = 'fight',
    caveStopAt = 1,
    caveLoot = true,
    caveRepeat = true,
    caveFields = false
}, {
    route = function(value) return value == '' or #value <= BotRoutes.MAX_NAME_LENGTH and value:match('^[%w][%w _%-]*$') ~= nil end,
    caveMonsters = function(value) return table.contains(BotCavebot.MONSTER_MODES, value) end,
    caveStopAt = function(value) return value == math.floor(value) and value >= 1 and value <= BotCavebot.MAX_STOP_AT end
})

local function distance(from, to) return math.max(math.abs(from.x - to.x), math.abs(from.y - to.y)) end
local function same(from, to) return from.x == to.x and from.y == to.y and from.z == to.z end

function BotCavebot.newState(index, now)
    return { index = index, laps = 0, started = now, status = 'walking', skips = 0, corpses = {} }
end

-- the nearest point of this floor, nil when there is none
function BotCavebot.nearestStep(route, position)
    local best, bestLength
    for index, step in ipairs(route.steps) do
        if step.kind == 'walk' and step.z == position.z then
            local length = distance(step, position)
            if length <= START_RANGE and (not best or length < bestLength) then best, bestLength = index, length end
        end
    end
    return best
end

local function stop(state, reason, detail)
    state.stop, state.detail = reason, detail
end

local function action(kind, id, fields)
    fields = fields or {}
    fields.kind, fields.id, fields.priority = kind, id, BotCavebot.PRIORITY[id]
    return fields
end

-- ---------------------------------------------------------------- fight

local function countMonsters(picture)
    local count, near = 0, false
    for _, monster in ipairs(picture.monsterList) do
        if monster.inSight and not monster.skipped then
            count = count + 1
            near = near or distance(monster.position, picture.position) <= 1
        end
    end
    return count, near
end

local function updateFight(profile, picture, state)
    if picture.protectionZone then
        state.fighting = false
        return
    end
    local count, near = countMonsters(picture)
    local target = picture.target
    if target and target.monster and target.inSight then -- also the one the player chose
        state.fighting = true
    elseif state.freeUntil and state.freeUntil > picture.now then
        state.fighting = near
    elseif profile.caveMonsters == 'fight' then
        state.fighting = count >= (state.fighting and 1 or profile.caveStopAt)
    else
        state.fighting = false
    end
end

-- a target that does not lose health is behind something: it is let go and left alone for a while
local function watchTarget(picture, state)
    local target, health = picture.target, nil
    for _, monster in ipairs(picture.monsterList) do
        if target and monster.id == target.id then health = monster.health end
    end
    if not health then
        state.watch = nil
        return
    end
    local watch = state.watch
    if not watch or watch.id ~= target.id or health < watch.health then
        state.watch = { id = target.id, health = health, since = picture.now }
    elseif picture.now - watch.since >= FIGHT_TIME then
        return action('release', 'release', { creature = target.id, sent = function() state.watch = nil end })
    end
end

-- ---------------------------------------------------------------- loot

function BotCavebot.addCorpse(state, place, now)
    for _, corpse in ipairs(state.corpses) do
        if same(corpse, place) then
            corpse.time = now
            return
        end
    end
    table.insert(state.corpses, { x = place.x, y = place.y, z = place.z, time = now })
end

-- the server loots the squares around the character at once
local function forget(state, keep)
    for index = #state.corpses, 1, -1 do
        if not keep(state.corpses[index]) then table.remove(state.corpses, index) end
    end
end

local function loot(profile, picture, state)
    if not profile.caveLoot then
        state.corpses, state.loot = {}, nil
        return
    end
    local now, position, current = picture.now, picture.position, state.loot
    if current then
        local near = current.place.z == position.z and distance(current.place, position) <= 1
        if near then
            current.near = current.near or now
            if now - current.near < LOOT_WAIT then return true end
            forget(state, function(corpse) return corpse.z ~= position.z or distance(corpse, position) > 1 or corpse.time > current.near end)
        elseif now - current.sent < LOOT_STILL or not same(position, current.from) and now - current.sent < LOOT_LIMIT then
            return true
        else
            forget(state, function(corpse) return not same(corpse, current.place) end)
        end
        state.loot = nil
    end
    forget(state, function(corpse)
        local age = now - corpse.time
        return age < CORPSE_LIFE and corpse.z == position.z and distance(corpse, position) <= CORPSE_RANGE and
            (age < CORPSE_AGE or picture.hasCorpse(corpse))
    end)
    local best
    for _, corpse in ipairs(state.corpses) do
        if not best or distance(corpse, position) < distance(best, position) then best = corpse end
    end
    if not best then return end
    if now - best.time < CORPSE_AGE then return true end -- it may not be on the ground yet
    return action('loot', 'loot', { place = best, sent = function()
        state.loot = { place = best, from = position, sent = now }
    end })
end

-- ---------------------------------------------------------------- route

local function advance(state, index)
    state.index, state.acted, state.move, state.waitUntil = index, nil, nil, nil
    state.service, state.said = nil, nil
end

-- the first place of this floor from the step on; the bool tells that it went past the end
local function nextOnFloor(route, index, z, repeats)
    for offset = 1, #route.steps do
        local other = index + offset
        local past = other > #route.steps
        if past and not repeats then return nil end
        other = (other - 1) % #route.steps + 1
        local step = route.steps[other]
        if BotRoutes.isPlace(step) and step.z == z then return other, past end
    end
end

-- the place after this one can be started from a square beside it
local function isLoose(route, index, repeats)
    local step, after = route.steps[index], route.steps[index + 1]
    if not after and repeats then after = route.steps[1] end
    return after ~= nil and after.kind == 'walk' and after.z == step.z
end

local function changesFloor(route, index)
    local step, after = route.steps[index], route.steps[index + 1]
    return after ~= nil and BotRoutes.isPlace(after) and after.z ~= step.z
end

-- goes to the place of the step and finds out when it does not get there
local function walkTo(route, profile, picture, state)
    local step, now, position = route.steps[state.index], picture.now, picture.position
    local move = state.move
    if not move then
        move = { position = position, tries = 0 }
        state.move = move
    end
    if move.since and not same(move.position, position) then
        move.position, move.since, move.tries = position, now, 0
        state.skips = 0 -- only moving proves that it is free
        return
    end
    if move.since and now - move.since < math.max(WALK_WAIT, picture.stepTime * 3.5) then return end
    if move.since and not move.counted then
        move.tries, move.counted = move.tries + 1, true
        if move.tries == 3 and select(2, countMonsters(picture)) then
            state.freeUntil, state.move = now + FREE_TIME, nil
            return
        elseif move.tries >= WALK_TRIES then
            state.skips = state.skips + 1
            if step.kind ~= 'walk' or state.skips > math.min(MAX_SKIPS, #route.steps) then return stop(state, 'stuck') end
            return advance(state, state.index + 1)
        end
    end
    return action('walk', 'walk', { index = state.index, x = step.x, y = step.y, z = step.z,
        fields = profile.caveFields and move.tries >= 2,
        sent = function() move.since, move.counted, state.acted = now, false, state.acted or step.kind == 'stairs' and {} or nil end })
end

local ACT = {}
BotCavebot.ACT, BotCavebot.walkTo, BotCavebot.halt = ACT, walkTo, stop -- for the steps of services.lua

function ACT.walk(route, profile, picture, state)
    local length = distance(picture.position, route.steps[state.index])
    if length == 0 or length == 1 and isLoose(route, state.index, profile.caveRepeat) then
        return 'next'
    end
    return walkTo(route, profile, picture, state)
end

function ACT.stairs(route, profile, picture, state)
    local step, acted = route.steps[state.index], state.acted
    -- taken to another place of the same floor (teleport)
    if acted and acted.stepped and distance(picture.position, step) > 2 then return 'next' end
    if not same(picture.position, step) then return walkTo(route, profile, picture, state) end
    if acted and acted.stepped then
        if picture.now - acted.stepped < USE_WAIT then return end
        if acted.count >= USE_TRIES then return stop(state, 'stuck') end
    end
    return action('step', 'walk', { index = state.index, dir = step.dir, sent = function()
        state.acted = { stepped = picture.now, count = (acted and acted.count or 0) + 1 }
        state.move = nil
    end })
end

local function use(route, profile, picture, state)
    local step, acted = route.steps[state.index], state.acted
    if acted then
        local time = picture.now - acted.time
        -- the server walks there first
        if time < USE_WAIT or time < USE_LIMIT and distance(picture.position, step) > 1 then return end
        if not changesFloor(route, state.index) then return 'next' end
        if acted.count >= USE_TRIES then return stop(state, 'stuck') end
    end
    if distance(picture.position, step) > USE_RANGE then return walkTo(route, profile, picture, state) end
    if step.kind == 'useWith' and picture.count(step.item) == 0 then return stop(state, 'item', step.item) end
    local ready = picture.useState(step)
    if ready == 'done' then return 'next' elseif ready == 'missing' then return stop(state, 'stuck') end
    return action(step.kind, 'use', { index = state.index, step = step, sent = function()
        state.acted = { time = picture.now, count = (acted and acted.count or 0) + 1 }
    end })
end
ACT.use, ACT.useWith = use, use

function ACT.label() return 'next' end

function ACT.jump(route, _, _, state)
    local index = BotRoutes.findLabel(route, route.steps[state.index].name)
    if not index then return stop(state, 'label', route.steps[state.index].name) end
    if index < state.index then state.laps = state.laps + 1 end
    advance(state, index)
    return 'again'
end

function ACT.wait(route, _, picture, state)
    state.waitUntil = state.waitUntil or picture.now + route.steps[state.index].seconds * 1000
    if picture.now >= state.waitUntil then return 'next' end
    state.status = 'waiting'
end

local function follow(route, profile, picture, state)
    state.status = 'walking'
    local laps, places = state.laps, false
    -- labels and jumps take no time; a route made only of them has nowhere to go
    for _ = 1, #route.steps + 1 do
        local step = route.steps[state.index]
        if not step then
            if not profile.caveRepeat or #route.steps == 0 then return stop(state, 'finished') end
            state.laps = state.laps + 1
            advance(state, 1)
            step = route.steps[1]
        end
        if BotRoutes.isPlace(step) and step.z ~= picture.position.z then
            -- the stairs worked: the step after it comes next, also a label or a jump
            if state.acted then
                step = nil
            else
                local index, past = nextOnFloor(route, state.index, picture.position.z, profile.caveRepeat)
                if not index then return stop(state, 'lost') end
                if past then state.laps = state.laps + 1 end
                advance(state, index)
                step = route.steps[index]
            end
        end
        places = places or step == nil or BotRoutes.isPlace(step)
        local result = not step and 'next' or ACT[step.kind](route, profile, picture, state)
        if result == 'next' then
            advance(state, state.index + 1)
        elseif result ~= 'again' then
            return result
        end
    end
    -- a route of one square: it stays there and fights what comes
    if places then
        state.laps = laps
        return
    end
    return stop(state, 'empty')
end

-- returns the action wanted, nil to wait. state.stop: why it cannot go on. state.fighting: a target may be chosen
function BotCavebot.decide(route, profile, picture, state)
    if picture.handWalk or picture.following then
        state.status, state.move, state.loot, state.fighting = 'paused', nil, nil, false
        return
    end
    -- out in the hunt without a way back to town there is nothing else to do
    if not picture.protectionZone and not BotServices.hasRefill(route) and BotServices.hasSupplies(profile) then
        local low = BotServices.lowSupply(profile, picture)
        if low then return stop(state, 'supplies', low) end
    end
    local before = state.fighting
    updateFight(profile, picture, state)
    if state.fighting then
        state.status, state.move, state.loot = 'fighting', nil, nil
        if not before then return action('halt', 'halt') end
        return watchTarget(picture, state)
    end
    state.watch = nil
    local wanted = loot(profile, picture, state)
    if wanted then
        state.status, state.move = 'looting', nil
        return wanted ~= true and wanted or nil
    end
    return follow(route, profile, picture, state)
end

-- ---------------------------------------------------------------- on and off

-- key of tr() of each way to stop; %s: the detail
BotCavebot.STOP_TEXTS = {
    finished = 'Cavebot: the route is finished.',
    stuck = 'Cavebot stopped: your character cannot go on.',
    lost = 'Cavebot stopped: no point of the route is on this floor.',
    label = 'Cavebot stopped: there is no label "%s".',
    item = 'Cavebot stopped: you have no %s.',
    empty = 'Cavebot stopped: the route has nowhere to go.',
    npc = 'Cavebot stopped: %s is not here or does not answer.',
    trade = 'Cavebot stopped: %s does not trade.',
    travel = 'Cavebot stopped: it could not travel to %s.',
    gold = 'Cavebot stopped: there is not enough gold in the bank.',
    supplies = 'Cavebot stopped: not enough supplies (%s).',
    locker = 'Cavebot stopped: there is no locker beside this point.',
    depot = 'Cavebot stopped: the depot has no room for %s.'
}

-- owned: { [item id] = count } of what the character has now
function BotCavebot.start(route, index, owned)
    BotCavebot.route, BotCavebot.state = route, BotCavebot.newState(index, g_clock.millis())
    BotCavebot.state.owned = owned
    BotCavebot.active, BotCavebot.stopReason = true, nil
end

function BotCavebot.stop(reason, detail)
    if not BotCavebot.active then return false end
    BotCavebot.active, BotCavebot.stopReason, BotCavebot.stopDetail = false, reason, detail
    return true
end

function BotCavebot.stopText()
    local text = BotCavebot.STOP_TEXTS[BotCavebot.stopReason]
    return text and tr(text, BotCavebot.stopDetail)
end

-- where it is, for the window and the status panel
function BotCavebot.describe()
    if BotRecorder.active then return tr('Recording') end
    if not BotCavebot.active then return BotCavebot.stopText() or tr('Off') end
    local state = BotCavebot.state
    local texts = { fighting = 'Fighting', looting = 'Looting', waiting = 'Waiting', service = 'In town: step %d', paused = 'Paused: you are in control' }
    if texts[state.status] then return tr(texts[state.status], state.index) end
    return tr('Going to %d of %d', math.min(state.index, #BotCavebot.route.steps), #BotCavebot.route.steps)
end
