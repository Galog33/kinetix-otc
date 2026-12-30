-- Bot window offline tests: profiles and their file, the queue of actions, the clock of the engine and the window.
--   powershell -File tools\run_lua_tests.ps1 -Suite botwindow
-- Each result goes to the log as "LUATEST PASS|FAIL <name>". Nothing here talks to a server.

local passed, failed = 0, 0
local PLAYER_ID = 990001 -- of nobody: its folder is removed at the end
local FOLDER = '/characterdata/' .. PLAYER_ID

local function report(name, ok, detail)
    if ok then
        passed = passed + 1
        g_logger.info('LUATEST PASS ' .. name)
    else
        failed = failed + 1
        g_logger.info('LUATEST FAIL ' .. name .. ' ' .. tostring(detail or ''))
    end
end

local function eq(actual, expected, label)
    if actual ~= expected then
        error((label or 'value') .. ': expected ' .. tostring(expected) .. ', got ' .. tostring(actual), 2)
    end
end

local function test(name, fn)
    report(name, pcall(fn))
end

local bot = modules.game_botwindow
local online = false
local ownLocale

local function removeFiles()
    if not g_resources.directoryExists(FOLDER) then return end
    -- other modules save there too when the game ends
    for _, name in ipairs(g_resources.listDirectoryFiles(FOLDER, false, false)) do g_resources.deleteFile(FOLDER .. '/' .. name) end
    g_resources.deleteFile(FOLDER)
end

local function testData()
    local D = bot.BotData
    test('new data has one profile and the terms not accepted', function()
        local data = D.new()
        eq(#data.profiles, 1); eq(data.current, 1); eq(data.terms, 0)
    end)
    test('names: empty, long and repeated are refused', function()
        local data = D.new()
        assert(D.nameError(data, '   '), 'empty'); assert(D.nameError(data, ('x'):rep(31)), 'long')
        eq(D.nameError(data, ('x'):rep(30)), nil, '30 characters')
        D.addProfile(data, ' Hunt ')
        eq(data.profiles[2].name, 'Hunt', 'trimmed')
        assert(D.nameError(data, 'HUNT'), 'same name in capitals')
        eq(D.nameError(data, 'hunt', 2), nil, 'rename to itself')
        eq(D.addProfile(data, 'hunt'), nil, 'refused'); eq(#data.profiles, 2)
    end)
    test('at most ten profiles', function()
        local data = D.new()
        for i = 2, 10 do assert(D.addProfile(data, 'p' .. i), i) end
        eq(D.addProfile(data, 'p11'), nil); eq(#data.profiles, 10)
    end)
    test('removing keeps the chosen profile and never the last one', function()
        local data = D.new()
        D.addProfile(data, 'a'); D.addProfile(data, 'b')
        eq(data.current, 3); D.removeProfile(data, 1)
        eq(D.currentProfile(data).name, 'b', 'before the chosen'); D.removeProfile(data, 2)
        eq(D.currentProfile(data).name, 'a', 'the chosen, last of the list')
        eq(D.removeProfile(data, 1), false); eq(#data.profiles, 1)
    end)
    test('next profile goes around', function()
        local data = D.new()
        D.addProfile(data, 'a')
        eq(D.nextProfile(data), 1); eq(D.nextProfile(data), 2)
    end)
    test('a field with a bad value goes back to the default, unknown fields go away', function()
        D.FIELDS.zz = { default = { 5 }, check = function(value) return type(value) == 'table' end }
        local data = D.sanitize({ format = 1, terms = 1, current = 2, profiles = { 7, { name = 'a', zz = 'bad', other = 1 }, { name = 'A' }, { name = 'b', zz = { 9 } } } })
        local copy = D.addProfile(data, 'c', 2)
        data.profiles[copy].zz[1] = 1
        D.FIELDS.zz = nil
        eq(#data.profiles, 3); eq(D.findProfile(data, 'a'), 1); eq(data.profiles[1].zz[1], 5); eq(data.profiles[1].other, nil)
        eq(data.profiles[2].zz[1], 9, 'the copy is another table')
    end)
    test('files that are not ours or are from a newer client are refused', function()
        for _, raw in ipairs({ 'x', {}, { format = 1 }, { format = 1, profiles = {} }, { format = 99, profiles = { { name = 'a' } } } }) do
            eq(D.sanitize(raw), nil)
        end
        eq(D.sanitize({ format = 1, current = 40, profiles = { { name = 'a' } } }).current, 1, 'choice out of the list')
    end)
    test('save and load give the same back', function()
        local data = D.new()
        D.addProfile(data, 'Magi\231o'); data.terms = 1
        assert(D.save(PLAYER_ID, data))
        local loaded, backup = D.load(PLAYER_ID)
        eq(backup, nil); eq(loaded.current, 2); eq(loaded.terms, 1); eq(loaded.profiles[2].name, 'Magi\231o')
    end)
    test('a broken file is kept as .bak', function()
        g_resources.writeFileContents(FOLDER .. '/bot.json', '{ broken')
        local data, backup = D.load(PLAYER_ID)
        eq(#data.profiles, 1); eq(g_resources.readFileContents(backup), '{ broken')
    end)
end

local function testQueue()
    local now, log
    local function make()
        now, log = 1000, {}
        local queue = bot.BotQueue.new(function() return now end)
        local function push(id, priority, extra)
            local action = { id = id, priority = priority, run = function() log[#log + 1] = id end }
            for key, value in pairs(extra or {}) do action[key] = value end
            queue:push(action)
        end
        return queue, push
    end
    test('queue: priority first, then the order asked', function()
        local queue, push = make()
        push('b', 2); push('a', 1); push('c', 2)
        eq(table.concat(queue:process(), ','), 'a,b,c'); eq(table.concat(log, ','), 'a,b,c')
    end)
    test('queue: the same id is one request', function()
        local queue, push = make()
        push('a', 1); push('a', 1); eq(#queue:process(), 1)
    end)
    test('queue: a group in cooldown waits and the others go', function()
        local queue, push = make()
        push('x', 1, { group = 'use', cooldown = 500 }); push('y', 2, { group = 'use' }); push('z', 3)
        eq(table.concat(queue:process(), ','), 'x,z')
        now = 1499; eq(#queue:process(), 0); now = 1500; eq(table.concat(queue:process(), ','), 'y')
    end)
    test('queue: never more than ten in any second', function()
        local queue, push = make()
        for i = 1, 25 do push('p' .. i, i, { ttl = 10000 }) end
        eq(#queue:process(), 10); now = 1999; eq(#queue:process(), 0)
        now = 2000; eq(#queue:process(), 10); now = 3000; eq(#queue:process(), 5)
    end)
    test('queue: a late request is dropped', function()
        local queue, push = make()
        push('a', 1, { ttl = 200 }); now = 1200; eq(#queue:process(), 0); eq(queue:has('a'), false)
    end)
    test('queue: what sent nothing does not count nor block', function()
        local queue, push = make()
        push('a', 1, { group = 'g', cooldown = 900, run = function() return false end })
        eq(#queue:process(), 0); eq(queue:isBlocked('g'), false); eq(queue:available(), 10)
    end)
    test('queue: clear keeps the cooldowns', function()
        local queue, push = make()
        push('a', 1); queue:block('g', 300); queue:clear()
        eq(#queue:process(), 0); eq(queue:isBlocked('g'), true)
    end)
end

local function testEngine()
    local E = bot.BotEngine
    test('engine: does not start out of the game', function()
        online = false; eq(E.start(), false); eq(E.isRunning(), false)
    end)
    online = true
    test('engine: runs the rules and sends what they ask', function()
        local sent = 0
        E.addRule(function(queue) queue:push({ id = 'zz', priority = 1, run = function() sent = sent + 1 end }) end)
        eq(E.start(), true); eq(E.start(), false, 'twice'); E.tick(); eq(sent, 1)
        eq(E.stop('player'), true); E.tick(); eq(sent, 1, 'nothing after stop'); eq(E.stop('player'), false)
        table.remove(E.rules)
    end)
    test('engine: a rule with an error turns the bot off', function()
        E.addRule(function() error('LUATEST expected') end)
        E.start(); E.tick(); table.remove(E.rules)
        eq(E.isRunning(), false); eq(E.stopReason, 'error')
    end)
    test('engine: death turns it off', function()
        E.start(); signalcall(g_game.onDeath, 0, 0)
        for _, widget in ipairs(rootWidget:getChildren()) do -- the window of the death
            if widget:getText() == tr('You are Dead') then widget:destroy() end
        end
        eq(E.isRunning(), false); eq(E.stopReason, 'death')
    end)
end

-- ---------------------------------------------------------------- healing rules (no screen, no game)

local KNIGHT, PALADIN, SORCERER, DRUID, MONK = 8, 7, 5, 6, 9

local function picture(extra)
    local result = { health = 100, mana = 50, manaPoints = 5000, level = 400, vocation = DRUID, premium = true, shield = 0,
        hasted = true, partyBuff = false, protectionZone = false, regeneration = 900, monsters = 0, friends = {}, training = false,
        items = {}, busy = {}, dummy = function() end }
    for key, value in pairs(extra or {}) do result[key] = value end
    result.count = function(id) return result.items[id] or 0 end
    result.spellReady = function(info) return not result.busy[info.words] end
    result.manaCost = function(info) return info.mana end
    return result
end

local function profileWith(change)
    local profile = bot.BotData.newProfile('t')
    change(profile)
    return profile
end

-- "healSpell:exura vita potionHealth:7643"
local function decided(profile, seen)
    local list = {}
    for _, action in ipairs(bot.BotHealing.decide(profile, seen)) do
        list[#list + 1] = action.id .. ':' .. (action.words or action.item) ..
            (type(action.target) == 'string' and '>' .. action.target or '')
    end
    return table.concat(list, ' ')
end

local function testHealing()
    local H = bot.BotHealing
    test('healing: a new profile does nothing', function()
        eq(decided(bot.BotData.newProfile('t'), picture({ health = 1, mana = 1, hasted = false, regeneration = 0 })), '')
    end)
    local spells = profileWith(function(p)
        p.healSpells = { { on = true, words = 'exura', percent = 90 }, { on = true, words = 'exura gran', percent = 60 }, { on = true, words = 'exura vita', percent = 30 } }
    end)
    test('healing: the lowest limit reached goes first', function()
        eq(decided(spells, picture({ health = 90 })), '', 'at the limit')
        eq(decided(spells, picture({ health = 89 })), 'healSpell:exura'); eq(decided(spells, picture({ health = 45 })), 'healSpell:exura gran')
        eq(decided(spells, picture({ health = 10 })), 'healSpell:exura vita')
    end)
    test('healing: without mana, in cooldown or off, the next row goes', function()
        eq(decided(spells, picture({ health = 10, manaPoints = 100 })), 'healSpell:exura gran')
        eq(decided(spells, picture({ health = 10, busy = { ['exura vita'] = true } })), 'healSpell:exura gran')
        spells.healSpells[3].on = false; eq(decided(spells, picture({ health = 10 })), 'healSpell:exura gran'); spells.healSpells[3].on = true
        eq(decided(spells, picture({ health = 10, vocation = KNIGHT })), '', 'not a knight spell')
        eq(decided(spells, picture({ health = 10, level = 8 })), 'healSpell:exura')
    end)
    local potions = profileWith(function(p)
        p.potions = { { on = true, item = 7643, kind = 'health', percent = 60 }, { on = true, item = 239, kind = 'health', percent = 80 }, { on = true, item = 268, kind = 'mana', percent = 50 } }
    end)
    test('potions: one at a time, health before mana', function()
        local bag = { [7643] = 5, [239] = 5, [268] = 5 }
        local function at(health, mana, items) return decided(potions, picture({ vocation = KNIGHT, health = health, mana = mana, items = items or bag })) end
        eq(at(50, 10), 'potionHealth:7643'); eq(at(70, 10), 'potionHealth:239'); eq(at(100, 10), 'potionMana:268'); eq(at(100, 50), '')
        eq(at(50, 90, { [239] = 1 }), 'potionHealth:239', 'none left of the first'); eq(at(50, 10, { [268] = 1 }), 'potionMana:268')
        eq(decided(potions, picture({ vocation = DRUID, health = 50, items = bag, mana = 90 })), '', 'a druid does not drink them')
    end)
    test('potions: each vocation and level sees its own', function()
        local function ids(vocation, level) local l = {} for _, p in ipairs(H.usablePotions(picture({ vocation = vocation, level = level }))) do l[#l + 1] = p.id end return table.concat(l, ',') end
        eq(ids(KNIGHT, 400), '7876,266,236,239,7643,23375,268,237'); eq(ids(SORCERER, 400), '7876,266,268,237,238,23373')
        eq(ids(PALADIN, 130), '7876,266,236,7642,23374,268,237,238'); eq(ids(MONK, 79), '7876,266,236,268,237'); eq(ids(0, 1), '7876,266,268')
    end)
    test('friend: the weakest of the party, or of the names', function()
        local p = profileWith(function(p) p.friend = { on = true, words = 'exura sio', percent = 60, who = 'party', names = ' bob , Ana' } end)
        local seen = picture({ friends = { { name = 'Ana', health = 50, party = true }, { name = 'Leo', health = 20, party = true }, { name = 'Bob', health = 5, party = false }, { name = 'Gone', health = 0, party = true } } })
        eq(decided(p, seen), 'friend:exura sio>Leo'); p.friend.who = 'names'; eq(decided(p, seen), 'friend:exura sio>Bob')
        p.friend.names = ''; eq(decided(p, seen), ''); assert(H.problems(p, seen).friend, 'reason')
    end)
    test('shield: below the limit, not in protection zones nor for a knight', function()
        local p = profileWith(function(p) p.shield = { on = true, percent = 40 } end)
        eq(decided(p, picture({ shield = 39 })), 'shield:utamo vita'); eq(decided(p, picture({ shield = 40 })), '')
        eq(decided(p, picture({ protectionZone = true })), ''); eq(decided(p, picture({ vocation = KNIGHT })), '')
    end)
    test('haste: the strongest the character can cast', function()
        local p = profileWith(function(p) p.haste = true end)
        eq(decided(p, picture({ hasted = false })), 'haste:utani gran hur'); eq(decided(p, picture({ hasted = true })), '')
        eq(decided(p, picture({ hasted = false, vocation = KNIGHT })), 'haste:utani hur'); eq(decided(p, picture({ hasted = false, premium = false })), 'haste:utani hur')
        eq(decided(p, picture({ hasted = false, protectionZone = true })), ''); p.hasteInPz = true
        eq(decided(p, picture({ hasted = false, protectionZone = true })), 'haste:utani gran hur')
    end)
    test('support: by health or by monsters, not over its own effect', function()
        local p = profileWith(function(p) p.support = { on = true, words = 'exeta res', percent = 50, when = 'monsters', monsters = 3 } end)
        eq(decided(p, picture({ vocation = KNIGHT, monsters = 2 })), ''); eq(decided(p, picture({ vocation = KNIGHT, monsters = 3 })), 'support:exeta res')
        p.support.when, p.support.words = 'health', 'utura'; eq(decided(p, picture({ vocation = KNIGHT, health = 49 })), 'support:utura')
        p.support.words = 'utani tempo hur'; eq(decided(p, picture({ vocation = KNIGHT, health = 49 })), '')
    end)
    test('training: mana at the limit, after everything else', function()
        local p = profileWith(function(p) p.manaTraining = { on = true, words = 'utevo gran lux', percent = 95 }; p.haste = true end)
        eq(decided(p, picture({ mana = 94 })), ''); eq(decided(p, picture({ mana = 95 })), 'manaTraining:utevo gran lux')
        local list = H.decide(p, picture({ mana = 95, hasted = false })); assert(list[1].priority < list[2].priority, 'order')
    end)
    test('food: only when almost hungry', function()
        local p = profileWith(function(p) p.eat = true end)
        eq(decided(p, picture({ regeneration = 60, items = { [3582] = 1 } })), ''); eq(decided(p, picture({ regeneration = 59, items = { [3582] = 1 } })), 'eat:3582')
        eq(decided(p, picture({ regeneration = 0 })), '')
    end)
    test('exercise: in protection zones, with a dummy, once', function()
        local p = profileWith(function(p) p.exercise = { on = true, item = 28552 } end)
        local seen = { protectionZone = true, items = { [28552] = 1 }, dummy = function() return {} end }
        eq(decided(p, picture(seen)), 'exercise:28552'); seen.training = true; eq(decided(p, picture(seen)), '')
        seen.training, seen.protectionZone = false, false; eq(decided(p, picture(seen)), '')
        seen.protectionZone, seen.dummy = true, function() end; eq(decided(p, picture(seen)), ''); assert(H.problems(p, picture(seen)).exercise, 'reason')
    end)
    test('spells offered: only those that fit each block', function()
        local function fits(field, words) return H.FILTERS[field](Spells.getSpellDataByWords(words)) and true or false end
        eq(fits('healSpells', 'exura vita'), true); eq(fits('healSpells', 'exura sio'), false); eq(fits('healSpells', 'utani hur'), false); eq(fits('healSpells', 'exori'), false)
        eq(fits('friend', 'exura sio'), true); eq(fits('friend', 'exura'), false); eq(fits('friend', 'exura tio sio'), true)
        eq(fits('support', 'utura gran'), true); eq(fits('support', 'utamo tempo'), false, 'stance'); eq(fits('support', 'utamo vita'), false)
        eq(fits('manaTraining', 'utevo gran lux'), true); eq(fits('manaTraining', 'exevo gran mas vis'), true); eq(fits('manaTraining', 'exevo vis hur'), false, 'aimed')
        eq(H.hasSpellFor('friend', DRUID), true); eq(H.hasSpellFor('friend', MONK), true); eq(H.hasSpellFor('friend', KNIGHT), false)
        eq(H.hasSpellFor('shield', SORCERER), true); eq(H.hasSpellFor('shield', MONK), false); eq(H.hasSpellFor('support', KNIGHT), true)
    end)
    test('items: potions, weapons and food are what their names say in the assets', function()
        for _, list in ipairs({ H.POTIONS, H.WEAPONS }) do
            for _, entry in ipairs(list) do eq(g_things.getThingType(entry.id, ThingCategoryItem):getName():lower(), entry.name, entry.id) end
        end
        local names = {}
        for _, id in ipairs(H.FOOD) do names[#names + 1] = id .. ' ' .. g_things.getThingType(id, ThingCategoryItem):getName() end
        g_logger.info('LUATEST INFO food ' .. table.concat(names, ', '))
    end)
    test('profile fields: a value out of the limits goes back to the default', function()
        local D = bot.BotData
        local saved = { name = 'a', haste = true, shield = { on = true, percent = 100 }, support = { on = true, percent = 20, words = 'utura', when = 'health', monsters = 2 }, potions = { { on = true } } }
        local profile = D.sanitize({ format = 1, profiles = { saved } }).profiles[1]
        eq(profile.haste, true); eq(profile.shield.percent, 50); eq(profile.shield.on, false); eq(profile.support.percent, 20); eq(#profile.potions, 3)
    end)
end

-- ---------------------------------------------------------------- combat rules

local function at(x, y) return { x = 100 + x, y = 100 + y, z = 7 } end
local function monster(id, x, y, health, extra)
    local result = { id = id, name = 'm' .. id, position = at(x, y), health = health or 100, inSight = true }
    for key, value in pairs(extra or {}) do result[key] = value end
    return result
end

-- target: index in the list of monsters
local function battle(monsters, target, extra)
    local chosen = target and monsters[target]
    local seen = { position = at(0, 0), direction = North, magicLevel = 100, monsterList = monsters, players = {}, mana = 100, vocation = SORCERER,
        manaPoints = 50000, target = chosen and { id = chosen.id, name = chosen.name, monster = true, position = chosen.position, inSight = chosen.inSight } or nil }
    for key, value in pairs(extra or {}) do seen[key] = value end
    local result = picture(seen)
    result.attackReady = result.spellReady
    result.stanceActive = function(info) return (result.stances or {})[info.words] == true end
    return result
end

local function attackRows(rows, change)
    return profileWith(function(p)
        for index, row in pairs(rows) do
            p.attacks[index].on = true
            for key, value in pairs(row) do p.attacks[index][key] = value end
        end
        if change then change(p) end
    end)
end

-- "attack:exori vis" with "!" when it is aimed at the target
local function fought(profile, seen)
    local list = {}
    for _, action in ipairs(bot.BotCombat.decide(profile, seen)) do
        list[#list + 1] = action.id .. ':' .. (action.words or action.item or action.creature) .. (action.aimed and '!' or '')
    end
    return table.concat(list, ' ')
end

local function testCombat()
    local C, H = bot.BotCombat, bot.BotHealing
    local near = { monster(1, 1, 0), monster(2, 0, -2), monster(3, -5, 3) }
    test('combat: a new profile does nothing', function() eq(fought(bot.BotData.newProfile('t'), battle(near, 1)), '') end)
    test('combat: a single target spell needs a target in range and in sight', function()
        local p = attackRows({ [1] = { words = 'exori vis' } })
        eq(fought(p, battle(near)), ''); eq(fought(p, battle(near, 1)), 'attack:exori vis!'); eq(fought(p, battle(near, 3)), '', '5 squares away')
        eq(fought(p, battle({ monster(1, 1, 0, 100, { inSight = false }) }, 1)), '', 'behind a wall'); eq(fought(p, battle(near, 1, { protectionZone = true })), '')
        eq(fought(p, battle(near, 1, { held = true })), '', 'the player is attacking'); p.handFirst = false; eq(fought(p, battle(near, 1, { held = true })), 'attack:exori vis!'); p.autoAttack = false; eq(fought(p, battle(near, 1)), '')
    end)
    test('combat: mana limit, priority and the next row', function()
        local p = attackRows({ [1] = { words = 'exori vis', priority = 1 }, [2] = { words = 'exori flam', priority = 2, mana = 0 } })
        p.attacks[1].mana = 60
        eq(fought(p, battle(near, 1, { mana = 60 })), 'attack:exori vis!'); eq(fought(p, battle(near, 1, { mana = 59 })), 'attack:exori flam!')
        C.setPriority(p, 2, 1); eq(p.attacks[1].priority, 2, 'swapped'); eq(fought(p, battle(near, 1, { mana = 60 })), 'attack:exori flam!')
        eq(fought(p, battle(near, 1, { busy = { ['exori flam'] = true } })), 'attack:exori vis!')
    end)
    test('combat: areas around the character count without a target', function()
        local p = attackRows({ [1] = { words = 'exori', creatures = 2 } })
        eq(fought(p, battle(near, nil, { vocation = KNIGHT })), '', 'one next to it')
        eq(fought(p, battle({ monster(1, 1, 1), monster(2, 0, -1) }, nil, { vocation = KNIGHT })), 'attack:exori')
        eq(fought(p, battle({ monster(1, 2, 1), monster(2, 0, -1) }, nil, { vocation = KNIGHT })), '')
    end)
    test('combat: waves count on the side they will go', function()
        local p = attackRows({ [1] = { words = 'exevo vis hur', creatures = 2 } })
        local east = { monster(1, 2, 0), monster(2, 4, 1), monster(3, 0, -3) }
        eq(fought(p, battle(east, 1)), 'attack:exevo vis hur!'); eq(fought(p, battle(east, 3)), '', 'one to the north')
        eq(fought(p, battle(east, nil, { direction = East })), 'attack:exevo vis hur', 'facing'); eq(fought(p, battle(east, nil, { direction = SouthEast })), 'attack:exevo vis hur')
        eq(fought(p, battle({ monster(1, -2, 0), monster(2, -4, 1) }, 1)), 'attack:exevo vis hur!', 'west'); eq(fought(p, battle({ monster(1, 0, 2), monster(2, 1, 4) }, 1)), 'attack:exevo vis hur!', 'south')
        p.aimTarget = false; eq(fought(p, battle(east, 1)), ''); eq(fought(p, battle(east, 3, { direction = East })), 'attack:exevo vis hur')
        eq(C.directionTo(at(0, 0), at(2, 2)), South); eq(C.directionTo(at(0, 0), at(-3, 2)), West)
    end)
    test('combat: runes and spells thrown at the target count around it', function()
        local p = attackRows({ [6] = { item = 3161, creatures = 2 } })
        local group = { monster(1, 5, 0), monster(2, 6, 2), monster(3, -3, 0) }
        eq(fought(p, battle(group, 1, { items = { [3161] = 5 } })), 'attack:3161'); eq(fought(p, battle(group, 3, { items = { [3161] = 5 } })), '')
        eq(fought(p, battle(group, 1)), '', 'none left'); eq(fought(p, battle(group, 1, { items = { [3161] = 5 }, magicLevel = 3 })), '')
        eq(fought(attackRows({ [1] = { words = 'exevo mort ora', creatures = 2 } }), battle(group, 1)), 'attack:exevo mort ora!')
        eq(fought(attackRows({ [6] = { item = 3155 } }), battle(group, 1, { items = { [3155] = 1 } })), 'attack:3155', 'sudden death')
    end)
    test('combat: players are spared unless the player says so', function()
        local stranger, friend = { { position = at(1, -1) } }, { { position = at(1, -1), party = true } }
        local p = attackRows({ [1] = { words = 'exori' } })
        eq(fought(p, battle(near, 1, { vocation = KNIGHT, players = stranger })), ''); eq(fought(p, battle(near, 1, { vocation = KNIGHT, players = friend })), 'attack:exori!')
        p.safe = false; eq(fought(p, battle(near, 1, { vocation = KNIGHT, players = stranger })), 'attack:exori!')
        local strike = attackRows({ [1] = { words = 'exori vis' } })
        local enemy = { id = 9, name = 'x', monster = false, position = at(1, 0), inSight = true }
        eq(fought(strike, battle(near, nil, { target = enemy })), ''); strike.safe = false; eq(fought(strike, battle(near, nil, { target = enemy })), 'attack:exori vis!')
    end)
    test('combat: in a combo the rows take turns', function()
        local p = attackRows({ [1] = { words = 'exori vis' }, [2] = { words = 'exori flam' }, [3] = { words = 'exori mort' } }, function(p) p.combo = true end)
        local function after(last, busy) return fought(p, battle(near, 1, { lastAttack = last, busy = busy })) end
        eq(after(nil), 'attack:exori vis!'); eq(after(1), 'attack:exori flam!'); eq(after(2), 'attack:exori mort!'); eq(after(3), 'attack:exori vis!')
        eq(after(1, { ['exori flam'] = true }), 'attack:exori mort!'); p.combo = false; eq(after(1), 'attack:exori vis!')
    end)
    test('combat: the target of each mode', function()
        local list = { monster(1, 1, 0, 90), monster(2, 1, 1, 40), monster(3, 6, 0, 10), monster(4, 6, 1, 100), monster(5, 7, 1, 95) }
        local p = profileWith(function(p) p.autoTarget = true end)
        local function chosen(mode, seen) p.targetMode = mode; return fought(p, seen or battle(list)) end
        eq(chosen('nearest'), 'target:1'); eq(chosen('weakest'), 'target:3'); eq(chosen('nearestWeakest'), 'target:2'); eq(chosen('strongest'), 'target:4'); eq(chosen('crowd'), 'target:3')
        eq(chosen('nearest', battle(list, 3)), '', 'kept'); eq(chosen('nearest', battle(list, nil, { following = true })), ''); eq(chosen('nearest', battle(list, nil, { autoWalking = true })), '')
        list[1].skipped, list[2].inSight = true, false; eq(chosen('nearest'), 'target:3'); eq(chosen('nearest', battle(list, nil, { protectionZone = true })), '')
    end)
    test('combat: the stance is cast only while it is off', function()
        local p = profileWith(function(p) p.stance = { on = true, words = 'uteta flam' }; p.aura = { on = true, words = 'exori kor tempo' } end)
        eq(fought(p, battle({})), 'stance:uteta flam aura:exori kor tempo'); eq(fought(p, battle({}, nil, { stances = { ['uteta flam'] = true } })), 'aura:exori kor tempo')
        eq(fought(p, battle({}, nil, { vocation = KNIGHT })), '')
    end)
    test('combat: what each block offers', function()
        local function fits(field, words) return H.FILTERS[field](Spells.getSpellDataByWords(words)) and true or false end
        eq(fits('attacks', 'exori vis'), true); eq(fits('attacks', 'exura'), false); eq(fits('stance', 'utito tempo'), true); eq(fits('stance', 'exori kor tempo'), false)
        eq(fits('aura', 'exori kor tempo'), true); eq(fits('support', 'exori kor tempo'), false, 'casting an aura again turns it off'); eq(fits('manaTraining', 'exori moe tempo'), false)
        eq(H.hasSpellFor('aura', KNIGHT), false); eq(H.hasSpellFor('aura', SORCERER), true); for _, v in ipairs({ 5, 6, 7, 8, 9 }) do eq(H.hasSpellFor('stance', v), true, v) end
    end)
    test('combat: the names and the areas of the runes', function()
        local wide = { [3161] = 37, [3191] = 37, [3175] = 37, [3202] = 37, [3200] = 9 }
        for _, rune in ipairs(C.RUNES) do
            eq(g_things.getThingType(rune.id, ThingCategoryItem):getName():lower(), rune.name, rune.id)
            local shape = C.getShape({ item = rune.id, words = '' })
            eq(shape.center, 'target'); if wide[rune.id] then eq(#shape.offsets, wide[rune.id], rune.name) end
            local info; for _, spell in pairs(SpellInfo.Default) do if spell.id == rune.spell then info = spell end end
            if info then eq(info.name:lower(), rune.name) else g_logger.info('LUATEST INFO rune without spell ' .. rune.name) end
        end
    end)
    test('combat: every attack spell has a shape', function()
        local single = {}
        for _, info in pairs(SpellInfo.Default) do
            if H.FILTERS.attacks(info) then
                local shape = C.getShape({ words = info.words, item = 0 }); assert(shape, info.words)
                if not shape.offsets then single[#single + 1] = info.words end
            end
        end
        table.sort(single); g_logger.info('LUATEST INFO single ' .. table.concat(single, ', '))
    end)
    test('combat: two rows with the same priority are not accepted from the file', function()
        local saved = bot.BotData.newProfile('a'); saved.attacks[1].words, saved.attacks[2].priority = 'exori', 1
        eq(bot.BotData.sanitize({ format = 1, profiles = { saved } }).profiles[1].attacks[1].words, ''); saved.attacks[1].priority = 2
        eq(bot.BotData.sanitize({ format = 1, profiles = { saved } }).profiles[1].attacks[1].words, 'exori')
    end)
end

-- ---------------------------------------------------------------- the game side: what is read and what is sent

local hero = { health = 1000, maxHealth = 1000, mana = 1000, maxMana = 1000, level = 400, vocation = 14, states = 0, regeneration = 900, items = {} }
local sent = {}

local function testGame()
    local G, E = bot.BotGame, bot.BotEngine
    local talk, use, useWith = g_game.talk, g_game.useInventoryItem, g_game.useInventoryItemWith
    g_game.talk = function(text) sent[#sent + 1] = text end
    g_game.useInventoryItem = function(id) sent[#sent + 1] = 'use ' .. id end
    g_game.useInventoryItemWith = function(id) sent[#sent + 1] = 'with ' .. id; signalcall(g_game.onUseWith, {}, id) end
    local function run(profile)
        sent = {}
        local queue = E.getQueue()
        G.request(queue, bot.BotHealing.decide(profile, G.picture())); queue:process()
        return table.concat(sent, ',')
    end
    online = true
    test('game: the picture of the character', function()
        hero.health, hero.states = 250, PlayerStates.Haste + PlayerStates.Pigeon
        local seen = G.picture()
        eq(seen.health, 25); eq(seen.mana, 100); eq(seen.vocation, DRUID); eq(seen.hasted, true); eq(seen.protectionZone, true); eq(seen.monsters, 0)
        online = false; eq(G.picture(), nil, 'out of the game'); online = true
    end)
    test('game: one spell and one potion go together, and not again before the answer', function()
        G.reset(); hero.health, hero.states, hero.items = 250, 0, { [266] = 3 }
        local profile = profileWith(function(p) p.healSpells[1] = { on = true, words = 'exura vita', percent = 80 }; p.potions[1] = { on = true, item = 266, kind = 'health', percent = 80 } end)
        eq(run(profile), 'exura vita,with 266'); eq(run(profile), '', 'waiting'); eq(E.lastAction, 'health potion')
    end)
    test('game: a request that is not wanted any more leaves the queue', function()
        local queue = E.getQueue(); queue:block('food', 1000); hero.regeneration, hero.items, hero.health = 0, { [3582] = 1 }, 1000
        local profile = profileWith(function(p) p.eat = true end)
        run(profile); eq(queue:has('eat'), true); hero.regeneration = 900; run(profile); eq(queue:has('eat'), false)
    end)
    test('game: the messages of the server tell the training', function()
        hero.states = PlayerStates.Pigeon
        G.onTextMessage(0, 'You have started training on an exercise dummy.'); eq(G.picture().training, true)
        G.onTextMessage(0, 'You have stopped training.'); eq(G.picture().training, false)
        G.onTextMessage(0, 'You are already training!'); eq(G.picture().training, true); hero.states = 0; eq(G.picture().training, false)
    end)
    -- combat
    local creatures, attacking = {}, nil
    local saved = { spectators = g_map.getSpectators, byId = g_map.getCreatureById, sight = g_map.isSightClear, attack = g_game.attack, current = g_game.getAttackingCreature,
        isAttacking = g_game.isAttacking, following = g_game.isFollowing, aimed = g_game.talkAimed, clock = g_clock.millis }
    local function creature(id, x, y, extra)
        local fields = { getId = id, getName = 'm' .. id, getPosition = at(x, y), isMonster = true, isPlayer = false, isDead = false, canBeSeen = true, getHealthPercent = 100, getMasterId = 0,
            getType = 1, isLocalPlayer = false, isPartyMember = false, getShield = 0 }
        for key, value in pairs(extra or {}) do fields[key] = value end
        return setmetatable({}, { __index = function(_, key) return function() return fields[key] end end })
    end
    local skew = 0
    g_clock.millis = function() return saved.clock() + skew end
    g_map.getSpectators = function() return creatures end
    g_map.getCreatureById = function(id) for _, c in ipairs(creatures) do if c:getId() == id then return c end end end
    g_map.isSightClear = function() return true end
    g_game.attack = function(c) sent[#sent + 1] = 'attack ' .. c:getId(); attacking = c end
    g_game.getAttackingCreature = function() return attacking end
    g_game.isAttacking = function() return attacking ~= nil end
    g_game.isFollowing = function() return false end
    g_game.talkAimed = function(words, option) sent[#sent + 1] = words .. ' @' .. option end
    local function fight(profile)
        sent, skew = {}, skew + 2600 -- past the waits of the last turn
        local queue = E.getQueue()
        G.request(queue, bot.BotCombat.decide(profile, G.picture())); queue:process()
        return table.concat(sent, ',')
    end
    local function fresh() G.reset(); E.getQueue():clear(); attacking = nil; hero.states, hero.health, hero.items, hero.vocation = 0, 1000, {}, 13 end
    test('game: summons, dead and hidden creatures are not monsters; who invited is not party', function()
        fresh(); creatures = { creature(1, 1, 0), creature(2, 1, 1, { getMasterId = 5 }), creature(3, 1, 1, { getType = CreatureTypeSummonOther }), creature(4, 1, 1, { isDead = true }),
            creature(5, 1, 1, { canBeSeen = false }), creature(6, 2, 0, { isMonster = false, isPlayer = true, isPartyMember = true, getShield = ShieldWhiteYellow }), creature(7, 9, 0) }
        local seen = G.picture(); eq(#seen.monsterList, 2); eq(seen.monsters, 1); eq(seen.monsterList[2].inSight, false, 'too far'); eq(seen.players[1].party, false)
    end)
    test('game: the target is attacked once and one given back is left alone', function()
        fresh(); creatures = { creature(1, 1, 0), creature(2, 3, 0) }
        local p = profileWith(function(p) p.autoTarget = true end)
        eq(fight(p), 'attack 1'); eq(fight(p), '', 'kept'); attacking = nil; eq(fight(p), 'attack 1', 'later: again'); attacking = nil
        G.picture(); eq(fight(p), 'attack 2', 'given back at once')
    end)
    test('game: waves go with the aim at the target, strikes with the words', function()
        fresh(); creatures = { creature(1, 1, 0) }; attacking = creatures[1]
        local p = attackRows({ [1] = { words = 'exevo vis hur' } }); eq(fight(p), 'exevo vis hur @3'); p.aimTarget = false; hero.direction = 1; eq(fight(p), 'exevo vis hur @0')
        eq(fight(attackRows({ [1] = { words = 'exori vis' } })), 'exori vis'); hero.items = { [3155] = 1 }; eq(fight(attackRows({ [6] = { item = 3155 } })), 'with 3155'); eq(E.lastAction, 'sudden death rune')
    end)
    test('game: an attack the server refuses gives its turn away for a while', function()
        fresh(); attacking = creatures[1]
        local p = attackRows({ [1] = { words = 'exori vis' }, [2] = { words = 'exori flam' } })
        eq(fight(p), 'exori vis'); eq(fight(p), 'exori vis'); eq(fight(p), 'exori vis'); eq(fight(p), 'exori flam', 'after three tries')
        fresh(); attacking = creatures[1]; for _ = 1, 5 do eq(fight(p), 'exori vis'); G.onSpellCooldown(88) end
    end)
    test('game: an attack made by hand holds the bot, its own does not', function()
        fresh(); attacking = creatures[1]
        G.onTalkSent('Exori Flam'); eq(G.picture().held, true); skew = skew + 2100; eq(G.picture().held, false); G.onTalkSent('exura'); G.onTalkSent('hello'); eq(G.picture().held, false)
        G.onUseWith({}, 3155); eq(G.picture().held, true); fresh(); fight(attackRows({ [1] = { words = 'exori vis' } })); eq(G.picture().held, false)
    end)
    test('game: the stance is known by the messages and by the cooldown', function()
        fresh(); hero.vocation = 11
        local p = profileWith(function(p) p.stance = { on = true, words = 'utamo tempo' } end)
        eq(fight(p), 'utamo tempo'); G.onTextMessage(0, 'Protector deactivated.'); G.onSpellCooldown(132); eq(fight(p), 'utamo tempo', 'it was on: once more')
        G.onTextMessage(0, 'Protector activated.'); G.onSpellCooldown(132); eq(fight(p), ''); G.reset(); eq(fight(p), '', 'kept after entering again')
        G.onTextMessage(0, 'Blood Rage activated.'); eq(fight(p), 'utamo tempo', 'the other took its place')
        hero.vocation = 15; p.stance.words = 'utori virtu'; eq(fight(p), 'utori virtu'); G.onSpellCooldown(274); eq(fight(p), '', 'no message: the cooldown tells')
    end)
    g_map.getSpectators, g_map.getCreatureById, g_map.isSightClear, g_clock.millis = saved.spectators, saved.byId, saved.sight, saved.clock
    g_game.attack, g_game.getAttackingCreature, g_game.isAttacking, g_game.isFollowing, g_game.talkAimed = saved.attack, saved.current, saved.isAttacking, saved.following, saved.aimed
    creatures, attacking = {}, nil; G.reset(); hero.vocation = 14
    g_game.talk, g_game.useInventoryItem, g_game.useInventoryItemWith = talk, use, useWith
end

-- ---------------------------------------------------------------- cavebot

local ROUTE_FOLDER = '/bot-routes/'
local TEST_ROUTES = { 'zz luatest', 'zz luatest two', 'ZZ LuaTest', 'zz luatest 2' }
local function removeRoutes() for _, name in ipairs(TEST_ROUTES) do if g_resources.fileExists(ROUTE_FOLDER .. name .. '.json') then g_resources.deleteFile(ROUTE_FOLDER .. name .. '.json') end end end
local function place(x, y, z) return { x = x, y = y, z = z or 7 } end
local function walkStep(x, y, z) return { kind = 'walk', x = x, y = y, z = z or 7 } end
local function routeOf(...) return { format = 1, name = 'r', steps = { ... } } end
local function kindsOf(route) local list = {}; for _, s in ipairs(route.steps) do list[#list + 1] = s.kind .. (s.x and ' ' .. s.x .. ',' .. s.y .. ',' .. s.z or '') end; return table.concat(list, '|') end

local function testRoutes()
    local R = bot.BotRoutes
    test('routes: every kind of step is saved and read back', function()
        removeRoutes()
        local route = R.new('zz luatest')
        for _, s in ipairs({ walkStep(10, 20), { kind = 'stairs', x = 10, y = 20, z = 7, dir = 0 }, { kind = 'use', x = 1, y = 2, z = 3, item = 1948 }, { kind = 'useWith', x = 1, y = 2, z = 3, item = 3003 },
            { kind = 'label', name = 'hunt' }, { kind = 'jump', name = 'hunt' }, { kind = 'wait', seconds = 5, junk = 1 } }) do assert(R.add(route, s), s.kind) end
        assert(R.save(route)); local loaded = R.load('zz luatest')
        eq(#loaded.steps, 7); eq(loaded.steps[2].dir, 0); eq(loaded.steps[4].item, 3003); eq(loaded.steps[7].junk, nil); eq(table.contains(R.list(), 'zz luatest'), true)
    end)
    test('routes: a bad step refuses the file and leaves it as it is', function()
        for _, s in ipairs({ { kind = 'function' }, { kind = 'walk', x = 1.5, y = 1, z = 7 }, { kind = 'walk', x = 1, y = 1, z = 16 }, { kind = 'stairs', x = 1, y = 1, z = 7, dir = 8 }, { kind = 'wait', seconds = 0 }, { kind = 'label', name = '' }, 7 }) do
            eq(R.sanitize({ format = 1, steps = { walkStep(1, 1), s } }, 'a'), nil)
        end
        eq(R.sanitize({ format = 2, steps = {} }, 'a'), nil, 'newer')
        g_resources.writeFileContents(ROUTE_FOLDER .. 'zz luatest two.json', '{ broken'); local route, bad = R.load('zz luatest two')
        eq(route, nil); eq(bad, true); eq(g_resources.readFileContents(ROUTE_FOLDER .. 'zz luatest two.json'), '{ broken')
    end)
    test('routes: names that could leave the folder or that Windows refuses', function()
        for _, name in ipairs({ '', '  ', '../a', 'a/b', 'a\\b', 'a.b', 'con', 'COM1', ' ', 'ca\231a', ('x'):rep(41), '-a', 'ZZ LUATEST' }) do assert(R.nameError(name), name) end
        eq(R.nameError('Dragons Darashia_1-a'), nil); eq(R.nameError('zz luatest', 'zz luatest'), nil, 'own name')
    end)
    test('routes: rename, also only the capitals', function()
        R.delete('zz luatest two'); local route = R.load('zz luatest'); assert(R.rename(route, 'zz luatest two')); eq(R.load('zz luatest'), nil); eq(#R.load('zz luatest two').steps, 7)
        assert(R.rename(route, 'zz luatest')); assert(R.rename(route, 'ZZ LuaTest')); eq(#R.load('ZZ LuaTest').steps, 7); removeRoutes()
    end)
    test('routes: insert, move, labels, places', function()
        local r = routeOf(walkStep(1, 1), walkStep(2, 2)); eq(R.add(r, { kind = 'label', name = 'A' }, 1), 2); eq(R.move(r, 2, 1), 3); eq(R.move(r, 3, 1), 3); eq(R.findLabel(r, 'a'), 3)
        eq(R.parsePlace(' 32369, 32241 ,7').y, 32241); eq(R.parsePlace('1,2'), nil); eq(R.parsePlace('1,2,16'), nil)
    end)
    test('routes: what will not work is told', function()
        local up = { kind = 'stairs', x = 5, y = 1, z = 7, dir = 0 }
        eq(table.size(R.problems(routeOf(walkStep(1, 1), up, walkStep(5, 0, 6)), false)), 0); assert(R.problems(routeOf(walkStep(1, 1), up, walkStep(5, 0, 6)), true)[3], 'does not come back')
        assert(R.problems(routeOf(walkStep(1, 1), walkStep(1, 2, 6)), false)[1]); assert(R.problems(routeOf(walkStep(1, 1), walkStep(100, 1)), false)[1]); assert(R.problems(routeOf({ kind = 'jump', name = 'x' }), true)[1])
    end)
end

local function testRecorder()
    local X, clock, getTile = bot.BotRecorder, g_clock.millis, g_map.getTile
    local now, here, facing, route = 100000, nil, 0, nil
    local player = { getDirection = function() return facing end }
    local hero = g_game.getLocalPlayer()
    local getPosition = hero.getPosition
    hero.getPosition = function() return here end
    g_clock.millis = function() return now end
    g_map.getTile = function() return nil end
    local function start(x, y, z) here = place(x, y, z); route = routeOf(); X.start(function(s) assert(bot.BotRoutes.add(route, s), s.kind) end, function() table.remove(route.steps) end, here) end
    local function go(x, y, z) local old = here; here = place(x, y, z or old.z); now = now + 300; X.onPosition(player, here, old) end
    test('recorder: corners and one point at each eight squares', function()
        start(10, 10); for x = 11, 30 do go(x, 10) end; for y = 11, 14 do go(30, y) end; X.stop(here)
        eq(kindsOf(route), 'walk 10,10,7|walk 18,10,7|walk 26,10,7|walk 30,10,7|walk 30,14,7')
    end)
    test('recorder: a zigzag does not fill the list', function()
        start(10, 10); for i = 1, 6 do go(here.x + 1, here.y); go(here.x, here.y + 1) end; assert(#route.steps <= 4, #route.steps); X.stop()
    end)
    test('recorder: stairs keep the last square and the way walked', function()
        start(10, 10); go(11, 10); X.onWalk(3); go(10, 9, 6); X.stop(here); eq(kindsOf(route), 'walk 10,10,7|stairs 11,10,7|walk 10,9,6'); eq(route.steps[2].dir, 3)
        start(10, 10); now = now + 5000; facing = 2; go(10, 11, 8); eq(kindsOf(route), 'stairs 10,10,7|walk 10,11,8', 'the same square is not written twice'); eq(route.steps[1].dir, 2); X.stop()
    end)
    test('recorder: a ladder is a use and not stairs as well; the backpack and boxes are left out', function()
        start(10, 10); go(11, 10); X.onUse(place(12, 10), 1948); go(12, 11, 6); eq(kindsOf(route), 'walk 10,10,7|walk 11,10,7|use 12,10,7|walk 12,11,6')
        X.onUse(place(65535, 3), 3003); g_map.getTile = function() return { getItems = function() return { { getId = function() return 99 end, isContainer = function() return false end, isLyingCorpse = function() return true end } } end } end
        X.onUse(place(12, 12, 6), 99); eq(#route.steps, 4); g_map.getTile = function() return nil end
        local ground = { isCreature = function() return false end, getPosition = function() return place(13, 11, 6) end }
        X.onUseWith(nil, 3003, ground); eq(route.steps[5].kind, 'useWith'); eq(route.steps[5].item, 3003); X.onUseWith(nil, 3161, ground); X.onUseWith(nil, 3003, { isCreature = function() return true end }); eq(#route.steps, 5, 'runes and creatures'); X.stop()
        X.onUse(place(1, 1), 5); eq(#route.steps, 5, 'stopped')
    end)
    hero.getPosition, g_clock.millis, g_map.getTile = getPosition, clock, getTile
end

-- a small world: one square each 200 ms, stairs on a square, walls that stop everything
local function newWorld(route, change)
    local C = bot.BotCavebot
    local W = { now = 10000, at = place(10, 10), log = {}, monsters = {}, profile = profileWith(change or function() end), route = route, extra = {}, speed = 200 }
    W.state = C.newState(1, W.now)
    local goal, nextStep
    local function step(x, y, z) W.at = place(x, y, z); if W.enter then W.enter(W) end end
    local function sign(v) return v > 0 and 1 or v < 0 and -1 or 0 end
    function W.run(ms)
        for _ = 1, ms / 100 do
            W.now = W.now + 100
            if goal and not W.wall and W.now >= nextStep then
                nextStep = W.now + W.speed; step(W.at.x + sign(goal.x - W.at.x), W.at.y + sign(goal.y - W.at.y), W.at.z)
                if goal and W.at.x == goal.x and W.at.y == goal.y then goal = nil end
            end
            local picture = { now = W.now, stepTime = 200, position = W.at, monsterList = W.monsters, players = {}, count = function() return 1 end, capacity = 1000, stamina = 2520, money = 0, npcReply = 0, windows = 0, npc = function() end, hasCorpse = function() return true end, useState = function() return 'ready' end }
            for key, value in pairs(W.extra) do picture[key] = value end
            local action = C.decide(W.route, W.profile, picture, W.state)
            if W.state.stop then return W.state.stop end
            if action then
                W.log[#W.log + 1] = action.kind .. (action.index and ' ' .. action.index or '')
                if action.kind == 'walk' then goal, nextStep = place(action.x, action.y, action.z), W.now + W.speed
                elseif action.kind == 'halt' then goal = nil
                elseif action.kind == 'step' then goal = nil; local to = Position.translatedToDirection(W.at, action.dir); step(to.x, to.y, to.z)
                elseif W.act then W.act(W, action) end
                if action.sent then action.sent() end
            end
        end
    end
    function W.teleport(x, y, z) goal = nil; W.at = place(x, y, z) end
    function W.has(text) for _, line in ipairs(W.log) do if line:find(text, 1, true) then return true end end return false end
    return W
end
local function monster(id, x, y, extra) local m = { id = id, name = 'm', position = place(x, y), health = 100, inSight = true, skipped = false }; for k, v in pairs(extra or {}) do m[k] = v end; return m end

local function testCavebot()
    local C = bot.BotCavebot
    test('cavebot: walks the points in order and starts again', function()
        local w = newWorld(routeOf(walkStep(10, 10), walkStep(18, 10), walkStep(18, 16))); w.run(12000); assert(w.state.laps >= 2, w.state.laps); eq(w.state.stop, nil); assert(#w.log < 15, 'one request for each point: ' .. #w.log)
    end)
    test('cavebot: without repeating it stops at the end', function()
        local w = newWorld(routeOf(walkStep(12, 10), walkStep(14, 10)), function(p) p.caveRepeat = false end); eq(w.run(6000), 'finished'); eq(w.at.x, 14, 'the last one exactly')
    end)
    test('cavebot: stairs, by the square itself or by a step', function()
        local up = function(w) if w.at.x == 14 and w.at.y == 10 and w.at.z == 7 then w.teleport(14, 9, 6) end end
        local w = newWorld(routeOf(walkStep(11, 10), { kind = 'stairs', x = 14, y = 10, z = 7, dir = 0 }, walkStep(18, 9, 6)), function(p) p.caveRepeat = false end); w.enter = up; eq(w.run(8000), 'finished'); eq(w.at.x, 18); eq(w.has('step'), false)
        w = newWorld(routeOf(walkStep(11, 10), { kind = 'stairs', x = 13, y = 10, z = 7, dir = 1 }, { kind = 'label', name = 'a' }, walkStep(18, 9, 6)), function(p) p.caveRepeat = false end); w.enter = up; eq(w.run(8000), 'finished'); eq(w.has('step 2'), true)
    end)
    test('cavebot: a jump right after the stairs is not skipped', function()
        local w = newWorld(routeOf(walkStep(10, 10), { kind = 'stairs', x = 12, y = 10, z = 7, dir = 1 }, { kind = 'jump', name = 'far' }, walkStep(30, 30, 6), { kind = 'label', name = 'far' }, walkStep(14, 9, 6)), function(p) p.caveRepeat = false end)
        w.enter = function(w) if w.at.x == 13 and w.at.z == 7 then w.teleport(13, 9, 6) end end; eq(w.run(6000), 'finished'); eq(w.has('walk 4'), false); eq(w.at.x, 14)
    end)
    test('cavebot: stairs that do not work are tried three times', function()
        local w = newWorld(routeOf({ kind = 'stairs', x = 10, y = 10, z = 7, dir = 1 }, walkStep(18, 9, 6))); eq(w.run(20000), 'stuck'); local n = 0; for _, l in ipairs(w.log) do if l == 'step 1' then n = n + 1 end end; eq(n, 3)
    end)
    test('cavebot: a ladder and a rope; a rope that is missing stops it', function()
        local steps = { walkStep(10, 10), { kind = 'use', x = 11, y = 10, z = 7, item = 1948 }, walkStep(11, 11, 6), { kind = 'useWith', x = 12, y = 11, z = 6, item = 3003 }, walkStep(12, 12, 5) }
        local w = newWorld(routeOf(unpack(steps)), function(p) p.caveRepeat = false end); w.act = function(w, a) if a.id == 'use' then w.teleport(a.step.x, a.step.y + 1, a.step.z - 1) end end
        eq(w.run(8000), 'finished'); eq(table.concat(w.log, ','), 'use 2,useWith 4')
        w = newWorld(routeOf(steps[4], steps[5])); w.at = place(12, 11, 6); w.extra.count = function() return 0 end; eq(w.run(1000), 'item'); eq(w.state.detail, 3003)
    end)
    test('cavebot: an open door is not closed again', function()
        local w = newWorld(routeOf({ kind = 'use', x = 11, y = 10, z = 7, item = 5 }, walkStep(14, 10)), function(p) p.caveRepeat = false end); w.extra.useState = function() return 'done' end; eq(w.run(5000), 'finished'); eq(w.has('use'), false)
    end)
    test('cavebot: labels, jumps and waits', function()
        local w = newWorld(routeOf({ kind = 'label', name = 'a' }, walkStep(12, 10), { kind = 'wait', seconds = 2 }, walkStep(10, 10), { kind = 'jump', name = 'A' })); w.run(2000); eq(w.state.status, 'waiting'); w.run(8000); assert(w.state.laps >= 1)
        eq(newWorld(routeOf({ kind = 'label', name = 'a' }, { kind = 'jump', name = 'a' })).run(500), 'empty', 'no endless loop'); eq(newWorld(routeOf({ kind = 'jump', name = 'b' })).run(500), 'label')
    end)
    test('cavebot: stops to fight and goes on after it', function()
        local w = newWorld(routeOf(walkStep(10, 10), walkStep(30, 10))); w.run(1000); w.monsters = { monster(1, 15, 10) }; w.run(300); eq(w.state.fighting, true); eq(w.has('halt'), true); local x = w.at.x; w.run(3000); eq(w.at.x, x)
        w.monsters = {}; w.run(1500); eq(w.state.fighting, false); assert(w.at.x > x, 'goes on')
    end)
    test('cavebot: waits for the number of monsters asked and then clears them all', function()
        local w = newWorld(routeOf(walkStep(10, 10), walkStep(30, 10)), function(p) p.caveStopAt = 3 end); w.monsters = { monster(1, 15, 10), monster(2, 15, 11) }; w.run(500); eq(w.state.fighting, false)
        w.monsters[3] = monster(3, 15, 12); w.run(200); eq(w.state.fighting, true); w.monsters = { w.monsters[1] }; w.run(200); eq(w.state.fighting, true); w.monsters[1].inSight = false; w.run(200); eq(w.state.fighting, false)
    end)
    test('cavebot: passes by the monsters, except one the player attacks and never in a protection zone', function()
        local w = newWorld(routeOf(walkStep(10, 10), walkStep(30, 10)), function(p) p.caveMonsters = 'pass' end); w.monsters = { monster(1, 15, 10) }; w.run(500); eq(w.state.fighting, false)
        w.extra.target = { id = 1, monster = true, inSight = true, position = place(15, 10) }; w.run(200); eq(w.state.fighting, true); w.extra.protectionZone = true; w.run(200); eq(w.state.fighting, false)
    end)
    test('cavebot: a target that loses no health is let go', function()
        local w = newWorld(routeOf(walkStep(10, 10), walkStep(30, 10))); w.monsters = { monster(1, 15, 10) }; w.extra.target = { id = 1, monster = true, inSight = true, position = place(15, 10) }
        w.run(9000); w.monsters[1].health = 90; w.run(9000); eq(w.has('release'), false); w.run(1500); eq(w.has('release'), true)
    end)
    test('cavebot: loots what died, once, and goes on', function()
        local w = newWorld(routeOf(walkStep(10, 10), walkStep(30, 10))); C.addCorpse(w.state, place(13, 10), w.now); C.addCorpse(w.state, place(13, 10), w.now); C.addCorpse(w.state, place(14, 10), w.now); C.addCorpse(w.state, place(18, 10, 6), w.now)
        w.act = function(w, a) if a.kind == 'loot' then w.teleport(13, 11, 7) end end; w.run(3000); local n = 0; for _, l in ipairs(w.log) do if l == 'loot' then n = n + 1 end end
        eq(n, 1, 'the two together'); eq(#w.state.corpses, 0); assert(w.at.x > 13, 'goes on')
        w = newWorld(routeOf(walkStep(10, 10), walkStep(30, 10))); C.addCorpse(w.state, place(13, 10), w.now); w.run(1000); eq(w.state.status, 'looting'); w.run(2500); eq(#w.state.corpses, 0, 'out of reach'); assert(w.at.x > 10)
        w = newWorld(routeOf(walkStep(30, 10)), function(p) p.caveLoot = false end); C.addCorpse(w.state, place(13, 10), w.now); w.run(1000); eq(w.has('loot'), false)
    end)
    test('cavebot: gets free: tries again, crosses fields, skips the point and at last stops', function()
        local w = newWorld(routeOf(walkStep(10, 10), walkStep(20, 10), walkStep(10, 14)), function(p) p.caveFields = true end); w.wall = true; local fields = {}
        local decide = C.decide; C.decide = function(...) local a = decide(...); if a and a.fields then fields[#fields + 1] = a.index end; return a end
        local result = w.run(60000); C.decide = decide; eq(result, 'stuck'); eq(fields[1], 2); eq(w.has('walk 3'), true)
        w = newWorld(routeOf(walkStep(10, 10), walkStep(20, 10))); w.wall = true; w.run(5000); w.wall = false; w.run(6000); eq(w.state.stop, nil); assert(w.state.laps >= 1); eq(w.state.skips, 0)
    end)
    test('cavebot: a monster in the way is attacked even when they are passed by', function()
        local w = newWorld(routeOf(walkStep(10, 10), walkStep(20, 10)), function(p) p.caveMonsters = 'pass' end); w.wall, w.monsters = true, { monster(1, 11, 10) }; w.run(6000); eq(w.state.fighting, true); w.monsters, w.wall = {}, false; w.run(3000); eq(w.state.fighting, false); assert(w.at.x > 12)
    end)
    test('cavebot: the player walking has the control', function()
        local w = newWorld(routeOf(walkStep(10, 10), walkStep(30, 10))); w.run(1000); w.extra.handWalk = true; local n = #w.log; w.run(3000); eq(#w.log, n); eq(w.state.status, 'paused'); w.extra.handWalk = nil; w.run(300); eq(#w.log, n + 1)
    end)
    test('cavebot: on another floor it goes to the next point of that floor or stops', function()
        local w = newWorld(routeOf(walkStep(10, 10), walkStep(20, 10), walkStep(20, 10, 8), walkStep(26, 10, 8)), function(p) p.caveRepeat = false end); w.run(500); w.teleport(15, 10, 8); w.run(300); eq(w.state.index, 3); w.teleport(15, 10, 9); eq(w.run(500), 'lost')
        eq(C.nearestStep(w.route, place(24, 10, 8)), 4); eq(C.nearestStep(w.route, place(24, 10, 9)), nil); eq(C.nearestStep(w.route, place(500, 10, 7)), nil)
    end)
    test('cavebot: the target follows the cavebot and not the option of the Combat tab', function()
        local picture = { position = place(10, 10), monsterList = { monster(1, 11, 10) }, players = {}, mana = 100, autoWalking = true, mayTarget = true }
        local p = profileWith(function(p) p.autoAttack = false end); eq(bot.BotCombat.decide(p, picture)[1].creature, 1); picture.mayTarget = false; p.autoTarget = true; eq(#bot.BotCombat.decide(p, picture), 0); picture.mayTarget = nil; eq(#bot.BotCombat.decide(p, picture), 0)
    end)
end

-- a town: an NPC that answers after 300 ms, a shop, a bank, a boat and a depot, all as simple tables
local function newTown(route, change)
    local w = newWorld(route, change)
    local T = { w = w, has = { [3031] = 0, [268] = 5, [3577] = 0 }, said = {}, bank = 1000, prices = { [268] = true }, buyers = { [3577] = true }, npcAt = place(12, 10), greeted = false }
    w.state.owned = { [268] = 5, [100] = 1 }
    local e = w.extra
    e.protectionZone = true
    e.count = function(id) return T.has[id] or 0 end
    e.npc = function(name) return T.npcAt and (name == '' or name == 'Naji') and { name = 'Naji', position = T.npcAt } or nil end
    local function sync() e.money = T.has[3031]; e.trade = T.trading and { gold = not T.tokens, buy = T.prices, sell = { [3577] = T.has[3577], [100] = 1, [268] = T.has[268] } } or nil end
    function w.act(w, a)
        if a.kind == 'talk' then
            T.said[#T.said + 1] = a.text
            if T.mute then return end
            if a.text == 'hi' then if T.greeted then return end T.greeted = true elseif a.text == 'bye' then T.greeted, T.trading = false, false
            elseif not T.greeted then return
            elseif a.text == 'trade' then T.trading = not T.noTrade elseif a.text == 'deposit all' or a.text:find('withdraw') then T.wanted = a.text
            elseif a.text == 'yes' and T.wanted == 'deposit all' then T.bank, T.has[3031], T.wanted = T.bank + T.has[3031], 0, nil
            elseif a.text == 'yes' and T.wanted then local n = tonumber(T.wanted:match('%d+')); if n <= T.bank then T.bank, T.has[3031] = T.bank - n, T.has[3031] + n end T.wanted = nil
            elseif a.text == 'yes' and T.boat then w.teleport(T.boat.x, T.boat.y, T.boat.z) end
            e.npcReply = w.now + 300
        elseif a.kind == 'buy' then T.deals = (T.deals or 0) + 1; if not T.full then T.has[a.item] = T.has[a.item] + a.amount end
        elseif a.kind == 'sell' then T.has[a.item] = T.has[a.item] - a.amount; T.sold = (T.sold or 0) + a.amount
        elseif a.kind == 'endTrade' then T.trading, T.greeted = false, false
        elseif T.act then T.act(a) end
        sync()
    end
    sync()
    return T, w
end

local function testServices()
    local C, S = bot.BotCavebot, bot.BotServices
    local once = function(p) p.caveRepeat = false; p.supplies[1] = { item = 268, min = 20, max = 250 } end
    local function npcStep(kind, fields) local s = { kind = kind, x = 10, y = 10, z = 7, npc = 'Naji' }; for k, v in pairs(fields or {}) do s[k] = v end; return s end
    test('town: the new steps are saved, and bad ones refused', function()
        local R = bot.BotRoutes; removeRoutes(); local route = R.new('zz luatest')
        for _, s in ipairs({ npcStep('npc', { npc = '', text = 'hi, yes' }), npcStep('bank', { amount = 0 }), npcStep('buy'), npcStep('sell'), npcStep('travel', { city = 'venore' }), { kind = 'deposit', x = 1, y = 1, z = 7 }, { kind = 'check', name = 'a' }, { kind = 'say', text = 'utevo lux' } }) do assert(R.add(route, s), s.kind) end
        R.save(route); eq(#R.load('zz luatest').steps, 8); removeRoutes()
        for _, s in ipairs({ npcStep('bank'), npcStep('bank', { amount = -1 }), npcStep('buy', { npc = '' }), npcStep('travel', { city = ' ' }), { kind = 'say', text = ('x'):rep(201) }, { kind = 'deposit' } }) do eq(R.add(route, s), nil, s.kind) end
        local check = routeOf({ kind = 'label', name = 'a' }, walkStep(1, 1), { kind = 'check', name = 'a' }); assert(R.problems(check, true, true)[3]); eq(R.problems(check, true, false)[3], nil)
        eq(table.size(R.problems(routeOf(npcStep('travel', { city = 'x' }), walkStep(900, 900, 6)), false)), 0, 'after a trip anything may come')
    end)
    test('town: gold is deposited and withdrawn, from the same NPC', function()
        local T, w = newTown(routeOf(npcStep('bank', { amount = 0 }), npcStep('bank', { amount = 500 })), once); T.has[3031] = 70; eq(w.run(30000), 'finished'); eq(T.bank, 570); eq(T.has[3031], 500); eq(table.concat(T.said, '|'), 'hi|deposit all|yes|bye|hi|withdraw 500|yes|bye')
        T, w = newTown(routeOf(npcStep('bank', { amount = 5000 })), once); eq(w.run(30000), 'gold')
    end)
    test('town: an NPC that left, that does not answer, and one still in another talk', function()
        local T, w = newTown(routeOf(npcStep('bank', { amount = 0 })), once); T.npcAt = nil; w.run(15000); eq(w.state.stop, nil); eq(w.run(10000), 'npc'); eq(w.state.detail, 'Naji')
        T, w = newTown(routeOf(npcStep('bank', { amount = 0 })), once); T.mute = true; eq(w.run(40000), 'npc')
        T, w = newTown(routeOf(npcStep('bank', { amount = 0 })), once); T.greeted = true; eq(w.run(40000), 'finished'); eq(T.said[2], 'bye')
    end)
    test('town: buys up to the maximum, 100 at a time, and tells when it cannot', function()
        local T, w = newTown(routeOf(npcStep('buy')), once); eq(w.run(30000), 'finished'); eq(T.has[268], 250); eq(T.deals, 3); eq(T.trading, false)
        T, w = newTown(routeOf(npcStep('buy')), once); T.full = true; eq(w.run(30000), 'supplies'); eq(w.state.detail, 268); eq(T.deals, 2)
        T, w = newTown(routeOf(npcStep('buy')), once); T.noTrade = true; eq(w.run(60000), 'trade')
        T, w = newTown(routeOf(npcStep('buy')), once); T.tokens = true; eq(w.run(60000), 'trade'); eq(T.deals, nil, 'another currency')
    end)
    test('town: sells only what was looted, never supplies nor what was owned', function()
        local T, w = newTown(routeOf(npcStep('sell')), once); T.has[3577], T.has[268], T.has[100], w.state.owned[3577] = 130, 90, 1, 10; eq(w.run(30000), 'finished'); eq(T.has[3577], 10); eq(T.has[268], 90); eq(T.has[100], 1); eq(T.sold, 120)
        T, w = newTown(routeOf(npcStep('sell')), once); T.has[3577], w.state.owned = 50, nil; eq(w.run(30000), 'finished'); eq(T.sold, nil, 'not known what was owned')
    end)
    test('town: travels, tries again and gives up', function()
        for _, boat in ipairs({ place(200, 200, 6), place(200, 200, 7) }) do local T, w = newTown(routeOf(npcStep('travel', { city = 'venore' }), walkStep(202, 200, boat.z)), once); T.boat = boat; eq(w.run(20000), 'finished'); eq(w.at.x, 202); eq(table.concat(T.said, '|'), 'hi|venore|yes') end
        local T, w = newTown(routeOf(npcStep('travel', { city = 'venore' })), once); eq(w.run(60000), 'travel'); eq(#T.said, 11)
    end)
    test('town: lines for an NPC and something said aloud', function()
        local T, w = newTown(routeOf(npcStep('npc', { npc = '', text = 'hi, mission ,yes' }), { kind = 'say', text = 'utevo lux' }), once); eq(w.run(20000), 'finished'); eq(table.concat(T.said, '|'), 'hi|mission|yes'); eq(w.has('say'), true)
    end)
    test('town: the check goes back to the hunt or on to town', function()
        local route = routeOf({ kind = 'label', name = 'a' }, walkStep(12, 10), { kind = 'check', name = 'a' }, walkStep(10, 16)); local T, w = newTown(route, once); T.has[268] = 50; w.run(5000); eq(w.state.stop, nil); eq(w.state.laps, 0, 'camping on one square'); T.has[268] = 19; eq(w.run(5000), 'finished')
        for field, value in pairs({ minCapacity = 1001, minStamina = 43 }) do local p = profileWith(function(p) p[field] = value end); eq(S.lowSupply(p, { count = function() return 0 end, capacity = 1000, stamina = 2520 }), field == 'minCapacity' and 'capacity' or 'stamina') end
        T, w = newTown(routeOf(walkStep(12, 10), walkStep(20, 10)), once); w.extra.protectionZone = false; eq(w.run(1000), 'supplies', 'no way back to town'); T, w = newTown(routeOf(walkStep(12, 10)), nil); w.run(1000); eq(w.state.stop, nil, 'nothing chosen')
    end)
    test('town: use from far away walks there first', function() local w = newWorld(routeOf({ kind = 'use', x = 20, y = 10, z = 7, item = 5 }), function(p) p.caveRepeat = false end); eq(w.run(8000), 'finished'); eq(w.has('walk 1'), true); eq(w.has('use 1'), true) end)
    local function depotTown(boxes, stash)
        local T, w = newTown(routeOf({ kind = 'deposit', x = 10, y = 10, z = 7 }), once); T.has[3577], T.has[9], T.box, T.opened = 150, 2, {}, 0
        local e = w.extra; local state, bags = 'closed', { { { 268, 5 } }, { { 3577, 100 }, { 3577, 50 }, { 9, 2 }, { 100, 1 } } }
        e.windows = 3; e.stash = stash
        e.depot = function() return state end
        e.bags = function() local list = {}; for i = 1, T.opened do for _, it in ipairs(bags[i]) do if it[2] > 0 then list[#list + 1] = { id = it[1], count = it[2], item = it } end end end; return { items = list, bag = T.opened < #bags and 'bag' or nil } end
        T.act = function(a)
            if a.kind == 'closeAll' then e.windows = 0 elseif a.kind == 'openBag' then T.opened = T.opened + 1 elseif a.kind == 'openDepot' then state = state == 'closed' and 'locker' or boxes
            elseif a.kind == 'stow' and a.item[1] == 3577 or a.kind == 'store' and a.box > (T.fullBoxes or 0) then a.item[2] = a.item[2] - a.amount; T.has[a.item[1]] = T.has[a.item[1]] - a.amount; if a.box and a.kind == 'store' then T.box[a.item[1]] = a.box end
            elseif a.kind == 'closeBags' then T.tidy = true end
        end
        return T, w
    end
    test('depot: opens the bags, stash first, then the boxes; the rest stays', function()
        local T, w = depotTown(17, true); eq(w.run(30000), 'finished'); eq(T.has[3577], 0); eq(T.has[9], 0); eq(T.has[268], 5); eq(T.has[100] or 1, 1); eq(T.box[3577], nil); eq(T.box[9], 1); eq(T.tidy, true); eq(w.has('closeAll'), true)
    end)
    test('depot: next box when one is full, stops when all are, and without a locker', function()
        local T, w = depotTown(17, false); T.fullBoxes = 2; eq(w.run(40000), 'finished'); eq(T.box[3577], 3)
        T, w = depotTown(2, false); T.fullBoxes = 2; eq(w.run(40000), 'depot'); T, w = depotTown(2, false); w.extra.depot = function() return 'none' end; eq(w.run(40000), 'locker')
    end)
end

local OLD_ROUTE = 'goto:100,100,7\r\nlabel:start\r\ngoto:104,100,7,1\r\ngoto:105,99,6\r\nuse:106,99,6\r\nusewith:3003,107,99,6\r\ndelay:1500,10\r\nfunction:[[\r\ngoto:1,1,1\r\nreturn true\r\n]]\r\nbank:deposit, Naji\r\nbank:withdraw,Naji,5000\r\nbank:transfer,Naji,Someone,5\r\nBuySupplies:Xodet,100\r\nsellall:Rashid,yes\r\ntravel:Captain Bluebear,Venore\r\ndepositor:no\r\nsay:exani hur up\r\nnpcsay:hi\r\nsupplyCheck:start,1,2,3\r\ngotolabel:start\r\nfollow:x\r\nuse:3031\r\nconfig:{"walk":100}\r\nextensions:[[\r\n{\r\n}\r\n]]\r\n'
local function testImporter()
    local I = bot.BotImporter
    test('importer: what is known becomes points and Lua is never run', function()
        local route, left, floors = I.read(OLD_ROUTE); local s = route.steps
        eq(kindsOf(route), 'walk 100,100,7|label|stairs 104,100,7|walk 105,99,6|use 106,99,6|useWith 107,99,6|wait|bank 107,99,6|bank 107,99,6|buy 107,99,6|sell 107,99,6|travel 107,99,6|deposit 107,99,6|say|npc 107,99,6|check|jump')
        eq(s[3].dir, 4); eq(floors, 1); eq(s[7].seconds, 2); eq(s[9].amount, 5000); eq(s[10].npc, 'Xodet'); eq(s[12].city, 'Venore'); eq(s[16].name, 'start')
        eq(left['function'], 1); eq(left.bank, 1); eq(left.follow, 1); eq(left.use, 1); eq(left.config, nil); eq(table.size(left), 4)
    end)
    test('importer: garbage, empty and too many points', function()
        for _, text in ipairs({ '', '\0\1\2', 'goto:', 'goto:a,b,c', '[[', 'bank:', 'usewith:1', 'delay:x' }) do eq(#I.read(text).steps, 0, text) end
        eq(#I.read(('goto:10,10,7\n'):rep(600)).steps, 500); eq(I.freeName('../ca\231a.[x]'), 'ca a x')
    end)
end

local function testExtras()
    local X, S = bot.BotExtras, bot.BotShare
    local function world(on)
        local w = { now = 10000, corpses = {}, state = X.newState(), has = { [5908] = 1, [5942] = 1 }, log = {} }
        function w.run(ms, extra)
            for _ = 1, ms / 100 do
                w.now = w.now + 100
                local seen = { now = w.now, corpses = function() return w.corpses end, coins = function() return w.coin end, lootWaits = function() return w.waits or false end, looting = w.looting, count = function(id) return w.has[id] or 0 end }
                for key, value in pairs(extra or {}) do seen[key] = value end
                local list, hold = X.decide(profileWith(function(p) for _, key in ipairs(on) do p[key] = true end end), seen, w.state); w.hold = hold
                for _, a in ipairs(list) do w.log[#w.log + 1] = a.kind .. a.priority; a.sent(); if w.act then w.act(a) end end
            end
            return #w.log
        end
        return w
    end
    local function body(id, x) return { x = x or 1, y = 1, z = 7, id = id } end
    test('hunt: off, without the tool, or on another corpse, nothing is used', function()
        local w = world({}); w.corpses = { body(5969) }; eq(w.run(9000), 0); w = world({ 'skin' }); w.corpses = { body(5995), body(6017, 2) }; eq(w.run(9000), 0)
        w.corpses, w.has = { body(5969) }, {}; eq(w.run(9000), 0); local p = profileWith(function(p) p.skin, p.stake = true, true end); local found = X.problems(p, { count = function() return 0 end }); assert(found.skin and found.stake); eq(next(X.problems(p, { count = function() return 1 end })), nil)
    end)
    test('hunt: by hand it waits for the loot, twice at most, also when the corpse gets older', function()
        local w = world({ 'skin' }); w.corpses = { body(5969) }; eq(w.run(2900), 0); eq(w.run(300), 1); eq(w.hold, true); eq(w.run(20000), 2); eq(w.hold, false)
        w = world({ 'skin' }); w.corpses = { body(5969) }; w.run(2000); w.corpses = { body(4011) }; eq(w.run(1500), 1, 'the wait goes on'); w.corpses = { body(4012) }; eq(w.run(5000), 1, 'done')
    end)
    test('hunt: with the cavebot, right after the loot and never while walking', function()
        local w = world({ 'stake' }); w.looting, w.waits, w.corpses = true, true, { body(6006) }; eq(w.run(5000), 0); eq(w.hold, false); w.waits = false; eq(w.run(500, { autoWalking = true }), 0); eq(w.run(100), 1); eq(w.hold, true)
    end)
    test('hunt: no id is in both lists', function() for id in pairs(X.CORPSES.skin) do eq(X.CORPSES.stake[id], nil, id) end end)
    test('gold: each full stack, not with the trade open, and rests when nothing changes', function()
        local w = world({ 'changeGold' }); w.has[3031], w.coin = 300, { id = 3031, item = 1 }; w.act = function() w.has[3031] = w.has[3031] - 100; if w.has[3031] == 0 then w.coin = nil end end; eq(w.run(2000, { trade = {} }), 0); eq(w.run(2000), 3)
        w = world({ 'changeGold' }); w.has[3031], w.coin = 100, { id = 3031, item = 1 }; eq(w.run(30000), 4)
    end)
    test('share: a profile and a route come back the same', function()
        local p = profileWith(function(p) p.name = 'Magi\231o'; p.skin, p.friend.names, p.supplies[1].max = true, 'Someone', 77 end)
        local kind, back = S.read(S.fromProfile(p)); eq(kind, 'profile'); eq(back.name, 'Magi\231o'); eq(back.skin, true); eq(back.supplies[1].max, 77); eq(back.friend.names, '', 'names of others stay out'); eq(p.friend.names, 'Someone')
        removeRoutes(); local route = routeOf(walkStep(1, 1), { kind = 'say', text = 'hi' }, { kind = 'sell', x = 1, y = 1, z = 7, npc = 'Rashid' }); route.name = 'zz luatest'
        local code = S.fromRoute(route); kind, back = S.read('  ' .. code:gsub('(' .. ('.'):rep(40) .. ')', '%1\r\n')); eq(kind, 'route'); eq(back.name, 'zz luatest'); eq(kindsOf(back), kindsOf(route)); eq(S.countServices(back), 2)
    end)
    test('share: what is not whole or not ours is refused', function()
        local code = S.fromRoute({ name = 'a', steps = { walkStep(1, 1) } }); local seen = {}
        for name, text in pairs({ none = '', other = 'hello', cut = code:sub(1, -6), changed = (code:gsub('.$', function(c) return c == 'A' and 'B' or 'A' end)), newer = (code:gsub('BOT1', 'BOT2')), long = ('x'):rep(400001), empty = S.fromRoute({ name = 'a', steps = {} }), bad = S.fromRoute({ name = 'a', steps = { { kind = 'walk', x = 'os.exit()' } } }), kind = (code:gsub('route', 'thing')) }) do
            local kind, why = S.read(text); eq(kind, nil, name); assert(type(why) == 'string', name); seen[name] = why
        end
        assert(seen.cut:find('not complete')); assert(seen.newer:find('newer')); assert(seen.other:find('clipboard')); eq(S.read(nil), nil)
        local start = os.clock(); local steps = {}; for i = 1, 500 do steps[i] = walkStep(30000 + i, 30000) end; local big = S.fromRoute({ name = 'a', steps = steps }); eq(#select(2, S.read(big)).steps, 500); assert(#big < S.MAX_LENGTH); g_logger.info('LUATEST INFO share s ' .. os.clock() - start .. ' size ' .. #big)
    end)
end

-- the packets, with the functions of the engine replaced
local function testCaveGame()
    local G, E, C = bot.BotGame, bot.BotEngine, bot.BotCavebot
    local player, log = g_game.getLocalPlayer(), {}
    local saved = { tile = g_map.getTile, use = g_game.use, loot = g_game.sendQuickLoot, with = g_game.useInventoryItemWith, stop = g_game.stop, cancel = g_game.cancelAttack, current = g_game.getAttackingCreature, spectators = g_map.getSpectators, walk = g_game.walk, clock = g_clock.millis }
    local autoWalking, skew = false, 0
    local function item(id, corpse) return { getId = function() return id end, isLyingCorpse = function() return corpse or false end, isContainer = function() return false end, isCreature = function() return false end } end
    local items = { item(100), item(1948), item(4000, true) }
    g_clock.millis = function() return saved.clock() + skew end
    player.autoWalk = function(_, to) log[#log + 1] = 'to ' .. to.x .. ',' .. to.y .. ',' .. to.z; autoWalking = true end
    player.stopAutoWalk = function() autoWalking = false end; player.isServerWalking = function() return false end
    local wasWalking = player.isAutoWalking; player.isAutoWalking = function() return autoWalking end
    g_map.getTile = function(p) return p.x < 200 and { getItems = function() return items end, getTopUseThing = function() return items[1] end, getTopMultiUseThing = function() return items[2] end, isWalkable = function() return true end } or nil end
    g_game.use = function(t) log[#log + 1] = 'use ' .. t:getId() end; g_game.sendQuickLoot = function(v, t) log[#log + 1] = 'loot ' .. v .. ' ' .. t:getId() end
    g_game.useInventoryItemWith = function(id, t) log[#log + 1] = 'with ' .. id .. ' ' .. t:getId() end; g_game.stop = function() log[#log + 1] = 'stop' end; g_game.walk = function(d) log[#log + 1] = 'step ' .. d end
    local function send(action) log, skew = {}, skew + 2000; local sent = false; action.priority, action.sent = 1, function() sent = true end; G.request(E.getQueue(), { action }); E.getQueue():process(); return table.concat(log, ',') .. (sent and '' or '!') end
    G.reset(); E.getQueue():clear()
    test('cave game: what each action sends', function()
        eq(send({ id = 'walk', kind = 'walk', index = 1, x = 110, y = 100, z = 7 }), 'to 110,100,7'); eq(send({ id = 'halt', kind = 'halt' }), 'stop'); eq(send({ id = 'halt', kind = 'halt' }), '!', 'already standing')
        eq(send({ id = 'walk', kind = 'step', index = 1, dir = 2 }), 'step 2'); eq(send({ id = 'loot', kind = 'loot', place = place(101, 100) }), 'loot 1 4000'); eq(send({ id = 'loot', kind = 'loot', place = place(300, 1) }), '!')
        eq(send({ id = 'use', kind = 'use', index = 1, step = { x = 101, y = 100, z = 7, item = 1948 } }), 'use 1948'); eq(send({ id = 'use', kind = 'useWith', index = 1, step = { x = 101, y = 100, z = 7, item = 3003 } }), 'with 3003 1948')
        for _, id in ipairs({ 'walk', 'use', 'loot', 'halt', 'release' }) do assert(G.describe({ id = id, kind = id, index = 1 }) ~= tr('Eat food'), id) end
    end)
    test('cave game: doors, squares out of the map and corpses', function()
        local seen = G.picture(); eq(seen.useState({ kind = 'use', x = 101, y = 1, z = 7, item = 1948 }), 'ready'); eq(seen.useState({ kind = 'use', x = 101, y = 1, z = 7, item = 77 }), 'done'); eq(seen.useState({ kind = 'use', x = 300, y = 1, z = 7, item = 77 }), 'missing')
        eq(seen.hasCorpse(place(101, 1)), true); eq(seen.hasCorpse(place(300, 1)), false)
    end)
    test('cave game: a click of the player pauses it, its own path does not', function()
        C.start(routeOf(walkStep(110, 100)), 1); G.reset(); send({ id = 'walk', kind = 'walk', index = 1, x = 102, y = 100, z = 7 }); G.onAutoWalk(player, { 1, 1 }); eq(G.picture().handWalk, false)
        G.onAutoWalk(player, { 3, 3, 3 }); eq(G.picture().handWalk, true); autoWalking = false; eq(G.picture().handWalk, false)
        local interface = modules.game_interface; local before = interface.lastManualWalk; interface.lastManualWalk = g_clock.millis(); eq(G.picture().handWalk, true); skew = skew + 3100; eq(G.picture().handWalk, false); interface.lastManualWalk = before
    end)
    test('cave game: with strangers around only what was attacked is looted', function()
        local function creature(id, x, isPlayer) return setmetatable({}, { __index = function(_, key) return function() return ({ getId = id, getPosition = place(x, 100), isMonster = not isPlayer, isPlayer = isPlayer, isLocalPlayer = false, isPartyMember = false, getMasterId = 0, getType = 1, getShield = 0 })[key] end end }) end
        local others = {}; g_map.getSpectators = function() return others end
        G.onCreatureDeath(creature(5, 101, false)); eq(#C.state.corpses, 1); others = { creature(9, 103, true) }; G.onCreatureDeath(creature(6, 102, false)); eq(#C.state.corpses, 1); G.onAttackingCreatureChange(creature(6, 102, false)); G.onCreatureDeath(creature(6, 102, false)); eq(#C.state.corpses, 2)
        C.stop(); G.onCreatureDeath(creature(5, 105, false)); eq(#C.state.corpses, 2)
    end)
    test('cave game: a target let go is skipped', function()
        g_game.getAttackingCreature = function() return { getId = function() return 7 end } end; g_game.cancelAttack = function() log[#log + 1] = 'cancel' end
        eq(send({ id = 'release', kind = 'release', creature = 8 }), '!'); eq(send({ id = 'release', kind = 'release', creature = 7 }), 'cancel')
    end)
    g_map.getTile, g_game.use, g_game.sendQuickLoot, g_game.useInventoryItemWith, g_game.stop, g_game.cancelAttack, g_game.getAttackingCreature, g_map.getSpectators, g_game.walk, g_clock.millis = saved.tile, saved.use, saved.loot, saved.with, saved.stop, saved.cancel, saved.current, saved.spectators, saved.walk, saved.clock
    player.isAutoWalking = wasWalking
    test('cave game: bags, depot and trade use the right containers', function()
        local G, log, windows = bot.BotGame, {}, {}
        local keep = { get = g_game.getContainers, open = g_game.open, close = g_game.close, move = g_game.move, stow = g_game.stashStowItem, talk = g_game.talkPrivate, item = player.getInventoryItem, tile = g_map.getTile, greet = g_game.npcGreet, spectators = g_map.getSpectators }
        local function thing(id, bag, count) return { getId = function() return id end, isContainer = function() return bag or false end, getTier = function() return 0 end, getCount = function() return count or 1 end, getPosition = function() return place(65535, 64, 0) end, getStackPos = function() return 0 end } end
        local function window(id, itemId, items) windows[id] = { getId = function() return id end, getContainerItem = function() return thing(itemId, true) end, getItems = function() return items end, getItemsCount = function() return #items end, getSlotPosition = function(_, slot) return place(65535, 64 + id, slot) end } end
        g_game.getContainers = function() return windows end; g_game.close = function(c) windows[c:getId()] = nil end
        g_game.open = function(item) local id = 0; while windows[id] do id = id + 1 end; log[#log + 1] = 'open ' .. item:getId(); if item:getId() == 2854 then window(id, 2854, { thing(3031, false, 7), thing(2853, true), thing(2853, true) }) else window(id, item:getId(), { thing(3577, false, 3) }) end return id end
        g_game.move = function(item, to, count) log[#log + 1] = 'move ' .. item:getId() .. ' ' .. to.y .. ',' .. to.z .. ' ' .. count end; g_game.stashStowItem = function(_, id, count, _, kind) log[#log + 1] = 'stow ' .. id .. ' ' .. count .. ' ' .. kind end
        g_game.talkPrivate = function(mode, _, text) log[#log + 1] = mode .. text end
        player.getInventoryItem = function() return thing(2854, true) end; g_map.getTile = function(p) return p.x == 101 and p.y == 100 and { getItems = function() return { thing(3497, true) } end } or nil end
        local function act(action) action.id, action.priority, action.index = 'service', 1, 1; skew = skew + 2000; G.request(E.getQueue(), { action }); E.getQueue():process() end
        g_clock.millis = function() return saved.clock() + skew end
        local ok, message = pcall(function()
            window(5, 2853, { thing(1, false) }); eq(#G.picture().bags().items, 0, 'not opened by the bot'); act({ kind = 'closeAll' }); eq(G.picture().windows, 0)
            for index = 1, 3 do act({ kind = 'openBag', bag = G.picture().bags().bag }) end; local bags = G.picture().bags(); eq(bags.bag, nil); eq(#bags.items, 3); eq(G.picture().windows, 3)
            eq(G.picture().depot(), 'closed'); act({ kind = 'openDepot' }); eq(G.picture().depot(), 'locker'); windows[3] = nil; window(3, 3497, { thing(3502, true) }); act({ kind = 'openDepot' }); eq(G.picture().depot(), 1); eq(#G.picture().bags().items, 3, 'the depot is not a bag')
            act({ kind = 'store', item = bags.items[1].item, box = 2, amount = 7 }); act({ kind = 'stow', item = bags.items[1].item, amount = 250 }); act({ kind = 'talk', text = 'trade', npc = '' }); act({ kind = 'closeBags' }); eq(G.picture().windows, 1, 'the backpack stays open'); assert(windows[0])
            local text = table.concat(log, '|'); eq(text:match('move [^|]+'), 'move ' .. bags.items[1].item:getId() .. ' 68,1 7'); eq(text:match('stow %d+ (%d+ %d)'), '100 0'); assert(text:find(MessageModes.NpcTo .. 'trade', 1, true)); assert(text:find('open 2854|open 2853|open 2853|open 3497|open 3502', 1, true), text)
        end)
        g_game.getContainers, g_game.open, g_game.close, g_game.move, g_game.stashStowItem, g_game.talkPrivate, player.getInventoryItem, g_map.getTile = keep.get, keep.open, keep.close, keep.move, keep.stow, keep.talk, keep.item, keep.tile; g_clock.millis = saved.clock; E.getQueue():clear(); G.reset(); assert(ok, message)
    end)
    test('hunt game: the coin, the corpse on top and what is sent', function()
        local G, log = bot.BotGame, {}
        local keep = { get = g_game.getContainers, use = g_game.use, with = g_game.useInventoryItemWith, tile = g_map.getTile, count = player.getInventoryCount }
        local function thing(id, count, ground) return setmetatable({}, { __index = function(_, key) return function() return ({ getId = id, getCount = count or 1, isGround = ground or false, isGroundBorder = false, isOnBottom = false, isOnTop = false, isLyingCorpse = id == 5969 })[key] end end }) end
        local function window(itemId, items, depot) return { getContainerItem = function() return thing(itemId) end, getItems = function() return items end, hasDepotSearch = function() return depot or false end } end
        local windows, top = {}, thing(5969)
        g_game.getContainers = function() return windows end; g_game.use = function(item) log[#log + 1] = 'use ' .. item:getId() end; g_game.useInventoryItemWith = function(id, item) log[#log + 1] = id .. ' on ' .. item:getId() end
        g_map.getTile = function(p) return p.x == 101 and p.y == 100 and { getItems = function() return { thing(100, 1, true), top, thing(4025) } end } or nil end; player.getInventoryCount = function() return 200 end
        g_clock.millis = function() return saved.clock() + skew end
        local function act(action) action.priority = 1; skew = skew + 2000; G.request(E.getQueue(), { action }); E.getQueue():process() end
        local ok, message = pcall(function()
            for _, other in ipairs({ window(3502, { thing(3031, 100) }), window(3497, { thing(3031, 100) }), window(5969, { thing(3031, 100) }), window(2853, { thing(3031, 100) }, true), window(2853, { thing(3031, 99), thing(3043, 100) }) }) do windows = { [0] = other }; eq(G.picture().coins(), nil) end
            local stack = thing(3035, 100); windows = { [0] = window(2853, { stack }) }; local coins = G.picture().coins(); eq(coins.id, 3035); act({ id = 'gold', kind = 'gold', item = coins.item, coin = 3035 }); act({ id = 'gold', kind = 'gold', item = thing(3035, 40), coin = 3035 })
            local corpses = G.picture().corpses(); eq(#corpses, 1); eq(corpses[1].id, 5969); act({ id = 'skin', kind = 'skin', item = 5908, corpse = corpses[1] }); top = thing(1); act({ id = 'skin', kind = 'skin', item = 5908, corpse = corpses[1] })
            eq(table.concat(log, '|'), 'use 3035|5908 on 5969'); eq(G.describe({ id = 'gold' }), tr('Change gold')); eq(G.describe({ id = 'skin', item = 5942 }), tr('Stake corpses'))
        end)
        g_game.getContainers, g_game.use, g_game.useInventoryItemWith, g_map.getTile, player.getInventoryCount, g_clock.millis = keep.get, keep.use, keep.with, keep.tile, keep.count, saved.clock; E.getQueue():clear(); G.reset(); assert(ok, message)
    end)
    test('cave game: what the character has', function()
        local keep = player.getInventoryCount; player.getInventoryCount = function(_, id) return id == 3577 and 4 or 0 end; local start = g_clock.realMillis and g_clock.realMillis() or 0; local owned = bot.BotGame.owned(); local time = g_clock.realMillis and g_clock.realMillis() - start or 0; player.getInventoryCount = keep; eq(owned[3577], 4); eq(table.size(owned), 1); g_logger.info('LUATEST INFO owned ms ' .. time)
    end)
    test('cave game: the engine gives a path and a result', function() local path, result = g_map.findPath(place(100, 100), place(100, 100), 100, 4); eq(type(path), 'table'); eq(result, PathFindResults.Position) end)
end

local function child(id) return rootWidget:recursiveGetChildById(id) end
local function top(style) -- the dialog on the screen
    for _, widget in ipairs(rootWidget:getChildren()) do
        if widget:getStyleName() == style and not widget:isDestroyed() then return widget end
    end
end

local steps = {}
local function step(fn) steps[#steps + 1] = fn end
local function shot(name) step(function() g_app.doScreenshot('wtest_bot_' .. name .. '.png') end) end

local function windowSteps()
    local E, controller = bot.BotEngine, bot.botWindowController
    local win, box
    step(function()
        removeFiles()
        controller:__onGameStart()
        win = child('botWindow'); box = win.profileBox
        test('the button of the panel is the new window and there is only one', function()
            assert(modules.game_mainpanel.getButton('botButton'), 'button')
        end)
        bot.toggle()
        test('first opening asks for the terms', function()
            eq(win:isVisible(), false); local terms = top('BotTermsWindow'); assert(terms, 'terms')
            eq(terms.continueButton:isEnabled(), false); terms.agree:setChecked(true); eq(terms.continueButton:isEnabled(), true)
            terms.agree:setChecked(false); eq(terms.continueButton:isEnabled(), false)
        end)
    end)
    shot('termos')
    step(function()
        test('closing the terms opens nothing and turns nothing on', function()
            top('BotTermsWindow').closeButton.onClick(); eq(top('BotTermsWindow'), nil); eq(win:isVisible(), false)
            bot.toggleRunning(); eq(E.isRunning(), false); assert(top('BotTermsWindow'), 'asked again')
            top('BotTermsWindow').closeButton.onClick()
        end)
        test('accepting opens the window and is remembered', function()
            bot.toggle(); local terms = top('BotTermsWindow'); terms.agree:setChecked(true); terms.continueButton.onClick()
            eq(win:isVisible(), true); eq(bot.BotData.load(PLAYER_ID).terms, 1)
        end)
    end)
    shot('desligado')
    step(function()
        test('nothing covers the controls of the window', function()
            for _, widget in ipairs({ win.statusBox.toggleButton, box.newButton, box.copyButton, box.renameButton, win.closeButton, win.tabBar:getTab('combat'), win.tabBar:getTab('settings') }) do
                local rect = widget:getRect()
                local found = rootWidget:recursiveGetChildByPos({ x = rect.x + math.floor(rect.width / 2), y = rect.y + math.floor(rect.height / 2) }, false)
                while found and found ~= widget and found:getId() ~= widget:getId() do found = found:getParent() end
                assert(found, widget:getId())
            end
        end)
        test('one profile: it cannot be deleted', function()
            eq(box.deleteButton:isEnabled(), false); eq(box.newButton:isEnabled(), true)
        end)
        test('on and off', function()
            win.statusBox.toggleButton:onClick(); eq(E.isRunning(), true); eq(win.statusBox.toggleButton:isOn(), true)
            eq(win.statusBox.status:getText(), tr('The bot is on.'))
        end)
        test('tabs show one page each', function()
            win.tabBar:selectTab('cavebot')
            eq(win.page.cavebot:isVisible(), true); eq(win.page.healing:isVisible(), false); eq(win.page.combat:isVisible(), false)
            local hints = {}
            for _, id in ipairs({ 'healing', 'combat', 'cavebot', 'supplies', 'automation', 'settings' }) do
                win.tabBar:selectTab(id); hints[win.hint:getText()] = true
                local shown = 0
                for _, page in ipairs(win.page:getChildren()) do if page:isVisible() then shown = shown + 1; eq(page:getId(), id) end end
                eq(shown, 1, id)
            end
            eq(table.size(hints), 5, 'hints')
        end)
        test('every text and control of every tab stays inside its box', function()
            local function check(widget, id)
                local own = widget:getRect()
                for _, inner in ipairs(widget:getChildren()) do
                    if inner:isVisible() and not (inner:getId() == 'title' and inner:getStyleName() == 'UIWidget') and inner:getStyleName() ~= 'Minimap' and inner:getStyleName() ~= 'TibiaTableView' then
                        local rect = inner:getRect()
                        assert(rect.x >= own.x and rect.y >= own.y and rect.x + rect.width <= own.x + own.width and rect.y + rect.height <= own.y + own.height,
                            id .. ': ' .. inner:getId() .. ' (' .. inner:getStyleName() .. ') in ' .. widget:getId())
                        if inner:getStyleName() ~= 'TibiaSpinBox' and inner:getStyleName() ~= 'TibiaComboBox' and inner:getStyleName() ~= 'TibiaProgressBarSmall' then check(inner, id) end
                    end
                end
            end
            for _, id in ipairs({ 'healing', 'combat', 'cavebot', 'supplies', 'automation', 'settings' }) do win.tabBar:selectTab(id); check(win.page[id], id) end
        end)
        test('the hunt options are kept in the profile and Reconnect works', function()
            win.tabBar:selectTab('automation'); local page = win.page.automation
            local function row(id) return page:recursiveGetChildById(id) end
            for _, id in ipairs({ 'changeGold', 'skin', 'stake' }) do row(id).check:setChecked(true); eq(row(id).check:isChecked(), true); eq(row(id).title:isChecked(), true) end
            eq(row('hasteInPz'):isEnabled(), false, 'needs Auto haste'); eq(row('skin').note:isOn(), true, 'no knife'); eq(row('changeGold').note:isOn(), false)
            eq(win.tabBar:getTab('automation').notice:isVisible(), true, 'told in the tab'); eq(win.tabBar:getTab('combat').notice:isVisible(), false)
            local before = g_settings.getBoolean('autoReconnect', false)
            row('reconnect').check:setChecked(not before); eq(g_settings.getBoolean('autoReconnect', false), not before)
            row('reconnect').check:setChecked(before); eq(g_settings.getBoolean('autoReconnect', false), before)
        end)
    end)
    shot('ligado')
    step(function()
        win.tabBar:selectTab('healing')
        local page = win.page.healing
        local function row(id) return page:recursiveGetChildById(id) end
        local function profile() return bot.BotData.load(PLAYER_ID).profiles[1] end
        test('healing tab: choosing a spell in the window of the action bar', function()
            row('healSpells1').slot.onClick()
            local dialog = modules.game_actionbar.getAssignWindow(); assert(dialog, 'window')
            local list, words = dialog:recursiveGetChildById('spellList'), {}
            for _, entry in ipairs(list:getChildren()) do words[entry:getText():match('\n(.*)')] = entry end
            assert(words['exura vita'] and not words['exori'] and not words['exura sio'] and not words['utani hur'], 'filter')
            words['exura vita']:setChecked(true); signalcall(words['exura vita'].onClick, words['exura vita'])
            dialog:recursiveGetChildById('ok').onClick()
            assert(row('healSpells1').slot.title:find('exura vita', 1, true), row('healSpells1').slot.title)
        end)
        test('healing tab: the controls write the profile', function()
            row('healSpells1').on:setChecked(true); row('healSpells1').percent:setValue(77)
            row('supportWhen'):setCurrentIndex(2); eq(row('support').percent:getMaximum(), 20); row('support').percent:setValue(5)
            row('who'):setCurrentIndex(2); eq(row('names'):isEnabled(), true); row('names'):setText('Ana, Bob')
            row('potions1').on:setChecked(true); row('potions1').choice:setCurrentIndex(2)
        end)
        test('automation tab: haste, and the reason of a training that cannot act', function()
            win.tabBar:selectTab('automation'); local auto = win.page.automation
            auto:recursiveGetChildById('haste').check:setChecked(true); eq(auto:recursiveGetChildById('hasteInPz'):isEnabled(), true)
            local line = auto:recursiveGetChildById('manaTraining'); line.on:setChecked(true); eq(line.slot:isOn(), true); eq(line.info:getText(), tr('On, but with nothing chosen.')); line.on:setChecked(false); eq(line.info:getText(), tr('Click the slot beside it.'))
            win.tabBar:selectTab('healing')
        end)
        test('every reason fits in the narrowest row', function()
            local line = win.page.combat:recursiveGetChildById('stance'); local info = line.info; local before = info:getText()
            for _, text in ipairs({ 'Cannot be used here.', 'Not for your vocation.', 'Your level is too low.', 'Magic level too low.', 'Not for your character.', 'Not enough mana.', 'You have none left.' }) do
                info:setText(tr(text)); assert(info:getTextSize().width <= 170, text .. ' ' .. info:getTextSize().width)
            end
            info:setText(before)
        end)
        test('healing tab: a row that cannot act is marked', function()
            eq(row('potions1').slot:isOn(), true); eq(row('potions1').info:isOn(), true); eq(row('healSpells1').slot:isOn(), false); eq(row('healSpells1').info:getText(), 'exura vita')
            hero.mana = 10; bot.BotHealingTab.refreshState(); eq(row('healSpells1').slot:isOn(), true); eq(row('healSpells1').info:getText(), tr('Not enough mana.')); assert(row('healSpells1').slot:getTooltip():find(tr('You do not have enough mana.'), 1, true), 'whole reason'); hero.mana = 1000
        end)
        test('healing tab: the blocks of other vocations are locked', function()
            hero.vocation = 11; bot.BotHealingTab.refreshState()
            eq(row('friendBox').lock:isVisible(), true); eq(row('shieldBox').lock:isVisible(), true); eq(row('supportBox').lock:isVisible(), false)
        end)
    end)
    shot('cura_knight')
    step(function()
        hero.vocation = 14; bot.BotHealingTab.refreshState()
        local page = win.page.healing
        test('healing tab: saved a moment later, all of it', function()
            local saved = bot.BotData.load(PLAYER_ID).profiles[1]
            eq(saved.healSpells[1].words, 'exura vita'); eq(saved.healSpells[1].percent, 77); eq(saved.healSpells[1].on, true)
            eq(saved.support.when, 'monsters'); eq(saved.support.monsters, 5); eq(saved.support.percent, 50)
            eq(saved.friend.who, 'names'); eq(saved.friend.names, 'Ana, Bob'); eq(saved.haste, true); eq(saved.potions[1].kind, 'mana')
        end)
        hero.items = { [238] = 120, [266] = 7, [28556] = 1 }
        page:recursiveGetChildById('potions1').slot.onClick()
    end)
    shot('cura_menu')
    step(function()
        local page = win.page.healing
        test('healing tab: the menu lists the potions of the vocation', function()
            local menu = top('PopupMenu'); assert(menu, 'menu'); local names = {}
            for _, entry in ipairs(menu:getChildren()) do names[entry:getText()] = entry end
            assert(names['great mana potion'] and not names['great health potion'], 'potions')
            names['great mana potion']:onClick()
            local line = page:recursiveGetChildById('potions1'); eq(line.slot.count:getText(), '120'); eq(line.choice:isVisible(), false, 'only mana'); eq(line.slot:isOn(), false); eq(line.title:getText(), 'great mana potion')
        end)
        test('healing tab: right click empties the slot', function()
            local slot = page:recursiveGetChildById('healSpells1').slot; slot:onMouseRelease({ x = 0, y = 0 }, MouseRightButton)
            assert(slot.title == tr('Choose a spell.') and slot:isOn(), slot.title)
        end)
        bot.toggleStatus()
        test('status panel opens and tells the problem', function()
            local panel = child('botStatusWindow'); assert(panel and panel:isExplicitlyVisible(), 'open')
            panel:setParent(rootWidget); panel:breakAnchors(); panel:setPosition({ x = 1450, y = 300 }) -- no game screen here: shown over the login
            eq(panel.contentsPanel.state.value:getText(), tr('The bot is on.')); eq(panel.contentsPanel.problem.value:getText() ~= '-', true)
        end)
    end)
    shot('cura')
    step(function()
        win.tabBar:selectTab('combat')
        local page = win.page.combat
        local function row(id) return page:recursiveGetChildById(id) end
        hero.vocation = 13
        test('combat tab: starts with the attack on, the target off and safe', function()
            eq(row('autoAttack'):isChecked(), true); eq(row('autoTarget'):isChecked(), false); eq(row('targetMode'):isEnabled(), false); eq(row('safe'):isChecked(), true)
        end)
        test('combat tab: choosing spells, runes and stances', function()
            local function choose(slot, words, refused)
                slot.onClick()
                local dialog = modules.game_actionbar.getAssignWindow(); local entries = {}
                for _, entry in ipairs(dialog:recursiveGetChildById('spellList'):getChildren()) do entries[entry:getText():match('\n(.*)')] = entry end
                assert(entries[words] and not entries[refused], words)
                entries[words]:setChecked(true); signalcall(entries[words].onClick, entries[words]); dialog:recursiveGetChildById('ok').onClick()
            end
            choose(row('attacks1').slot, 'exevo gran mas vis', 'exura'); choose(row('attacks2').slot, 'exevo vis hur', 'uteta flam'); choose(row('attacks3').slot, 'exori vis', 'exori')
            choose(row('stance').slot, 'uteta flam', 'exori kor tempo'); choose(row('aura').slot, 'exori kor tempo', 'uteta flam')
            hero.items = { [3155] = 250, [3161] = 80 }
            for index, name in pairs({ [6] = 'avalanche rune', [7] = 'sudden death rune' }) do
                row('attacks' .. index).slot.onClick()
                local menu, found = top('PopupMenu'), false
                for _, entry in ipairs(menu:getChildren()) do if entry:getText() == name then found = entry end; assert(entry:getText() ~= 'holy missile rune', 'of paladins') end
                found:onClick(); menu:destroy()
            end
            eq(row('attacks6').slot.count:getText(), '80'); eq(row('attacks7').title:getText(), 'sudden death rune'); eq(row('attacks7').info:getText(), tr('Hits one target')); eq(row('attacks6').info:getText(), tr('Hits an area'))
        end)
        test('combat tab: the controls write the profile', function()
            for index, values in pairs({ [1] = { 40, 5 }, [2] = { 20, 3 }, [3] = { 0, 1 }, [6] = { 0, 2 } }) do
                row('attacks' .. index).on:setChecked(true); row('attacks' .. index).mana:setValue(values[1]); row('attacks' .. index).creatures:setValue(values[2])
            end
            row('attacks4').on:setChecked(true) -- nothing chosen: marked
            eq(row('attacks3').creatures:isEnabled(), false, 'single target'); eq(row('attacks2').creatures:isEnabled(), true); eq(row('attacks4').slot:isOn(), true); eq(row('attacks1').slot:isOn(), false)
            row('attacks6').priority:setCurrentIndex(3); eq(row('attacks3').priority:getText(), '6', 'swapped')
            row('autoTarget'):setChecked(true); eq(row('targetMode'):isEnabled(), true); row('targetMode'):setCurrentIndex(3); row('combo'):setChecked(true); row('stance').on:setChecked(true)
        end)
    end)
    shot('combate')
    step(function()
        local page = win.page.combat
        local function row(id) return page:recursiveGetChildById(id) end
        test('combat tab: saved', function()
            local saved = bot.BotData.load(PLAYER_ID).profiles[1]
            eq(saved.attacks[1].words, 'exevo gran mas vis'); eq(saved.attacks[1].mana, 40); eq(saved.attacks[1].creatures, 5); eq(saved.attacks[6].item, 3161); eq(saved.attacks[6].priority, 3)
            eq(saved.targetMode, 'nearestWeakest'); eq(saved.combo, true); eq(saved.stance.words, 'uteta flam'); eq(saved.stance.on, true)
        end)
        test('combat tab: the shortcuts turn the attack and the target on and off', function()
            local function press(name) for _, entry in ipairs(Keybind.defaultKeybinds['Misc._' .. name].callbacks) do entry.callback() end end
            press('Bot attack on/off'); eq(row('autoAttack'):isChecked(), false); press('Bot attack and target on/off'); eq(row('autoTarget'):isChecked(), false)
            press('Bot attack and target on/off'); eq(row('autoAttack'):isChecked(), true); eq(row('autoTarget'):isChecked(), true)
        end)
        hero.vocation = 11; bot.BotCombatTab.refreshState()
        test('combat tab: only the sorcerer has an aura', function() eq(row('aura').lock:isVisible(), true); eq(row('stance').lock:isVisible(), false); eq(row('stance').slot:isOn(), true, 'not of a knight') end)
    end)
    shot('combate_knight')
    step(function()
        win.tabBar:selectTab('cavebot')
        local page = win.page.cavebot
        local function row(id) return page:recursiveGetChildById(id) end
        test('cavebot tab: without a route only New works', function()
            for _, id in ipairs({ 'recordButton', 'addButton', 'editButton', 'renameRoute', 'deleteRoute', 'startButton' }) do eq(row(id):isEnabled(), false, id) end
            eq(row('pointsEmpty'):isVisible(), true); eq(row('newRoute'):isEnabled(), true); eq(row('state'):getText(), tr('Create a route and press Record.'))
        end)
    end)
    shot('cavebot_vazio')
    step(function()
        local page = win.page.cavebot
        local function row(id) return page:recursiveGetChildById(id) end
        test('cavebot tab: a new route is created, chosen and recorded', function()
            local I = bot.BotImporter; local keep = I.files; I.files = function() return {} end; row('newRoute').onClick(); I.files = keep; local menu = top('PopupMenu'); eq(menu:getChildByIndex(2):isEnabled(), false, 'nothing to import'); menu:getChildByIndex(1):onClick(); if not menu:isDestroyed() then menu:destroy() end
            local dialog = top('BotProfileNameWindow'); eq(dialog.label:getText(), tr('Route name:')); eq(dialog.okButton:isEnabled(), false)
            dialog.name:setText('a/b'); eq(dialog.okButton:isEnabled(), false); dialog.name:setText('zz luatest'); eq(dialog.okButton:isEnabled(), true); dialog.okButton.onClick()
            eq(row('routes'):getText(), 'zz luatest'); eq(row('recordButton'):isEnabled(), true); row('recordButton').onClick(); eq(row('recordButton'):getText(), tr('Stop Recording')); eq(row('addButton'):isEnabled(), false)
            local X, last = bot.BotRecorder, place(100, 100)
            local function go(x, y, z) local new = place(x, y, z); X.onPosition(g_game.getLocalPlayer(), new, last); last = new end
            for x = 101, 116 do go(x, 100) end; for y = 101, 106 do go(116, y) end; X.onWalk(2); go(116, 107, 8); for x = 115, 104, -1 do go(x, 107, 8) end
            row('recordButton').onClick(); local saved = bot.BotRoutes.load('zz luatest'); eq(#saved.steps, #row('points').rows); eq(saved.steps[1].x, 100); assert(#saved.steps >= 5, #saved.steps)
        end)
        test('cavebot tab: labels, jumps and waits by the menu and the dialogs', function()
            local function add(option, text)
                row('addButton').onClick(); local menu = top('PopupMenu'); for _, entry in ipairs(menu:getChildren()) do if entry:getText() == option then entry:onClick() end end
                if not menu:isDestroyed() then menu:destroy() end; local dialog = top('BotProfileNameWindow'); dialog.name:setText(text); return dialog
            end
            add(tr('Label...'), 'hunt').okButton.onClick(); eq(add(tr('Label...'), 'HUNT').okButton:isEnabled(), false, 'repeated'); top('BotProfileNameWindow').cancelButton.onClick()
            eq(add(tr('Wait...'), '601').okButton:isEnabled(), false); top('BotProfileNameWindow').name:setText('15'); top('BotProfileNameWindow').okButton.onClick()
            eq(add(tr('Go to label...'), 'x').okButton:isEnabled(), false); top('BotProfileNameWindow').name:setText('hunt'); top('BotProfileNameWindow').okButton.onClick()
            local steps = bot.BotRoutes.load('zz luatest').steps; eq(steps[#steps].kind, 'jump'); eq(steps[#steps - 1].seconds, 15)
        end)
        test('cavebot tab: move, edit and remove the chosen point', function()
            local rows = row('points').rows; rows[2].onClick(); eq(row('editButton'):isEnabled(), true); row('upButton').onClick(); eq(bot.BotRoutes.load('zz luatest').steps[2].x, 100); row('downButton').onClick(); eq(bot.BotRoutes.load('zz luatest').steps[1].x, 100)
            row('editButton').onClick(); local dialog = top('BotProfileNameWindow'); dialog.name:setText('108, 101'); eq(dialog.okButton:isEnabled(), false); dialog.name:setText('108, 101, 7'); dialog.okButton.onClick(); eq(bot.BotRoutes.load('zz luatest').steps[2].y, 101)
            local before = #row('points').rows; row('removeButton').onClick(); eq(#row('points').rows, before - 1)
        end)
        test('cavebot tab: the controls write the profile', function()
            row('caveStopAt'):setValue(3); row('caveFields'):setChecked(true); row('caveMonsters'):setCurrentIndex(2); eq(row('caveStopAt'):isEnabled(), false); row('caveMonsters'):setCurrentIndex(1); eq(row('caveStopAt'):isEnabled(), true)
        end)
    end)
    step(function()
        local page = win.page.cavebot
        local function row(id) return page:recursiveGetChildById(id) end
        test('cavebot tab: saved', function() local saved = bot.BotData.load(PLAYER_ID).profiles[1]; eq(saved.route, 'zz luatest'); eq(saved.caveStopAt, 3); eq(saved.caveFields, true); eq(saved.caveMonsters, 'fight') end)
        test('cavebot tab: starting turns the bot on and locks the route', function()
            E.stop('player'); g_game.getLocalPlayer().autoWalk = function() end; row('startButton').onClick(); eq(E.isRunning(), true); eq(bot.BotCavebot.active, true); eq(row('startButton'):isOn(), true); eq(row('recordButton'):isEnabled(), false); eq(row('routes'):isEnabled(), false)
            for _ = 1, 3 do E.tick() end; bot.BotCavebotTab.refreshState(); eq(bot.BotCavebot.active, true); assert(row('state'):getText():find('%d'), row('state'):getText())
        end)
    end)
    shot('cavebot')
    step(function()
        local page = win.page.cavebot
        local function row(id) return page:recursiveGetChildById(id) end
        test('cavebot tab: the shortcut and turning the bot off stop it', function()
            for _, entry in ipairs(Keybind.defaultKeybinds['Misc._Cavebot on/off'].callbacks) do entry.callback() end; eq(bot.BotCavebot.active, false); eq(E.isRunning(), true, 'the rest goes on')
            row('startButton').onClick(); eq(bot.BotCavebot.active, true); E.stop('player'); eq(bot.BotCavebot.active, false)
        end)
        test('cavebot tab: a point that will not work is marked', function()
            local route = bot.BotCavebotTab.getRoute(); route.steps[#route.steps].name = 'nowhere'; bot.BotRoutes.save(route); bot.BotCavebotTab.refresh(true)
            local rows = row('points').rows; eq(rows[#rows]:getChildByIndex(1):getStyleName(), 'TibiaTableCellWarning'); rows[#rows].onClick()
        end)
    end)
    shot('cavebot_erro')
    step(function()
        local page = win.page.cavebot
        local function row(id) return page:recursiveGetChildById(id) end
        test('supplies: chosen, written and kept', function()
            win.tabBar:selectTab('supplies'); page = win.page.supplies; local line = row('supply1'); eq(line.min:isEnabled(), false); eq(row('supplyState'):isOn(), false); eq(row('supplyState'):isChecked(), false)
            line.slot.onClick(); local menu = top('PopupMenu'); local first = menu:getChildByIndex(1); local name = first:getText(); first:onClick(); if not menu:isDestroyed() then menu:destroy() end; assert(#name > 0)
            eq(line.min:isEnabled(), true); eq(line.min:getValue(), 20); eq(line.max:getValue(), 100); line.max:setValue(10); eq(line.slot:isOn(), true); eq(win.tabBar:getTab('supplies').notice:isVisible(), true)
            line.max:setValue(300); eq(line.slot:isOn(), false); eq(win.tabBar:getTab('supplies').notice:isVisible(), false); row('minCapacity').value:setValue(150)
            eq(row('supplyState'):isOn(), true, 'nothing of it is carried'); eq(line.info:isOn(), true)
            local id, keep = bot.BotData.currentProfile and 0, hero.items; hero.items = setmetatable({}, { __index = function() return 50 end }); row('minCapacity').value:setValue(0); eq(row('supplyState'):isChecked(), true, id); hero.items = keep; row('minCapacity').value:setValue(150)
        end)
    end)
    shot('suprimentos')
    step(function()
        local page = win.page.cavebot
        local function row(id) return page:recursiveGetChildById(id) end
        win.tabBar:selectTab('cavebot')
        test('supplies: saved and used by the check', function() E.stop('player'); local p = bot.BotData.load(PLAYER_ID).profiles[1]; eq(p.supplies[1].max, 300); eq(p.minCapacity, 150); eq(bot.BotServices.hasSupplies(p), true) end)
        test('import: from the window to a route in use', function()
            local I = bot.BotImporter; local keep, read = I.files, g_resources.readFileContents; I.files = function() return { { name = 'zz luatest', group = 'vBot', path = '/zz/none.cfg' } } end
            row('newRoute').onClick(); I.files = keep; local menu = top('PopupMenu'); menu:getChildByIndex(2):onClick(); if not menu:isDestroyed() then menu:destroy() end
            local dialog = top('BotImportWindow'); eq(dialog.okButton:isEnabled(), false); dialog.files.rows[1].onClick(); eq(dialog.okButton:isEnabled(), true)
            g_resources.readFileContents = function(path, ...) if path == '/zz/none.cfg' then return OLD_ROUTE end return read(path, ...) end; dialog.okButton.onClick(); g_resources.readFileContents = read
            eq(row('routes'):getText(), 'zz luatest 2'); eq(#row('points').rows, 17)
        end)
    end)
    shot('importada')
    step(function()
        local box = top('MessageBoxWindow'); if box then signalcall(box.onEnter, box) end
        bot.BotRoutes.delete('zz luatest 2'); local list = win.page.cavebot:recursiveGetChildById('routes'); bot.BotCavebotTab.refresh(true); list:setCurrentOptionByData('zz luatest')
        test('import: back to the other route', function() eq(list:getText(), 'zz luatest') end)
        win.page.cavebot:recursiveGetChildById('addButton').onClick()
        test('cavebot tab: the menu of the town steps', function()
            local menu, found = top('PopupMenu'), {}; for _, entry in ipairs(menu:getChildren()) do found[entry:getText()] = entry end
            for _, name in ipairs({ 'Buy supplies', 'Sell loot', 'Travel...', 'Talk to NPC...', 'Withdraw gold...', 'Deposit all the gold', 'Store loot in the depot' }) do eq(found[tr(name)]:isEnabled(), false, name) end
            eq(found[tr('Check supplies...')]:isEnabled(), true); local rect = menu:getRect(); assert(rect.y >= 0 and rect.y + rect.height <= rootWidget:getHeight(), rect.y .. '+' .. rect.height)
            for text, entry in pairs(found) do assert(entry:getTextSize().width <= entry:getWidth(), text) end
            local npc = bot.BotGame.nearestNpc; bot.BotGame.nearestNpc = function() return 'Naji' end; menu:destroy(); win.page.cavebot:recursiveGetChildById('addButton').onClick(); bot.BotGame.nearestNpc = npc; menu = top('PopupMenu')
            for _, entry in ipairs(menu:getChildren()) do if entry:getText() == tr('Sell loot') then entry:onClick() end end
            local steps = bot.BotCavebotTab.getRoute().steps; local found; for _, s in ipairs(steps) do found = found or s.kind == 'sell' and s.npc end; eq(found, 'Naji')
        end)
    end)
    shot('cavebot_cidade')
    step(function() local menu = top('PopupMenu'); if menu then menu:destroy() end end)
    step(function()
        local page = win.page.cavebot
        local function row(id) return page:recursiveGetChildById(id) end
        test('cavebot tab: rename follows in the profile and delete asks first', function()
            row('renameRoute').onClick(); local dialog = top('BotProfileNameWindow'); dialog.name:setText('zz luatest two'); dialog.okButton.onClick(); eq(row('routes'):getText(), 'zz luatest two'); eq(bot.BotRoutes.load('zz luatest'), nil)
            row('deleteRoute').onClick(); local box = top('MessageBoxWindow'); assert(bot.BotRoutes.load('zz luatest two')); signalcall(box.onEnter, box); eq(bot.BotRoutes.load('zz luatest two'), nil); eq(row('routes'):getText(), tr('None')); eq(#row('points').rows, 0)
        end)
        E.start()
        hero.vocation = 14
        bot.toggleStatus(); test('status panel closes', function() eq(bot.BotStatusPanel.isVisible(), false) end)
        E.stop('player')
        box.newButton:onClick()
        test('new profile: a repeated name is refused, a free one is created and chosen', function()
            local dialog = top('BotProfileNameWindow'); assert(dialog, 'dialog')
            dialog.name:setText(bot.BotData.load(PLAYER_ID).profiles[1].name); eq(dialog.okButton:isEnabled(), false)
            dialog.name:setText(''); eq(dialog.okButton:isEnabled(), false)
            dialog.name:setText('Dragons'); eq(dialog.okButton:isEnabled(), true)
        end)
    end)
    shot('nome')
    step(function()
        test('only the dialog opened last is on the screen', function()
            eq(UIDialogStack.isCovered(win), true); eq(modules.game_mainpanel.getButton('botButton'):isOn(), true)
        end)
        test('the profile is saved and listed', function()
            top('BotProfileNameWindow').okButton.onClick()
            eq(box.profiles:getText(), 'Dragons')
            local saved = bot.BotData.load(PLAYER_ID); eq(#saved.profiles, 2); eq(saved.current, 2)
        end)
    end)
    step(function()
        test('with two profiles one can be deleted', function() eq(box.deleteButton:isEnabled(), true) end)
        test('copy suggests a free name, rename keeps the profile', function()
            box.copyButton:onClick(); local dialog = top('BotProfileNameWindow'); eq(dialog.name:getText(), 'Dragons 2')
            dialog.cancelButton.onClick(); eq(#bot.BotData.load(PLAYER_ID).profiles, 2)
            box.renameButton:onClick(); dialog = top('BotProfileNameWindow'); eq(dialog.okButton:isEnabled(), true)
            dialog.name:setText('Demons'); signalcall(dialog.onEnter, dialog)
            eq(box.profiles:getText(), 'Demons'); eq(#bot.BotData.load(PLAYER_ID).profiles, 2)
        end)
        test('choosing in the list changes the profile', function()
            box.profiles:setCurrentIndex(1); eq(bot.BotData.load(PLAYER_ID).current, 1)
            box.profiles:setCurrentIndex(2); eq(bot.BotData.load(PLAYER_ID).current, 2)
        end)
        box.deleteButton:onClick()
    end)
    shot('apagar')
    step(function()
        test('delete asks first', function()
            eq(#bot.BotData.load(PLAYER_ID).profiles, 2)
            local dialog = top('MessageBoxWindow'); signalcall(dialog.onEnter, dialog)
            eq(#bot.BotData.load(PLAYER_ID).profiles, 1)
        end)
        test('export and import with the clipboard', function()
            local set, get, clip = g_window.setClipboardText, g_window.getClipboardText, ''
            g_window.setClipboardText = function(text) clip = text end; g_window.getClipboardText = function() return clip end
            local ok, message = pcall(function()
                win.page.settings.shareBox.importButton:onClick(); local dialog = top('MessageBoxWindow'); assert(dialog, 'nothing copied'); signalcall(dialog.onEnter, dialog)
                win.page.settings.shareBox.exportButton:onClick(); local menu = top('PopupMenu'); menu:getChildByIndex(1):onClick(); if not menu:isDestroyed() then menu:destroy() end; assert(clip:find('^KINETIXBOT1:profile:'), clip:sub(1, 30))
                dialog = top('MessageBoxWindow'); assert(dialog, 'told'); signalcall(dialog.onEnter, dialog)
                local own = box.profiles:getText(); win.page.settings.shareBox.importButton:onClick(); dialog = top('MessageBoxWindow'); signalcall(dialog.onEnter, dialog); local saved = bot.BotData.load(PLAYER_ID); eq(#saved.profiles, 2); eq(saved.current, 2); assert(box.profiles:getText() ~= own); eq(saved.profiles[2].skin, true); eq(saved.profiles[2].route, saved.profiles[1].route)
                box.deleteButton:onClick(); dialog = top('MessageBoxWindow'); signalcall(dialog.onEnter, dialog); eq(#bot.BotData.load(PLAYER_ID).profiles, 1)
                clip = bot.BotShare.fromRoute(routeOf(walkStep(5, 5), { kind = 'say', text = 'hi' })):gsub('$', ''); win.page.settings.shareBox.importButton:onClick(); dialog = top('MessageBoxWindow'); assert(dialog, 'route')
            end)
            g_window.setClipboardText, g_window.getClipboardText = set, get; assert(ok, message)
        end)
    end)
    shot('importar')
    step(function()
        test('an imported route is saved and chosen only after the yes', function()
            eq(g_resources.fileExists(ROUTE_FOLDER .. 'Route.json'), false); local dialog = top('MessageBoxWindow'); signalcall(dialog.onEscape, dialog); eq(g_resources.fileExists(ROUTE_FOLDER .. 'Route.json'), false)
            local route = routeOf(walkStep(5, 5)); route.name = 'zz luatest two'; bot.BotRoutes.delete(route.name); assert(bot.BotCavebotTab.addRoute(route)); eq(bot.BotCavebotTab.getRoute().name, 'zz luatest two')
        end)
        test('the key shown follows the shortcut', function()
            local keys = win.page.settings.keysBox.keys; eq(#keys:getChildren(), 7); local first = keys:getChildByIndex(2).value; eq(first:getText(), tr('None'))
            local get = Keybind.getKeybindKeys
            Keybind.getKeybindKeys = function() return { primary = 'Ctrl+F9' } end
            signalcall(win.onFocusChange, win, true); Keybind.getKeybindKeys = get
            eq(first:getText(), 'Ctrl+F9')
            signalcall(win.onFocusChange, win, true)
        end)
        E.start()
    end)
    step(function()
        test('the advanced scripts and the bot do not run together', function()
            local scripts = modules.game_bot; assert(scripts, 'game_bot'); assert(scripts.isRunning() == false, 'starts off')
            eq(scripts.uploadConfig, nil); eq(scripts.downloadConfig, nil)
            bot.stopForScripts(); eq(E.isRunning(), false); eq(E.stopReason, 'scripts')
            local stopped, running, stop = 0, scripts.isRunning, scripts.stopScripts
            scripts.stopScripts = function() stopped = stopped + 1 end
            bot.toggleRunning(); scripts.stopScripts = stop; eq(stopped, 1); eq(E.isRunning(), true)
        end)
        test('the scripts window opens from the button', function()
            win.page.settings.scriptsBox.scriptsButton:onClick(); eq(win:isVisible(), false)
            local old = modules.game_bot.botWindow; eq(old:isExplicitlyVisible(), true); old:close(true)
            bot.show()
        end)
        E.stop('scripts')
    end)
    step(function()
        win.tabBar:selectTab('healing')
        online = false -- the fake player has no equipment for the bars other modules redraw
        modules.client_locales.changeLocale('pt')
        online = true
    end)
    shot('pt')
    step(function() win.tabBar:selectTab('combat') end)
    shot('pt_combate')
    step(function()
        win.tabBar:selectTab('cavebot')
        local function town(kind, x, y, fields) local s = { kind = kind, x = x, y = y, z = 7 }; for key, value in pairs(fields or {}) do s[key] = value end return s end
        local route = routeOf({ kind = 'label', name = 'hunt' }, walkStep(100, 100), walkStep(112, 96), walkStep(122, 104), walkStep(114, 114), walkStep(102, 110), { kind = 'check', name = 'hunt' }, walkStep(92, 104),
            town('sell', 88, 100, { npc = 'Rashid' }), town('bank', 86, 94, { npc = 'Naji', amount = 0 }), town('deposit', 90, 90), town('buy', 94, 92, { npc = 'Xodet' }))
        route.name = 'zz luatest two'; bot.BotCavebotTab.addRoute(route); bot.BotCavebotTab.refresh(true)
        win.page.cavebot:recursiveGetChildById('routes'):setText('Exemplo')
    end)
    shot('pt_cavebot')
    step(function() win.tabBar:selectTab('supplies') end)
    shot('pt_suprimentos')
    step(function() win.tabBar:selectTab('automation') end)
    shot('pt_automacao')
    step(function() win.tabBar:selectTab('settings') end)
    shot('pt_ajustes')
    step(function()
        test('the window changes language without a reload', function()
            eq(win.statusBox.toggleButton:getText(), 'Bot: Desligado')
            eq(win.page.automation.everydayBox:getText(), 'Dia a dia'); eq(win.tabBar:getTab('automation'):getCaption(), 'Automa\231\227o')
        end)
        bot.toggle()
        test('the button closes the open window', function() eq(win:isVisible(), false) end)
    end)
    step(function()
        test('leaving the game turns it off and closes everything', function()
            bot.show(); E.start(); controller:__onGameEnd()
            eq(E.isRunning(), false); eq(win:isVisible(), false); bot.toggle(); eq(win:isVisible(), false, 'no character')
        end)
        g_resources.makeDir(FOLDER); g_resources.writeFileContents(FOLDER .. '/bot.json', 'x')
        controller:__onGameStart()
        test('a broken file is told to the player', function() assert(top('MessageBoxWindow'), 'box') end)
        controller:__onGameEnd()
        online = false
        modules.client_locales.changeLocale(ownLocale)
        removeFiles(); removeRoutes()
        test('the test leaves no file', function() eq(g_resources.directoryExists(FOLDER), false) end)
    end)
end

local function finish()
    g_logger.warning(string.format('LUATEST SUMMARY passed=%d failed=%d', passed, failed))
    scheduleEvent(function() g_app.exit() end, 2500)
end

local function runSteps(index)
    if not steps[index] then
        return finish()
    end
    local ok, err = pcall(steps[index])
    if not ok then report('step ' .. index, false, err) end
    scheduleEvent(function() runSteps(index + 1) end, 700)
end

function init()
    scheduleEvent(function()
        g_game.setClientVersion(g_game.getFixedClientVersion())
        g_game.setProtocolVersion(1540)
        ownLocale = modules.client_locales.getCurrentLocale().name
        modules.client_locales.changeLocale('en')
        local player = setmetatable({
            getId = function() return PLAYER_ID end, getInventoryItem = function() end,
            getHealth = function() return hero.health end, getMaxHealth = function() return hero.maxHealth end,
            getMana = function() return hero.mana end, getMaxMana = function() return hero.maxMana end,
            getLevel = function() return hero.level end, getVocation = function() return hero.vocation end,
            isPremium = function() return true end, getStates = function() return hero.states end,
            hasState = function(_, state) return Player.isStateActive(hero.states, state) end,
            getRegenerationTime = function() return hero.regeneration end,
            getInventoryCount = function(_, id) return hero.items[id] or 0 end,
            getPosition = function() return { x = 100, y = 100, z = 7 } end,
            getDirection = function() return hero.direction or 0 end,
            getMagicLevel = function() return 100 end,
            isAutoWalking = function() return false end
        }, { __index = function() return function() return 0 end end })
        g_game.getLocalPlayer = function() return player end
        g_game.isOnline = function() return online end
        g_game.getPing = function() return 50 end
        removeFiles()
        testData(); testQueue(); testHealing(); testCombat(); testGame(); testRoutes(); testRecorder(); testCavebot(); testCaveGame(); testServices(); testImporter(); testExtras(); testEngine()
        windowSteps()
        runSteps(1)
    end, 3000)
end
