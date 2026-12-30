-- All that a character on sale has: its card, the sections at the left, and the page of one of them that the server
-- answered. It asks as the lists do (requests.lua).

local TYPING_TIME = 400
local CARD_HEIGHT = 84

BazaarDetails = { verb = 'details' }
BazaarDetails.__index = BazaarDetails

function BazaarDetails.new(panel, ask)
    local self = setmetatable({ panel = panel, askFor = ask, page = 0, search = '' }, BazaarDetails)
    self.sections = {}
    for _, section in ipairs(BazaarSections) do
        local row = g_ui.createWidget('BazaarSectionRow', panel.sections.list)
        setBazaarIcon(row.icon, section.icon)
        row:setId(section.id)
        row:setText(tr(section.title))
        row.onClick = function() self:select(section) end
        self.sections[section.id] = row
    end
    panel.search.onTextChange = function() self:searchLater() end
    panel.pager.onTurn = function(_, page)
        self.page = page
        self:askFor()
    end
    panel.onDestroy = function() removeEvent(self.typing) end
    return self
end

function BazaarDetails:isOpen()
    return self.sale ~= nil
end

-- also when somebody bid meanwhile
function BazaarDetails:setSale(sale)
    self.sale = sale
    local card = self.panel.card
    fillBazaarCard(card, sale)
    -- only who it is and what it costs: the rest is below
    for _, name in ipairs({ 'detailsButton', 'withdrawButton', 'line', 'own', 'ownIcon', 'arguments' }) do
        card[name]:hide()
    end
    card:setHeight(CARD_HEIGHT)
    local own, isBad = bazaarOwnText(sale, isBazaarSaleOver(sale))
    self.panel.own:setText(own or '')
    self.panel.own:setOn(isBad == true)
end

function BazaarDetails:open(sale)
    self.section = nil
    self:setSale(sale)
    self.panel:show()
    self:select(BazaarSections[1])
end

function BazaarDetails:close()
    removeEvent(self.typing)
    self.sale, self.section, self.typing = nil, nil, nil
    self:empty()
    self.panel:hide()
end

function BazaarDetails:empty()
    for _, name in ipairs({ 'facts', 'slots', 'tiles', 'rows' }) do
        self.panel.frame[name]:destroyChildren()
        self.panel.frame[name]:hide()
    end
    self.panel.total:setText('')
    self.panel.pager:setPage(0, 1)
end

function BazaarDetails:select(section)
    if self.section == section then
        return
    end
    self.section, self.page, self.search = section, 0, ''
    for id, row in pairs(self.sections) do
        row:setChecked(id == section.id)
    end
    self.isResetting = true
    self.panel.search:setText('')
    self.isResetting = false
    removeEvent(self.typing)
    self.panel.search:setVisible(section.hasSearch == true)
    self:empty()
    self:askFor()
end

function BazaarDetails:searchLater()
    if self.isResetting then
        return
    end
    removeEvent(self.typing)
    self.typing = scheduleEvent(function()
        self.typing = nil
        local text = self.panel.search:getText():trim()
        if self:isOpen() and text ~= self.search then
            self.search, self.page = text, 0
            self:askFor()
        end
    end, TYPING_TIME)
end

-- nothing once it was closed
function BazaarDetails:getText()
    return self.sale and bazaarDetailsText(self.sale.id, self.section.id, self.page, self.search)
end

function BazaarDetails:setNote(text)
    local shown = self.section and self.panel.frame[self.section.shape]
    self.panel.frame.empty:setText(text)
    self.panel.frame.empty:setVisible(not shown or shown:getChildCount() == 0)
end

function BazaarDetails:show(answer)
    -- of what was looked at before
    if not self.sale or answer.id ~= self.sale.id or answer.section ~= self.section.id then
        return
    end
    self:empty()
    self.page = answer.page
    local panel = self.panel.frame[self.section.shape]
    drawBazaarSection(self.section, panel, answer.entries, self.sale)
    panel:show()
    panel.verticalScrollBar:setValue(0)
    local title = tr(self.section.title)
    self.panel.total:setText(self.section.shape == 'facts' and title or title .. ' (' .. comma_value(answer.total) .. ')')
    self.panel.pager:setPage(answer.page, answer.pages)
    self:setNote(self.search ~= '' and tr('Nothing found.') or tr('This character has none.'))
end

function BazaarDetails:updateStars()
    if self.sale then
        updateBazaarCardStar(self.panel.card)
    end
end

function BazaarDetails:updateTimes()
    if self.sale then
        updateBazaarCardTime(self.panel.card)
    end
end
