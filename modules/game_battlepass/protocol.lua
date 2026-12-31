-- The talk with the server about the battle pass, in the extended opcode 236, written as told in gamelib/windowtext.lua.
-- The server says "notice" by itself: whether there is a pass and how many chests wait. The rest is asked for.

PassOpcode = 236

local read = WindowText.read

local LINES = {
    season = { '#number', 'name', '#weeks', '#week', '#left', '#dayLeft' },
    road = { '#points', '#level', '#levels', '#levelPoints', '?premium' },
    exchange = { '#left', '#price' },
    offer = { '#number', 'name' },
    purse = { '#points' },
    levels = { '#number', 'name', '#left' }, -- the offer of the Store, and how long until it is sold
}
local RANK = { 'name', '#points', '#count', '#premiumCount' }
local MISSION = { '#week', 'key', 'rank', 'name', 'goal', 'target', '#current', '#amount', '?done', '#look', '#head',
    '#body', '#legs', '#feet', '#addons' }
local PAST = { '#season', 'name', '#level', '#levels', '#points', '?premium' }
local PRIZE = { '#level', '?premium', 'kind', '#thing', '#amount', '#more', 'name', '?owned' }
local WARE = { '#price', '#season', 'kind', '#thing', '#amount', '#more', 'name', '?owned' }

-- how a chest is called in tables
function chestKey(level, premium)
    return (premium and 'p' or 'f') .. level
end

local function readState(lines)
    local state = { ranks = {}, missions = {}, taken = {}, past = {} }
    for i = 2, #lines do
        local fields = lines[i]
        local kind = fields[1]
        if LINES[kind] then
            state[kind] = read(fields, LINES[kind], 2)
        elseif kind == 'rank' then
            local rank = read(fields, RANK, 2)
            state.ranks[rank.name] = rank
        elseif kind == 'mission' then
            state.missions[#state.missions + 1] = read(fields, MISSION, 2)
        elseif kind == 'taken' then
            state.taken[chestKey(tonumber(fields[2]) or 0, fields[3] == '1')] = true
        elseif kind == 'past' then
            state.past[#state.past + 1] = read(fields, PAST, 2)
        end
    end
    return state
end

local function listOf(kind, names)
    return function(lines)
        local list = {}
        for i = 2, #lines do
            if lines[i][1] == kind then
                list[#list + 1] = read(lines[i], names, 2)
            end
        end
        return list
    end
end

local READERS = {
    state = readState,
    prizes = listOf('prize', PRIZE),
    shop = listOf('ware', WARE),
    notice = function(lines) return read(lines[1], { '?enabled', '#waiting' }, 2) end,
    done = function(lines) return read(lines[1], { 'verb', '#first', '?premium' }, 2) end,
    problem = function(lines) return read(lines[1], { 'verb', 'text' }, 2) end,
}

-- what an answer is about and what it tells, or nil if this client does not know it
function parsePassAnswer(buffer)
    local lines = WindowText.split(buffer)
    local reader = READERS[lines[1][1]]
    if reader then
        return lines[1][1], reader(lines)
    end
end

function askPass(...)
    local protocol = g_game.getProtocolGame()
    if protocol and g_game.isOnline() then
        protocol:sendExtendedOpcode(PassOpcode, WindowText.request(...))
    end
end
