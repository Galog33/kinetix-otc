-- @docclass
-- TibiaAnalyserSection (data/styles/components/analysersection.otui): title, optional arrow that collapses, rows and a
-- separator. setEntries keeps the rows that are still in the list, so a tooltip or the scroll does not jump each second.
UIAnalyserSection = extends(UIWidget, 'UIAnalyserSection')

local ROW_HEIGHT = 16
local ROW_HEIGHT_TIMED = 30

function UIAnalyserSection.create()
    local section = UIAnalyserSection.internalCreate()
    section.collapsible = false
    section.collapsed = false
    section.emptyText = nil
    return section
end

function UIAnalyserSection:setTitle(text)
    self.header.title:setText(text)
end

function UIAnalyserSection:setCollapsible(collapsible)
    self.collapsible = collapsible
    self.header.arrow:setVisible(collapsible)
    self.header:setPhantom(not collapsible)
end

-- silent: state read from the saved file, the screen is not told
function UIAnalyserSection:setCollapsed(collapsed, silent)
    collapsed = collapsed == true
    if self.collapsed == collapsed then
        return
    end
    self.collapsed = collapsed
    self.header.arrow:setOn(collapsed)
    self.rows:setVisible(not collapsed)
    if not silent then
        signalcall(self.onCollapsedChange, self, collapsed)
    end
end

function UIAnalyserSection:isCollapsed()
    return self.collapsed
end

function UIAnalyserSection:toggleCollapsed()
    if self.collapsible then
        self:setCollapsed(not self.collapsed)
    end
end

-- text of the only row while the section has no entries (nil: no row), in English: it is translated when it is drawn
function UIAnalyserSection:setEmptyText(text)
    self.emptyText = text
end

local function updateRow(row, entry)
    local slot = row.iconSlot
    local hasIcon = entry.icon ~= nil or (entry.itemId or 0) > 0
    slot:setWidth(hasIcon and 12 or 0)
    slot:setMarginLeft(hasIcon and 3 or 0)
    slot.item:setVisible((entry.itemId or 0) > 0)
    slot.image:setVisible(entry.icon ~= nil)
    if (entry.itemId or 0) > 0 then
        slot.item:setItemId(entry.itemId)
    elseif entry.icon then
        slot.image:setImageSource(entry.icon)
    end

    row.entryName:setText(entry.name)
    row.entryValue:setText(entry.value or '')
    local timed = entry.time ~= nil
    row.entryTime:setVisible(timed)
    row.entryBar:setVisible(timed)
    if timed then
        row.entryTime:setText(entry.time)
        row.entryBar:setPercent(math.max(0, math.min(100, entry.percent or 100)))
    end
    row:setHeight(timed and ROW_HEIGHT_TIMED or ROW_HEIGHT)
    if entry.tooltip then
        row:setTooltip(entry.tooltip)
    else
        row:removeTooltip()
    end
end

-- entries: { key, name, value, icon (image) or itemId, time (text), percent, tooltip }, in the order of the rows
function UIAnalyserSection:setEntries(entries)
    if #entries == 0 and self.emptyText then
        entries = { { key = 'empty', name = tr(self.emptyText) } }
    end
    local used = {}
    for index, entry in ipairs(entries) do
        local id = 'entry_' .. entry.key
        used[id] = true
        local row = self.rows:getChildById(id)
        if not row then
            row = g_ui.createWidget('TibiaAnalyserEntry', self.rows)
            row:setId(id)
        end
        updateRow(row, entry)
        if self.rows:getChildIndex(row) ~= index then
            self.rows:moveChildToIndex(row, index)
        end
    end
    for _, row in ipairs(self.rows:getChildren()) do
        if not used[row:getId()] then
            row:destroy()
        end
    end
end
