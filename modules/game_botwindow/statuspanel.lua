-- Status panel: small window of the side bars that tells what the bot is doing and why it is not.
BotStatusPanel = {}

local panel

local function setRow(id, name, value)
    local row = panel.contentsPanel[id]
    row.name:setText(tr(name))
    row.value:setText(value)
    row:setTooltip(value)
end

function BotStatusPanel.setup()
    panel = g_ui.loadUI('status')
    panel:setTranslatedCaption('Bot Status')
    panel:disableResize()
    panel:setup()
    panel:close(true) -- closed until the character opens it
end

function BotStatusPanel.online()
    panel:setupOnStart()
    panel:unlock(true)
end

function BotStatusPanel.offline()
    panel:setParent(nil, true)
end

function BotStatusPanel.isVisible()
    return panel ~= nil and panel:getParent() ~= nil and panel:isExplicitlyVisible()
end

function BotStatusPanel.toggle()
    if BotStatusPanel.isVisible() then
        panel:close()
        return
    end
    if not panel:getParent() then
        local column = modules.game_interface.findContentPanelAvailable(panel, panel:getMinimumHeight())
        if not column then return end
        column:addChild(panel)
    end
    panel:open()
end

-- state: text of the Status box of the window; problem: translated reason of the first row that cannot act, or nil
function BotStatusPanel.refresh(state, profileName, problem)
    if not BotStatusPanel.isVisible() then return end
    setRow('state', 'State:', state)
    setRow('profile', 'Profile:', profileName)
    local target = g_game.getAttackingCreature()
    setRow('target', 'Attack:', target and target:getName() or '-')
    setRow('route', 'Cavebot:', BotCavebot.describe())
    setRow('last', 'Last:', BotEngine.lastAction or '-')
    setRow('problem', 'Problem:', problem or '-')
end

function BotStatusPanel.terminate()
    if panel then
        panel:destroy()
        panel = nil
    end
end
