-- One character on sale, or who was, in a list

local SLOTS = 4
local BASE_HEIGHT = 84 -- without the lines under the picture
local LINE_HEIGHT = 16 -- with the space under it
local COIN_WIDTH = 15 -- with the space before it
local SOON = 3600 -- in seconds: the time left is in red
-- where each vocation is in its picture; the promoted ones look the same
local VOCATION_ICONS = { 2, 3, 1, 0, 2, 3, 1, 0, 4, 4 }

function bazaarItemName(id)
    local thing = g_things.getThingType(id, ThingCategoryItem)
    local name = thing and thing:getName() or ''
    return name ~= '' and name or tr('item %d', id)
end

function bazaarAmountOf(amount, id)
    return string.format('%sx %s', comma_value(amount), bazaarItemName(id))
end

-- source: a picture, or one of a row of them as { source, number, width, height }
function setBazaarIcon(widget, source)
    local image = widget.image
    if type(source) == 'table' then
        image:setImageAutoResize(false)
        image:setSize({ width = source[3], height = source[4] })
        image:setImageSource(source[1])
        image:setImageClip({ x = source[2] * source[3], y = 0, width = source[3], height = source[4] })
    else
        image:setImageSource(source or '')
    end
    widget:setVisible(source ~= nil)
end

-- 1500 as '1k': all of it is in the tooltip
local function shortAmount(amount)
    if amount >= 1000000 then
        return math.floor(amount / 1000000) .. 'kk'
    elseif amount >= 1000 then
        return math.floor(amount / 1000) .. 'k'
    end
    return amount > 1 and tostring(amount) or ''
end

local function itemTooltip(item)
    local lines = { bazaarAmountOf(item.amount, item.id) }
    if item.tier > 0 then
        lines[#lines + 1] = tr('Tier %d', item.tier)
    end
    local thing = g_things.getThingType(item.id, ThingCategoryItem)
    if thing and thing:isWrapable() then
        lines[#lines + 1] = tr('Decoration: can be put up in an own house.')
    end
    return table.concat(lines, '\n')
end

-- a BazaarDetailSlot, empty without an item
function fillBazaarSlot(slot, item)
    if item then
        slot.item:setItemId(item.id)
        -- piles look bigger with more in them
        slot.item:setItemCount(math.min(item.amount, 100))
        slot.count:setText(shortAmount(item.amount))
        ItemsDatabase.setTier(slot, item.tier)
        slot:setTooltip(itemTooltip(item))
    else
        slot.item:clearItem()
        slot.count:setText('')
        ItemsDatabase.setTier(slot, 0)
        slot:removeTooltip()
    end
end

local function moment(at)
    return at > 0 and os.date('%Y-%m-%d %H:%M', at) or ''
end

-- whether nobody can bid any more; one whose time is over is closed by the server within a minute
function isBazaarSaleOver(sale)
    return sale.state > BazaarState.Running or sale.state == BazaarState.Running and sale.endAt <= bazaarTime()
end

-- what the player has to do with it, and whether it is bad news
function bazaarOwnText(sale, isOver)
    local state, role = sale.state, sale.role
    if role == BazaarRole.None or state == BazaarState.Cancelled or state == BazaarState.Annulled then
        return nil
    elseif role == BazaarRole.Outbid then
        return tr('You were outbid. Your limit was %s.', comma_value(sale.limit)), true
    elseif role == BazaarRole.Seller then
        if state == BazaarState.Pending then
            return tr('Your auction begins with the next server save.')
        elseif state == BazaarState.AwaitingPayment then
            return tr('The buyer has to pay until %s.', moment(sale.paymentDueAt))
        end
        return not isOver and tr('You are selling this character.') or nil
    elseif state == BazaarState.AwaitingPayment then
        return tr('You won. It is paid as soon as you have enough Tibia Coins, until %s.', moment(sale.paymentDueAt)), true
    elseif isOver then
        return tr('You won this auction.')
    elseif sale.limit > 0 then
        return tr('You are winning this auction. Your limit is %s, with %s reserved.', comma_value(sale.limit),
            comma_value(sale.reserved))
    end
    return tr('You are winning this auction.')
end

function bazaarOwnIcon(sale, isBad)
    if sale.state == BazaarState.Pending or sale.state == BazaarState.AwaitingPayment then
        return '/images/icons/icon-cooldown-running'
    elseif isBad then
        return '/images/icons/icon-no'
    end
    return sale.role == BazaarRole.Seller and '/images/icons/icon-tibiacointransferable' or '/images/icons/icon-yes'
end

-- the two largest parts: '2d 5h', '3h 12min', '4min 10s'
function bazaarTimeLeft(seconds)
    if seconds <= 0 then
        return tr('Ended')
    end
    local days, hours = math.floor(seconds / 86400), math.floor(seconds / 3600) % 24
    local minutes = math.floor(seconds / 60) % 60
    if days > 0 then
        return string.format('%dd %dh', days, hours)
    elseif hours > 0 then
        return string.format('%dh %dmin', hours, minutes)
    elseif minutes > 0 then
        return string.format('%dmin %ds', minutes, seconds % 60)
    end
    return string.format('%ds', seconds)
end

-- what became of a sale that is over
function bazaarEnding(sale)
    if sale.state == BazaarState.Finished then
        return sale.hasBid and tr('Sold') or tr('Not sold')
    elseif sale.state == BazaarState.Cancelled or sale.state == BazaarState.Annulled then
        return tr('Cancelled')
    end
    return tr('Processing')
end

local function setFact(card, id, label, value, tooltip)
    local fact = card.facts[id]
    fact:setTooltip(tooltip or '')
    fact.label:setText(label .. ':')
    fact.value:setText(value)
end

local function setItems(card, items)
    for i = 1, SLOTS do
        fillBazaarSlot(card.items:getChildByIndex(i) or g_ui.createWidget('BazaarDetailSlot', card.items), items[i])
    end
end

-- what it is announced with besides the items: { category, text }
function bazaarArguments(sale)
    local lines = {}
    for _, item in ipairs(sale.storeItems) do
        lines[#lines + 1] = { CharacterTradeHighlightCategory.StoreItems, bazaarAmountOf(item.amount, item.id) }
    end
    for _, argument in ipairs(sale.arguments) do
        lines[#lines + 1] = { argument.category, modules.game_charactertrade.serverText(argument.text) }
    end
    return lines
end

function addBazaarArgument(list, line, widget)
    widget = widget or g_ui.createWidget('BazaarArgument', list)
    widget.icon:setImageClip({ x = line[1] * 10, y = 0, width = 10, height = 10 })
    widget.text:setText(line[2])
    return widget
end

-- how many there are
local function setArguments(card, sale)
    local lines = bazaarArguments(sale)
    local list = card.arguments
    for i = #lines + 1, list:getChildCount() do
        list:getChildByIndex(#lines + 1):destroy()
    end
    for i, line in ipairs(lines) do
        addBazaarArgument(list, line, list:getChildByIndex(i))
    end
    return #lines
end

function updateBazaarCardTime(card)
    if card.countsTo then
        local left = card.countsTo - bazaarTime()
        local isStarting = card.sale.state == BazaarState.Pending
        card.facts.status.value:setOn(not isStarting and left <= SOON)
        card.facts.status.value:setText(left <= 0 and isStarting and tr('Processing') or bazaarTimeLeft(left))
        if left <= 0 then
            card.bidButton:hide()
        end
    end
end

function bazaarOutfit(sale)
    return { type = sale.look, head = sale.head, body = sale.body, legs = sale.legs, feet = sale.feet, addons = sale.addons }
end

function updateBazaarCardStar(card)
    local isWatched = bazaarState.stars[card.sale.id] == true
    card.star:setOn(isWatched)
    card.star:setTooltip(isWatched and tr('Stop watching this auction.') or tr('Watch this auction.'))
    -- one that is over can only be taken from the list
    card.star:setVisible(bazaarState.hasStars and (isWatched or not card.isOver))
end

function fillBazaarCard(card, sale)
    local isOver, isPending = isBazaarSaleOver(sale), sale.state == BazaarState.Pending
    local isSeller = sale.role == BazaarRole.Seller
    card.sale, card.isOver = sale, isOver
    card.countsTo = not isOver and (isPending and sale.startAt or sale.endAt) or nil
    -- who was sold may have changed since then, and plays with another account
    card.detailsButton:setVisible(sale.state == BazaarState.Running or sale.state == BazaarState.AwaitingPayment)
    card.detailsButton.onClick = function() openBazaarDetails(sale) end
    card.bidButton:setVisible(mayBidInBazaar() and not isSeller and not isOver and not isPending)
    card.bidButton.onClick = function() bidInBazaar(sale) end
    card.withdrawButton:setVisible(isSeller and not isOver and not sale.hasBid)
    card.withdrawButton.onClick = function() withdrawFromBazaar(sale) end
    card.star.onClick = function() watchInBazaar(sale.id) end
    updateBazaarCardStar(card)
    card.picture.outfit:setOutfit(bazaarOutfit(sale))
    card.name:setText(sale.name)
    local vocation, icon = tr(VocationNames[sale.vocation] or 'None'), VOCATION_ICONS[sale.vocation]
    card.details:setText(string.format('%s %d | %s', tr('Level'), sale.level, vocation))
    card.details:setMarginLeft(icon and 24 or 11)
    card.vocation:setVisible(icon ~= nil)
    card.vocation:setTooltip(vocation)
    if icon then
        card.vocation:setImageClip({ x = icon * 9, y = 0, width = 9, height = 9 })
    end
    card.sex:setOn(sale.sex == 1)
    card.sex:setTooltip(sale.sex == 1 and tr('Male') or tr('Female'))
    setItems(card, sale.items)

    setFact(card, 'start', isPending and tr('Starts') or tr('Started'), moment(sale.startAt))
    setFact(card, 'finish', tr('End'), moment(sale.endAt))
    setFact(card, 'status', isOver and tr('Status') or isPending and tr('Starts In') or tr('Time Left'),
        isOver and bazaarEnding(sale) or '', card.countsTo and moment(card.countsTo) or nil)
    card.facts.status.value:setOn(isOver and (sale.state == BazaarState.Cancelled or sale.state == BazaarState.Annulled))
    card.facts.status.value:setChecked(sale.state == BazaarState.Finished and sale.hasBid)
    updateBazaarCardTime(card)
    local isWon = isOver and sale.hasBid and sale.state ~= BazaarState.Cancelled and sale.state ~= BazaarState.Annulled
    setFact(card, 'price', not sale.hasBid and tr('Minimum Bid') or isWon and tr('Winning Bid') or tr('Current Bid'),
        comma_value(sale.price), not sale.hasBid and tr('Nobody has bid yet: this is the lowest bid.') or
            not isOver and tr('What the highest bidder pays if nobody bids more.') or nil)
    card.facts.price.value:setMarginRight(COIN_WIDTH)

    local own, isBad = bazaarOwnText(sale, isOver)
    setBazaarIcon(card.ownIcon, own and bazaarOwnIcon(sale, isBad))
    card.own:setText(own or '')
    card.own:setOn(isBad == true)
    card.own:setVisible(own ~= nil)
    local count = setArguments(card, sale)
    local rows = math.ceil(count / 2)
    card.arguments:setVisible(rows > 0)
    card.arguments:setHeight(math.max(1, rows * LINE_HEIGHT))
    local lines = rows + (own and 1 or 0)
    card.line:setVisible(lines > 0)
    card:setHeight(BASE_HEIGHT + (lines > 0 and lines * LINE_HEIGHT + 12 or 0))
end
