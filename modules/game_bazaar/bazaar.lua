-- What the client knows about characters on sale. The window (window.lua) comes on top of this.

bazaarState = {}

local clockOffset = 0

local function reset()
    bazaarState = { rules = nil, stars = {}, hasStars = false, answers = {} }
    clockOffset = 0
end

reset()

-- whether the server has the window at all
function isBazaarEnabled()
    return bazaarState.rules ~= nil and bazaarState.rules.enabled
end

function mayBidInBazaar()
    return isBazaarEnabled() and bazaarState.rules.bids
end

-- the time of the server, for how long a sale still goes on
function bazaarTime()
    return os.time() + clockOffset
end

-- what a bid keeps aside until it is outbid or the sale ends
function bazaarReserve(limit)
    local rules = bazaarState.rules
    if not rules then
        return 0
    end
    return math.max(math.ceil(limit * rules.reservePercent / 100), rules.leastReserve)
end

function onBazaarAnswer(protocol, opcode, buffer)
    local kind, answer = parseBazaarAnswer(buffer)
    if not kind then
        return
    end
    if kind == 'rules' then
        bazaarState.rules = answer
    elseif kind == 'stars' then
        bazaarState.stars, bazaarState.hasStars = answer, true
    elseif kind == 'star' then
        bazaarState.stars[answer.id] = answer.watched or nil
    end
    if answer.now then
        clockOffset = answer.now - os.time()
    end
    bazaarState.answers[kind] = answer
    if kind == 'rules' then
        onBazaarRules()
    else
        onBazaarNews(kind, answer)
    end
end

-- another server may decide otherwise
function onGameEnd()
    destroyBazaarWindow()
    reset()
end

function init()
    g_ui.importStyle('styles')
    ProtocolGame.registerExtendedOpcode(BazaarOpcode, onBazaarAnswer)
    connect(g_game, { onGameEnd = onGameEnd })
end

function terminate()
    disconnect(g_game, { onGameEnd = onGameEnd })
    ProtocolGame.unregisterExtendedOpcode(BazaarOpcode)
    destroyBazaarWindow()
    reset()
end
