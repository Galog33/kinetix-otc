-- Combat: which attack goes now, which monster is the target and which stance is kept. Pure functions, as healing.lua:
-- they get the profile and the picture of the game and return actions.
--   picture, besides the fields of healing.lua: position, direction, magicLevel, following, autoWalking, held (the player
--   is attacking by hand), target { id, name, monster, position, inSight }, monsterList { { id, position, health, inSight } },
--   players { { position, party } }, mayTarget (true or false while the cavebot runs), lastAttack (row sent last), attackReady(info), stanceActive(info)
BotCombat = {}

BotCombat.SPELL_ROWS = 5
BotCombat.RUNE_ROWS = 2
BotCombat.ROWS = BotCombat.SPELL_ROWS + BotCombat.RUNE_ROWS
BotCombat.MAX_CREATURES = 20
BotCombat.CROWD = 3 -- squares around a monster, for "most monsters around"
BotCombat.TARGET_MODES = { 'nearest', 'weakest', 'nearestWeakest', 'strongest', 'crowd' }

-- after the healing and before the trainings
BotCombat.PRIORITY = { stance = 66, aura = 67, target = 68, attack = 70 }

local ATTACK_GROUP, CRIPPLING_GROUP, STANCE_GROUP = 1, 6, 11

-- id: of the item; spell: of its cooldown; key: of its area in the data of the Magical Archive
local function rune(name, id, spell, level, magic, vocations)
    return { name = name, id = id, spell = spell, level = level, magic = magic, vocations = vocations, key = name:gsub('%s+', '') }
end
BotCombat.RUNES = {
    rune('sudden death rune', 3155, 21, 45, 15),
    rune('avalanche rune', 3161, 115, 30, 4),
    rune('great fireball rune', 3191, 16, 30, 4),
    rune('stone shower rune', 3175, 116, 28, 4),
    rune('thunderstorm rune', 3202, 117, 28, 4),
    rune('explosion rune', 3200, 18, 31, 6),
    rune('icicle rune', 3158, 114, 28, 4),
    rune('fireball rune', 3189, 15, 27, 4),
    rune('holy missile rune', 3182, 130, 27, 4, { 3, 7 }),
    rune('stalagmite rune', 3179, 77, 24, 3),
    rune('heavy magic missile rune', 3198, 8, 25, 3),
    rune('light magic missile rune', 3174, 7, 15, 0),
    rune('light stone shower rune', 21351, 180, 1, 0),
    rune('lightest missile rune', 21352, 179, 1, 0, { 1, 2, 3, 5, 6, 7 })
}

function BotCombat.getRune(id)
    for _, entry in ipairs(BotCombat.RUNES) do
        if entry.id == id then return entry end
    end
end

function BotCombat.isRuneRow(index) return index > BotCombat.SPELL_ROWS end

-- ---------------------------------------------------------------- fields of the profile

local attacks = {}
for index = 1, BotCombat.ROWS do
    attacks[index] = { on = false, words = '', item = 0, mana = 0, creatures = 1, priority = index }
end

local function isWhole(value, first, last)
    return value == math.floor(value) and value >= first and value <= last
end

BotData.addFields({
    attacks = attacks,
    autoAttack = true,
    autoTarget = false,
    targetMode = 'nearest',
    aimTarget = true,
    combo = false,
    handFirst = true,
    safe = true,
    stance = { on = false, words = '' },
    aura = { on = false, words = '' }
}, {
    mana = function(value) return isWhole(value, 0, 99) end,
    creatures = function(value) return isWhole(value, 1, BotCombat.MAX_CREATURES) end,
    priority = function(value) return isWhole(value, 1, BotCombat.ROWS) end,
    targetMode = function(value) return table.contains(BotCombat.TARGET_MODES, value) end,
    -- each priority belongs to one row
    attacks = function(list)
        local used = {}
        for _, row in ipairs(list) do
            if used[row.priority] then return false end
            used[row.priority] = true
        end
        return true
    end
})

-- the row that had the priority gets the old one of this row
function BotCombat.setPriority(profile, index, priority)
    for _, row in ipairs(profile.attacks) do
        if row.priority == priority then row.priority = profile.attacks[index].priority end
    end
    profile.attacks[index].priority = priority
end

local function isInstantOf(group)
    return function(info) return info.type == 'Instant' and info.group[group] ~= nil end
end
BotHealing.FILTERS.attacks = isInstantOf(ATTACK_GROUP)
BotHealing.FILTERS.stance = isInstantOf(STANCE_GROUP)
BotHealing.FILTERS.aura = isInstantOf(CRIPPLING_GROUP)

-- ---------------------------------------------------------------- squares hit

-- spells the data of the Magical Archive does not have; chain: squares each jump reaches. ASSUMED(15.40): these areas
local SQUARE_3 = { '111', '131', '111' }
local SQUARE_5 = { '11111', '11111', '11311', '11111', '11111' }
local ROUND_5 = { '01110', '11111', '11311', '11111', '01110' }
local EXTRA = {
    ['exori scu'] = { area = SQUARE_3 },
    ['exevo mort ora'] = { target = true, area = SQUARE_5 },
    ['exori dir san'] = { target = true, area = ROUND_5 },
    ['exori dir moe'] = { target = true, area = ROUND_5 },
    ['exori mas amp pug'] = { target = true, area = { '0011100', '0111110', '1111111', '1113111', '1111111', '0111110', '0011100' } },
    ['exevo fur tera'] = { target = true, jump = 4 },
    ['exevo fur frigo'] = { target = true, jump = 4 },
    ['exori med pug'] = { jump = 4 },
    ['exori gran mas nia'] = { jump = 3 }
}

-- the squares of an area drawn facing north, from its origin (2: not hit, 3: hit)
local function offsetsOf(area)
    local originX, originY = math.ceil(#area[1] / 2), math.ceil(#area / 2)
    for y, line in ipairs(area) do
        local x = line:find('[23]')
        if x then
            originX, originY = x, y
            break
        end
    end
    local offsets = {}
    for y, line in ipairs(area) do
        for x = 1, #line do
            local value = line:sub(x, x)
            if value == '1' or value == '3' then
                offsets[#offsets + 1] = { x = x - originX, y = y - originY }
            end
        end
    end
    return offsets
end

local function squareOffsets(radius)
    local offsets = {}
    for x = -radius, radius do
        for y = -radius, radius do offsets[#offsets + 1] = { x = x, y = y } end
    end
    return offsets
end

local shapes = {}

-- { center = 'self' | 'target' | 'front', offsets (nil: only the target), range }. key: words of the spell or key of the rune
local function makeShape(key, info)
    local archive = modules.game_cyclopedia and modules.game_cyclopedia.SpellPreviewData or {}
    local data = EXTRA[key] or archive[key]
    local range = info and info.range and info.range > 0 and info.range or nil
    if not data or not data.area and not data.jump then
        return { center = 'target', range = range }
    end
    local center = data.direction and 'front' or (data.target or not info) and 'target' or 'self'
    return { center = center, range = range, offsets = data.area and offsetsOf(data.area) or squareOffsets(data.jump) }
end

-- row: { words } of a spell or { item } of a rune; nil while the slot is empty
function BotCombat.getShape(row)
    local runeInfo = BotCombat.getRune(row.item)
    local info = not runeInfo and row.words ~= '' and Spells.getSpellDataByWords(row.words) or nil
    if not runeInfo and not info then return nil end
    local key = runeInfo and runeInfo.key or info.words
    shapes[key] = shapes[key] or makeShape(key, info)
    return shapes[key]
end

-- the side the server turns to for a spell aimed at the target: north or south on a perfect diagonal
function BotCombat.directionTo(from, to)
    local dx, dy = to.x - from.x, to.y - from.y
    if math.abs(dx) > math.abs(dy) then
        return dx > 0 and East or West
    end
    return dy > 0 and South or North
end

local TURN = {
    [North] = function(x, y) return x, y end,
    [East] = function(x, y) return -y, x end,
    [South] = function(x, y) return -x, -y end,
    [West] = function(x, y) return y, -x end
}
-- walking in a diagonal the character looks to the side
local SIDES = { [NorthEast] = East, [SouthEast] = East, [NorthWest] = West, [SouthWest] = West }

local function squaresHit(shape, profile, picture)
    local center, turn = picture.position, TURN[North]
    if shape.center == 'target' then
        center = picture.target.position
    elseif shape.center == 'front' then
        local direction = SIDES[picture.direction] or picture.direction
        if profile.aimTarget and picture.target then
            direction = BotCombat.directionTo(picture.position, picture.target.position)
        end
        turn = TURN[direction] or turn
        local x, y = turn(0, -1)
        center = { x = center.x + x, y = center.y + y }
    end
    local squares = {}
    for _, offset in ipairs(shape.offsets) do
        local x, y = turn(offset.x, offset.y)
        squares[(center.x + x) .. ',' .. (center.y + y)] = true
    end
    return squares
end

local function countIn(squares, creatures, accepts)
    local count = 0
    for _, creature in ipairs(creatures) do
        if squares[creature.position.x .. ',' .. creature.position.y] and (not accepts or accepts(creature)) then
            count = count + 1
        end
    end
    return count
end

-- ---------------------------------------------------------------- why a row cannot act (key of tr()), nil when it can

local function runeProblem(row, picture)
    local info = BotCombat.getRune(row.item)
    if not info then
        return 'Choose a rune.'
    elseif info.vocations and not table.contains(info.vocations, picture.vocation) then
        return 'Your vocation cannot use this rune.'
    elseif picture.level < info.level then
        return 'Your level is too low for this rune.'
    elseif picture.magicLevel < info.magic then
        return 'Your magic level is too low for this rune.'
    elseif picture.count(row.item) == 0 then
        return 'You have none left.'
    end
end

local function attackProblem(row, index, picture)
    if BotCombat.isRuneRow(index) then
        return runeProblem(row, picture)
    end
    return BotHealing.spellProblem(row.words, 'attacks', picture)
end

function BotCombat.canUseRune(info, picture)
    return (not info.vocations or table.contains(info.vocations, picture.vocation)) and
        picture.level >= info.level and picture.magicLevel >= info.magic
end

-- { ['attacks1'] = key of tr() } of the rows that are on
function BotCombat.problems(profile, picture)
    local found = {}
    for index, row in ipairs(profile.attacks) do
        found['attacks' .. index] = row.on and attackProblem(row, index, picture) or nil
    end
    for _, field in ipairs({ 'stance', 'aura' }) do
        found[field] = profile[field].on and BotHealing.spellProblem(profile[field].words, field, picture) or nil
    end
    return found
end

-- ---------------------------------------------------------------- decisions

local function distance(from, to)
    return math.max(math.abs(from.x - to.x), math.abs(from.y - to.y))
end

-- the target can be hit by this shape
local function reachesTarget(shape, profile, picture)
    local target = picture.target
    return target ~= nil and target.inSight and (target.monster or not profile.safe) and
        (not shape.range or distance(picture.position, target.position) <= shape.range)
end

local function isStranger(player) return not player.party end

local function canHit(row, profile, picture)
    local shape = BotCombat.getShape(row)
    if shape.center == 'target' and not reachesTarget(shape, profile, picture) then
        return false
    elseif not shape.offsets then
        return true
    end
    local squares = squaresHit(shape, profile, picture)
    if profile.safe and countIn(squares, picture.players, isStranger) > 0 then
        return false
    end
    return countIn(squares, picture.monsterList) >= row.creatures
end

local function cooldownOf(row, index)
    if BotCombat.isRuneRow(index) then
        return { id = BotCombat.getRune(row.item).spell, group = { [ATTACK_GROUP] = 2000 } }
    end
    return Spells.getSpellDataByWords(row.words)
end

local function canAttack(row, index, profile, picture)
    return row.on and picture.mana >= row.mana and not attackProblem(row, index, picture) and
        picture.attackReady(cooldownOf(row, index)) and canHit(row, profile, picture)
end

-- the first row that can go. in a combo the count goes on from the row sent last instead of starting again
local function attack(profile, picture)
    if not profile.autoAttack or picture.protectionZone or profile.handFirst and picture.held then return end
    local last = profile.combo and picture.lastAttack and profile.attacks[picture.lastAttack]
    local best, bestTurn
    for index, row in ipairs(profile.attacks) do
        local turn = last and (row.priority - last.priority - 1) % BotCombat.ROWS or row.priority
        if (not best or turn < bestTurn) and canAttack(row, index, profile, picture) then
            best, bestTurn = index, turn
        end
    end
    if not best then return end
    local row = profile.attacks[best]
    if BotCombat.isRuneRow(best) then
        return { id = 'attack', kind = 'rune', row = best, item = row.item, creature = picture.target.id }
    end
    -- the words with an aim option go to the target; the others ignore it
    local shape = BotCombat.getShape(row)
    return { id = 'attack', kind = 'attack', row = best, words = row.words,
        aimed = shape.center == 'target' or profile.aimTarget and picture.target ~= nil }
end

-- each mode: the numbers that decide, the first one first; the lowest wins
local ORDER = {
    nearest = function(monster, picture) return { distance(picture.position, monster.position) } end,
    weakest = function(monster, picture) return { monster.health, distance(picture.position, monster.position) } end,
    nearestWeakest = function(monster, picture) return { distance(picture.position, monster.position), monster.health } end,
    strongest = function(monster, picture) return { -monster.health, distance(picture.position, monster.position) } end,
    crowd = function(monster, picture)
        local around = 0
        for _, other in ipairs(picture.monsterList) do
            if distance(other.position, monster.position) <= BotCombat.CROWD then around = around + 1 end
        end
        return { -around, distance(picture.position, monster.position) }
    end
}

local function comesBefore(first, second)
    for index = 1, #first do
        if first[index] ~= second[index] then return first[index] < second[index] end
    end
    return false
end

-- a new target only when there is none: the chosen one, also by hand, is kept until it dies or gets away
local function chooseTarget(profile, picture)
    local allowed = picture.mayTarget -- the cavebot decides while it runs
    if allowed == nil then allowed = profile.autoTarget and not picture.following and not picture.autoWalking end
    if not allowed or picture.protectionZone or picture.target then return end
    local best, bestOrder
    for _, monster in ipairs(picture.monsterList) do
        if monster.inSight and not monster.skipped then
            local order = ORDER[profile.targetMode](monster, picture)
            order[#order + 1] = monster.id -- always the same one between equals
            if not best or comesBefore(order, bestOrder) then
                best, bestOrder = monster, order
            end
        end
    end
    return best and { id = 'target', kind = 'target', creature = best.id, name = best.name }
end

local function keepStance(profile, picture, field)
    local row = profile[field]
    if not row.on or BotHealing.spellProblem(row.words, field, picture) then return end
    local info = Spells.getSpellDataByWords(row.words)
    if not picture.stanceActive(info) and picture.spellReady(info) then
        return { id = field, kind = 'spell', words = row.words }
    end
end

function BotCombat.decide(profile, picture)
    local wanted = {}
    for _, action in ipairs({
        keepStance(profile, picture, 'stance') or false,
        keepStance(profile, picture, 'aura') or false,
        chooseTarget(profile, picture) or false,
        attack(profile, picture) or false
    }) do
        if action then
            action.priority = BotCombat.PRIORITY[action.id]
            wanted[#wanted + 1] = action
        end
    end
    return wanted
end
