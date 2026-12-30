local iconTopMenu = nil

-- EnergyBar.qml: the fill image is cut at the part that is left, never squeezed, and disappears at zero
local function setEnergy(energy, value, maxValue)
    energy.text:setText(value)
    local whole = energy.total:getWidth()
    local width = maxValue > 0 and math.floor(whole * math.max(0, math.min(1, value / maxValue)) + 0.5) or 0
    energy.current.fill:setWidth(whole)
    energy.current:setWidth(width)
    energy.current:setVisible(width > 0)
end

local function healthManaEvent()
    local player = g_game.getLocalPlayer()
    if not player then
        return
    end

    setEnergy(healthManaController.ui.health, player:getHealth(), player:getMaxHealth())
    setEnergy(healthManaController.ui.mana, player:getMana(), player:getMaxMana())
end

local SHOW_SETTING = 'show_side_status_bars'

function isStatusBarsShown()
    return g_settings.getBoolean(SHOW_SETTING)
end

local function refreshVisibility()
    -- in the extended view the panel is controlled by its top menu button
    if iconTopMenu or not healthManaController.ui then
        return
    end
    healthManaController.ui:setVisible(isStatusBarsShown())
    if modules.game_mainpanel then
        modules.game_mainpanel.reloadMainPanelSizes()
    end
end

function setStatusBarsShown(value)
    g_settings.set(SHOW_SETTING, value)
    refreshVisibility()
    -- keep Options > HUD in sync when changed from the status bar menu
    if modules.game_healthcircle and modules.game_healthcircle.refreshSideStatusBarsState then
        modules.game_healthcircle.refreshSideStatusBarsState()
    end
end

healthManaController = Controller:new()
healthManaController:setUI('healthinfo', modules.game_interface.getMainRightPanel())

function healthManaController:onInit()
end

function healthManaController:onTerminate()
    if iconTopMenu then
        iconTopMenu:destroy()
        iconTopMenu = nil
    end
end

function healthManaController:onGameStart()
    refreshVisibility()
    healthManaController:registerEvents(LocalPlayer, {
        onHealthChange = healthManaEvent,
        onManaChange = healthManaEvent
    }):execute()
end

function extendedView(extendedView)
    if extendedView then
        if not iconTopMenu then
            iconTopMenu = modules.client_topmenu.addTopRightToggleButton('healthMana', tr('Show health'),
                '/images/topbuttons/healthinfo', toggle)
            iconTopMenu:setOn(healthManaController.ui:isVisible())
            healthManaController.ui:setBorderColor('black')
            healthManaController.ui:setBorderWidth(2)
        end
    else
        if iconTopMenu then
            iconTopMenu:destroy()
            iconTopMenu = nil
        end
        healthManaController.ui:setBorderColor('alpha')
        healthManaController.ui:setBorderWidth(0)
        local mainRightPanel = modules.game_interface.getMainRightPanel()
        if not mainRightPanel:hasChild(healthManaController.ui) then
            mainRightPanel:insertChild(2, healthManaController.ui)
        end
        healthManaController.ui:setVisible(isStatusBarsShown())
    end
    healthManaController.ui:setFreeMoving(extendedView)
end

function toggle()
    if iconTopMenu:isOn() then
        healthManaController.ui:hide()
        iconTopMenu:setOn(false)
    else
        healthManaController.ui:show()
        iconTopMenu:setOn(true)
    end
end
