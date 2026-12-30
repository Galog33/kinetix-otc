-- What the details of a character have, section by section, and how each thing is drawn. The words are those of the server.

local HIGHLIGHT_ICONS = '/game_charactertrade/images/icons-charactertrade-highlights'

-- shape: 'facts', 'slots' (items), 'tiles' (creatures with a name) or 'rows'
BazaarSections = {
    { id = 'general', title = 'General', shape = 'facts',
        icon = '/game_cyclopedia/images/character/icon-character-generalstats' },
    { id = 'items', title = 'Items', shape = 'slots', hasSearch = true,
        icon = '/game_cyclopedia/images/character/icon-character-items' },
    { id = 'store-items', title = 'Store Items', shape = 'slots', hasSearch = true,
        icon = '/game_cyclopedia/images/character/icon-character-store' },
    { id = 'outfits', title = 'Outfits', shape = 'tiles', hasSearch = true,
        icon = '/game_cyclopedia/images/character/icon-character-outfitsmounts' },
    { id = 'mounts', title = 'Mounts', shape = 'tiles', hasSearch = true,
        icon = '/game_bazaar/images/icon-mounts' },
    { id = 'familiars', title = 'Familiars', shape = 'tiles',
        icon = '/images/game/creaturetype/summon_own' },
    { id = 'blessings', title = 'Blessings', shape = 'rows',
        icon = '/game_cyclopedia/images/character/button-blessings-green' },
    { id = 'imbuements', title = 'Imbuements', shape = 'rows', hasSearch = true,
        icon = '/images/icons/icon-imbuementtracker-widget' },
    { id = 'charms', title = 'Charms', shape = 'rows', hasSearch = true,
        icon = '/game_cyclopedia/images/charms/charm-points' },
    { id = 'bestiary', title = 'Bestiary', shape = 'rows', hasSearch = true,
        icon = '/images/icons/icon-bestiarytracker-widget' },
    { id = 'animus', title = 'Animus Mastery', shape = 'tiles', hasSearch = true,
        icon = '/game_taskboard/assets/images/icon-currency-soulseals' },
    { id = 'bosstiary', title = 'Bosstiary', shape = 'rows', hasSearch = true,
        icon = '/images/icons/icon-bosstiarytracker-widget' },
    { id = 'gems', title = 'Gems', shape = 'rows',
        icon = '/images/game/wheel/icon-fragments-greater' },
    { id = 'proficiency', title = 'Proficiency', shape = 'rows', hasSearch = true,
        icon = '/images/game/topbar/icon-proficiencytree-on' },
    { id = 'map', title = 'Map', shape = 'rows', hasSearch = true,
        icon = { HIGHLIGHT_ICONS, CharacterTradeHighlightCategory.CyclopediaMap, 10, 10 } },
    { id = 'quests', title = 'Quests', shape = 'rows', hasSearch = true,
        icon = '/images/icons/icon_misc' },
    { id = 'titles', title = 'Titles', shape = 'rows', hasSearch = true,
        icon = '/game_cyclopedia/images/character/icon-character-titles' },
    { id = 'achievements', title = 'Achievements', shape = 'rows', hasSearch = true,
        icon = '/game_cyclopedia/images/character/icon-character-achievement' },
    { id = 'hirelings', title = 'Hirelings', shape = 'rows',
        icon = '/images/icons/icon_players' },
}

local PLAIN_HEIGHT = 20 -- a row with nothing but its name
local FACT_HEIGHT = 16
local SKILL_HEIGHT = 25
local TALISMAN_HEIGHT = 32
local GROUP_HEIGHT = 25 -- the caption and the edges
local COLUMN_SPACE = 5
local BLESSING_SIZE = 64
local BLESSING_HEIGHT = 36 -- all of them fit without the bar

-- frames of the picture of the window of the blessings, in the order of the server
local BLESSINGS = { ['Twist of Fate'] = 8, ['The Wisdom of Solitude'] = 3, ['The Spark of the Phoenix'] = 5,
    ['The Fire of the Suns'] = 2, ['The Spiritual Shielding'] = 4, ['The Embrace of Tibia'] = 1,
    ['Heart of the Mountain'] = 6, ['Blood of the Mountain'] = 7 }
local RANKS = { [0] = 'Bane', [1] = 'Archfoe', [2] = 'Nemesis' }
local JOBS = { banker = 'Banker', trader = 'Trader', cooker = 'Cook', steward = 'Steward' }

local SKILLS = {
    [0] = { 'Magic Level', '/images/icons/icon_magic' },
    { 'Fist Fighting', '/images/icons/icon_fist' }, { 'Club Fighting', '/images/icons/icon_club' },
    { 'Sword Fighting', '/images/icons/icon_sword' }, { 'Axe Fighting', '/images/icons/icon_axe' },
    { 'Distance Fighting', '/images/icons/icon_distance' }, { 'Shielding', '/images/icons/icon_shielding' },
    { 'Fishing', '/images/icons/icon_fishing' },
}

local function number(fact) return comma_value(fact.value) end
local function outOf(fact) return comma_value(fact.value) .. ' / ' .. comma_value(fact.of) end
local function yesOrNo(fact) return fact.value > 0 and tr('Yes') or tr('No') end
local function level(fact) return string.format('%s (%.2f%%)', tr('Level') .. ' ' .. fact.value, fact.of / 100) end

-- the boxes of the first section, in two columns. Each fact: its name, how it is called, how its value is written, its
-- icon and, if it is not clear by itself, what it is
local GROUPS = {
    {
        { 'Highlights', 'highlights' },
        { 'Character', {
            { 'health', 'Hit Points', number, '/images/icons/icon-healing' },
            { 'mana', 'Mana', number, '/images/icons/icon_magic' },
            { 'capacity', 'Capacity', number, '/game_cyclopedia/images/character/icon-character-items' },
            { 'experience', 'Experience', number, '/images/icons/icon_experience' },
            { 'gold', 'Gold', number, '/images/icons/icon-goldcoin', 'All the gold: in the bank, carried and in the depot.' },
            { 'blessings', 'Blessings', outOf, '/game_cyclopedia/images/character/button-blessings-green',
                'The Twist of Fate is not counted.' },
            { 'titles', 'Titles', number, '/game_cyclopedia/images/character/icon-character-titles' },
            { 'achievement-points', 'Achievement Points', number, '/game_cyclopedia/images/character/icon-character-achievement' },
        } },
        { 'Progress', {
            { 'charm-points', 'Charm Points', outOf, '/game_cyclopedia/images/charms/charm-points', 'Not spent yet, of all it has earned.' },
            { 'charm-echoes', 'Minor Charm Echoes', outOf, '/game_cyclopedia/images/minor-charm-echoes',
                'Not spent yet, of all it has earned.' },
            { 'charm-expansion', 'Charm Expansion', yesOrNo, '/game_cyclopedia/images/icon_charms',
                'Bought in the Store: any number of charms can be in use.' },
            { 'boss-points', 'Boss Points', number, '/images/icons/icon-bosstiarytracker-widget' },
            { 'animus', 'Animus Mastery', number, '/game_taskboard/assets/images/icon-currency-soulseals',
                'Creatures whose animus was mastered.' },
            { 'areas', 'Discovered Areas', outOf, { HIGHLIGHT_ICONS, CharacterTradeHighlightCategory.CyclopediaMap, 10, 10 } },
            { 'promotion-points', 'Promotion Points', number,
                { HIGHLIGHT_ICONS, CharacterTradeHighlightCategory.PromotionPointsBonus, 10, 10 },
                'Points of the Wheel of Destiny that come with the level.' },
            { 'bonus-promotion-points', 'Bonus Promotion Points', number,
                { HIGHLIGHT_ICONS, CharacterTradeHighlightCategory.PromotionPointsBonus, 10, 10 },
                'More points of the Wheel of Destiny, from scrolls and other rewards.' },
            { 'dust', 'Exalted Dust', outOf, '/images/icons/icon-currency-dust', 'What it has, and the most it can keep.' },
            { 'streak', 'Reward Streak', number, { HIGHLIGHT_ICONS, CharacterTradeHighlightCategory.DailyRewardStreak, 10, 10 },
                'Daily rewards taken in a row.' },
        } },
    },
    {
        { 'Skills', 'skills' },
        { 'Bounty Talisman', 'talisman' },
        { 'Prey and Tasks', {
            { 'prey-cards', 'Prey Wildcards', number, '/images/game/prey/official/prey-wildcards-icon' },
            { 'prey-slots', 'Additional Prey Slots', number, '/images/icons/icon-prey-widget' },
            { 'hunting-points', 'Hunting Task Points', number, '/images/icons/preyhuntingtask-tokens' },
            { 'weekly-expansion', 'Weekly Task Expansion', yesOrNo, '/game_cyclopedia/images/character/icon-character-store',
                'Bought in the Store: more tasks each week.' },
            { 'bounty-points', 'Bounty Points', number, '/game_taskboard/assets/images/icon-currency-bountypoints' },
            { 'bounty-rerolls', 'Bounty Rerolls', outOf, '/game_taskboard/assets/images/icon-currency-taskreroll',
                'What it has, and the most it can keep.' },
        } },
        { 'Hirelings', {
            { 'hirelings', 'Hirelings', number, '/images/icons/icon_players' },
            { 'hireling-jobs', 'Hireling Professions', number, '/game_cyclopedia/images/character/icon-character-generalstats-misc' },
        } },
    },
}
-- fact, name and icon
local TALISMAN = {
    { 'talisman-damage', 'Damage and Healing', '/game_taskboard/assets/images/icon-bountyring-damageagainstmonster' },
    { 'talisman-leech', 'Life Leech', '/game_taskboard/assets/images/icon-bountyring-lifeleech' },
    { 'talisman-loot', 'Loot', '/game_taskboard/assets/images/icon-bountyring-moreloot' },
    { 'talisman-bestiary', 'Double Bestiary', '/game_taskboard/assets/images/icon-bountyring-doublebestiarychance' },
}

-- the parts of a box that are not plain facts: each one returns how high what it put there is
local SPECIAL = {
    highlights = function(rows, _, _, sale)
        local lines = bazaarArguments(sale)
        for _, line in ipairs(lines) do
            addBazaarArgument(rows, line):setHeight(FACT_HEIGHT)
        end
        return #lines * FACT_HEIGHT
    end,
    skills = function(rows, _, skills)
        for _, skill in ipairs(skills) do
            local row = g_ui.createWidget('TibiaSkillEntryIcon', rows)
            local name, icon = unpack(SKILLS[skill.number])
            local percent = string.format('%.2f%%', skill.progress / 100)
            row:setFocusable(false)
            row.name:setText(tr(name))
            row.icon:setImageSource(icon)
            row:setValue(comma_value(skill.level))
            row.percent:setPercent(skill.progress / 100)
            for _, widget in ipairs({ row, row.icon, row.percent }) do
                widget:setTooltip(tr('%s of the way to level %d', percent, skill.level + 1))
            end
        end
        return #skills * SKILL_HEIGHT
    end,
    talisman = function(rows, facts)
        local count = 0
        for _, upgrade in ipairs(TALISMAN) do
            local fact = facts[upgrade[1]]
            if fact then
                local box = g_ui.createWidget('BazaarTalisman', rows)
                count = count + 1
                box.icon:setImageSource(upgrade[3])
                box.name:setText(tr(upgrade[2]))
                box.value:setText(level(fact))
            end
        end
        return count * TALISMAN_HEIGHT
    end,
}

local function drawFacts(panel, entries, sale)
    local facts, skills = {}, {}
    for _, entry in ipairs(entries) do
        if entry.kind == 'fact' then
            facts[entry.name] = entry
        elseif entry.kind == 'skill' and SKILLS[entry.number] then
            skills[#skills + 1] = entry
        end
    end
    for i, groups in ipairs(GROUPS) do
        local column = g_ui.createWidget('BazaarFactColumn', panel)
        column:setMarginLeft((i - 1) * (column:getWidth() + COLUMN_SPACE))
        for _, group in ipairs(groups) do
            local box = g_ui.createWidget('BazaarFactGroup', column)
            box:setText(tr(group[1]))
            local height = 0
            if SPECIAL[group[2]] then
                height = SPECIAL[group[2]](box.rows, facts, skills, sale)
            else
                for _, line in ipairs(group[2]) do
                    local fact = facts[line[1]]
                    if fact then
                        local row = g_ui.createWidget('BazaarIconFact', box.rows)
                        row.label:setText(tr(line[2]) .. ':')
                        row.label:setMarginLeft(19)
                        row.value:setText(line[3](fact))
                        setBazaarIcon(row.icon, line[4])
                        if line[5] then
                            row:setTooltip(tr(line[5]))
                        end
                        height = height + FACT_HEIGHT
                    end
                end
            end
            if height > 0 then
                box:setHeight(GROUP_HEIGHT + height)
            else
                box:destroy()
            end
        end
    end
end

local function drawSlots(panel, entries)
    for _, entry in ipairs(entries) do
        fillBazaarSlot(g_ui.createWidget('BazaarDetailSlot', panel), entry)
    end
end

local function raceOutfit(race)
    local data = g_things.getRaceData(race)
    return data and data.outfit
end

local function drawTiles(panel, entries, sale, section)
    for _, entry in ipairs(entries) do
        local tile = g_ui.createWidget('BazaarDetailTile', panel)
        local outfit = entry.kind == 'animus' and raceOutfit(entry.race) or { type = entry.look or 0 }
        if entry.addons then
            -- in the colours it wears now
            outfit = { type = entry.look, head = sale.head, body = sale.body, legs = sale.legs, feet = sale.feet,
                addons = entry.addons }
        end
        if outfit.type and outfit.type > 0 or outfit.auxType and outfit.auxType > 0 then
            tile.creature:setOutfit(outfit)
        end
        tile.name:setText(entry.name)
        local tooltip = entry.name
        if section.id == 'outfits' then
            tile.addons:show()
            for addon = 1, 2 do
                tile.addons:getChildByIndex(addon):setOn(entry.addons == addon or entry.addons == 3)
            end
            tooltip = tooltip .. '\n' .. (entry.addons == 3 and tr('Both addons') or
                entry.addons > 0 and tr('Addon %d', entry.addons) or tr('No addons'))
        end
        tile:setTooltip(tooltip)
    end
end

-- pictures of a row
local function addItem(row, id)
    g_ui.createWidget('BazaarDetailItem', row.picture):setItemId(id)
end

local function addCreature(row, outfit)
    if outfit then
        g_ui.createWidget('BazaarDetailCreature', row.picture):setOutfit(outfit)
    end
end

local function addIcon(row, source, frame)
    local icon = g_ui.createWidget('BazaarDetailIcon', row.picture)
    icon:setImageSource(source)
    if frame then
        icon:setImageClip({ x = frame * BLESSING_SIZE, y = 0, width = BLESSING_SIZE, height = BLESSING_SIZE })
    end
end

-- one for a row whose picture says of what it is, as small as the icons of the sections
local function addSmallIcon(row, source)
    row.picture:setWidth(18)
    local icon = g_ui.createWidget('BazaarIcon', row.picture)
    icon:addAnchor(AnchorHorizontalCenter, 'parent', AnchorHorizontalCenter)
    icon:addAnchor(AnchorVerticalCenter, 'parent', AnchorVerticalCenter)
    setBazaarIcon(icon, source)
end

local function addMark(row, source, width)
    local mark = g_ui.createWidget('BazaarIcon', row.marks)
    mark:setWidth(width or 14)
    setBazaarIcon(mark, source)
    row.marks:setWidth(row.marks:getWidth() + mark:getWidth())
end

-- so many stars, and of how many
local function addStars(row, count, all)
    for i = 1, all do
        addMark(row, '/images/icons/icon-star-' .. (i <= count and 'gold' or 'inactive'), 11)
    end
end

local function addBar(row, value, all, text)
    local bar = g_ui.createWidget('BazaarDetailBar', row)
    bar:setValue(value, 0, math.max(1, all))
    bar.label:setText(text)
    -- the name ends before it
    row.value:setMarginRight(bar:getWidth() + 6)
end

local function addMod(row, vocation, id, supreme, grade)
    local wheel = modules.game_wheel
    local mod = g_ui.createWidget('BazaarDetailMod', row.mods)
    mod.icon:setImageSource('/images/game/wheel/icons-skillwheel-' .. (supreme and 'suprememods' or 'basicmods'))
    if supreme then
        wheel.SetSupremeIcon(mod.icon, id)
    else
        mod.icon:setImageClip({ x = id * 30, y = 0, width = 30, height = 30 })
    end
    local text = wheel.describeGemMod(vocation, id, supreme, grade)
    mod:setTooltip(text .. '\n' .. tr('Grade %d', grade + 1))
    return (text:gsub('\n', ', '))
end

-- Name, what is under it, what is at the right, and what the tooltip has besides the first two. A row whose note is nil
-- has no second line.
local ROWS = {
    blessing = function(row, entry)
        addIcon(row, '/game_blessing/images/blessings-icons', BLESSINGS[entry.name] or 0)
        row:setHeight(BLESSING_HEIGHT)
        row:setEnabled(entry.amount > 0)
        if entry.amount > 0 then
            addMark(row, '/images/icons/icon-yes')
        end
        return entry.name, '', entry.amount .. 'x', entry.amount > 0 and tr('Active') or tr('Not active')
    end,
    imbuement = function(row, entry)
        addIcon(row, '/images/game/imbuing/icons/' .. entry.icon)
        addMark(row, '/images/icons/icon-yes')
        return entry.name, tr('Can be applied to items')
    end,
    charm = function(row, entry)
        g_ui.createWidget('BazaarDetailCharm', row.picture).charm:setImageClip({ x = entry.id * 32, y = 0, width = 32, height = 32 })
        addStars(row, entry.grade, 3)
        local cost = entry.isMajor and tr('Charm Points spent: %s', comma_value(entry.cost)) or
            tr('Minor Charm Echoes spent: %s', comma_value(entry.cost))
        return entry.name, cost, '', tr('Grade %d', entry.grade)
    end,
    beast = function(row, entry)
        addCreature(row, raceOutfit(entry.race))
        -- the first stage is of who killed one
        local stage = math.max(0, entry.stage - 1)
        addStars(row, stage, 3)
        return entry.name, tr('Kills') .. ': ' .. comma_value(entry.kills), '', tr('Stage %d/%d', stage, 3)
    end,
    boss = function(row, entry)
        addCreature(row, raceOutfit(entry.race))
        local rank = RANKS[entry.rank] or RANKS[0]
        addMark(row, '/game_cyclopedia/images/boss/icon_' .. rank:lower(), 18)
        addStars(row, entry.stage, 3)
        return entry.name, tr(rank) .. ' | ' .. tr('Kills') .. ': ' .. comma_value(entry.kills), '', tr('Stage %d/%d', entry.stage, 3)
    end,
    gem = function(row, entry, sale)
        local id, name = modules.game_wheel.describeGem(sale.vocation, entry.quality)
        if id then
            addItem(row, id)
        end
        local texts = {}
        for i = 1, 3 do
            local mod = tonumber(entry['mod' .. i])
            if mod then
                texts[#texts + 1] = addMod(row, sale.vocation, mod, i == 3, entry['grade' .. i])
            end
        end
        row.value:setOn(true)
        return name or tr('Gem'), table.concat(texts, ' | '), entry.isActive and tr('In use') or ''
    end,
    weapon = function(row, entry)
        addItem(row, entry.id)
        local note = tr('Experience') .. ': ' .. comma_value(entry.experience) .. ' | ' .. tr('Perks') .. ': ' .. entry.perks
        addBar(row, entry.isMastered and entry.levels or entry.level, entry.levels,
            entry.isMastered and tr('Mastered') or tr('Level') .. ' ' .. entry.level .. '/' .. entry.levels)
        return bazaarItemName(entry.id), note
    end,
    area = function(row, entry)
        addSmallIcon(row, { HIGHLIGHT_ICONS, CharacterTradeHighlightCategory.CyclopediaMap, 10, 10 })
        addBar(row, entry.share, 100, entry.share .. '%')
        return entry.name
    end,
    quest = function(row, entry)
        addSmallIcon(row, '/images/icons/icon_misc')
        addMark(row, entry.isDone and '/images/icons/icon-yes' or '/images/icons/icon-cooldown-running')
        row.value:setOn(entry.isDone)
        return entry.name, nil, entry.isDone and tr('Completed') or tr('In progress')
    end,
    title = function(row, entry)
        addSmallIcon(row, '/game_cyclopedia/images/character/icon-character-titles')
        return entry.name, trServer(entry.description)
    end,
    achievement = function(row, entry)
        addSmallIcon(row, '/game_cyclopedia/images/character/icon-character-achievement')
        addStars(row, entry.grade, math.max(entry.grade, 3))
        return entry.name, trServer(entry.description), tr('Points') .. ': ' .. entry.points, tr('Grade %d', entry.grade)
    end,
    hireling = function(row, entry)
        addCreature(row, { type = entry.look, head = entry.head, body = entry.body, legs = entry.legs, feet = entry.feet })
        return entry.name, entry.isMale and tr('Male') or tr('Female'), tr('Hireling')
    end,
    job = function(row, entry)
        addSmallIcon(row, '/game_cyclopedia/images/character/icon-character-generalstats-misc')
        return tr(JOBS[entry.key] or entry.key), nil, tr('Profession')
    end,
    dress = function(row, entry)
        addSmallIcon(row, '/game_cyclopedia/images/character/icon-character-outfitsmounts')
        return entry.name, nil, (entry.amount > 1 and entry.amount .. 'x ' or '') .. tr('Outfit')
    end,
}

local function drawRows(panel, entries, sale)
    for _, entry in ipairs(entries) do
        local draw = ROWS[entry.kind]
        if draw then
            local row = g_ui.createWidget(entry.kind == 'gem' and 'BazaarGemRow' or 'BazaarDetailRow', panel)
            local name, note, value, more = draw(row, entry, sale)
            row.name:setText(name)
            row.note:setText(note or '')
            row.value:setText(value or '')
            if row.picture:getChildCount() == 0 then
                row.picture:setWidth(0)
                row.picture:setMarginLeft(0)
            end
            local lines = { name }
            for _, text in ipairs({ note or '', more or '' }) do
                if text ~= '' then
                    lines[#lines + 1] = text
                end
            end
            if #lines > 1 then
                row:setTooltip(table.concat(lines, '\n'))
            end
            if not note then
                row:setHeight(PLAIN_HEIGHT)
                row.name:setMarginTop(2)
            elseif note == '' then
                -- in the middle of the picture
                row.name:setMarginTop(11)
            end
            if row.mods then
                -- the text ends before the pictures, also of a gem that is not in use
                row.name:addAnchor(AnchorRight, 'mods', AnchorLeft)
            end
        end
    end
end

local SHAPES = { facts = drawFacts, slots = drawSlots, tiles = drawTiles, rows = drawRows }

function drawBazaarSection(section, panel, entries, sale)
    SHAPES[section.shape](panel, entries, sale, section)
end
