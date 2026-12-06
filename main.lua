local ROOT = "/home/LeNoobInconnuOS"
package.path = ROOT .. "/?.lua;" .. ROOT .. "/?/init.lua;" .. package.path

local computer = require("computer")
local event = require("event")
local filesystem = require("filesystem")
local unicode = require("unicode")
local Config = require("system.config")
local GUI = require("system.gui")

local function ensureDirectory(path)
  if filesystem.exists(path) then
    if not filesystem.isDirectory(path) then error("Le chemin existe mais n'est pas un dossier : " .. path) end
    return
  end
  local parent = path:match("^(.*)/[^/]+$")
  if parent and parent ~= "" and parent ~= path then ensureDirectory(parent) end
  local ok, err = filesystem.makeDirectory(path)
  if not ok then error("Impossible de creer " .. path .. ": " .. tostring(err)) end
end

ensureDirectory("/home/LeNoobInconnu/config")
ensureDirectory("/home/LeNoobInconnu/Documents")
ensureDirectory("/home/LeNoobInconnu/Telechargements")
ensureDirectory("/home/LeNoobInconnu/Corbeille")

local ok, err = Config.load()
if not ok then error(err) end
local config = Config.get()
local gui = GUI.new()
local dragging = nil
local dragOffsetX, dragOffsetY = 0, 0
local selectedIcon, lastIconClick, lastIconClickTime = nil, nil, 0
local randomSeed = os.time()
math.randomseed(randomSeed)

local desktopApps = {
  system = {title = "Poste de travail"},
  folders = {title = "Dossiers"},
  settings = {title = "Paramètres"},
  terminal = {title = "Terminal"},
  minecraft = {title = "Minecraft"}
}

local menuItems = {
  {label = "Snake", action = "snake"},
  {label = "Poste de travail", action = "system"},
  {label = "Dossiers", action = "folders"},
  {label = "Paramètres", action = "settings"},
  {label = "Terminal", action = "terminal"},
  {label = "Minecraft", action = "minecraft"},
  {label = "Redémarrer", action = "restart"},
  {label = "Arrêter", action = "shutdown"},
  {label = "Quitter vers OpenOS", action = "exit"}
}

local snake = nil
local loggedIn = true

local function draw()
  gui:draw(config, snake)
end

local function bringToFront(window)
  for index, item in ipairs(gui.windows) do
    if item == window then
      table.remove(gui.windows, index)
      gui.windows[#gui.windows + 1] = window
      return
    end
  end
end

local function refreshFolder(state)
  state.entries = {}
  local iterator, listError = filesystem.list(state.path)
  if not iterator then
    state.message = tostring(listError or "Impossible de lire ce dossier.")
    return
  end
  for entry in iterator do
    local name = entry:gsub("/$", "")
    local path = state.path == "/" and ("/" .. name) or (state.path .. "/" .. name)
    state.entries[#state.entries + 1] = {name = name, directory = filesystem.isDirectory(path)}
  end
  table.sort(state.entries, function(a, b)
    if a.directory ~= b.directory then return a.directory end
    return a.name:lower() < b.name:lower()
  end)
  state.message = nil
end

local function openWindow(app)
  if app == "snake" then
    if snake then
      snake.window.minimized = false
      bringToFront(snake.window)
      return snake.window
    end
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
    return window
  end

  for _, window in ipairs(gui.windows) do
    if window.app == app then
      window.minimized = false
      bringToFront(window)
      return window
    end
  end

  local definition = desktopApps[app]
  if not definition then return nil end
  local state = {}
  if app == "folders" then
    state.path = "/home/LeNoobInconnu"
    refreshFolder(state)
  elseif app == "terminal" then
    state.cwd = "/home/LeNoobInconnu"
    state.input = ""
    state.lines = {"LeNoobInconnu OS - Terminal", "Tapez help pour les commandes."}
  end
  return gui:openWindow(app, definition.title, state)
end

local function closeWindow(window)
  for index, item in ipairs(gui.windows) do
    if item == window then
      table.remove(gui.windows, index)
      if snake and snake.window == window then snake = nil end
      return
    end
  end
end

local function placeFood(game)
  if #game.snake >= game.window.cols * game.window.rows then
    game.won, game.over = true, true
    return
  end
  repeat
    game.food = {x = math.random(1, game.window.cols), y = math.random(1, game.window.rows)}
    for _, segment in ipairs(game.snake) do
      if segment.x == game.food.x and segment.y == game.food.y then
        game.food = nil
        break
      end
    end
  until game.food
end

local function setSnakeDirection(dx, dy)
  if not snake or snake.over then return end
  if dx == -snake.direction.x and dy == -snake.direction.y then return end
  snake.nextDirection = {x = dx, y = dy}
end

local function moveSnake()
  local game = snake
  if not game or game.paused or game.over or game.window.minimized then return end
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
      if not saved then error("Impossible d'enregistrer le meilleur score : " .. tostring(saveError)) end
    end
    game.interval = math.max(0.08, 0.22 - math.floor(game.score / 5) * 0.02)
    placeFood(game)
  else
    table.remove(game.snake)
  end
end

local function executeTerminal(state)
  local command = state.input:match("^%s*(.-)%s*$")
  state.input = ""
  if command == "" then return end
  state.lines[#state.lines + 1] = "> " .. command
  local name, argument = command:match("^(%S+)%s*(.-)$")
  if name == "help" then
    state.lines[#state.lines + 1] = "Commandes: help, ls, pwd, date, echo, clear"
  elseif name == "pwd" then
    state.lines[#state.lines + 1] = state.cwd
  elseif name == "date" then
    state.lines[#state.lines + 1] = os.date("%Y-%m-%d %H:%M:%S")
  elseif name == "ls" then
    local iterator, listError = filesystem.list(state.cwd)
    if not iterator then
      state.lines[#state.lines + 1] = tostring(listError or "Lecture impossible.")
    else
      local entries = {}
      for entry in iterator do entries[#entries + 1] = entry:gsub("/$", "") end
      table.sort(entries)
      state.lines[#state.lines + 1] = #entries > 0 and table.concat(entries, "  ") or "(dossier vide)"
    end
  elseif name == "echo" then
    state.lines[#state.lines + 1] = argument
  elseif name == "clear" then
    state.lines = {}
  else
    state.lines[#state.lines + 1] = "Commande inconnue. Tapez help."
  end
  while #state.lines > 50 do table.remove(state.lines, 1) end
end

local function activateMenuItem(index)
  local item = menuItems[index]
  if not item then return end
  gui.menu = nil
  if item.action == "restart" then
    computer.shutdown(true)
  elseif item.action == "shutdown" then
    computer.shutdown()
  elseif item.action == "exit" then
    loggedIn = false
    gui.windows = {}
    snake = nil
  else
    openWindow(item.action)
  end
end

local function handleMenuTouch(x, y)
  local menuY = math.max(1, gui.height - 3 - (#menuItems + 2))
  if x >= 1 and x <= 27 and y > menuY and y <= menuY + #menuItems then
    activateMenuItem(y - menuY)
  else
    gui.menu = nil
  end
end

local function hitWindow(x, y)
  for index = #gui.windows, 1, -1 do
    local window = gui.windows[index]
    if not window.minimized and x >= window.x and x < window.x + window.width
      and y >= window.y and y < window.y + window.height then
      return window
    end
  end
end

local function parentPath(path)
  local parent = path:match("^(.*)/[^/]+$")
  if not parent or parent == "" then return "/" end
  return parent
end

local function handleAppTouch(window, x, y)
  local relativeX, relativeY = x - window.x, y - window.y
  if window.app == "folders" then
    if relativeY == 3 then
      window.state.path = parentPath(window.state.path)
      refreshFolder(window.state)
    elseif relativeY >= 5 then
      local index = relativeY - 4
      local entry = window.state.entries[index]
      if entry and entry.directory then
        window.state.path = window.state.path == "/" and ("/" .. entry.name)
          or (window.state.path .. "/" .. entry.name)
        refreshFolder(window.state)
      end
    end
  elseif window.app == "settings" and relativeY == 10 then
    local volume = tonumber(config.volume) or 70
    if relativeX >= 2 and relativeX <= 9 then
      config.volume = math.max(0, volume - 5)
    elseif relativeX >= 11 and relativeX <= 18 then
      config.volume = math.min(100, volume + 5)
    end
    local saved, saveError = Config.set("volume", config.volume)
    if not saved then window.state.message = "Erreur de sauvegarde : " .. tostring(saveError) end
  end
end

local function handleWindowTouch(x, y)
  local window = hitWindow(x, y)
  if not window then return false end
  bringToFront(window)
  local relativeX = x - window.x
  if y == window.y then
    if relativeX >= window.width - 4 then
      closeWindow(window)
    elseif relativeX >= window.width - 8 and relativeX <= window.width - 6 then
      window.minimized = true
    else
      dragging = window
      dragOffsetX, dragOffsetY = relativeX, y - window.y
    end
  elseif window.app == "snake" then
    if y == window.y + window.height - 2 then
      if relativeX <= 4 then setSnakeDirection(-1, 0)
      elseif relativeX <= 7 then setSnakeDirection(0, 1)
      elseif relativeX <= 10 then setSnakeDirection(0, -1)
      elseif relativeX <= 13 then setSnakeDirection(1, 0)
      else snake.paused = not snake.paused end
    elseif y >= window.y + 4 and y < window.y + window.height - 3 then
      local centerX = window.x + math.floor(window.width / 2)
      local centerY = window.y + math.floor(window.height / 2)
      if math.abs(x - centerX) > math.abs(y - centerY) then
        setSnakeDirection(x < centerX and -1 or 1, 0)
      else
        setSnakeDirection(0, y < centerY and -1 or 1)
      end
    end
  else
    handleAppTouch(window, x, y)
  end
  return true
end

local function handleTouch(x, y)
  if gui.menu then
    handleMenuTouch(x, y)
    return
  end
  local taskbarY = gui.height - 2
  if y >= taskbarY then
    if x <= 8 then
      gui.menu = {items = menuItems}
    elseif x >= 10 and x <= 18 then
      openWindow("snake")
    else
      local nextX = 20
      local rightLimit = math.max(nextX, gui.width - 17)
      for _, window in ipairs(gui.windows) do
        local labelWidth = unicode.len("[" .. window.taskbarLabel .. "]")
        if nextX + labelWidth < rightLimit then
          if x >= nextX and x < nextX + labelWidth + 2 then
            window.minimized = not window.minimized
            bringToFront(window)
            break
          end
        end
        nextX = nextX + labelWidth + 3
      end
    end
    return
  end

  if handleWindowTouch(x, y) then return end
  local icon = gui:iconAt(x, y)
  if icon then
    local now = computer.uptime()
    if selectedIcon == icon and lastIconClick == icon and now - lastIconClickTime <= 0.45 then
      openWindow(icon)
    end
    selectedIcon = icon
    lastIconClick = icon
    lastIconClickTime = now
    gui.selectedIcon = icon
  else
    selectedIcon, lastIconClick = nil, nil
    gui.selectedIcon = nil
  end
end

local function handleKey(char, code)
  if gui.menu then
    if char == 27 or code == 1 then
      gui.menu = nil
    elseif char and char >= 49 and char <= 57 then
      activateMenuItem(char - 48)
    end
    return
  end

  local active = gui.windows[#gui.windows]
  if not active then return end
  if active.app == "snake" then
    if char == 27 or code == 1 then
      closeWindow(active)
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
      closeWindow(active)
      openWindow("snake")
    end
  elseif active.app == "terminal" then
    if char == 27 or code == 1 then
      closeWindow(active)
    elseif char == 13 or code == 28 then
      executeTerminal(active.state)
    elseif char == 8 or code == 14 then
      active.state.input = active.state.input:sub(1, -2)
    elseif char and char >= 32 and char <= 126 then
      active.state.input = active.state.input .. string.char(char)
    end
  elseif char == 27 or code == 1 then
    closeWindow(active)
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
    elseif name == "drag" and dragging then
      dragging.x = math.max(1, math.min(gui.width - dragging.width + 1, a - dragOffsetX))
      dragging.y = math.max(2, math.min(gui.desktopBottom - dragging.height + 1, b - dragOffsetY))
      draw()
    elseif name == "drop" then
      dragging = nil
    elseif name == "key_down" then
      handleKey(a, b)
      draw()
    elseif name == "screen_resized" then
      gui:refreshResolution()
      draw()
    end

    local now = computer.uptime()
    if snake and not snake.paused and not snake.over and not snake.window.minimized
      and now >= snake.nextMove then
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

while loggedIn do runDesktop() end
