-- Steps of the cavebot in town: talk to an NPC, bank, buy, sell, travel, depot and the check of the supplies. Pure
-- functions as the ones of cavebot.lua. Picture, besides its fields:
--   npc(name) ({ name, position }, the nearest one when name is ''), npcReply (time of the last thing an NPC said),
--   trade (nil, or { gold, buy = { [id] = true }, sell = { [id] = count } }), money, capacity, stamina (minutes),
--   bags() (what is in the backpacks the cavebot opened: { items = { { id, count, item } }, bag = next closed one or nil }),
--   windows (how many containers are open),
--   depot() ('none', 'closed', 'locker' or number of boxes), stash (the supply stash can be used here)
-- "Loot" is what the character has more of than when the cavebot was started: nothing owned before is sold or stored.
BotServices = {}

BotServices.SUPPLY_ROWS = 5
BotServices.MAX_SUPPLY = 5000
BotServices.MAX_CAPACITY = 9999
BotServices.MAX_STAMINA = 42

local TALK_RANGE = 3
local NPC_TIME = 20000 -- the NPC may have walked away
local REPLY_TIME, REPLY_PAUSE = 4000, 700
local TALK_TRIES = 3
local TRAVEL_RANGE, TRAVEL_TIME = 10, 4000
local DEAL_TIME, DEAL_TRIES = 1500, 2
local DEAL_AMOUNT = 100
local STORE_TIME = 1200
local BAG_LIMIT = 15
local COINS = { [3031] = true, [3035] = true, [3043] = true }

local function emptyRows()
    local rows = {}
    for index = 1, BotServices.SUPPLY_ROWS do rows[index] = { item = 0, min = 0, max = 0 } end
    return rows
end

local function isWhole(value, last) return value == math.floor(value) and value >= 0 and value <= last end

BotData.addFields({ supplies = emptyRows(), minCapacity = 0, minStamina = 0 }, {
    item = function(value) return isWhole(value, 65535) end,
    min = function(value) return isWhole(value, BotServices.MAX_SUPPLY) end,
    max = function(value) return isWhole(value, BotServices.MAX_SUPPLY) end,
    minCapacity = function(value) return isWhole(value, BotServices.MAX_CAPACITY) end,
    minStamina = function(value) return isWhole(value, BotServices.MAX_STAMINA) end
})

local function distance(from, to) return math.max(math.abs(from.x - to.x), math.abs(from.y - to.y)) end

local function action(kind, state, fields)
    fields = fields or {}
    fields.kind, fields.id, fields.priority, fields.index = kind, 'service', BotCavebot.PRIORITY.use, state.index
    return fields
end

-- ---------------------------------------------------------------- supplies

function BotServices.hasSupplies(profile)
    if profile.minCapacity > 0 or profile.minStamina > 0 then return true end
    for _, row in ipairs(profile.supplies) do
        if row.item > 0 and row.min > 0 then return true end
    end
    return false
end

-- what is missing: the id of the item, 'capacity' or 'stamina'; nil when there is enough
function BotServices.lowSupply(profile, picture)
    for _, row in ipairs(profile.supplies) do
        if row.item > 0 and picture.count(row.item) < row.min then return row.item end
    end
    if picture.capacity < profile.minCapacity then return 'capacity' end
    if picture.stamina < profile.minStamina * 60 then return 'stamina' end
end

local function isSupply(profile, id)
    for _, row in ipairs(profile.supplies) do
        if row.item == id then return true end
    end
    return false
end

-- how many of the item are loot
local function gained(profile, picture, state, id)
    if not state.owned or COINS[id] or isSupply(profile, id) then return 0 end
    return math.max(0, picture.count(id) - (state.owned[id] or 0))
end

-- ---------------------------------------------------------------- talking

-- says the lines one by one, each after the answer to the one before. 'talking', 'done' or nil (stopped)
local function converse(step, picture, state, lines, service)
    local now, talk = picture.now, service.talk
    if not talk then
        talk = { line = 0 }
        service.talk = talk
    end
    if talk.said then
        local answered = picture.npcReply > talk.said
        if answered and now - picture.npcReply < REPLY_PAUSE or not answered and now - talk.said < REPLY_TIME then return 'talking' end
        if not answered and talk.line == 1 then
            service.tries = (service.tries or 0) + 1
            if service.tries >= TALK_TRIES then return BotCavebot.halt(state, 'npc', step.npc) end
            talk.line, service.bye = 0, true
        end
        talk.said = nil
    end
    -- an NPC that is still talking to the character does not answer to another greeting
    if service.bye then
        return 'talking', action('talk', state, { text = 'bye', npc = step.npc, sent = function() service.bye, service.quiet = nil, now end })
    elseif service.quiet and now - service.quiet < REPLY_PAUSE then
        return 'talking'
    end
    if talk.line >= #lines then return 'done' end
    local text = lines[talk.line + 1]
    return 'talking', action('talk', state, { text = text, npc = step.npc, sent = function()
        talk.line, talk.said = talk.line + 1, now
        state.acted = state.acted or service.leaves and {} or nil
    end })
end

-- goes to the place of the step and waits for the NPC to be near. true when it is
local function reach(route, profile, picture, state, service)
    local step, now = route.steps[state.index], picture.now
    local npc = picture.npc(step.npc)
    if npc and distance(npc.position, picture.position) <= TALK_RANGE then
        service.alone = nil
        return true
    end
    if distance(picture.position, step) > 1 then return false, BotCavebot.walkTo(route, profile, picture, state) end
    service.alone = service.alone or now
    if now - service.alone >= NPC_TIME then BotCavebot.halt(state, 'npc', step.npc) end
    return false
end

local function getService(state)
    state.service = state.service or {}
    state.status = 'service'
    return state.service
end

local function split(text)
    local lines = {}
    for line in text:gmatch('[^,]+') do
        line = line:trim()
        if line ~= '' then lines[#lines + 1] = line end
    end
    return lines
end

local ACT = BotCavebot.ACT

function ACT.npc(route, profile, picture, state)
    local step, service = route.steps[state.index], getService(state)
    service.leaves = true -- some NPCs take the character to another place
    local ready, wanted = reach(route, profile, picture, state, service)
    if not ready and not (service.talk and service.talk.line > 0) then return wanted end
    local result, say = converse(step, picture, state, split(step.text), service)
    if result == 'done' then return 'next' end
    return say
end

function ACT.bank(route, profile, picture, state)
    local step, service = route.steps[state.index], getService(state)
    local ready, wanted = reach(route, profile, picture, state, service)
    if not ready then return wanted end
    service.money = service.money or picture.money
    local lines = step.amount == 0 and { 'hi', 'deposit all', 'yes', 'bye' } or { 'hi', 'withdraw ' .. step.amount, 'yes', 'bye' }
    local result, say = converse(step, picture, state, lines, service)
    if result ~= 'done' then return say end
    if step.amount > 0 and picture.money <= service.money then return BotCavebot.halt(state, 'gold') end
    return 'next'
end

function ACT.travel(route, profile, picture, state)
    local step, service = route.steps[state.index], getService(state)
    service.leaves = true
    if service.from and distance(service.from, picture.position) > TRAVEL_RANGE then return 'next' end
    if service.arriving then
        if picture.now - service.arriving < TRAVEL_TIME then return end
        service.trips = (service.trips or 0) + 1
        if service.trips >= TALK_TRIES then return BotCavebot.halt(state, 'travel', step.city) end
        service.talk, service.arriving, service.from, service.bye = nil, nil, nil, true
    end
    local ready, wanted = reach(route, profile, picture, state, service)
    if not ready then return wanted end
    service.from = service.from or picture.position
    local result, say = converse(step, picture, state, { 'hi', step.city, 'yes' }, service)
    if result == 'done' then service.arriving = picture.now end
    return say
end

-- ---------------------------------------------------------------- trade

-- true when the window of the trade is open
local function openTrade(route, profile, picture, state, service)
    local step = route.steps[state.index]
    local ready, wanted = reach(route, profile, picture, state, service)
    if not ready then return false, wanted end
    if picture.trade and service.asked then return true end
    service.asked = true
    local result, say = converse(step, picture, state, { 'hi', 'trade' }, service)
    if result == 'done' then
        service.talk, service.opens, service.bye = nil, (service.opens or 0) + 1, true
        if service.opens >= TALK_TRIES then BotCavebot.halt(state, 'trade', step.npc) end
    end
    return false, say
end

local function closeTrade(state, service)
    if service.closed then return 'next' end
    return action('endTrade', state, { sent = function() service.closed = true end })
end

-- one deal at a time; what does not change the count twice is given up. offers(): next id and amount
local function deal(kind, picture, state, service, offers)
    local pending = service.deal
    if pending then
        if picture.count(pending.id) ~= pending.count then
            service.deal, service.failed = nil, nil
        elseif picture.now - pending.time < DEAL_TIME then
            return
        else
            service.deal, service.failed = nil, (service.failed or 0) + 1
            if service.failed >= DEAL_TRIES then
                service.refused = service.refused or {}
                service.refused[pending.id], service.failed = true, nil
            end
        end
    end
    local id, amount = offers(service.refused or {})
    if not id then return 'done' end
    local count = picture.count(id)
    return action(kind, state, { item = id, amount = math.min(amount, DEAL_AMOUNT), sent = function()
        service.deal = { id = id, count = count, time = picture.now }
    end })
end

function ACT.buy(route, profile, picture, state)
    local service = getService(state)
    if service.closed then return 'next' end
    local open, wanted = openTrade(route, profile, picture, state, service)
    if not open then return wanted end
    if not picture.trade.gold then return BotCavebot.halt(state, 'trade', route.steps[state.index].npc) end
    local result = deal('buy', picture, state, service, function(refused)
        for _, row in ipairs(profile.supplies) do
            local missing = row.item > 0 and row.max - picture.count(row.item) or 0
            if missing > 0 and picture.trade.buy[row.item] and not refused[row.item] then return row.item, missing end
        end
    end)
    if result ~= 'done' then return result end
    for id in pairs(service.refused or {}) do
        for _, row in ipairs(profile.supplies) do
            if row.item == id and picture.count(id) < row.min then return BotCavebot.halt(state, 'supplies', id) end
        end
    end
    return closeTrade(state, service)
end

function ACT.sell(route, profile, picture, state)
    local service = getService(state)
    if service.closed then return 'next' end
    local open, wanted = openTrade(route, profile, picture, state, service)
    if not open then return wanted end
    local result = deal('sell', picture, state, service, function(refused)
        for id, count in pairs(picture.trade.sell) do
            local amount = math.min(count, gained(profile, picture, state, id))
            if amount > 0 and not refused[id] then return id, amount end
        end
    end)
    if result ~= 'done' then return result end
    return closeTrade(state, service)
end

-- ---------------------------------------------------------------- depot

-- stash first, then the boxes of the depot. What the stash refuses is remembered: it will not take it later either
local function store(profile, picture, state, service)
    local now, pending = picture.now, service.stored
    if pending then
        if picture.count(pending.id) < pending.count then
            service.stored = nil
        elseif now - pending.time < STORE_TIME then
            return
        else
            service.stored = nil
            if pending.stash then
                state.noStash = state.noStash or {}
                state.noStash[pending.id] = true
            else
                service.box = service.box + 1
            end
        end
    end
    local bags = picture.bags()
    for _, entry in ipairs(bags.items) do
        local amount = math.min(entry.count, gained(profile, picture, state, entry.id))
        if amount > 0 then
            local stash, depot = picture.stash and not (state.noStash or {})[entry.id], nil
            if not stash then
                depot = picture.depot()
                if depot == 'none' then return BotCavebot.halt(state, 'locker') end
                if type(depot) ~= 'number' then
                    if service.opening and now - service.opening < STORE_TIME then return end
                    service.opens = (service.opens or 0) + 1
                    if service.opens > 6 then return BotCavebot.halt(state, 'locker') end
                    return action('openDepot', state, { sent = function() service.opening = now end })
                end
                service.box = service.box or 1
                if service.box > depot then return BotCavebot.halt(state, 'depot', entry.id) end
            end
            local count = picture.count(entry.id)
            return action(stash and 'stow' or 'store', state, { item = entry.item, amount = amount, box = service.box, sent = function()
                service.stored = { id = entry.id, count = count, time = now, stash = stash }
            end })
        end
    end
    if service.opening and now - service.opening < STORE_TIME then return end
    if bags.bag and (service.bags or 0) < BAG_LIMIT then
        return action('openBag', state, { bag = bags.bag, sent = function()
            service.bags, service.opening = (service.bags or 0) + 1, now
        end })
    end
    return 'done'
end

function ACT.deposit(route, profile, picture, state)
    local step, service = route.steps[state.index], getService(state)
    if service.closed then return 'next' end
    if distance(picture.position, step) > 0 then return BotCavebot.walkTo(route, profile, picture, state) end
    -- the server does not tell where an open container is, and opening one again closes it: all of them are closed first
    if not service.cleared then
        if picture.windows == 0 or service.clearing and picture.now - service.clearing >= STORE_TIME then
            service.cleared = true
        elseif service.clearing then
            return
        else
            return action('closeAll', state, { sent = function() service.clearing = picture.now end })
        end
    end
    local result = store(profile, picture, state, service)
    if result ~= 'done' then return result end
    return action('closeBags', state, { sent = function() service.closed = true end })
end

-- ---------------------------------------------------------------- without a place

-- enough supplies: back to the label. Something is missing: goes on to the steps after it, the way to the town
function ACT.check(route, profile, picture, state)
    if BotServices.lowSupply(profile, picture) then return 'next' end
    return ACT.jump(route, profile, picture, state)
end

function ACT.say(route, _, picture, state)
    if state.said then return picture.now - state.said >= 1000 and 'next' or nil end
    return action('say', state, { text = route.steps[state.index].text, sent = function() state.said = picture.now end })
end

-- the route takes care of the supplies by itself
function BotServices.hasRefill(route)
    for _, step in ipairs(route.steps) do
        if step.kind == 'check' or step.kind == 'buy' then return true end
    end
    return false
end
