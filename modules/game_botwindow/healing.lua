-- Healing: what to do with what is seen in the game. Pure functions: they get the profile and a picture of the game
-- (game.lua makes it) and return actions; nothing here reads a widget or sends a packet.
--   picture: health, mana (percent), manaPoints, level, vocation, premium, shield (percent, 0 without it), hasted,
--            partyBuff, protectionZone, regeneration (seconds of food left), monsters (near the character),
--            friends { { name, health, party } }, training, dummy(itemId), count(itemId), spellReady(info), manaCost(info)
BotHealing = {}

BotHealing.SPELL_ROWS = 3
BotHealing.POTION_ROWS = 3
BotHealing.MAX_MONSTERS = 20
BotHealing.EAT_BELOW = 60 -- seconds of food left

-- the lowest number goes first
BotHealing.PRIORITY = {
    healSpell = 10, potionHealth = 20, potionMana = 30, friend = 40, shield = 50, haste = 60, support = 65,
    manaTraining = 80, eat = 90, exercise = 95
}

local HEALING_GROUP, CRIPPLING_GROUP, STANCE_GROUP = 2, 6, 11
local SHIELD_WORDS = 'utamo vita'
local HASTE_WORDS = { 'utani gran hur', 'utani hur' } -- the strongest first
-- they last: cast again only after the effect is gone
local HASTE_SPELLS = { ['utani hur'] = true, ['utani gran hur'] = true, ['utani tempo hur'] = true }

local SORCERER, DRUID, PALADIN, KNIGHT, MONK = { 1, 5 }, { 2, 6 }, { 3, 7 }, { 4, 8 }, { 9, 10 }
local function any(...)
    local list = {}
    for _, vocation in ipairs({ ... }) do
        for _, id in ipairs(vocation) do list[#list + 1] = id end
    end
    return list
end

-- restores: what it gives back; level and vocations: who can drink it
BotHealing.POTIONS = {
    { id = 7876, name = 'small health potion', restores = 'health' },
    { id = 266, name = 'health potion', restores = 'health' },
    { id = 236, name = 'strong health potion', restores = 'health', level = 50, vocations = any(PALADIN, KNIGHT, MONK) },
    { id = 239, name = 'great health potion', restores = 'health', level = 80, vocations = KNIGHT },
    { id = 7643, name = 'ultimate health potion', restores = 'health', level = 130, vocations = KNIGHT },
    { id = 23375, name = 'supreme health potion', restores = 'health', level = 200, vocations = KNIGHT },
    { id = 7642, name = 'great spirit potion', restores = 'both', level = 80, vocations = any(PALADIN, MONK) },
    { id = 23374, name = 'ultimate spirit potion', restores = 'both', level = 130, vocations = any(PALADIN, MONK) },
    { id = 268, name = 'mana potion', restores = 'mana' },
    { id = 237, name = 'strong mana potion', restores = 'mana', level = 50 },
    { id = 238, name = 'great mana potion', restores = 'mana', level = 80, vocations = any(SORCERER, DRUID, PALADIN, MONK) },
    { id = 23373, name = 'ultimate mana potion', restores = 'mana', level = 130, vocations = any(SORCERER, DRUID) }
}

-- far: works away from the dummy
local function weapon(name, id, far) return { id = id, name = name, far = far } end
BotHealing.WEAPONS = {}
for kind, ids in pairs({
    sword = { 28552, 35279, 35285 }, axe = { 28553, 35280, 35286 }, club = { 28554, 35281, 35287 },
    bow = { 28555, 35282, 35288 }, rod = { 28556, 35283, 35289 }, wand = { 28557, 35284, 35290 },
    shield = { 44065, 44066, 44067 }, wraps = { 50293, 50294, 50295 }
}) do
    local far = kind == 'bow' or kind == 'rod' or kind == 'wand'
    for index, prefix in ipairs({ '', 'durable ', 'lasting ' }) do
        table.insert(BotHealing.WEAPONS, weapon(prefix .. 'exercise ' .. kind, ids[index], far))
    end
end
table.sort(BotHealing.WEAPONS, function(a, b) return a.id < b.id end)

-- common food only: dishes with a bonus and event sweets are left for the player
BotHealing.FOOD = {
    3582, 3583, 3725, 3577, 3578, 3579, 3600, 3602, 3601, 3607, 3606, 3585, 3586, 3587, 3592, 3593, 3595, 3596, 3597,
    3723, 3724, 3726, 3727, 3728, 3729, 3731, 3732, 7158, 7159, 12310, 21146, 22187
}

local function find(list, id)
    for _, entry in ipairs(list) do
        if entry.id == id then return entry end
    end
end
function BotHealing.getPotion(id) return find(BotHealing.POTIONS, id) end
function BotHealing.getWeapon(id) return find(BotHealing.WEAPONS, id) end

-- ---------------------------------------------------------------- fields of the profile

local function percentRow(extra)
    local row = { on = false, percent = 50 }
    for key, value in pairs(extra) do row[key] = value end
    return row
end

local function rows(count, extra, percents)
    local list = {}
    for index = 1, count do
        list[index] = percentRow(extra)
        list[index].percent = percents[index]
    end
    return list
end

BotData.addFields({
    healSpells = rows(BotHealing.SPELL_ROWS, { words = '' }, { 80, 60, 40 }),
    potions = rows(BotHealing.POTION_ROWS, { item = 0, kind = 'health' }, { 60, 40, 50 }),
    manaTraining = percentRow({ words = '', percent = 95 }),
    exercise = { on = false, item = 0 },
    friend = percentRow({ words = '', percent = 60, who = 'party', names = '' }),
    shield = percentRow({}),
    support = percentRow({ words = '', when = 'health', monsters = 3 }),
    haste = false,
    hasteInPz = false,
    eat = false
}, {
    percent = function(value) return value == math.floor(value) and value >= 1 and value <= 99 end,
    monsters = function(value) return value == math.floor(value) and value >= 1 and value <= BotHealing.MAX_MONSTERS end,
    kind = function(value) return value == 'health' or value == 'mana' end,
    who = function(value) return value == 'party' or value == 'names' end,
    when = function(value) return value == 'health' or value == 'monsters' end
})

-- ---------------------------------------------------------------- which spells fit where

local function hasGroup(info, group) return info.group and info.group[group] ~= nil end
local function isRecovery(info) return info.words:find('^utura') ~= nil end

-- the spells that ask for a place or a side need a hand on the mouse
local function isAimed(info)
    local aim = modules.game_spellaim
    return aim and aim.getAimedSpell(info.words) ~= nil or false
end

BotHealing.FILTERS = {
    healSpells = function(info)
        return info.type == 'Instant' and hasGroup(info, HEALING_GROUP) and not info.needTarget and not isRecovery(info)
    end,
    friend = function(info)
        return info.type == 'Instant' and hasGroup(info, HEALING_GROUP) and info.needTarget and info.parameter
    end,
    -- the stances and the auras (crippling group) are of the Combat tab: casting one again turns it off
    support = function(info)
        return info.type == 'Instant' and not info.parameter and not isAimed(info) and
            (isRecovery(info) or hasGroup(info, 3)) and not hasGroup(info, STANCE_GROUP) and
            not hasGroup(info, CRIPPLING_GROUP) and info.words ~= SHIELD_WORDS
    end,
    manaTraining = function(info)
        return info.type == 'Instant' and not info.parameter and not info.needTarget and not isAimed(info) and
            not hasGroup(info, STANCE_GROUP) and not hasGroup(info, CRIPPLING_GROUP)
    end
}

-- the vocation has at least one spell for this block (0: no vocation known, everything is shown)
function BotHealing.hasSpellFor(field, vocation)
    if vocation == 0 then return true end
    if field == 'shield' then
        return table.contains(Spells.getSpellDataByWords(SHIELD_WORDS).vocations, vocation)
    end
    for _, info in pairs(SpellInfo.Default) do
        if table.contains(info.vocations, vocation) and BotHealing.FILTERS[field](info) then
            return true
        end
    end
    return false
end

-- ---------------------------------------------------------------- why a row cannot act (key of tr()), nil when it can

local function spellProblem(words, field, picture)
    if words == '' then return 'Choose a spell.' end
    local info = Spells.getSpellDataByWords(words)
    if not info or not BotHealing.FILTERS[field](info) then
        return 'This spell cannot be used here.'
    elseif not table.contains(info.vocations, picture.vocation) then
        return 'Your vocation cannot cast this spell.'
    elseif picture.level < info.level then
        return 'Your level is too low for this spell.'
    elseif picture.manaPoints < picture.manaCost(info) then
        return 'You do not have enough mana.'
    end
end
BotHealing.spellProblem = spellProblem

local function canDrink(potion, picture)
    return picture.level >= (potion.level or 0) and
        (not potion.vocations or table.contains(potion.vocations, picture.vocation))
end

function BotHealing.usablePotions(picture)
    local list = {}
    for _, potion in ipairs(BotHealing.POTIONS) do
        if canDrink(potion, picture) then list[#list + 1] = potion end
    end
    return list
end

local function potionProblem(row, picture)
    local potion = BotHealing.getPotion(row.item)
    if not potion then
        return 'Choose a potion.'
    elseif not canDrink(potion, picture) then
        return 'Your character cannot drink this potion.'
    elseif picture.count(row.item) == 0 then
        return 'You have none left.'
    end
end

local function exerciseProblem(row, picture)
    if not BotHealing.getWeapon(row.item) then
        return 'Choose an exercise weapon.'
    elseif picture.count(row.item) == 0 then
        return 'You have none left.'
    elseif not picture.protectionZone then
        return 'You must be in a protection zone.'
    elseif not picture.training and not picture.dummy(row.item) then
        return 'There is no exercise dummy in reach.'
    end
end

local function shieldProblem(picture)
    local info = Spells.getSpellDataByWords(SHIELD_WORDS)
    if not table.contains(info.vocations, picture.vocation) then
        return 'Your vocation cannot cast this spell.'
    elseif picture.level < info.level then
        return 'Your level is too low for this spell.'
    elseif picture.manaPoints < picture.manaCost(info) then
        return 'You do not have enough mana.'
    end
end

-- { ['healSpells1'] = key of tr() } of the rows that are on
function BotHealing.problems(profile, picture)
    local found = {}
    for index, row in ipairs(profile.healSpells) do
        found['healSpells' .. index] = row.on and spellProblem(row.words, 'healSpells', picture) or nil
    end
    for index, row in ipairs(profile.potions) do
        found['potions' .. index] = row.on and potionProblem(row, picture) or nil
    end
    for _, field in ipairs({ 'manaTraining', 'friend', 'support' }) do
        found[field] = profile[field].on and spellProblem(profile[field].words, field, picture) or nil
    end
    if profile.friend.on and not found.friend and profile.friend.who == 'names' and profile.friend.names:trim() == '' then
        found.friend = 'Write the names, separated by commas.'
    end
    found.shield = profile.shield.on and shieldProblem(picture) or nil
    found.exercise = profile.exercise.on and exerciseProblem(profile.exercise, picture) or nil
    return found
end

-- ---------------------------------------------------------------- decisions

-- of the rows whose limit was reached, the lowest limit first: it is the most urgent. rows that cannot act are skipped
local function mostUrgent(list, isReached, canAct)
    local best
    for _, row in ipairs(list) do
        if row.on and isReached(row) and canAct(row) and (not best or row.percent < best.percent) then
            best = row
        end
    end
    return best
end

local function spellAction(id, words, target)
    return { id = id, kind = 'spell', words = words, target = target }
end

local function canCast(words, field, picture)
    return not spellProblem(words, field, picture) and picture.spellReady(Spells.getSpellDataByWords(words))
end

local function healSpell(profile, picture)
    local row = mostUrgent(profile.healSpells, function(row) return picture.health < row.percent end,
        function(row) return canCast(row.words, 'healSpells', picture) end)
    return row and spellAction('healSpell', row.words)
end

local function potion(profile, picture, kind, id)
    local row = mostUrgent(profile.potions, function(row) return row.kind == kind and picture[kind] < row.percent end,
        function(row) return not potionProblem(row, picture) end)
    return row and { id = id, kind = 'potion', item = row.item }
end

function BotHealing.parseNames(text)
    local names = {}
    for name in (text .. ','):gmatch('(.-),') do
        name = name:trim():lower()
        if name ~= '' then names[name] = true end
    end
    return names
end

local function healFriend(profile, picture)
    local row = profile.friend
    if not row.on or not canCast(row.words, 'friend', picture) then return end
    local names = row.who == 'names' and BotHealing.parseNames(row.names)
    local weakest
    for _, friend in ipairs(picture.friends) do
        local chosen = names and names[friend.name:lower()] or not names and friend.party
        -- 0: gone or just seen, there is nobody to heal
        if chosen and friend.health > 0 and friend.health < row.percent and
            (not weakest or friend.health < weakest.health) then
            weakest = friend
        end
    end
    return weakest and spellAction('friend', row.words, weakest.name)
end

local function magicShield(profile, picture)
    if profile.shield.on and not picture.protectionZone and picture.shield < profile.shield.percent and
        not shieldProblem(picture) and picture.spellReady(Spells.getSpellDataByWords(SHIELD_WORDS)) then
        return spellAction('shield', SHIELD_WORDS)
    end
end

local function haste(profile, picture)
    if not profile.haste or picture.hasted or picture.protectionZone and not profile.hasteInPz then return end
    for _, words in ipairs(HASTE_WORDS) do
        local info = Spells.getSpellDataByWords(words)
        if table.contains(info.vocations, picture.vocation) and picture.level >= info.level and
            (picture.premium or not info.premium) and picture.manaPoints >= picture.manaCost(info) then
            return picture.spellReady(info) and spellAction('haste', words) or nil
        end
    end
end

local function support(profile, picture)
    local row = profile.support
    if not row.on or picture.protectionZone or not canCast(row.words, 'support', picture) then return end
    if HASTE_SPELLS[row.words] and picture.hasted or row.words:find(' mas ', 1, true) and picture.partyBuff then return end
    local reached
    if row.when == 'monsters' then
        reached = picture.monsters >= row.monsters
    else
        reached = picture.health < row.percent
    end
    return reached and spellAction('support', row.words) or nil
end

local function manaTraining(profile, picture)
    local row = profile.manaTraining
    if row.on and picture.mana >= row.percent and canCast(row.words, 'manaTraining', picture) then
        return spellAction('manaTraining', row.words)
    end
end

local function eat(profile, picture)
    if not profile.eat or picture.regeneration >= BotHealing.EAT_BELOW then return end
    for _, item in ipairs(BotHealing.FOOD) do
        if picture.count(item) > 0 then
            return { id = 'eat', kind = 'food', item = item }
        end
    end
end

local function exercise(profile, picture)
    local row = profile.exercise
    if row.on and not picture.training and not exerciseProblem(row, picture) then
        return { id = 'exercise', kind = 'exercise', item = row.item, target = picture.dummy(row.item) }
    end
end

-- the actions wanted now, each with its priority
function BotHealing.decide(profile, picture)
    local wanted = {}
    local function add(action)
        if action then
            action.priority = BotHealing.PRIORITY[action.id]
            wanted[#wanted + 1] = action
        end
    end
    add(healSpell(profile, picture))
    -- one potion at a time: mana waits for health
    add(potion(profile, picture, 'health', 'potionHealth') or potion(profile, picture, 'mana', 'potionMana'))
    add(healFriend(profile, picture))
    add(magicShield(profile, picture))
    add(haste(profile, picture))
    add(support(profile, picture))
    add(manaTraining(profile, picture))
    add(eat(profile, picture))
    add(exercise(profile, picture))
    return wanted
end
