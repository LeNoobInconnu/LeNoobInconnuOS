local fs = require("filesystem")
local computer = require("computer")

local Apps = {}
local home = "/home/LeNoobInconnu"
local clipboardPath
local clipboardCut = false

local function isEnter(char, code)
  return char == 13 or code == 28
end

local function isBackspace(char, code)
  return char == 8 or code == 14
end

local function join(path, name)
  if path == "/" then return "/" .. name end
  return path:gsub("/+$", "") .. "/" .. name
end

local function readFile(path)
  local file, err = io.open(path, "r")
  if not file then return nil, err end
  local data = file:read("*a")
  file:close()
  return data
end

local function writeFile(path, content)
  local file, err = io.open(path, "w")
  if not file then return nil, err end
  file:write(content or "")
  file:close()
  return true
end

local function listDirectory(path)
  local items = {}
  local iterator, err = fs.list(path)
  if not iterator then return nil, err or ("Lecture impossible : " .. path) end
  for item in iterator do
    table.insert(items, item:gsub("/$", ""))
  end
  table.sort(items)
  return items
end

local function lines(text)
  local result = {}
  for line in (tostring(text or "") .. "\n"):gmatch("(.-)\n") do
    table.insert(result, line)
  end
  return result
end

local function drawText(gui, window, text, firstLine, color)
  local content = lines(text)
  local limit = window.height - 3
  for index = 1, limit do
    local value = content[firstLine + index - 1]
    if not value then break end
    gui:text(window.x + 1, window.y + index, value, color or 0x101010, 0xE1E1E1, window.width - 2)
  end
end

local function makeApp(name)
  local app = { name = name }
  app.draw = function(gui, window)
    if name == "explorer" then
      local state = window.state
      gui:text(window.x + 1, window.y + 1, state.path, 0x101010, 0xE1E1E1, window.width - 2)
      gui:text(window.x + 1, window.y + 2, "Fichiers (Entree ouvrir, Backspace retour)", 0x404040, 0xE1E1E1, window.width - 2)
      for i = 1, math.min(#state.items, window.height - 6) do
        local mark = (i == state.selected) and "> " or "  "
        gui:text(window.x + 1, window.y + 2 + i, mark .. state.items[i], 0x101010, 0xE1E1E1, window.width - 2)
      end
      gui:text(window.x + 1, window.y + window.height - 2, state.message or "n:dossier f:fichier c:copier x:couper v:coller r:renommer d:corbeille", 0x404040, 0xE1E1E1, window.width - 2)
      gui:text(window.x + 1, window.y + window.height - 1, "Entree ouvrir | Backspace retour", 0x404040, 0xE1E1E1, window.width - 2)
    elseif name == "notepad" or name == "text" then
      gui:text(window.x + 1, window.y + 1, window.state.path or "Sans titre", 0x404040, 0xE1E1E1, window.width - 2)
      drawText(gui, window, window.state.content, 1)
      gui:text(window.x + 1, window.y + window.height - 1, window.state.status or "Texte au clavier | Ctrl+S sauvegarder | Esc fermer", 0x404040, 0xE1E1E1, window.width - 2)
    elseif name == "terminal" then
      local content = window.state.output
      drawText(gui, window, table.concat(content, "\n"), math.max(1, #content - window.height + 5), 0x008000)
      gui:text(window.x + 1, window.y + window.height - 2, "> " .. window.state.input, 0xFFFFFF, 0x202020, window.width - 2)
      gui:text(window.x + 1, window.y + window.height - 1, "ls pwd cd cat echo mkdir touch rm clear", 0x404040, 0xE1E1E1, window.width - 2)
    elseif name == "calculator" then
      gui:text(window.x + 2, window.y + 2, "Calculatrice (ex: 12 * 4)", 0x101010, 0xE1E1E1, window.width - 4)
      gui:text(window.x + 2, window.y + 4, "> " .. window.state.input, 0x101010, 0xE1E1E1, window.width - 4)
      gui:text(window.x + 2, window.y + 6, "Resultat : " .. tostring(window.state.result or ""), 0x0078D7, 0xE1E1E1, window.width - 4)
      gui:text(window.x + 2, window.y + window.height - 1, "Entree calculer | Esc fermer", 0x404040, 0xE1E1E1, window.width - 4)
    elseif name == "settings" then
      gui:text(window.x + 2, window.y + 2, "Couleur du bureau", 0x101010, 0xE1E1E1)
      gui:text(window.x + 2, window.y + 3, "[1] Bleu  [2] Turquoise  [3] Gris  [4] Noir", 0x101010, 0xE1E1E1)
      gui:text(window.x + 2, window.y + 5, "Fond d'ecran : " .. string.format("0x%06X", window.state.config.wallpaper), 0x101010, 0xE1E1E1)
      gui:text(window.x + 2, window.y + 7, "Volume : " .. tostring(window.state.config.volume) .. "%  (- / +)", 0x101010, 0xE1E1E1)
      gui:text(window.x + 2, window.y + 9, "Fuseau horaire : " .. tostring(window.state.config.timezoneOffset) .. " h (g / h)", 0x101010, 0xE1E1E1)
      gui:text(window.x + 2, window.y + 11, "Compte : " .. window.state.config.username, 0x101010, 0xE1E1E1)
      gui:text(window.x + 2, window.y + 13, "Memoire libre : " .. tostring(math.floor(computer.freeMemory() / 1024)) .. " Ko", 0x101010, 0xE1E1E1)
      gui:text(window.x + 2, window.y + 15, window.state.message or "", 0x007800, 0xE1E1E1, window.width - 4)
    elseif name == "taskmanager" then
      gui:text(window.x + 1, window.y + 1, "Applications ouvertes", 0x101010, 0xE1E1E1)
      for i = 1, math.min(#window.state.windows, window.height - 5) do
        local opened = window.state.windows[i]
        gui:text(window.x + 1, window.y + i + 1, string.format("%d. %s%s", i, opened.title, opened.minimized and " (reduite)" or ""), 0x101010, 0xE1E1E1, window.width - 2)
      end
      gui:text(window.x + 1, window.y + window.height - 2, "Memoire libre : " .. tostring(math.floor(computer.freeMemory() / 1024)) .. " Ko", 0x404040, 0xE1E1E1, window.width - 2)
      gui:text(window.x + 1, window.y + window.height - 1, "Appuyez sur 1-9 pour fermer une application", 0x404040, 0xE1E1E1, window.width - 2)
    elseif name == "clock" then
      gui:text(window.x + 2, window.y + 3, os.date("%H:%M:%S"), 0x0078D7, 0xE1E1E1, window.width - 4)
      gui:text(window.x + 2, window.y + 5, os.date("%A %d %B %Y"), 0x101010, 0xE1E1E1, window.width - 4)
    elseif name == "calendar" then
      gui:text(window.x + 2, window.y + 2, os.date("%B %Y"), 0x0078D7, 0xE1E1E1, window.width - 4)
      gui:text(window.x + 2, window.y + 4, "Lu Ma Me Je Ve Sa Di", 0x101010, 0xE1E1E1, window.width - 4)
      gui:text(window.x + 2, window.y + 6, os.date("%d"), 0x101010, 0xE1E1E1, window.width - 4)
    elseif name == "paint" then
      gui:text(window.x + 2, window.y + 2, "Paint (demo texte)", 0x101010, 0xE1E1E1)
      gui:text(window.x + 2, window.y + 4, "Utilisez les touches pour dessiner :", 0x101010, 0xE1E1E1)
      gui:text(window.x + 2, window.y + 6, window.state.canvas, 0x0078D7, 0xE1E1E1, window.width - 4)
    elseif name == "snake" or name == "minesweeper" or name == "image" or name == "network"
      or name == "browser" or name == "music" then
      gui:text(window.x + 2, window.y + 2, window.state.message, 0x101010, 0xE1E1E1, window.width - 4)
      if name == "image" then drawText(gui, window, window.state.content or "Fichier image de demonstration.", 4) end
      if name == "browser" then
        gui:text(window.x + 2, window.y + 4, "Navigateur minimal. Une connexion Internet est necessaire.", 0x101010, 0xE1E1E1, window.width - 4)
        gui:text(window.x + 2, window.y + 6, "URL : " .. (window.state.url or "https://"), 0x0078D7, 0xE1E1E1, window.width - 4)
      end
    end
  end
  return app
end

function Apps.launch(gui, name, config, allWindows)
  local names = {
    explorer = "Gestionnaire de fichiers", notepad = "Bloc-notes", text = "Lecteur texte",
    terminal = "Terminal", calculator = "Calculatrice", settings = "Parametres",
    taskmanager = "Gestionnaire des taches", paint = "Paint", clock = "Horloge",
    calendar = "Calendrier", snake = "Snake", minesweeper = "Demineur",
    image = "Visualiseur d'images", network = "Reseau", browser = "Navigateur",
    music = "Lecteur musique"
  }
  if not names[name] then return nil, "Application inconnue : " .. tostring(name) end
  local state = {}
  if name == "explorer" then
    state.path, state.items, state.selected = home, listDirectory(home), 1
    state.items = state.items or {}
  elseif name == "notepad" or name == "text" then
    state.path = join(home, "Documents/notes.txt")
    state.content = readFile(state.path) or ""
  elseif name == "terminal" then
    state.cwd, state.input, state.output = home, "", { "LeNoobInconnu OS - Terminal", "Tapez help pour les commandes." }
  elseif name == "calculator" then
    state.input, state.result = "", ""
  elseif name == "settings" then
    state.config = config
  elseif name == "taskmanager" then
    state.windows = allWindows
  elseif name == "paint" then
    state.canvas = "[                                     ]"
  elseif name == "image" then
    state.content = readFile(join(home, "Documents/image.demo")) or "Fichier image de demonstration."
  elseif name == "snake" then
    state.message = "Demo Snake : appuyez sur Echap pour revenir au bureau."
  elseif name == "minesweeper" then
    state.message = "Demineur : grille de demonstration. L'interaction arrive via les clics."
  elseif name == "network" then
    state.message = "Etat reseau : consultez les composants Internet/modem installes."
  elseif name == "browser" then
    state.message = "Navigateur simple - saisissez une URL dans une future version."
    state.url = "https://"
  elseif name == "music" then
    state.message = "Lecteur de demonstration : musique.demo est un fichier texte, aucun son n'est decode."
  end
  local width, height = math.min(60, gui.width - 4), math.min(22, gui.height - 3)
  local window = gui:createWindow(names[name], 3 + (#gui.windows * 2), 2 + (#gui.windows * 1), width, height, makeApp(name), state)
  return window
end

local function refreshExplorer(state)
  local items, err = listDirectory(state.path)
  if items then
    state.items = items
  else
    state.items = {}
    state.message = tostring(err)
  end
  state.selected = math.max(1, math.min(state.selected, #state.items))
end

local function tokenize(command)
  local args, word, quote, escaped = {}, {}, nil, false
  for index = 1, #command do
    local char = command:sub(index, index)
    if escaped then
      table.insert(word, char)
      escaped = false
    elseif char == "\\" then
      escaped = true
    elseif quote then
      if char == quote then quote = nil else table.insert(word, char) end
    elseif char == "\"" or char == "'" then
      quote = char
    elseif char:match("%s") then
      if #word > 0 then
        table.insert(args, table.concat(word))
        word = {}
      end
    else
      table.insert(word, char)
    end
  end
  if escaped then table.insert(word, "\\") end
  if quote then return nil, "Guillemet non termine." end
  if #word > 0 then table.insert(args, table.concat(word)) end
  return args
end

local function runTerminal(state, command)
  local args, parseError = tokenize(command)
  if not args then
    table.insert(state.output, parseError)
    return
  end
  local cmd = args[1]
  if not cmd then return end
  local function output(text) table.insert(state.output, tostring(text or "")) end
  local function resolvePath(input)
    if not input then return nil end
    local source = input:sub(1, 1) == "/" and input or (state.cwd .. "/" .. input)
    local parts = {}
    for part in source:gmatch("[^/]+") do
      if part == ".." then
        table.remove(parts)
      elseif part ~= "." then
        table.insert(parts, part)
      end
    end
    return "/" .. table.concat(parts, "/")
  end
  local path = resolvePath(args[2])
  if cmd == "help" then
    output("Commandes: ls pwd cd cat echo mkdir touch rm clear")
  elseif cmd == "pwd" then
    output(state.cwd)
  elseif cmd == "ls" then
    local items, err = listDirectory(path or state.cwd)
    output(items and table.concat(items, "  ") or err)
  elseif cmd == "cd" then
    local target = path or home
    if fs.isDirectory(target) then state.cwd = target else output("Dossier introuvable.") end
  elseif cmd == "cat" then
    local text, err
    if path then text, err = readFile(path) end
    output(text or err or "Fichier introuvable.")
  elseif cmd == "echo" then
    output(command:match("^%s*echo%s+(.+)$") or "")
  elseif cmd == "mkdir" then
    if path then
      local ok, err = fs.makeDirectory(path)
      if not ok then output(err or "Creation impossible.") end
    else output("Usage: mkdir nom") end
  elseif cmd == "touch" then
    if path then local ok, err = writeFile(path, ""); if not ok then output(err) end else output("Usage: touch nom") end
  elseif cmd == "rm" then
    if path then local ok, err = fs.remove(path); if not ok then output(err or "Suppression impossible.") end else output("Usage: rm nom") end
  elseif cmd == "clear" then
    state.output = {}
  else
    output("Commande inconnue. Tapez help.")
  end
  while #state.output > 100 do table.remove(state.output, 1) end
end

function Apps.key(gui, window, char, code)
  local state = window.state
  local name = window.app.name
  if char == 27 or code == 1 then return "close" end
  if name == "notepad" or name == "text" then
    if char == 19 then
      local ok, err = writeFile(state.path, state.content)
      state.status = ok and "Enregistre." or tostring(err)
    elseif isBackspace(char, code) then
      state.content = state.content:sub(1, -2)
    elseif isEnter(char, code) then
      state.content = state.content .. "\n"
    elseif char and char >= 32 and char <= 126 then
      state.content = state.content .. string.char(char)
    end
  elseif name == "terminal" then
    if isEnter(char, code) then
      table.insert(state.output, "> " .. state.input)
      runTerminal(state, state.input)
      state.input = ""
    elseif isBackspace(char, code) then
      state.input = state.input:sub(1, -2)
    elseif char and char >= 32 and char <= 126 then
      state.input = state.input .. string.char(char)
    end
  elseif name == "calculator" then
    if isEnter(char, code) then
      local a, operator, b = state.input:match("^%s*(-?[%d%.]+)%s*([%+%-%*/])%s*(-?[%d%.]+)%s*$")
      a, b = tonumber(a), tonumber(b)
      if a and b then
        if operator == "+" then state.result = a + b
        elseif operator == "-" then state.result = a - b
        elseif operator == "*" then state.result = a * b
        elseif operator == "/" and b ~= 0 then state.result = a / b
        else state.result = "Erreur" end
      else
        state.result = "Expression invalide"
      end
      state.input = ""
    elseif isBackspace(char, code) then
      state.input = state.input:sub(1, -2)
    elseif char and char >= 32 and char <= 126 then
      state.input = state.input .. string.char(char)
    end
  elseif name == "explorer" then
    if code == 200 then state.selected = math.max(1, state.selected - 1)
    elseif code == 208 then state.selected = math.min(#state.items, state.selected + 1)
    elseif isBackspace(char, code) then
      local parent = fs.path(state.path)
      state.path = parent ~= state.path and parent or "/"
      refreshExplorer(state)
    elseif isEnter(char, code) and state.items[state.selected] then
      local target = join(state.path, state.items[state.selected])
      if fs.isDirectory(target) then
        state.path = target
        refreshExplorer(state)
      elseif target:match("%.txt$") or target:match("%.demo$") then
        local content = readFile(target)
        local editor = Apps.launch(gui, "notepad", {}, {})
        if editor then editor.state.path, editor.state.content = target, content or "" end
      end
    elseif char == 110 then
      local target = join(state.path, "Nouveau dossier")
      local ok, err = fs.makeDirectory(target)
      state.message = ok and "Dossier cree." or tostring(err or "Creation impossible.")
      refreshExplorer(state)
    elseif char == 102 then
      local target = join(state.path, "Nouveau fichier.txt")
      local ok, err = writeFile(target, "")
      state.message = ok and "Fichier cree." or tostring(err)
      refreshExplorer(state)
    elseif char == 99 and state.items[state.selected] then
      clipboardPath = join(state.path, state.items[state.selected])
      clipboardCut = false
      state.message = "Element copie."
    elseif char == 120 and state.items[state.selected] then
      clipboardPath = join(state.path, state.items[state.selected])
      clipboardCut = true
      state.message = "Element coupe."
    elseif char == 118 and clipboardPath then
      local name = fs.name(clipboardPath)
      local target = join(state.path, name)
      if fs.exists(target) then target = join(state.path, name .. "-copie") end
      local ok, err
      if clipboardCut then
        ok, err = fs.rename(clipboardPath, target)
        if ok then clipboardPath, clipboardCut = nil, false end
      else
        ok, err = fs.copy(clipboardPath, target)
      end
      state.message = ok and "Element colle." or tostring(err or "Copie impossible.")
      refreshExplorer(state)
    elseif char == 100 and state.items[state.selected] then
      local source = join(state.path, state.items[state.selected])
      local target = join(home .. "/Corbeille", fs.name(source) .. "-" .. tostring(os.time()))
      local ok, err = fs.rename(source, target)
      state.message = ok and "Element place dans la corbeille." or tostring(err or "Suppression impossible.")
      refreshExplorer(state)
    elseif char == 114 and state.items[state.selected] then
      local old = join(state.path, state.items[state.selected])
      local new = join(state.path, "Renomme-" .. state.items[state.selected])
      local ok, err = fs.rename(old, new)
      state.message = ok and "Element renomme." or tostring(err or "Renommage impossible.")
      refreshExplorer(state)
    end
  elseif name == "settings" then
    local function saveSettings()
      local ok, err = require("system.config").save()
      state.message = ok and "Parametres enregistres." or tostring(err)
    end
    local key = ({ [49] = "wallpaper", [50] = "wallpaper", [51] = "wallpaper", [52] = "wallpaper" })[char]
    if key then
      local colors = { [49] = 0x0078D7, [50] = 0x008080, [51] = 0x404040, [52] = 0x000000 }
      state.config.wallpaper = colors[char]
      saveSettings()
    elseif char == 43 or char == 61 then
      state.config.volume = math.min(100, state.config.volume + 5)
      saveSettings()
    elseif char == 45 then
      state.config.volume = math.max(0, state.config.volume - 5)
      saveSettings()
    elseif char == 103 then
      state.config.timezoneOffset = state.config.timezoneOffset - 1
      saveSettings()
    elseif char == 104 then
      state.config.timezoneOffset = state.config.timezoneOffset + 1
      saveSettings()
    end
  elseif name == "taskmanager" and char and char >= 49 and char <= 57 then
    local target = state.windows[char - 48]
    if target and target ~= window then gui:closeWindow(target) end
  elseif name == "paint" and char and char >= 32 and char <= 126 then
    state.canvas = (state.canvas .. string.char(char)):sub(-math.max(1, window.width - 5))
  end
end

function Apps.click(gui, window, x, y)
  if window.app.name == "explorer" and y >= window.y + 3 then
    local index = y - window.y - 2
    if index >= 1 and index <= #window.state.items then
      window.state.selected = index
    end
  elseif window.app.name == "paint" then
    window.state.canvas = (window.state.canvas .. "*"):sub(-math.max(1, window.width - 5))
  end
end

return Apps
