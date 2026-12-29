-- The talk with the server about guilds, in the extended opcode 233. A request is one line, a verb and its fields, with a
-- tab between them. An answer has one line per thing it tells; the first begins with what it is about.

GuildOpcode = 233

local ESCAPES = { ['\\'] = '\\\\', ['\n'] = '\\n', ['\t'] = '\\t' }
local UNESCAPES = { ['\\'] = '\\', n = '\n', t = '\t' }

function escapeField(value)
    if type(value) == 'boolean' then
        return value and '1' or '0'
    elseif type(value) == 'number' then
        return string.format('%.0f', value)
    end
    return (value:gsub('\r', ''):gsub('[\\\n\t]', ESCAPES))
end

function unescapeField(field)
    return (field:gsub('\\(.)', UNESCAPES))
end

function splitLines(buffer)
    local lines = {}
    for line in (buffer .. '\n'):gmatch('([^\n]*)\n') do
        local fields = {}
        for field in (line .. '\t'):gmatch('([^\t]*)\t') do
            fields[#fields + 1] = unescapeField(field)
        end
        lines[#lines + 1] = fields
    end
    return lines
end

-- names: how each field is called; '#name' is a number and '?name' is yes or no
local function read(fields, names, from)
    local result = {}
    for i, name in ipairs(names) do
        local value = fields[from + i - 1] or ''
        local kind = name:sub(1, 1)
        if kind == '#' then
            result[name:sub(2)] = tonumber(value) or 0
        elseif kind == '?' then
            result[name:sub(2)] = value == '1'
        else
            result[name] = value
        end
    end
    return result
end

local PAGE = { '#page', '#pages', '#total' }
local GUILD = { '#id', 'name', '#emblem', '#foundedAt', '?active', '#endsAt', '?takesApplications', '#members',
    '#online' }
local FACE = { '#id', 'name', '#vocation', '#level', '?online' }

local function join(...)
    local all = {}
    for _, names in ipairs({ ... }) do
        for _, name in ipairs(names) do
            all[#all + 1] = name
        end
    end
    return all
end

-- answers that are a list: where the page begins in the first line, and the fields of an entry
local LISTS = {
    ['list'] = { 2, { '#id', 'name', '#emblem', '#members', '#online', '?active', '?takesApplications' } },
    ['members'] = { 3, join(FACE, { '#rank', '#rankLevel', 'rankName', 'title', '#joinedAt', '#leavesAt', '?premium' }) },
    ['invitations'] = { 2, join(FACE, { '#at' }) },
    ['applications'] = { 2, join(FACE, { '#at', 'message' }) },
    ['news'] = { 2, { '#at', '#kind', 'who', 'whom', '#gold', 'detail' } },
    ['past-wars'] = { 3, { '#id', '#enemy', 'name', '#kills', '#deaths', '#startedAt', '#endedAt', '#how', '#result',
        '#prize' } },
}

local function readList(lines, list)
    local result = read(lines[1], PAGE, list[1])
    result.guild = list[1] == 3 and tonumber(lines[1][2]) or nil
    result.entries = {}
    for i = 2, #lines do
        result.entries[i - 1] = read(lines[i], list[2], 1)
    end
    return result
end

local OWN_LISTS = {
    invitation = { 'invitations', { '#id', 'name', '#emblem', '#at' } },
    application = { 'applications', { '#id', 'name', '#emblem', '#at', '#refusedAt', 'message' } },
    rank = { 'ranks', { '#id', '#level', '#members', 'name' } },
    vice = { 'vices', { '#id', 'name' } },
}

local function readOwn(lines)
    local own = { invitations = {}, applications = {}, ranks = {}, vices = {} }
    for i = 2, #lines do
        local fields = lines[i]
        local kind = fields[1]
        if OWN_LISTS[kind] then
            local list = own[OWN_LISTS[kind][1]]
            list[#list + 1] = read(fields, OWN_LISTS[kind][2], 2)
        elseif kind == 'now' or kind == 'bank' then
            own[kind] = tonumber(fields[2]) or 0
        elseif kind == 'me' then
            own.me = read(fields, { '#id', 'name', '?premium', '#level', '#bank' }, 2)
        elseif kind == 'guild' then
            own.guild = read(fields, GUILD, 2)
        elseif kind == 'state' then
            own.state = read(fields, { '?electing', '?closedByWar', '#officers' }, 2)
        elseif kind == 'seat' then
            own.seat = read(fields, { '#rank', '#level', 'title', '#joinedAt', '#vote' }, 2)
        elseif kind == 'waiting' then
            own.waiting = read(fields, { '#invited', '#applicants', '#offers', '#wars' }, 2)
        elseif kind then
            own[kind] = fields[2]
        end
    end
    return own
end

local function readPage(lines)
    local page = {}
    for i = 2, #lines do
        local fields = lines[i]
        if fields[1] == 'guild' then
            page.guild = read(fields, GUILD, 2)
        else
            page[fields[1]] = fields[2]
        end
    end
    return page
end

local WAR = { '#id', '#enemy', 'name', '#emblem', '#kills', '#deaths', '#limit', '#startedAt', '#endsAt', '#fee',
    '#enemyFee' }
local OFFER = { '#id', '#enemy', 'name', '#emblem', '#days', '#limit', '#fee', '#enemyFee', '#at', '?declaredByUs',
    '?ourTurn', '?accepted', 'comment' }

local function readWars(lines)
    local result = { guild = tonumber(lines[1][2]), wars = {}, offers = {} }
    for i = 2, #lines do
        local fields = lines[i]
        if fields[1] == 'war' then
            result.wars[#result.wars + 1] = read(fields, WAR, 2)
        elseif fields[1] == 'offer' then
            result.offers[#result.offers + 1] = read(fields, OFFER, 2)
        end
    end
    return result
end

local function readRules(lines)
    local rules = {}
    for i = 2, #lines do
        if lines[i][1] then
            rules[lines[i][1]] = tonumber(lines[i][2]) or 0
        end
    end
    return rules
end

local READERS = {
    ['own'] = readOwn,
    ['page'] = readPage,
    ['wars'] = readWars,
    ['rules'] = readRules,
    ['notice'] = function(lines) return read(lines[1], { '#invitations', '#applications', '#wars' }, 2) end,
    ['done'] = function(lines) return { verb = lines[1][2] } end,
    ['problem'] = function(lines) return { verb = lines[1][2], key = lines[1][3] } end,
    ['changed'] = function(lines)
        local guilds = {}
        for i = 3, #lines[1] do
            guilds[tonumber(lines[1][i]) or 0] = true
        end
        return { aboutMe = lines[1][2] == '1', guilds = guilds }
    end,
}

-- what an answer is about and what it tells, or nil if this client does not know it
function parseGuildAnswer(buffer)
    local lines = splitLines(buffer)
    local kind = lines[1][1]
    if LISTS[kind] then
        return kind, readList(lines, LISTS[kind])
    elseif READERS[kind] then
        return kind, READERS[kind](lines)
    end
end

function guildRequestText(verb, ...)
    local fields = { verb }
    for i = 1, select('#', ...) do
        fields[i + 1] = escapeField((select(i, ...)))
    end
    return table.concat(fields, '\t')
end

function sendGuildRequest(verb, ...)
    local protocol = g_game.getProtocolGame()
    if protocol and g_game.isOnline() then
        protocol:sendExtendedOpcode(GuildOpcode, guildRequestText(verb, ...))
    end
end
