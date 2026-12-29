-- Profiles and routes as a text to copy to another player: "KINETIXBOT1:<kind>:<checksum>:<base64 of the JSON>".
-- What comes in is only data: every field is checked by data.lua or routes.lua and nothing in it is run.
BotShare = {}

BotShare.MAX_LENGTH = 400000

local HEADER = 'KINETIXBOT1'
local KINDS = { profile = true, route = true }

local function checksum(text) -- Adler-32
    local first, second = 1, 0
    for index = 1, #text do
        first = (first + text:byte(index)) % 65521
        second = (second + first) % 65521
    end
    return string.format('%04x%04x', second, first)
end

local function encode(kind, value)
    local ok, contents = pcall(json.encode, value)
    if not ok then
        g_logger.error('[BOT] not exported: ' .. tostring(contents))
        return nil
    end
    local body = base64.encode(contents)
    return table.concat({ HEADER, kind, checksum(kind .. body), body }, ':')
end

-- the names of friends are of who made the profile: they stay out
function BotShare.fromProfile(profile)
    local copy = table.recursivecopy(profile)
    copy.friend.names = ''
    return encode('profile', { format = BotData.FORMAT, profiles = { copy } })
end

function BotShare.fromRoute(route)
    return encode('route', { format = BotRoutes.FORMAT, name = route.name, steps = route.steps })
end

-- returns the kind and the profile or route; nil and the reason (key of tr()) when it cannot be used
function BotShare.read(text)
    text = type(text) == 'string' and text or ''
    if #text > BotShare.MAX_LENGTH then return nil, 'This code is too long.' end
    text = text:gsub('%s+', '') -- line breaks put in by a chat or an e-mail
    local header, kind, sum, body = text:match('^(%u+%d+):(%a+):(%x+):([%w+/=]+)$')
    if not header or not header:find('^KINETIXBOT') then return nil, 'There is no code of the bot in the clipboard. Copy the whole code first.' end
    if header ~= HEADER or not KINDS[kind] then return nil, 'This code was made by a newer client.' end
    if checksum(kind .. body) ~= sum then return nil, 'This code is not complete. Copy it again.' end
    local ok, raw = pcall(function() return json.decode(base64.decode(body)) end)
    local value
    if ok and type(raw) == 'table' then
        if kind == 'profile' then
            local data = BotData.sanitize(raw)
            value = data and data.profiles[1]
        else
            value = BotRoutes.sanitize(raw, BotImporter.freeName(type(raw.name) == 'string' and raw.name or ''))
            if value and #value.steps == 0 then value = nil end
        end
    end
    if not value then return nil, 'This code cannot be used by this client.' end
    return kind, value
end

-- how many points speak, trade or spend money: worth a look before the first run
function BotShare.countServices(route)
    local count = 0
    for _, step in ipairs(route.steps) do
        if step.kind == 'say' or step.npc then count = count + 1 end
    end
    return count
end
