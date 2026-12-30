-- A tab with cards of sales that the server sends one page at a time. By itself it is a tab about the player: what they
-- bid for, sell or watch. The lists with filters (list.lua) come on top of it.

local NOTES = {
    bids = 'You have not bid for any character.',
    mine = 'You have no auctions of the last 30 days.',
    watched = 'You are not watching any auction. Use the star of an auction to follow it here.',
}

BazaarShelf = {}
BazaarShelf.__index = BazaarShelf

-- verb: 'bids', 'mine' or 'watched'; ask(self) is told when another page is wanted
function BazaarShelf.new(panel, verb, ask)
    local self = setmetatable({ panel = panel, verb = verb, note = NOTES[verb], page = 0 }, BazaarShelf)
    self:connectPager(ask)
    return self
end

function BazaarShelf:connectPager(ask)
    self.askFor = ask
    self.panel.pager.onTurn = function(_, page)
        self.page, self.toTop = page, true
        self:askFor()
    end
end

function BazaarShelf:getText()
    return WindowText.request(self.verb, self.page)
end

-- while it waits for the first answer, and when there is none
function BazaarShelf:setNote(text)
    self.panel.frame.empty:setText(text)
    self.panel.frame.empty:setVisible(self.panel.frame.list:getChildCount() == 0)
end

-- The cards are used again: every few seconds the same characters come with another bid.
function BazaarShelf:show(answer)
    local list = self.panel.frame.list
    self.page = answer.page
    for _ = #answer.entries + 1, list:getChildCount() do
        list:getChildByIndex(#answer.entries + 1):destroy()
    end
    for i, sale in ipairs(answer.entries) do
        fillBazaarCard(list:getChildByIndex(i) or g_ui.createWidget('BazaarCard', list), sale)
    end
    self.panel.total:setText(tr('Results: %s', comma_value(answer.total)))
    self.panel.pager:setPage(answer.page, answer.pages)
    self:setNote(tr(self.note))
    if self.toTop then
        self.toTop = false
        list.verticalScrollBar:setValue(0)
    end
end

function BazaarShelf:updateTimes()
    for _, card in ipairs(self.panel.frame.list:getChildren()) do
        updateBazaarCardTime(card)
    end
end

function BazaarShelf:updateStars()
    for _, card in ipairs(self.panel.frame.list:getChildren()) do
        updateBazaarCardStar(card)
    end
end
