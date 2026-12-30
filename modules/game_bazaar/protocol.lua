-- The talk with the server about characters on sale, in the extended opcode 234, written as told in
-- gamelib/windowtext.lua. Putting one on sale is official and is in game_charactertrade.

BazaarOpcode = 234

local split, read = WindowText.split, WindowText.read

-- what the player has to do with a sale
BazaarRole = { None = 0, Seller = 1, Leader = 2, Outbid = 3 }
-- as the website numbers them; one that runs and has ended is about to be closed
BazaarState = { Pending = 0, Running = 1, AwaitingPayment = 2, Finished = 3, Cancelled = 4, Annulled = 5 }

-- in the place of a vocation or of a skill, for any
local ANY = 255

local SALE = { '#id', 'name', '#level', '#vocation', '#sex', '#look', '#head', '#body', '#legs', '#feet', '#addons',
    '#state', '#price', '?hasBid', '#startAt', '#endAt', '#paymentDueAt', '#role', '#limit', '#reserved' }
-- what a character is announced with: where it goes and its fields
local HIGHLIGHTS = {
    item = { 'items', { '#id', '#tier', '#amount' } },
    store = { 'storeItems', { '#id', '#amount' } },
    text = { 'arguments', { '#category', 'text' } },
}

local function readSales(lines)
    local result = read(lines[1], { '#page', '#pages', '#total', '#now' }, 2)
    result.entries = {}
    local sale
    for i = 2, #lines do
        local fields = lines[i]
        local highlight = HIGHLIGHTS[fields[1]]
        if fields[1] == 'auction' then
            sale = read(fields, SALE, 2)
            sale.items, sale.storeItems, sale.arguments = {}, {}, {}
            result.entries[#result.entries + 1] = sale
        elseif highlight and sale then
            local list = sale[highlight[1]]
            list[#list + 1] = read(fields, highlight[2], 2)
        end
    end
    return result
end

-- what each line of the details tells: how the row is called here and its fields
local DETAILS = {
    fact = { 'name', '#value', '#of' },
    skill = { '#number', '#level', '#progress' },
    item = { '#id', '#tier', '#amount' },
    look = { '#look', '#addons', 'name' },
    blessing = { '#amount', 'name' },
    imbuement = { '#icon', 'name' },
    charm = { '#id', '#grade', '#cost', '?isMajor', 'name' },
    beast = { '#race', '#stage', '#kills', 'name' },
    boss = { '#race', '#rank', '#stage', '#kills', 'name' },
    animus = { '#race', 'name' },
    -- each mod and its grade; one that the gem does not have is not told
    gem = { '#quality', '?isActive', 'mod1', '#grade1', 'mod2', '#grade2', 'mod3', '#grade3' },
    weapon = { '#id', '#level', '#levels', '#experience', '?isMastered', '#perks' },
    area = { '#share', 'name' },
    quest = { '?isDone', 'name' },
    title = { 'name', 'description' },
    achievement = { '#grade', '#points', 'name', 'description' },
    job = { 'key' },
    dress = { '#amount', 'name' },
    hireling = { '?isMale', '#look', '#head', '#body', '#legs', '#feet', 'name' },
}

local function readDetails(lines)
    local result = read(lines[1], { '#id', 'section', '#page', '#pages', '#total', '#now' }, 2)
    result.entries = {}
    for i = 2, #lines do
        local names = DETAILS[lines[i][1]]
        if names then
            local entry = read(lines[i], names, 2)
            entry.kind = lines[i][1]
            result.entries[#result.entries + 1] = entry
        end
    end
    return result
end

local RULES = {
    ['enabled'] = { '?enabled' },
    ['bids'] = { '?bids' },
    ['reserve'] = { '#reservePercent', '#leastReserve' },
    ['highest-bid'] = { '#highestBid' },
    ['payment-days'] = { '#paymentDays' },
    ['most-watched'] = { '#mostWatched' },
}

local function readRules(lines)
    local rules = { enabled = false, bids = false }
    for i = 2, #lines do
        local names = RULES[lines[i][1]]
        if names then
            table.merge(rules, read(lines[i], names, 2))
        end
    end
    return rules
end

local READERS = {
    ['rules'] = readRules,
    ['list'] = readSales,
    ['history'] = readSales,
    ['mine'] = readSales,
    ['bids'] = readSales,
    ['watched'] = readSales,
    ['auction'] = readSales,
    ['details'] = readDetails,
    ['stars'] = function(lines)
        local stars = {}
        for i = 2, #lines[1] do
            stars[tonumber(lines[1][i]) or 0] = true
        end
        return stars
    end,
    ['star'] = function(lines) return read(lines[1], { '#id', '?watched' }, 2) end,
    ['placed'] = function(lines) return read(lines[1], { '#id', '?leads', '#price', '#reserved' }, 2) end,
    ['withdrawn'] = function(lines) return read(lines[1], { '#id', '#returned' }, 2) end,
    ['problem'] = function(lines) return read(lines[1], { 'verb', 'key', '#number' }, 2) end,
}

-- what an answer is about and what it tells, or nil if this client does not know it
function parseBazaarAnswer(buffer)
    local lines = split(buffer)
    local reader = READERS[lines[1][1]]
    if reader then
        return lines[1][1], reader(lines)
    end
end

-- filter: order ('end', 'start', 'price', 'level' or 'name'), descending, vocation, skill (0 magic, 1 fist, 2 club, 3 sword,
-- 4 axe, 5 distance, 6 shielding, 7 fishing), byItem and search; and level, price, skillLevel, magic, charm and boss, each
-- one { from, to }, where 0 is no limit
local function filterFields(filter)
    local fields = { filter.order or 'end', filter.descending == true, filter.vocation or ANY }
    local function range(values)
        fields[#fields + 1] = values and values[1] or 0
        fields[#fields + 1] = values and values[2] or 0
    end
    range(filter.level)
    range(filter.price)
    fields[#fields + 1] = filter.skill or ANY
    range(filter.skillLevel)
    range(filter.magic)
    range(filter.charm)
    range(filter.boss)
    fields[#fields + 1] = filter.byItem == true
    fields[#fields + 1] = filter.search or ''
    return unpack(fields)
end

function bazaarListText(page, filter)
    return WindowText.request('list', page, filterFields(filter))
end

-- ending: 'any', 'sold', 'unsold', 'processing' or 'cancelled'. The server refuses a search by item here.
function bazaarHistoryText(page, ending, filter)
    return WindowText.request('history', page, ending or 'any', filterFields(filter))
end

-- section: one of BazaarSections (sections.lua)
function bazaarDetailsText(id, section, page, search)
    return WindowText.request('details', id, section, page, search or '')
end

function sendBazaarText(text)
    local protocol = g_game.getProtocolGame()
    if protocol and g_game.isOnline() then
        protocol:sendExtendedOpcode(BazaarOpcode, text)
    end
end

function sendBazaarRequest(verb, ...)
    sendBazaarText(WindowText.request(verb, ...))
end

function requestBazaarList(page, filter)
    sendBazaarText(bazaarListText(page, filter or {}))
end
