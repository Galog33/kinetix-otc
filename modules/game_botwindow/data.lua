-- Bot data: the profiles of a character and the file they are saved in. No widget keeps state: the window draws from
-- these tables and the engine reads them.
BotData = {}

BotData.FORMAT = 1
BotData.MAX_PROFILES = 10
BotData.MAX_NAME_LENGTH = 30
-- the same in every language: the name belongs to the player and is not translated later
BotData.FIRST_NAME = 'Bot 1'
-- raise it when the text of the terms changes: every character is asked again
BotData.TERMS_VERSION = 1

-- fields of a profile besides its name: [key] = { default = value, check = function(value) -> boolean }.
-- A value that fails the check goes back to the default. Each function of the bot adds its own.
BotData.FIELDS = {}

-- the saved value has the same shape as the default: same keys, same types; checks: [key] = function(value) -> boolean
local function hasShape(value, default, checks, key)
    if type(value) ~= type(default) then
        return false
    end
    if type(default) ~= 'table' then
        return not checks[key] or checks[key](value)
    end
    for name, inner in pairs(default) do
        if not hasShape(value[name], inner, checks, name) then
            return false
        end
    end
    for name in pairs(value) do
        if default[name] == nil then
            return false
        end
    end
    return not checks[key] or checks[key](value)
end

function BotData.addFields(defaults, checks)
    for key, default in pairs(defaults) do
        BotData.FIELDS[key] = {
            default = default,
            check = function(value) return hasShape(value, default, checks, key) end
        }
    end
end

local function trimName(name)
    return type(name) == 'string' and name:trim() or ''
end

function BotData.newProfile(name)
    local profile = { name = name }
    for key, field in pairs(BotData.FIELDS) do
        profile[key] = type(field.default) == 'table' and table.recursivecopy(field.default) or field.default
    end
    return profile
end

function BotData.new()
    return { format = BotData.FORMAT, terms = 0, current = 1, profiles = { BotData.newProfile(BotData.FIRST_NAME) } }
end

function BotData.findProfile(data, name)
    name = trimName(name):lower()
    for index, profile in ipairs(data.profiles) do
        if profile.name:lower() == name then
            return index
        end
    end
end

-- why a name cannot be used, nil when it can. ignoreIndex: the profile being renamed
function BotData.nameError(data, name, ignoreIndex)
    name = trimName(name)
    if name == '' then
        return tr('Enter a name.')
    elseif #name > BotData.MAX_NAME_LENGTH then
        return tr('The name can have at most %d characters.', BotData.MAX_NAME_LENGTH)
    end
    local found = BotData.findProfile(data, name)
    if found and found ~= ignoreIndex then
        return tr('There is already a profile with this name.')
    end
end

function BotData.currentProfile(data)
    return data.profiles[data.current]
end

-- source: index of the profile to copy, nil for an empty one. Returns the index of the new profile, which is chosen
function BotData.addProfile(data, name, source)
    if #data.profiles >= BotData.MAX_PROFILES or BotData.nameError(data, name) then
        return nil
    end
    local profile = source and table.recursivecopy(data.profiles[source]) or BotData.newProfile('')
    profile.name = trimName(name)
    table.insert(data.profiles, profile)
    data.current = #data.profiles
    return data.current
end

function BotData.renameProfile(data, index, name)
    if not data.profiles[index] or BotData.nameError(data, name, index) then
        return false
    end
    data.profiles[index].name = trimName(name)
    return true
end

-- the last profile cannot be deleted
function BotData.removeProfile(data, index)
    if #data.profiles <= 1 or not data.profiles[index] then
        return false
    end
    table.remove(data.profiles, index)
    if data.current > index or data.current > #data.profiles then
        data.current = data.current - 1
    end
    return true
end

function BotData.nextProfile(data)
    data.current = data.current % #data.profiles + 1
    return data.current
end

local function isIndex(value, count)
    return type(value) == 'number' and value == math.floor(value) and value >= 1 and value <= count
end

-- what was read from the file, field by field: only known fields with valid values pass. nil when it is not a file of
-- the bot or was written by a newer client
function BotData.sanitize(raw)
    if type(raw) ~= 'table' or type(raw.format) ~= 'number' or raw.format > BotData.FORMAT or
        type(raw.profiles) ~= 'table' then
        return nil
    end
    local data = { format = BotData.FORMAT, terms = type(raw.terms) == 'number' and raw.terms or 0, current = 1, profiles = {} }
    for index, saved in ipairs(raw.profiles) do
        if #data.profiles < BotData.MAX_PROFILES and type(saved) == 'table' and not BotData.nameError(data, saved.name) then
            local profile = BotData.newProfile(trimName(saved.name))
            for key, field in pairs(BotData.FIELDS) do
                if saved[key] ~= nil and field.check(saved[key]) then
                    profile[key] = saved[key]
                end
            end
            table.insert(data.profiles, profile)
            if raw.current == index then
                data.current = #data.profiles
            end
        end
    end
    if #data.profiles == 0 then
        return nil
    end
    if not isIndex(data.current, #data.profiles) then
        data.current = 1
    end
    return data
end

function BotData.filePath(playerId)
    return '/characterdata/' .. playerId .. '/bot.json'
end

-- returns the data and, when the file could not be used, the path of the copy kept of it
function BotData.load(playerId)
    local path = BotData.filePath(playerId)
    if not g_resources.fileExists(path) then
        return BotData.new()
    end
    local contents = g_resources.readFileContents(path)
    local ok, raw = pcall(json.decode, contents)
    local data = ok and BotData.sanitize(raw) or nil
    if data then
        return data
    end
    local backup = path .. '.bak'
    g_resources.writeFileContents(backup, contents)
    g_logger.warning('[BOT] unreadable profiles, copy kept in ' .. backup)
    return BotData.new(), backup
end

function BotData.save(playerId, data)
    for _, dir in ipairs({ '/characterdata', '/characterdata/' .. playerId }) do
        if not g_resources.directoryExists(dir) then
            g_resources.makeDir(dir)
        end
    end
    local ok, contents = pcall(json.encode, data, 2)
    if not ok then
        g_logger.error('[BOT] profiles not saved: ' .. tostring(contents))
        return false
    end
    return g_resources.writeFileContents(BotData.filePath(playerId), contents)
end
