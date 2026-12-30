-- Supplies tab: the fields of services.lua. The profile is the only state.
BotSuppliesTab = {}

local MAX_CARRIED = 20 -- other items of the character offered in the menu

local page
local getProfile, changed
local updating = false

local function edit(change)
    if updating then return end
    change(getProfile())
    changed()
end

local function child(id) return page:recursiveGetChildById(id) end

-- what can be chosen: potions and runes, then what the character carries
local function entries()
    local list, seen, picture = {}, {}, BotGame.picture()
    local function add(id, name)
        if not seen[id] then
            seen[id] = true
            list[#list + 1] = { id = id, name = name }
        end
    end
    for _, potion in ipairs(BotHealing.usablePotions(picture)) do add(potion.id, potion.name) end
    for _, rune in ipairs(BotCombat.RUNES) do add(rune.id, rune.name) end
    for index, id in ipairs(BotGame.carriedItems()) do
        if index <= MAX_CARRIED then add(id, BotCavebotTab.itemName(id)) end
    end
    return list
end

-- profile: function() -> the profile in use; onChange: called after each change
function BotSuppliesTab.setup(widget, profile, onChange)
    page, getProfile, changed = widget, profile, onChange

    for index = 1, BotServices.SUPPLY_ROWS do
        local line = child('supply' .. index)
        local function row(data) return data.supplies[index] end
        BotSlots.bindItem(line.slot, entries, 'You have no item.', row, edit, function(target, entry)
            target.item = entry.id
            if target.max == 0 then target.min, target.max = 20, 100 end
        end)
        for _, field in ipairs({ 'min', 'max' }) do
            line[field].onValueChange = function(_, value) edit(function(data) row(data)[field] = value end) end
        end
    end
    child('minCapacity').value:setMaximum(BotServices.MAX_CAPACITY)
    child('minStamina').value:setMaximum(BotServices.MAX_STAMINA)
    for _, field in ipairs({ 'minCapacity', 'minStamina' }) do
        child(field).value.onValueChange = function(_, value) edit(function(data) data[field] = value end) end
    end
end

-- { [row] = key of tr() }
function BotSuppliesTab.problems(profile)
    local found = {}
    for index, row in ipairs(profile.supplies) do
        if row.item > 0 and row.max < row.min then found['supply' .. index] = 'It buys less than the minimum.' end
    end
    return found
end

local function showLimit(id, text, low)
    child(id).now:setText(text)
    child(id).now:setOn(low)
end

-- what changes by itself while the window is open
function BotSuppliesTab.refreshState()
    local picture = BotGame.picture()
    if not page or not picture then return end
    local profile = getProfile()
    local problems = BotSuppliesTab.problems(profile)
    for index, row in ipairs(profile.supplies) do
        local line, count = child('supply' .. index), row.item > 0 and picture.count(row.item) or 0
        if row.item > 0 then line.normalInfo = tr('You have %d', count) end
        BotSlots.setProblem(line, problems['supply' .. index])
        if row.item > 0 and count < row.min then line.info:setOn(true) end
    end
    showLimit('minCapacity', tr('Now: %d oz', math.floor(picture.capacity)), picture.capacity < profile.minCapacity)
    showLimit('minStamina', tr('Now: %d h %02d min', math.floor(picture.stamina / 60), picture.stamina % 60),
        picture.stamina < profile.minStamina * 60)

    local state = child('supplyState')
    local used = BotServices.hasSupplies(profile)
    local low = used and BotServices.lowSupply(profile, picture)
    if not used then
        state:setText(tr('Nothing chosen: the route never needs to go to town.'))
    elseif low then
        state:setText(tr('Time to go to town: not enough %s.', type(low) == 'number' and BotCavebotTab.itemName(low) or tr(low)))
    else
        state:setText(tr('You have enough of everything to hunt.'))
    end
    state:setChecked(used and not low)
    state:setOn(low ~= nil and low ~= false)
end

function BotSuppliesTab.refresh()
    if not page then return end
    updating = true
    local profile = getProfile()
    for index, row in ipairs(profile.supplies) do
        local line = child('supply' .. index)
        local name = row.item > 0 and BotCavebotTab.itemName(row.item) or nil
        BotSlots.showItem(line, name and { id = row.item, name = name } or nil, 'Choose an item.')
        line.title:setChecked(name ~= nil)
        for _, field in ipairs({ 'min', 'max' }) do
            line[field]:setValue(row[field])
            line[field]:setEnabled(name ~= nil)
        end
    end
    child('minCapacity').label:setText(tr('Capacity (oz)'))
    child('minStamina').label:setText(tr('Stamina (h)'))
    for _, field in ipairs({ 'minCapacity', 'minStamina' }) do child(field).value:setValue(profile[field]) end
    updating = false
    BotSuppliesTab.refreshState()
end

function BotSuppliesTab.terminate()
    page = nil
end
