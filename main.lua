local ROOT = "/home/LeNoobInconnuOS"
package.path = ROOT .. "/?.lua;" .. ROOT .. "/?/init.lua;" .. package.path

local component = require("component")
local computer = require("computer")
local event = require("event")
local fs = require("filesystem")
local Config = require("system.config")
local GUI = require("system.gui")
local Apps = require("system.apps")

local config = Config.get()
local gui = GUI.new()
local username = config.username or "Administrateur"
local passwordInput = ""
local loginError = ""
local loggedIn = false
local dragging = nil
local resizing = nil
local dragOffsetX, dragOffsetY = 0, 0
local resizeStartX, resizeStartY, resizeStartWidth, resizeStartHeight

local menuItems = {
  { label = "Explorateur", app = "explorer" },
  { label = "Bloc-notes", app = "notepad" },
  { label = "Calculatrice", app = "calculator" },
  { label = "Terminal", app = "terminal" },
  { label = "Paint", app = "paint" },
  { label = "Parametres", app = "settings" },
  { label = "Gestionnaire des taches", app = "taskmanager" },
  { label = "Horloge", app = "clock" },
  { label = "Calendrier", app = "calendar" },
  { label = "Snake", app = "snake" },
  { label = "Demineur", app = "minesweeper" },
  { label = "Visualiseur d'images", app = "image" },
  { label = "Lecteur texte", app = "text" },
  { label = "Navigateur", app = "browser" },
  { label = "Lecteur musique", app = "music" },
  { label = "Redemarrer", action = "restart" },
  { label = "Arreter", action = "shutdown" },
  { label = "Deconnexion", action = "logout" }
}

local function ensureDirectory(path)
  if not fs.exists(path) then
    local ok, err = fs.makeDirectory(path)
    if not ok then error("Impossible de creer " .. path .. ": " .. tostring(err)) end
  elseif not fs.isDirectory(path) then
    error("Le chemin existe mais n'est pas un dossier : " .. path)
  end
end

local function writeDemo(path, contents)
  if fs.exists(path) then return end
  local file, err = io.open(path, "w")
  if not file then error("Impossible de creer " .. path .. ": " .. tostring(err)) end
  file:write(contents)
  file:close()
end

local function prepareFiles()
  for _, directory in ipairs({
    "/home/LeNoobInconnu", "/home/LeNoobInconnu/Documents",
    "/home/LeNoobInconnu/Telechargements", "/home/LeNoobInconnu/Corbeille",
    "/home/LeNoobInconnu/Images", ROOT .. "/system", ROOT .. "/apps",
    ROOT .. "/users", ROOT .. "/config", ROOT .. "/icons", ROOT .. "/wallpapers"
  }) do ensureDirectory(directory) end
  writeDemo("/home/LeNoobInconnu/Documents/notes.txt", "Bienvenue dans LeNoobInconnu OS 10.\n")
  writeDemo("/home/LeNoobInconnu/Documents/projet.txt", "Mon premier projet OpenComputers.\n")
  writeDemo("/home/LeNoobInconnu/Documents/image.demo", "Image de demonstration - format texte.\n")
  writeDemo("/home/LeNoobInconnu/Documents/musique.demo", "Musique de demonstration - aucun lecteur audio requis.\n")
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

local function addWindow(name)
  local window, err = Apps.launch(gui, name, config, gui.windows)
  if not window then
    gui:createDialog(tostring(err), { "OK" })
  end
end

local function toggleMenu()
  if gui.menu then
    gui.menu = nil
  else
    gui.menu = { items = menuItems }
  end
end

local function handleMenuItem(index)
  local item = menuItems[index]
  if not item then return end
  gui.menu = nil
  if item.app then
    addWindow(item.app)
  elseif item.action == "shutdown" then
    computer.shutdown()
  elseif item.action == "restart" then
    computer.shutdown(true)
  elseif item.action == "logout" then
    gui.windows = {}
    gui.menu = nil
    loggedIn = false
    passwordInput = ""
  end
end

local function draw()
  gui:draw(config)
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

local function windowControl(window, x)
  local relative = x - window.x
  if relative >= window.width - 3 then
    gui:closeWindow(window)
    return true
  elseif relative >= window.width - 7 and relative <= window.width - 5 then
    if window.maximized then
      window.x, window.y, window.width, window.height = table.unpack(window.restore)
      window.maximized = false
    else
      window.restore = { window.x, window.y, window.width, window.height }
      window.x, window.y, window.width, window.height = 1, 1, gui.width, gui.height - 1
      window.maximized = true
    end
    return true
  elseif relative >= window.width - 11 and relative <= window.width - 9 then
    window.minimized = true
    gui:focusVisible()
    return true
  end
  return false
end

local function handleTouch(x, y, button)
  if gui.dialog then
    gui.dialog = nil
    return
  end
  if y == gui.height then
    if x <= 11 then
      toggleMenu()
      return
    end
    if x >= 27 and x <= 38 then
      local pinned = { "explorer", "terminal", "notepad", "calculator" }
      local index = math.floor((x - 27) / 3) + 1
      if pinned[index] then addWindow(pinned[index]) end
      return
    end
    local tabX = 40
    for _, window in ipairs(gui.windows) do
      local label = "[" .. window.title .. "]"
      if tabX + #label < gui.width - 13 and x >= tabX and x < tabX + #label then
        if window.minimized then
          window.minimized = false
          gui:bringToFront(window)
        else
          window.minimized = true
          gui:focusVisible()
        end
        return
      end
      if tabX + #label < gui.width - 13 then tabX = tabX + #label + 1 end
    end
  end
  if gui.menu then
    local menuY = math.max(1, gui.height - #menuItems - 2)
    if x >= 1 and x <= 24 and y > menuY and y <= menuY + #menuItems then
      handleMenuItem(y - menuY)
    else
      gui.menu = nil
    end
    return
  end

  local window = gui:hitWindow(x, y)
  if window then
    gui:bringToFront(window)
    if y == window.y and windowControl(window, x) then return end
    if x == window.x + window.width - 1 and y == window.y + window.height - 1 and not window.maximized then
      resizing = window
      resizeStartX, resizeStartY = x, y
      resizeStartWidth, resizeStartHeight = window.width, window.height
      return
    end
    if y == window.y then
      dragging = window
      dragOffsetX, dragOffsetY = x - window.x, y - window.y
    else
      Apps.click(gui, window, x, y, button)
    end
    return
  end
  if y < gui.height and x <= 18 then
    local icon = math.floor((y + 1) / 2)
    local apps = { "explorer", "explorer", "explorer", "explorer", "network" }
    if apps[icon] then addWindow(apps[icon]) end
  end
end

local function handleKey(char, code)
  if gui.dialog then
    gui.dialog = nil
    return
  end
  if gui.menu then
    if char == 27 or code == 1 then gui.menu = nil
    elseif char and char >= 49 and char <= 57 then handleMenuItem(char - 48)
    elseif char == 13 or code == 28 then handleMenuItem(1) end
    return
  end
  local active = gui.active
  if active and not active.minimized then
    if Apps.key(gui, active, char, code) == "close" then gui:closeWindow(active) end
  elseif char == 13 or code == 28 then
    addWindow("explorer")
  end
end

local function runDesktop()
  draw()
  local nextRefresh = computer.uptime() + 1
  while loggedIn do
    local name, _, a, b, c = event.pull(0.15)
    if name == "touch" then
      handleTouch(a, b, c)
      draw()
    elseif name == "drag" and (dragging or resizing) then
      local window = dragging or resizing
      if resizing then
        window.width = math.max(16, math.min(gui.width - window.x + 1, resizeStartWidth + a - resizeStartX))
        window.height = math.max(5, math.min(gui.height - window.y, resizeStartHeight + b - resizeStartY))
        draw()
      else
      window.x = math.max(1, math.min(gui.width - window.width + 1, a - dragOffsetX))
      window.y = math.max(1, math.min(gui.height - window.height, b - dragOffsetY))
      draw()
      end
    elseif name == "drop" then
      dragging, resizing = nil, nil
      draw()
    elseif name == "key_down" then
      handleKey(a, b)
      draw()
    elseif name == "screen_resized" then
      gui:refreshResolution()
      draw()
    elseif computer.uptime() >= nextRefresh then
      nextRefresh = computer.uptime() + 1
      draw()
    end
  end
end

local ok, err = Config.load()
if not ok then error(err) end
prepareFiles()
while true do
  runLogin()
  runDesktop()
end
