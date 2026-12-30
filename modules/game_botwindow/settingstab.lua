-- Settings tab: the shortcuts of the bot with their keys. The other boxes only have buttons (settings.otui).
BotSettingsTab = {}

local page

-- actions: list of { category, name }, in the order shown
function BotSettingsTab.setup(widget, actions)
    page = widget
    page.keysBox.keys:destroyChildren()
    for _, action in ipairs(actions) do
        local row = g_ui.createWidget('BotKeyRow', page.keysBox.keys)
        row.action = action
    end
end

function BotSettingsTab.keyText(category, name)
    local key = Keybind.getKeybindKeys(category, name).primary
    key = key and tostring(key) or ''
    return key ~= '' and key or nil
end

function BotSettingsTab.refreshKeys()
    if not page then return end
    for _, row in ipairs(page.keysBox.keys:getChildren()) do
        local category, name = unpack(row.action)
        local key = BotSettingsTab.keyText(category, name)
        row.label:setText(tr(name))
        row.value:setText(key or tr('None'))
        row.value:setOn(key == nil)
    end
end

function BotSettingsTab.terminate()
    page = nil
end
