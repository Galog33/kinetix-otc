-- The bot and the game: makes the picture the rules look at and sends what they decide. Every packet of the bot is here.
BotGame = {}

local POTION_COOLDOWN = 1000
local FOOD_COOLDOWN = 5000
local TARGET_COOLDOWN = 500
local STANCE_COOLDOWN = 2500
local ATTACK_GROUP = 1
local EXERCISE_COOLDOWN = 11000 -- the dummy cannot be used again before 10 s
local NEAR = 3 -- squares, for "monsters near"
local DUMMIES = { 28558, 28559, 28560, 28561, 28562, 28563, 28564, 28565 }
local DUMMY_RANGE_X, DUMMY_RANGE_Y = 7, 5

local STATE_PZ = PlayerStates.Pigeon

local HAND_TIME = 2000 -- an attack made by hand leaves the next turn to the player
local LOST_TIME, SKIP_TIME = 1500, 5000 -- a target the server gave back at once is left alone for a while
local ATTACK_TRIES, ATTACK_REST = 2, 5000 -- an attack the server refuses (no shield, not learned) gives its turn away
local RANGE_X, RANGE_Y = 7, 5
local HAND_WALK_TIME = 3000 -- the cavebot waits this long after the player walks
local WALK_COOLDOWN, USE_COOLDOWN = 200, 500
local EXTRA_COOLDOWN = 1000
local SERVICE_COOLDOWN = 600 -- the server refuses faster requests to the stash
local PATH_COMPLEXITY = 5000
local RELEASE_TIME = 15000 -- a target that cannot be reached is left alone for this long

local sending = false -- what goes out now is of the bot, not of the player
local handUntil = 0
local lastAttack
local lastTarget = {}
local skipped = {} -- creature id -> time
local refused = {} -- spell id -> { tries, answered, untilTime }
local stances, stanceOwner = {}, nil -- spell id -> true or false, nil while it is not known
local stanceMessage = {} -- spell id -> time of the message about it
local clickedUntil = 0 -- the player clicked on the map to walk
local walkTarget -- where the cavebot last asked to go
local chosen = {} -- creature id -> true: attacked by this character
local known = {} -- ids of the actions asked at least once

local npcReply = 0 -- time of the last thing an NPC said
local ownBags = {} -- container id -> true: windows the cavebot opened in the depot
local tried = {} -- container id -> how many of the bags in it were asked to open

local BACKPACK = 3
local LOCKERS = { [3497] = true, [3498] = true, [3499] = true, [3500] = true }
local DEPOT_CHEST = 3502
local LAST_ITEM = 65535
local COINS = { 3031, 3035 } -- a full stack becomes one of the next coin
local FULL_STACK = 100

local locked = {} -- spell group -> time: cast by the bot and not yet answered by the server
local training = false
local dummySearch = {} -- the squares are not looked at in every tick

function BotGame.reset()
    locked, dummySearch, training = {}, {}, false
    handUntil, lastAttack, lastTarget, skipped, refused, stanceMessage = 0, nil, {}, {}, {}, {}
    clickedUntil, chosen, walkTarget = 0, {}, nil
    npcReply, ownBags, tried = 0, {}, {}
    -- the stances go on after leaving and entering again with the same character
    local player = g_game.getLocalPlayer()
    local owner = player and player:getId()
    if owner ~= stanceOwner then
        stances, stanceOwner = {}, owner
    end
end

-- how long to wait for the server to tell the cooldown of what was cast
local function answerTime()
    local ping = tonumber(g_game.getPing()) or 0
    return math.max(300, math.min(1000, ping + 150))
end

local function spellReady(info)
    local cooldowns = modules.game_cooldown
    local now = g_clock.millis()
    if cooldowns and cooldowns.isCooldownIconActive(info.id) then
        return false
    end
    for _, group in ipairs(Spells.getGroupIds(info)) do
        if (locked[group] or 0) > now or cooldowns and cooldowns.isGroupCooldownIconActive(group) then
            return false
        end
    end
    return true
end

local function attackReady(info)
    local refusal = refused[info.id]
    return spellReady(info) and not (refusal and refusal.untilTime > g_clock.millis())
end

-- called when an attack is sent: the cooldown the server tells (onSpellCooldown) is the answer
local function noteAttack(id)
    local refusal = refused[id] or { tries = 0, untilTime = 0 }
    refusal.tries = refusal.tries + 1
    if refusal.tries > ATTACK_TRIES then
        refusal.tries, refusal.untilTime = 0, g_clock.millis() + ATTACK_REST
    end
    refused[id] = refusal
end

local function distance(from, to)
    return math.max(math.abs(from.x - to.x), math.abs(from.y - to.y))
end

local function findDummy(player, far)
    local center, best, bestDistance = player:getPosition(), nil, nil
    local rangeX, rangeY = far and DUMMY_RANGE_X or 1, far and DUMMY_RANGE_Y or 1
    for x = center.x - rangeX, center.x + rangeX do
        for y = center.y - rangeY, center.y + rangeY do
            local position = { x = x, y = y, z = center.z }
            local tile = g_map.getTile(position)
            local length = distance(center, position)
            if tile and (not best or length < bestDistance) then
                for _, item in ipairs(tile:getItems()) do
                    if table.contains(DUMMIES, item:getId()) then
                        best, bestDistance = item, length
                    end
                end
            end
        end
    end
    return best
end

local function getDummy(player, itemId)
    local now = g_clock.millis()
    if dummySearch.item ~= itemId or now >= dummySearch.expires then
        local weapon = BotHealing.getWeapon(itemId)
        dummySearch = { item = itemId, expires = now + 1000, found = weapon and findDummy(player, weapon.far) or nil }
    end
    return dummySearch.found
end

local function percent(value, maximum)
    return maximum > 0 and value * 100 / maximum or 0
end

local function isSummon(creature)
    local kind = creature:getType()
    return creature:getMasterId() > 0 or kind == CreatureTypeSummonOwn or kind == CreatureTypeSummonOther
end

local function isInSight(from, to)
    return from.z == to.z and math.abs(from.x - to.x) <= RANGE_X and math.abs(from.y - to.y) <= RANGE_Y and
        g_map.isSightClear(from, to)
end

local function getTarget(position)
    local creature, now = g_game.getAttackingCreature(), g_clock.millis()
    if creature then
        local place = creature:getPosition()
        return { id = creature:getId(), name = creature:getName(), monster = creature:isMonster() and not isSummon(creature),
            position = place, inSight = isInSight(position, place) }
    elseif lastTarget.id and now - lastTarget.time <= LOST_TIME then
        skipped[lastTarget.id] = now + SKIP_TIME
    end
    lastTarget = {}
end

local function isHandWalking(player, now)
    local key = modules.game_interface.lastManualWalk or 0
    if clickedUntil > 0 and not player:isAutoWalking() then
        clickedUntil = 0
    end
    return key > 0 and now - key < HAND_WALK_TIME or clickedUntil > now
end

local function getCorpse(place)
    local tile = g_map.getTile(place)
    for _, item in ipairs(tile and tile:getItems() or {}) do
        if item:isLyingCorpse() then return item end
    end
end

local function findItem(tile, itemId)
    for _, item in ipairs(tile:getItems()) do
        if item:getId() == itemId then return item end
    end
end

-- 'done': a door that is already open; 'missing': the square is not known
local function getUseState(step)
    local tile = g_map.getTile(step)
    if not tile then return 'missing' end
    if step.kind == 'use' and step.item > 0 and not findItem(tile, step.item) and tile:isWalkable() then return 'done' end
    return 'ready'
end

-- ---------------------------------------------------------------- town

local function getNpc(name)
    local center, best, bestLength = g_game.getLocalPlayer():getPosition(), nil, nil
    for _, creature in ipairs(g_map.getSpectators(center, false)) do
        if creature:isNpc() and (name == '' or creature:getName():lower() == name:lower()) then
            local length = distance(center, creature:getPosition())
            if not best or length < bestLength then best, bestLength = creature, length end
        end
    end
    return best
end

function BotGame.nearestNpc()
    local npc = getNpc('')
    return npc and distance(npc:getPosition(), g_game.getLocalPlayer():getPosition()) <= 3 and npc:getName() or nil
end

local function getTrade()
    local npcTrade = modules.game_npctrade
    if not npcTrade or not npcTrade.isTrading() then return end
    local trade = { gold = npcTrade.controllerNpcTrader:isGoldCurrency(), buy = {}, sell = {} }
    for _, entry in ipairs(npcTrade.getBuyItems()) do trade.buy[entry.ptr:getId()] = true end
    for _, entry in ipairs(npcTrade.getSellItems()) do trade.sell[entry.ptr:getId()] = npcTrade.getSellQuantity(entry.ptr) end
    return trade
end

local function findTraded(list, id)
    for _, entry in ipairs(list) do
        if entry.ptr:getId() == id then return entry.ptr end
    end
end

-- opened by openBag: the depot, the ground and the corpses are never touched
local function isOwn(container)
    local itemId = container:getContainerItem():getId()
    return ownBags[container:getId()] and itemId ~= DEPOT_CHEST and not LOCKERS[itemId]
end

local function getBags()
    local bags, open = { items = {} }, false
    for id, container in pairs(g_game.getContainers()) do
        if isOwn(container) then
            open = true
            local inner = 0
            for _, item in ipairs(container:getItems()) do
                if not item:isContainer() then
                    if (item:getTier() or 0) == 0 then
                        table.insert(bags.items, { id = item:getId(), count = item:getCount(), item = item })
                    end
                else
                    inner = inner + 1
                    if inner > (tried[id] or 0) and not bags.bag then bags.bag = { item = item, parent = id, number = inner } end
                end
            end
        end
    end
    local backpack = g_game.getLocalPlayer():getInventoryItem(BACKPACK)
    if not open and backpack and not tried.body then bags.bag = { item = backpack, parent = 'body', number = true } end
    return bags
end

local function findContainer(ids)
    for _, container in pairs(g_game.getContainers()) do
        if ids[container:getContainerItem():getId()] then return container end
    end
end

local function findLocker()
    local center = g_game.getLocalPlayer():getPosition()
    for x = center.x - 1, center.x + 1 do
        for y = center.y - 1, center.y + 1 do
            local tile = g_map.getTile({ x = x, y = y, z = center.z })
            for _, item in ipairs(tile and tile:getItems() or {}) do
                if LOCKERS[item:getId()] then return item end
            end
        end
    end
end

local function getDepot()
    local chest = findContainer({ [DEPOT_CHEST] = true })
    if chest then return chest:getItemsCount() end
    if findContainer(LOCKERS) then return 'locker' end
    return findLocker() and 'closed' or 'none'
end

function BotGame.besideLocker() return findLocker() ~= nil end

-- a full stack in an open window that is of the character; opened by hand they are not told apart from the others, so
-- the depot and the corpses are left out
local function getCoins()
    local player = g_game.getLocalPlayer()
    for _, coin in ipairs(COINS) do
        if player:getInventoryCount(coin, 0) >= FULL_STACK then
            for _, container in pairs(g_game.getContainers()) do
                local owner = container:getContainerItem()
                if not LOCKERS[owner:getId()] and owner:getId() ~= DEPOT_CHEST and not container:hasDepotSearch() and not owner:isLyingCorpse() then
                    for _, item in ipairs(container:getItems()) do
                        if item:getId() == coin and item:getCount() == FULL_STACK then return { id = coin, item = item } end
                    end
                end
            end
        end
    end
end

-- the thing on top of the square, the only one the server uses the tool on
local function getTopItem(tile)
    for _, item in ipairs(tile:getItems()) do
        if not item:isGround() and not item:isGroundBorder() and not item:isOnBottom() and not item:isOnTop() then return item end
    end
end

local function getCorpses()
    local center, list = g_game.getLocalPlayer():getPosition(), {}
    for x = center.x - 1, center.x + 1 do
        for y = center.y - 1, center.y + 1 do
            local tile = g_map.getTile({ x = x, y = y, z = center.z })
            local item = tile and getTopItem(tile)
            if item then list[#list + 1] = { x = x, y = y, z = center.z, id = item:getId() } end
        end
    end
    return list
end

local function lootWaits(place)
    if not BotCavebot.active then return false end
    for _, corpse in ipairs(BotCavebot.state.corpses) do
        if corpse.x == place.x and corpse.y == place.y and corpse.z == place.z then return true end
    end
    return false
end

-- what the character has: { [item id] = count }
function BotGame.owned()
    local player, owned = g_game.getLocalPlayer(), {}
    for id = 100, LAST_ITEM do
        local count = player:getInventoryCount(id, 0)
        if count > 0 then owned[id] = count end
    end
    return owned
end

-- items in the open backpacks, for the choice of the supplies: { id }
function BotGame.carriedItems()
    local player, ids, seen = g_game.getLocalPlayer(), {}, {}
    for _, container in pairs(g_game.getContainers()) do
        for _, item in ipairs(container:getItems()) do
            if not item:isContainer() and not seen[item:getId()] and player:getInventoryCount(item:getId(), 0) > 0 then
                seen[item:getId()] = true
                ids[#ids + 1] = item:getId()
            end
        end
    end
    return ids
end

function BotGame.onTalk(_, _, mode)
    if mode == MessageModes.NpcFrom or mode == MessageModes.NpcFromStartBlock then npcReply = g_clock.millis() end
end

-- nil out of the game
function BotGame.picture()
    local player = g_game.isOnline() and g_game.getLocalPlayer()
    if not player then return nil end
    local picture = {
        health = percent(player:getHealth(), player:getMaxHealth()),
        mana = percent(player:getMana(), player:getMaxMana()),
        manaPoints = player:getMana(),
        level = player:getLevel(),
        vocation = translateVocation(player:getVocation()),
        premium = player:isPremium(),
        shield = percent(player:getManaShield(), player:getMaxManaShield()),
        hasted = player:hasState(PlayerStates.Haste),
        partyBuff = player:hasState(PlayerStates.PartyBuff),
        protectionZone = player:hasState(STATE_PZ),
        regeneration = player:getRegenerationTime(),
        monsters = 0,
        friends = {},
        monsterList = {},
        players = {},
        position = player:getPosition(),
        direction = player:getDirection(),
        magicLevel = player:getMagicLevel(),
        following = g_game.isFollowing(),
        autoWalking = player:isAutoWalking(),
        held = handUntil > g_clock.millis(),
        lastAttack = lastAttack,
        attackReady = attackReady,
        stanceActive = function(info) return stances[info.id] == true end,
        now = g_clock.millis(),
        stepTime = player:getStepDuration(),
        handWalk = isHandWalking(player, g_clock.millis()),
        hasCorpse = function(place) return getCorpse(place) ~= nil end,
        useState = getUseState,
        coins = getCoins,
        corpses = getCorpses,
        lootWaits = lootWaits,
        training = training,
        capacity = player:getFreeCapacity(),
        stamina = player:getStamina(),
        money = player:getInventoryCount(3031, 0) + 100 * player:getInventoryCount(3035, 0) + 10000 * player:getInventoryCount(3043, 0),
        windows = table.size(g_game.getContainers()),
        npcReply = npcReply,
        npc = function(name)
            local npc = getNpc(name)
            return npc and { name = npc:getName(), position = npc:getPosition() }
        end,
        trade = BotCavebot.active and getTrade() or nil,
        bags = getBags,
        depot = getDepot,
        stash = player:isPremium() and player:isSupplyStashAvailable(),
        count = function(itemId) return player:getInventoryCount(itemId, 0) end,
        dummy = function(itemId) return getDummy(player, itemId) end,
        spellReady = spellReady,
        manaCost = function(info) return Spells.applyModification(info, SpellModification.Mana, info.mana or 0) end
    }
    if not picture.protectionZone then
        training, picture.training = false, false
    end
    local position, now = picture.position, g_clock.millis()
    for _, creature in ipairs(g_map.getSpectators(position, false)) do
        local place = creature:getPosition()
        if creature:isMonster() then
            if not isSummon(creature) and not creature:isDead() and creature:canBeSeen() then
                if distance(position, place) <= NEAR then
                    picture.monsters = picture.monsters + 1
                end
                local id = creature:getId()
                table.insert(picture.monsterList, {
                    id = id, name = creature:getName(), position = place, health = creature:getHealthPercent(),
                    inSight = isInSight(position, place), skipped = (skipped[id] or 0) > now
                })
            end
        elseif creature:isPlayer() and not creature:isLocalPlayer() then
            -- the white and yellow shield is of who invited the character: not in the party yet
            local party = creature:isPartyMember() and creature:getShield() ~= ShieldWhiteYellow
            table.insert(picture.friends, { name = creature:getName(), health = creature:getHealthPercent(), party = party })
            table.insert(picture.players, { position = place, party = party })
        end
    end
    picture.target = getTarget(position)
    return picture
end

local function lockSpell(words)
    local info = Spells.getSpellDataByWords(words)
    for _, group in ipairs(info and Spells.getGroupIds(info) or {}) do
        locked[group] = g_clock.millis() + answerTime()
    end
end

local function spellText(action)
    return action.target and action.words .. ' "' .. action.target .. '"' or action.words
end

-- what the window and the status panel show
function BotGame.describe(action)
    if action.kind == 'spell' or action.kind == 'attack' then
        return spellText(action)
    elseif action.kind == 'rune' then
        return BotCombat.getRune(action.item).name
    elseif action.kind == 'target' then
        return tr('Attack %s', action.name)
    elseif action.id == 'walk' then
        return tr('Go to point %d', action.index)
    elseif action.id == 'use' then
        return tr('Use at point %d', action.index)
    elseif action.id == 'service' then
        return tr('In town: step %d', action.index)
    elseif action.id == 'loot' then
        return tr('Loot')
    elseif action.id == 'halt' or action.id == 'release' then
        return tr('Stop')
    elseif action.id == 'gold' then
        return tr('Change gold')
    elseif action.id == 'skin' then
        return action.item == BotExtras.KNIFE and tr('Skin corpses') or tr('Stake corpses')
    elseif action.kind == 'potion' then
        return BotHealing.getPotion(action.item).name
    elseif action.kind == 'exercise' then
        return BotHealing.getWeapon(action.item).name
    end
    return tr('Eat food')
end

local function lockAttack(action, id)
    locked[ATTACK_GROUP] = g_clock.millis() + answerTime()
    lastAttack = action.row
    noteAttack(id)
end

-- the usual path goes around the fields that hurt; this one may cross them
local function walkOverFields(player, place)
    local from = player:getPosition()
    local path, result = g_map.findPath(from, place, PATH_COMPLEXITY, PathFindFlags.AllowNonPathable)
    if result ~= PathFindResults.Ok or #path == 0 then return false end
    while #path > 127 do table.remove(path) end
    g_game.autoWalk(path, from)
end

-- false: there was nothing to send any more
local SEND = {
    attack = function(action)
        local info, aim = Spells.getSpellDataByWords(action.words), modules.game_spellaim
        if not spellReady(info) then return false end
        lockSpell(action.words)
        lockAttack(action, info.id)
        if aim and aim.getAimedSpell(action.words) then
            aim.castSpell(action.words, action.aimed and aim.AimOption.Target or aim.AimOption.Facing)
        else
            g_game.talk(action.words)
        end
    end,
    rune = function(action)
        local creature = g_map.getCreatureById(action.creature)
        if not creature then return false end
        lockAttack(action, BotCombat.getRune(action.item).spell)
        g_game.useInventoryItemWith(action.item, creature)
    end,
    target = function(action)
        local creature = g_map.getCreatureById(action.creature)
        -- attacking the creature already attacked would let it go
        if not creature or g_game.isAttacking() then return false end
        lastTarget = { id = action.creature, time = g_clock.millis() }
        g_game.attack(creature)
    end,
    spell = function(action)
        -- another spell of the same group may have gone in this same tick
        if not spellReady(Spells.getSpellDataByWords(action.words)) then return false end
        lockSpell(action.words)
        g_game.talk(spellText(action))
    end,
    potion = function(action) g_game.useInventoryItemWith(action.item, g_game.getLocalPlayer()) end,
    food = function(action) g_game.useInventoryItem(action.item) end,
    exercise = function(action) g_game.useInventoryItemWith(action.item, action.target) end,
    walk = function(action)
        local player, place = g_game.getLocalPlayer(), { x = action.x, y = action.y, z = action.z }
        walkTarget = place
        if action.fields and walkOverFields(player, place) ~= false then return end
        player:autoWalk(place)
    end,
    step = function(action) g_game.walk(action.dir) end,
    halt = function()
        local player = g_game.getLocalPlayer()
        if not player:isAutoWalking() and not player:isServerWalking() then return false end
        player:stopAutoWalk()
        g_game.stop()
    end,
    release = function(action)
        local creature = g_game.getAttackingCreature()
        if not creature or creature:getId() ~= action.creature then return false end
        skipped[action.creature] = g_clock.millis() + RELEASE_TIME
        lastTarget = {}
        g_game.cancelAttack()
    end,
    loot = function(action)
        local corpse = getCorpse(action.place)
        if not corpse then return false end
        -- 1: also the corpses on the squares around, as the option "Quick Loot Nearby Corpses"
        g_game.sendQuickLoot(1, corpse)
    end,
    use = function(action)
        local tile = g_map.getTile(action.step)
        local thing = tile and (findItem(tile, action.step.item) or tile:getTopUseThing())
        if not thing then return false end
        g_game.use(thing)
    end,
    useWith = function(action)
        local tile = g_map.getTile(action.step)
        local items = tile and tile:getItems() or {}
        local thing = items[1] and (tile:getTopMultiUseThing() or items[1])
        if not thing then return false end
        -- a creature standing there is not what the rope is for
        if thing:isCreature() then thing = items[#items] end
        g_game.useInventoryItemWith(action.step.item, thing)
    end,
    gold = function(action)
        -- the stack may have changed since it was seen: using less than a full one gives small coins back
        if action.item:getId() ~= action.coin or action.item:getCount() ~= FULL_STACK then return false end
        g_game.use(action.item)
    end,
    skin = function(action)
        local tile = g_map.getTile(action.corpse)
        local item = tile and getTopItem(tile)
        if not item or item:getId() ~= action.corpse.id then return false end
        g_game.useInventoryItemWith(action.item, item)
    end,
    talk = function(action)
        if action.text:lower() ~= 'hi' then
            g_game.talkPrivate(MessageModes.NpcTo, 'NPCs', action.text)
            return
        end
        local npc = getNpc(action.npc)
        if not npc then return false end
        g_game.npcGreet(npc)
    end,
    say = function(action) g_game.talk(action.text) end,
    buy = function(action)
        local item = findTraded(modules.game_npctrade.getBuyItems(), action.item)
        if not item then return false end
        g_game.buyItem(item, action.amount, false, false)
    end,
    sell = function(action)
        local item = findTraded(modules.game_npctrade.getSellItems(), action.item)
        if not item then return false end
        g_game.sellItem(item, action.amount, true) -- true: never what is equipped
    end,
    endTrade = function()
        g_game.closeNpcTrade()
        g_game.talkPrivate(MessageModes.NpcTo, 'NPCs', 'bye')
    end,
    openDepot = function()
        local locker = findContainer(LOCKERS)
        local item = not locker and findLocker() or nil
        for _, inner in ipairs(locker and locker:getItems() or {}) do
            if inner:getId() == DEPOT_CHEST then item = inner end
        end
        if not item then return false end
        g_game.open(item, nil)
    end,
    openBag = function(action)
        local bag = action.bag
        tried[bag.parent] = bag.number
        ownBags[g_game.open(bag.item, nil)] = bag.parent == 'body' and 'body' or true
    end,
    stow = function(action)
        local item = action.item
        g_game.stashStowItem(item:getPosition(), item:getId(), math.min(action.amount, 100), item:getStackPos(), 0)
    end,
    store = function(action)
        local chest = findContainer({ [DEPOT_CHEST] = true })
        if not chest then return false end
        g_game.move(action.item, chest:getSlotPosition(action.box - 1), action.amount)
    end,
    closeAll = function()
        ownBags, tried = {}, {}
        for _, container in pairs(g_game.getContainers()) do g_game.close(container) end
    end,
    -- the main backpack stays open
    closeBags = function()
        for id, container in pairs(g_game.getContainers()) do
            if ownBags[id] ~= 'body' then g_game.close(container) end
        end
        ownBags, tried = {}, {}
    end
}

local function groupOf(action)
    if action.kind == 'rune' then
        return 'spell' .. ATTACK_GROUP, answerTime()
    elseif action.kind == 'target' then
        return 'target', TARGET_COOLDOWN
    elseif action.id == 'stance' or action.id == 'aura' then
        return action.id, STANCE_COOLDOWN
    elseif action.kind == 'spell' or action.kind == 'attack' then
        local info = Spells.getSpellDataByWords(action.words)
        return 'spell' .. Spells.getPrimaryGroup(info), answerTime()
    elseif action.kind == 'potion' then
        return 'potion', POTION_COOLDOWN
    elseif action.kind == 'food' then
        return 'food', FOOD_COOLDOWN
    elseif action.id == 'walk' or action.id == 'halt' then
        return 'walk', WALK_COOLDOWN
    elseif action.id == 'service' then
        return action.id, SERVICE_COOLDOWN
    elseif action.id == 'gold' or action.id == 'skin' then
        return 'use', EXTRA_COOLDOWN
    elseif action.id == 'use' or action.id == 'loot' or action.id == 'release' then
        return action.id, USE_COOLDOWN
    end
    return 'exercise', EXERCISE_COOLDOWN
end

-- puts the wanted actions in the queue; what was wanted before and is not any more leaves it
function BotGame.request(queue, wanted)
    local asked = {}
    for _, action in ipairs(wanted) do
        asked[action.id], known[action.id] = true, true
        local group, cooldown = groupOf(action)
        queue:push({
            id = action.id, priority = action.priority, group = group, cooldown = cooldown, ttl = 200,
            run = function()
                sending = true
                local ok, sent = pcall(SEND[action.kind], action)
                sending = false
                if not ok then error(sent, 0) end
                if sent == false then return false end
                if action.sent then action.sent() end
                BotEngine.setLastAction(BotGame.describe(action))
            end
        })
    end
    for id in pairs(known) do
        if not asked[id] then queue:remove(id) end
    end
end

-- the paths of the cavebot end at its point; any other is a click of the player
function BotGame.onAutoWalk(player, directions)
    if not BotCavebot.active or sending then return end
    local place = player:getPosition()
    if #directions >= 127 then return end -- cut: it is not known where it goes
    for _, direction in ipairs(directions) do place = Position.translatedToDirection(place, direction) end
    if not walkTarget or distance(place, walkTarget) > 1 then
        clickedUntil = g_clock.millis() + 60000
    end
end

function BotGame.onAttackingCreatureChange(creature)
    if creature then chosen[creature:getId()] = true end
end

-- with strangers around, only what this character attacked is looted
function BotGame.onCreatureDeath(creature)
    if not BotCavebot.active or not creature:isMonster() or isSummon(creature) then return end
    local place, position = creature:getPosition(), g_game.getLocalPlayer():getPosition()
    if place.z ~= position.z or distance(place, position) > RANGE_X then return end
    if not chosen[creature:getId()] then
        for _, other in ipairs(g_map.getSpectators(position, false)) do
            if other:isPlayer() and not other:isLocalPlayer() and
                not (other:isPartyMember() and other:getShield() ~= ShieldWhiteYellow) then
                return
            end
        end
    end
    BotCavebot.addCorpse(BotCavebot.state, place, g_clock.millis())
end

-- the potion the player drinks by hand uses the same cooldown
function BotGame.onUseWith(_, itemId)
    if BotCombat.getRune(itemId) and not sending then
        handUntil = g_clock.millis() + HAND_TIME
    end
    if BotHealing.getPotion(itemId) then
        BotEngine.getQueue():block('potion', POTION_COOLDOWN)
    end
end

-- every text that goes out, also from the action bar and the shortcuts
function BotGame.onTalkSent(text)
    local info = not sending and Spells.getSpellDataByWords(text:lower():trim())
    if info and BotHealing.FILTERS.attacks(info) then
        handUntil = g_clock.millis() + HAND_TIME
    end
end

local function getStance(id)
    for _, info in pairs(SpellInfo.Default) do
        if info.id == id then
            return (BotHealing.FILTERS.stance(info) and 'stance' or BotHealing.FILTERS.aura(info) and 'aura'), info
        end
    end
end

-- one stance of each kind at a time: turning one on turns the others off
local function setStance(info, kind, active)
    if active then
        for _, other in pairs(SpellInfo.Default) do
            if BotHealing.FILTERS[kind](other) then stances[other.id] = false end
        end
    end
    stances[info.id] = active
end

-- the cooldown tells that the spell was accepted. The virtues have no message: cast is on. The others tell before it
function BotGame.onSpellCooldown(spellId)
    refused[spellId] = nil
    local kind, info = getStance(spellId)
    if kind and g_clock.millis() - (stanceMessage[spellId] or -10000) > 1000 then
        setStance(info, kind, true)
    end
end

-- "Protector activated.", "Protector deactivated.". ASSUMED(15.40): these texts
local function readStance(text)
    local name, state = text:match('^(.+) (%a+)%.$')
    if state ~= 'activated' and state ~= 'deactivated' then return end
    local info = SpellInfo.Default[name]
    local kind = info and getStance(info.id)
    if kind then
        stanceMessage[info.id] = g_clock.millis()
        setStance(info, kind, state == 'activated')
    end
end

-- the server only tells the training by its messages, always in English. ASSUMED(15.40): their texts
function BotGame.onTextMessage(_, text)
    if type(text) ~= 'string' then return end
    readStance(text)
    text = text:lower()
    if text:find('started training', 1, true) or text:find('already training', 1, true) then
        training = true
    elseif text:find('stopped training', 1, true) or text:find('training has stopped', 1, true) or
        text:find('training weapon has disappeared', 1, true) then
        training = false
    end
end
