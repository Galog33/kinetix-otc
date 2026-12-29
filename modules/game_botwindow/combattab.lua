-- Combat tab: shows the fields of combat.lua and writes them back. The profile is the only state.
BotCombatTab = {}

local page
local getProfile, changed
local updating = false

local CHECKS = { 'autoAttack', 'autoTarget', 'aimTarget', 'combo', 'handFirst', 'safe' }
local MODE_TEXTS = {
    nearest = 'Nearest', weakest = 'Lowest health', nearestWeakest = 'Nearest and weakest',
    strongest = 'Highest health', crowd = 'Most monsters around'
}

local function edit(change)
    if updating then return end
    change(getProfile())
    changed()
end

local function child(id) return page:recursiveGetChildById(id) end

local function usableRunes()
    local picture, list = BotGame.picture(), {}
    for _, rune in ipairs(BotCombat.RUNES) do
        if picture and BotCombat.canUseRune(rune, picture) then list[#list + 1] = rune end
    end
    return list
end

-- profile: function() -> the profile in use; onChange: called after each change
function BotCombatTab.setup(widget, profile, onChange)
    page, getProfile, changed = widget, profile, onChange

    for index = 1, BotCombat.ROWS do
        local function row(data) return data.attacks[index] end
        local line = child('attacks' .. index)
        line.on.onCheckChange = function(_, checked) edit(function(data) row(data).on = checked end) end
        line.mana.onValueChange = function(_, value) edit(function(data) row(data).mana = value end) end
        line.creatures.onValueChange = function(_, value) edit(function(data) row(data).creatures = value end) end
        for priority = 1, BotCombat.ROWS do line.priority:addOption(tostring(priority), priority) end
        line.priority.onOptionChange = function(_, _, value)
            edit(function(data) BotCombat.setPriority(data, index, value) end)
        end
        if BotCombat.isRuneRow(index) then
            BotSlots.bindItem(line.slot, usableRunes, 'Your character cannot use any rune.', row, edit,
                function(data, rune) data.item = rune.id end)
        else
            BotSlots.bindSpell(line.slot, 'attacks', row, getProfile, edit)
        end
    end
    for _, field in ipairs(CHECKS) do
        child(field).onCheckChange = function(_, checked) edit(function(data) data[field] = checked end) end
    end
    for _, mode in ipairs(BotCombat.TARGET_MODES) do child('targetMode'):addOption(tr(MODE_TEXTS[mode]), mode) end
    child('targetMode').onOptionChange = function(_, _, value) edit(function(data) data.targetMode = value end) end
    for _, field in ipairs({ 'stance', 'aura' }) do
        local function row(data) return data[field] end
        child(field).on.onCheckChange = function(_, checked) edit(function(data) row(data).on = checked end) end
        BotSlots.bindSpell(child(field).slot, field, row, getProfile, edit)
    end
end

-- what changes by itself while the window is open
function BotCombatTab.refreshState()
    local picture = BotGame.picture()
    if not page or not picture then return end
    local profile = getProfile()
    local problems = BotCombat.problems(profile, picture)
    for index, row in ipairs(profile.attacks) do
        local slot = child('attacks' .. index).slot
        BotSlots.setProblem(slot, problems['attacks' .. index])
        slot.count:setText(row.item ~= 0 and tostring(picture.count(row.item)) or '')
    end
    for _, field in ipairs({ 'stance', 'aura' }) do
        BotSlots.setProblem(child(field).slot, problems[field])
        child(field).lock:setVisible(not BotHealing.hasSpellFor(field, picture.vocation))
    end
end

function BotCombatTab.refresh()
    if not page then return end
    updating = true
    local profile = getProfile()
    for index, row in ipairs(profile.attacks) do
        local line, shape = child('attacks' .. index), BotCombat.getShape(row)
        line.on:setChecked(row.on)
        line.mana:setValue(row.mana)
        line.creatures:setValue(row.creatures)
        -- only an attack that hits an area has creatures to count
        line.creatures:setEnabled(shape == nil or shape.offsets ~= nil)
        line.priority:setCurrentOptionByData(row.priority, true)
        if BotCombat.isRuneRow(index) then
            local rune = BotCombat.getRune(row.item)
            BotSlots.showItem(line.slot, rune, tr('Choose a rune.'))
            line.label:setText(rune and rune.name or tr('Choose a rune.'))
        else
            local info = row.words ~= '' and Spells.getSpellDataByWords(row.words)
            BotSlots.showSpell(line.slot, row.words)
            line.label:setText(info and info.name or tr('Choose a spell.'))
        end
    end
    for _, field in ipairs(CHECKS) do child(field):setChecked(profile[field]) end
    child('targetMode'):setCurrentOptionByData(profile.targetMode, true)
    child('targetMode'):setEnabled(profile.autoTarget)
    for field, empty in pairs({ stance = 'Stance', aura = 'Aura' }) do
        local line, row = child(field), profile[field]
        local info = row.words ~= '' and Spells.getSpellDataByWords(row.words)
        line.on:setChecked(row.on)
        BotSlots.showSpell(line.slot, row.words)
        line.label:setText(info and info.name or tr(empty))
    end
    updating = false
    BotCombatTab.refreshState()
end

function BotCombatTab.terminate()
    page = nil
end
