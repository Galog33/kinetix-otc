-- Healing tab: shows the fields of healing.lua and writes them back. The profile is the only state.
BotHealingTab = {}

local page
local getProfile, changed
local updating = false

local SHIELD_WORDS = 'utamo vita'
local CHOICE_SPACE = 88 -- the list of a potion row and the space beside it
-- keys of tr()
local RESTORES = { health = 'Restores health', mana = 'Restores mana', both = 'Restores both' }

local function edit(change)
    if updating then return end
    change(getProfile())
    changed()
end

-- ---------------------------------------------------------------- setup

local function supportLimit(row) return row.when == 'monsters' and 'monsters' or 'percent' end

local function child(id) return page:recursiveGetChildById(id) end

-- profile: function() -> the profile in use; onChange: called after each change
function BotHealingTab.setup(widget, profile, onChange)
    page, getProfile, changed = widget, profile, onChange

    for index = 1, BotHealing.SPELL_ROWS do
        local function row(data) return data.healSpells[index] end
        local line = child('healSpells' .. index)
        BotSlots.bindRow(line, row, edit)
        BotSlots.bindSpell(line.slot, 'healSpells', row, getProfile, edit)
    end
    for index = 1, BotHealing.POTION_ROWS do
        local function row(data) return data.potions[index] end
        local line = child('potions' .. index)
        BotSlots.bindRow(line, row, edit)
        BotSlots.bindItem(line.slot, function() return BotHealing.usablePotions(BotGame.picture()) end,
            'Your character cannot drink any potion.', row, edit, function(data, potion)
                data.item = potion.id
                if potion.restores ~= 'both' then data.kind = potion.restores end
            end)
        line.choice:addOption(tr('Health'), 'health')
        line.choice:addOption(tr('Mana'), 'mana')
        line.choice.onOptionChange = function(_, _, value) edit(function(data) row(data).kind = value end) end
    end
    for _, field in ipairs({ 'friend', 'support' }) do
        local function row(data) return data[field] end
        BotSlots.bindRow(child(field), row, edit, field == 'support' and supportLimit or nil)
        BotSlots.bindSpell(child(field).slot, field, row, getProfile, edit)
    end
    BotSlots.bindRow(child('shield'), function(data) return data.shield end, edit)
    child('shield').slot.fixed = true

    local who = child('who')
    who:addOption(tr('My party'), 'party')
    who:addOption(tr('These names'), 'names')
    who.onOptionChange = function(_, _, value) edit(function(data) data.friend.who = value end) end
    child('names'):setMaxLength(200)
    child('names').onTextChange = function(_, text) edit(function(data) data.friend.names = text end) end

    local when = child('supportWhen')
    when:addOption(tr('Health'), 'health')
    when:addOption(tr('Monsters'), 'monsters')
    when.onOptionChange = function(_, _, value) edit(function(data) data.support.when = value end) end
end

-- ---------------------------------------------------------------- drawing

-- picture and problems change by themselves while the window is open
function BotHealingTab.refreshState()
    local picture = BotGame.picture()
    if not page or not picture then return end
    local profile = getProfile()
    local problems = BotHealing.problems(profile, picture)
    for _, id in ipairs({ 'healSpells1', 'healSpells2', 'healSpells3', 'potions1', 'potions2', 'potions3', 'friend',
        'shield', 'support' }) do
        BotSlots.setProblem(child(id), problems[id])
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
    for index, row in ipairs(profile.healSpells) do
        BotSlots.showRow(child('healSpells' .. index), row)
        BotSlots.showSpell(child('healSpells' .. index), row.words)
    end
    local choices = false
    for index, row in ipairs(profile.potions) do
        local line, potion = child('potions' .. index), BotHealing.getPotion(row.item)
        BotSlots.showRow(line, row)
        BotSlots.showItem(line, potion, 'Choose a potion.', potion and RESTORES[potion.restores])
        line.choice:setCurrentOptionByData(row.kind, true)
        -- only the potions that give back both leave the choice to the player; in the others the name takes its place
        local both = potion ~= nil and potion.restores == 'both'
        line.choice:setEnabled(both)
        line.choice:setVisible(both)
        for _, text in ipairs({ line.title, line.info }) do text:setMarginRight(both and 8 or 8 - CHOICE_SPACE) end
        choices = choices or both
    end
    child('potionKindTitle'):setVisible(choices)
    BotSlots.showRow(child('friend'), profile.friend)
    BotSlots.showSpell(child('friend'), profile.friend.words)
    BotSlots.showRow(child('shield'), profile.shield)
    BotSlots.showSpell(child('shield'), SHIELD_WORDS)

    child('who'):setCurrentOptionByData(profile.friend.who, true)
    child('names'):setEnabled(profile.friend.who == 'names')
    if child('names'):getText() ~= profile.friend.names then child('names'):setText(profile.friend.names) end

    local support, line = profile.support, child('support')
    local limit = supportLimit(support)
    line.on:setChecked(support.on)
    line.title:setChecked(support.on)
    BotSlots.showSpell(line, support.words)
    child('supportWhen'):setCurrentOptionByData(support.when, true)
    line.percent:setMaximum(limit == 'monsters' and BotHealing.MAX_MONSTERS or 99)
    line.percent:setValue(support[limit])
    line.sign:setText(limit == 'monsters' and '' or '%')
    child('supportLimit'):setText(limit == 'monsters' and tr('From') or tr('Below'))
    updating = false
    BotHealingTab.refreshState()
end

function BotHealingTab.terminate()
    page = nil
end
