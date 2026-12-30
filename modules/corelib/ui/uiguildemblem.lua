-- TibiaGuildEmblem (data/styles/components/guildemblem.otui): the emblem of a guild. The server keeps it as one number,
-- a byte each for the pattern, the two outfit colours and the symbol, from the highest; 0 is no emblem at all.
--
--   emblem:setEmblem(number)
--   UIGuildEmblem.pack(pattern, first, second, symbol)     the number of an emblem
--   UIGuildEmblem.unpack(number)                           pattern, first, second, symbol
-- @docclass
UIGuildEmblem = extends(UIWidget, 'UIGuildEmblem')

-- How many patterns there are in PATTERNS_IMAGE, a strip of white pictures of 48 px: the first colour is the ground,
-- the second one tints the picture. The place in the strip is the number the server keeps: new ones go to the end.
UIGuildEmblem.PATTERNS = 20

local PATTERNS_IMAGE = '/images/game/guild/patterns'
local FIGURES = '/images/game/guild/figures'
local RUNES = '/game_cyclopedia/images/charms/monster-bonus-effects'

-- Official pictures of 32 px, or one of a strip of them: { source, place in the strip, size }. Those of FIGURES are ours,
-- as large as the emblem. The place in this list is the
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
    { FIGURES, 0, 48 }, { FIGURES, 1, 48 }, { FIGURES, 2, 48 }, { FIGURES, 3, 48 }, { FIGURES, 4, 48 }, { FIGURES, 5, 48 },
    { FIGURES, 6, 48 }, { FIGURES, 7, 48 }, { FIGURES, 8, 48 }, { FIGURES, 9, 48 }, { FIGURES, 10, 48 }, { FIGURES, 11, 48 },
    { FIGURES, 12, 48 }, { FIGURES, 13, 48 },
}

-- The first of FIGURES in the list, and what they show.
UIGuildEmblem.FIRST_FIGURE = 33
UIGuildEmblem.FIGURES = { 'Lion', 'Dragon', 'Wolf', 'Eagle', 'Phoenix', 'Skull', 'Swords', 'Axes', 'Hammer', 'Crown', 'Tower',
    'Tree', 'Sun', 'Moon' }

-- TibiaGuildEmblemSymbol: one of these pictures alone, 0 is none
-- @docclass
UIGuildEmblemSymbol = extends(UIWidget, 'UIGuildEmblemSymbol')

local SYMBOL_SIZE = 32
local FIELD_SIZE = 48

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
        local size = symbol[3] or SYMBOL_SIZE
        clip = { x = symbol[2] * size, y = 0, width = size, height = size }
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

function UIGuildEmblem.isFigure(symbol)
    return symbol >= UIGuildEmblem.FIRST_FIGURE and symbol < UIGuildEmblem.FIRST_FIGURE + #UIGuildEmblem.FIGURES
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
    local pattern, first, second, symbol = UIGuildEmblem.unpack(self.emblem)
    local known = pattern >= 1 and pattern <= UIGuildEmblem.PATTERNS
    field:setVisible(known)
    if known then
        field:setBackgroundColor(getOutfitColor(first))
        field.pattern:setImageSource(PATTERNS_IMAGE)
        field.pattern:setImageClip({ x = (pattern - 1) * FIELD_SIZE, y = 0, width = FIELD_SIZE, height = FIELD_SIZE })
        field.pattern:setImageColor(getOutfitColor(second))
    end
    -- the symbol has its own size in the big emblem and half of it in a small one, so its pixels stay whole
    local full = UIGuildEmblem.isFigure(symbol) and FIELD_SIZE or SYMBOL_SIZE
    local size = self:getWidth() > SYMBOL_SIZE and full or full / 2
    local picture = self:getChildById('symbol')
    picture:setSize({ width = size, height = size })
    picture:setSymbol(known and symbol or 0)
end
