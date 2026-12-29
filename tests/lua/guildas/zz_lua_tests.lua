-- The guild window with a simulated session and the answers of the server written by hand. No server.
--   powershell -File tools\run_lua_tests.ps1 -Suite guildas
-- The captures wtest_guild_*.png (of the user folder) are checked by eye, in English and Portuguese.

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1 end
    g_logger.warning('LUATEST ' .. (ok and 'PASS ' or 'FAIL ') .. name .. (ok and '' or ' ' .. tostring(err)))
end
local function eq(a, b, label)
    if a ~= b then error((label or 'value') .. ': expected ' .. tostring(b) .. ', got ' .. tostring(a), 2) end
end

local RECORD = 'records/zz_guild.txt'
local steps = {}
local function step(fn) steps[#steps + 1] = fn end
local guild -- the module
local sent = {}
local locale

local function answer(...) guild.onGuildAnswer(nil, 233, table.concat({ ... }, '\n')) end
local function row(...) return table.concat({ ... }, '\t') end
local function lastSent() return sent[#sent] end
local function wasSent(text)
    for _, request in ipairs(sent) do
        if request == text then return true end
    end
    return false
end
local function window() return rootWidget:getChildById('guildWindow') end
local function panel(id) return guild.guildPanel(id) end
local function topDialog(style)
    local children = rootWidget:getChildren()
    for i = #children, 1, -1 do
        if children[i]:getStyleName() == style then return children[i] end
    end
end
local function shot(name)
    step(function() g_app.doScreenshot('wtest_guild_' .. name .. '_' .. locale .. '.png') end)
end

local RULES = { 'rules', 'enabled\t1', 'applications\t1', 'wars\t1', 'level\t8', 'cost\t0', 'premium\t1', 'one-office\t1',
    'vice-leaders\t4', 'days-to-form\t3', 'days-to-recover\t14', 'maximum-members\t0', 'application-days\t30',
    'maximum-wars\t5', 'minimum-days\t7', 'maximum-days\t180', 'minimum-kills\t10', 'maximum-kills\t1000',
    'maximum-fee\t2000000000', 'war-cost\t1000', 'answer-days\t7' }

local NOW = os.time()
local DAY = 86400
local EMBLEM = 0

local function guest()
    return { 'own', 'now\t' .. NOW, row('me', 1, 'Aldo', 1, 120, 2500000),
        row('invitation', 7, 'Red Rose', EMBLEM, NOW - DAY), row('invitation', 8, 'Night Watch', 0, NOW),
        row('application', 9, 'Old Guard', EMBLEM, NOW - 3 * DAY, 0, 'I am a druid.'),
        row('application', 10, 'Silver Dawn', EMBLEM, NOW - 9 * DAY, NOW - DAY, 'Please.') }
end

-- the seat: 1 leader, 2 vice leader, 3 member
local function member(place, electing)
    local me = place == 1 and 1 or place == 2 and 2 or 4
    return { 'own', 'now\t' .. NOW, row('me', me, 'Aldo', 1, 120, 2500000),
        row('guild', 7, 'Red Rose', EMBLEM, NOW - 100 * DAY, 1, place == 2 and NOW + 5 * DAY or 0, 1, 24, 9),
        'leader\tAldo', 'description\tWe hunt together every evening.\\nWrite to our leaders if you want to join.',
        'hall\tRosewood Hall', 'motto\tMeeting on Sunday at the depot of Thais.', 'bank\t1234567',
        row('state', electing and 1 or 0, 0, 5), row('seat', place, 4 - place, place == 1 and 'the Founder' or '',
            NOW - 100 * DAY, 0),
        row('waiting', 2, 2, 2, 1),
        row('rank', 1, 3, 1, 'the Leader'), row('rank', 2, 2, 4, 'a Vice-Leader'), row('rank', 3, 1, 12, 'a Member'),
        row('rank', 4, 1, 0, 'a Rookie'),
        row('vice', 2, 'Berta'), row('vice', 3, 'Carl') }
end

local MEMBERS = { row('members', 7, 0, 3, 124),
    row(1, 'Aldo', 4, 120, 1, 1, 3, 'the Leader', 'the Founder', NOW - 100 * DAY, 0, 1),
    row(2, 'Berta', 2, 99, 1, 2, 2, 'a Vice-Leader', '', NOW - 90 * DAY, 0, 0),
    row(4, 'Dora', 1, 40, 0, 3, 1, 'a Member', 'the Loud', NOW - 9 * DAY, NOW + 9 * DAY, 1) }

local function fill()
    for i = 5, 30 do
        MEMBERS[#MEMBERS + 1] = row(i, 'Member Number ' .. string.char(60 + i), i % 5, 10 + i, i % 2, 3, 1, 'a Member', '',
            NOW - i * DAY, 0, 1)
    end
end

local WARS = { 'wars\t7', row('war', 1, 8, 'Night Watch', 0, 12, 9, 100, NOW - DAY, NOW + 20 * DAY, 1000000, 2000000000),
    row('offer', 2, 9, 'Old Guard', 0, 30, 200, 5000, 0, NOW, 0, 1, 0, 'You took our hunting ground.'),
    row('offer', 3, 10, 'Silver Dawn', 0, 7, 10, 0, 0, NOW, 1, 0, 0, '') }

local function pressLabel(dialog, text)
    for _, child in ipairs(dialog:recursiveGetChildren()) do
        if child.getText and child:getText() == tr(text) and child.onClick then
            return signalcall(child.onClick, child)
        end
    end
    error('no button ' .. text)
end

step(function()
    g_minimap.saveOtmm = function() end -- the explored minimap of the user stays as it is
    g_game.setClientVersion(g_game.getFixedClientVersion())
    if EnterGame and EnterGame.hide then EnterGame.hide() end
    local file = assert(io.open(RECORD, 'w'))
    file:write('< 100 0017' .. '01000010' .. '3200' .. ('0300000080'):rep(3) .. '0000' .. '0000' .. '1900' .. '00' ..
        '0F\n< 200000 1D\n')
    file:close()
    g_game.playRecord('zz_guild.txt')
end)
step(function() end)
step(function()
    os.remove(RECORD)
    guild = modules.game_guild
    guild.sendGuildRequest = function(...) sent[#sent + 1] = guild.guildRequestText(...) end
    EMBLEM = UIGuildEmblem.pack(3, 94, 79, 5)
    fill()
    for _, child in ipairs(rootWidget:getChildren()) do
        if child ~= modules.game_interface.getRootPanel() then child:hide() end
    end
    test('session', function() eq(g_game.isOnline(), true) end)
end)

local function tour(name)
    step(function()
        locale = name
        modules.client_locales.setLocale(name)
        guild.onGuildRules(false)
        sent = {}
        test(name .. ' no guilds, no button', function()
            answer('rules', 'enabled\t0')
            eq(modules.game_mainpanel.getButton('guildButton'), nil)
            guild.show()
            eq(window(), nil)
        end)
        test(name .. ' the button', function()
            answer(unpack(RULES))
            answer(row('notice', 2, 0, 0))
            local button = modules.game_mainpanel.getButton('guildButton')
            assert(button, 'no button')
            eq(button:getChildById('highlight'):isExplicitlyVisible(), true, 'highlight')
            guild.toggle()
            eq(lastSent(), 'open')
            answer(unpack(guest()))
            eq(window():isVisible(), true)
        end)
        test(name .. ' home', function()
            local box = panel('home').invitationsBox
            eq(#box.table.rows, 2)
            eq(box.acceptButton:isEnabled(), false)
            box.table:selectRow(box.table.rows[1])
            eq(box.acceptButton:isEnabled(), true)
            box.declineButton:onClick()
            eq(lastSent(), 'decline\t7')
            local other = panel('home').applicationsBox
            other.table:selectRow(other.table.rows[2])
            eq(other.withdrawButton:isEnabled(), false, 'rejected')
            other.table:selectRow(other.table.rows[1])
            other.withdrawButton:onClick()
            eq(lastSent(), 'unapply\t9')
        end)
    end)
    shot('home')
    step(function()
        test(name .. ' found', function()
            guild.selectGuildTab('found')
            local tab = panel('found')
            eq(tab.foundButton:isEnabled(), true)
            tab.form.name:setText('Blue Moon')
            tab.form.motto:setText('Hello\nall')
            tab.foundButton:onClick()
        end)
    end)
    shot('found_question')
    step(function()
        test(name .. ' found sends', function()
            pressLabel(rootWidget, 'Yes')
            eq(lastSent(), row('found', 'Blue Moon', 'Hello\\nall', '', guild.DefaultEmblem))
            answer(row('problem', 'found', 'name-taken'))
            eq(window().negative:isVisible(), true)
        end)
    end)
    shot('found')
    step(function()
        test(name .. ' emblem', function()
            panel('found').form.emblemButton:onClick()
            local dialog = topDialog('GuildEmblemDialog')
            eq(#dialog.patterns.list:getChildren(), 8)
            eq(#dialog.symbols.list:getChildren(), 33)
            dialog.patterns.list:getChildren()[5]:onClick()
            dialog.symbols.list:getChildren()[4]:onClick()
        end)
    end)
    shot('emblem')
    step(function()
        test(name .. ' search', function()
            topDialog('GuildEmblemDialog').okButton:onClick()
            guild.selectGuildTab('search')
            eq(lastSent(), 'list\t0\t0\t')
            answer(row('list', 0, 2, 63), row(7, 'Red Rose', EMBLEM, 24, 9, 1, 1), row(8, 'Night Watch', 0, 5, 1, 0, 0),
                row(11, 'Kings of the Northern Mountains', UIGuildEmblem.pack(6, 10, 132, 20), 1200, 300, 1, 1))
            local tab = panel('search')
            eq(tab.pager:isVisible(), true)
            tab.pager.forward:onClick()
            eq(lastSent(), 'list\t1\t0\t')
            tab.pager.back:onClick()
            tab.table:selectRow(tab.table.rows[2])
            eq(tab.applyButton:isEnabled(), false)
            tab.viewButton:onClick()
            eq(lastSent(), 'page\t8')
        end)
    end)
    shot('search')
    step(function()
        test(name .. ' page of a guild', function()
            answer('page', row('guild', 7, 'Red Rose', EMBLEM, NOW - 100 * DAY, 1, 0, 1, 24, 9), 'leader\tAldo',
                'description\tWe hunt together.', 'hall\tRosewood Hall')
            assert(wasSent('members\t7\t0\trank\t'), 'members')
            assert(wasSent('wars\t7'), 'wars')
            answer(unpack(MEMBERS))
            answer(unpack(WARS))
            local dialog = topDialog('GuildPageDialog')
            eq(#dialog.members.rows, #MEMBERS - 1)
            eq(#dialog.wars.rows, 1)
        end)
    end)
    shot('page')
    step(function()
        test(name .. ' leader', function()
            guild.closeGuildDialogs()
            answer(unpack(member(1)))
            eq(window().memberBar:isVisible(), true)
            guild.selectGuildTab('overview')
            eq(panel('overview').seatBox.leaveButton:isEnabled(), false)
        end)
    end)
    shot('overview')
    step(function()
        test(name .. ' members', function()
            guild.selectGuildTab('members')
            eq(lastSent(), 'members\t7\t0\trank\t')
            answer(unpack(MEMBERS))
            local tab = panel('members')
            tab.table:selectRow(tab.table.rows[1])
            eq(tab.leaderButton:isEnabled(), false, 'myself')
            tab.table:selectRow(tab.table.rows[2])
            for _, id in ipairs({ 'rankButton', 'titleButton', 'excludeButton', 'leaderButton' }) do
                eq(tab[id]:isEnabled(), true, id)
            end
            tab.table:setSorting(3)
            eq(lastSent(), 'members\t7\t0\tlevel\t')
            answer(unpack(MEMBERS))
            eq(tab.table.selectedRow.entry.id, 2, 'keeps who was chosen')
        end)
    end)
    shot('members')
    step(function()
        test(name .. ' change rank', function()
            panel('members').rankButton:onClick()
            local dialog = topDialog('GuildChoiceDialog')
            dialog.choice:setCurrentOptionByData(4)
        end)
    end)
    shot('rank')
    step(function()
        test(name .. ' rank sends', function()
            topDialog('GuildChoiceDialog').okButton:onClick()
            eq(lastSent(), 'give-rank\t2\t4')
        end)
    end)
    step(function()
        test(name .. ' candidates', function()
            guild.selectGuildTab('candidates')
            local face = row(20, 'Emil', 3, 55, 1, NOW)
            answer(row('invitations', 0, 1, 1), face)
            answer(row('applications', 0, 1, 2), face .. '\tI know Dora.\\nLet me in!', row(21, 'Fred', 0, 9, 0, NOW, ''))
            local box = panel('candidates').applicationsBox
            box.table:selectRow(box.table.rows[1])
            eq(box.message:getText(), 'I know Dora.\nLet me in!')
            box.acceptButton:onClick()
            eq(lastSent(), 'answer\t20\t1')
            local other = panel('candidates').invitationsBox
            other.name:setText(' Gina ')
            other.inviteButton:onClick()
            eq(lastSent(), 'invite\tGina')
        end)
    end)
    shot('candidates')
    step(function()
        test(name .. ' ranks', function()
            guild.selectGuildTab('ranks')
            local tab = panel('ranks')
            eq(#tab.table.rows, 4)
            tab.table:selectRow(tab.table.rows[4])
            eq(tab.removeButton:isEnabled(), true)
            eq(tab.downButton:isEnabled(), false)
            tab.upButton:onClick()
            eq(lastSent(), 'move-rank\t4\t2')
            tab.table:selectRow(tab.table.rows[3])
            eq(tab.removeButton:isEnabled(), false, 'in use')
            eq(tab.upButton:isEnabled(), false, 'above are vice leaders')
        end)
    end)
    shot('ranks')
    step(function()
        test(name .. ' bank', function()
            guild.selectGuildTab('bank')
            eq(lastSent(), 'news\t0')
            answer(row('news', 0, 1, 4), row(NOW, 1, 'Aldo', '', 0, ''), row(NOW, 11, 'Aldo', 'Berta', 0, 'a Vice-Leader'),
                row(NOW, 14, 'Aldo', '', 1500000, ''), row(NOW, 25, '', 'Night Watch', 2000, ''))
            local box = panel('bank').bankBox
            eq(box.depositButton:isEnabled(), false)
            box.amount:setText('5000')
            eq(box.depositButton:isEnabled(), true)
            box.withdrawButton:onClick()
            eq(lastSent(), 'withdraw\t5000')
            box.amount:setText('2000000')
            eq(box.withdrawButton:isEnabled(), false, 'more than the guild has')
        end)
    end)
    shot('bank')
    step(function()
        test(name .. ' wars', function()
            guild.selectGuildTab('wars')
            answer(unpack(WARS))
            answer(row('past-wars', 7, 0, 1, 1), row(5, 12, 'The Lost', 100, 40, NOW - 40 * DAY, NOW - 10 * DAY, 1, 1, 5000))
            local tab = panel('wars')
            tab.offersBox.table:selectRow(tab.offersBox.table.rows[2])
            eq(tab.offersBox.acceptButton:isEnabled(), false, 'their turn')
            eq(tab.offersBox.cancelButton:isEnabled(), true)
            tab.offersBox.table:selectRow(tab.offersBox.table.rows[1])
            eq(tab.offersBox.acceptButton:isEnabled(), true, 'our turn')
            eq(tab.offersBox.cancelButton:isEnabled(), false)
        end)
    end)
    shot('wars')
    step(function()
        test(name .. ' terms', function() panel('wars').offersBox.termsButton:onClick() end)
    end)
    shot('terms')
    step(function()
        test(name .. ' terms send', function()
            local dialog = topDialog('GuildWarDialog')
            eq(dialog.kills:getValue(), 200)
            dialog.fee:setText('3000000000')
            eq(dialog.fee:getText(), '2000000000', 'highest fee')
            dialog.fee:setText('700')
            dialog.okButton:onClick()
            eq(lastSent(), row('change-terms', 2, 30, 200, 700, 0, 'You took our hunting ground.'))
        end)
    end)
    step(function()
        test(name .. ' settings', function()
            guild.selectGuildTab('settings')
            local tab = panel('settings')
            eq(tab.mottoBox.saveButton:isEnabled(), false)
            tab.mottoBox.text:setText('New text')
            eq(tab.mottoBox.saveButton:isEnabled(), true)
            answer(unpack(member(1)))
            eq(tab.mottoBox.text:getText(), 'New text', 'what is being written stays')
            tab.mottoBox.saveButton:onClick()
            eq(lastSent(), 'motto\tNew text')
            tab.applicationsBox.takes:setChecked(false)
            eq(lastSent(), 'take-applications\t0')
        end)
    end)
    shot('settings')
    step(function()
        test(name .. ' vice leader in an election', function()
            answer(unpack(member(2, true)))
            guild.selectGuildTab('overview')
            local box = panel('overview').standingBox
            eq(box.voteButton:isVisible(), true)
            box.vices:setCurrentOptionByData(3)
            answer(unpack(member(2, true)))
            box.voteButton:onClick()
            eq(lastSent(), 'vote\t3')
            guild.selectGuildTab('settings')
            eq(panel('settings').descriptionBox.text:isEditable(), false)
            eq(panel('settings').emblemBox.emblemButton:isEnabled(), false)
            guild.selectGuildTab('overview')
        end)
    end)
    shot('election')
    step(function()
        test(name .. ' member', function()
            answer(unpack(member(3)))
            guild.selectGuildTab('wars')
            answer(unpack(WARS))
            eq(panel('wars').warsBox.declareButton:isEnabled(), false)
            guild.selectGuildTab('members')
            answer(unpack(MEMBERS))
            local tab = panel('members')
            tab.table:selectRow(tab.table.rows[2])
            eq(tab.rankButton:isEnabled(), false)
        end)
        test(name .. ' busy lists are asked for again without a message', function()
            window().negative:hide()
            answer(row('problem', 'news', 'busy'))
            eq(window().negative:isVisible(), false)
        end)
        test(name .. ' out of the guild', function()
            answer(unpack(guest()))
            eq(window().guestBar:isVisible(), true)
            eq(panel('members'):isVisible(), false)
            guild.toggle()
            eq(window():isVisible(), false)
            eq(lastSent(), 'close')
        end)
    end)
end

local original
step(function() original = modules.client_locales.getCurrentLocale().name end)
tour('en')
tour('pt')
step(function()
    modules.client_locales.setLocale(original)
    test('logout', function()
        signalcall(g_game.onGameEnd)
        eq(window(), nil)
        eq(modules.game_mainpanel.getButton('guildButton'), nil)
    end)
end)
step(function()
    g_logger.warning(string.format('LUATEST SUMMARY passed=%d failed=%d', passed, failed))
    scheduleEvent(function() g_app.exit() end, 500)
end)

function init()
    local i = 0
    local function nextStep()
        i = i + 1
        if steps[i] then
            local ok, err = pcall(steps[i])
            if not ok then test('step ' .. i, function() error(err, 0) end) end
            scheduleEvent(nextStep, 450)
        end
    end
    scheduleEvent(nextStep, 3000)
end
