-- Automation tab: what the bot does by itself besides healing and fighting, and the two trainings (fields of healing.lua
-- and extras.lua). The profile is the only state; Reconnect is an option of the client and is not in it.
BotAutomationTab = {}

local page
local getProfile, changed
local updating = false

local HASTE_WORDS = 'utani hur'
local FOOD, PLATINUM = 3582, 3035 -- a ham and a coin, only pictures

-- name and note: keys of tr(). picture: words of a spell, id of an item or path of an image
local OPTIONS = {
    haste = { name = 'Auto haste', picture = HASTE_WORDS,
        note = 'Casts the strongest haste spell of your vocation whenever you are not hasted.' },
    eat = { name = 'Eat food', picture = FOOD,
        note = 'Eats common food from your containers when you are almost hungry.' },
    reconnect = { name = 'Reconnect', picture = '/images/icons/icon-refresh',
        note = 'Comes back when the connection drops. It is the option of the character list, the same for every profile.' },
    changeGold = { name = 'Change gold', picture = PLATINUM,
        note = 'Turns every full stack of coins in an open backpack into the next coin.' },
    skin = { name = 'Skin corpses', picture = BotExtras.KNIFE,
        note = 'Uses the obsidian knife on the corpses beside you, after the loot: by the cavebot at once, by hand after 3 seconds.' },
    stake = { name = 'Stake corpses', picture = BotExtras.STAKE,
        note = 'Uses the blessed wooden stake on the corpses beside you, after the loot: by the cavebot at once, by hand after 3 seconds.' }
}

local function edit(change)
    if updating then return end
    change(getProfile())
    changed()
end

local function child(id) return page:recursiveGetChildById(id) end

local function showPicture(slot, picture)
    if type(picture) == 'number' then
        slot.item:setItemId(picture)
        if picture == PLATINUM then slot.item:setItemCount(100) end
        slot.item:setVisible(true)
        return
    end
    local info = Spells.getSpellDataByWords(picture)
    if info then
        slot.picture:setSize({ width = 32, height = 32 })
        slot.picture:setImageSource(SpelllistSettings.Default.iconFile)
        slot.picture:setImageClip(Spells.getImageClip(info.clientId))
    else
        slot.picture:setImageAutoResize(true)
        slot.picture:setImageSource(picture)
    end
end

local function ownWeapons()
    local player, list = g_game.getLocalPlayer(), {}
    for _, weapon in ipairs(BotHealing.WEAPONS) do
        if player:getInventoryCount(weapon.id, 0) > 0 then list[#list + 1] = weapon end
    end
    return list
end

-- profile: function() -> the profile in use; onChange: called after each change
function BotAutomationTab.setup(widget, profile, onChange)
    page, getProfile, changed = widget, profile, onChange

    for id, option in pairs(OPTIONS) do
        local row = child(id)
        showPicture(row.slot, option.picture)
        row.check.onCheckChange = function(_, checked)
            if id ~= 'reconnect' then
                edit(function(data) data[id] = checked end)
            elseif not updating then
                g_settings.set('autoReconnect', checked)
                BotAutomationTab.refresh()
            end
        end
    end
    child('hasteInPz').onCheckChange = function(_, checked) edit(function(data) data.hasteInPz = checked end) end

    local function training(data) return data.manaTraining end
    BotSlots.bindRow(child('manaTraining'), training, edit)
    BotSlots.bindSpell(child('manaTraining').slot, 'manaTraining', training, getProfile, edit)

    local function exercise(data) return data.exercise end
    BotSlots.bindRow(child('exercise'), exercise, edit)
    BotSlots.bindItem(child('exercise').slot, ownWeapons, 'You have no exercise weapon.', exercise, edit,
        function(data, weapon) data.item = weapon.id end)
end

-- what changes by itself while the window is open
function BotAutomationTab.refreshState()
    local picture = BotGame.picture()
    if not page or not picture then return end
    local profile = getProfile()
    local problems = BotHealing.problems(profile, picture)
    BotSlots.setProblem(child('manaTraining'), problems.manaTraining)
    BotSlots.setProblem(child('exercise'), problems.exercise)
    local hunt = BotExtras.problems(profile, picture)
    for id, option in pairs(OPTIONS) do
        local note = child(id).note
        note:setText(tr(hunt[id] or option.note))
        note:setOn(hunt[id] ~= nil)
    end
end

function BotAutomationTab.refresh()
    if not page then return end
    updating = true
    local profile = getProfile()
    for id, option in pairs(OPTIONS) do
        local row, on = child(id), profile[id]
        if id == 'reconnect' then on = g_settings.getBoolean('autoReconnect', false) end
        row.check:setChecked(on)
        row.title:setText(tr(option.name))
        row.title:setChecked(on)
    end
    child('hasteInPz'):setChecked(profile.hasteInPz)
    child('hasteInPz'):setEnabled(profile.haste)

    BotSlots.showRow(child('manaTraining'), profile.manaTraining)
    BotSlots.showSpell(child('manaTraining'), profile.manaTraining.words)
    local weapon = BotHealing.getWeapon(profile.exercise.item)
    BotSlots.showRow(child('exercise'), profile.exercise)
    BotSlots.showItem(child('exercise'), weapon, 'Choose an exercise weapon.',
        weapon and (weapon.far and 'Works at a distance.' or 'Only beside the dummy.'))
    updating = false
    BotAutomationTab.refreshState()
end

function BotAutomationTab.terminate()
    page = nil
end
