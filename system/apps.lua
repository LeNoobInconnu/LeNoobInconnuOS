local gui = require("system.lniGUI")
local filesystem = require("filesystem")
local keyboard = require("keyboard")
local unicode = require("unicode")
local computer = require("computer")
local util = require("system.util")

local M = {}
local host

local function readFile(path)
  if not path or not filesystem.exists(path) or filesystem.isDirectory(path) then return "Fichier introuvable." end
  local f, err = filesystem.open(path, "r")
  if not f then return "Erreur de lecture: " .. tostring(err) end
  local text = ""
  repeat
    local chunk = f:read(2048)
    if chunk then text = text .. chunk end
  until not chunk
  f:close()
  return text
end

function M.open(name, args)
  if host then return host(name, args or {}) end
end

function M.setHost(callback)
  host = callback
end

function M.create(name, args)
  args = args or {}
  local state = {
    name = name, text = args.text or "", path = args.path, input = "",
    page = "Système", message = "", count = 0, mode = "Bienvenue"
  }
  if name == "Lecteur texte" or name == "Bloc-notes" then
    state.path = args.path
    state.text = args.text or (args.path and readFile(args.path) or "")
  elseif name == "Terminal" then
    state.lines = {"LeNoobInconnu OS 10 [Lua]", "Tapez help pour afficher les commandes."}
  elseif name == "Calculatrice" then
    state.input = "0"
    state.display = "0"
    state.accumulator = nil
    state.pendingOperator = nil
    state.waitingOperand = false
    state.history = ""
  elseif name == "Snake" then
    state.demo = require("apps.snake").new()
  elseif name == "Démineur" then
    state.demo = require("apps.minesweeper").new()
  elseif name == "Paint" then
    state.demo = require("apps.paint").new()
  elseif name == "Horloge" then
    state.demo = require("apps.clock").new()
  elseif name == "Calendrier" then
    state.demo = require("apps.calendar").new()
  elseif name == "Explorateur" or name == "Gestionnaire de fichiers" or name == "Ce PC"
      or name == "Documents" or name == "Téléchargements" or name == "Corbeille" then
    state.explorer = require("system.explorer").new(args.path or ({
      ["Ce PC"] = "/",
      ["Documents"] = "/users/Administrateur/Documents",
      ["Téléchargements"] = "/users/Administrateur/Downloads",
      ["Corbeille"] = "/users/Administrateur/Corbeille",
    })[name] or "/users/Administrateur")
  end
  return state
end

local function line(win, row, text, color)
  gui.text(win.x + 2, win.y + row, text, color or 0x222222, 0xFFFFFF, win.width - 4)
end

local function calculatorFormat(value)
  if not value or value ~= value or value == math.huge or value == -math.huge then
    return "Erreur"
  end
  if value == 0 then return "0" end
  local text = string.format("%.12g", value)
  text = text:gsub("e%+", "E+")
  return text
end

local function calculatorClear(state)
  state.display = "0"
  state.input = "0"
  state.accumulator = nil
  state.pendingOperator = nil
  state.waitingOperand = false
  state.history = ""
  state.message = ""
end

local function calculatorCalculate(left, right, operator)
  if operator == "+" then return left + right end
  if operator == "-" then return left - right end
  if operator == "*" then return left * right end
  if operator == "/" then
    if right == 0 then return nil, "Division par zero." end
    return left / right
  end
  return right
end

local function calculatorInput(state, key)
  state.display = state.display or state.input or "0"
  local display = state.display
  local digit = key:match("^[0-9]$")

  if key == "AC" then
    calculatorClear(state)
  elseif key == "←" or key == "Back" then
    if state.waitingOperand then return end
    display = util.popChar(display)
    if display == "" or display == "-" then display = "0" end
  elseif key == "±" then
    local number = tonumber(display)
    if number then display = calculatorFormat(-number) end
  elseif key == "%" then
    local number = tonumber(display)
    if number then display = calculatorFormat(number / 100) end
  elseif key == "." then
    if state.waitingOperand then
      display = "0."
      state.waitingOperand = false
    elseif not display:find("%.", 1, true) then
      display = display .. "."
    end
  elseif digit then
    if state.waitingOperand then
      display = key
      state.waitingOperand = false
    elseif display == "0" or display == "Erreur" then
      display = key
    else
      if unicode.len(display) < 18 then display = display .. key end
    end
  elseif key == "+" or key == "-" or key == "*" or key == "/" then
    local number = tonumber(display)
    if not number then return end
    if state.accumulator and state.pendingOperator and not state.waitingOperand then
      local value, errorMessage = calculatorCalculate(state.accumulator, number, state.pendingOperator)
      if not value then
        state.message = errorMessage
        state.display = "Erreur"
        state.input = "Erreur"
        state.accumulator = nil
        state.pendingOperator = nil
        return
      end
      state.accumulator = value
      display = calculatorFormat(value)
    else
      state.accumulator = number
    end
    state.pendingOperator = key
    state.waitingOperand = true
    state.history = calculatorFormat(state.accumulator) .. " " .. ({
      ["+"] = "+", ["-"] = "-", ["*"] = "×", ["/"] = "÷"
    })[key]
  elseif key == "=" or key == "Enter" then
    local number = tonumber(display)
    if state.accumulator and state.pendingOperator and number then
      local value, errorMessage = calculatorCalculate(state.accumulator, number, state.pendingOperator)
      if not value then
        state.message = errorMessage
        state.display = "Erreur"
        state.input = "Erreur"
        state.accumulator = nil
        state.pendingOperator = nil
        return
      end
      state.history = state.history .. " " .. display .. " ="
      display = calculatorFormat(value)
      state.accumulator = nil
      state.pendingOperator = nil
      state.waitingOperand = true
      state.message = ""
    end
  end

  state.display = display
  state.input = display
end

function M.draw(state, win)
  local name = state.name
  gui.fill(win.x + 1, win.y + 2, win.width - 2, win.height - 3, 0xFFFFFF)
  if state.demo then return require("apps." .. ({
    Snake = "snake", ["Démineur"] = "minesweeper", Paint = "paint",
    Horloge = "clock", Calendrier = "calendar"
  })[name]).draw(state.demo, win) end
  if state.explorer then
    return require("system.explorer").draw(state.explorer, win)
  elseif name == "Bloc-notes" or name == "Lecteur texte" then
    line(win, 2, state.path and ("Fichier: " .. state.path) or "Fichier sans titre — Ctrl+S pour enregistrer", 0x666666)
    local content = state.text
    local row = 3
    for textLine in (content .. "\n"):gmatch("(.-)\n") do
      if row >= win.height - 2 then break end
      line(win, row, textLine)
      row = row + 1
    end
    line(win, win.height - 2, "Échap: fermer | Entrée: nouvelle ligne | Suppr: effacer", 0x666666)
  elseif name == "Calculatrice" then
    state.display = state.display or state.input or "0"
    local display = state.display
    local innerX = win.x + 2
    local innerWidth = win.width - 4
    gui.fill(innerX, win.y + 2, innerWidth, 3, 0xFFFFFF)
    gui.text(innerX, win.y + 2, state.history or "", 0x777777, 0xFFFFFF, innerWidth)
    gui.text(innerX + innerWidth - unicode.len(display), win.y + 3, display, 0x111111, 0xFFFFFF, innerWidth)
    local keyRows = {
      {"AC", "±", "←", "÷"},
      {"7", "8", "9", "×"},
      {"4", "5", "6", "-"},
      {"1", "2", "3", "+"},
      {"0", ".", "%", "="}
    }
    local gap = 1
    local buttonWidth = math.floor((innerWidth - gap * 3) / 4)
    local buttonTop = win.y + 6
    for rowIndex, row in ipairs(keyRows) do
      for columnIndex, label in ipairs(row) do
        local x = innerX + (columnIndex - 1) * (buttonWidth + gap)
        local y = buttonTop + rowIndex - 1
        local operatorKey = label == "+" or label == "-" or label == "×" or label == "÷" or label == "="
        local background = label == "=" and gui.colors.accent
          or operatorKey and 0xDDEEFF or 0xE7E7E7
        local foreground = label == "=" and 0xFFFFFF or 0x202020
        gui.fill(x, y, buttonWidth, 1, background)
        gui.text(x + math.max(0, math.floor((buttonWidth - unicode.len(label)) / 2)),
          y, label, foreground, background)
      end
    end
  elseif name == "Terminal" then
    local first = math.max(1, #state.lines - (win.height - 5))
    for i = first, #state.lines do line(win, i - first + 2, state.lines[i], 0x111111) end
    line(win, win.height - 2, "> " .. state.input .. "_", gui.colors.accent)
  elseif name == "Navigateur" or name == "Navigateur simple" then
    line(win, 2, "URL: " .. (state.input ~= "" and state.input or "https://example.com"), gui.colors.accent)
    line(win, 4, "Navigateur simple")
    line(win, 6, "OpenComputers n'inclut pas de moteur Web complet.")
    line(win, 7, "L'accès Internet dépend du composant Internet installé.")
    line(win, 9, "Entrez une URL puis Entrée pour vérifier la disponibilité.")
    line(win, 11, state.message)
  elseif name == "Réseau" then
    local network = require("system.config").status()
    line(win, 3, "État du réseau", gui.colors.accent)
    line(win, 5, "Connexion Internet: " .. network.network)
    line(win, 7, "Modem OpenComputers: " .. (require("component").isAvailable("modem") and "détecté" or "absent"))
    line(win, 9, "La découverte de serveurs dépend des composants réseau installés.")
  elseif name == "Paramètres" then
    local pages = {"Système", "Personnalisation", "Comptes", "Réseau", "Son", "Écran", "Stockage", "Informations"}
    line(win, 2, "Paramètres    (1-8 pour choisir une rubrique)", gui.colors.accent)
    for i, page in ipairs(pages) do
      line(win, i + 3, (state.page == page and "> " or "  ") .. i .. ". " .. page)
    end
    local cfg = state.config or {}
    line(win, 12, "Rubrique: " .. state.page)
    local info = {
      Personnalisation = "Couleur: " .. string.format("#%06X", cfg.accent or gui.colors.accent) .. " | Fond: " .. (cfg.wallpaper or "bleu"),
      Comptes = "Utilisateur: " .. (cfg.user or "Administrateur") .. " | Mot de passe configurable dans /config/settings.cfg",
      Réseau = require("system.config").status().network,
      Son = "Volume: " .. tostring(cfg.volume or 60) .. "% (gauche: - | droite: +)",
      Écran = gui.width .. " x " .. gui.height .. " caractères",
      Stockage = "Dossiers utilisateur dans /users/Administrateur",
      Informations = "LeNoobInconnu OS 10 | OpenComputers / Lua",
      Système = "Paramètres sauvegardés automatiquement dans /config/settings.cfg"
    }
    line(win, 13, info[state.page] or "")
  elseif name == "Gestionnaire des tâches" then
    local processes = state.processes or {}
    line(win, 2, "Processus actifs: " .. #processes, gui.colors.accent)
    local cpu = math.floor((os.clock() % 1) * 25)
    local memory = math.floor((collectgarbage("count") / 1024) * 100)
    line(win, 4, "CPU: " .. string.rep("█", math.floor(cpu / 5)) .. " " .. cpu .. "%")
    line(win, 5, "Mémoire Lua utilisée: " .. string.format("%.1f", collectgarbage("count") / 1024) .. " MiB")
    line(win, 6, "Mémoire OC libre: " .. tostring(math.floor(computer.freeMemory() / 1024)) .. " KiB")
    line(win, 7, "Mémoire: " .. memory .. " (mesure Lua indicative)")
    for i, process in ipairs(processes) do
      if i > win.height - 11 then break end
      line(win, i + 8, i .. ". " .. process.title .. "  [F" .. i .. " pour fermer]")
    end
    line(win, win.height - 2, state.waitingClose and "Numéro du processus à fermer:" or "Touche F puis le numéro pour fermer", 0x666666)
  elseif name == "Visualiseur d'images" then
    line(win, 3, "Visualiseur d'images")
    line(win, 5, "Fichier: " .. (state.path or "image.demo"))
    line(win, 7, "Les images binaires ne sont pas décodées par cette démonstration.")
    line(win, 9, "Format de démonstration: image.demo")
  else
    line(win, 3, name)
    line(win, 5, state.message ~= "" and state.message or "Application prête.")
  end
end

local function terminalCommand(state)
  local command = util.trim(state.input)
  state.input = ""
  local words = {}
  for token in command:gmatch("%S+") do words[#words + 1] = token end
  local result = ""
  if command == "" then return end
  if words[1] == "help" then
    result = "Commandes: help, date, pwd, ls, echo <texte>, cat <fichier>, clear"
  elseif words[1] == "date" then result = os.date("%c")
  elseif words[1] == "pwd" then result = "/users/Administrateur"
  elseif words[1] == "ls" then
    local items = {}
    for item in filesystem.list("/users/Administrateur") do items[#items + 1] = item end
    result = table.concat(items, "  ")
  elseif words[1] == "echo" then result = command:sub(6)
  elseif words[1] == "cat" and words[2] then
    local path = words[2]:sub(1, 1) == "/" and words[2] or ("/users/Administrateur/" .. words[2])
    result = readFile(path)
  elseif words[1] == "clear" then state.lines = {}
  else result = "Commande inconnue. Tapez help." end
  state.lines[#state.lines + 1] = "> " .. command
  if result ~= "" then state.lines[#state.lines + 1] = result end
end

function M.handle(state, win, eventName, a, b, key, character)
  if state.demo then
    return require("apps." .. ({
      Snake = "snake", ["Démineur"] = "minesweeper", Paint = "paint",
      Horloge = "clock", Calendrier = "calendar"
    })[state.name]).handle(state.demo, win, eventName, a, b, key, character)
  end
  if state.explorer then
    return require("system.explorer").handle(state.explorer, win, eventName, a, b, key, character)
  end
  if eventName == "touch" then
    local x, y = a, b
    if state.name == "Calculatrice" then
      local keyRows = {
        {"AC", "±", "←", "÷"},
        {"7", "8", "9", "×"},
        {"4", "5", "6", "-"},
        {"1", "2", "3", "+"},
        {"0", ".", "%", "="}
      }
      local innerX = win.x + 2
      local innerWidth = win.width - 4
      local gap = 1
      local buttonWidth = math.floor((innerWidth - gap * 3) / 4)
      local buttonTop = win.y + 6
      for rowIndex, row in ipairs(keyRows) do
        for columnIndex, label in ipairs(row) do
          local buttonX = innerX + (columnIndex - 1) * (buttonWidth + gap)
          local buttonY = buttonTop + rowIndex - 1
          if x >= buttonX and x < buttonX + buttonWidth and y == buttonY then
            local key = label == "×" and "*" or label == "÷" and "/" or label
            calculatorInput(state, key)
            return
          end
        end
      end
    elseif state.name == "Paramètres" then
      local pages = {"Système", "Personnalisation", "Comptes", "Réseau", "Son", "Écran", "Stockage", "Informations"}
      local index = y - (win.y + 3)
      local selectedPage = pages[index]
      if selectedPage then state.page = selectedPage end
      if not selectedPage and state.page == "Son" then
        state.config.volume = util.clamp((state.config.volume or 60) +
          (x > win.x + math.floor(win.width / 2) and 10 or -10), 0, 100)
        require("system.config").save(state.config)
      elseif not selectedPage and state.page == "Personnalisation" then
        if x > win.x + math.floor(win.width / 2) then
          state.config.wallpaper = state.config.wallpaper == "bleu" and "sombre"
            or state.config.wallpaper == "sombre" and "violet" or "bleu"
        else
          state.config.accent = state.config.accent == 0x0078D7 and 0x6B69D6 or 0x0078D7
        end
        require("system.config").save(state.config)
      end
    end
    return
  end
  if eventName ~= "key_down" then return end
  if state.name == "Terminal" then
    if key == keyboard.keys.enter then terminalCommand(state)
    elseif key == keyboard.keys.back then state.input = util.popChar(state.input)
    elseif character and character > 0 then state.input = state.input .. unicode.char(character) end
  elseif state.name == "Calculatrice" then
    if key == keyboard.keys.enter then
      calculatorInput(state, "=")
    elseif key == keyboard.keys.back then calculatorInput(state, "Back")
    elseif character and character > 0 then
      local c = unicode.char(character)
      local keyValue = c == "×" and "*" or c == "÷" and "/" or c
      if keyValue == "=" or keyValue:match("^[0-9%.%+%-%*/%%]$") then
        calculatorInput(state, keyValue)
      end
    end
  elseif state.name == "Bloc-notes" then
    if key == keyboard.keys.back then state.text = util.popChar(state.text)
    elseif key == keyboard.keys.enter then state.text = state.text .. "\n"
    elseif key == keyboard.keys.s and keyboard.isControlDown() then
      local path = state.path or "/users/Administrateur/Documents/notes.txt"
      local ok, err = util.safeWrite(filesystem, path, state.text)
      state.message = ok and "Enregistré: " .. path or tostring(err)
    elseif character and character > 0 then state.text = state.text .. unicode.char(character) end
  elseif state.name == "Navigateur" or state.name == "Navigateur simple" then
    if key == keyboard.keys.enter then state.message = "Navigation simulée: " .. state.input
    elseif key == keyboard.keys.back then state.input = util.popChar(state.input)
    elseif character and character > 0 then state.input = state.input .. unicode.char(character) end
  elseif state.name == "Gestionnaire des tâches" and character and character > 0 then
    local typed = unicode.char(character):lower()
    if typed == "f" then
      state.waitingClose = true
    elseif state.waitingClose then
      local index = tonumber(typed)
      if index and host then host("CLOSE", index) end
      state.waitingClose = false
  elseif state.name == "Paramètres" and character and character > 0 then
    local pages = {"Système", "Personnalisation", "Comptes", "Réseau", "Son", "Écran", "Stockage", "Informations"}
    state.page = pages[tonumber(unicode.char(character)) or 0] or state.page
  end
end

return M
