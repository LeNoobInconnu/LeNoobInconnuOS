local ROOT = "/home/LeNoobInconnuOS"
package.path = ROOT .. "/?.lua;" .. ROOT .. "/?/init.lua;" .. package.path

local computer = require("computer")
local event = require("event")
local filesystem = require("filesystem")
local shell = require("shell")
local unicode = require("unicode")
local Config = require("system.config")
local GUI = require("system.gui")
local AppManager = require("system.app_manager")
local Store = require("system.store")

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

local ok, err = Config.load()
if not ok then error(err) end
local config = Config.get()
local gui = GUI.new()
local appManager = AppManager.new()
local installedApps, installedAppErrors = appManager:refreshInstalled()
if not installedApps then error(installedAppErrors) end
local dragging = nil
local dragOffsetX, dragOffsetY = 0, 0
local draggingIcon = nil
local selectedIcon, lastIconClick, lastIconClickTime = nil, nil, 0
local openWindow

local desktopApps = {
  system = {title = "Poste de travail"},
  folders = {title = "Dossiers"},
  settings = {title = "Paramètres"},
  terminal = {title = "Terminal"},
  updater = {title = "Mise à jour"},
  shortcutManager = {title = "Gestion des raccourcis"}
}

local baseMenuApps = {
  {label = "Poste de travail", shortLabel = "Poste PC", symbol = "PC", action = "system"},
  {label = "Fichiers", shortLabel = "Fichiers", symbol = "DIR", action = "folders"},
  {label = "Terminal", shortLabel = "Terminal", symbol = ">_", action = "terminal"},
  {label = "Paramètres", shortLabel = "Réglages", symbol = "CFG", action = "settings"},
  {label = "Mise à jour", shortLabel = "Mise à jour", symbol = "UPD", action = "updater"},
  {label = "LNI Store", shortLabel = "Store", symbol = "ST", action = "store"}
}

local menuApps = {}
local powerItems = {
  {label = "Redémarrer", action = "restart"},
  {label = "Éteindre", action = "shutdown"},
  {label = "Quitter vers OpenOS", action = "exit"}
}

local loggedIn = true

local function rebuildMenuApps()
  menuApps = {}
  for _, item in ipairs(baseMenuApps) do
    menuApps[#menuApps + 1] = {
      label = item.label, shortLabel = item.shortLabel, symbol = item.symbol, action = item.action
    }
  end
  local ids = {}
  for id in pairs(installedApps) do ids[#ids + 1] = id end
  table.sort(ids)
  local icons = {}
  for _, id in ipairs(ids) do
    local app = installedApps[id]
    menuApps[#menuApps + 1] = {
      label = app.name, shortLabel = app.shortName or app.name,
      symbol = app.symbol or "APP", action = id
    }
    icons[#icons + 1] = app
  end
  gui:setApplicationIcons(icons)
end

rebuildMenuApps()

local appContext = {
  appManager = appManager,
  refreshInstalled = function()
    local apps, errors = appManager:refreshInstalled()
    if not apps then return nil, errors end
    installedApps, installedAppErrors = apps, errors
    rebuildMenuApps()
    for _, window in ipairs(gui.windows) do
      local refreshed = installedApps[window.app]
      if refreshed then
        window.appModule = refreshed
        window.title = refreshed.name
        window.taskbarLabel = refreshed.shortName or refreshed.name
      end
    end
    return installedApps, installedAppErrors
  end,
  openApp = function(id)
    if not openWindow then return nil end
    return openWindow(id)
  end
}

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

local function shortcutState(id)
  if type(config.desktopIcons) ~= "table" then config.desktopIcons = {} end
  local state = config.desktopIcons[id]
  if type(state) ~= "table" then
    state = {}
    config.desktopIcons[id] = state
  end
  return state
end

local function saveShortcuts()
  local saved, saveError = Config.set("desktopIcons", config.desktopIcons)
  if not saved then error("Impossible d'enregistrer les raccourcis : " .. tostring(saveError)) end
end

local function defaultShortcutLabel(id)
  for _, app in ipairs(menuApps) do
    if app.action == id then return app.shortLabel end
  end
  return id
end

local function updateShortcutMenuLabel(id, label)
  for _, app in ipairs(menuApps) do
    if app.action == id then
      app.label = label
      app.shortLabel = label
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

openWindow = function(app)
  for _, window in ipairs(gui.windows) do
    if window.app == app then
      window.minimized = false
      bringToFront(window)
      return window
    end
  end

  local module = app == Store.id and Store or installedApps[app]
  if module then
    local state = module.createState and module.createState(appContext) or {}
    local window = gui:openWindow(app, module.name, state)
    window.appModule = module
    window.appContext = appContext
    if module.onOpen then module.onOpen(state, appContext) end
    return window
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
  elseif app == "updater" then
    state.message = "Cliquez une première fois pour préparer la mise à jour."
  elseif app == "shortcutManager" then
    state.selected = "system"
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

local function performUpdate(state)
  state.busy = true
  local helper = ROOT .. "/.update-runner.lua"
  local helperUrl = "https://raw.githubusercontent.com/LeNoobInconnu/LeNoobInconnuOS/main/system/update-runner.lua"
  local function removeHelper()
    if not filesystem.exists(helper) then return true end
    local removed, removeError = filesystem.remove(helper)
    if not removed then return nil, removeError end
    return true
  end

  state.message = "Téléchargement de l'assistant de mise à jour..."
  draw()

  local removed, removeError = removeHelper()
  if not removed then
    state.message = "Impossible de remplacer l'assistant : " .. tostring(removeError)
    state.confirmUpdate = false
    state.busy = false
    return
  end
  local commandOk, downloaded, downloadError = pcall(shell.execute,
    'wget -f "' .. helperUrl .. '" "' .. helper .. '"')
  if not commandOk or not downloaded then
    local reason = commandOk and downloadError or downloaded
    state.message = "Échec du téléchargement de l'assistant : " .. tostring(reason or "wget a échoué.")
    removed, removeError = removeHelper()
    if not removed then state.message = state.message .. " | Nettoyage impossible : " .. tostring(removeError) end
    state.confirmUpdate = false
    state.busy = false
    return
  end

  local chunk, syntaxError = loadfile(helper)
  if not chunk then
    removed, removeError = removeHelper()
    state.message = "Assistant de mise à jour invalide : " .. tostring(syntaxError)
    if not removed then state.message = state.message .. " | Nettoyage impossible : " .. tostring(removeError) end
    state.confirmUpdate = false
    state.busy = false
    return
  end

  state.message = "L'assistant installe les fichiers..."
  draw()
  local runOk, updated, updateError = pcall(shell.execute, 'lua "' .. helper .. '"')
  removed, removeError = removeHelper()
  if not runOk or not updated then
    local reason = runOk and updateError or updated
    state.message = "Échec de la mise à jour : " .. tostring(reason or "l'assistant a échoué.")
    if not removed then state.message = state.message .. " | Nettoyage impossible : " .. tostring(removeError) end
    state.confirmUpdate = false
    state.busy = false
    return
  end

  state.message = "Mise à jour installée. Redémarrez pour l'utiliser."
  if not removed then state.message = state.message .. " Nettoyage de l'assistant impossible : " .. tostring(removeError) end
  state.confirmUpdate = false
  state.updated = true
  state.busy = false
end

local function showShortcutMenu(id, x, y)
  local shortcut = shortcutState(id)
  local items
  if shortcut.hidden then
    items = {
      {label = "Restaurer sur le bureau", action = "restore"},
      {label = "Renommer le raccourci", action = "rename"}
    }
  else
    items = {
      {label = "Renommer le raccourci", action = "rename"},
      {label = "Retirer du bureau", action = "remove"}
    }
  end
  gui.contextMenu = {id = id, x = x, y = y, items = items}
end

local function handleContextMenuTouch(x, y)
  local menu = gui.contextMenu
  if x < menu.x or x >= menu.x + menu.width then
    gui.contextMenu = nil
    return
  end
  local index = y - menu.y
  local item = menu.items[index]
  if not item then
    gui.contextMenu = nil
    return
  end

  local shortcut = shortcutState(menu.id)
  if item.action == "rename" then
    gui.renamePrompt = {
      id = menu.id,
      value = shortcut.label or defaultShortcutLabel(menu.id)
    }
  elseif item.action == "remove" then
    shortcut.hidden = true
    saveShortcuts()
  elseif item.action == "restore" then
    shortcut.hidden = false
    saveShortcuts()
  end
  gui.contextMenu = nil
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
    shortcutState(item.action).hidden = false
    saveShortcuts()
    openWindow(item.action)
  end
end

local function menuAppAt(x, y)
  local menu = gui.menu
  local sidebarWidth = math.min(20, math.max(12, math.floor(menu.width * 0.38)))
  local visibleApps = math.min(#menuApps, #baseMenuApps)
  if x >= menu.x and x < menu.x + sidebarWidth then
    for index = 1, visibleApps do
      local item = menuApps[index]
      if y == menu.y + 3 + index then
        return item
      end
    end
  else
    local panelX = menu.x + sidebarWidth + 2
    local tileWidth = math.min(13, math.max(7, math.floor((menu.width - sidebarWidth - 5) / 2)))
    for index = 1, visibleApps do
      local item = menuApps[index]
      local column = (index - 1) % 2
      local row = math.floor((index - 1) / 2)
      local tileX, tileY = panelX + column * (tileWidth + 1), menu.y + 3 + row * 5
      if x >= tileX and x < tileX + tileWidth and y >= tileY and y < tileY + 4 then
        return item
      end
    end
  end
end

local function handleMenuTouch(x, y, button)
  local appItem = menuAppAt(x, y)
  if button == 1 and appItem then
    showShortcutMenu(appItem.action, x, y)
    return
  elseif appItem then
    activateMenuItem(appItem)
    return
  end
  if button == 1 then
    gui.menu = nil
    return
  end

  local menu = gui.menu
  local sidebarWidth = math.min(20, math.max(12, math.floor(menu.width * 0.38)))
  if x >= menu.x and x < menu.x + sidebarWidth then
    if y == menu.y + 10 then
      gui.menu = nil
      openWindow("shortcutManager")
      return
    end
    for index, item in ipairs(powerItems) do
      if y == menu.y + menu.height - 4 + index then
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
  local relativeX, relativeY = x - window.x, y - window.y
  if window.appModule then
    if window.appModule.onTouch then
      window.appModule.onTouch(window, relativeX, relativeY, window.appContext)
    end
  elseif window.app == "folders" then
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
  elseif window.app == "updater" and relativeY == 7 then
    if window.state.busy or window.state.updated then return end
    if window.state.confirmUpdate then
      performUpdate(window.state)
    else
      window.state.confirmUpdate = true
      window.state.message = "Cliquez de nouveau pour confirmer."
    end
  elseif window.app == "shortcutManager" then
    local lastVisible = math.min(3 + #menuApps, window.height - 4)
    if relativeY >= 4 and relativeY <= lastVisible then
      local item = menuApps[relativeY - 3]
      if item then window.state.selected = item.action end
    elseif relativeY == window.height - 3 then
      local shortcut = shortcutState(window.state.selected)
      if relativeX >= 2 and relativeX <= 18 then
        gui.renamePrompt = {
          id = window.state.selected,
          value = shortcut.label or defaultShortcutLabel(window.state.selected)
        }
      elseif relativeX >= 20 and relativeX <= 38 then
        shortcut.hidden = not shortcut.hidden
        saveShortcuts()
      end
    end
  end
end

local function toggleMaximize(window)
  if window.maximized then
    local restore = window.restoreGeometry
    if restore then
      window.x, window.y = restore.x, restore.y
      window.width, window.height = restore.width, restore.height
    end
    window.maximized = false
    window.restoreGeometry = nil
  else
    window.restoreGeometry = {
      x = window.x,
      y = window.y,
      width = window.width,
      height = window.height
    }
    window.maximized = true
    window.x, window.y = 1, 2
    window.width, window.height = gui.width, math.max(1, gui.desktopBottom - 1)
  end
end

local function handleWindowTouch(x, y)
  local window = hitWindow(x, y)
  if not window then return false end
  bringToFront(window)
  local relativeX = x - window.x
  if y == window.y then
    if relativeX >= window.width - 3 then
      closeWindow(window)
    elseif relativeX >= window.width - 6 then
      toggleMaximize(window)
    elseif relativeX >= window.width - 9 then
      window.minimized = true
    elseif not window.maximized then
      dragging = window
      dragOffsetX, dragOffsetY = relativeX, y - window.y
    end
  else
    handleAppTouch(window, x, y)
  end
  return true
end

local function handleTouch(x, y, button)
  if gui.renamePrompt then return end
  if gui.contextMenu then
    handleContextMenuTouch(x, y)
    return
  end
  if gui.menu then
    handleMenuTouch(x, y, button)
    return
  end
  if button == 1 then
    local icon = gui:iconAt(x, y, config)
    if icon then
      showShortcutMenu(icon, x, y)
    else
      gui.contextMenu = nil
    end
    return
  end
  local taskbarY = gui.height - 3
  if y >= taskbarY then
    local taskbar = gui:getTaskbarLayout()
    if x >= taskbar.startX and x < taskbar.startX + taskbar.startWidth then
      gui.menu = {appItems = menuApps, powerItems = powerItems}
    else
      for _, button in ipairs(taskbar.buttons) do
        if x >= button.x and x < button.x + button.width then
          button.window.minimized = not button.window.minimized
          bringToFront(button.window)
          break
        end
      end
    end
    return
  end

  if handleWindowTouch(x, y) then return end
  local icon, iconX, iconY = gui:iconAt(x, y, config)
  if icon then
    local now = computer.uptime()
    if selectedIcon == icon and lastIconClick == icon and now - lastIconClickTime <= 0.45 then
      openWindow(icon)
    end
    selectedIcon = icon
    lastIconClick = icon
    lastIconClickTime = now
    gui.selectedIcon = icon
    draggingIcon = {
      id = icon,
      offsetX = x - iconX,
      offsetY = y - iconY,
      moved = false
    }
  else
    selectedIcon, lastIconClick = nil, nil
    gui.selectedIcon = nil
    draggingIcon = nil
  end
end

local function handleKey(char, code)
  if gui.renamePrompt then
    local prompt = gui.renamePrompt
    if char == 27 or code == 1 then
      gui.renamePrompt = nil
    elseif char == 13 or code == 28 then
      local label = prompt.value:match("^%s*(.-)%s*$")
      if label ~= "" then
        shortcutState(prompt.id).label = label
        updateShortcutMenuLabel(prompt.id, label)
        saveShortcuts()
      end
      gui.renamePrompt = nil
    elseif char == 8 or code == 14 then
      prompt.value = unicode.sub(prompt.value, 1, math.max(0, unicode.len(prompt.value) - 1))
    elseif char and char >= 32 and char <= 0x10FFFF and unicode.len(prompt.value) < 24 then
      prompt.value = prompt.value .. unicode.char(char)
    end
    return
  end

  if gui.menu then
    if char == 27 or code == 1 then
      gui.menu = nil
    elseif char and char >= 49 and char <= 57 then
      local number = char - 48
      local item = menuApps[number] or powerItems[number - #menuApps]
      activateMenuItem(item)
    end
    return
  end

  local active = gui.windows[#gui.windows]
  if not active then return end
  if active.appModule then
    if active.appModule.onKey then
      active.appModule.onKey(active, char, code, active.appContext)
    elseif char == 27 or code == 1 then
      closeWindow(active)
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
    local name, _, a, b, c = event.pull(0.05)
    if name == "touch" then
      handleTouch(a, b, c)
      draw()
    elseif name == "drag" and draggingIcon then
      local shortcut = shortcutState(draggingIcon.id)
      local nextX, nextY = gui:snapIcon(a - draggingIcon.offsetX, b - draggingIcon.offsetY)
      if shortcut.x ~= nextX or shortcut.y ~= nextY then
        shortcut.x, shortcut.y = nextX, nextY
        draggingIcon.moved = true
      end
      draw()
    elseif name == "drag" and dragging then
      dragging.x = math.max(1, math.min(gui.width - dragging.width + 1, a - dragOffsetX))
      dragging.y = math.max(2, math.min(gui.desktopBottom - dragging.height + 1, b - dragOffsetY))
      draw()
    elseif name == "drop" then
      dragging = nil
      if draggingIcon and draggingIcon.moved then saveShortcuts() end
      draggingIcon = nil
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
