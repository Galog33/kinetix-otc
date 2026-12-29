-- Reads the routes of the old bots (.cfg: one "action:value" for each line). Nothing of them is run: what is not known here,
-- as the pieces of Lua, is only listed.
BotImporter = {}

local FOLDER = '/bot'
local INNER = '/cavebot_configs'
local IGNORED = { config = true, extensions = true }

-- { { name, path, group } } of the files found in the folders of the old bot
function BotImporter.files()
    local found = {}
    if not g_resources.directoryExists(FOLDER) then return found end
    for _, group in ipairs(g_resources.listDirectoryFiles(FOLDER, false, false)) do
        local folder = FOLDER .. '/' .. group .. INNER
        if g_resources.directoryExists(folder) then
            for _, file in ipairs(g_resources.listDirectoryFiles(folder, false, false)) do
                local name = file:match('^(.+)%.cfg$')
                if name then found[#found + 1] = { name = name, group = group, path = folder .. '/' .. file } end
            end
        end
    end
    table.sort(found, function(first, second) return (first.name .. first.group):lower() < (second.name .. second.group):lower() end)
    return found
end

-- { { action, value } }; a value between [[ and ]] may have many lines
local function readLines(text)
    local list, open = {}, nil
    for line in (text:gsub('\r', '') .. '\n'):gmatch('(.-)\n') do
        if open then
            if line:trim():sub(-2) == ']]' then open = nil end
        else
            local name, value = line:match('^%s*([%w_]+)%s*:(.*)$')
            if name then
                list[#list + 1] = { name:lower(), value:trim() }
                if value:trim():sub(1, 2) == '[[' and not value:find(']]', 1, true) then open = true end
            end
        end
    end
    return list
end

local function parts(value)
    local list = {}
    for part in (value .. ','):gmatch('(.-),') do list[#list + 1] = part:trim() end
    return list
end

local function at(kind, place, fields)
    if not place then return end
    fields = fields or {}
    fields.kind, fields.x, fields.y, fields.z = kind, place.x, place.y, place.z
    return fields
end

local function place(list, first)
    return { x = tonumber(list[first]), y = tonumber(list[first + 1]), z = tonumber(list[first + 2]) }
end

local function label(kind, value) return { kind = kind, name = value:trim():sub(1, BotRoutes.MAX_LABEL_LENGTH):trim() } end

-- (parts, value, last place) -> step
local READ = {
    ['goto'] = function(list) return at('walk', place(list, 1)) end,
    use = function(list) return #list >= 3 and at('use', place(list, 1), { item = 0 }) or nil end,
    usewith = function(list) return #list >= 4 and at('useWith', place(list, 2), { item = tonumber(list[1]) }) or nil end,
    label = function(_, value) return label('label', value) end,
    gotolabel = function(_, value) return label('jump', value) end,
    supplycheck = function(list) return label('check', list[1]) end,
    delay = function(list)
        local time = tonumber(list[1])
        return time and { kind = 'wait', seconds = math.max(1, math.min(BotRoutes.MAX_WAIT, math.ceil(time / 1000))) }
    end,
    say = function(_, value) return { kind = 'say', text = value } end,
    npcsay = function(_, value, last) return at('npc', last, { npc = '', text = value }) end,
    buysupplies = function(list, _, last) return at('buy', last, { npc = list[1] }) end,
    sellall = function(list, _, last) return at('sell', last, { npc = list[1] }) end,
    travel = function(list, _, last) return at('travel', last, { npc = list[1], city = list[2] }) end,
    depositor = function(_, _, last) return at('deposit', last) end,
    bank = function(list, _, last)
        local mode = list[1]:lower()
        local amount = mode == 'deposit' and 0 or mode == 'withdraw' and tonumber(list[3])
        return amount and (amount > 0 or mode == 'deposit') and at('bank', last, { npc = list[2], amount = amount }) or nil
    end
}

local function sign(value) return value > 0 and 1 or value < 0 and -1 or 0 end

local function directionTo(from, to)
    local x, y = sign(to.x - from.x), sign(to.y - from.y)
    for direction = 0, 7 do
        local other = Position.translatedToDirection({ x = 100, y = 100, z = 7 }, direction)
        if other.x == 100 + x and other.y == 100 + y then return direction end
    end
    return 0
end

-- the steps, the actions left out ({ [name] = count }) and how many changes of floor had to be guessed
function BotImporter.read(text)
    local route, left, last, floors = BotRoutes.new(''), {}, nil, 0
    for _, line in ipairs(readLines(text)) do
        local name, value = line[1], line[2]
        if not IGNORED[name] then
            local step = READ[name] and READ[name](parts(value), value, last)
            if step and BotRoutes.add(route, step) then
                if BotRoutes.isPlace(step) then last = step end
            else
                left[name] = (left[name] or 0) + 1
            end
        end
    end
    -- the old bot stepped on the stairs as on any square
    for index, step in ipairs(route.steps) do
        local after = route.steps[index + 1]
        if step.kind == 'walk' and after and BotRoutes.isPlace(after) and after.z ~= step.z then
            BotRoutes.replace(route, index, { kind = 'stairs', x = step.x, y = step.y, z = step.z, dir = directionTo(step, after) })
            floors = floors + 1
        end
    end
    return route, left, floors
end

-- a name the route can have, from the one of the file
function BotImporter.freeName(name)
    name = name:gsub('[^%w _%-]', ' '):gsub('^[^%w]+', ''):gsub('%s+', ' '):sub(1, BotRoutes.MAX_NAME_LENGTH - 4):trim()
    if name == '' then name = 'Route' end
    if not BotRoutes.nameError(name) then return name end
    for number = 2, 999 do
        if not BotRoutes.nameError(name .. ' ' .. number) then return name .. ' ' .. number end
    end
end
