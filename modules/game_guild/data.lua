-- what the numbers and words of the server mean

GuildLevel = { Member = 1, ViceLeader = 2, Leader = 3 }

-- small official icons: of the log, the events and the levels of the ranks
GuildIcons = {
    Calendar = '/images/icons/icon_seasonalevent',
    Coins = '/images/icons/icon-goldcoin',
    Deposit = '/game_cyclopedia/images/houses/icon-bankaccount',
    Down = '/images/game/wheel/icon-crit',
    Flag = '/images/game/emblems/emblem_member',
    Hourglass = '/game_store/images/store-flag-expires',
    Join = '/game_bossdifficulty/images/bds_pro_icon',
    Leave = '/game_bossdifficulty/images/bds_con_icon',
    Letter = '/game_social/images/icon-invite',
    Leader = '/images/icons/pic-premium',
    Member = '/game_cyclopedia/images/boss/stars_bronze_1',
    ViceLeader = '/game_cyclopedia/images/bestiary/star-11-on',
    No = '/images/icons/icon-no',
    Peace = '/images/icons/icon_misc',
    Pencil = '/images/icons/icon-edit',
    Plus = '/game_bossdifficulty/images/bds_pro_icon',
    Skull = '/game_cyclopedia/images/character/icon-character-battleresults-recentdeaths',
    Sword = '/images/game/battle/icon-battlelist',
    Up = '/images/game/wheel/icon-spelldamage',
    Withdraw = '/images/icons/icon-goldcoin',
    Yes = '/images/icons/icon-yes',
}
GuildMarks = {
    [GuildLevel.Member] = GuildIcons.Member,
    [GuildLevel.ViceLeader] = GuildIcons.ViceLeader,
    [GuildLevel.Leader] = GuildIcons.Leader,
}

-- what a member reaches to get a rank by itself
GuildGoal = { Days = 1, Level = 2, AchievementPoints = 3 }

-- longest texts the server keeps
GuildLimit = { Name = 29, Motto = 255, Description = 500, Message = 255, Title = 30, Rank = 30, Ranks = 20, Goal = 99999,
    EventTitle = 50, Event = 500 }

-- what the server answers when something may not be done
GuildProblems = {
    ['disabled'] = 'Guilds are not available on this game world.',
    ['not-allowed'] = 'You are not allowed to do this.',
    ['fighting'] = 'You may not do this during or immediately after a fight.',
    ['other-fighting'] = 'This character is in a fight. Try again later.',
    ['no-guild'] = 'You are not a member of a guild.',
    ['has-guild'] = 'You are already a member of a guild.',
    ['other-has-guild'] = 'This character is already a member of a guild.',
    ['low-level'] = 'Your level is too low.',
    ['premium'] = 'You need a Premium account to do this.',
    ['other-premium'] = 'This character needs a Premium account.',
    ['has-office'] = 'Another character of your account is already the leader or a vice leader of a guild.',
    ['other-has-office'] = 'Another character of that account is already the leader or a vice leader of a guild.',
    ['gold'] = 'There is not enough gold.',
    ['name-length'] = 'The name of a guild must have 3 to 29 letters.',
    ['name-letters'] = 'The name of a guild begins with a capital letter and may only have letters, with a single space or apostrophe between them.',
    ['name-forbidden'] = 'This name may not be used.',
    ['name-taken'] = 'There is already a guild with this name.',
    ['wrong-name'] = 'The name you entered is not the name of the guild.',
    ['nobody-named'] = 'A character with this name does not exist.',
    ['no-such-guild'] = 'A guild with this name does not exist.',
    ['already-invited'] = 'This character has already been invited.',
    ['too-many'] = 'There are too many of them already.',
    ['full'] = 'The guild has no room for another member.',
    ['at-war'] = 'Your guild may not invite anyone during a war it has declared.',
    ['no-applications'] = 'This guild does not accept applications.',
    ['already-applied'] = 'You have already applied to a guild.',
    ['applied-too-soon'] = 'This guild has rejected you. You have to wait before you can apply again.',
    ['is-leader'] = 'The leader may not leave the guild. Pass on the leadership or disband the guild.',
    ['too-many-ranks'] = 'A guild may not have more than 20 ranks.',
    ['rank-name'] = 'The name of the rank is empty or too long.',
    ['rank-in-use'] = 'There are still members with this rank.',
    ['last-rank'] = 'A guild needs at least one rank of this kind.',
    ['rank-order'] = 'The ranks of members must be below those of the leader and the vice leaders.',
    ['not-ready'] = 'Your guild needs a leader and enough vice leaders with a Premium account to go to war.',
    ['other-not-ready'] = 'The other guild does not have enough vice leaders to go to war.',
    ['too-many-wars'] = 'Your guild may not take part in more wars.',
    ['other-too-many-wars'] = 'The other guild may not take part in more wars.',
    ['already-at-war'] = 'There is already a war or a declaration between these guilds.',
    ['truce'] = 'This guild has rejected a war with you. Wait some days before you declare it again.',
    ['terms'] = 'These terms for a war are not possible.',
    ['rank-goal'] = 'Nobody can reach this.',
    ['event-title'] = 'The title of the event is empty or too long.',
    ['event-time'] = 'An event may not begin at this time.',
    ['gone'] = 'This does not exist any more.',
    ['busy'] = 'You are too fast. Try again in a moment.',
    ['later'] = 'This is not possible at the moment. Try again later.',
}

-- what is said when something was done; the rest shows by itself
GuildSuccess = {
    ['found'] = 'Your guild has been founded.',
    ['invite'] = 'The character has been invited.',
    ['apply'] = 'Your application has been sent.',
    ['join'] = 'You are now a member of the guild.',
    ['deposit'] = 'The gold has been deposited.',
    ['withdraw'] = 'The gold has been withdrawn.',
    ['motto'] = 'The message has been saved.',
    ['describe'] = 'The description has been saved.',
    ['emblem'] = 'The emblem has been saved.',
    ['declare-war'] = 'The war has been declared. The other guild has to answer.',
    ['change-terms'] = 'Your terms have been sent. The other guild has to answer.',
    ['accept-war'] = 'The war begins with the next server save.',
    ['rank-goal'] = 'The automatic promotion has been saved.',
    ['hold-member'] = 'The automatic promotion has been saved.',
    ['announce'] = 'The event has been announced.',
    ['change-event'] = 'The event has been saved.',
    ['cancel-event'] = 'The event has been cancelled.',
    ['vote'] = 'Your vote has been counted.',
}

-- the log of a guild: { text, what goes in it } by number of the kind
GuildNews = {
    { '%s founded the guild.', 'who', icon = GuildIcons.Flag },
    { '%s joined the guild.', 'who', icon = GuildIcons.Join },
    { '%s left the guild.', 'who', icon = GuildIcons.Leave },
    { '%s excluded %s from the guild.', 'who', 'whom', icon = GuildIcons.Leave },
    { '%s invited %s.', 'who', 'whom', icon = GuildIcons.Letter },
    { '%s cancelled the invitation of %s.', 'who', 'whom', icon = GuildIcons.No },
    { '%s declined the invitation.', 'who', icon = GuildIcons.No },
    { '%s applied to the guild.', 'who', icon = GuildIcons.Letter },
    { '%s rejected the application of %s.', 'who', 'whom', icon = GuildIcons.No },
    { '%s withdrew the application.', 'who', icon = GuildIcons.No },
    { '%s promoted %s: %s.', 'who', 'whom', 'detail', icon = GuildIcons.Up },
    { '%s demoted %s: %s.', 'who', 'whom', 'detail', icon = GuildIcons.Down },
    { '%s changed the title of %s: "%s".', 'who', 'whom', 'detail', icon = GuildIcons.Pencil },
    { '%s deposited %s gold.', 'who', 'gold', icon = GuildIcons.Deposit },
    { '%s withdrew %s gold.', 'who', 'gold', icon = GuildIcons.Withdraw },
    { '%s added the rank %s.', 'who', 'detail', icon = GuildIcons.Plus },
    { '%s renamed a rank to %s.', 'who', 'detail', icon = GuildIcons.Pencil },
    { '%s removed the rank %s.', 'who', 'detail', icon = GuildIcons.No },
    { '%s is the new leader of the guild.', 'who', icon = GuildIcons.Leader },
    { '%s: war declared. Opponent: %s.', 'who', 'whom', icon = GuildIcons.Sword },
    { '%s: war accepted. Opponent: %s.', 'who', 'whom', icon = GuildIcons.Yes },
    { '%s: war rejected. Opponent: %s.', 'who', 'whom', icon = GuildIcons.No },
    { 'The war against %s was cancelled.', 'whom', icon = GuildIcons.No },
    { 'The war against %s began. Paid: %s gold.', 'whom', 'gold', icon = GuildIcons.Sword },
    { 'The war against %s was won. Received: %s gold.', 'whom', 'gold', icon = GuildIcons.Yes },
    { 'The war against %s was lost. Received: %s gold.', 'whom', 'gold', icon = GuildIcons.Skull },
    { 'The war against %s ended in a draw. Received: %s gold.', 'whom', 'gold', icon = GuildIcons.Peace },
    { 'The war against %s was delayed: one of the guilds does not have enough gold.', 'whom', icon = GuildIcons.Hourglass },
    { '%s changed the page of the guild.', 'who', icon = GuildIcons.Pencil },
    { '%s opened the guild to applications.', 'who', icon = GuildIcons.Yes },
    { '%s closed the guild to applications.', 'who', icon = GuildIcons.No },
    { 'The rent of %s was paid: %s gold.', 'detail', 'gold', icon = GuildIcons.Coins },
    { '%s sent %s gold to the guild %s.', 'who', 'gold', 'whom', icon = GuildIcons.Withdraw },
    { 'The guild %s sent %s gold.', 'whom', 'gold', icon = GuildIcons.Deposit },
    { '%s was deleted.', 'who', icon = GuildIcons.Skull },
    { '%s: other terms proposed for the war. Opponent: %s.', 'who', 'whom', icon = GuildIcons.Peace },
    { '%s changed the automatic promotion to the rank %s.', 'who', 'detail', icon = GuildIcons.Hourglass },
    { '%s announced the event %s.', 'who', 'detail', icon = GuildIcons.Calendar },
    { '%s changed the event %s.', 'who', 'detail', icon = GuildIcons.Pencil },
    { '%s cancelled the event %s.', 'who', 'detail', icon = GuildIcons.No },
    { '%s was promoted automatically: %s.', 'who', 'detail', icon = GuildIcons.Up },
    { '%s turned off the automatic promotion of %s.', 'who', 'whom', icon = GuildIcons.Hourglass },
    { '%s turned on the automatic promotion of %s.', 'who', 'whom', icon = GuildIcons.Hourglass },
}

WarEnds = { 'Kill limit', 'Time is up', 'Surrender', 'Guild disbanded' }

-- 'December 29 2026' is too wide for a column of a table
function formatDay(at)
    return at > 0 and os.date('%Y-%m-%d', at) or ''
end

function formatMoment(at)
    return at > 0 and os.date('%Y-%m-%d %H:%M', at) or ''
end

function formatGold(gold)
    return comma_value(string.format('%.0f', gold))
end

function vocationName(id)
    return tr(VocationNames[id] or 'None')
end

function newsText(news)
    local kind = GuildNews[news.kind]
    if not kind then
        return ''
    end
    local parts = {}
    for i = 2, #kind do
        local part = news[kind[i]]
        parts[#parts + 1] = kind[i] == 'gold' and formatGold(part) or part
    end
    return tr(kind[1], unpack(parts))
end
