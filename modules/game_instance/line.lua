-- The line around the hunt whose copy the player is in: dashes on the ground and an outline on the minimap, with the rest darker there. The server
-- tells the tiles of an area once in a session, by rows: floor, row, first and last column.

InstanceLine = {}

local EFFECT = 61000 -- attached effects EFFECT + 1 to EFFECT + 15, one for each set of sides
local NORTH, EAST, SOUTH, WEST = 1, 2, 4, 8
local RANGE = { x = 10, y = 8 } -- tiles around the player that are looked at: a little more than what is seen
local OUTLINE_COLOR = '#ff2a2a'

local areas = {} -- number -> { rows = { [z] = { [y] = { { first, last }, ... } } }, pieces = { { z, x, y, x, y }, ... } }
local shown -- the area drawn now
local marked = {} -- key of a tile -> { position, effect id }

local function getMinimap()
    return modules.game_minimap and modules.game_minimap.getMiniMapUi and modules.game_minimap.getMiniMapUi()
end

local function has(area, x, y, z)
    local floor = area.rows[z]
    for _, run in ipairs(floor and floor[y] or {}) do
        if x >= run[1] and x <= run[2] then
            return true
        end
    end
    return false
end

-- which sides of a tile of the area are its border
local function sidesOf(area, x, y, z)
    if not has(area, x, y, z) then
        return 0
    end
    local sides = 0
    if not has(area, x, y - 1, z) then sides = sides + NORTH end
    if not has(area, x + 1, y, z) then sides = sides + EAST end
    if not has(area, x, y + 1, z) then sides = sides + SOUTH end
    if not has(area, x - 1, y, z) then sides = sides + WEST end
    return sides
end

-- the straight pieces of the border, each one as long as it can be, from corner to corner of the tiles
local function piecesOf(area)
    local pieces = {}
    for z, floor in pairs(area.rows) do
        local across, along = {}, {} -- unit sides by row and by column
        local function side(list, line, at)
            list[line] = list[line] or {}
            table.insert(list[line], at)
        end
        for y, runs in pairs(floor) do
            for _, run in ipairs(runs) do
                for x = run[1], run[2] do
                    if not has(area, x, y - 1, z) then side(across, y, x) end
                    if not has(area, x, y + 1, z) then side(across, y + 1, x) end
                end
                side(along, run[1], y)
                side(along, run[2] + 1, y)
            end
        end
        local function join(list, add)
            for line, places in pairs(list) do
                table.sort(places)
                local first, last = places[1], places[1]
                for i = 2, #places + 1 do
                    local at = places[i]
                    if at ~= last and at ~= last + 1 then
                        add(line, first, last + 1)
                        first = at
                    end
                    last = at
                end
            end
        end
        join(across, function(y, first, last) pieces[#pieces + 1] = { z, first, y, last, y } end)
        join(along, function(x, first, last) pieces[#pieces + 1] = { z, x, first, x, last } end)
    end
    return pieces
end

local function unmark(key)
    local mark = marked[key]
    marked[key] = nil
    local tile = g_map.getTile(mark.position)
    if tile then
        tile:detachEffectById(mark.id)
    end
end

function InstanceLine.init()
    for sides = 1, 15 do
        g_attachedEffects.registerByImage(EFFECT + sides, 'Instance border ' .. sides,
            '/game_instance/images/border-' .. sides)
    end
end

function InstanceLine.terminate()
    InstanceLine.forget()
    for sides = 1, 15 do
        g_attachedEffects.remove(EFFECT + sides)
    end
end

-- "z,y,first,last;..." of a part of an area; the area can be drawn once all of its parts came
function InstanceLine.read(number, part, parts, text)
    local area = areas[number]
    if part == 1 or not area then
        area = { rows = {}, came = 0 }
        areas[number] = area
    end
    for z, y, first, last in text:gmatch('(%d+),(%d+),(%d+),(%d+)') do
        z, y = tonumber(z), tonumber(y)
        area.rows[z] = area.rows[z] or {}
        area.rows[z][y] = area.rows[z][y] or {}
        table.insert(area.rows[z][y], { tonumber(first), tonumber(last) })
    end
    area.came = area.came + 1
    if area.came == parts then
        area.pieces = piecesOf(area)
    end
end

-- marks the ground around the player; tiles that went out of sight were already dropped by the map
function InstanceLine.follow()
    local player = g_game.getLocalPlayer()
    local here = shown and player and player:getPosition()
    if not here then
        return
    end
    for key, mark in pairs(marked) do
        local at = mark.position
        if at.z ~= here.z or math.abs(at.x - here.x) > RANGE.x or math.abs(at.y - here.y) > RANGE.y then
            unmark(key)
        end
    end
    for y = here.y - RANGE.y, here.y + RANGE.y do
        for x = here.x - RANGE.x, here.x + RANGE.x do
            local sides = sidesOf(shown, x, y, here.z)
            local position = { x = x, y = y, z = here.z }
            local tile = sides > 0 and g_map.getTile(position)
            if tile and not tile:getAttachedEffectById(EFFECT + sides) then
                local effect = g_attachedEffects.getById(EFFECT + sides)
                if effect then
                    -- the handlers of the outfits' effects ask the owner for things that a tile does not have
                    effect.onAttach = function() end
                    effect.onDetach = function() end
                    tile:attachEffect(effect)
                    marked[x .. ',' .. y] = { position = position, id = EFFECT + sides }
                end
            end
        end
    end
end

function InstanceLine.show(number)
    local area = areas[number]
    if not area or not area.pieces then
        return InstanceLine.hide()
    end
    if shown ~= area then
        InstanceLine.hide()
        shown = area
        local minimap = getMinimap()
        if minimap and minimap.addOutline then
            minimap:setOutlineColor(OUTLINE_COLOR)
            for _, piece in ipairs(area.pieces) do
                minimap:addOutline(unpack(piece))
            end
            for z, floor in pairs(minimap.addOutlinedRow and area.rows or {}) do
                for y, runs in pairs(floor) do
                    for _, run in ipairs(runs) do
                        minimap:addOutlinedRow(z, y, run[1], run[2])
                    end
                end
            end
        end
    end
    InstanceLine.follow()
end

function InstanceLine.hide()
    if not shown then
        return
    end
    shown = nil
    for key in pairs(table.copy(marked)) do
        unmark(key)
    end
    local minimap = getMinimap()
    if minimap and minimap.clearOutline then
        minimap:clearOutline()
    end
end

-- another session is told the areas again
function InstanceLine.forget()
    InstanceLine.hide()
    areas = {}
end
