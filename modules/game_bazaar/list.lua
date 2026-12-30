-- A tab with sales: the filters at the left, and the page that the server answered. Two of them look the same: who is on
-- sale now and who was not long ago.

local TYPING_TIME = 400 -- what is typed is asked for when the player stops

-- the words of the server, and how each is called
local ORDERS = { { 'end', 'Auction End' }, { 'start', 'Auction Start' }, { 'price', 'Price' }, { 'level', 'Level' },
    { 'name', 'Name' } }
local ENDINGS = { { 'any', 'Any' }, { 'sold', 'Sold' }, { 'unsold', 'Not sold' }, { 'processing', 'Processing' },
    { 'cancelled', 'Cancelled' } }
-- without the promotion, as the server numbers them
local VOCATIONS = { 4, 3, 1, 2, 9, 0 }
-- the magic level has its own row
local SKILLS = { 'Fist Fighting', 'Club Fighting', 'Sword Fighting', 'Axe Fighting', 'Distance Fighting', 'Shielding',
    'Fishing' }
-- the icon of each row and what it says
local ROWS = {
    ending = { '/images/icons/icon-cooldown-finished', 'How the auction ended.' },
    vocation = { '/images/icons/icon_players', 'The promoted ones are found too.' },
    level = { '/images/icons/icon_experience', 'Levels to look for. An empty field is no limit.' },
    price = { '/images/icons/icon-tibiacointransferable', 'The current bid, or the lowest one if nobody has bid, in Tibia Coins.' },
    skill = { '/images/icons/icon_sword', 'Choose a skill to look for its level.' },
    skillLevel = { { '/game_charactertrade/images/icons-charactertrade-highlights', 0, 10, 10 }, 'The level of the skill chosen above.' },
    magic = { '/images/icons/icon_magic', 'Magic levels to look for.' },
    charm = { '/game_cyclopedia/images/charms/charm-points', 'All the Charm Points the character has earned, spent or not.' },
    boss = { '/images/icons/icon-bosstiarytracker-widget', 'All the Boss Points the character has earned.' },
}
-- a row, how it is called and its longest number
local RANGES = { { 'level', 'Level', 5 }, { 'price', 'Price', 9 }, { 'skillLevel', 'Skill Range', 3 },
    { 'magic', 'Magic Level', 3 }, { 'charm', 'Charm Points', 6 }, { 'boss', 'Boss Points', 6 } }

BazaarList = setmetatable({ note = 'No auctions found.' }, { __index = BazaarShelf })
BazaarList.__index = BazaarList

local function fillCombo(combo, options)
    for _, option in ipairs(options) do
        combo:addOption(tr(option[2]), option[1])
    end
end

local function chosen(combo)
    local option = combo:getCurrentOption()
    return option and option.data
end

-- verb: 'list' or 'history'; ask(self) is told when another page is wanted
function BazaarList.new(panel, verb, ask)
    local self = setmetatable({ panel = panel, verb = verb, isPast = verb == 'history', page = 0 }, BazaarList)
    self.rows = panel.filters.rows
    self:createChoices()
    self:createRanges()
    self.search = panel:recursiveGetChildById('search')
    self.search.onTextChange = function() self:changeLater() end
    panel.filters.clearButton.onClick = function() self:clear() end
    self:connectPager(ask)
    panel.onDestroy = function() removeEvent(self.typing) end
    self:reset()
    return self
end

function BazaarList:createChoices()
    local rows, panel = self.rows, self.panel
    rows.ending.label:setText(tr('Status') .. ':')
    fillCombo(rows.ending.choice, ENDINGS)
    rows.ending:setVisible(self.isPast)
    -- the server does not look for what someone who was sold has now
    rows.searchBy:setVisible(not self.isPast)
    self.searchBy = UIRadioGroup.create()
    self.searchBy:addWidget(rows.searchBy.byName)
    self.searchBy:addWidget(rows.searchBy.byItem)

    rows.vocation.label:setText(tr('Vocation') .. ':')
    rows.vocation.choice:addOption(tr('Any'))
    for _, vocation in ipairs(VOCATIONS) do
        rows.vocation.choice:addOption(tr(VocationNames[vocation]), vocation)
    end
    rows.skill.label:setText(tr('Skill') .. ':')
    rows.skill.choice:addOption(tr('Any'))
    for number, name in ipairs(SKILLS) do
        rows.skill.choice:addOption(tr(name), number)
    end
    for name, row in pairs(ROWS) do
        setBazaarIcon(rows[name].icon, row[1])
        rows[name]:setTooltip(tr(row[2]))
    end
    fillCombo(panel.order, ORDERS)
    fillCombo(panel.direction, { { false, 'Ascending' }, { true, 'Descending' } })

    local function onChange() self:change() end
    for _, combo in ipairs({ rows.ending.choice, rows.vocation.choice, rows.skill.choice, panel.order, panel.direction }) do
        combo.onOptionChange = onChange
    end
    self.searchBy.onSelectionChange = function()
        if self.search:getText() ~= '' then
            self:change()
        end
    end
end

function BazaarList:createRanges()
    for _, range in ipairs(RANGES) do
        local row = self.rows[range[1]]
        row.label:setText(tr(range[2]) .. ':')
        for _, field in ipairs({ row.from, row.to }) do
            field:setValidCharacters('0123456789')
            field:setMaxLength(range[3])
            field.onTextChange = function() self:changeLater() end
        end
    end
end

-- everything as it is at first, without asking
function BazaarList:reset()
    self.isResetting = true
    local rows, panel = self.rows, self.panel
    self.search:setText('')
    self.searchBy:selectWidget(rows.searchBy.byName)
    for _, row in ipairs({ rows.ending, rows.vocation, rows.skill }) do
        row.choice:setCurrentIndex(1)
    end
    for _, range in ipairs(RANGES) do
        rows[range[1]].from:setText('')
        rows[range[1]].to:setText('')
    end
    panel.order:setCurrentIndex(1)
    -- who ends first, or who ended last
    panel.direction:setCurrentIndex(self.isPast and 2 or 1)
    self.isResetting = false
    self:checkFields()
end

function BazaarList:clear()
    self:reset()
    self:change()
end

-- whether what is in the fields makes sense; a skill is needed for its level
function BazaarList:checkFields()
    local isRight = true
    for _, range in ipairs(RANGES) do
        local row = self.rows[range[1]]
        local from, to = tonumber(row.from:getText()) or 0, tonumber(row.to:getText()) or 0
        local isWrong = to > 0 and from > to
        for _, field in ipairs({ row.from, row.to }) do
            field:setOn(isWrong)
            field:setTooltip(isWrong and tr('The first number is higher than the second.') or '')
        end
        isRight = isRight and not isWrong
    end
    local hasSkill = chosen(self.rows.skill.choice) ~= nil
    self.rows.skillLevel.from:setEnabled(hasSkill)
    self.rows.skillLevel.to:setEnabled(hasSkill)
    return isRight
end

function BazaarList:changeLater()
    if self.isResetting then
        return
    end
    removeEvent(self.typing)
    self.typing = scheduleEvent(function() self:change() end, TYPING_TIME)
end

function BazaarList:change()
    if self.isResetting then
        return
    end
    removeEvent(self.typing)
    self.typing = nil
    if self:checkFields() then
        self.page, self.toTop = 0, true
        self:askFor()
    end
end

function BazaarList:getFilter()
    local rows, panel = self.rows, self.panel
    local filter = {
        order = chosen(panel.order),
        descending = chosen(panel.direction),
        vocation = chosen(rows.vocation.choice),
        skill = chosen(rows.skill.choice),
        byItem = not self.isPast and self.searchBy:getSelectedWidget() == rows.searchBy.byItem,
        search = self.search:getText():trim(),
    }
    for _, range in ipairs(RANGES) do
        local row = rows[range[1]]
        filter[range[1]] = { tonumber(row.from:getText()) or 0, tonumber(row.to:getText()) or 0 }
    end
    if not filter.skill then
        filter.skillLevel = nil
    end
    return filter
end

-- the request for the page it is on
function BazaarList:getText()
    if self.isPast then
        return bazaarHistoryText(self.page, chosen(self.rows.ending.choice), self:getFilter())
    end
    return bazaarListText(self.page, self:getFilter())
end
