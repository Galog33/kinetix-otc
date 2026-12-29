-- what the numbers and words of the server mean

GuildLevel = { Member = 1, ViceLeader = 2, Leader = 3 }

-- longest texts the server keeps
GuildLimit = { Name = 29, Motto = 255, Description = 500, Message = 255, Title = 30, Rank = 30, Ranks = 20 }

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
    ['name-letters'] = 'The name of a guild begins with a capital letter and may only have letters, with a single space, hyphen or apostrophe between them.',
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
    ['vote'] = 'Your vote has been counted.',
}

-- the log of a guild: { text, what goes in it } by number of the kind
GuildNews = {
    { '%s founded the guild.', 'who' },
    { '%s joined the guild.', 'who' },
    { '%s left the guild.', 'who' },
    { '%s excluded %s from the guild.', 'who', 'whom' },
    { '%s invited %s.', 'who', 'whom' },
    { '%s cancelled the invitation of %s.', 'who', 'whom' },
    { '%s declined the invitation.', 'who' },
    { '%s applied to the guild.', 'who' },
    { '%s rejected the application of %s.', 'who', 'whom' },
    { '%s withdrew the application.', 'who' },
    { '%s promoted %s: %s.', 'who', 'whom', 'detail' },
    { '%s demoted %s: %s.', 'who', 'whom', 'detail' },
    { '%s changed the title of %s: "%s".', 'who', 'whom', 'detail' },
    { '%s deposited %s gold.', 'who', 'gold' },
    { '%s withdrew %s gold.', 'who', 'gold' },
    { '%s added the rank %s.', 'who', 'detail' },
    { '%s renamed a rank to %s.', 'who', 'detail' },
    { '%s removed the rank %s.', 'who', 'detail' },
    { '%s is the new leader of the guild.', 'who' },
    { '%s: war declared. Opponent: %s.', 'who', 'whom' },
    { '%s: war accepted. Opponent: %s.', 'who', 'whom' },
    { '%s: war rejected. Opponent: %s.', 'who', 'whom' },
    { 'The war against %s was cancelled.', 'whom' },
    { 'The war against %s began. Paid: %s gold.', 'whom', 'gold' },
    { 'The war against %s was won. Received: %s gold.', 'whom', 'gold' },
    { 'The war against %s was lost. Received: %s gold.', 'whom', 'gold' },
    { 'The war against %s ended in a draw. Received: %s gold.', 'whom', 'gold' },
    { 'The war against %s was delayed: one of the guilds does not have enough gold.', 'whom' },
    { '%s changed the page of the guild.', 'who' },
    { '%s opened the guild to applications.', 'who' },
    { '%s closed the guild to applications.', 'who' },
    { 'The rent of %s was paid: %s gold.', 'detail', 'gold' },
    { '%s sent %s gold to the guild %s.', 'who', 'gold', 'whom' },
    { 'The guild %s sent %s gold.', 'whom', 'gold' },
    { '%s was deleted.', 'who' },
    { '%s: other terms proposed for the war. Opponent: %s.', 'who', 'whom' },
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
