local Card = require "card"
local game = {}

-- Configuration variables.
game.cardWidth, game.cardHeight = 80, 120
game.stockPos = { x = 50, y = 50 }
game.wastePos = { x = 150, y = 50 }
game.foundationPos = {}
for i = 1, 4 do
  game.foundationPos[i] = { x = 300 + (i - 1) * (game.cardWidth + 15), y = 50 }
end
game.tableauPos = {}
for i = 1, 7 do
  game.tableauPos[i] = { x = 50 + (i - 1) * (game.cardWidth + 9), y = 200 }
end
game.tableauGap = 30

-- Zones.
game.stock = {}
game.waste = {}
game.foundations = { {}, {}, {}, {} }
game.tableau = { {}, {}, {}, {}, {}, {}, {} }

-- Sounds (loaded in main.lua and passed in, or require them directly).
local flickSound = love.audio.newSource("flick.wav", "static")
local flopSound  = love.audio.newSource("flop.wav", "static")

-- Deal animation.
game.dealQueue = {}
game.dealDuration = 0.07

-- Game state: "fade", "deal", "play", "win"
game.state = "fade"
game.globalAlpha = 0
game.winTimer = 0
game.winPromptAlpha = 0

-- For testing win condition quickly.
function game.forceWin()
  game.state = "win"
  game.winTimer = 0
  love.audio.play(flopSound)
end

-- Mapping from rank to value.
local rankValue = {
  ["A"] = 1, ["2"] = 2, ["3"] = 3, ["4"] = 4, ["5"] = 5,
  ["6"] = 6, ["7"] = 7, ["8"] = 8, ["9"] = 9, ["10"] = 10,
  ["J"] = 11, ["Q"] = 12, ["K"] = 13
}

-- Utility: shuffle.
local function shuffle(t)
  local n = #t
  for i = n, 2, -1 do
    local j = math.random(i)
    t[i], t[j] = t[j], t[i]
  end
end

-- Legal move checks.
local function canMoveToTableau(movedCard, destPile)
  if #destPile == 0 then
    return movedCard.rank == "K"
  else
    local destCard = destPile[#destPile]
    local destIsRed = (destCard.suit == "♥" or destCard.suit == "♦")
    local movedIsRed = (movedCard.suit == "♥" or movedCard.suit == "♦")
    return destCard.faceUp and (rankValue[destCard.rank] == rankValue[movedCard.rank] + 1)
           and (destIsRed ~= movedIsRed)
  end
end

local function canMoveToFoundation(movedCard, destPile)
  if #destPile == 0 then
    return movedCard.rank == "A"
  else
    local destCard = destPile[#destPile]
    return (destCard.suit == movedCard.suit) and (rankValue[movedCard.rank] == rankValue[destCard.rank] + 1)
  end
end

-- Validate a tableau sub-stack.
local function isValidStack(pile, startIndex)
  for i = startIndex, #pile - 1 do
    local c1 = pile[i]
    local c2 = pile[i + 1]
    if rankValue[c1.rank] ~= rankValue[c2.rank] + 1 then
      return false
    end
    local red1 = (c1.suit == "♥" or c1.suit == "♦")
    local red2 = (c2.suit == "♥" or c2.suit == "♦")
    if red1 == red2 then
      return false
    end
  end
  return true
end

game.isValidStack = isValidStack

-- Standard deck creation.
local function createDeck()
  local suits = {"♥", "♦", "♣", "♠"}
  local ranks = {"A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"}
  local deck = {}
  for _, suit in ipairs(suits) do
    for _, rank in ipairs(ranks) do
      table.insert(deck, Card:new(rank, suit))
    end
  end
  return deck
end

-- Deal tableau using Solitaire rules.
local function dealTableau(deck)
  local dealt = {}
  for i = 1, 7 do
    dealt[i] = {}
    for j = 1, i do
      local card = table.remove(deck, 1)
      card.faceUp = (j == i)
      table.insert(dealt[i], card)
    end
  end
  return dealt
end

function game.init()
  local deck = createDeck()
  shuffle(deck)
  local dealt = dealTableau(deck)
  -- Build the deal queue.
  game.dealQueue = {}
  for i = 1, 7 do
    game.tableau[i] = {}  -- clear tableau piles
    local pile = dealt[i]
    for j, card in ipairs(pile) do
      local targetX = game.tableauPos[i].x
      local targetY = game.tableauPos[i].y + (j - 1) * game.tableauGap
      card.x = game.stockPos.x
      card.y = game.stockPos.y
      table.insert(game.dealQueue, { card = card, targetX = targetX, targetY = targetY, pile = i, timer = 0 })
    end
  end
  game.stock = deck -- remaining cards become stock.
  game.waste = {}
  game.foundations = { {}, {}, {}, {} }
  game.state = "fade"
  game.globalAlpha = 0
end

-- For camera module to set these.
game.stockPos = { x = 50, y = 50 }
game.wastePos = { x = 150, y = 50 }
game.foundationPos = {}
for i = 1, 4 do
  game.foundationPos[i] = { x = 300 + (i - 1) * (game.cardWidth + 15), y = 50 }
end
game.tableauPos = {}
for i = 1, 7 do
  game.tableauPos[i] = { x = 50 + (i - 1) * (game.cardWidth + 9), y = 200 }
end
game.tableauGap = 30

-- Update game state.
function game.update(dt)
  if game.state == "fade" then
    game.globalAlpha = math.min(game.globalAlpha + dt, 1)
    if game.globalAlpha >= 1 then
      game.state = "deal"
    end
  elseif game.state == "deal" then
    if #game.dealQueue > 0 then
      local current = game.dealQueue[1]
      current.timer = current.timer + dt
      local t = math.min(current.timer / game.dealDuration, 1)
      local sx, sy = game.stockPos.x, game.stockPos.y
      local cx = sx + (current.targetX - sx) * t
      local cy = sy + (current.targetY - sy) * t
      current.card.x = cx
      current.card.y = cy
      if t >= 1 then
        table.insert(game.tableau[current.pile], current.card)
        love.audio.play(flickSound)
        table.remove(game.dealQueue, 1)
      end
    else
      game.state = "play"
    end
  elseif game.state == "play" then
    local totalFound = 0
    for i = 1, 4 do
      totalFound = totalFound + #game.foundations[i]
    end
    if totalFound == 52 then
      game.state = "win"
      game.winTimer = 0
      love.audio.play(flopSound)
    end
  elseif game.state == "win" then
    game.winTimer = game.winTimer + dt
    if game.winTimer < 1 then
      game.globalAlpha = 1 - game.winTimer
    else
      game.winPromptAlpha = math.min((game.winTimer - 1) / 1, 1)
    end
  end
end

-- Draw game elements.
function game.draw()
  love.graphics.push()
  love.graphics.scale(camera.getZoom())  -- camera module will provide these
  love.graphics.translate(-camera.getX(), -camera.getY())
  love.graphics.setColor(1, 1, 1, game.globalAlpha)
  
  -- Draw Stock.
  love.graphics.rectangle("line", game.stockPos.x, game.stockPos.y, game.cardWidth, game.cardHeight, 8)
  if #game.stock > 0 then
    love.graphics.setColor(0.6, 0.6, 0.6, game.globalAlpha)
    love.graphics.rectangle("fill", game.stockPos.x + 5, game.stockPos.y + 5, game.cardWidth - 10, game.cardHeight - 10, 8)
    love.graphics.setColor(1, 1, 1)
    local muFont = love.graphics.newFont("Arial.ttf", 25)
    love.graphics.setFont(muFont)
    local text = "μ"
    local textWidth = muFont:getWidth(text)
    local textHeight = muFont:getHeight(text)
    local tx = game.stockPos.x + (game.cardWidth - textWidth) / 2
    local ty = game.stockPos.y + (game.cardHeight - textHeight) / 2 - 5
    love.graphics.print(text, tx, ty)
    love.graphics.setFont(cardFont)
  end
  
  -- Draw Waste.
  love.graphics.setColor(1, 1, 1, game.globalAlpha)
  love.graphics.rectangle("line", game.wastePos.x, game.wastePos.y, game.cardWidth, game.cardHeight, 8)
  if #game.waste > 0 then
    local topWaste = game.waste[#game.waste]
    topWaste:draw(game.wastePos.x, game.wastePos.y)
  end
  
  -- Draw Foundations.
  for i = 1, 4 do
    local pos = game.foundationPos[i]
    love.graphics.setColor(1, 1, 1, game.globalAlpha)
    love.graphics.rectangle("line", pos.x, pos.y, game.cardWidth, game.cardHeight, 8)
    if #game.foundations[i] > 0 then
      local topF = game.foundations[i][#game.foundations[i]]
      topF:draw(pos.x, pos.y)
    end
  end
  
  -- Draw Tableau piles.
  for i = 1, 7 do
    local pos = game.tableauPos[i]
    local pile = game.tableau[i]
    for j, card in ipairs(pile) do
      card:draw(pos.x, pos.y + (j - 1) * game.tableauGap)
    end
  end
  
  -- Draw deal animation.
  if game.state == "deal" then
    for i, entry in ipairs(game.dealQueue) do
      local savedFace = entry.card.faceUp
      entry.card.faceUp = false
      entry.card:draw(entry.card.x, entry.card.y)
      entry.card.faceUp = savedFace
    end
  end
  
  -- Draw dragged cards.
  if drag and drag.cards then
    local sx, sy = love.mouse.getPosition()
    local mx = sx / camera.getZoom() + camera.getX()
    local my = sy / camera.getZoom() + camera.getY()
    local baseX = mx - game.cardWidth / 2
    local baseY = my - game.cardHeight / 2
    love.graphics.push()
      love.graphics.translate(mx, my)
      love.graphics.rotate(drag.wobbleAngle or 0)
      love.graphics.translate(-mx, -my)
      for i, card in ipairs(drag.cards) do
        card:draw(baseX, baseY + (i - 1) * game.tableauGap)
      end
    love.graphics.pop()
  end
  
  love.graphics.pop()
  
  if game.state == "win" then
    love.graphics.origin()
    love.graphics.setFont(defaultFont)
    love.graphics.setColor(1, 1, 1, game.winPromptAlpha or 0)
    love.graphics.printf("You win! Play again? (Y/N)", 0, camera.getScreenHeight()/2 - 20, camera.getScreenWidth(), "center")
  end
end

-- Expose functions and state.
game.canMoveToTableau = canMoveToTableau
game.canMoveToFoundation = canMoveToFoundation
game.init = initGame
game.update = game.update
game.draw = game.draw

return game
