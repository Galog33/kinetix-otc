-- the tab of the shop: what the points beyond the last level buy, of this season and of those that are over

PassShop = {}

local tab
local isPast = false
local shown -- { wares, isPast }: the cards are made again only for others
local cards = {}

local STAGE_TOP = 88 -- of the picture of the road: the road goes along the lower half of the stage

local function showCard(card, points)
    local ware = card.ware
    local isPoor = points < ware.price
    card.saved:setValue(ware.owned and 1 or math.min(points, ware.price), 0, ware.owned and 1 or math.max(ware.price, 1))
    card.saved:setFillSource('/images/bars/progressbar-' .. ((ware.owned or not isPoor) and 'green' or 'orange') .. '-large')
    card.saved.label:setText(ware.owned and tr('Collected') or not isPoor and tr('You have enough points') or
        tr('%s points to go', comma_value(ware.price - points)))
    card.price:setTooLowBalance(isPoor and not ware.owned)
    card.buy:setEnabled(not ware.owned and not isPoor)
    card.buy:setTooltip(ware.owned and tr('You already have it.') or
        isPoor and tr('You need %s more points.', comma_value(ware.price - points)) or '')
end

-- a look stands on the road itself; the rest is shown on its plate
local function showStage(card, place)
    local ware, stage = card.ware, card.stage
    local width, height = stage:getWidth() - 2, stage:getHeight() - 2
    stage.road:setImageSource((roadImages(ware.season > 0 and ware.season or PassState.state.season.number)))
    stage.road:setImageClip({ x = (place - 1) * 192 % (1280 - width), y = STAGE_TOP, width = width, height = height })
    card.ribbon:setImageSource(wareRibbon(ware))
    stage.check:setVisible(ware.owned)
    local isGreat = isGreatPrize(ware)
    stage.creature:setVisible(isGreat)
    stage.plate:setVisible(not isGreat)
    if isGreat then
        stage.creature:setOutfit(prizeLook(ware).outfit)
    else
        showPlate(stage.plate, ware)
    end
end

local function build(wares)
    cards = {}
    tab.list:destroyChildren()
    for place, ware in ipairs(wares) do
        if (ware.season > 0) == isPast then
            local card = g_ui.createWidget('PassWareCard', tab.list)
            card.ware = ware
            card:setText(wareName(ware))
            showStage(card, place)
            card.note:setText((isPast and tr('Of season %d.', ware.season) .. '\n' or '') .. wareNote(ware))
            card.price:setText(comma_value(ware.price))
            card.buy.onClick = function() confirmPurchase(place, ware) end
            cards[#cards + 1] = card
        end
    end
    tab.empty:setVisible(#cards == 0)
    tab.empty:setText(isPast and tr('The prizes of seasons that are over come back here.') or
        tr('This season sells nothing for points.'))
end

local function choose(past)
    isPast = past
    tab.now:setChecked(not past)
    tab.past:setChecked(past)
    PassShop.show(PassState.state, PassState.shop)
end

function PassShop.create(panel)
    tab = g_ui.createWidget('PassShopTab', panel)
    isPast, shown = false, nil
    tab.now:setChecked(true)
    tab.now.onClick = function() choose(false) end
    tab.past.onClick = function() choose(true) end
    return tab
end

function PassShop.show(state, wares)
    if not tab or not state or not state.season or not wares then
        return
    end
    tab.rule:setText(tr('After level %d, each point you earn is for this shop. What is left goes on to the next season.',
        state.road.levels))
    if not shown or shown.wares ~= wares or shown.isPast ~= isPast then
        shown = { wares = wares, isPast = isPast }
        build(wares)
    end
    for _, card in ipairs(cards) do
        showCard(card, state.purse and state.purse.points or 0)
    end
end

function PassShop.destroy()
    tab, shown = nil, nil
    cards = {}
end
