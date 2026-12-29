-- Hunt box: changes full stacks of coins and uses the knife and the stake on corpses. decide() looks only at the profile,
-- the picture and `state`; game.lua sends what it returns.
--   picture, besides the fields of healing.lua: coins() (a full stack: { id, item } or nil), corpses() (on the squares
--   around: { x, y, z, id }), lootWaits(place) (the cavebot has not looted it yet), looting (the cavebot loots for the player)
BotExtras = {}

BotExtras.PRIORITY = { skin = 76, gold = 92 }
BotExtras.KNIFE, BotExtras.STAKE = 5908, 5942

local TRIES, TRY_TIME = 2, 1200
local LOOT_TIME = 3000 -- without the cavebot, the player has this long to loot before the corpse is used
local GOLD_TRIES, GOLD_REST = 3, 60000

-- The creatures are the ones of TibiaWiki; only the first state of the corpse works, from the kill to 300 s later, and using
-- the tool makes it rot one state. ASSUMED(15.40): the ids, just killed and later. The albino dragon is missing: its id is
-- not known. Statues and the corpses of the Mutated Pumpkin and the Lord of the Elements are left to the player
local function set(...)
    local ids = {}
    for _, id in ipairs({ ... }) do ids[id] = true end
    return ids
end

BotExtras.CORPSES = {
    skin = set(4011, 5969, 4052, 5982, 4047, 5981, 4057, 5983, 21092, 21091, 21096, 21095, 21100, 21099, 21000, 21001, 21004,
        21005, 20996, 20997, -- minotaurs
        4324, 6040, 4327, 6041, 4321, 4239, 10368, 10371, 10360, 10363, 10352, 10355, 10364, 10367, 10356, 10359, -- lizards
        4025, 5973, 4062, 5984, -- dragon, dragon lord
        4112, 5999, 4212, 6030, 22743, 22742), -- behemoth, bonebeast, clomp
    stake = set(4097, 5995, -- demon
        4137, 6006, 8738, 8744, 8109, 8110, 18958, 18961) -- vampires
}

BotData.addFields({ changeGold = false, skin = false, stake = false }, {})

function BotExtras.newState() return { corpses = {}, gold = { tries = 0, rest = 0 } } end

local function toolFor(profile, id)
    if profile.skin and BotExtras.CORPSES.skin[id] then return BotExtras.KNIFE end
    if profile.stake and BotExtras.CORPSES.stake[id] then return BotExtras.STAKE end
end

-- returns the action and whether the character should wait beside the corpse
local function useCorpse(profile, picture, state)
    if not profile.skin and not profile.stake or picture.autoWalking or picture.handWalk then
        state.corpses = {}
        return
    end
    local now, seen, wanted, hold = picture.now, {}, nil, false
    for _, corpse in ipairs(picture.corpses()) do
        local tool = toolFor(profile, corpse.id)
        if tool and picture.count(tool) > 0 then
            local key = corpse.x .. ',' .. corpse.y .. ',' .. corpse.z
            local known = state.corpses[key]
            if not known or known.id ~= corpse.id then
                -- the same corpse a little older goes on from where it was
                known = { id = corpse.id, since = known and known.since or now, tries = 0 }
            end
            seen[key] = known
            local answered = not known.sent or now - known.sent >= TRY_TIME
            local ready = not picture.lootWaits(corpse) and (picture.looting or now - known.since >= LOOT_TIME)
            if ready and (known.tries < TRIES or not answered) then
                hold = true
                if answered and not wanted then
                    wanted = { id = 'skin', kind = 'skin', item = tool, corpse = corpse, priority = BotExtras.PRIORITY.skin,
                        sent = function() known.sent, known.tries = now, known.tries + 1 end }
                end
            end
        end
    end
    state.corpses = seen
    return wanted, hold
end

local function changeGold(profile, picture, state)
    -- with the trade open the coins are changing hands
    if not profile.changeGold or picture.trade or state.gold.rest > picture.now then return end
    local stack = picture.coins()
    if not stack then return end
    local gold, count = state.gold, picture.count(stack.id)
    return { id = 'gold', kind = 'gold', item = stack.item, coin = stack.id, priority = BotExtras.PRIORITY.gold, sent = function()
        gold.tries = gold.id == stack.id and count >= gold.count and gold.tries + 1 or 0
        gold.id, gold.count = stack.id, count
        if gold.tries >= GOLD_TRIES then gold.tries, gold.rest = 0, picture.now + GOLD_REST end
    end }
end

-- the actions wanted now; the second value tells the cavebot not to walk away yet
function BotExtras.decide(profile, picture, state)
    local wanted = {}
    local corpse, hold = useCorpse(profile, picture, state)
    wanted[#wanted + 1] = corpse
    wanted[#wanted + 1] = changeGold(profile, picture, state)
    return wanted, hold
end

-- { [field of the profile] = key of tr() } of what is on and cannot act
function BotExtras.problems(profile, picture)
    local found = {}
    if profile.skin and picture.count(BotExtras.KNIFE) == 0 then found.skin = 'You have no obsidian knife.' end
    if profile.stake and picture.count(BotExtras.STAKE) == 0 then found.stake = 'You have no blessed wooden stake.' end
    return found
end
