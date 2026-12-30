-- Texts of the windows of our own server, in extended opcodes of their own (233 guilds, 234 characters on sale). A request
-- is one line, a verb and its fields, with a tab between them. An answer has one line per thing it tells; the first
-- begins with what it is about.

WindowText = {}

local ESCAPES = { ['\\'] = '\\\\', ['\n'] = '\\n', ['\t'] = '\\t' }
local UNESCAPES = { ['\\'] = '\\', n = '\n', t = '\t' }

function WindowText.escape(value)
    if type(value) == 'boolean' then
        return value and '1' or '0'
    elseif type(value) == 'number' then
        return string.format('%.0f', value)
    end
    return (value:gsub('\r', ''):gsub('[\\\n\t]', ESCAPES))
end

function WindowText.unescape(field)
    return (field:gsub('\\(.)', UNESCAPES))
end

function WindowText.split(buffer)
    local lines = {}
    for line in (buffer .. '\n'):gmatch('([^\n]*)\n') do
        local fields = {}
        for field in (line .. '\t'):gmatch('([^\t]*)\t') do
            fields[#fields + 1] = WindowText.unescape(field)
        end
        lines[#lines + 1] = fields
    end
    return lines
end

-- names: how each field is called; '#name' is a number and '?name' is yes or no
function WindowText.read(fields, names, from)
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

function WindowText.request(verb, ...)
    local fields = { verb }
    for i = 1, select('#', ...) do
        fields[i + 1] = WindowText.escape((select(i, ...)))
    end
    return table.concat(fields, '\t')
end
