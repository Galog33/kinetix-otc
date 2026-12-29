-- TibiaGuildEmblem (data/styles/components/guildemblem.otui): the emblem of a guild. The server keeps it as one number,
-- a byte each for the pattern, the two outfit colours and the symbol, from the highest; 0 is no emblem at all.
--
--   emblem:setEmblem(number)
--   UIGuildEmblem.pack(pattern, first, second, symbol)     the number of an emblem
--   UIGuildEmblem.unpack(number)                           pattern, first, second, symbol
-- @docclass
UIGuildEmblem = extends(UIWidget, 'UIGuildEmblem')

-- Where the second colour goes, in twelfths of the field: { left, top, width, height }. The place in this list is the
-- number the server keeps: never change the order.
UIGuildEmblem.PATTERNS = {
    {},
    { { 6, 0, 6, 12 } },
    { { 0, 6, 12, 6 } },
    { { 6, 0, 6, 6 }, { 0, 6, 6, 6 } },
    { { 4, 0, 4, 12 } },
    { { 0, 4, 12, 4 } },
    { { 5, 0, 2, 12 }, { 0, 5, 12, 2 } },
    { { 0, 0, 12, 2 }, { 0, 10, 12, 2 }, { 0, 2, 2, 8 }, { 10, 2, 2, 8 } },
}

local RUNES = '/game_cyclopedia/images/charms/monster-bonus-effects'

-- Official pictures of 32 px, or one of a strip of them: { source, place in the strip }. The place in this list is the
-- number the server keeps (below 64): new ones go to the end.
UIGuildEmblem.SYMBOLS = {
    { '/game_bossdifficulty/images/bds_start_fight_icon_enabled' },
    { '/images/game/outfitmemorial/icon-crownsetoutfit' },
    { '/images/game/outfitmemorial/icon-goldenoutfit' },
    { '/game_taskboard/assets/images/icon-difficulty' },
    { '/images/game/prey/official/icon-prey-preycreature' },
    { '/images/game/wheel/icon-skillwheel-large' },
    { '/game_cyclopedia/images/tabs/icon-cyclopedia-iteminfo' },
    { '/game_npctrade/assets/images/icons-npcdialog', 0 },
    { '/game_taskboard/assets/images/icon-bounty-task-gold' },
    { '/game_taskboard/assets/images/icon-bounty-task-platinum' },
    { '/game_taskboard/assets/images/icon-bounty-task-silver' },
    { '/game_cyclopedia/images/tabs/icon-cyclopedia-monsterbonusinfo' },
    { '/game_cyclopedia/images/charms/icon-charms-major' },
    { '/game_cyclopedia/images/tabs/icon-cyclopedia-bossslots' },
    { '/game_forge/images/tabs/icon-fusion' },
    { '/game_npctrade/assets/images/icons-npcdialog', 3 },
    { RUNES, 0 }, { RUNES, 1 }, { RUNES, 2 }, { RUNES, 3 }, { RUNES, 4 }, { RUNES, 6 }, { RUNES, 7 }, { RUNES, 9 },
    { RUNES, 10 }, { RUNES, 11 }, { RUNES, 12 }, { RUNES, 13 }, { RUNES, 14 }, { RUNES, 17 }, { RUNES, 23 }, { RUNES, 24 },
}

-- TibiaGuildEmblemSymbol: one of these pictures alone, 0 is none
-- @docclass
UIGuildEmblemSymbol = extends(UIWidget, 'UIGuildEmblemSymbol')

local TWELFTHS = 12
local SYMBOL_SIZE = 32

function UIGuildEmblemSymbol.create()
    return UIGuildEmblemSymbol.internalCreate()
end

function UIGuildEmblemSymbol:setSymbol(number)
    local symbol = UIGuildEmblem.SYMBOLS[number]
    self:setImageSource(symbol and symbol[1] or '')
    if not symbol then
        return
    end
    local clip = { x = 0, y = 0, width = self:getImageTextureWidth(), height = self:getImageTextureHeight() }
    if symbol[2] then
        clip = { x = symbol[2] * SYMBOL_SIZE, y = 0, width = SYMBOL_SIZE, height = SYMBOL_SIZE }
    end
    self:setImageClip(clip)
    -- some are not square: they keep their shape, in the middle
    local scale = self:getWidth() / math.max(clip.width, clip.height, SYMBOL_SIZE)
    local width, height = math.floor(clip.width * scale + 0.5), math.floor(clip.height * scale + 0.5)
    self:setImageRect({ x = math.floor((self:getWidth() - width) / 2), y = math.floor((self:getHeight() - height) / 2),
        width = width, height = height })
end

function UIGuildEmblem.create()
    local emblem = UIGuildEmblem.internalCreate()
    emblem.emblem = 0
    return emblem
end

function UIGuildEmblem.pack(pattern, first, second, symbol)
    return ((pattern * 256 + first) * 256 + second) * 256 + symbol
end

function UIGuildEmblem.unpack(emblem)
    return math.floor(emblem / 0x1000000) % 256, math.floor(emblem / 0x10000) % 256, math.floor(emblem / 0x100) % 256,
        emblem % 256
end

function UIGuildEmblem:onSetup()
    self:updateLook()
end

function UIGuildEmblem:setEmblem(emblem)
    self.emblem = tonumber(emblem) or 0
    self:updateLook()
end

function UIGuildEmblem:getEmblem()
    return self.emblem
end


function UIGuildEmblem:updateLook()
    local field = self:getChildById('field')
    if not field or not self:getChildById('symbol') then
        return -- the children come after the style
    end
    field:destroyChildren()
    local pattern, first, second, symbol = UIGuildEmblem.unpack(self.emblem)
    local parts = UIGuildEmblem.PATTERNS[pattern]
    field:setVisible(parts ~= nil)
    if parts then
        field:setBackgroundColor(getOutfitColor(first))
        local unit = (self:getWidth() - 2) / TWELFTHS
        for _, part in ipairs(parts) do
            local widget = g_ui.createWidget('UIWidget', field)
            widget:setPhantom(true)
            widget:setBackgroundColor(getOutfitColor(second))
            widget:addAnchor(AnchorTop, 'parent', AnchorTop)
            widget:addAnchor(AnchorLeft, 'parent', AnchorLeft)
            widget:setMarginLeft(part[1] * unit)
            widget:setMarginTop(part[2] * unit)
            widget:setSize({ width = part[3] * unit, height = part[4] * unit })
        end
    end
    -- the symbol has its own size in the big emblem and half of it in a small one, so its pixels stay whole
    local size = self:getWidth() > SYMBOL_SIZE and SYMBOL_SIZE or SYMBOL_SIZE / 2
    local picture = self:getChildById('symbol')
    picture:setSize({ width = size, height = size })
    picture:setSymbol(parts and symbol or 0)
end
