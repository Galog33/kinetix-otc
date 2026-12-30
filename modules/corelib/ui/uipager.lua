-- @docclass
-- KinetixPager (data/styles/components/pager.otui): the buttons that turn the pages of a list that the server sends one
-- page at a time. pager:setPage(page, pages) shows where the list is, from zero, and pager.onTurn(pager, page) is told
-- where the player wants to go. It hides itself with a single page, unless the style has "&alwaysShown: true".
UIPager = extends(UIWidget, 'UIPager')

function UIPager.create()
    local pager = UIPager.internalCreate()
    pager:setFocusable(false)
    pager.page, pager.pages = 0, 1
    return pager
end

function UIPager:onSetup()
    self.first.onClick = function() self:turnTo(0) end
    self.back.onClick = function() self:turnTo(self.page - 1) end
    self.forward.onClick = function() self:turnTo(self.page + 1) end
    self.last.onClick = function() self:turnTo(self.pages - 1) end
    if self.alwaysShown then
        self:setPage(0, 1)
    end
end

function UIPager:turnTo(page)
    signalcall(self.onTurn, self, math.max(0, math.min(page, self.pages - 1)))
end

function UIPager:setPage(page, pages)
    self.page, self.pages = page, math.max(1, pages)
    self:setVisible(self.pages > 1 or self.alwaysShown == true)
    self.label:setText(string.format('%d / %d', page + 1, self.pages))
    self.first:setEnabled(page > 0)
    self.back:setEnabled(page > 0)
    self.forward:setEnabled(page < self.pages - 1)
    self.last:setEnabled(page < self.pages - 1)
end
