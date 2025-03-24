local Card = require "card"

-- Utility: Fisher–Yates shuffle.
local function shuffle(t)
  local n = #t
  for i = n, 2, -1 do
    local j = math.random(i)
    t[i], t[j] = t[j], t[i]
  end
end

-- Mapping from rank to value.
local rankValue = {
  ["A"] = 1,  ["2"] = 2,  ["3"] = 3,  ["4"] = 4,  ["5"] = 5,
  ["6"] = 6,  ["7"] = 7,  ["8"] = 8,  ["9"] = 9,  ["10"] = 10,
  ["J"] = 11, ["Q"] = 12, ["K"] = 13
}

-- Zones: stock, waste, foundations, tableau.
local stock = {}
local waste = {}
local foundations = { {}, {}, {}, {} }   -- one per suit
local tableau = { {}, {}, {}, {}, {}, {}, {} }

-- Card dimensions.
local cardWidth, cardHeight = 80, 120

-- Fixed positions (in game space).
local stockPos = { x = 50, y = 50 }
local wastePos = { x = 150, y = 50 }
local foundationPos = {}   -- Four foundation piles.
for i = 1, 4 do
  foundationPos[i] = { x = 300 + (i - 1) * (cardWidth + 15), y = 50 }
end
local tableauPos = {}      -- Seven tableau piles.
for i = 1, 7 do
  tableauPos[i] = { x = 50 + (i - 1) * (cardWidth + 9), y = 200 }
end
local tableauGap = 30      -- Vertical gap between cards in tableau.

-- Sound effects.
flickSound = love.audio.newSource("flick.wav", "static")
flopSound  = love.audio.newSource("flop.wav", "static")

-- Global drag object.
local drag = nil

----------------------------------------------------------
-- Deal Queue (for animated dealing) and Animation Settings.
local dealQueue = {}  -- Each entry: { card = <card>, targetX, targetY, pile, timer }
local dealDuration = 0.07  -- seconds per card animation

----------------------------------------------------------
-- Game state variables.
-- gameState: "fade", "deal", "play", "win"
local gameState = "fade"
local globalAlpha = 0     -- 0 (transparent) to 1 (opaque)
local winTimer = 0
local winPromptAlpha = 0

----------------------------------------------------------
-- Camera / Zoom Variables.
local camZoom = 1
local targetZoom = 1.5  -- Start at 1.5
local camX, camY = 0, 0
local targetCamX, targetCamY = 0, 0
local screenWidth, screenHeight = 1000, 1000
local gameCenterX, gameCenterY = 0, 0

local function computeGameArea()
  local left = stockPos.x
  local right = foundationPos[4].x + cardWidth
  local top = stockPos.y
  local bottom = tableauPos[7].y + 6 * tableauGap + cardHeight
  return left, top, right, bottom
end

local function centerCameraAndZoom()
  local left, top, right, bottom = computeGameArea()
  gameCenterX = (left + right) / 2
  gameCenterY = (top + bottom) / 2
  targetCamX = gameCenterX - (screenWidth / 2) / targetZoom
  targetCamY = gameCenterY - (screenHeight / 2) / targetZoom
  targetCamY = targetCamY + 80  -- upward offset
end

----------------------------------------------------------
-- Hit Test Helper (world coordinates).
local function pointInRect(wx, wy, x, y, w, h)
  return wx >= x and wx <= x + w and wy >= y and wy <= y + h
end

----------------------------------------------------------
-- Legal Move Checks.
local function canMoveToTableau(movedCard, destPile)
  if #destPile == 0 then
    return movedCard.rank == "K"
  else
    local destCard = destPile[#destPile]
    local destIsRed = (destCard.suit == "♥" or destCard.suit == "♦")
    local movedIsRed = (movedCard.suit == "♥" or movedCard.suit == "♦")
    return destCard.faceUp and
           (rankValue[destCard.rank] == rankValue[movedCard.rank] + 1) and
           (destIsRed ~= movedIsRed)
  end
end

local function canMoveToFoundation(movedCard, destPile)
  if #destPile == 0 then
    return movedCard.rank == "A"
  else
    local destCard = destPile[#destPile]
    return (destCard.suit == movedCard.suit) and
           (rankValue[movedCard.rank] == rankValue[destCard.rank] + 1)
  end
end

----------------------------------------------------------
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

----------------------------------------------------------
-- Create the deal queue for animation.
local function createDealQueue(dealtTableau)
  for i = 1, 7 do
    tableau[i] = {}
  end
  dealQueue = {}
  for i = 1, 7 do
    local pile = dealtTableau[i]
    for j, card in ipairs(pile) do
      local targetX = tableauPos[i].x
      local targetY = tableauPos[i].y + (j - 1) * tableauGap
      card.x = stockPos.x
      card.y = stockPos.y
      table.insert(dealQueue, { card = card, targetX = targetX, targetY = targetY, pile = i, timer = 0 })
    end
  end
end

----------------------------------------------------------
-- Standard Deck Creation.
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

local function initGame()
  local deck = createDeck()
  shuffle(deck)
  local dealt = dealTableau(deck)
  createDealQueue(dealt)
  stock = deck  -- remaining cards become stock.
  waste = {}
  foundations = { {}, {}, {}, {} }
  gameState = "fade"
  globalAlpha = 0
end

----------------------------------------------------------
-- Attempt to drop dragged cards.
local function tryDropDrag(mx, my)
  local dropped = false
  if not drag then return end
  local movedCard = drag.cards[1]
  
  -- Foundation drop (only allow single-card moves).
  if #drag.cards == 1 then
    for i = 1, 4 do
      local pos = foundationPos[i]
      if pointInRect(mx, my, pos.x, pos.y, cardWidth, cardHeight) then
        if canMoveToFoundation(movedCard, foundations[i]) then
          table.insert(foundations[i], movedCard)
          dropped = true
          break
        end
      end
    end
  end
  
  -- Tableau drop.
  if not dropped then
    for i = 1, 7 do
      local pos = tableauPos[i]
      local pile = tableau[i]
      local areaY = pos.y
      if #pile > 0 then areaY = pos.y + (#pile - 1) * tableauGap end
      if pointInRect(mx, my, pos.x, areaY, cardWidth, cardHeight) then
        if canMoveToTableau(movedCard, tableau[i]) then
          for _, c in ipairs(drag.cards) do
            table.insert(tableau[i], c)
          end
          dropped = true
          break
        elseif #tableau[i] == 0 and movedCard.rank == "K" then
          for _, c in ipairs(drag.cards) do
            table.insert(tableau[i], c)
          end
          dropped = true
          break
        end
      end
    end
  end
  
  if dropped and drag.srcPile == "tableau" then
    local sourcePile = tableau[drag.pileIndex]
    if #sourcePile > 0 and not sourcePile[#sourcePile].faceUp then
      sourcePile[#sourcePile].faceUp = true
    end
  end
  
  if not dropped then
    if drag.srcPile == "waste" then
      table.insert(waste, drag.cards[1])
    elseif drag.srcPile == "tableau" then
      for _, c in ipairs(drag.cards) do
        table.insert(tableau[drag.pileIndex], c)
      end
    end
  end
  love.audio.play(flopSound)
  drag = nil
end

----------------------------------------------------------
-- LÖVE Callbacks.
function love.load()
  math.randomseed(os.time())
  love.window.setMode(screenWidth, screenHeight, {resizable = true})
  love.window.setTitle("μSolitaire")
  love.graphics.setBackgroundColor(0.4, 0.5, 0.6)
  
  -- Use Arial.ttf for cards; UI uses defaultFont.
  cardFont = love.graphics.newFont("Arial.ttf", 25)
  defaultFont = love.graphics.newFont("Arial.ttf", 25)
  love.graphics.setFont(cardFont)
  
  initGame()
  centerCameraAndZoom()
  camZoom = targetZoom
  camX = targetCamX
  camY = targetCamY
  
  gameState = "fade"
  globalAlpha = 0
end

function love.update(dt)
  if gameState == "fade" then
    globalAlpha = math.min(globalAlpha + dt, 1)
    if globalAlpha >= 1 then
      gameState = "deal"
    end
  elseif gameState == "deal" then
    if #dealQueue > 0 then
      local current = dealQueue[1]
      current.timer = current.timer + dt
      local t = math.min(current.timer / dealDuration, 1)
      local sx, sy = stockPos.x, stockPos.y
      local cx = sx + (current.targetX - sx) * t
      local cy = sy + (current.targetY - sy) * t
      current.card.x = cx
      current.card.y = cy
      if t >= 1 then
        table.insert(tableau[current.pile], current.card)
        love.audio.play(flickSound)
        table.remove(dealQueue, 1)
      end
    else
      gameState = "play"
    end
  elseif gameState == "play" then
    local totalFound = 0
    for i = 1, 4 do
      totalFound = totalFound + #foundations[i]
    end
    if totalFound == 52 then
      gameState = "win"
      winTimer = 0
      love.audio.play(flopSound)
    end
  elseif gameState == "win" then
    winTimer = winTimer + dt
    if winTimer < 1 then
      globalAlpha = 1 - winTimer
    else
      winPromptAlpha = math.min((winTimer - 1) / 1, 1)
    end
  end
  
  camZoom = camZoom + (targetZoom - camZoom) * math.min(2 * dt, 1)
  camX = camX + (targetCamX - camX) * math.min(2 * dt, 1)
  camY = camY + (targetCamY - camY) * math.min(2 * dt, 1)
  
  if drag and not drag.panning and drag.wobbleAngle then
    drag.wobbleAngle = drag.wobbleAngle * (1 - math.min(5 * dt, 1))
  end
end

function love.draw()
  love.graphics.push()
  love.graphics.scale(camZoom)
  love.graphics.translate(-camX, -camY)
  love.graphics.setColor(1, 1, 1, globalAlpha)
  
  -- Draw Stock.
  love.graphics.rectangle("line", stockPos.x, stockPos.y, cardWidth, cardHeight, 8)
  if #stock > 0 then
    love.graphics.setColor(0.6, 0.6, 0.6, globalAlpha)
    love.graphics.rectangle("fill", stockPos.x + 5, stockPos.y + 5, cardWidth - 10, cardHeight - 10, 8)
    love.graphics.setColor(1, 1, 1)
    local muFont = love.graphics.newFont("Arial.ttf", 25)
    love.graphics.setFont(muFont)
    local text = "μ"
    local textWidth = muFont:getWidth(text)
    local textHeight = muFont:getHeight(text)
    local tx = stockPos.x + (cardWidth - textWidth) / 2
    local ty = stockPos.y + (cardHeight - textHeight) / 2 - 5
    love.graphics.print(text, tx, ty)
    love.graphics.setFont(cardFont)
  end
  
  -- Draw Waste.
  love.graphics.setColor(1, 1, 1, globalAlpha)
  love.graphics.rectangle("line", wastePos.x, wastePos.y, cardWidth, cardHeight, 8)
  if #waste > 0 then
    local topWaste = waste[#waste]
    topWaste:draw(wastePos.x, wastePos.y)
  end
  
  -- Draw Foundations.
  for i = 1, 4 do
    local pos = foundationPos[i]
    love.graphics.setColor(1, 1, 1, globalAlpha)
    love.graphics.rectangle("line", pos.x, pos.y, cardWidth, cardHeight, 8)
    if #foundations[i] > 0 then
      local topF = foundations[i][#foundations[i]]
      topF:draw(pos.x, pos.y)
    end
  end
  
  -- Draw Tableau piles.
  for i = 1, 7 do
    local pos = tableauPos[i]
    local pile = tableau[i]
    for j, card in ipairs(pile) do
      card:draw(pos.x, pos.y + (j - 1) * tableauGap)
    end
  end
  
  -- Draw deal animation.
  if gameState == "deal" then
    for i, entry in ipairs(dealQueue) do
      local savedFace = entry.card.faceUp
      entry.card.faceUp = false
      entry.card:draw(entry.card.x, entry.card.y)
      entry.card.faceUp = savedFace
    end
  end
  
  -- Draw dragged cards with wobble.
  if drag and drag.cards then
    local sx, sy = love.mouse.getPosition()
    local mx = sx / camZoom + camX
    local my = sy / camZoom + camY
    local baseX = mx - cardWidth / 2
    local baseY = my - cardHeight / 2
    love.graphics.push()
      love.graphics.translate(mx, my)
      love.graphics.rotate(drag.wobbleAngle or 0)
      love.graphics.translate(-mx, -my)
      for i, card in ipairs(drag.cards) do
        card:draw(baseX, baseY + (i - 1) * tableauGap)
      end
    love.graphics.pop()
  end
  
  love.graphics.pop()
  
  if gameState == "win" then
    love.graphics.origin()
    love.graphics.setFont(defaultFont)
    love.graphics.setColor(1, 1, 1, winPromptAlpha or 0)
    love.graphics.printf("You win! Play again? (Y/N)", 0, screenHeight/2 - 20, screenWidth, "center")
  end
end

function love.wheelmoved(x, y)
  local sx, sy = love.mouse.getPosition()
  local minZoom = 1.5 * 0.95   -- 1.425
  local maxZoom = 1.5 * 1.10   -- 1.65
  if y > 0 then
    local newTargetZoom = math.min(targetZoom + 0.025, maxZoom)
    local mouseWorldX = camX + sx / camZoom
    local mouseWorldY = camY + sy / camZoom
    local targetCamX_mouse = mouseWorldX - sx / newTargetZoom
    local targetCamY_mouse = mouseWorldY - sy / newTargetZoom
    local targetCamX_center = gameCenterX - (screenWidth / 2) / newTargetZoom
    local targetCamY_center = gameCenterY - (screenHeight / 2) / newTargetZoom
    targetCamX = 0.2 * targetCamX_mouse + 0.8 * targetCamX_center
    targetCamY = (0.2 * targetCamY_mouse + 0.8 * targetCamY_center) + 80
    targetZoom = newTargetZoom
  elseif y < 0 then
    local newTargetZoom = math.max(targetZoom - 0.025, minZoom)
    targetCamX = gameCenterX - (screenWidth / 2) / newTargetZoom
    targetCamY = (gameCenterY - (screenHeight / 2) / newTargetZoom) + 80
    targetZoom = newTargetZoom
  end
end

function love.mousepressed(x, y, button)
  if gameState == "win" then
    -- In win state, check for button clicks.
    love.graphics.origin()
    local mx, my = x, y  -- screen coordinates
    local buttonWidth, buttonHeight = 200, 50
    local continueX = (screenWidth - buttonWidth) / 2 - 110
    local quitX = (screenWidth - buttonWidth) / 2 + 110
    local buttonY = screenHeight/2
    if mx >= continueX and mx <= continueX + buttonWidth and my >= buttonY and my <= buttonY + buttonHeight then
      -- Continue button clicked.
      initGame()
      centerCameraAndZoom()
      camZoom = targetZoom
      camX = targetCamX
      camY = targetCamY
      gameState = "fade"
      globalAlpha = 0
    elseif mx >= quitX and mx <= quitX + buttonWidth and my >= buttonY and my <= buttonY + buttonHeight then
      love.event.quit()
    end
    return
  end

  local wx = x / camZoom + camX
  local wy = y / camZoom + camY
  
  if button == 1 then
    -- Stock click.
    if pointInRect(wx, wy, stockPos.x, stockPos.y, cardWidth, cardHeight) then
      if #stock > 0 then
        local card = table.remove(stock, 1)
        card.faceUp = true
        table.insert(waste, card)
        love.audio.play(flickSound)
      else
        if #waste > 1 then
          while #waste > 0 do
            local card = table.remove(waste)
            card.faceUp = false
            table.insert(stock, card)
          end
          love.audio.play(flickSound)
        end
      end
      return
    end
    
    -- Waste click.
    if pointInRect(wx, wy, wastePos.x, wastePos.y, cardWidth, cardHeight) and #waste > 0 then
      local topWaste = waste[#waste]
      drag = {
        cards = { topWaste },
        srcPile = "waste",
        wobbleAngle = 0
      }
      table.remove(waste)
      love.audio.play(flickSound)
      return
    end
    
    -- Tableau click.
    for i = 1, 7 do
      local pos = tableauPos[i]
      local pile = tableau[i]
      if #pile > 0 then
        for j = #pile, 1, -1 do
          local cx = pos.x
          local cy = pos.y + (j - 1) * tableauGap
          if pointInRect(wx, wy, cx, cy, cardWidth, cardHeight) and pile[j].faceUp then
            if isValidStack(pile, j) then
              drag = {
                cards = {},
                srcPile = "tableau",
                pileIndex = i,
                wobbleAngle = 0
              }
              for k = j, #pile do
                table.insert(drag.cards, pile[k])
              end
              for k = #pile, j, -1 do
                table.remove(pile, k)
              end
              love.audio.play(flickSound)
            end
            return
          end
        end
      end
    end
  elseif button == 2 then
    drag = { panning = true, startX = x, startY = y, startCamX = targetCamX, startCamY = targetCamY }
  end
end

function love.mousemoved(x, y, dx, dy)
  if drag then
    if drag.panning then
      targetCamX = drag.startCamX - (x - drag.startX) / camZoom
      targetCamY = drag.startCamY - (y - drag.startY) / camZoom
    else
      drag.wobbleAngle = (drag.wobbleAngle or 0) + dx * 0.002
    end
  end
end

function love.mousereleased(x, y, button)
  local wx = x / camZoom + camX
  local wy = y / camZoom + camY
  if button == 2 then
    if drag and drag.panning then
      drag = nil
    end
  elseif button == 1 and drag and not drag.panning then
    tryDropDrag(wx, wy)
  end
end

function love.keypressed(key)
  if key == "w" then  -- Debug key to force win state.
    gameState = "win"
    winTimer = 0
    love.audio.play(flopSound)
  elseif key == "f" then
    -- Optional: flip hovered cards.
  elseif key == "up" then
    cardFontSize = math.min(cardFontSize + 1, 40)
    cardFont = love.graphics.newFont("Arial.ttf", cardFontSize)
  elseif key == "down" then
    cardFontSize = math.max(cardFontSize - 1, 10)
    cardFont = love.graphics.newFont("Arial.ttf", cardFontSize)
  end
end

-- Lock window aspect ratio.
local desiredRatio = 1920 / 1200
function love.resize(w, h)
  local newW, newH = w, h
  if w / h > desiredRatio then
    newW = h * desiredRatio
  else
    newH = w / desiredRatio
  end
  if math.abs(newW - w) > 1 or math.abs(newH - h) > 1 then
    love.window.setMode(newW, newH, {resizable = true})
    screenWidth = newW
    screenHeight = newH
    centerCameraAndZoom()
  else
    screenWidth = w
    screenHeight = h
    centerCameraAndZoom()
  end
end
