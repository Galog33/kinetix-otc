-- The only way out of the bot to the server: every function asks here and the queue decides what goes and when.
-- Action: { id, priority, run, group, cooldown, ttl }
--   id        one request per id: a new one replaces the old
--   priority  the lowest number goes first; equal ones go in the order they were asked
--   run       sends it; returning false means nothing was sent (it does not count and does not start the cooldown)
--   group     actions that share a cooldown in the server
--   cooldown  ms the group waits after this action
--   ttl       ms the request is worth waiting for
BotQueue = {}
BotQueue.__index = BotQueue

-- the server drops a client above 25 packets per second: the rest is left to the player
BotQueue.MAX_PER_SECOND = 10
BotQueue.DEFAULT_TTL = 1000

-- clock: function that returns the time in ms
function BotQueue.new(clock)
    return setmetatable({ clock = clock, actions = {}, blocked = {}, sent = {}, sequence = 0 }, BotQueue)
end

function BotQueue:push(action)
    self:remove(action.id)
    self.sequence = self.sequence + 1
    action.sequence = self.sequence
    action.expires = self.clock() + (action.ttl or BotQueue.DEFAULT_TTL)
    table.insert(self.actions, action)
end

function BotQueue:remove(id)
    for index, action in ipairs(self.actions) do
        if action.id == id then
            table.remove(self.actions, index)
            return true
        end
    end
    return false
end

function BotQueue:has(id)
    for _, action in ipairs(self.actions) do
        if action.id == id then
            return true
        end
    end
    return false
end

-- the requests go away; cooldowns and the packets of the last second stay, they are still true for the server
function BotQueue:clear()
    self.actions = {}
end

function BotQueue:block(group, ms)
    self.blocked[group] = math.max(self.blocked[group] or 0, self.clock() + ms)
end

function BotQueue:isBlocked(group)
    return group ~= nil and (self.blocked[group] or 0) > self.clock()
end

function BotQueue:available()
    local limit = self.clock() - 1000
    while self.sent[1] and self.sent[1] <= limit do
        table.remove(self.sent, 1)
    end
    return BotQueue.MAX_PER_SECOND - #self.sent
end

local function comesBefore(first, second)
    if first.priority ~= second.priority then
        return first.priority < second.priority
    end
    return first.sequence < second.sequence
end

-- sends what can go now; returns the ids sent, in order
function BotQueue:process()
    local now, done = self.clock(), {}
    for index = #self.actions, 1, -1 do
        if self.actions[index].expires <= now then
            table.remove(self.actions, index)
        end
    end
    while self:available() > 0 do
        local best
        for _, action in ipairs(self.actions) do
            if not self:isBlocked(action.group) and (not best or comesBefore(action, best)) then
                best = action
            end
        end
        if not best then
            break
        end
        -- out of the queue first: an action that fails is not tried forever
        self:remove(best.id)
        if best.run() ~= false then
            table.insert(self.sent, now)
            table.insert(done, best.id)
            if best.group and best.cooldown then
                self:block(best.group, best.cooldown)
            end
        end
    end
    return done
end
