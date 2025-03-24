local game = require "game"
local camera = require "camera"

local input = {}

local function pointInRect(wx, wy, x, y, w, h)
  return wx >= x and wx <= x + w and wy >= y and wy <= y + h
end

function input.mousepressed(x, y, button)
  local camX, camY = camera.getX(), camera.getY()
  local camZoom = camera.getZoom()
  local wx = x / camZoom + camX
  local wy = y / camZoom + camY
  
  if button == 1 then
    -- Stock click.
    if pointInRect(wx, wy, game.stockPos.x, game.stockPos.y, game.cardWidth, game.cardHeight) then
      if #game.stock > 0 then
        local card = table.remove(game.stock, 1)
        card.faceUp = true
        table.insert(game.waste, card)
        love.audio.play(flickSound)
      else
        if #game.waste > 1 then
          while #game.waste > 0 do
            local card = table.remove(game.waste)
            card.faceUp = false
            table.insert(game.stock, card)
          end
          love.audio.play(flickSound)
        end
      end
      return
    end

    -- Waste click.
    if pointInRect(wx, wy, game.wastePos.x, game.wastePos.y, game.cardWidth, game.cardHeight) and #game.waste > 0 then
      local topWaste = game.waste[#game.waste]
      input.drag = {
        cards = { topWaste },
        srcPile = "waste",
        wobbleAngle = 0
      }
      table.remove(game.waste)
      love.audio.play(flickSound)
      return
    end

    -- Tableau click.
    for i = 1, 7 do
      local pos = game.tableauPos[i]
      local pile = game.tableau[i]
      if #pile > 0 then
        for j = #pile, 1, -1 do
          local cx = pos.x
          local cy = pos.y + (j - 1) * game.tableauGap
          if pointInRect(wx, wy, cx, cy, game.cardWidth, game.cardHeight) and pile[j].faceUp then
            if game.isValidStack(pile, j) then
              input.drag = {
                cards = {},
                srcPile = "tableau",
                pileIndex = i,
                wobbleAngle = 0
              }
              for k = j, #pile do
                table.insert(input.drag.cards, pile[k])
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
    input.drag = { panning = true, startX = x, startY = y, startCamX = camera.getX(), startCamY = camera.getY() }
  end
end

function input.mousemoved(x, y, dx, dy)
  if input.drag then
    if input.drag.panning then
      local newCamX = input.drag.startCamX - (x - input.drag.startX) / camera.getZoom()
      local newCamY = input.drag.startCamY - (y - input.drag.startY) / camera.getZoom()
      camera.setTarget(newCamX, newCamY)
    else
      input.drag.wobbleAngle = (input.drag.wobbleAngle or 0) + dx * 0.002
    end
  end
end

function input.mousereleased(x, y, button)
  local camX, camY = camera.getX(), camera.getY()
  local camZoom = camera.getZoom()
  local wx = x / camZoom + camX
  local wy = y / camZoom + camY
  if button == 2 then
    input.drag = nil
  elseif button == 1 and input.drag and not input.drag.panning then
    game.tryDropDrag(wx, wy)
    input.drag = nil
  end
end

function input.keypressed(key)
  if game.state == "win" then
    if key == "y" then
      game.init()
      camera.centerCameraAndZoom()
      camera.reset()  -- resets camZoom, camX, camY to target values
      game.state = "fade"
      game.globalAlpha = 0
    elseif key == "n" then
      love.event.quit()
    end
  elseif key == "w" then
    -- Debug key: force win.
    game.forceWin()
  elseif key == "up" then
    game.cardFontSize = math.min((game.cardFontSize or 25) + 1, 40)
    cardFont = love.graphics.newFont("Arial.ttf", game.cardFontSize)
  elseif key == "down" then
    game.cardFontSize = math.max((game.cardFontSize or 25) - 1, 10)
    cardFont = love.graphics.newFont("Arial.ttf", game.cardFontSize)
  end
end

return input
