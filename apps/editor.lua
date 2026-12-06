local Editor = {
  id = "editor",
  name = "Éditeur",
  shortName = "Éditeur",
  symbol = "DOC",
  version = "1.0",
  description = "Traitement de texte simple pour écrire et sauvegarder des documents."
}

local filesystem = require("filesystem")
local unicode = require("unicode")
local keyboard = require("keyboard")

local DOC_DIR = "/home/LeNoobInconnu/Documents"
local CMD_FILES = 0x9FE5FF
local CMD_SAVE = 0x9FE5FF
local CMD_STATUS = 0xFFFFFF

local function ensureDocDir()
  if not filesystem.exists(DOC_DIR) then
    local parent = DOC_DIR:match("^(.*)/[^/]+$")
    if parent and not filesystem.exists(parent) then
      filesystem.makeDirectory(parent)
    end
    filesystem.makeDirectory(DOC_DIR)
  end
end

local function readFile(path)
  if not path or not filesystem.exists(path) or filesystem.isDirectory(path) then
    return nil
  end
  local file, err = io.open(path, "r")
  if not file then return nil, err end
  local text = file:read("*a")
  file:close()
  return text or ""
end

local function writeFile(path, text)
  ensureDocDir()
  local file, err = io.open(path, "w")
  if not file then return nil, err end
  local ok, writeErr = file:write(text)
  file:close()
  if not ok then return nil, writeErr end
  return true
end

local function listDocuments()
  ensureDocDir()
  local docs = {}
  local iterator = filesystem.list(DOC_DIR)
  if not iterator then return docs end
  for entry in iterator do
    local name = entry:gsub("/$", "")
    if name:match("%.txt$") then
      docs[#docs + 1] = name
    end
  end
  table.sort(docs, function(a, b) return a:lower() < b:lower() end)
  return docs
end

function Editor.createState()
  ensureDocDir()
  return {
    text = "",
    cursor = 1,
    filename = nil,
    message = "Nouveau document. Ctrl+S pour enregistrer.",
    documents = listDocuments(),
    mode = "edit", -- "edit" | "open" | "save"
    selectedDoc = 1,
    newFilename = ""
  }
end

-- Découpe le texte en lignes pour l'affichage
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
  local line = 1
  local col = 1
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
  state.message = "Modifié"
end

local function backspace(state)
  if state.cursor <= 1 then return end
  local before = state.text:sub(1, state.cursor - 2)
  local after = state.text:sub(state.cursor)
  state.text = before .. after
  state.cursor = state.cursor - 1
  state.message = "Modifié"
end

local function deleteAtCursor(state)
  if state.cursor > #state.text then return end
  local before = state.text:sub(1, state.cursor - 1)
  local after = state.text:sub(state.cursor + 1)
  state.text = before .. after
  state.message = "Modifié"
end

local function moveCursor(state, delta)
  state.cursor = math.max(1, math.min(#state.text + 1, state.cursor + delta))
end

local function saveDocument(state, filename)
  if not filename or filename == "" then
    state.message = "Nom de fichier vide."
    return
  end
  if not filename:match("%.txt$") then filename = filename .. ".txt" end
  local path = DOC_DIR .. "/" .. filename
  local ok, err = writeFile(path, state.text)
  if ok then
    state.filename = path
    state.message = "Enregistré : " .. filename
    state.documents = listDocuments()
  else
    state.message = "Erreur : " .. tostring(err)
  end
end

local function openDocument(state, filename)
  local path = DOC_DIR .. "/" .. filename
  local text, err = readFile(path)
  if text then
    state.text = text
    state.cursor = #text + 1
    state.filename = path
    state.message = "Ouvert : " .. filename
    state.mode = "edit"
  else
    state.message = "Erreur : " .. tostring(err)
  end
end

local function drawToolbar(gui, x, y, width, state)
  gui:fill(x, y, width, 1, 0x10273C)
  gui:text(x + 1, y, "[Fichiers]", CMD_FILES, 0x10273C, 10)
  gui:text(x + 12, y, "[Enregistrer]", CMD_SAVE, 0x10273C, 14)
  local name = state.filename and state.filename:match("([^/]+)$") or "(sans titre)"
  if #state.text > 0 and state.message == "Modifié" then name = name .. "*" end
  gui:text(x + 28, y, name, 0xFFFFFF, 0x10273C, width - 30)
end

local function drawEditor(gui, x, y, width, height, state)
  local lines = textLines(state.text)
  local line, col = cursorLineColumn(state)
  local maxLines = height - 2
  local firstLine = math.max(1, line - maxLines + 1)
  if #lines <= maxLines then firstLine = 1 end

  for i = firstLine, math.min(#lines, firstLine + maxLines - 1) do
    local screenY = y + 1 + (i - firstLine)
    local text = lines[i] or ""
    gui:text(x + 1, screenY, text, 0xFFFFFF, 0x10273C, width - 2)
  end

  -- Curseur
  local cursorScreenY = y + 1 + (line - firstLine)
  if cursorScreenY >= y + 1 and cursorScreenY <= y + maxLines then
    local cursorScreenX = x + 1 + (col - 1)
    gui:fill(cursorScreenX, cursorScreenY, 1, 1, 0xFFFFFF)
    local char = lines[line] and lines[line]:sub(col, col) or ""
    if char ~= "" then
      gui:text(cursorScreenX, cursorScreenY, char, 0x10273C, 0xFFFFFF, 1)
    end
  end
end

local function drawFileList(gui, x, y, width, height, state)
  gui:fill(x, y, width, height, 0x10273C)
  gui:text(x + 1, y, "Documents (" .. #state.documents .. ")", CMD_FILES, 0x10273C, width - 2)
  local maxItems = height - 3
  local first = math.max(1, math.min(state.selectedDoc, #state.documents) - maxItems + 1)
  for i = first, math.min(#state.documents, first + maxItems - 1) do
    local doc = state.documents[i]
    local marker = state.selectedDoc == i and "> " or "  "
    gui:text(x + 1, y + 1 + i - first, marker .. doc,
      state.selectedDoc == i and CMD_FILES or 0xFFFFFF, 0x10273C, width - 2)
  end
  gui:text(x + 1, y + height - 1, "[Nouveau] [Annuler]", 0x9FE5FF, 0x10273C, width - 2)
end

local function drawSavePrompt(gui, x, y, width, height, state)
  gui:fill(x, y, width, height, 0x10273C)
  gui:text(x + 1, y, "Enregistrer sous :", CMD_FILES, 0x10273C, width - 2)
  gui:text(x + 1, y + 2, state.newFilename .. "_", 0xFFFFFF, 0x10273C, width - 2)
  gui:text(x + 1, y + height - 1, "Entrée : valider | Échap : annuler", 0x9FE5FF, 0x10273C, width - 2)
end

function Editor.draw(gui, window, state)
  local x, y, width, height = window.x, window.y, window.width, window.height
  gui:fill(x + 1, y + 2, width - 2, height - 3, 0x10273C)

  drawToolbar(gui, x + 1, y + 2, width - 2, state)

  if state.mode == "open" then
    drawFileList(gui, x + 1, y + 3, width - 2, height - 4, state)
  elseif state.mode == "save" then
    drawSavePrompt(gui, x + 1, y + 3, width - 2, height - 4, state)
  else
    drawEditor(gui, x + 1, y + 3, width - 2, height - 5, state)
    gui:text(x + 1, y + height - 2, state.message or "", 0x9FE5FF, 0x10273C, width - 2)
  end
end

local function handleEditorKey(state, char, code)
  if code == 1 then -- Échap : quitter le mode édition
    state.mode = "edit"
    return
  elseif code == 28 then -- Entrée
    insertText(state, "\n")
  elseif code == 14 then -- Backspace
    backspace(state)
  elseif code == 211 then -- Delete
    deleteAtCursor(state)
  elseif code == 203 then -- Flèche gauche
    moveCursor(state, -1)
  elseif code == 205 then -- Flèche droite
    moveCursor(state, 1)
  elseif code == 200 then -- Flèche haut
    local before = state.text:sub(1, state.cursor - 1)
    local lineStart = before:match("()\n[^\n]*$") or 0
    if lineStart > 0 then
      state.cursor = lineStart
    end
  elseif code == 208 then -- Flèche bas
    local after = state.text:sub(state.cursor)
    local nl = after:find("\n", 1, true)
    if nl then state.cursor = state.cursor + nl end
  elseif char == 19 then -- Ctrl+S
    state.mode = "save"
    state.newFilename = state.filename and state.filename:match("([^/]+)$"):gsub("%.txt$", "") or ""
  elseif char and char >= 32 and char <= 126 then
    insertText(state, string.char(char))
  end
end

local function handleOpenKey(state, char, code)
  if code == 1 or code == 28 and state.selectedDoc == 0 then
    state.mode = "edit"
  elseif code == 28 then
    if state.selectedDoc == 0 then
      state.mode = "edit"
      state.text = ""
      state.cursor = 1
      state.filename = nil
      state.message = "Nouveau document."
    else
      local doc = state.documents[state.selectedDoc]
      if doc then openDocument(state, doc) end
    end
  elseif code == 200 then
    state.selectedDoc = math.max(1, state.selectedDoc - 1)
  elseif code == 208 then
    state.selectedDoc = math.min(math.max(1, #state.documents), state.selectedDoc + 1)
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
    handleOpenKey(state, char, code)
  elseif state.mode == "save" then
    handleSaveKey(state, char, code)
  else
    handleEditorKey(state, char, code)
  end
end

function Editor.onTouch(window, x, y)
  local state = window.state
  local width = window.width

  -- Barre d'outils (y relatif = 2)
  if y == 2 then
    if x >= 1 and x <= 10 then
      state.documents = listDocuments()
      state.selectedDoc = 1
      state.mode = "open"
    elseif x >= 12 and x <= 25 then
      state.mode = "save"
      state.newFilename = state.filename and state.filename:match("([^/]+)$"):gsub("%.txt$", "") or ""
    end
    return
  end

  if state.mode == "open" then
    local maxItems = window.height - 6
    local first = math.max(1, math.min(state.selectedDoc, #state.documents) - maxItems + 1)
    local index = first + (y - 4)
    if index >= 1 and index <= #state.documents and y >= 3 then
      state.selectedDoc = index
    elseif y == window.height - 2 then
      if x <= 10 then
        state.mode = "edit"
        state.text = ""
        state.cursor = 1
        state.filename = nil
        state.message = "Nouveau document."
      else
        state.mode = "edit"
      end
    end
  elseif state.mode == "save" then
    if y == window.height - 2 then
      state.mode = "edit"
    end
  else
    -- Clic dans la zone de texte : déplacer le curseur
    if y >= 3 and y <= window.height - 3 then
      local lines = textLines(state.text)
      local line, col = cursorLineColumn(state)
      local maxLines = window.height - 5
      local firstLine = math.max(1, line - maxLines + 1)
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

return Editor
