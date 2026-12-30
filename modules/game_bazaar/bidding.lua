-- What the player does with an auction: a bid, giving up an own one, and the star. The server checks all of it again.

local COIN_WIDTH = 15 -- with the space before it

local dialogs = {}
local watching = {} -- stars that the server did not answer about yet

-- why it was not done; the ones with a number tell it
local PROBLEMS = {
    ['no-answer'] = 'The server did not answer. Look at your bids and auctions before you try again.',
    disabled = 'Bids are not accepted in the game at the moment.',
    unknown = 'This auction does not exist any more.',
    closed = 'This auction is over.',
    own = 'You cannot bid for your own character.',
    frozen = 'Your account is frozen while our team looks into it.',
    ['too-low'] = 'The lowest bid is %s Tibia Coins.',
    ['too-high'] = 'The highest bid is %s Tibia Coins.',
    ['too-few-coins'] = 'You need %s transferable Tibia Coins to be reserved for this bid.',
    ['too-late'] = 'This auction cannot be cancelled any more: somebody has already bid or it is over.',
    ['too-many'] = 'You cannot watch more than %s auctions.',
    later = 'The Char Bazaar does not answer. Try again in a moment.',
}
local WATCH_PROBLEMS = { unavailable = 'Watching auctions is not available on this game world.' }

local function track(dialog)
    dialogs[#dialogs + 1] = dialog
    return dialog
end

function closeBazaarDialogs()
    for _, dialog in ipairs(dialogs) do
        if not dialog:isDestroyed() then
            dialog:destroy()
        end
    end
    dialogs = {}
end

function forgetBazaarStars()
    watching = {}
end

local function tell(title, text)
    track(displayInfoBox(title, text))
end

local function tellProblem(title, key, number)
    local text = PROBLEMS[key] or PROBLEMS.later
    tell(title, text:find('%s', 1, true) and tr(text, comma_value(number)) or tr(text))
end

local function confirm(title, text, onYes)
    local box
    local function close()
        if box then
            box:destroy()
            box = nil
        end
    end
    local function yes()
        close()
        onYes()
    end
    box = track(displayGeneralBox(title, text, {
        { text = tr('Yes'), callback = yes },
        { text = tr('No'), callback = close },
    }, yes, close))
end

local function act(verb, kind, fields, onAnswer, onProblem)
    askBazaar({
        verb = verb, kind = kind, isAction = true,
        getText = function() return WindowText.request(verb, unpack(fields)) end,
        show = function(_, answer) onAnswer(answer) end,
        fail = function(_, key, number) onProblem(key, number) end,
    })
end

-- the auction as it is now; onSale hears nothing if it is gone
function askBazaarSale(id, onSale, onProblem)
    act('auction', nil, { id }, function(answer)
        if answer.entries[1] then
            onSale(answer.entries[1])
        end
    end, onProblem or function() end)
end

-- the least that may be bid: who leads only raises the own limit
function bazaarLowestBid(sale)
    if sale.role == BazaarRole.Leader then
        return sale.limit + 1
    end
    return sale.hasBid and sale.price + 1 or sale.price
end

local function transferableCoins()
    local player = g_game.getLocalPlayer()
    return player and player:getResourceBalance(ResourceTypes.COIN_TRANSFERRABLE) or 0
end

-- what is reserved now for a limit, and why it cannot be bid
function checkBazaarBid(sale, limit)
    local lowest, highest = bazaarLowestBid(sale), bazaarState.rules.highestBid
    -- what an earlier bid for the same character keeps counts
    local reserve = math.max(0, bazaarReserve(limit) - sale.reserved)
    if limit < lowest then
        return reserve, 'too-low', lowest
    elseif limit > highest then
        return reserve, 'too-high', highest
    elseif reserve > transferableCoins() then
        return reserve, 'too-few-coins', reserve
    end
    return reserve
end

local function sendBid(sale, limit)
    act('bid', 'placed', { sale.id, limit }, function(placed)
        if placed.leads then
            tell(tr('Bid'), tr('You are winning the auction of %s. The current bid is %s Tibia Coins and your limit is %s.',
                sale.name, comma_value(placed.price), comma_value(limit)))
        else
            tell(tr('Bid'), tr('Somebody else is willing to pay as much or more for %s. The current bid is %s Tibia Coins.',
                sale.name, comma_value(placed.price)))
        end
        refreshBazaarSale(sale.id)
    end, function(key, number)
        tellProblem(tr('Bid'), key, number)
        refreshBazaarSale(sale.id)
    end)
end

local function openBidDialog(sale)
    closeBazaarDialogs()
    local dialog = track(g_ui.createWidget('BazaarBidDialog', rootWidget))
    local facts = dialog.facts
    dialog.picture.outfit:setOutfit(bazaarOutfit(sale))
    local function fact(id, label, value)
        facts[id].label:setText(label .. ':')
        facts[id].value:setText(value)
        if facts[id].coin then
            facts[id].value:setMarginRight(COIN_WIDTH)
        end
    end
    fact('name', tr('Character'), sale.name)
    fact('left', tr('Time Left'), bazaarTimeLeft(sale.endAt - bazaarTime()))
    fact('price', sale.hasBid and tr('Current Bid') or tr('Minimum Bid'), comma_value(sale.price))
    fact('own', tr('Your Limit'), sale.limit > 0 and comma_value(sale.limit) or '-')
    facts.own.coin:setVisible(sale.limit > 0)
    facts.own.value:setMarginRight(sale.limit > 0 and COIN_WIDTH or 0)
    facts.reserve:setTooltip(tr('A part of your limit, kept aside until you are outbid or pay.'))
    facts.left.value:setOn(sale.endAt - bazaarTime() <= 3600)

    local field = dialog.limit
    local function check()
        local limit = tonumber(field:getText()) or 0
        local reserve, key, number = checkBazaarBid(sale, limit)
        fact('reserve', tr('Reserved Now'), comma_value(reserve))
        dialog.problem:setText(key and tr(PROBLEMS[key], comma_value(number)) or '')
        dialog.okButton:setEnabled(key == nil)
        return key == nil and limit, reserve
    end
    local function ok()
        local limit, reserve = check()
        if not limit then
            return
        end
        dialog:destroy()
        confirm(tr('Confirm Bid'), tr('Do you want to bid up to %s Tibia Coins for %s?', comma_value(limit), sale.name) .. '\n' ..
            tr('%s Tibia Coins are reserved now.', comma_value(reserve)) .. '\n\n' .. tr('Bids cannot be cancelled.'),
            function() sendBid(sale, limit) end)
    end
    field:setValidCharacters('0123456789')
    field:setMaxLength(9)
    field.onTextChange = check
    field:setText(tostring(bazaarLowestBid(sale)))
    check()
    dialog.okButton.onClick = ok
    dialog.onEnter = ok
    dialog.onEscape = function() dialog:destroy() end
    dialog.cancelButton.onClick = dialog.onEscape
    dialog:raise()
    dialog:focus()
    field:focus()
end

-- from the button of a card, which may be older than the last bid and does not know the own limit
function bidInBazaar(sale)
    askBazaarSale(sale.id, function(latest)
        if not isBazaarWindowOpen() then
            return
        end
        if latest.state ~= BazaarState.Running or latest.endAt <= bazaarTime() then
            tellProblem(tr('Bid'), 'closed')
            refreshBazaarSale(sale.id)
        elseif latest.role == BazaarRole.Seller then
            tellProblem(tr('Bid'), 'own')
        else
            openBidDialog(latest)
        end
    end, function(key, number) tellProblem(tr('Bid'), key, number) end)
end

function withdrawFromBazaar(sale)
    local title = tr('Cancel Auction')
    local text = tr('Do you want to cancel the auction of %s?', sale.name) .. '\n' ..
        (sale.state == BazaarState.Pending and tr('The fee is returned, as the auction has not begun yet.') or
            tr('The fee is not returned, as the auction has already begun.'))
    confirm(title, text, function()
        act('withdraw', 'withdrawn', { sale.id }, function(answer)
            local done = tr('The auction of %s was cancelled.', sale.name)
            if answer.returned > 0 then
                done = done .. ' ' .. tr('%s Tibia Coins were returned.', comma_value(answer.returned))
            end
            tell(title, done)
            refreshBazaarSale(sale.id)
        end, function(key, number)
            tellProblem(title, key, number)
            refreshBazaarSale(sale.id)
        end)
    end)
end

function watchInBazaar(id)
    if watching[id] then
        return
    end
    watching[id] = true
    act('watch', 'star', { id, not bazaarState.stars[id] }, function()
        watching[id] = nil
        updateBazaarStars()
    end, function(key, number)
        watching[id] = nil
        if WATCH_PROBLEMS[key] then
            tell(tr('Watched'), tr(WATCH_PROBLEMS[key]))
        else
            tellProblem(tr('Watched'), key, number)
        end
    end)
end

function askBazaarStars()
    act('stars', nil, {}, function() updateBazaarStars() end, function() end)
end
