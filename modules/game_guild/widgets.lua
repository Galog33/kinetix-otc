-- small helpers of the tabs

-- a table filled from the pages of the server, with the buttons that turn them
-- options: columns, rowHeight, cells(entry, index), onSelect(entry), menu(entry), ask(page), empty
GuildList = {}
GuildList.__index = GuildList

function GuildList.new(tableView, pager, options)
    local self = setmetatable({ view = tableView, pager = pager, options = options, page = 0, pages = 1, entries = {} },
        GuildList)
    local columns = {}
    for i, column in ipairs(options.columns) do
        columns[i] = {}
        for key, value in pairs(column) do
            columns[i][key] = value
        end
        columns[i].text = column.text and tr(column.text) or ''
    end
    tableView:setColumns(columns)
    -- the server sorts: it knows all the pages
    tableView.sort = function() end
    tableView.onSelectionChange = function(_, row)
        if options.onSelect then
            options.onSelect(self:getSelected())
        end
    end
    if pager then
        pager.first.onClick = function() self:turnTo(0) end
        pager.back.onClick = function() self:turnTo(self.page - 1) end
        pager.forward.onClick = function() self:turnTo(self.page + 1) end
        pager.last.onClick = function() self:turnTo(self.pages - 1) end
    end
    self:updatePager(0)
    return self
end

function GuildList:turnTo(page)
    self.page = math.max(0, math.min(page, self.pages - 1))
    self.toTop = true
    self:ask()
end

function GuildList:ask()
    if self.options.ask then
        self.options.ask(self.page)
    end
end

function GuildList:updatePager(total)
    if not self.pager then
        return
    end
    self.pager:setVisible(self.pages > 1)
    self.pager.label:setText(string.format('%d / %d', self.page + 1, self.pages))
    self.pager.first:setEnabled(self.page > 0)
    self.pager.back:setEnabled(self.page > 0)
    self.pager.forward:setEnabled(self.page < self.pages - 1)
    self.pager.last:setEnabled(self.page < self.pages - 1)
end

function GuildList:getSelected()
    local row = self.view.selectedRow
    return row and row.entry
end

-- keeps the chosen entry and the place of the bar while the same page only changes
function GuildList:show(list)
    local chosen = self:getSelected()
    self.page, self.pages, self.total = list.page or 0, math.max(1, list.pages or 1), list.total or #list.entries
    self.entries = list.entries
    local bar = self.view.data.verticalScrollBar
    local position = bar and bar:getValue() or 0
    self.view:selectRow(nil)
    self.view:clearData()
    local again
    for i, entry in ipairs(list.entries) do
        local row = self.view:addRow(self.options.cells(entry, i), self.options.rowHeight)
        row.entry = entry
        for _, cell in ipairs(row:getChildren()) do
            local emblem = cell:getChildById('emblem')
            if emblem then
                emblem:setEmblem(entry.emblem)
            end
        end
        if self.options.dimmed and self.options.dimmed(entry) then
            self.view:setRowDimmed(row, true)
        end
        if self.options.tooltip then
            row:setTooltip(self.options.tooltip(entry) or '')
        end
        row.onMouseRelease = function(widget, position, button)
            if button == MouseRightButton and self.options.menu and widget:containsPoint(position) then
                self.view:selectRow(widget)
                showGuildMenu(self.options.menu(entry))
                return true
            end
        end
        row.onDoubleClick = function()
            if self.options.open then
                self.options.open(entry)
                return true
            end
        end
        if chosen and chosen.id and chosen.id == entry.id then
            again = row
        end
    end
    self.view:selectRow(again)
    if self.options.onSelect then
        self.options.onSelect(self:getSelected())
    end
    if self.toTop then
        self.view:scrollToTop()
        self.toTop = false
    elseif bar then
        bar:setValue(position)
    end
    self:updatePager()
    local empty = self.view:getParent():getChildById(self.view:getId() .. 'Empty')
    if empty then
        empty:setVisible(#list.entries == 0)
    end
end

function GuildList:clear()
    self.toTop = true
    self:show({ page = 0, pages = 1, total = 0, entries = {} })
end

-- options: { text, callback, disabled } or '-'
function showGuildMenu(options)
    if not options or #options == 0 then
        return
    end
    local menu = g_ui.createWidget('PopupMenu')
    menu:setGameMenu(true)
    for _, option in ipairs(options) do
        if option == '-' then
            menu:addSeparator()
        else
            menu:addOption(option[1], option[2], nil, option[3])
        end
    end
    menu:display()
end

-- a cell with the emblem of the entry (GuildList:show puts it there), for rows of EMBLEM_ROW
EMBLEM_ROW = 28

function emblemCell()
    return { text = '', style = 'GuildEmblemCell' }
end

-- only digits, up to a maximum; empty is 0
function setupGoldField(field, maximum)
    field:setValidCharacters('0123456789')
    field:setMaxLength(#string.format('%.0f', maximum))
    field.onTextChange = function(widget, text)
        if (tonumber(text) or 0) > maximum then
            widget:setText(string.format('%.0f', maximum))
        end
        signalcall(widget.onGoldChange, widget)
    end
    field.getGold = function(widget)
        return tonumber(widget:getText()) or 0
    end
end

-- what is typed is asked for when the player stops
function delayedSearch(field, callback)
    field.onTextChange = function(widget)
        removeEvent(widget.searchEvent)
        widget.searchEvent = scheduleEvent(function()
            widget.searchEvent = nil
            callback(widget:getText())
        end, 400)
    end
    field.onDestroy = function(widget)
        removeEvent(widget.searchEvent)
    end
end

function trimmed(text)
    return (text:gsub('^%s+', ''):gsub('%s+$', ''))
end

function onlyLeader()
    return not isLeader() and tr('Only the leader of the guild may do this.') or nil
end

function onlyOfficers()
    return not isOfficer() and tr('Only the leader and the vice leaders of the guild may do this.') or nil
end
