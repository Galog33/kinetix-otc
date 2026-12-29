-- Runs the bot: a clock that asks each rule what to do and lets the queue send it. It only runs turned on and in game,
-- and always starts turned off: the player turns it on in every session.
BotEngine = { rules = {}, running = false }

BotEngine.INTERVAL = 100

local queue = BotQueue.new(function() return g_clock.millis() end)
local tickEvent

function BotEngine.getQueue()
    return queue
end

function BotEngine.isRunning()
    return BotEngine.running
end

-- rule(queue): looks at the game and pushes what it wants into the queue
function BotEngine.addRule(rule)
    table.insert(BotEngine.rules, rule)
end

-- what was sent last, for the window and the status panel
function BotEngine.setLastAction(text)
    BotEngine.lastAction = text
end

local function changed()
    if BotEngine.onChange then
        BotEngine.onChange()
    end
end

function BotEngine.tick()
    if not BotEngine.running then
        return
    end
    local ok, message = pcall(function()
        for _, rule in ipairs(BotEngine.rules) do
            rule(queue)
        end
        queue:process()
    end)
    if not ok then
        g_logger.error('[BOT] ' .. tostring(message))
        BotEngine.stop('error')
    end
end

function BotEngine.start()
    if BotEngine.running or not g_game.isOnline() then
        return false
    end
    queue:clear()
    BotEngine.running = true
    BotEngine.stopReason = nil
    BotEngine.lastAction = nil
    tickEvent = cycleEvent(BotEngine.tick, BotEngine.INTERVAL)
    changed()
    return true
end

-- reason: 'player', 'death', 'logout', 'scripts' or 'error' (texts in botwindow.lua)
function BotEngine.stop(reason)
    if not BotEngine.running then
        return false
    end
    removeEvent(tickEvent)
    tickEvent = nil
    queue:clear()
    BotEngine.running = false
    BotEngine.stopReason = reason
    changed()
    return true
end
