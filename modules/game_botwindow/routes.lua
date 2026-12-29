-- Routes of the cavebot: lists of steps saved in files, shared by every character of this client. No widget keeps state.
-- Step: { kind, ... }
--   walk    x, y, z            go there
--   stairs  x, y, z, dir       go exactly there and, if the floor did not change, one step in that direction
--   use     x, y, z, item      use the thing on the square (ladder, lever, door)
--   useWith x, y, z, item      use an item of the backpack on the square (rope, shovel, pick)
--   label   name               a place in the list
--   jump    name               go on from the label
--   wait    seconds
--   npc     x, y, z, npc, text       says the lines of the text (separated by commas); npc '': the nearest one
--   bank    x, y, z, npc, amount     0 deposits all the gold, any other number is taken out
--   buy, sell  x, y, z, npc          the supplies of the profile; what was looted
--   travel  x, y, z, npc, city
--   deposit x, y, z                  the square in front of a locker
--   check   name                     back to the label while there are enough supplies
--   say     text
BotRoutes = {}

BotRoutes.FORMAT = 1
BotRoutes.MAX_STEPS = 500
BotRoutes.MAX_NAME_LENGTH = 40
BotRoutes.MAX_LABEL_LENGTH = 20
BotRoutes.MAX_WAIT = 600
BotRoutes.MAX_NPC_LENGTH = 40
BotRoutes.MAX_TEXT_LENGTH = 200
BotRoutes.MAX_GOLD = 100000000
BotRoutes.MAX_GAP = 60 -- squares between two points that a path is still likely to be found for

local FOLDER = '/bot-routes'
local EXTENSION = '.json'
-- names Windows keeps for itself
local RESERVED = { con = true, prn = true, aux = true, nul = true }

local function isWhole(value, first, last)
    return type(value) == 'number' and value == math.floor(value) and value >= first and value <= last
end

local function hasPlace(step)
    return isWhole(step.x, 1, 65534) and isWhole(step.y, 1, 65534) and isWhole(step.z, 0, 15)
end

local function hasLabel(step)
    return type(step.name) == 'string' and step.name ~= '' and #step.name <= BotRoutes.MAX_LABEL_LENGTH
end

local function isText(value, last) return type(value) == 'string' and value:trim() ~= '' and #value <= last end

local function hasNpc(step) return hasPlace(step) and isText(step.npc, BotRoutes.MAX_NPC_LENGTH) end

-- fields kept of each kind and how they are checked
local KINDS = {
    walk = { fields = { 'x', 'y', 'z' }, check = hasPlace },
    stairs = { fields = { 'x', 'y', 'z', 'dir' }, check = function(step) return hasPlace(step) and isWhole(step.dir, 0, 7) end },
    use = { fields = { 'x', 'y', 'z', 'item' }, check = function(step) return hasPlace(step) and isWhole(step.item, 0, 65535) end }, -- 0: whatever is there
    useWith = { fields = { 'x', 'y', 'z', 'item' }, check = function(step) return hasPlace(step) and isWhole(step.item, 1, 65535) end },
    label = { fields = { 'name' }, check = hasLabel },
    jump = { fields = { 'name' }, check = hasLabel },
    wait = { fields = { 'seconds' }, check = function(step) return isWhole(step.seconds, 1, BotRoutes.MAX_WAIT) end },
    npc = { fields = { 'x', 'y', 'z', 'npc', 'text' }, check = function(step)
        return hasPlace(step) and (step.npc == '' or hasNpc(step)) and isText(step.text, BotRoutes.MAX_TEXT_LENGTH)
    end },
    bank = { fields = { 'x', 'y', 'z', 'npc', 'amount' }, check = function(step) return hasNpc(step) and isWhole(step.amount, 0, BotRoutes.MAX_GOLD) end },
    buy = { fields = { 'x', 'y', 'z', 'npc' }, check = hasNpc },
    sell = { fields = { 'x', 'y', 'z', 'npc' }, check = hasNpc },
    travel = { fields = { 'x', 'y', 'z', 'npc', 'city' }, check = function(step) return hasNpc(step) and isText(step.city, BotRoutes.MAX_NPC_LENGTH) end },
    deposit = { fields = { 'x', 'y', 'z' }, check = hasPlace },
    check = { fields = { 'name' }, check = hasLabel },
    say = { fields = { 'text' }, check = function(step) return isText(step.text, BotRoutes.MAX_TEXT_LENGTH) end }
}

function BotRoutes.isPlace(step) return step ~= nil and step.x ~= nil end

function BotRoutes.new(name) return { format = BotRoutes.FORMAT, name = name, steps = {} } end

-- a copy with only the known fields, nil when the step is not valid
local function cleanStep(step)
    local kind = type(step) == 'table' and KINDS[step.kind]
    if not kind or not kind.check(step) then return nil end
    local clean = { kind = step.kind }
    for _, field in ipairs(kind.fields) do clean[field] = step[field] end
    return clean
end

-- nil when it is not a route or was written by a newer client. A route with one bad step is refused as a whole: walking
-- it with a hole could take the character to another place
function BotRoutes.sanitize(raw, name)
    if type(raw) ~= 'table' or type(raw.format) ~= 'number' or raw.format > BotRoutes.FORMAT or
        type(raw.steps) ~= 'table' or #raw.steps > BotRoutes.MAX_STEPS then
        return nil
    end
    local route = BotRoutes.new(name)
    for index, step in ipairs(raw.steps) do
        route.steps[index] = cleanStep(step)
        if not route.steps[index] then return nil end
    end
    return route
end

-- ---------------------------------------------------------------- files

local function filePath(name) return FOLDER .. '/' .. name .. EXTENSION end

function BotRoutes.list()
    local names = {}
    if g_resources.directoryExists(FOLDER) then
        for _, file in ipairs(g_resources.listDirectoryFiles(FOLDER, false, false)) do
            if file:sub(-#EXTENSION) == EXTENSION then names[#names + 1] = file:sub(1, -#EXTENSION - 1) end
        end
    end
    table.sort(names, function(first, second) return first:lower() < second:lower() end)
    return names
end

-- why a name cannot be used, nil when it can. own: the route being renamed
function BotRoutes.nameError(name, own)
    name = name:trim()
    if name == '' then
        return tr('Enter a name.')
    elseif #name > BotRoutes.MAX_NAME_LENGTH then
        return tr('The name can have at most %d characters.', BotRoutes.MAX_NAME_LENGTH)
    elseif not name:match('^[%w][%w _%-]*$') or name:find('[\128-\255]') or RESERVED[name:lower()] or
        name:lower():match('^com%d$') or name:lower():match('^lpt%d$') then
        return tr('Use only letters without accents, numbers, spaces, - and _.')
    end
    for _, other in ipairs(BotRoutes.list()) do
        if other:lower() == name:lower() and other ~= own then
            return tr('There is already a route with this name.')
        end
    end
end

function BotRoutes.save(route)
    if not g_resources.directoryExists(FOLDER) then g_resources.makeDir(FOLDER) end
    local ok, contents = pcall(json.encode, { format = BotRoutes.FORMAT, steps = route.steps }, 2)
    if not ok then
        g_logger.error('[BOT] route not saved: ' .. tostring(contents))
        return false
    end
    return g_resources.writeFileContents(filePath(route.name), contents)
end

-- nil when there is no such file; nil and true when it cannot be read (the file is left as it is)
function BotRoutes.load(name)
    local path = filePath(name)
    if name == '' or not g_resources.fileExists(path) then return nil end
    local ok, raw = pcall(function() return json.decode(g_resources.readFileContents(path)) end)
    local route = ok and BotRoutes.sanitize(raw, name) or nil
    if not route then
        g_logger.warning('[BOT] unreadable route: ' .. path)
        return nil, true
    end
    return route
end

function BotRoutes.delete(name) return g_resources.deleteFile(filePath(name)) end

function BotRoutes.rename(route, name)
    local old = route.name
    route.name = name:trim()
    if not BotRoutes.save(route) then
        route.name = old
        return false
    end
    -- only the capitals changed: in Windows it is the same file
    if old:lower() ~= route.name:lower() then BotRoutes.delete(old) end
    return true
end

-- ---------------------------------------------------------------- editing

-- after: index the step goes after, nil for the end. Returns its index, nil when the route is full
function BotRoutes.add(route, step, after)
    local clean = cleanStep(step)
    if not clean or #route.steps >= BotRoutes.MAX_STEPS then return nil end
    local index = (after or #route.steps) + 1
    table.insert(route.steps, index, clean)
    return index
end

function BotRoutes.replace(route, index, step)
    local clean = cleanStep(step)
    if not clean or not route.steps[index] then return false end
    route.steps[index] = clean
    return true
end

function BotRoutes.remove(route, index) return table.remove(route.steps, index) ~= nil end

-- offset: -1 up, 1 down. Returns the new index
function BotRoutes.move(route, index, offset)
    local steps, other = route.steps, index + offset
    if not steps[index] or not steps[other] then return index end
    steps[index], steps[other] = steps[other], steps[index]
    return other
end

function BotRoutes.findLabel(route, name)
    for index, step in ipairs(route.steps) do
        if step.kind == 'label' and step.name:lower() == name:lower() then return index end
    end
end

-- "33210, 32410, 7"
function BotRoutes.parsePlace(text)
    local x, y, z = text:match('^%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)%s*$')
    local place = { x = tonumber(x), y = tonumber(y), z = tonumber(z) }
    return hasPlace(place) and place or nil
end

function BotRoutes.placeText(step) return step.x .. ', ' .. step.y .. ', ' .. step.z end

-- { [index] = key of tr() } of the steps that will not work. repeats: the last point is followed by the first;
-- noSupplies: the profile has none to check or buy
function BotRoutes.problems(route, repeats, noSupplies)
    local found, first, last, lastIndex = {}, nil, nil, nil
    local function link(from, to, index)
        if from.z ~= to.z then
            if from.kind == 'walk' then
                found[index] = 'The next point is on another floor and nothing here changes the floor.'
            end
        elseif from.kind == 'walk' and math.max(math.abs(from.x - to.x), math.abs(from.y - to.y)) > BotRoutes.MAX_GAP then
            found[index] = 'The next point is too far away.'
        end
    end
    for index, step in ipairs(route.steps) do
        if step.kind == 'jump' then
            if not BotRoutes.findLabel(route, step.name) then found[index] = 'There is no label with this name.' end
            last = nil -- the next one in the list is not the next one of the route
        elseif step.kind == 'check' then
            if not BotRoutes.findLabel(route, step.name) then
                found[index] = 'There is no label with this name.'
            elseif noSupplies then
                found[index] = 'Choose the supplies first: without them it never goes back to town.'
            end
        elseif step.kind == 'label' then
            last = nil -- the route may come here from another place
        elseif BotRoutes.isPlace(step) then
            if last then link(last, step, lastIndex) end
            if step.kind == 'buy' and noSupplies then found[index] = 'Choose the supplies first: there is nothing to buy.' end
            first, last, lastIndex = first or step, step, index
            if step.kind == 'travel' or step.kind == 'npc' then last = nil end -- goes on from another place
        end
    end
    if repeats and first and last and first ~= last and BotRoutes.isPlace(route.steps[1]) then link(last, first, lastIndex) end
    return found
end
