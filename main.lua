local ROOT = "/home/LeNoobInconnuOS"
package.path = ROOT .. "/?.lua;" .. ROOT .. "/?/init.lua;" .. package.path

local computer = require("computer")
local event = require("event")
local filesystem = require("filesystem")
local shell = require("shell")
local unicode = require("unicode")
local Config = require("system.config")
local GUI = require("system.gui")

local APP_DIR = ROOT .. "/apps"
local GITHUB_API = "https://api.github.com/repos/"
local GITHUB_RAW = "https://raw.githubusercontent.com/"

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
ensureDirectory(APP_DIR)

local ok, err = Config.load()
if not ok then error(err) end
local config = Config.get()
local gui = GUI.new()
local dragging = nil
local dragOffsetX, dragOffsetY = 0, 0
local draggingIcon = nil
local selectedIcon, lastIconClick, lastIconClickTime = nil, nil, 0
local openWindow
local rebuildMenuApps

local function loadAppModule(path, expectedId)
  local chunk, syntaxError = loadfile(path)
  if not chunk then return nil, syntaxError end
  local ok, app = pcall(chunk)
  if not ok then return nil, app end
  if type(app) ~= "table" or app.id ~= expectedId or type(app.name) ~= "string"
    or type(app.draw) ~= "function" or type(app.onTouch) ~= "function" then
    return nil, "le fichier ne retourne pas une application valide"
  end
  return app
end

local function scanInstalledApps()
  local iterator, listError = filesystem.list(APP_DIR)
  if not iterator then return nil, tostring(listError or "impossible de lire le dossier apps") end
  local apps, errors = {}, {}
  for entry in iterator do
    local filename = entry:gsub("/$", "")
    local id = filename:match("^([a-z0-9_-]+)%.lua$")
    if id and id ~= "store" and id ~= "catalog" then
      local app, appError = loadAppModule(APP_DIR .. "/" .. filename, id)
      if app then
        apps[id] = app
      else
        errors[#errors + 1] = filename .. " : " .. tostring(appError)
      end
    end
  end
  return apps, errors
end

local installedApps, installedAppErrors = scanInstalledApps()
if not installedApps then error(installedAppErrors) end

local function refreshInstalledApps()
  local apps, errors = scanInstalledApps()
  if not apps then return nil, errors end
  installedApps, installedAppErrors = apps, errors
  if rebuildMenuApps then rebuildMenuApps() end
  for _, window in ipairs(gui.windows) do
    local refreshed = installedApps[window.app]
    if refreshed then
      window.appModule = refreshed
      window.title = refreshed.name
      window.taskbarLabel = refreshed.shortName or refreshed.name
    end
  end
  return installedApps, installedAppErrors
end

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

rebuildMenuApps = function()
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

local function repositoryName()
  local repository = config.storeRepository
  if type(repository) ~= "string" or not repository:match("^[%w_.-]+/[%w_.-]+$") then
    return nil, "Depot GitHub invalide dans la configuration."
  end
  return repository
end

local function fetchAppPage(repository, page)
  local temporary = ROOT .. "/.store-app-list.json"
  if filesystem.exists(temporary) then
    local removed, removeError = filesystem.remove(temporary)
    if not removed then return nil, "nettoyage temporaire impossible : " .. tostring(removeError) end
  end

  local url = GITHUB_API .. repository .. "/contents/apps?ref=main&per_page=100&page=" .. page
  local commandOk, downloaded, downloadError = pcall(shell.execute,
    'wget -f "' .. url .. '" "' .. temporary .. '"')
  if not commandOk or not downloaded then
    local reason = commandOk and downloadError or downloaded
    if filesystem.exists(temporary) then filesystem.remove(temporary) end
    return nil, "GitHub inaccessible : " .. tostring(reason or "wget a échoué")
  end

  local file, openError = io.open(temporary, "r")
  if not file then return nil, "lecture du catalogue impossible : " .. tostring(openError) end
  local contents, readError = file:read("*a")
  file:close()
  if not contents then return nil, "lecture du catalogue impossible : " .. tostring(readError) end

  local removed, removeError = filesystem.remove(temporary)
  if not removed then return nil, "nettoyage du catalogue impossible : " .. tostring(removeError) end
  if not contents:match("^%s*%[") then return nil, "réponse inattendue de l'API GitHub" end
  return contents
end

local function fetchRemoteApps()
  local repository, repositoryError = repositoryName()
  if not repository then return nil, repositoryError end
  local apps, page = {}, 1
  while true do
    local contents, fetchError = fetchAppPage(repository, page)
    if not contents then return nil, fetchError end
    local pageEntries = 0
    for object in contents:gmatch("{(.-)}") do
      local name = object:match('"name"%s*:%s*"([^"]+)"')
      local entryType = object:match('"type"%s*:%s*"([^"]+)"')
      if name then
        pageEntries = pageEntries + 1
        local id = name:match("^([a-z0-9_-]+)%.lua$")
        if entryType == "file" and id and id ~= "catalog" and id ~= "store" then
          local label = id:gsub("_", " "):gsub("^%l", string.upper)
          apps[#apps + 1] = {id = id, name = label}
        end
      end
    end
    if pageEntries < 100 then break end
    page = page + 1
  end
  table.sort(apps, function(a, b) return a.name:lower() < b.name:lower() end)
  return apps
end

local function refreshStore(state)
  local apps, fetchError = fetchRemoteApps()
  if not apps then
    state.message = fetchError
    return nil, fetchError
  end
  local installed, installedErrors = refreshInstalledApps()
  if not installed then
    state.message = "Lecture des applications installées impossible : " .. tostring(installedErrors)
    return nil, state.message
  end
  state.apps = apps
  state.installed = installed
  state.errors = installedAppErrors
  state.selected = math.max(1, math.min(state.selected or 1, #apps))
  state.message = #apps .. " application(s) trouvée(s) sur GitHub."
  return true
end

local function installStoreApp(state, entry)
  local repository, repositoryError = repositoryName()
  if not repository then state.message = repositoryError; return end
  if type(entry) ~= "table" or type(entry.id) ~= "string"
    or not entry.id:match("^[a-z0-9_-]+$") then
    state.message = "Application invalide."
    return
  end

  local temporary = APP_DIR .. "/." .. entry.id .. ".download.lua"
  local target = APP_DIR .. "/" .. entry.id .. ".lua"
  local backup = APP_DIR .. "/." .. entry.id .. ".backup.lua"
  if filesystem.exists(temporary) then
    local removed, removeError = filesystem.remove(temporary)
    if not removed then state.message = "Nettoyage impossible : " .. tostring(removeError); return end
  end

  local url = GITHUB_RAW .. repository .. "/main/apps/" .. entry.id .. ".lua"
  local commandOk, downloaded, downloadError = pcall(shell.execute,
    'wget -f "' .. url .. '" "' .. temporary .. '"')
  if not commandOk or not downloaded then
    local reason = commandOk and downloadError or downloaded
    state.message = "Téléchargement impossible : " .. tostring(reason or "wget a échoué")
    if filesystem.exists(temporary) then filesystem.remove(temporary) end
    return
  end

  local app, appError = loadAppModule(temporary, entry.id)
  if not app then
    state.message = "Fichier d'application invalide : " .. tostring(appError)
    filesystem.remove(temporary)
    return
  end
  if filesystem.exists(backup) then
    local removed, removeError = filesystem.remove(backup)
    if not removed then state.message = "Nettoyage de la sauvegarde impossible : " .. tostring(removeError); return end
  end
  local hadPrevious = filesystem.exists(target)
  if hadPrevious then
    local saved, saveError = filesystem.rename(target, backup)
    if not saved then state.message = "Sauvegarde impossible : " .. tostring(saveError); return end
  end
  local installedFile, installError = filesystem.rename(temporary, target)
  if not installedFile then
    if hadPrevious then
      local restored, restoreError = filesystem.rename(backup, target)
      if not restored then installError = tostring(installError) .. " ; restauration impossible : " .. tostring(restoreError) end
    end
    state.message = "Installation impossible : " .. tostring(installError)
    return
  end
  if hadPrevious then
    local removed, removeError = filesystem.remove(backup)
    if not removed then state.message = "Installée, mais sauvegarde à supprimer : " .. tostring(removeError); return end
  end

  local installedAppsNow, refreshError = refreshInstalledApps()
  if not installedAppsNow then
    state.message = "Installée, mais chargement impossible : " .. tostring(refreshError)
    return
  end
  state.installed = installedAppsNow
  state.message = entry.name .. (hadPrevious and " mise à jour." or " installée.")
end

openWindow = function(app)
  for _, window in ipairs(gui.windows) do
    if window.app == app then
      window.minimized = false
      bringToFront(window)
      if app == "store" then refreshStore(window.state) end
      return window
    end
  end

  if app == "store" then
    local state = {apps = {}, installed = installedApps, selected = 1, message = "Chargement du catalogue..."}
    local window = gui:openWindow("store", "LNI Store", state)
    refreshStore(state)
    return window
  end

  local module = installedApps[app]
  if module then
    local state = module.createState and module.createState() or {}
    local window = gui:openWindow(app, module.name, state)
    window.appModule = module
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

local function uninstallStoreApp(state, entry)
  if not state.installed or not state.installed[entry.id] then
    state.message = "Cette application n'est pas installée."
    return
  end

  local path = APP_DIR .. "/" .. entry.id .. ".lua"
  local commandOk, removed, removeError = pcall(shell.execute, 'rm "' .. path .. '"')
  if not commandOk or not removed then
    local reason = commandOk and removeError or removed
    state.message = "Désinstallation impossible : " .. tostring(reason or "rm a échoué")
    return
  end

  for index = #gui.windows, 1, -1 do
    if gui.windows[index].app == entry.id then
      closeWindow(gui.windows[index])
    end
  end
  local apps, refreshError = refreshInstalledApps()
  if not apps then
    state.message = "Fichier supprimé, mais actualisation impossible : " .. tostring(refreshError)
    return
  end
  state.installed = apps
  state.errors = installedAppErrors
  state.message = entry.name .. " désinstallée."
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
  if window.app == "store" then
    local layout = gui:getStoreLayout(window)
    window.state.page = layout.page
    if relativeY == 2 and relativeX >= window.width - 16 and relativeX < window.width - 2 then
      refreshStore(window.state)
    elseif relativeY == window.height - 2 then
      if relativeX >= window.width - 8 and relativeX < window.width - 1 then
        window.state.page = math.min(layout.page + 1, layout.pageCount)
      elseif relativeX >= window.width - 16 and relativeX < window.width - 9 then
        window.state.page = math.max(layout.page - 1, 1)
      end
    elseif relativeY >= layout.cardTop then
      local cardOffset = math.floor((relativeY - layout.cardTop) / layout.cardStride)
      local index = layout.first + cardOffset
      local cardY = layout.cardTop + cardOffset * layout.cardStride
      local entry = window.state.apps[index]
      if entry and index <= layout.last and relativeY < cardY + 5 then
        window.state.selected = index
        local installed = window.state.installed and window.state.installed[entry.id]
        local onActionButton = relativeX >= layout.actionX and relativeX < window.width - 2
        if onActionButton and relativeY == cardY + 1 then
          if installed then
            openWindow(entry.id)
          else
            installStoreApp(window.state, entry)
          end
        elseif installed and onActionButton and relativeY == cardY + 2 then
          installStoreApp(window.state, entry)
        elseif installed and onActionButton and relativeY == cardY + 3 then
          uninstallStoreApp(window.state, entry)
        end
      end
    end
  elseif window.appModule then
    if window.appModule.onTouch then
      window.appModule.onTouch(window, relativeX, relativeY)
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
      active.appModule.onKey(active, char, code)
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
