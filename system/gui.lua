local component = require("component")
local computer = require("computer")
local unicode = require("unicode")
local gpu = component.gpu

local GUI = {}
GUI.__index = GUI
GUI.name = "lniGUI"

local colors = {
  black = 0x050A14,
  night = 0x071A35,
  navy = 0x003B80,
  blue = 0x007BFF,
  cyan = 0x00D9FF,
  white = 0xDCEBFF,
  panel = 0x0B1424,
  taskbar = 0x060D19,
  border = 0x53677F
}

function GUI.new()
  local width, height = gpu.getResolution()
  return setmetatable({
    gpu = gpu,
    width = width,
    height = height,
    menu = nil,
    windows = {},
    selectedIcon = nil,
    desktopBottom = height - 3
  }, GUI)
end

function GUI:refreshResolution()
  self.width, self.height = gpu.getResolution()
  self.desktopBottom = self.height - 3
  for _, window in ipairs(self.windows) do
    window.x = math.max(1, math.min(window.x, self.width - window.width + 1))
    window.y = math.max(2, math.min(window.y, self.desktopBottom - window.height + 1))
  end
end

function GUI:fill(x, y, width, height, background, character)
  x, y = math.floor(x), math.floor(y)
  local left = math.max(1, x)
  local top = math.max(1, y)
  local right = math.min(self.width, x + width - 1)
  local bottom = math.min(self.height, y + height - 1)
  if right < left or bottom < top then return end
  gpu.setBackground(background or colors.black)
  gpu.fill(left, top, right - left + 1, bottom - top + 1, character or " ")
end

function GUI:text(x, y, value, foreground, background, maxWidth)
  if y < 1 or y > self.height or x > self.width then return end
  value = tostring(value or "")
  local available = maxWidth or (self.width - x + 1)
  if x < 1 then
    value = unicode.sub(value, 2 - x)
    available = available + x - 1
    x = 1
  end
  available = math.min(available, self.width - x + 1)
  if available <= 0 then return end
  value = unicode.sub(value, 1, available)
  gpu.setForeground(foreground or colors.white)
  if background then gpu.setBackground(background) end
  gpu.set(x, y, value)
end

function GUI:createButton(x, y, width, label, selected)
  if width < 3 then return end
  local background = selected and colors.navy or 0x101C2C
  self:fill(x, y, width, 1, background)
  self:text(x + 1, y, label, colors.white, background, width - 2)
end

function GUI:createMenu(x, y, width, items)
  local height = #items + 2
  self:fill(x, y, width, height, colors.panel)
  self:fill(x, y, 2, height, colors.night)
  self:text(x + 3, y, "LNI  |  Demarrer", colors.cyan, colors.panel, width - 4)
  for index, item in ipairs(items) do
    self:text(x + 3, y + index, item.label, colors.white, colors.panel, width - 4)
  end
end

local function desktopIcons()
  return {
    {id = "system", label = "Poste de travail", symbol = "PC", foreground = colors.cyan},
    {id = "folders", label = "Dossiers", symbol = "DIR", foreground = 0xFFD34E},
    {id = "settings", label = "Paramètres", symbol = "CFG", foreground = 0xBEC8D6},
    {id = "terminal", label = "Terminal", symbol = ">_", foreground = 0x6CE7A2},
    {id = "minecraft", label = "Minecraft", symbol = "MC", foreground = 0x79D35B}
  }
end

function GUI:iconAt(x, y)
  local icons = desktopIcons()
  for index, icon in ipairs(icons) do
    local iconY = 3 + (index - 1) * 4
    if x >= 1 and x <= 18 and y >= iconY and y <= iconY + 2 then
      return icon.id
    end
  end
end

function GUI:drawWallpaper()
  self:fill(1, 1, self.width, self.height, colors.black)
  self:fill(1, 1, self.width, math.max(1, math.floor(self.height * 0.3)), colors.night)

  local usableHeight = math.max(1, self.desktopBottom - 1)
  for row = 1, usableHeight do
    local y = row + 1
    local offset = math.floor(row * 0.8)
    local start = math.max(20, math.min(self.width - 1, 18 + offset))
    local length = math.max(0, math.min(math.floor(self.width * 0.26), self.width - start))
    if length > 0 then
      self:fill(start, y, length, 1, row % 3 == 0 and colors.navy or colors.night)
    end
    local secondStart = math.max(1, self.width - 19 - offset)
    local secondLength = math.max(0, math.min(12, self.width - secondStart + 1))
    if secondLength > 0 and row % 2 == 0 then
      self:fill(secondStart, y, secondLength, 1, 0x0A2444)
    end
  end

  local circuitY1 = math.max(2, math.floor(self.height * 0.27))
  local circuitY2 = math.max(circuitY1 + 2, math.floor(self.height * 0.72))
  self:text(20, circuitY1, "+----+--------+----+-----+", 0x07549C)
  self:text(math.max(20, self.width - 28), circuitY1 + 1, "----+--------+---+", 0x07549C)
  self:text(20, circuitY2, "+----+------+--------+---+", 0x06477F)
  self:text(math.max(20, self.width - 28), circuitY2 + 1, "---+------+--------+---+", 0x06477F)
  self:text(27, circuitY1 - 1, "|", 0x0071CC)
  self:text(39, circuitY1 - 1, "|", 0x0071CC)
  self:text(31, circuitY2 + 2, "|", 0x0071CC)
  self:text(47, circuitY2 + 2, "|", 0x0071CC)
end

function GUI:drawLogo()
  if self.width < 42 or self.height < 17 then return end
  local centerX = math.floor(self.width / 2)
  local centerY = math.floor((self.desktopBottom + 2) / 2)
  local chipX, chipY = centerX - 5, centerY - 3

  self:text(chipX - 3, chipY + 1, "====", 0x0064B5)
  self:text(chipX - 3, chipY + 3, "====", 0x0064B5)
  self:text(chipX + 11, chipY + 1, "====", 0x0064B5)
  self:text(chipX + 11, chipY + 3, "====", 0x0064B5)
  self:fill(chipX, chipY, 11, 6, colors.blue)
  self:fill(chipX + 1, chipY + 1, 9, 4, colors.night)
  self:text(chipX + 3, chipY + 2, "LNI", colors.cyan, colors.night, 5)
  self:text(chipX - 1, chipY - 1, "+ + + + +", 0x1486D8)
  self:text(chipX - 1, chipY + 6, "+ + + + +", 0x1486D8)

  local title = "LeNoobInconnu OS"
  local titleX = math.max(1, math.floor((self.width - unicode.len(title)) / 2) + 1)
  self:text(titleX, centerY + 4, title, colors.white, nil, unicode.len(title))
  local underlineWidth = math.min(23, self.width - 2)
  self:fill(math.floor((self.width - underlineWidth) / 2) + 1, centerY + 6,
    underlineWidth, 1, colors.blue)
end

function GUI:drawIcons()
  for index, icon in ipairs(desktopIcons()) do
    local y = 3 + (index - 1) * 4
    if self.selectedIcon == icon.id then
      self:fill(1, y - 1, 19, 4, 0x10284A)
    end
    self:fill(3, y, 9, 2, colors.panel)
    self:fill(4, y, 7, 1, 0x102B4C)
    self:text(5, y, icon.symbol, icon.foreground, 0x102B4C, 6)
    self:text(2, y + 2, icon.label, colors.white, nil, 17)
  end
end

function GUI:drawClock()
  local width = math.min(19, self.width - 2)
  local x = self.width - width - 1
  self:fill(x, 2, width, 4, colors.panel)
  self:text(x, 2, "+" .. string.rep("-", width - 2) .. "+", colors.border, colors.panel, width)
  self:text(x + 1, 3, os.date("%H:%M"), colors.cyan, colors.panel, width - 2)
  self:text(x + 1, 4, os.date("%d/%m/%Y"), colors.white, colors.panel, width - 2)
  self:text(x, 5, "+" .. string.rep("-", width - 2) .. "+", colors.border, colors.panel, width)
end

function GUI:drawDesktop(config)
  self:refreshResolution()
  self:drawWallpaper()
  self:drawIcons()
  self:drawLogo()
  self:drawClock()
end

function GUI:createDesktop(config)
  return self:drawDesktop(config)
end

function GUI:openWindow(app, title, state)
  local width = math.min(54, self.width - 4)
  local height = math.min(15, self.desktopBottom - 3)
  local taskbarLabels = {system = "PC", folders = "DIR", settings = "CFG", terminal = "TERM", minecraft = "MC"}
  local window = {
    app = app,
    title = title,
    taskbarLabel = taskbarLabels[app] or title,
    state = state or {},
    x = math.max(1, math.floor((self.width - width) / 2) + 1),
    y = math.max(2, math.floor((self.desktopBottom - height) / 2)),
    width = width,
    height = height,
    minimized = false
  }
  table.insert(self.windows, window)
  return window
end

function GUI:openSnake()
  local width = math.min(74, self.width - 4)
  local height = math.min(23, self.desktopBottom - 2)
  local window = {
    app = "snake",
    title = "Snake",
    taskbarLabel = "S",
    x = math.max(1, math.floor((self.width - width) / 2) + 1),
    y = math.max(2, math.floor((self.desktopBottom - height) / 2)),
    width = width,
    height = height,
    cols = width - 4,
    rows = height - 7,
    minimized = false
  }
  table.insert(self.windows, window)
  return window
end

function GUI:drawAppWindow(window, config)
  if window.minimized then return end
  local x, y, width, height = window.x, window.y, window.width, window.height
  self:fill(x + 1, y + 1, width, height, colors.black)
  self:fill(x, y, width, height, colors.panel)
  self:fill(x, y, width, 1, colors.navy)
  self:text(x + 1, y, window.title, colors.white, colors.navy, width - 12)
  self:text(x + width - 8, y, "[_]", colors.white, colors.navy, 3)
  self:text(x + width - 4, y, "[X]", colors.white, 0x982D42, 3)

  local state = window.state
  if window.app == "system" then
    self:text(x + 2, y + 2, "Informations du systeme", colors.cyan)
    self:text(x + 2, y + 4, "LeNoobInconnu OS  |  OpenComputers", colors.white)
    self:text(x + 2, y + 5, "Resolution : " .. self.width .. " x " .. self.height, colors.white)
    self:text(x + 2, y + 6, "Memoire libre : " .. math.floor(computer.freeMemory() / 1024) .. " Ko", colors.white)
    self:text(x + 2, y + 7, "Temps actif : " .. math.floor(computer.uptime()) .. " s", colors.white)
  elseif window.app == "folders" then
    self:text(x + 2, y + 2, "Dossier : " .. (state.path or "/home/LeNoobInconnu"), colors.cyan, nil, width - 4)
    self:text(x + 2, y + 3, "[..] Retour au dossier parent", colors.white)
    for index = 1, math.min(#(state.entries or {}), height - 6) do
      local entry = state.entries[index]
      self:text(x + 3, y + 4 + index, (entry.directory and "[D] " or "[F] ") .. entry.name,
        entry.directory and colors.cyan or colors.white, nil, width - 6)
    end
    if state.message then self:text(x + 2, y + height - 2, state.message, colors.white, nil, width - 4) end
  elseif window.app == "settings" then
    self:text(x + 2, y + 2, "Paramètres de l'interface", colors.cyan)
    self:text(x + 2, y + 4, "Couleur du fond : bleu nuit / cyan", colors.white)
    self:text(x + 2, y + 6, "Volume de l'interface : " .. tostring(config.volume or 70) .. "%", colors.white)
    self:text(x + 2, y + 8, "Cliquez sur [-] ou [+] pour modifier le volume.", colors.white)
    self:createButton(x + 2, y + 10, 7, "[-]", false)
    self:createButton(x + 11, y + 10, 7, "[+]", false)
    if state.message then self:text(x + 2, y + height - 2, state.message, colors.cyan) end
  elseif window.app == "terminal" then
    self:text(x + 2, y + 2, "Terminal LNI - commandes : help, ls, pwd, date, clear", colors.cyan, nil, width - 4)
    local available = height - 5
    local first = math.max(1, #state.lines - available + 1)
    for index = first, #state.lines do
      self:text(x + 2, y + 3 + index - first, state.lines[index], colors.white, nil, width - 4)
    end
    self:text(x + 2, y + height - 2, "> " .. state.input .. "_", colors.cyan, nil, width - 4)
  elseif window.app == "minecraft" then
    self:text(x + 2, y + 2, "Minecraft / OpenComputers", colors.cyan)
    self:text(x + 2, y + 4, "Ce bureau fonctionne dans le monde Minecraft.", colors.white)
    self:text(x + 2, y + 6, "Composant modem : " .. (component.isAvailable("modem") and "present" or "absent"), colors.white)
    self:text(x + 2, y + 7, "Composant GPU : present", colors.white)
    self:text(x + 2, y + 8, "Espace libre : " .. math.floor(computer.freeMemory() / 1024) .. " Ko", colors.white)
  end
end

function GUI:drawSnakeWindow(game)
  local window = game.window
  if window.minimized then return end
  local x, y, width, height = window.x, window.y, window.width, window.height
  self:fill(x + 1, y + 1, width, height, colors.black)
  self:fill(x, y, width, height, 0x0B1424)
  self:fill(x, y, width, 1, colors.navy)
  self:text(x + 1, y, "Snake - LeNoobInconnu OS", colors.white, colors.navy, width - 12)
  self:text(x + width - 8, y, "[_]", colors.white, colors.navy, 3)
  self:text(x + width - 4, y, "[X]", colors.white, 0x982D42, 3)
  self:text(x + 2, y + 2, "Score : " .. game.score, colors.white)
  self:text(x + 18, y + 2, "Record : " .. game.highScore, colors.cyan)

  local boardX, boardY = x + 2, y + 4
  self:fill(boardX, boardY, window.cols, window.rows, colors.night)
  for index, segment in ipairs(game.snake) do
    self:text(boardX + segment.x - 1, boardY + segment.y - 1, index == 1 and "@" or "o",
      index == 1 and colors.cyan or 0x6CE7A2, colors.night)
  end
  if game.food then
    self:text(boardX + game.food.x - 1, boardY + game.food.y - 1, "*", 0xFFD34E, colors.night)
  end
  self:text(x + 2, y + height - 2, "<  v  ^  >   Espace: pause   R: rejouer   Esc: fermer",
    colors.white, nil, width - 4)
  if game.over or game.paused then
    local message = game.over and (game.won and "GAGNE !  R: rejouer" or "PERDU !  R: rejouer") or "PAUSE"
    local popupWidth = unicode.len(message) + 2
    local popupX = boardX + math.floor((window.cols - popupWidth) / 2)
    local popupY = boardY + math.floor(window.rows / 2)
    self:fill(popupX, popupY - 1, popupWidth, 3, colors.panel)
    self:text(popupX + 1, popupY, message, colors.white, colors.panel, popupWidth - 2)
  end
end

function GUI:drawTaskbar(config)
  local y = self.height - 2
  self:fill(1, y, self.width, 3, colors.taskbar)
  self:fill(1, y, self.width, 1, colors.border)
  self:text(2, y + 1, "[LNI]", colors.cyan, colors.taskbar, 7)
  self:createButton(10, y + 1, 8, "Snake", false)

  local nextX = 20
  local rightLimit = math.max(nextX, self.width - 17)
  for _, window in ipairs(self.windows) do
    local label = "[" .. window.taskbarLabel .. "]"
    local labelWidth = unicode.len(label)
    if nextX + labelWidth < rightLimit then
      self:createButton(nextX, y + 1, labelWidth + 2, label, not window.minimized)
    end
    nextX = nextX + labelWidth + 3
  end

  self:text(self.width - 15, y + 1, component.isAvailable("modem") and "WIFI" or "WIFI-", colors.cyan,
    colors.taskbar, 6)
  self:text(self.width - 7, y + 1, "VOL", colors.white, colors.taskbar, 4)
  self:text(self.width - 5, y + 2, tostring(config.volume or 70) .. "%", colors.white, colors.taskbar, 5)
end

function GUI:draw(config, game)
  self:drawDesktop(config)
  for _, window in ipairs(self.windows) do
    if window.app == "snake" and game and game.window == window then
      self:drawSnakeWindow(game)
    else
      self:drawAppWindow(window, config)
    end
  end
  self:drawTaskbar(config)
  if self.menu then
    local menuHeight = #self.menu.items + 2
    self:createMenu(1, math.max(1, self.height - 3 - menuHeight), 27, self.menu.items)
  end
end

return GUI
