-- Healing tab: shows the fields of healing.lua and writes them back. The profile is the only state.
BotHealingTab = {}

local page
local getProfile, changed
local updating = false

-- key of tr() at the side of each limit
local LABELS = {
    healSpells1 = 'Health below', healSpells2 = 'Health below', healSpells3 = 'Health below',
    friend = 'Health below', shield = 'Shield below', manaTraining = 'Mana from'
}
local SHIELD_WORDS = 'utamo vita'

local function edit(change)
    if updating then return end
    change(getProfile())
    changed()
end

-- ---------------------------------------------------------------- setup

local function bindRow(widget, row, limit)
    widget.on.onCheckChange = function(_, checked) edit(function(profile) row(profile).on = checked end) end
    if widget.percent then
        widget.percent.onValueChange = function(_, value)
            edit(function(profile) row(profile)[limit and limit(row(profile)) or 'percent'] = value end)
        end
    end
end

local function supportLimit(row) return row.when == 'monsters' and 'monsters' or 'percent' end

local function ownWeapons()
    local player, list = g_game.getLocalPlayer(), {}
    for _, weapon in ipairs(BotHealing.WEAPONS) do
        if player:getInventoryCount(weapon.id, 0) > 0 then list[#list + 1] = weapon end
    end
    return list
end

local function child(id) return page:recursiveGetChildById(id) end

-- profile: function() -> the profile in use; onChange: called after each change
function BotHealingTab.setup(widget, profile, onChange)
    page, getProfile, changed = widget, profile, onChange

    for index = 1, BotHealing.SPELL_ROWS do
        local function row(data) return data.healSpells[index] end
        local line = child('healSpells' .. index)
        bindRow(line, row)
        BotSlots.bindSpell(line.slot, 'healSpells', row, getProfile, edit)
    end
    for index = 1, BotHealing.POTION_ROWS do
        local function row(data) return data.potions[index] end
        local line = child('potions' .. index)
        bindRow(line, row)
        BotSlots.bindItem(line.slot, function() return BotHealing.usablePotions(BotGame.picture()) end,
            'Your character cannot drink any potion.', row, edit, function(data, potion)
                data.item = potion.id
                if potion.restores ~= 'both' then data.kind = potion.restores end
            end)
        line.choice:addOption(tr('Health'), 'health')
        line.choice:addOption(tr('Mana'), 'mana')
        line.choice.onOptionChange = function(_, _, value) edit(function(data) row(data).kind = value end) end
    end
    for _, field in ipairs({ 'friend', 'support', 'manaTraining' }) do
        local function row(data) return data[field] end
        bindRow(child(field), row, field == 'support' and supportLimit or nil)
        BotSlots.bindSpell(child(field).slot, field, row, getProfile, edit)
    end
    bindRow(child('shield'), function(data) return data.shield end)

    local who = child('who')
    who:addOption(tr('My party'), 'party')
    who:addOption(tr('These names'), 'names')
    who.onOptionChange = function(_, _, value) edit(function(data) data.friend.who = value end) end
    child('names'):setMaxLength(200)
    child('names').onTextChange = function(_, text) edit(function(data) data.friend.names = text end) end

    local when = child('support').choice
    when:addOption(tr('Health'), 'health')
    when:addOption(tr('Monsters'), 'monsters')
    when.onOptionChange = function(_, _, value) edit(function(data) data.support.when = value end) end

    local function exercise(data) return data.exercise end
    bindRow(child('exercise'), exercise)
    BotSlots.bindItem(child('exercise').slot, ownWeapons, 'You have no exercise weapon.', exercise, edit,
        function(data, weapon) data.item = weapon.id end)
end

-- ---------------------------------------------------------------- drawing

local function showRow(widget, row)
    widget.on:setChecked(row.on)
    if widget.percent then widget.percent:setValue(row.percent) end
end

-- picture and problems change by themselves while the window is open
function BotHealingTab.refreshState()
    local picture = BotGame.picture()
    if not page or not picture then return end
    local profile = getProfile()
    local problems = BotHealing.problems(profile, picture)
    for _, id in ipairs({ 'healSpells1', 'healSpells2', 'healSpells3', 'potions1', 'potions2', 'potions3', 'friend',
        'shield', 'support', 'manaTraining', 'exercise' }) do
        BotSlots.setProblem(child(id).slot, problems[id])
    end
    for index, row in ipairs(profile.potions) do
        child('potions' .. index).slot.count:setText(row.item ~= 0 and tostring(picture.count(row.item)) or '')
    end
    for field, box in pairs({ friend = 'friendBox', shield = 'shieldBox', support = 'supportBox' }) do
        child(box).lock:setVisible(not BotHealing.hasSpellFor(field, picture.vocation))
    end
end

function BotHealingTab.refresh()
    if not page then return end
    updating = true
    local profile = getProfile()
    for id, text in pairs(LABELS) do child(id).label:setText(tr(text)) end
    for index, row in ipairs(profile.healSpells) do
        showRow(child('healSpells' .. index), row)
        BotSlots.showSpell(child('healSpells' .. index).slot, row.words)
    end
    for index, row in ipairs(profile.potions) do
        local line, potion = child('potions' .. index), BotHealing.getPotion(row.item)
        showRow(line, row)
        BotSlots.showItem(line.slot, potion, tr('Choose a potion.'))
        line.choice:setCurrentOptionByData(row.kind, true)
        -- only the potions that give back both leave the choice to the player
        line.choice:setEnabled(potion == nil or potion.restores == 'both')
    end
    for _, field in ipairs({ 'friend', 'manaTraining' }) do
        showRow(child(field), profile[field])
        BotSlots.showSpell(child(field).slot, profile[field].words)
    end
    showRow(child('shield'), profile.shield)
    BotSlots.showSpell(child('shield').slot, SHIELD_WORDS)

    child('who'):setCurrentOptionByData(profile.friend.who, true)
    child('names'):setEnabled(profile.friend.who == 'names')
    if child('names'):getText() ~= profile.friend.names then child('names'):setText(profile.friend.names) end

    local support, line = profile.support, child('support')
    local limit = supportLimit(support)
    line.on:setChecked(support.on)
    BotSlots.showSpell(line.slot, support.words)
    line.choice:setCurrentOptionByData(support.when, true)
    line.percent:setMaximum(limit == 'monsters' and BotHealing.MAX_MONSTERS or 99)
    line.percent:setValue(support[limit])
    line.sign:setText(limit == 'monsters' and '' or '%')

    local weapon = BotHealing.getWeapon(profile.exercise.item)
    showRow(child('exercise'), profile.exercise)
    BotSlots.showItem(child('exercise').slot, weapon, tr('Choose an exercise weapon.'))
    child('exercise').label:setText(weapon and weapon.name or tr('Choose an exercise weapon.'))
    updating = false
    BotHealingTab.refreshState()
end

function BotHealingTab.terminate()
    page = nil
end
