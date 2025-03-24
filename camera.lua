local camera = {}

-- Internal camera state.
camera.camZoom = 1
camera.targetZoom = 1.5
camera.camX, camera.camY = 0, 0
camera.targetCamX, camera.targetCamY = 0, 0
camera.screenWidth, camera.screenHeight = 1000, 1000
camera.gameCenterX, camera.gameCenterY = 0, 0

-- We'll need these to compute the game area.
local stockPos, foundationPos, cardWidth, tableauPos, tableauGap
-- We'll set these from game module (see game.initCamera).

function camera.init(params)
  stockPos = params.stockPos
  foundationPos = params.foundationPos
  cardWidth = params.cardWidth
  tableauPos = params.tableauPos
  tableauGap = params.tableauGap
  camera.screenWidth = params.screenWidth
  camera.screenHeight = params.screenHeight
  camera.targetZoom = params.targetZoom or 1.5
end

local function computeGameArea()
  local left = stockPos.x
  local right = foundationPos[4].x + cardWidth
  local top = stockPos.y
  local bottom = tableauPos[7].y + 6 * tableauGap + 120  -- 120 is cardHeight
  return left, top, right, bottom
end

function camera.centerCameraAndZoom()
  local left, top, right, bottom = computeGameArea()
  camera.gameCenterX = (left + right) / 2
  camera.gameCenterY = (top + bottom) / 2
  camera.targetCamX = camera.gameCenterX - (camera.screenWidth / 2) / camera.targetZoom
  camera.targetCamY = camera.gameCenterY - (camera.screenHeight / 2) / camera.targetZoom
  camera.targetCamY = camera.targetCamY + 80 -- upward offset
end

function camera.update(dt)
  camera.camZoom = camera.camZoom + (camera.targetZoom - camera.camZoom) * math.min(2 * dt, 1)
  camera.camX = camera.camX + (camera.targetCamX - camera.camX) * math.min(2 * dt, 1)
  camera.camY = camera.camY + (camera.targetCamY - camera.camY) * math.min(2 * dt, 1)
end

-- Expose camera state.
function camera.getState()
  return camera.camZoom, camera.camX, camera.camY, camera.targetZoom, camera.targetCamX, camera.targetCamY, camera.gameCenterX, camera.gameCenterY
end

function camera.handleWheel(x, y)
  local sx, sy = love.mouse.getPosition()
  local minZoom = camera.targetZoom * 0.95
  local maxZoom = camera.targetZoom * 1.10
  if y > 0 then
    local newTargetZoom = math.min(camera.targetZoom + 0.025, maxZoom)
    local mouseWorldX = camera.camX + sx / camera.camZoom
    local mouseWorldY = camera.camY + sy / camera.camZoom
    local targetCamX_mouse = mouseWorldX - sx / newTargetZoom
    local targetCamY_mouse = mouseWorldY - sy / newTargetZoom
    local targetCamX_center = camera.gameCenterX - (camera.screenWidth / 2) / newTargetZoom
    local targetCamY_center = camera.gameCenterY - (camera.screenHeight / 2) / newTargetZoom
    camera.targetCamX = 0.2 * targetCamX_mouse + 0.8 * targetCamX_center
    camera.targetCamY = (0.2 * targetCamY_mouse + 0.8 * targetCamY_center) + 80
    camera.targetZoom = newTargetZoom
  elseif y < 0 then
    local newTargetZoom = math.max(camera.targetZoom - 0.025, minZoom)
    camera.targetCamX = camera.gameCenterX - (camera.screenWidth / 2) / newTargetZoom
    camera.targetCamY = (camera.gameCenterY - (camera.screenHeight / 2) / newTargetZoom) + 80
    camera.targetZoom = newTargetZoom
  end
end

function camera.reset()
    camera.camZoom = camera.targetZoom
    camera.camX = camera.targetCamX
    camera.camY = camera.targetCamY
  end
  
  function camera.setScreen(w, h)
    camera.screenWidth = w
    camera.screenHeight = h
  end
  
  function camera.getZoom()
    return camera.camZoom
  end
  
  function camera.getX()
    return camera.camX
  end
  
  function camera.getY()
    return camera.camY
  end
  
  function camera.getScreenWidth()
    return camera.screenWidth
  end
  
  function camera.getScreenHeight()
    return camera.screenHeight
  end

return camera
