-- how missions, prizes and times are told and shown

local TASKS = '/game_taskboard/assets/images/'

PassRanks = {
    daily = { title = 'Daily' },
    bronze = { title = 'Bronze', medal = TASKS .. 'icon-bounty-task-silver' },
    silver = { title = 'Silver', medal = TASKS .. 'icon-bounty-task-gold' },
    gold = { title = 'Gold', medal = TASKS .. 'icon-bounty-task-platinum' },
}
-- those of each week, in the order they are shown
WeekRanks = { 'bronze', 'silver', 'gold' }

local TRAINING_WEAPON = 28552

-- what the player has to do: the text takes the amount and, if there is one, whom
local GOALS = {
    kill = { 'Kill %s creatures of any kind.', image = TASKS .. 'icon-arbitrarymonster64x64' },
    class = { 'Kill %s creatures of the class %s.' },
    creatures = { 'Kill %s of these creatures: %s.' },
    influenced = { 'Kill %s influenced or fiendish creatures.', image = TASKS .. 'icon-arbitrarymonster64x64' },
    boss = { 'Defeat %s bosses.', image = '/game_cyclopedia/images/tabs/icon-cyclopedia-bosstiary' },
    bounty = { 'Finish %s bounty tasks.', image = TASKS .. 'icon-bountytasks' },
    weekly = { 'Finish %s weekly tasks.', image = TASKS .. 'icon-weeklytasks' },
    train = { 'Use %s charges of exercise weapons.', item = TRAINING_WEAPON },
}

local function capital(name)
    return (name:gsub('(%a)([%w\']*)', function(first, rest) return first:upper() .. rest end))
end

function missionText(mission)
    local goal = GOALS[mission.goal]
    if not goal then
        return ''
    end
    local target = mission.goal == 'class' and tr(capital(mission.target)) or mission.target
    return tr(goal[1], comma_value(mission.amount), target)
end

-- as many children of a style as are needed; the old ones stay, so that a click is not lost when news come
function passChildren(parent, style, count)
    while parent:getChildCount() > count do
        parent:getLastChild():destroy()
    end
    while parent:getChildCount() < count do
        g_ui.createWidget(style, parent)
    end
    return parent:getChildren()
end

-- fills a PassPicture; look: { image, item, outfit, scale }
function showPassPicture(picture, look)
    picture.image:setVisible(look.image ~= nil)
    picture.item:setVisible(look.item ~= nil)
    picture.creature:setVisible(look.outfit ~= nil)
    if look.image then
        picture.image:setImageSource(look.image)
    elseif look.item then
        picture.item:setItemId(look.item)
    elseif look.outfit then
        picture.creature:setOutfit(look.outfit)
    end
end

function missionLook(mission)
    if mission.look > 0 then
        return { outfit = { type = mission.look, head = mission.head, body = mission.body, legs = mission.legs,
            feet = mission.feet, addons = mission.addons } }
    elseif mission.goal == 'class' then
        return { image = '/game_cyclopedia/images/bestiary/creatures/' .. mission.target:lower():gsub(' ', '_') }
    end
    local goal = GOALS[mission.goal]
    return goal and { image = goal.image, item = goal.item } or {}
end

-- the colors of the player, so that the prize looks as it will on it
local function dressed(look, addons)
    local player = g_game.getLocalPlayer()
    local own = player and player:getOutfit() or {}
    return { type = look, head = own.head or 0, body = own.body or 0, legs = own.legs or 0, feet = own.feet or 0,
        addons = addons }
end

function prizeLook(prize)
    if prize.kind == 'item' then
        return { item = prize.thing }
    elseif prize.kind == 'outfit' then
        return { outfit = dressed(prize.thing, prize.more) }
    elseif prize.kind == 'mount' then
        return { outfit = { type = prize.thing } }
    elseif prize.kind == 'wildcards' then
        return { image = '/game_rewardwall/images/icon-reward-wildcard' }
    elseif prize.kind == 'boost' then
        return { image = '/game_rewardwall/images/icon-reward-xp-boost' }
    end
    return {}
end

function isGreatPrize(prize)
    return prize.kind == 'outfit' or prize.kind == 'mount'
end

function prizeName(prize)
    if prize.kind == 'item' then
        return capital(prize.name)
    elseif prize.kind == 'outfit' then
        return prize.more == 3 and tr('Full %s Outfit', prize.name) or tr('%s Outfit', prize.name)
    elseif prize.kind == 'mount' then
        return tr('%s Mount', prize.name)
    elseif prize.kind == 'wildcards' then
        return prize.amount == 1 and tr('1 Prey Wildcard') or tr('%d Prey Wildcards', prize.amount)
    elseif prize.kind == 'boost' then
        return tr('%d minutes of XP Boost', prize.amount)
    end
    return tr('Unknown prize')
end

-- the color of the frame tells the kind: the place in rarity_frames-34
local FRAMES = { wildcards = 1, boost = 2, item = 3, outfit = 4, mount = 4 }

-- fills a PassPlate; frame: the place in rarity_frames-34
function fillPlate(plate, look, frame, amount)
    showPassPicture(plate, look)
    plate:setImageClip({ x = frame * 34, y = 0, width = 34, height = 34 })
    plate.amount:setText(amount)
    plate.amount:setVisible(amount ~= '')
    -- without a number below, the picture goes to the middle
    for _, widget in ipairs({ plate.item, plate.image }) do
        local room = plate:getHeight() - widget:getHeight() - (amount ~= '' and 13 or 0)
        widget:setMarginTop(math.max(0, math.floor(room / 2)))
    end
end

function showPlate(plate, prize)
    fillPlate(plate, prizeLook(prize), FRAMES[prize.kind] or 0, prizeAmount(prize))
end

-- what is on a plate that was dealt with steps back, but not the mark over it
function fadePlate(plate, opacity)
    plate.creature:setOpacity(opacity)
    plate.item:setOpacity(opacity)
    plate.image:setOpacity(opacity)
    plate.amount:setOpacity(opacity)
end

local RIBBONS = { outfit = 'outfit', mount = 'Mount', wildcards = 'boost', boost = 'boost' }

-- the kind of what the shop sells
function wareRibbon(ware)
    local kind = RIBBONS[ware.kind] or ware.more > 0 and 'boost' or 'decoration'
    return TASKS .. 'backdrop_huntingtaskpoint_shop_' .. kind
end

-- with how many of them there are
function wareName(ware)
    return (ware.kind == 'item' and ware.amount > 1 and ware.amount .. 'x ' or '') .. prizeName(ware)
end

function prizeNote(prize)
    if prize.kind == 'item' then
        local what = prize.more > 0 and tr('%s charges, for your vocation.', comma_value(prize.more)) ..  '\n' or ''
        return what .. tr('It goes to your Store Inbox and cannot be traded.')
    elseif isGreatPrize(prize) then
        return prize.owned and tr('You already have it: you get an exercise weapon in its place.') or
            tr('This character keeps it for good.')
    elseif prize.kind == 'wildcards' then
        return tr('They go straight to your Prey window.')
    elseif prize.kind == 'boost' then
        return tr('It is added to the XP Boost of the Store and runs while you hunt.')
    end
    return ''
end

-- the same for what is sold in the shop, where who has a look cannot buy it
function wareNote(ware)
    if isGreatPrize(ware) then
        return ware.owned and tr('You already have it.') or tr('This character keeps it for good.')
    end
    return prizeNote(ware)
end

-- the small number at the corner of the plate
function prizeAmount(prize)
    if prize.kind == 'item' then
        local amount = prize.more > 0 and prize.more or prize.amount
        return amount > 1 and tostring(amount) or ''
    elseif prize.kind == 'wildcards' then
        return prize.amount > 1 and tostring(prize.amount) or ''
    elseif prize.kind == 'boost' then
        return prize.amount % 60 == 0 and prize.amount / 60 .. 'h' or prize.amount .. 'm'
    end
    return ''
end

function passTime(seconds)
    local days, hours = math.floor(seconds / 86400), math.floor(seconds / 3600) % 24
    if days > 0 then
        return days == 1 and tr('1 day and %d h', hours) or tr('%d days and %d h', days, hours)
    end
    return string.format('%d h %02d min', hours, math.floor(seconds / 60) % 60)
end
