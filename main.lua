local ROOT = "/home/LeNoobInconnuOS"
package.path = ROOT .. "/?.lua;" .. ROOT .. "/?/init.lua;" .. package.path

local component = require("component")
local computer = require("computer")
local event = require("event")
local fs = require("filesystem")
local Config = require("system.config")
local GUI = require("system.gui")

local ok, err = Config.load()
if not ok then error(err) end
local config = Config.get()
local gui = GUI.new()
local username = config.username or "Administrateur"
local passwordInput = ""
local loginError = ""
local loggedIn = false
local snake = nil
local dragging = false
local dragOffsetX, dragOffsetY = 0, 0
math.randomseed(os.time())

local menuItems = {
  { label = "Snake", action = "snake" },
  { label = "Redemarrer", action = "restart" },
  { label = "Arreter", action = "shutdown" },
  { label = "Deconnexion", action = "logout" }
}

local function ensureDirectory(path)
  if fs.exists(path) then
    if not fs.isDirectory(path) then error("Le chemin existe mais n'est pas un dossier : " .. path) end
    return
  end
  local parent = path:match("^(.*)/[^/]+$")
  if parent and parent ~= "" and parent ~= path then ensureDirectory(parent) end
  local ok, err = fs.makeDirectory(path)
  if not ok then error("Impossible de creer " .. path .. ": " .. tostring(err)) end
end

local function centerText(gpu, width, y, text, fg, bg)
  gpu.setBackground(bg)
  gpu.setForeground(fg)
  gpu.set(math.max(1, math.floor((width - #text) / 2)), y, text)
end

local function drawLogin()
  local gpu = component.gpu
  local width, height = gpu.getResolution()
  gpu.setBackground(0x0078D7)
  gpu.fill(1, 1, width, height, " ")
  centerText(gpu, width, math.max(2, math.floor(height / 2) - 5), "LeNoobInconnu OS 10", 0xFFFFFF, 0x0078D7)
  centerText(gpu, width, math.floor(height / 2) - 2, "Utilisateur : " .. username, 0xFFFFFF, 0x0078D7)
  centerText(gpu, width, math.floor(height / 2), "Mot de passe : " .. string.rep("*", #passwordInput), 0xFFFFFF, 0x0078D7)
  centerText(gpu, width, math.floor(height / 2) + 2, "Entree pour ouvrir la session", 0xFFFFFF, 0x0078D7)
  centerText(gpu, width, height, os.date("%H:%M  %d/%m/%Y"), 0xFFFFFF, 0x0078D7)
  if loginError ~= "" then centerText(gpu, width, math.floor(height / 2) + 4, loginError, 0xFFCCCC, 0x0078D7) end
end

local function draw()
  gui:draw(config, snake)
end

local function toggleMenu()
  if gui.menu then
    gui.menu = nil
  else
    gui.menu = { items = menuItems }
  end
end

local function placeFood(game)
  if #game.snake >= game.window.cols * game.window.rows then
    game.won = true
    game.over = true
    return
  end
  repeat
    game.food = {
      x = math.random(1, game.window.cols),
      y = math.random(1, game.window.rows)
    }
    for _, segment in ipairs(game.snake) do
      if segment.x == game.food.x and segment.y == game.food.y then
        game.food = nil
        break
      end
    end
  until game.food
end

local function startSnake()
  local window = gui:openSnake()
  local centerX, centerY = math.floor(window.cols / 2), math.floor(window.rows / 2)
  snake = {
    window = window,
    snake = {
      {x = centerX, y = centerY},
      {x = centerX - 1, y = centerY},
      {x = centerX - 2, y = centerY}
    },
    direction = {x = 1, y = 0},
    nextDirection = {x = 1, y = 0},
    score = 0,
    highScore = tonumber(config.snakeHighScore) or 0,
    paused = false,
    over = false,
    won = false,
    interval = 0.22,
    nextMove = computer.uptime() + 0.22
  }
  placeFood(snake)
end

local function setSnakeDirection(dx, dy)
  if not snake or snake.over then return end
  if #snake.snake > 1 and dx == -snake.direction.x and dy == -snake.direction.y then return end
  snake.nextDirection = {x = dx, y = dy}
end

local function moveSnake()
  local game = snake
  if not game or game.paused or game.over or gui.snakeWindow.minimized then return end
  game.direction = game.nextDirection
  local head = game.snake[1]
  local nextHead = {x = head.x + game.direction.x, y = head.y + game.direction.y}
  if nextHead.x < 1 or nextHead.x > game.window.cols
    or nextHead.y < 1 or nextHead.y > game.window.rows then
    game.over = true
    return
  end

  local eating = nextHead.x == game.food.x and nextHead.y == game.food.y
  local bodyLimit = eating and #game.snake or #game.snake - 1
  for index = 1, bodyLimit do
    local segment = game.snake[index]
    if segment.x == nextHead.x and segment.y == nextHead.y then
      game.over = true
      return
    end
  end

  table.insert(game.snake, 1, nextHead)
  if eating then
    game.score = game.score + 1
    if game.score > game.highScore then
      game.highScore = game.score
      local saved, saveError = Config.set("snakeHighScore", game.highScore)
      if not saved then error("Impossible d'enregistrer le meilleur score de Snake : " .. tostring(saveError)) end
    end
    game.interval = math.max(0.08, 0.22 - math.floor(game.score / 5) * 0.02)
    placeFood(game)
  else
    table.remove(game.snake)
  end
end

local function handleMenuItem(index)
  local item = menuItems[index]
  if not item then return end
  gui.menu = nil
  if item.action == "snake" then
    if not snake then startSnake() else gui.snakeWindow.minimized = false end
  elseif item.action == "shutdown" then
    computer.shutdown()
  elseif item.action == "restart" then
    computer.shutdown(true)
  elseif item.action == "logout" then
    loggedIn = false
    passwordInput = ""
    snake = nil
    gui.snakeWindow = nil
  end
end

local function runLogin()
  drawLogin()
  local nextClock = computer.uptime() + 1
  while not loggedIn do
    local name, _, char, code = event.pull(0.2)
    if name == "key_down" then
      if char == 13 or code == 28 then
        if passwordInput == tostring(config.password or "") then
          loggedIn, loginError = true, ""
        else
          passwordInput, loginError = "", "Mot de passe incorrect"
        end
      elseif char == 8 or code == 14 then
        passwordInput = passwordInput:sub(1, -2)
        loginError = ""
      elseif char and char >= 32 and char <= 126 and #passwordInput < 32 then
        passwordInput = passwordInput .. string.char(char)
        loginError = ""
      end
      drawLogin()
    elseif computer.uptime() >= nextClock then
      nextClock = computer.uptime() + 1
      drawLogin()
    end
  end
end

local function handleTouch(x, y)
  if gui.menu then
    local menuY = math.max(1, gui.height - #menuItems - 2)
    if x >= 1 and x <= 24 and y > menuY and y <= menuY + #menuItems then
      handleMenuItem(y - menuY)
    else
      gui.menu = nil
    end
    return
  end
  if y == gui.height then
    if x <= 11 then
      toggleMenu()
    elseif x >= 31 and x <= 37 then
      if not snake then startSnake() else gui.snakeWindow.minimized = not gui.snakeWindow.minimized end
    end
    return
  end

  if not snake and y >= 4 and y <= 7 and x >= 2 and x <= 10 then
    startSnake()
    return
  end

  local window = gui.snakeWindow
  if not snake or not window or window.minimized then return end
  if x < window.x or x >= window.x + window.width or y < window.y or y >= window.y + window.height then
    return
  end
  if y == window.y then
    if x >= window.x + window.width - 3 then
      snake, gui.snakeWindow = nil, nil
    elseif x >= window.x + window.width - 8 then
      window.minimized = true
    else
      dragging = true
      dragOffsetX, dragOffsetY = x - window.x, y - window.y
    end
    return
  end
  if y == window.y + window.height - 2 then
    local relativeX = x - window.x
    if relativeX <= 5 then setSnakeDirection(-1, 0)
    elseif relativeX <= 9 then setSnakeDirection(0, 1)
    elseif relativeX <= 13 then setSnakeDirection(0, -1)
    elseif relativeX <= 17 then setSnakeDirection(1, 0) end
  end
end

local function handleKey(char, code)
  if gui.menu then
    if char == 27 or code == 1 then
      gui.menu = nil
    elseif char and char >= 49 and char <= 57 then
      handleMenuItem(char - 48)
    end
    return
  end

  if snake then
    if char == 27 or code == 1 then
      snake, gui.snakeWindow = nil, nil
    elseif code == 200 or char == 119 or char == 87 then
      setSnakeDirection(0, -1)
    elseif code == 208 or char == 115 or char == 83 then
      setSnakeDirection(0, 1)
    elseif code == 203 or char == 97 or char == 65 then
      setSnakeDirection(-1, 0)
    elseif code == 205 or char == 100 or char == 68 then
      setSnakeDirection(1, 0)
    elseif char == 32 or char == 112 or char == 80 then
      snake.paused = not snake.paused
    elseif char == 114 or char == 82 then
      startSnake()
    end
  end
end

local function runDesktop()
  draw()
  local nextRefresh = computer.uptime() + 1
  while loggedIn do
    local name, _, a, b = event.pull(0.05)
    if name == "touch" then
      handleTouch(a, b)
      draw()
    elseif name == "drag" and dragging and gui.snakeWindow then
      gui.snakeWindow.x = math.max(1, math.min(gui.width - gui.snakeWindow.width + 1, a - dragOffsetX))
      gui.snakeWindow.y = math.max(1, math.min(gui.height - gui.snakeWindow.height, b - dragOffsetY))
      draw()
    elseif name == "drop" then
      dragging = false
    elseif name == "key_down" then
      handleKey(a, b)
      draw()
    elseif name == "screen_resized" then
      gui:refreshResolution()
      draw()
    end
    local now = computer.uptime()
    if snake and not snake.paused and not snake.over and now >= snake.nextMove then
      moveSnake()
      snake.nextMove = now + snake.interval
      draw()
    end
    if now >= nextRefresh then
      nextRefresh = now + 1
      draw()
    end
  end
end

ensureDirectory("/home/LeNoobInconnu/config")
while true do
  runLogin()
  runDesktop()
end
