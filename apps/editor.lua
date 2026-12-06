local Editor = {
  id = "editor",
  name = "Éditeur",
  shortName = "Éditeur",
  symbol = "DOC",
  version = "2.0",
  description = "Traitement de texte avec mise en forme, navigation, recherche et sauvegarde."
}

local filesystem = require("filesystem")
local unicode = require("unicode")
local computer = require("computer")
local keyboard = require("keyboard")

local START_DIR = "/home/LeNoobInconnu"

-- Palette de couleurs
local C = {
  bg       = 0x10273C,
  bgDark   = 0x0A1A28,
  toolbar  = 0x153B5A,
  toolbar2 = 0x204D70,
  accent   = 0x9FE5FF,
  text     = 0xFFFFFF,
  muted    = 0x88AACC,
}

local TEXT_COLORS = {
  {name = "Blanc", value = 0xFFFFFF},
  {name = "Noir",  value = 0x000000},
  {name = "Rouge", value = 0xE05555},
  {name = "Vert",  value = 0x6CE7A2},
  {name = "Bleu",  value = 0x5FA8FF},
  {name = "Jaune", value = 0xFFD34E},
}

local TEXT_SIZES = {
  {name = "Petit",  value = 0.75},
  {name = "Normal", value = 1.0},
  {name = "Grand",  value = 1.5},
  {name = "Énorme", value = 2.0},
}

-- Outils fichiers
local function parentPath(path)
  if not path or path == "/" then return "/" end
  local parent = path:match("^(.*)/[^/]+$")
  return (parent and parent ~= "") and parent or "/"
end

local function joinPath(base, name)
  if base == "/" then return "/" .. name end
  return base .. "/" .. name
end

local function readFile(path)
  if not path or not filesystem.exists(path) or filesystem.isDirectory(path) then
    return nil, "Fichier introuvable."
  end
  local file, err = io.open(path, "r")
  if not file then return nil, err end
  local text = file:read("*a")
  file:close()
  return text or ""
end

local function writeFile(path, text)
  local parent = parentPath(path)
  if not filesystem.exists(parent) then return nil, "Dossier parent inexistant." end
  local file, err = io.open(path, "w")
  if not file then return nil, err end
  local ok = file:write(text)
  file:close()
  return ok
end

local function listDirectory(path)
  local entries = {}
  local iterator = filesystem.list(path)
  if not iterator then return entries, "Lecture impossible." end
  for entry in iterator do
    local name = entry:gsub("/$", "")
    local full = joinPath(path, name)
    if filesystem.isDirectory(full) then
      entries[#entries + 1] = {name = name, path = full, directory = true}
    elseif name:match("%.txt$") then
      entries[#entries + 1] = {name = name, path = full, directory = false}
    end
  end
  table.sort(entries, function(a, b)
    if a.directory ~= b.directory then return a.directory end
    return a.name:lower() < b.name:lower()
  end)
  return entries
end

-- Formatage
local function insertAtCursor(state, str)
  local before = state.text:sub(1, state.cursor - 1)
  local after = state.text:sub(state.cursor)
  state.text = before .. str .. after
  state.cursor = state.cursor + #str
  state.dirty = true
end

local function wrapTag(state, open, close)
  local s, e = state.selStart, state.selEnd
  if s == e then
    insertAtCursor(state, open .. close)
    state.cursor = state.cursor - #close
  else
    local before = state.text:sub(1, s - 1)
    local mid = state.text:sub(s, e - 1)
    local after = state.text:sub(e)
    state.text = before .. open .. mid .. close .. after
  end
  state.dirty = true
end

-- Statistiques
local function countWords(text)
  local stripped = text:gsub("<[^>]+>", "")
  local count = 0
  for _ in stripped:gmatch("%S+") do count = count + 1 end
  return count
end

local function countChars(text)
  return unicode.len((text:gsub("<[^>]+>", "")))
end

-- Rendu
local function drawToolbar(gui, x, y, width, state)
  gui:fill(x, y, width, 2, C.toolbar)
  -- Ligne 1
  gui:text(x + 1, y, "[Fichiers]", C.accent, C.toolbar, 10)
  gui:text(x + 12, y, "[Save]", C.accent, C.toolbar, 6)
  gui:text(x + 19, y, "[Annuler]", C.accent, C.toolbar, 9)
  gui:text(x + 29, y, "[Rétablir]", C.accent, C.toolbar, 10)
  gui:text(x + 40, y, "[Rechercher]", C.accent, C.toolbar, 12)
  gui:text(x + 53, y, "[Date]", C.accent, C.toolbar, 6)
  gui:text(x + 60, y, state.darkMode and "[Clair]" or "[Sombre]", C.accent, C.toolbar, 8)

  -- Ligne 2
  local bx = x + 1
  local function btn(label)
    gui:text(bx, y + 1, label, C.accent, C.toolbar2, #label + 2)
    bx = bx + #label + 2
  end
  btn("[B]")
  btn("[I]")
  btn("[U]")
  btn("[Couleur]")
  btn("[Taille]")
  btn("[G]")
  btn("[C]")
  btn("[D]")
  btn("[•]")
  btn("[1.]")
  btn("[T1]")
  btn("[T2]")
end

local function drawStatusBar(gui, x, y, width, state)
  gui:fill(x, y, width, 1, C.toolbar2)
  local stats = string.format("Mots: %d | Car: %d", countWords(state.text), countChars(state.text))
  gui:text(x + 1, y, stats, C.muted, C.toolbar2, math.floor(width / 2))
  local right = state.filename and ("Fichier: " .. (state.filename:match("([^/]+)$") or "")) or "Nouveau"
  if state.dirty then right = right .. " *" end
  gui:text(x + math.floor(width / 2) + 1, y, right, C.muted, C.toolbar2, math.floor(width / 2))
end

local function drawEditorArea(gui, x, y, width, height, state)
  local lines = {}
  for line in (state.text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
  local maxLines = height
  local firstLine = math.max(1, state.cursorLine - maxLines + 1)
  if #lines <= maxLines then firstLine = 1 end

  for i = firstLine, math.min(#lines, firstLine + maxLines - 1) do
    -- Rendu simplifié : on enlève les balises pour l'affichage
    local display = lines[i]:gsub("<[^>]+>", "")
    gui:text(x, y + i - firstLine, display, C.text, C.bg, width)
  end

  -- Curseur
  local cy = y + (state.cursorLine - firstLine)
  if cy >= y and cy < y + maxLines then
    local cx = x + (state.cursorCol - 1)
    gui:fill(cx, cy, 1, 1, C.text)
  end
end

local function drawBrowser(gui, x, y, width, height, state)
  local b = state.browser
  gui:fill(x, y, width, height, C.bg)
  gui:text(x, y, "[..] " .. b.path, C.accent, C.bg, width)
  local maxItems = height - 3
  local first = math.max(1, math.min(b.selected, #b.entries) - maxItems + 1)
  for i = first, math.min(#b.entries, first + maxItems - 1) do
    local e = b.entries[i]
    local marker = (b.selected == i) and "> " or "  "
    gui:text(x, y + 1 + i - first, marker .. (e.directory and "[D] " or "[F] ") .. e.name,
      b.selected == i and C.accent or C.text, C.bg, width)
  end
  gui:text(x, y + height - 1, "[Ouvrir] [Annuler]  Échap=annuler", C.accent, C.bg, width)
end

local function drawPrompt(gui, x, y, width, height, state)
  gui:fill(x, y, width, height, C.bg)
  gui:text(x, y, "Enregistrer sous :", C.accent, C.bg, width)
  gui:text(x, y + 2, state.prompt.value .. "_", C.text, C.bg, width)
  gui:text(x, y + height - 1, "Entrée : valider | Échap : annuler", C.accent, C.bg, width)
end

local function drawSearch(gui, x, y, width, height, state)
  gui:fill(x, y, width, height, C.bg)
  gui:text(x, y, "Rechercher :", C.accent, C.bg, width)
  gui:text(x, y + 1, state.search .. "_", C.text, C.bg, width)
  gui:text(x, y + 3, "Remplacer par :", C.accent, C.bg, width)
  gui:text(x, y + 4, state.replace .. "_", C.text, C.bg, width)
  gui:text(x, y + 6, "[Suivant]", C.accent, C.bg, width)
  gui:text(x, y + 7, "[Remplacer]", C.accent, C.bg, width)
  gui:text(x, y + 8, "[Tout remplacer]", C.accent, C.bg, width)
  gui:text(x, y + height - 1, "Échap pour fermer", C.muted, C.bg, width)
end

local function drawColorPicker(gui, x, y, width, height, state)
  gui:fill(x, y, width, height, C.bg)
  gui:text(x, y, "Couleur du texte :", C.accent, C.bg, width)
  for i, c in ipairs(TEXT_COLORS) do
    gui:fill(x, y + i, 2, 1, c.value)
    gui:text(x + 3, y + i, c.name, state.colorSelected == i and C.accent or C.text, C.bg, width - 3)
  end
end

function Editor.draw(gui, window, state)
  local x, y, width, height = window.x, window.y, window.width, window.height
  gui:fill(x + 1, y + 2, width - 2, height - 3, C.bg)
  drawToolbar(gui, x + 1, y + 2, width - 2, state)
  local cy, ch = y + 5, height - 7

  if state.mode == "open" then drawBrowser(gui, x + 1, cy, width - 2, ch, state)
  elseif state.mode == "save" then drawPrompt(gui, x + 1, cy, width - 2, ch, state)
  elseif state.mode == "search" then drawSearch(gui, x + 1, cy, width - 2, ch, state)
  elseif state.mode == "color" then drawColorPicker(gui, x + 1, cy, width - 2, ch, state)
  else drawEditorArea(gui, x + 1, cy, width - 2, ch, state) end

  drawStatusBar(gui, x + 1, y + height - 2, width - 2, state)
end

-- Clavier
local function updateCursorPos(state)
  local before = state.text:sub(1, state.cursor - 1)
  local line, col = 1, 1
  for i = 1, #before do
    if before:sub(i, i) == "\n" then line = line + 1; col = 1
    else col = col + 1 end
  end
  state.cursorLine, state.cursorCol = line, col
end

local function handleEditorKey(state, char, code)
  if code == 28 then insertAtCursor(state, "\n")
  elseif code == 14 and state.cursor > 1 then
    state.text = state.text:sub(1, state.cursor - 2) .. state.text:sub(state.cursor)
    state.cursor = state.cursor - 1
    state.dirty = true
  elseif code == 211 and state.cursor <= #state.text then
    state.text = state.text:sub(1, state.cursor - 1) .. state.text:sub(state.cursor + 1)
    state.dirty = true
  elseif code == 203 then state.cursor = math.max(1, state.cursor - 1)
  elseif code == 205 then state.cursor = math.min(#state.text + 1, state.cursor + 1)
  elseif char == 19 then -- Ctrl+S
    if state.filename then
      writeFile(state.filename, state.text); state.dirty = false; state.message = "Enregistré."
    else
      state.mode = "save"; state.prompt = {value = "document"}
    end
  elseif char == 6 then state.mode = "search" -- Ctrl+F
  elseif char and char >= 32 and char <= 126 then insertAtCursor(state, string.char(char))
  end
  updateCursorPos(state)
end

local function handleBrowserKey(state, char, code)
  local b = state.browser
  if code == 1 then state.mode = "edit"
  elseif code == 28 then
    local e = b.entries[b.selected]
    if e then
      if e.directory then
        b.path = e.path; b.selected = 1
        b.entries = listDirectory(b.path)
      else
        state.text = readFile(e.path) or ""
        state.cursor = #state.text + 1
        state.filename = e.path
        state.dirty = false
        state.mode = "edit"
      end
    end
  elseif code == 200 then b.selected = math.max(1, b.selected - 1)
  elseif code == 208 then b.selected = math.min(math.max(1, #b.entries), b.selected + 1)
  end
  updateCursorPos(state)
end

local function handlePromptKey(state, char, code)
  if code == 1 then state.mode = "edit"
  elseif code == 28 then
    local name = state.prompt.value
    if not name:match("%.txt$") then name = name .. ".txt" end
    local path = joinPath(START_DIR, name)
    if writeFile(path, state.text) then
      state.filename = path; state.dirty = false; state.message = "Enregistré."
    end
    state.mode = "edit"
  elseif code == 14 then state.prompt.value = state.prompt.value:sub(1, -2)
  elseif char and char >= 32 and char <= 126 then state.prompt.value = state.prompt.value .. string.char(char) end
end

local function handleSearchKey(state, char, code)
  if code == 1 then state.mode = "edit"
  elseif char and char >= 32 and char <= 126 then state.search = state.search .. string.char(char) end
end

local function handleColorKey(state, char, code)
  if code == 1 then state.mode = "edit"
  elseif code == 28 then
    local c = TEXT_COLORS[state.colorSelected]
    if c then wrapTag(state, string.format("<c=%06X>", c.value), "</c>") end
    state.mode = "edit"
  elseif code == 200 then state.colorSelected = math.max(1, state.colorSelected - 1)
  elseif code == 208 then state.colorSelected = math.min(#TEXT_COLORS, state.colorSelected + 1)
  end
end

function Editor.onKey(window, char, code)
  local state = window.state
  if state.mode == "open" then handleBrowserKey(state, char, code)
  elseif state.mode == "save" then handlePromptKey(state, char, code)
  elseif state.mode == "search" then handleSearchKey(state, char, code)
  elseif state.mode == "color" then handleColorKey(state, char, code)
  else handleEditorKey(state, char, code) end
end

-- Souris
function Editor.onTouch(window, x, y)
  local state = window.state
  if y == 2 then
    if x <= 10 then
      state.browser = {path = START_DIR, entries = listDirectory(START_DIR), selected = 1}
      state.mode = "open"
    elseif x >= 12 and x <= 17 then
      if state.filename then writeFile(state.filename, state.text); state.dirty = false
      else state.mode = "save"; state.prompt = {value = "document"} end
    elseif x >= 40 and x <= 51 then state.mode = "search"; state.search = ""; state.replace = ""
    elseif x >= 53 and x <= 58 then insertAtCursor(state, os.date("%Y-%m-%d %H:%M"))
    elseif x >= 60 and x <= 67 then state.darkMode = not state.darkMode
    end
    return
  end
  if y == 3 then
    if x <= 3 then wrapTag(state, "<b>", "</b>")
    elseif x <= 6 then wrapTag(state, "<i>", "</i>")
    elseif x <= 9 then wrapTag(state, "<u>", "</u>")
    elseif x <= 18 then state.mode = "color"; state.colorSelected = 1
    elseif x <= 26 then wrapTag(state, "<title1>", "</title1>")
    end
    return
  end
  if state.mode == "edit" and y >= 5 and y <= window.height - 3 then
    local lineIdx = state.cursorLine - math.max(0, state.cursorLine - (window.height - 7)) + (y - 5)
    local target = 1
    local lines = {}
    for l in (state.text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
    for i = 1, math.min(lineIdx - 1, #lines) do target = target + #lines[i] + 1 end
    state.cursor = math.min(#state.text + 1, target + math.max(0, x - 2))
    updateCursorPos(state)
  end
end

function Editor.createState()
  return {
    text = "", cursor = 1, cursorLine = 1, cursorCol = 1,
    filename = nil, dirty = false, message = "",
    mode = "edit", darkMode = true,
    search = "", replace = "", colorSelected = 1
  }
end

return Editor
