local Card = {}
Card.__index = Card

function Card:new(rank, suit)
  local self = setmetatable({}, Card)
  self.rank = rank
  self.suit = suit
  self.faceUp = false
  self.color = (suit == "♥" or suit == "♦") and {1, 0, 0} or {0, 0, 0}
  return self
end

function Card:draw(x, y)
  local cw, ch = 80, 120  -- Fixed dimensions (should match cardWidth/cardHeight)
  local cornerRadius = 8
  love.graphics.setColor(1, 1, 1)
  love.graphics.rectangle("fill", x, y, cw, ch, cornerRadius)
  love.graphics.setColor(0, 0, 0)
  love.graphics.setLineWidth(2)
  love.graphics.rectangle("line", x, y, cw, ch, cornerRadius)
  if self.faceUp then
    local text = self.rank .. self.suit
    love.graphics.setColor(self.color)
    love.graphics.print(text, x + 5, y + 5)
    love.graphics.push()
      love.graphics.translate(x + cw - 5, y + ch - 5)
      love.graphics.rotate(math.pi)
      love.graphics.print(text, 0, 0)
    love.graphics.pop()
  else
    love.graphics.setColor(0.6, 0.6, 0.6)
    love.graphics.rectangle("fill", x + 5, y + 5, cw - 10, ch - 10, cornerRadius)
  end
end

return Card
