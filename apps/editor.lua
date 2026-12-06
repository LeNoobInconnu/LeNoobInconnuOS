local Editor = {
  id = "editor",
  name = "Éditeur",
  shortName = "Éditeur",
  symbol = "DOC",
  version = "1.1",
  description = "Traitement de texte avec navigateur de fichiers pour ouvrir et sauvegarder des documents."
}

local filesystem = require("filesystem")
local unicode = require("unicode")

local START_DIR = "/home/LeNoobInconnu"
local COLOR_BG = 0x10273C
local COLOR_TOOLBAR = 0x153B5A
local COLOR_ACCENT = 0x9FE5FF
local COLOR_TEXT = 0xFFFFFF
local COLOR_SELECTED = 0x9FE5FF

local function parentPath(path)
  local parent = path:match("^(.*)/[^/]+$")
  if not parent or parent == "" then return "/" end
  return parent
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
  if not filesystem.exists(parent) then
    return nil, "Dossier parent inexistant : " .. parent
  end
  local file, err = io.open(path, "w")
  if not file then return nil, err end
  local ok, writeErr = file:write(text)
  file:close()
  if not ok then return nil, writeErr end
  return true
end

-- Liste le contenu d'un dossier (dossiers + fichiers .txt)
local function listDirectory(path)
  local entries = {}
  local iterator, listError = filesystem.list(path)
  if not iterator then return entries, tostring(listError or "Lecture impossible.") end
  for entry in iterator do
    local name = entry:gsub("/$", "")
    local full = joinPath(path, name)
    local isDir = filesystem.isDirectory(full)
    if isDir then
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

-- Découpe le texte en lignes
local function textLines(text)
  local lines = {}
  local current = ""
  for i = 1, #text do
    local ch = text:sub(i, i)
    if ch == "\n" then
      lines[#lines + 1] = current
      current = ""
    else
      current = current .. ch
    end
  end
  lines[#lines + 1] = current
  return lines
end

local function cursorLineColumn(state)
  local before = state.text:sub(1, state.cursor - 1)
  local line, col = 1, 1
  for i = 1, #before do
    if before:sub(i, i) == "\n" then
      line = line + 1
      col = 1
    else
      col = col + 1
    end
  end
  return line, col
end

local function insertText(state, str)
  local before = state.text:sub(1, state.cursor - 1)
  local after = state.text:sub(state.cursor)
  state.text = before .. str .. after
  state.cursor = state.cursor + #str
  state.dirty = true
  state.message = "Modifié"
end

local function backspace(state)
  if state.cursor <= 1 then return end
  state.text = state.text:sub(1, state.cursor - 2) .. state.text:sub(state.cursor)
  state.cursor = state.cursor - 1
  state.dirty = true
  state.message = "Modifié"
end

local function deleteAtCursor(state)
  if state.cursor > #state.text then return end
  state.text = state.text:sub(1, state.cursor - 1) .. state.text:sub(state.cursor + 1)
  state.dirty = true
  state.message = "Modifié"
end

local function moveCursor(state, delta)
  state.cursor = math.max(1, math.min(#state.text + 1, state.cursor + delta))
end

local function moveCursorVertical(state, direction)
  local line, col = cursorLineColumn(state)
  local lines = textLines(state.text)
  local targetLine = math.max(1, math.min(#lines, line + direction))
  local target = 1
  for i = 1, targetLine - 1 do target = target + #lines[i] + 1 end
  target = target + math.min(col - 1, #lines[targetLine])
  state.cursor = math.max(1, math.min(#state.text + 1, target))
end

local function openBrowser(state, startPath)
  state.browser = {
    path = startPath or state.lastDir or START_DIR,
    entries = {},
    selected = 1,
    message = nil
  }
  local function refresh()
    local entries, err = listDirectory(state.browser.path)
    state.browser.entries = entries
    state.browser.message = err
    state.browser.selected = math.max(1, math.min(state.browser.selected, #entries))
  end
  state.browser.refresh = refresh
  refresh()
  state.mode = "open"
end

local function saveDocument(state, filename)
  if not filename or filename == "" then
    state.message = "Nom de fichier vide."
    return
  end
  if not filename:match("%.txt$") then filename = filename .. ".txt" end
  local dir = state.saveDir or START_DIR
  local path = joinPath(dir, filename)
  local ok, err = writeFile(path, state.text)
  if ok then
    state.filename = path
    state.lastDir = dir
    state.dirty = false
    state.message = "Enregistré : " .. path
  else
    state.message = "Erreur : " .. tostring(err)
  end
end

local function openDocument(state, path)
  local text, err = readFile(path)
  if text then
    state.text = text
    state.cursor = #text + 1
    state.filename = path
    state.lastDir = parentPath(path)
    state.dirty = false
    state.message = "Ouvert : " .. path
    state.mode = "edit"
  else
    state.message = "Erreur : " .. tostring(err)
  end
end

-- ===== Rendu =====

local function drawToolbar(gui, x, y, width, state)
  gui:fill(x, y, width, 1, COLOR_TOOLBAR)
  gui:text(x + 1, y, "[Fichiers]", COLOR_ACCENT, COLOR_TOOLBAR, 11)
  gui:text(x + 13, y, "[Enregistrer]", COLOR_ACCENT, COLOR_TOOLBAR, 14)
  local name = state.filename and state.filename:match("([^/]+)$") or "(sans titre)"
  if state.dirty then name = name .. " *" end
  gui:text(x + 29, y, name, COLOR_TEXT, COLOR_TOOLBAR, width - 30)
end

local function drawEditor(gui, x, y, width, height, state)
  local lines = textLines(state.text)
  local line, col = cursorLineColumn(state)
  local maxLines = height - 1
  local firstLine = math.max(1, line - maxLines + 1)
  if #lines <= maxLines then firstLine = 1 end

  for i = firstLine, math.min(#lines, firstLine + maxLines - 1) do
    gui:text(x, y + (i - firstLine), lines[i] or "", COLOR_TEXT, COLOR_BG, width)
  end

  local cursorY = y + (line - firstLine)
  if cursorY >= y and cursorY < y + maxLines then
    local cursorX = x + (col - 1)
    gui:fill(cursorX, cursorY, 1, 1, COLOR_TEXT)
    local ch = lines[line] and lines[line]:sub(col, col) or ""
    if ch ~= "" then
      gui:text(cursorX, cursorY, ch, COLOR_BG, COLOR_TEXT, 1)
    end
  end
end

local function drawBrowser(gui, x, y, width, height, state)
  local b = state.browser
  gui:fill(x, y, width, height, COLOR_BG)

  -- Chemin courant
  local path = b.path
  if unicode.len(path) > width - 2 then
    path = "..." .. unicode.sub(path, unicode.len(path) - width + 5)
  end
  gui:text(x, y, "[..] " .. path, COLOR_ACCENT, COLOR_BG, width)

  -- Liste des entrées
  local maxItems = height - 3
  local first = math.max(1, math.min(b.selected, #b.entries) - maxItems + 1)
  for i = first, math.min(#b.entries, first + maxItems - 1) do
    local entry = b.entries[i]
    local marker = (b.selected == i) and "> " or "  "
    local prefix = entry.directory and "[D] " or "[F] "
    local label = marker .. prefix .. entry.name
    gui:text(x, y + 1 + i - first, label,
      b.selected == i and COLOR_SELECTED or COLOR_TEXT, COLOR_BG, width)
  end
  if #b.entries == 0 then
    gui:text(x, y + 1, "(dossier vide)", COLOR_TEXT, COLOR_BG, width)
  end

  -- Message d'erreur
  if b.message then
    gui:text(x, y + height - 2, b.message, COLOR_ACCENT, COLOR_BG, width)
  end

  -- Pied de page
  gui:text(x, y + height - 1,
    "[Ouvrir] [Annuler]   Entrée=ouvrir  Échap=annuler", COLOR_ACCENT, COLOR_BG, width)
end

local function drawSavePrompt(gui, x, y, width, height, state)
  gui:fill(x, y, width, height, COLOR_BG)
  gui:text(x, y, "Enregistrer dans : " .. (state.saveDir or START_DIR), COLOR_ACCENT, COLOR_BG, width)
  gui:text(x, y + 2, "Nom : " .. state.newFilename .. "_", COLOR_TEXT, COLOR_BG, width)
  gui:text(x, y + height - 1, "Entrée : valider | Échap : annuler", COLOR_ACCENT, COLOR_BG, width)
end

function Editor.draw(gui, window, state)
  local x, y, width, height = window.x, window.y, window.width, window.height
  gui:fill(x + 1, y + 2, width - 2, height - 3, COLOR_BG)
  drawToolbar(gui, x + 1, y + 2, width - 2, state)

  if state.mode == "open" then
    drawBrowser(gui, x + 1, y + 3, width - 2, height - 4, state)
  elseif state.mode == "save" then
    drawSavePrompt(gui, x + 1, y + 3, width - 2, height - 4, state)
  else
    drawEditor(gui, x + 1, y + 3, width - 2, height - 5, state)
    gui:text(x + 1, y + height - 2, state.message or "", COLOR_ACCENT, COLOR_BG, width - 2)
  end
end

-- ===== Clavier =====

local function handleEditorKey(state, char, code)
  if code == 28 then insertText(state, "\n")
  elseif code == 14 then backspace(state)
  elseif code == 211 then deleteAtCursor(state)
  elseif code == 203 then moveCursor(state, -1)
  elseif code == 205 then moveCursor(state, 1)
  elseif code == 200 then moveCursorVertical(state, -1)
  elseif code == 208 then moveCursorVertical(state, 1)
  elseif char == 19 then -- Ctrl+S
    state.mode = "save"
    state.saveDir = state.filename and parentPath(state.filename) or state.lastDir or START_DIR
    state.newFilename = state.filename and state.filename:match("([^/]+)$"):gsub("%.txt$", "") or "document"
  elseif char and char >= 32 and char <= 126 then
    insertText(state, string.char(char))
  end
end

local function handleBrowserKey(state, char, code)
  local b = state.browser
  if code == 1 then
    state.mode = "edit"
  elseif code == 28 then
    local entry = b.entries[b.selected]
    if entry then
      if entry.directory then
        b.path = entry.path
        b.selected = 1
        b.refresh()
      else
        openDocument(state, entry.path)
      end
    end
  elseif code == 200 then
    b.selected = math.max(1, b.selected - 1)
  elseif code == 208 then
    b.selected = math.min(math.max(1, #b.entries), b.selected + 1)
  elseif code == 14 then -- Backspace : dossier parent
    if b.path ~= "/" then
      b.path = parentPath(b.path)
      b.selected = 1
      b.refresh()
    end
  end
end

local function handleSaveKey(state, char, code)
  if code == 1 then
    state.mode = "edit"
  elseif code == 28 then
    saveDocument(state, state.newFilename)
    state.mode = "edit"
  elseif code == 14 then
    state.newFilename = state.newFilename:sub(1, -2)
  elseif char and char >= 32 and char <= 126 then
    state.newFilename = state.newFilename .. string.char(char)
  end
end

function Editor.onKey(window, char, code)
  local state = window.state
  if state.mode == "open" then
    handleBrowserKey(state, char, code)
  elseif state.mode == "save" then
    handleSaveKey(state, char, code)
  else
    handleEditorKey(state, char, code)
  end
end

-- ===== Souris =====

function Editor.onTouch(window, x, y)
  local state = window.state

  -- Barre d'outils (y = 2 dans la fenêtre)
  if y == 2 then
    if x >= 1 and x <= 11 then
      openBrowser(state, state.filename and parentPath(state.filename) or state.lastDir)
    elseif x >= 13 and x <= 26 then
      state.mode = "save"
      state.saveDir = state.filename and parentPath(state.filename) or state.lastDir or START_DIR
      state.newFilename = state.filename and state.filename:match("([^/]+)$"):gsub("%.txt$", "") or "document"
    end
    return
  end

  if state.mode == "open" then
    local b = state.browser
    local maxItems = window.height - 7
    local first = math.max(1, math.min(b.selected, #b.entries) - maxItems + 1)
    local clicked = first + (y - 4)
    if y >= 4 and clicked >= 1 and clicked <= #b.entries then
      b.selected = clicked
      return
    end
    -- Pied de page : boutons
    if y == window.height - 2 then
      local entry = b.entries[b.selected]
      if x <= 9 and entry then
        if entry.directory then
          b.path = entry.path
          b.selected = 1
          b.refresh()
        else
          openDocument(state, entry.path)
        end
      elseif x > 9 then
        state.mode = "edit"
      end
    end
    -- Clic sur le chemin = dossier parent
    if y == 3 and b.path ~= "/" then
      b.path = parentPath(b.path)
      b.selected = 1
      b.refresh()
    end
  elseif state.mode == "save" then
    if y == window.height - 2 then
      state.mode = "edit"
    end
  else
    if y >= 3 and y <= window.height - 4 then
      local lines = textLines(state.text)
      local line, _ = cursorLineColumn(state)
      local maxLines = window.height - 5
      local firstLine = math.max(1, line - maxLines + 1)
      if #lines <= maxLines then firstLine = 1 end
      local clickLine = firstLine + (y - 3)
      if clickLine >= 1 and clickLine <= #lines then
        local target = 1
        for i = 1, clickLine - 1 do target = target + #lines[i] + 1 end
        target = target + math.min(x - 1, #lines[clickLine])
        state.cursor = math.max(1, math.min(#state.text + 1, target))
      end
    end
  end
end

-- ===== État initial =====

function Editor.createState()
  return {
    text = "",
    cursor = 1,
    filename = nil,
    lastDir = START_DIR,
    dirty = false,
    message = "Nouveau document. [Fichiers] pour ouvrir, Ctrl+S pour enregistrer.",
    mode = "edit",
    browser = nil,
    saveDir = nil,
    newFilename = ""
  }
end

return Editor
