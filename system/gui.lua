local component = require("component")
local computer = require("computer")
local gpu = component.gpu

local GUI = {}
GUI.__index = GUI
GUI.name = "lniGUI"

function GUI.new()
  local width, height = gpu.getResolution()
  return setmetatable({
    gpu = gpu,
    width = width,
    height = height,
    menu = nil,
    snakeWindow = nil
  }, GUI)
end

function GUI:refreshResolution()
  self.width, self.height = gpu.getResolution()
end

function GUI:fill(x, y, width, height, background, character)
  x, y = math.floor(x), math.floor(y)
  local left = math.max(1, x)
  local top = math.max(1, y)
  local right = math.min(self.width, x + width - 1)
  local bottom = math.min(self.height, y + height - 1)
  if right < left or bottom < top then return end
  gpu.setBackground(background or 0x000000)
  gpu.fill(left, top, right - left + 1, bottom - top + 1, character or " ")
end

function GUI:text(x, y, value, foreground, background, maxWidth)
  if y < 1 or y > self.height or x > self.width then return end
  value = tostring(value or "")
  local available = maxWidth or (self.width - x + 1)
  if x < 1 then
    value = value:sub(2 - x)
    available = available + x - 1
    x = 1
  end
  available = math.min(available, self.width - x + 1)
  if available <= 0 then return end
  value = value:sub(1, available)
  gpu.setForeground(foreground or 0xFFFFFF)
  if background then gpu.setBackground(background) end
  gpu.set(x, y, value)
end

function GUI:createButton(x, y, width, label, selected)
  local bg = selected and 0x0078D7 or 0x3A3A3A
  self:fill(x, y, width, 1, bg)
  self:text(x + 1, y, label, 0xFFFFFF, bg, width - 2)
end

function GUI:createMenu(x, y, width, items)
  local height = #items + 2
  self:fill(x, y, width, height, 0x242424)
  self:fill(x, y, 2, height, 0x171717)
  self:text(x + 3, y, "Demarrer", 0xFFFFFF, 0x242424, width - 4)
  for index, item in ipairs(items) do
    self:text(x + 3, y + index, item.label, 0xFFFFFF, 0x242424, width - 4)
  end
  return { x = x, y = y, width = width, height = height, items = items }
end

function GUI:drawDesktop(config)
  self:refreshResolution()
  self:fill(1, 1, self.width, self.height, config.wallpaper or 0x0078D7)
  self:text(2, 2, "LeNoobInconnu OS 10", 0xFFFFFF)

  self:fill(2, 4, 8, 3, 0x0078D7)
  self:text(4, 4, "S", 0xFFFFFF, 0x0078D7, 4)
  self:text(2, 7, "Snake", 0xFFFFFF, config.wallpaper or 0x0078D7, 8)
end

function GUI:createDesktop(config)
  return self:drawDesktop(config)
end

function GUI:drawTaskbar(config)
  local y = self.height
  self:fill(1, y, self.width, 1, 0x202020)
  self:createButton(1, y, 11, "Demarrer", self.menu ~= nil)
  self:fill(12, y, math.min(18, math.max(0, self.width - 32)), 1, 0x303030)
  self:text(13, y, "Rechercher", 0xBBBBBB, 0x303030, math.min(16, math.max(0, self.width - 33)))
  self:createButton(31, y, 7, "Snake", self.snakeWindow ~= nil and not self.snakeWindow.minimized)

  local now = os.time() + (config.timezoneOffset or 0) * 3600
  local status = os.date("%H:%M", now) .. " " .. os.date("%d/%m", now)
  if computer.maxEnergy and computer.maxEnergy() > 0 then
    status = status .. " " .. math.floor(computer.energy() / computer.maxEnergy() * 100) .. "%"
  end
  status = status .. (component.isAvailable("modem") and " N" or " -")
  local statusWidth = math.min(#status, math.max(0, self.width - 40))
  self:text(self.width - statusWidth + 1, y, status, 0xFFFFFF, 0x202020, statusWidth)
end

function GUI:createTaskbar(config)
  return self:drawTaskbar(config)
end

function GUI:openSnake()
  local width = math.min(74, self.width - 4)
  local height = math.min(28, self.height - 3)
  local window = {
    x = math.max(1, math.floor((self.width - width) / 2) + 1),
    y = math.max(1, math.floor((self.height - height) / 2)),
    width = width,
    height = height,
    cols = width - 4,
    rows = height - 7,
    minimized = false
  }
  self.snakeWindow = window
  return window
end

function GUI:drawSnakeWindow(game)
  local window = self.snakeWindow
  if not window or window.minimized then return end
  local x, y, width, height = window.x, window.y, window.width, window.height
  self:fill(x + 1, y + 1, width, height, 0x101010)
  self:fill(x, y, width, height, 0xF3F3F3)
  self:fill(x, y, width, 1, 0x0078D7)
  self:text(x + 1, y, "Snake - LeNoobInconnu OS 10", 0xFFFFFF, 0x0078D7, width - 13)
  self:text(x + width - 3, y, "X", 0xFFFFFF, 0xC42B1C)
  self:text(x + width - 7, y, "_", 0xFFFFFF, 0x0078D7)

  self:text(x + 2, y + 2, "Score : " .. game.score, 0x202020, 0xF3F3F3)
  self:text(x + 18, y + 2, "Meilleur : " .. game.highScore, 0x0078D7, 0xF3F3F3)

  local boardX, boardY = x + 2, y + 4
  self:fill(boardX, boardY, window.cols, window.rows, 0x15233A)
  for _, segment in ipairs(game.snake) do
    local char = segment == game.snake[1] and "@" or "o"
    self:text(boardX + segment.x - 1, boardY + segment.y - 1, char,
      segment == game.snake[1] and 0xFFFFFF or 0x72D572, 0x15233A)
  end
  self:text(boardX + game.food.x - 1, boardY + game.food.y - 1, "*", 0xFFCA28, 0x15233A)

  local footerY = y + height - 2
  self:text(x + 2, footerY, "[<] [v] [^] [>]  Espace: pause  R: rejouer  Echap: fermer",
    0x404040, 0xF3F3F3, width - 4)
  if game.over then
    self:fill(boardX + math.floor(window.cols / 2) - 10,
      boardY + math.floor(window.rows / 2) - 1, 21, 3, 0x242424)
    self:text(boardX + math.floor(window.cols / 2) - 9,
      boardY + math.floor(window.rows / 2), game.won and "GAGNE ! R: rejouer"
        or "PERDU ! R: rejouer", 0xFFFFFF, 0x242424, 19)
  elseif game.paused then
    self:fill(boardX + math.floor(window.cols / 2) - 4,
      boardY + math.floor(window.rows / 2) - 1, 9, 3, 0x242424)
    self:text(boardX + math.floor(window.cols / 2) - 3,
      boardY + math.floor(window.rows / 2), "PAUSE", 0xFFFFFF, 0x242424, 7)
  end
end

function GUI:draw(config, game)
  self:drawDesktop(config)
  if game then self:drawSnakeWindow(game) end
  self:drawTaskbar(config)
  if self.menu then
    self:createMenu(1, math.max(1, self.height - #self.menu.items - 2), 24, self.menu.items)
  end
end

return GUI
