-- What the client knows about guilds, and when it asks for it again. The tabs only show it.

guildState = {}

-- changes come one by one while someone manages a guild: they are asked for together
local REFRESH_DELAY = 300
-- a list that the server was too busy for is asked for once more
local RETRY_DELAY = 1500

local refreshEvent
local retryEvent
local clockOffset = 0

function resetGuildState()
    guildState = { rules = nil, notice = { invitations = 0, applications = 0, wars = 0 }, own = nil, lists = {} }
    removeEvent(refreshEvent)
    removeEvent(retryEvent)
    refreshEvent, retryEvent = nil, nil
end

resetGuildState()

function ownGuild()
    return guildState.own and guildState.own.guild
end

-- the time of the server, for what is counted in days
function serverTime()
    return os.time() + clockOffset
end

function ownLevel()
    local seat = guildState.own and guildState.own.seat
    return seat and seat.level or 0
end

function isLeader()
    return ownLevel() >= GuildLevel.Leader
end

function isOfficer()
    return ownLevel() >= GuildLevel.ViceLeader
end

function guildRule(name)
    return guildState.rules and guildState.rules[name] or 0
end

-- where a rank stands, 1 is the highest
function rankPlace(rank)
    for place, known in ipairs(guildState.own and guildState.own.ranks or {}) do
        if known.id == rank then
            return place
        end
    end
end

function ownPlace()
    local seat = guildState.own and guildState.own.seat
    return seat and rankPlace(seat.rank)
end

-- nobody touches who is not below, and nobody raises another to the own rank
function isBelowMe(member)
    local own, other = ownPlace(), rankPlace(member.rank)
    return own ~= nil and other ~= nil and own < other
end

function ranksIMayGive()
    local own, result = ownPlace(), {}
    for place, rank in ipairs(guildState.own and guildState.own.ranks or {}) do
        if own and own < place then
            result[#result + 1] = rank
        end
    end
    return result
end

-- asks again for what is on the screen, once for all that changed meanwhile
function scheduleGuildRefresh()
    if refreshEvent or not isGuildWindowOpen() then
        return
    end
    refreshEvent = scheduleEvent(function()
        refreshEvent = nil
        if isGuildWindowOpen() then
            sendGuildRequest('own')
            refreshCurrentTab()
        end
    end, REFRESH_DELAY)
end

local LISTS = { list = true, members = true, invitations = true, applications = true, news = true,
    ['past-wars'] = true, wars = true, events = true, ['public-events'] = true, page = true, own = true, open = true }

function isGuildQuestion(verb)
    return LISTS[verb] == true
end

function retryGuildQuestions()
    if retryEvent then
        return
    end
    retryEvent = scheduleEvent(function()
        retryEvent = nil
        if isGuildWindowOpen() then
            sendGuildRequest('own')
            refreshCurrentTab()
        end
    end, RETRY_DELAY)
end

local HANDLERS = {}

function HANDLERS.rules(rules)
    guildState.rules = rules
    onGuildRules(rules.enabled == 1)
end

function HANDLERS.notice(notice)
    guildState.notice = notice
    updateGuildNotice()
end

function HANDLERS.own(own)
    clockOffset = own.now - os.time()
    guildState.own = own
    onOwnGuild()
end

function HANDLERS.page(page)
    showGuildPage(page)
end

function HANDLERS.members(list)
    if guildPageShown() == list.guild then
        showGuildPageMembers(list)
    elseif ownGuild() and ownGuild().id == list.guild then
        updateTab('members', list)
    end
end

function HANDLERS.wars(wars)
    if guildPageShown() == wars.guild then
        showGuildPageWars(wars)
    elseif ownGuild() and ownGuild().id == wars.guild then
        guildState.wars = wars
        updateTab('wars')
    end
end

HANDLERS['past-wars'] = function(list)
    if ownGuild() and ownGuild().id == list.guild then
        updateTab('wars', list)
    end
end

function HANDLERS.list(list)
    updateTab('search', list)
end

function HANDLERS.invitations(list)
    updateTab('candidates', list, 'invitations')
end

function HANDLERS.applications(list)
    updateTab('candidates', list, 'applications')
end

function HANDLERS.news(list)
    updateTab('bank', list)
end

function HANDLERS.events(list)
    if list.page == 0 then
        guildState.events = list.entries
        updateTab('overview')
    end
    updateTab('events', list, 'own')
end

HANDLERS['public-events'] = function(list)
    updateTab('events', list, 'public')
end

function HANDLERS.changed(changed)
    if changed.aboutMe or tabShowsGuilds(changed.guilds) then
        scheduleGuildRefresh()
    end
end

function HANDLERS.done(done)
    onGuildDone(done.verb)
    -- what the own deeds change is also told by 'changed', except the gold of the player
    scheduleGuildRefresh()
end

function HANDLERS.problem(problem)
    if problem.key == 'busy' and isGuildQuestion(problem.verb) then
        return retryGuildQuestions()
    end
    onGuildProblem(problem.verb, problem.key)
    if problem.key == 'gone' then
        scheduleGuildRefresh()
    end
end

function onGuildAnswer(_, _, buffer)
    local kind, answer = parseGuildAnswer(buffer)
    if kind then
        HANDLERS[kind](answer)
    end
end
