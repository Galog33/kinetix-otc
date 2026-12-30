-- A text filled by the client leaves the caret at its end, as the TextInput of the official client: a window that opens
-- with a filled field is ready to go on typing. Typing does not pass here (the engine moves the caret itself). While the
-- user is in the middle of the text the caret stays (a field that corrects what was typed), and an area of several lines
-- keeps showing its beginning.
function UITextEdit:setText(text, dontFireLuaCall)
    local toEnd = not self:isMultiline() and self:isEditable() and
        (not self:isActive() or self:getCursorPos() >= #self:getText())
    UIWidget.setText(self, text, dontFireLuaCall or false)
    -- onTextChange may have closed the window
    if toEnd and not self:isDestroyed() then
        self:setCursorPos(-1, true)
    end
end

function UITextEdit:onStyleApply(styleName, styleNode)
    -- "scroll-bar: true": own bar, as TibiaScrollView (modules/corelib/ui/uiscrollarea.lua)
    local own = OwnScrollBar.readStyle(self, styleNode)
    for name, value in pairs(styleNode) do
        if name == 'vertical-scrollbar' and own then
            -- the id of the own bar
        elseif name == 'vertical-scrollbar' then
            addEvent(function()
                -- the widget may be gone before the event runs
                if not self:isDestroyed() and self:getParent() then
                    self:setVerticalScrollBar(self:getParent():getChildById(value))
                end
            end)
        elseif name == 'horizontal-scrollbar' then
            addEvent(function()
                -- the widget may be gone before the event runs
                if not self:isDestroyed() and self:getParent() then
                    self:setHorizontalScrollBar(self:getParent():getChildById(value))
                end
            end)
        end
    end
    OwnScrollBar.create(self)
end

function UITextEdit:onVisibilityChange(visible)
    OwnScrollBar.onVisibilityChange(self, visible)
end

function UITextEdit:onDestroy()
    OwnScrollBar.onDestroy(self)
end

function UITextEdit:onMouseWheel(mousePos, mouseWheel)
    if self.verticalScrollBar and self:isMultiline() then
        if mouseWheel == MouseWheelUp then
            self.verticalScrollBar:decrement()
        else
            self.verticalScrollBar:increment()
        end
        return true
    elseif self.horizontalScrollBar then
        if mouseWheel == MouseWheelUp then
            self.horizontalScrollBar:increment()
        else
            self.horizontalScrollBar:decrement()
        end
        return true
    end
end

function UITextEdit:onTextAreaUpdate(virtualOffset, virtualSize, totalSize)
    self:updateScrollBars()
end

function UITextEdit:setVerticalScrollBar(scrollbar)
    self.verticalScrollBar = scrollbar
    self.verticalScrollBar.onValueChange = function(scrollbar, value)
        local virtualOffset = self:getTextVirtualOffset()
        virtualOffset.y = value
        self:setTextVirtualOffset(virtualOffset)
    end
    self:updateScrollBars()
end

function UITextEdit:setHorizontalScrollBar(scrollbar)
    self.horizontalScrollBar = scrollbar
    self.horizontalScrollBar.onValueChange = function(scrollbar, value)
        local virtualOffset = self:getTextVirtualOffset()
        virtualOffset.x = value
        self:setTextVirtualOffset(virtualOffset)
    end
    self:updateScrollBars()
end

function UITextEdit:updateScrollBars()
    local scrollSize = self:getTextTotalSize()
    local scrollWidth = math.max(scrollSize.width - self:getTextVirtualSize().width, 0)
    local scrollHeight = math.max(scrollSize.height - self:getTextVirtualSize().height, 0)

    local scrollbar = self.verticalScrollBar
    if scrollbar then
        scrollbar:setMinimum(0)
        scrollbar:setMaximum(scrollHeight)
        scrollbar:setValue(self:getTextVirtualOffset().y)
    end

    local scrollbar = self.horizontalScrollBar
    if scrollbar then
        scrollbar:setMinimum(0)
        scrollbar:setMaximum(scrollWidth)
        scrollbar:setValue(self:getTextVirtualOffset().x)
    end

end

-- todo: ontext change, focus to cursor
