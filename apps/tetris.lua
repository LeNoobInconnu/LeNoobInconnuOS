local Tetris = {
  id = "tetris",
  name = "Tetris",
  shortName = "Tetris",
  symbol = "TET",
  version = "1.0",
  description = "Tetris optimisé avec graphismes en blocs et gestion anti-lag."
}

local computer = require("computer")

-- Configuration
local GRID_W = 10
local GRID_H = 20
local TICK_RATE = 0.5 -- secondes entre chaque descente automatique
local FAST_TICK = 0.05 -- vitesse quand on appuie sur Bas

-- Couleurs (Foreground, Background)
local COLORS = {
  I = {fg = 0x00FFFF, bg = 0x10273C},
  J = {fg = 0x0000FF, bg = 0x10273C},
  L = {fg = 0xFFA500, bg = 0x10273C},
  O = {fg = 0xFFFF00, bg = 0x10273C},
  S = {fg = 0x00FF00, bg = 0x10273C},
  T = {fg = 0x800080, bg = 0x10273C},
  Z = {fg = 0xFF0000, bg = 0x10273C},
  ghost = {fg = 0x666666, bg = 0x10273C},
  bg = {fg = 0x10273C, bg = 0x10273C}
}

-- Formes des pièces (matrices)
local SHAPES = {
  I = {{1,1,1,1}},
  J = {{1,0,0}, {1,1,1}},
  L = {{0,0,1}, {1,1,1}},
  O = {{1,1}, {1,1}},
  S = {{0,1,1}, {1,1,0}},
  T = {{0,1,0}, {1,1,1}},
  Z = {{1,1,0}, {0,1,1}}
}

local TYPES = {"I", "J", "L", "O", "S", "T", "Z"}

-- Fonctions mathématiques et logiques
local function rotate(shape)
  local rows = #shape
  local cols = #shape[1]
  local new = {}
  for c = 1, cols do
    new[c] = {}
    for r = rows, 1, -1 do
      new[c][#new[c] + 1] = shape[r][c]
    end
  end
  return new
end

local function copyShape(shape)
  local new = {}
  for r = 1, #shape do
    new[r] = {}
    for c = 1, #shape[r] do
      new[r][c] = shape[r][c]
    end
  end
  return new
end

local function newPiece()
  local t = TYPES[math.random(#TYPES)]
  return {
    type = t,
    shape = copyShape(SHAPES[t]),
    x = math.floor((GRID_W - #SHAPES[t][1]) / 2) + 1,
    y = 1
  }
end

local function checkCollision(grid, piece, offsetX, offsetY)
  for r = 1, #piece.shape do
    for c = 1, #piece.shape[r] do
      if piece.shape[r][c] == 1 then
        local gx = piece.x + c - 1 + offsetX
        local gy = piece.y + r - 1 + offsetY
        if gx < 1 or gx > GRID_W or gy > GRID_H then return true end
        if gy >= 1 and grid[gy][gx] ~= 0 then return true end
      end
    end
  end
  return false
end

local function lockPiece(grid, piece)
  for r = 1, #piece.shape do
    for c = 1, #piece.shape[r] do
      if piece.shape[r][c] == 1 then
        local gx = piece.x + c - 1
        local gy = piece.y + r - 1
        if gy >= 1 and gy <= GRID_H and gx >= 1 and gx <= GRID_W then
          grid[gy][gx] = piece.type
        end
      end
    end
  end
end

local function clearLines(grid)
  local linesCleared = 0
  for r = GRID_H, 1, -1 do
    local full = true
    for c = 1, GRID_W do
      if grid[r][c] == 0 then full = false; break end
    end
    if full then
      linesCleared = linesCleared + 1
      table.remove(grid, r)
      local emptyRow = {}
      for c = 1, GRID_W do emptyRow[c] = 0 end
      table.insert(grid, 1, emptyRow)
    end
  end
  return linesCleared
end

-- Moteur de jeu
local function spawnPiece(state)
  state.piece = newPiece()
  state.nextPiece = newPiece()
  state.lastTick = computer.uptime()
  if checkCollision(state.grid, state.piece, 0, 0) then
    state.gameOver = true
  end
end

local function updateGame(state)
  if state.gameOver or state.paused then return end

  local now = computer.uptime()
  local tickSpeed = state.fastDrop and FAST_TICK or TICK_RATE
  if now - state.lastTick < tickSpeed then return end
  state.lastTick = now

  -- Descente
  if not checkCollision(state.grid, state.piece, 0, 1) then
    state.piece.y = state.piece.y + 1
  else
    -- Blocage
    lockPiece(state.grid, state.piece)
    local cleared = clearLines(state.grid)
    if cleared > 0 then
      state.score = state.score + (cleared == 1 and 100 or cleared == 2 and 300 or cleared == 3 and 500 or 800)
      state.lines = state.lines + cleared
      state.level = math.floor(state.lines / 10) + 1
    end
    spawnPiece(state)
  end
end

-- Rendu ultra-optimisé (batch GPU)
local function drawGrid(gui, startX, startY, state)
  local gpu = gui.gpu
  local grid = state.grid

  -- Calcul de la pièce "fantôme" (ghost piece)
  local ghostY = state.piece.y
  while not checkCollision(grid, state.piece, 0, ghostY - state.piece.y + 1) do
    ghostY = ghostY + 1
  end

  -- Préparation des buffers par couleur
  -- Pour optimiser, on regroupe les fill par caractère pour réduire les appels GPU
  local blocks = {} -- blocks[char][color] = { {x,y}, ... }
  
  local function addBlock(gx, gy, type)
    local color = COLORS[type]
    if not blocks[color.fg] then blocks[color.fg] = {} end
    if not blocks[color.fg][color.bg] then blocks[color.fg][color.bg] = {} end
    table.insert(blocks[color.fg][color.bg], {gx, gy})
  end

  -- 1. Remplir la grille fixe
  for r = 1, GRID_H do
    for c = 1, GRID_W do
      if grid[r][c] ~= 0 then
        addBlock(c, r, grid[r][c])
      end
    end
  end

  -- 2. Ajouter le fantôme
  for r = 1, #state.piece.shape do
    for c = 1, #state.piece.shape[r] do
      if state.piece.shape[r][c] == 1 then
        local gx = state.piece.x + c - 1
        local gy = ghostY + r - 1
        if gy ~= state.piece.y + r - 1 then -- Ne pas dessiner si superposé
          addBlock(gx, gy, "ghost")
        end
      end
    end
  end

  -- 3. Ajouter la pièce active
  for r = 1, #state.piece.shape do
    for c = 1, #state.piece.shape[r] do
      if state.piece.shape[r][c] == 1 then
        addBlock(state.piece.x + c - 1, state.piece.y + r - 1, state.piece.type)
      end
    end
  end

  -- 4. Rendu batch (un seul appel par couleur)
  -- On utilise '█' pour les blocs pleins.
  for fg, bgs in pairs(blocks) do
    for bg, coords in pairs(bgs) do
      gpu.setForeground(fg)
      gpu.setBackground(bg)
      for _, pos in ipairs(coords) do
        gpu.set(startX + (pos[1] - 1) * 2, startY + pos[2] - 1, "██")
      end
    end
  end
end

function Tetris.createState()
  local grid = {}
  for r = 1, GRID_H do
    grid[r] = {}
    for c = 1, GRID_W do grid[r][c] = 0 end
  end
  local state = {
    grid = grid,
    score = 0,
    lines = 0,
    level = 1,
    gameOver = false,
    paused = false,
    lastTick = computer.uptime()
  }
  spawnPiece(state)
  return state
end

function Tetris.draw(gui, window, state)
  updateGame(state)

  local x, y, width, height = window.x, window.y, window.width, window.height
  
  -- Fond de la fenêtre
  gui:fill(x + 1, y + 2, width - 2, height - 3, 0x10273C)

  -- Centrage du plateau (largeur 20 caractères, hauteur 20 lignes)
  local boardW = GRID_W * 2
  local offsetX = x + math.floor((width - boardW) / 2)
  local offsetY = y + 3

  if offsetX < x + 1 or offsetY + GRID_H > y + height - 1 then
    gui:text(x + 2, y + 4, "Fenêtre trop petite", 0xFF0000, 0x10273C)
    return
  end

  -- Bordure du plateau
  gui:fill(offsetX - 1, offsetY - 1, boardW + 2, GRID_H + 2, 0x333333)
  
  -- Rendu du plateau
  drawGrid(gui, offsetX, offsetY, state)

  -- Interface à droite (ou en haut si trop petit)
  local uiX = offsetX + boardW + 3
  if uiX + 15 > x + width then
    uiX = x + 2 -- Mode compact
  end

  gui:text(uiX, offsetY, "SCORE", 0x9FE5FF, 0x10273C)
  gui:text(uiX, offsetY + 1, tostring(state.score), 0xFFFFFF, 0x10273C)
  
  gui:text(uiX, offsetY + 3, "NIVEAU", 0x9FE5FF, 0x10273C)
  gui:text(uiX, offsetY + 4, tostring(state.level), 0xFFFFFF, 0x10273C)

  gui:text(uiX, offsetY + 6, "LIGNES", 0x9FE5FF, 0x10273C)
  gui:text(uiX, offsetY + 7, tostring(state.lines), 0xFFFFFF, 0x10273C)

  -- Prochaine pièce
  gui:text(uiX, offsetY + 9, "SUIVANT", 0x9FE5FF, 0x10273C)
  local nextShape = state.nextPiece.shape
  for r = 1, #nextShape do
    for c = 1, #nextShape[r] do
      if nextShape[r][c] == 1 then
        local color = COLORS[state.nextPiece.type]
        gui.gpu.setForeground(color.fg)
        gui.gpu.setBackground(color.bg)
        gui.gpu.set(uiX + (c - 1) * 2, offsetY + 10 + r - 1, "██")
      end
    end
  end

  -- Messages de fin / pause
  if state.gameOver then
    local msg = "GAME OVER"
    gui:fill(offsetX, offsetY + 8, boardW, 3, 0x000000)
    gui:text(offsetX + math.floor((boardW - #msg) / 2), offsetY + 9, msg, 0xFF0000, 0x000000)
  elseif state.paused then
    local msg = "PAUSE"
    gui:fill(offsetX, offsetY + 8, boardW, 3, 0x000000)
    gui:text(offsetX + math.floor((boardW - #msg) / 2), offsetY + 9, msg, 0x9FE5FF, 0x000000)
  end
end

function Tetris.onKey(window, char, code)
  local state = window.state
  
  if state.gameOver then
    if code == 28 then -- Entrée
      local newScore = state.score
      window.state = Tetris.createState()
    end
    return
  end

  if code == 32 or char == 32 then -- Espace
    state.paused = not state.paused
    return
  end
  if state.paused then return end

  -- Flèches (codes OC : 200=Haut, 208=Bas, 203=Gauche, 205=Droite)
  if code == 203 then -- Gauche
    if not checkCollision(state.grid, state.piece, -1, 0) then
      state.piece.x = state.piece.x - 1
    end
  elseif code == 205 then -- Droite
    if not checkCollision(state.grid, state.piece, 1, 0) then
      state.piece.x = state.piece.x + 1
    end
  elseif code == 200 then -- Haut (Rotation)
    local rotated = rotate(state.piece.shape)
    local oldShape = state.piece.shape
    state.piece.shape = rotated
    -- Wall kick basique : si collision, on essaie de décaler
    if checkCollision(state.grid, state.piece, 0, 0) then
      if not checkCollision(state.grid, state.piece, 1, 0) then
        state.piece.x = state.piece.x + 1
      elseif not checkCollision(state.grid, state.piece, -1, 0) then
        state.piece.x = state.piece.x - 1
      else
        state.piece.shape = oldShape -- Annuler
      end
    end
  elseif code == 208 then -- Bas (Descente rapide)
    state.fastDrop = true
  end
end

-- Détection du relâchement de touche pour arrêter la descente rapide
-- (Note: dans l'OS, on utilise souvent une temporisation. On réinitialise ici manuellement)
function Tetris.onTouch(window, x, y)
  local state = window.state
  if state.gameOver then
    window.state = Tetris.createState()
  else
    state.paused = not state.paused
  end
  state.fastDrop = false
end

return Tetris
