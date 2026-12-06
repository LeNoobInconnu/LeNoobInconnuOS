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

local desktopApps = {
  system = {title = "Poste de travail"},
  folders = {title = "Dossiers"},
  settings = {title = "Paramètres"},
  terminal = {title = "Terminal"}
}

local menuApps = {
  {label = "Poste de travail", shortLabel = "PC", symbol = "PC", action = "system"},
  {label = "Fichiers", shortLabel = "Fichiers", symbol = "DIR", action = "folders"},
  {label = "Terminal", shortLabel = "Terminal", symbol = ">_", action = "terminal"},
  {label = "Paramètres", shortLabel = "Réglages", symbol = "CFG", action = "settings"}
}

local powerItems = {
  {label = "Redémarrer", action = "restart"},
  {label = "Éteindre", action = "shutdown"},
  {label = "Quitter vers OpenOS", action = "exit"}
}

local loggedIn = true

local function draw()
  gui:draw(config)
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
      return
    end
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

local function activateMenuItem(item)
  if not item then return end
  gui.menu = nil
  if item.action == "restart" then
    computer.shutdown(true)
  elseif item.action == "shutdown" then
    computer.shutdown()
  elseif item.action == "exit" then
    loggedIn = false
    gui.windows = {}
  else
    openWindow(item.action)
  end
end

local function handleMenuTouch(x, y)
  local menu = gui.menu
  local sidebarWidth = math.min(20, math.max(12, math.floor(menu.width * 0.38)))
  if x >= menu.x and x < menu.x + sidebarWidth then
    for index, item in ipairs(menuApps) do
      if y == menu.y + 3 + index then
        activateMenuItem(item)
        return
      end
    end
    for index, item in ipairs(powerItems) do
      if y == menu.y + menu.height - 4 + index then
        activateMenuItem(item)
        return
      end
    end
  else
    local panelX = menu.x + sidebarWidth + 2
    local tileWidth = math.min(13, math.max(7, math.floor((menu.width - sidebarWidth - 5) / 2)))
    for index, item in ipairs(menuApps) do
      local column = (index - 1) % 2
      local row = math.floor((index - 1) / 2)
      local tileX, tileY = panelX + column * (tileWidth + 1), menu.y + 3 + row * 5
      if x >= tileX and x < tileX + tileWidth and y >= tileY and y < tileY + 4 then
        activateMenuItem(item)
        return
      end
    end
  end
  gui.menu = nil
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
  local relativeY = y - window.y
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
    if x >= 2 and x <= 12 then
      gui.menu = {appItems = menuApps, powerItems = powerItems}
    else
      local nextX = 14
      local rightLimit = math.max(nextX, gui.width - 14)
      for _, window in ipairs(gui.windows) do
        local labelWidth = unicode.len("[" .. window.taskbarLabel .. "]")
        if nextX + labelWidth + 2 < rightLimit then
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
      local item = menuApps[char - 48] or powerItems[char - 52]
      activateMenuItem(item)
    end
    return
  end

  local active = gui.windows[#gui.windows]
  if not active then return end
  if active.app == "terminal" then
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
    if now >= nextRefresh then
      nextRefresh = now + 1
      draw()
    end
  end
end

while loggedIn do runDesktop() end
