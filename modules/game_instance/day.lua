-- What the character has left of the day for copies of hunts: the window of the sidebar, which works anywhere, and the
-- one that confirms a purchase. The server tells it all in "day" and goes on being who decides.

InstanceDay = {}

local HOURS, EXPERIENCE = 1, 2
local FEW = 1800 -- seconds from which the time blinks
local HEIGHT = { full = 196, compact = 80 }
local COLORS = { text = '#c0c0c0', orange = '#ff9854', yellow = '#ffff00', red = '#ff5a5a', dim = '#707070', white = '#f7f7f7' }

local GOODS = {
    [HOURS] = {
        verb = 'hours',
        image = '/game_instance/images/hours',
        title = 'Restore Instance Hours',
        note = 'The loss of experience comes back in the second half of the hours. To remove it you have to buy it again.'
    },
    [EXPERIENCE] = {
        verb = 'experience',
        image = '/game_rewardwall/images/icon-reward-xp-boost',
        title = 'Remove the Loss of Experience',
        note = 'It ends when the hours are over or are restored.'
    }
}

local send -- to the server
local button, window, purchase, more
local compact = false
local hunts = {} -- { { name, position, lootLoss }, ... }
local day -- { left, whole, loss, lootLoss, isWorse, blessings, needed, goods = { { bought, prices, isSold }, ... } }
local place -- 'edge' or 'inside' of a hunt, or nil
local asked -- event of a question to the server

-- ---------------------------------------------------------------- what is known

local function bits(value)
    local amount = 0
    while value > 0 do
        amount = amount + value % 2
        value = math.floor(value / 2)
    end
    return amount
end

-- how many of the needed blessings it has, and how many are needed
function InstanceDay.blessings()
    if not day then
        return 0, 0
    end
    return math.min(bits(day.blessings), day.needed), day.needed
end

-- the numbers of the blessings to show, from 1: first the ones it has, then those to get
function InstanceDay.blessingList()
    local owned, missing = {}, {}
    for at = 1, 7 do
        table.insert(math.floor(day.blessings / 2 ^ (at - 1)) % 2 == 1 and owned or missing, at)
    end
    local list = {}
    for at = 1, day.needed do
        local own = owned[at]
        list[at] = { number = own or missing[at - #owned], isOwned = own ~= nil }
    end
    return list
end

function InstanceDay.isKnown()
    return day ~= nil
end

-- what the next purchase of today costs, or nothing
local function priceOf(good)
    local offer = day and day.goods[good]
    local player = g_game.getLocalPlayer()
    local rate = offer and offer.isSold and offer.prices[offer.bought + 1]
    return rate and player and rate * player:getLevel() or nil
end
InstanceDay.priceOf = priceOf

local function gold()
    local player = g_game.getLocalPlayer()
    return player and player:getResourceBalance(ResourceTypes.BANK_BALANCE) + player:getResourceBalance(ResourceTypes.GOLD_EQUIPPED) or 0
end

local function spell(seconds)
    if seconds >= 3600 then
        return string.format('%dh %02dm %02ds', math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
    end
    return string.format('%dm %02ds', math.floor(seconds / 60), seconds % 60)
end

local function roundly(seconds)
    if seconds < 60 then
        return string.format('%ds', seconds)
    end
    local hours, minutes = math.floor(seconds / 3600), math.floor(seconds / 60) % 60
    if minutes == 0 then
        return string.format('%dh', hours)
    end
    return hours > 0 and string.format('%dh %dmin', hours, minutes) or string.format('%dmin', minutes)
end

-- ---------------------------------------------------------------- the purchase

local function closePurchase()
    if purchase then
        purchase.window:destroy()
        purchase = nil
    end
end
InstanceDay.closePurchase = closePurchase

local function drawPurchase()
    if not purchase then
        return
    end
    local ui, good = purchase.window, GOODS[purchase.good]
    local offer, price = day.goods[purchase.good], priceOf(purchase.good)
    if not price then
        return closePurchase()
    end
    purchase.price = price
    ui.picture.image:setImageSource(good.image)
    ui.name:setText(tr(good.title))
    if purchase.good == HOURS then
        ui.gain:setText(tr('Hours you get back'))
        ui.gained:setText(roundly(day.whole - day.left))
    else
        ui.gain:setText(tr('Duration'))
        ui.gained:setText(roundly(day.left))
    end

    ui.prices:destroyChildren()
    local level = g_game.getLocalPlayer():getLevel()
    for at, rate in ipairs(offer.prices) do
        local line = g_ui.createWidget('InstancePriceLine', ui.prices)
        local isNow = at == offer.bought + 1
        line.turn:setText(at <= 2 and tr(at == 1 and '1st of the day' or '2nd of the day') or tr('%dth of the day', at))
        line.price:setText(comma_value(rate * level))
        line.turn:setColor(isNow and COLORS.text or COLORS.dim)
        line.price:setColor(isNow and COLORS.white or COLORS.dim)
        line.coin:setOpacity(isNow and 1 or 0.4)
        if at <= offer.bought then
            line:setTooltip(tr('Already bought today.'))
        end
    end
    ui.note:setText(tr(good.note))
    -- the frame around, the picture or the lines beside it, the note and the buttons
    ui:setHeight(45 + math.max(86, 43 + 18 * #offer.prices) + 2 + 8 + ui.note:getHeight() + 8 + 2 + 10 + 20)

    local missing = price - gold()
    ui.buy:setEnabled(missing <= 0)
    if missing > 0 then
        ui.buy:setTooltip(tr('You need %s more gold.', comma_value(missing)))
    else
        ui.buy:removeTooltip()
    end
end

local function confirmPurchase()
    -- the price goes along: the server refuses if it changed meanwhile
    if purchase and purchase.window.buy:isEnabled() then
        send(GOODS[purchase.good].verb, purchase.price)
        closePurchase()
    end
end

function InstanceDay.buy(good)
    closePurchase()
    if not priceOf(good) then
        return
    end
    purchase = { good = good, window = g_ui.createWidget('InstancePurchase', rootWidget) }
    purchase.window.onEnter = confirmPurchase
    purchase.window.onEscape = closePurchase
    purchase.window.buy.onClick = confirmPurchase
    purchase.window.cancel.onClick = closePurchase
    drawPurchase()
    -- the balance may be old
    InstanceDay.ask()
end

-- ---------------------------------------------------------------- the window

local function setTip(widget, text)
    if text then
        widget:setTooltip(text)
    else
        widget:removeTooltip()
    end
end

local function drawRestore(row, good, nothing)
    local price = priceOf(good)
    row.button:setEnabled(price ~= nil)
    row.button:setIcon('/game_instance/images/arrow' .. (price and '' or '-off'))
    row.button:setTooltip(price and tr('Costs %s gold.', comma_value(price)) or tr(nothing))
end

local function drawTime()
    local body = window.contentsPanel
    local color = COLORS.text
    if day.left <= 0 then
        color = COLORS.red
    elseif day.left < FEW and (place ~= 'inside' or day.left % 2 == 0) then
        color = COLORS.yellow
    end
    body.time.value:setText(spell(day.left))
    body.time.value:setColor(color)

    -- the first half of the time is on the right: the bars empty from there to the left
    local half = math.max(day.whole / 2, 1)
    body.full.last:setValue(math.min(day.left, half), 0, half)
    body.full.first:setValue(math.max(day.left - half, 0), 0, half)
end

local function draw()
    if not window or not day then
        return
    end
    local body = window.contentsPanel
    local owned, needed = InstanceDay.blessings()
    local text, color = tr('Outside'), COLORS.text
    if place == 'inside' then
        text = tr('In use')
    elseif day.left <= 0 then
        text, color = tr('No hours left'), COLORS.red
    elseif owned < needed then
        text, color = tr('%d of %d blessings', owned, needed), COLORS.orange
    end
    body.situation.value:setText(text)
    body.situation.value:setColor(color)
    setTip(body.situation, owned < needed and tr('You need %d blessings to enter an instance.', needed) or nil)
    drawTime()

    local isFree = day.goods[EXPERIENCE].bought > 0 and not day.isWorse and day.left <= day.whole / 2
    local hasLoss = day.loss > 0 and not isFree
    local last = body.full.last
    last.experience:setVisible(hasLoss)
    last.divider:setVisible(hasLoss)
    last.loot:setMarginLeft(hasLoss and -12 or 0)
    last:setTooltip(isFree and tr('Second half of the hours: less loot. The loss of experience was removed.') or
        tr('Second half of the hours: less loot and %d%% less experience.', day.loss))
    body.full.first:setTooltip(tr('First half of the hours: less loot.'))
    drawRestore(body.full.hours, HOURS, 'Nothing to buy now: no time was spent, or it was already bought as often as a day allows.')
    drawRestore(body.full.experience, EXPERIENCE,
        'Nothing to buy now: the experience is not reduced, or it was already bought as often as a day allows.')

    body.gain.loot:setText(string.format('-%d%%', InstanceDay.lootLoss or day.lootLoss))
    body.gain.experience:setText(day.isWorse and string.format('-%d%%', day.loss) or '0%')
    body.gain.experienceIcon:setOpacity(day.isWorse and 1 or 0.5)
    body.gain.experience:setColor(day.isWorse and COLORS.text or COLORS.dim)
end

local function applyView()
    local body = window.contentsPanel
    body.full:setVisible(not compact)
    body.gain:setVisible(compact)
    window.maximizedHeight = HEIGHT[compact and 'compact' or 'full']
    if not window:isOn() then
        window:setHeight(window.maximizedHeight)
    end
end

function setCompact(isCompact)
    compact = isCompact
    window:setSettings({ compact = compact })
    applyView()
end

local function showMenu(position)
    local menu = g_ui.createWidget('PopupMenu')
    menu:setGameMenu(true)
    menu:addCheckBox(tr('Compact view'), compact, function()
        setCompact(not compact)
        menu:destroy()
    end)
    menu:display(position)
end

function onMiniWindowOpen()
    if button then
        button:setOn(true)
        InstanceDay.ask()
    end
end

function onMiniWindowClose()
    if button then
        button:setOn(false)
    end
end

function toggleWindow()
    if not window or not button then
        return
    end
    if button:isOn() then
        return window:close()
    end
    if not window:getParent() then
        local panel = modules.game_interface.findContentPanelAvailable(window, window:getMinimumHeight())
        if not panel then
            return
        end
        panel:addChild(window)
    end
    window:open()
end

-- ---------------------------------------------------------------- the hunts

local function showPlace(position)
    closeMore()
    if modules.game_cyclopedia.openPage('map') then
        modules.game_cyclopedia.Cyclopedia.focusMap(position)
    end
end

-- the hunt closest to the player
function showOnMap()
    local player = g_game.getLocalPlayer()
    local here = player and player:getPosition()
    local best, least
    for _, hunt in ipairs(here and hunts or {}) do
        local away = math.max(math.abs(hunt.position.x - here.x), math.abs(hunt.position.y - here.y))
        if not least or away < least then
            best, least = hunt, away
        end
    end
    if best then
        showPlace(best.position)
    end
end

function closeMore()
    if more then
        more:destroy()
        more = nil
    end
end

function showMore()
    closeMore()
    if not day then
        return
    end
    more = g_ui.createWidget('InstanceMore', rootWidget)
    local _, needed = InstanceDay.blessings()
    more.rules:setText(table.concat({
        tr('An instance is a copy of the hunt that is only yours or of your party. Enter it at the edge of the hunt.'),
        tr('You have %s for it each day.', roundly(day.whole)) .. (needed > 0 and ' ' ..
            tr('You need %d blessings.', needed) or ''),
        tr('Monsters give less loot, and %d%% less experience in the second half of the hours.', day.loss)
    }, '\n\n'))
    for _, hunt in ipairs(hunts) do
        local line = g_ui.createWidget('InstanceHuntLine', more.hunts)
        line.name:setText(hunt.name)
        line:setTooltip(tr('Loot -%d%%', hunt.lootLoss))
        line.map.onClick = function() showPlace(hunt.position) end
    end
end

function InstanceDay.readHunts(fields)
    hunts = {}
    for at = 2, #fields do
        local x, y, z, loss, name = fields[at]:match('^(%d+),(%d+),(%d+),(%d+),(.*)$')
        if x then
            hunts[#hunts + 1] = { name = name, position = { x = tonumber(x), y = tonumber(y), z = tonumber(z) }, lootLoss = tonumber(loss) }
        end
    end
    table.sort(hunts, function(one, other) return one.name < other.name end)
end

-- the button is there once a server that has instances says so
local function start()
    if button then
        return
    end
    button = modules.game_mainpanel.addToggleButton('instanceButton', tr('Instances'),
        '/game_instance/images/button-instance', toggleWindow)
    window:setupOnStart()
    compact = window:getSettings('compact') == true
    applyView()
    button:setOn(window:isExplicitlyVisible())
end

-- ---------------------------------------------------------------- messages

-- what changed far from a hunt, as the blessings and the gold, is only told to who asks
function InstanceDay.ask()
    if not asked then
        asked = scheduleEvent(function()
            asked = nil
            send('day')
        end, 350)
    end
end

function InstanceDay.read(fields)
    local number = function(at) return tonumber(fields[at]) or 0 end
    local function offer(at)
        local prices = {}
        for price in (fields[at + 1] or ''):gmatch('%d+') do
            prices[#prices + 1] = tonumber(price)
        end
        return { bought = number(at), prices = prices, isSold = fields[at + 2] == '1' }
    end
    day = {
        left = number(2),
        whole = number(3),
        loss = number(4),
        lootLoss = number(5),
        isWorse = fields[6] == '1',
        blessings = number(7),
        needed = math.min(number(8), 7),
        goods = { offer(9), offer(12) }
    }
    start()
    draw()
    drawPurchase()
    if #hunts == 0 then
        InstanceDay.ask()
    end
end

-- lootLoss: of the hunt where it is
function InstanceDay.setPlace(now, lootLoss)
    if place ~= now or InstanceDay.lootLoss ~= lootLoss then
        place, InstanceDay.lootLoss = now, lootLoss
        draw()
    end
end

function InstanceDay.tick()
    if day and place == 'inside' and day.left > 0 then
        day.left = day.left - 1
        drawTime()
        if day.left == 0 then
            draw()
        end
    end
end

-- ---------------------------------------------------------------- lifecycle

local function onBlessingsChange()
    if day then
        InstanceDay.ask()
    end
end

local function onLevelChange()
    draw()
    drawPurchase()
end

local function onBalance()
    drawPurchase()
end

function buyHours()
    InstanceDay.buy(HOURS)
end

function buyExperience()
    InstanceDay.buy(EXPERIENCE)
end

function InstanceDay.init(sender)
    send = sender
    window = g_ui.createWidget('InstanceWindow')
    window:setTranslatedCaption('Instances')
    window:disableResize()
    local body = window.contentsPanel
    body.situation.name:setText(tr('Situation'))
    body.time.name:setText(tr('Time'))
    body.gain.name:setText(tr('Gain'))
    for row, look in pairs({
        [body.full.hours] = { 'Hours', '/images/icons/icon-cooldown-finished', buyHours },
        [body.full.experience] = { 'Experience', '/images/game/prey/official/prey-bonus-improved-xp-small', buyExperience }
    }) do
        row.name:setText(tr(look[1]))
        row.icon:setImageSource(look[2])
        row.icon:setImageAutoResize(true)
        row.button.onClick = look[3]
    end
    window:getChildById('contextMenuButton').onClick = function(_, position)
        showMenu(position or g_window.getMousePosition())
        return true
    end
    window:setup()
    window:close(true)
    connect(LocalPlayer, { onBlessingsChange = onBlessingsChange, onLevelChange = onLevelChange })
    connect(g_game, { onResourcesBalanceChange = onBalance })
    if g_game.isOnline() then
        InstanceDay.ask() -- loaded again, as when the language changes
    end
end

function InstanceDay.forget()
    day, place = nil, nil
    if asked then
        removeEvent(asked)
        asked = nil
    end
    hunts = {}
    closePurchase()
    closeMore()
    if button then
        button:destroy()
        button = nil
    end
    if window then
        window:setParent(nil, true)
    end
end

function InstanceDay.terminate()
    disconnect(LocalPlayer, { onBlessingsChange = onBlessingsChange, onLevelChange = onLevelChange })
    disconnect(g_game, { onResourcesBalanceChange = onBalance })
    InstanceDay.forget()
    if window then
        window:destroy()
        window = nil
    end
end
