-- Battle pass, an extension of our server (extended opcode 236). What is known of it and its button; the window
-- (window.lua) comes on top of this.

PassState = {}

local button
local pendingAll -- how many chests were just opened at once

local function reset()
    PassState = { enabled = false, waiting = 0, state = nil, prizes = nil, shop = nil }
    pendingAll = nil
end

reset()

function updatePassButton()
    if not PassState.enabled then
        if button then
            button:destroy()
            button = nil
        end
        return
    end
    if not button then
        button = modules.game_mainpanel.addToggleButton('battlePassButton', tr('Battle Pass'),
            '/game_battlepass/images/button-battlepass', toggle)
    end
    local waiting = PassState.waiting
    -- the golden frame that every button has for something to see
    button.highlight:setVisible(waiting > 0)
    button:setTooltip(tr('Battle Pass') .. (waiting == 1 and '\n' .. tr('A chest is waiting for you.') or
        waiting > 1 and '\n' .. tr('%d chests are waiting for you.', waiting) or ''))
    button:setOn(isPassWindowOpen())
end

local handlers = {}

function handlers.notice(answer)
    PassState.enabled, PassState.waiting = answer.enabled, answer.waiting
    if not answer.enabled then
        destroyPassWindow()
        PassState.state, PassState.prizes, PassState.shop = nil, nil, nil
    end
    updatePassButton()
    -- a mission was finished or the premium pass was bought while it was looked at
    if answer.enabled and isPassWindowOpen() then
        askPass('look')
    end
end

function handlers.prizes(answer)
    PassState.prizes = answer
end

-- it comes after the state, and again after each purchase
function handlers.shop(answer)
    PassState.shop = answer
    showPass()
end

function handlers.state(answer)
    local before = PassState.state
    PassState.state = answer
    -- the prizes of another season are others
    if before and before.season and answer.season and before.season.number ~= answer.season.number then
        askPass('open')
    end
    showPass()
    if pendingAll and answer.season and PassState.prizes then
        local left = countReadyChests(answer, PassState.prizes)
        tellPass(left > 0 and tr('%d chests opened. Make room for the other %d.', pendingAll, left) or
            tr('%d chests opened.', pendingAll), left == 0)
    end
    pendingAll = nil
end

function handlers.done(answer)
    if answer.verb == 'collect' then
        tellPass(tr('You opened the chest of level %d.', answer.first), true)
    elseif answer.verb == 'collect-all' then
        pendingAll = answer.first
    elseif answer.verb == 'exchange' then
        tellPass(tr('You have another mission.'), true)
    elseif answer.verb == 'buy' then
        tellPass(tr('It is yours.'), true)
    end
end

function handlers.problem(answer)
    -- what the window asks by itself is asked again soon
    if answer.verb ~= 'look' then
        tellPass(trServer(answer.text), false)
    end
end

function onPassAnswer(protocol, opcode, buffer)
    local kind, answer = parsePassAnswer(buffer)
    if kind then
        handlers[kind](answer)
    end
end

function onGameEnd()
    destroyPassWindow()
    reset()
    updatePassButton()
end

function init()
    g_ui.importStyle('styles')
    ProtocolGame.registerExtendedOpcode(PassOpcode, onPassAnswer)
    connect(g_game, { onGameEnd = onGameEnd })
end

function terminate()
    disconnect(g_game, { onGameEnd = onGameEnd })
    ProtocolGame.unregisterExtendedOpcode(PassOpcode)
    onGameEnd()
end
