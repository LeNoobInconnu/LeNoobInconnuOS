local Snake = {
  id = "snake",
  name = "Snake",
  shortName = "Snake",
  symbol = "SNK",
  version = "1.0",
  description = "Le jeu classique Snake. Mangez les pommes et évitez les murs."
}

local computer = require("computer")

-- Couleurs du jeu
local COLORS = {
  bg = 0x1A252C,
  grid = 0x22323C,
  snake = 0x6CE7A2,
  snakeHead = 0x9FE5FF,
  food = 0xE05555,
  text = 0xFFFFFF,
  accent = 0x9FE5FF
}

-- Configuration de la grille (en caractères)
local GRID_W = 24
local GRID_H = 12
local TICK_RATE = 0.15 -- secondes entre chaque mouvement

local function spawnFood(state)
  local empty = {}
  for x = 1, GRID_W do
    for y = 1, GRID_H do
      local isSnake = false
      for _, segment in ipairs(state.body) do
        if segment.x == x and segment.y == y then
          isSnake = true
          break
        end
      end
      if not isSnake then
        empty[#empty + 1] = {x = x, y = y}
      end
    end
  end
  if #empty > 0 then
    local r = math.random(#empty)
    state.food = empty[r]
  else
    -- Victoire : la grille est pleine
    state.gameOver = true
    state.victory = true
  end
end

function Snake.createState()
  local state = {
    body = {{x = 5, y = 6}, {x = 4, y = 6}, {x = 3, y = 6}},
    dir = {x = 1, y = 0},
    nextDir = {x = 1, y = 0},
    food = {x = 10, y = 6},
    score = 0,
    highScore = 0,
    gameOver = false,
    victory = false,
    paused = false,
    lastTick = computer.uptime()
  }
  spawnFood(state)
  return state
end

local function updateGame(state)
  if state.gameOver or state.paused then return end

  local now = computer.uptime()
  if now - state.lastTick < TICK_RATE then return end
  state.lastTick = now

  -- Appliquer la direction mise en mémoire tampon
  state.dir = state.nextDir

  -- Calculer la nouvelle tête
  local head = state.body[1]
  local newHead = {x = head.x + state.dir.x, y = head.y + state.dir.y}

  -- Vérifier les collisions avec les murs
  if newHead.x < 1 or newHead.x > GRID_W or newHead.y < 1 or newHead.y > GRID_H then
    state.gameOver = true
    return
  end

  -- Vérifier les collisions avec le corps (sauf la queue qui va se déplacer)
  for i = 1, #state.body - 1 do
    if state.body[i].x == newHead.x and state.body[i].y == newHead.y then
      state.gameOver = true
      return
    end
  end

  -- Ajouter la nouvelle tête
  table.insert(state.body, 1, newHead)

  -- Vérifier si on mange la pomme
  if newHead.x == state.food.x and newHead.y == state.food.y then
    state.score = state.score + 10
    if state.score > state.highScore then state.highScore = state.score end
    spawnFood(state)
  else
    -- Retirer la queue si pas de pomme mangée
    table.remove(state.body)
  end
end

function Snake.draw(gui, window, state)
  updateGame(state)

  local x, y, width, height = window.x, window.y, window.width, window.height
  
  -- Centrer la grille si possible
  local offsetX = x + math.floor((width - GRID_W) / 2)
  local offsetY = y + math.floor((height - GRID_H) / 2) + 1

  -- Fond
  gui:fill(x + 1, y + 2, width - 2, height - 3, COLORS.bg)

  -- Affichage des scores en haut
  gui:text(x + 2, y + 2, "Score: " .. state.score, COLORS.accent, COLORS.bg, 15)
  gui:text(x + width - 15, y + 2, "Record: " .. state.highScore, COLORS.text, COLORS.bg, 13)

  -- Dessin de la grille de jeu
  if offsetX > 0 and offsetY > 0 and offsetX + GRID_W <= x + width and offsetY + GRID_H <= y + height - 2 then
    -- Dessiner la pomme
    if state.food then
      gui:text(offsetX + state.food.x - 1, offsetY + state.food.y - 1, "O", COLORS.food, COLORS.bg, 1)
    end

    -- Dessiner le serpent
    for i, segment in ipairs(state.body) do
      local char = (i == 1) and "@" or "o"
      local color = (i == 1) and COLORS.snakeHead or COLORS.snake
      gui:text(offsetX + segment.x - 1, offsetY + segment.y - 1, char, color, COLORS.bg, 1)
    end
  else
    gui:text(x + 2, y + 4, "Fenêtre trop petite pour la grille.", COLORS.food, COLORS.bg, width - 4)
  end

  -- Messages de fin de partie ou pause
  if state.gameOver then
    local msg = state.victory and "VICTOIRE !" or "PERDU !"
    local msg2 = "Cliquez pour recommencer"
    local msgX = x + math.floor((width - #msg) / 2)
    local msgY = y + math.floor(height / 2)
    gui:fill(x + 1, msgY - 1, width - 2, 3, 0x000000)
    gui:text(msgX, msgY, msg, COLORS.food, 0x000000, width)
    gui:text(x + math.floor((width - #msg2) / 2), msgY + 1, msg2, COLORS.text, 0x000000, width)
  elseif state.paused then
    local msg = "PAUSE"
    local msgX = x + math.floor((width - #msg) / 2)
    local msgY = y + math.floor(height / 2)
    gui:fill(x + 1, msgY, width - 2, 1, 0x000000)
    gui:text(msgX, msgY, msg, COLORS.accent, 0x000000, width)
  end
end

function Snake.onKey(window, char, code)
  local state = window.state
  
  if state.gameOver then
    if code == 28 then -- Entrée pour recommencer
      local newState = Snake.createState()
      newState.highScore = state.highScore
      window.state = newState
    end
    return
  end

  if code == 32 or char == 32 then -- Espace pour pause
    state.paused = not state.paused
    return
  end

  -- Gestion des flèches directionnelles (codes OpenComputers)
  -- 200 = Haut, 208 = Bas, 203 = Gauche, 205 = Droite
  if code == 200 and state.dir.y ~= 1 then
    state.nextDir = {x = 0, y = -1}
  elseif code == 208 and state.dir.y ~= -1 then
    state.nextDir = {x = 0, y = 1}
  elseif code == 203 and state.dir.x ~= 1 then
    state.nextDir = {x = -1, y = 0}
  elseif code == 205 and state.dir.x ~= -1 then
    state.nextDir = {x = 1, y = 0}
  end
end

function Snake.onTouch(window, x, y)
  local state = window.state
  
  -- Si game over, clic pour recommencer
  if state.gameOver then
    local newState = Snake.createState()
    newState.highScore = state.highScore
    window.state = newState
    return
  end

  -- Clic pour mettre en pause
  if y <= 2 then
    state.paused = not state.paused
  end
end

return Snake
