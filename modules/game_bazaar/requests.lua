-- What is asked of the server, one thing at a time, as it answers one at a time. A view (a list, a page of the details)
-- only matters as it was last asked for. An action (a bid, a star) is never left out, nor sent again unless the server
-- said that it did not look at it.
--
-- A request: verb; kind, of its answer, if it has another name; isAction; getText(self), nil once it is not needed;
-- show(self, answer); and for an action fail(self, key, number).

local RETRY_TIME = 1500
local ANSWER_TIME = 10000

local current, nextView
local actions = {}
local answerEvent, retryEvent

local function stopWaiting()
    removeEvent(answerEvent)
    current, answerEvent = nil, nil
end

local function stopRetry()
    removeEvent(retryEvent)
    retryEvent = nil
end

local askNext

local function giveUp()
    local request = current
    stopWaiting()
    if request.isAction then
        request:fail('no-answer', 0)
    else
        setBazaarProblem(request.verb, 'later')
        request:setNote('')
    end
    askNext()
end

function askNext()
    if current or retryEvent then
        return
    end
    local request = table.remove(actions, 1)
    if not request then
        request, nextView = nextView, nil
        if not request or not isBazaarWindowOpen() then
            return
        end
    end
    local text = request:getText()
    if not text then
        return askNext()
    end
    current = request
    if not request.isAction then
        request:setNote(tr('Searching...'))
    end
    answerEvent = scheduleEvent(giveUp, ANSWER_TIME)
    sendBazaarText(text)
end

function askBazaar(request)
    if request.isAction then
        actions[#actions + 1] = request
    else
        nextView = request
        if #actions == 0 then
            stopRetry() -- something else is wanted now
        end
    end
    askNext()
end

-- whether a view would have to wait
function isBazaarBusy()
    return current ~= nil
end

-- answers of the server, once they are kept
function onBazaarNews(kind, answer)
    local request = current
    if not request or
        kind ~= (request.kind or request.verb) and (kind ~= 'problem' or answer.verb ~= request.verb) then
        return
    end
    stopWaiting()
    if kind == 'problem' and answer.key == 'busy' then
        if request.isAction then
            table.insert(actions, 1, request)
        else
            nextView = nextView or request
        end
        retryEvent = scheduleEvent(function()
            retryEvent = nil
            askNext()
        end, RETRY_TIME)
        return
    end
    if request.isAction then
        if kind == 'problem' then
            request:fail(answer.key, answer.number)
        else
            request:show(answer)
        end
    elseif kind ~= 'problem' then
        -- what was asked meanwhile takes its place
        if nextView ~= request then
            setBazaarProblem()
            request:show(answer)
        end
    elseif not nextView then
        setBazaarProblem(request.verb, answer.key)
        request:setNote('')
    end
    askNext()
end

-- The window was closed: what the player did goes on.
function forgetBazaarViews()
    nextView = nil
    if #actions == 0 then
        stopRetry()
    end
end

function forgetBazaarRequests()
    stopWaiting()
    stopRetry()
    actions, nextView = {}, nil
end
